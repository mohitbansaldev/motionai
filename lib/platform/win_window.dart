import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

typedef _FindWindowExN = IntPtr Function(IntPtr, IntPtr, Pointer<Utf16>, Pointer<Utf16>);
typedef _FindWindowExD = int Function(int, int, Pointer<Utf16>, Pointer<Utf16>);
typedef _GetPidN = Uint32 Function(IntPtr, Pointer<Uint32>);
typedef _GetPidD = int Function(int, Pointer<Uint32>);
typedef _SetTextN = Int32 Function(IntPtr, Pointer<Utf16>);
typedef _SetTextD = int Function(int, Pointer<Utf16>);
typedef _CurPidN = Uint32 Function();
typedef _CurPidD = int Function();

final class _Rect extends Struct {
  @Int32()
  external int left, top, right, bottom;
}

final class _MonitorInfo extends Struct {
  @Uint32()
  external int size;
  external _Rect monitor;
  external _Rect work;
  @Uint32()
  external int flags;
}

/// The Windows app window (title, win-51: full screen). No-op on other platforms.
class WinWindow {
  static int _hwnd = 0;

  static int _find() {
    if (_hwnd != 0) return _hwnd;
    final user32 = DynamicLibrary.open('user32.dll');
    final kernel32 = DynamicLibrary.open('kernel32.dll');
    final findEx = user32.lookupFunction<_FindWindowExN, _FindWindowExD>('FindWindowExW');
    final getPid = user32.lookupFunction<_GetPidN, _GetPidD>('GetWindowThreadProcessId');
    final me = kernel32.lookupFunction<_CurPidN, _CurPidD>('GetCurrentProcessId')();
    return using((arena) {
      final cls = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16(allocator: arena);
      final pid = arena<Uint32>();
      var h = 0;
      for (var guard = 0; guard < 64; guard++) {
        h = findEx(0, h, cls, nullptr);
        if (h == 0) break;
        getPid(h, pid);
        if (pid.value == me) return _hwnd = h;
      }
      return 0;
    });
  }

  static int? _style; // window style before full screen
  static bool _zoomed = false;
  static int _l = 0, _t = 0, _w = 0, _h = 0;

  /// win-51: covers the whole monitor (no title bar, no taskbar) or goes back.
  static void setFullscreen(bool on) {
    if (!Platform.isWindows || on == (_style != null)) return;
    try {
      final hwnd = _find();
      if (hwnd == 0) return;
      final u = DynamicLibrary.open('user32.dll');
      final getLong = u.lookupFunction<IntPtr Function(IntPtr, Int32), int Function(int, int)>('GetWindowLongPtrW');
      final setLong = u.lookupFunction<IntPtr Function(IntPtr, Int32, IntPtr), int Function(int, int, int)>('SetWindowLongPtrW');
      final setPos = u.lookupFunction<Int32 Function(IntPtr, IntPtr, Int32, Int32, Int32, Int32, Uint32), int Function(int, int, int, int, int, int, int)>('SetWindowPos');
      final getRect = u.lookupFunction<Int32 Function(IntPtr, Pointer<_Rect>), int Function(int, Pointer<_Rect>)>('GetWindowRect');
      final isZoomed = u.lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsZoomed');
      final show = u.lookupFunction<Int32 Function(IntPtr, Int32), int Function(int, int)>('ShowWindow');
      final fromWindow = u.lookupFunction<IntPtr Function(IntPtr, Uint32), int Function(int, int)>('MonitorFromWindow');
      final info = u.lookupFunction<Int32 Function(IntPtr, Pointer<_MonitorInfo>), int Function(int, Pointer<_MonitorInfo>)>('GetMonitorInfoW');
      const gwlStyle = -16, framed = 0x00CF0000, frameChanged = 0x0020 | 0x0200 | 0x0040;
      using((arena) {
        if (on) {
          final mi = arena<_MonitorInfo>()..ref.size = sizeOf<_MonitorInfo>();
          if (info(fromWindow(hwnd, 2), mi) == 0) return;
          _zoomed = isZoomed(hwnd) != 0;
          if (_zoomed) show(hwnd, 9); // restore, so the frame can go
          final r = arena<_Rect>();
          getRect(hwnd, r);
          _l = r.ref.left;
          _t = r.ref.top;
          _w = r.ref.right - r.ref.left;
          _h = r.ref.bottom - r.ref.top;
          final style = getLong(hwnd, gwlStyle);
          _style = style;
          setLong(hwnd, gwlStyle, style & ~framed);
          final m = mi.ref.monitor;
          setPos(hwnd, 0, m.left, m.top, m.right - m.left, m.bottom - m.top, frameChanged);
        } else {
          setLong(hwnd, gwlStyle, _style!);
          _style = null;
          setPos(hwnd, 0, _l, _t, _w, _h, frameChanged);
          if (_zoomed) show(hwnd, 3);
        }
      });
    } catch (_) {
      // The preview still fills the window.
    }
  }

  /// "MotionAI" or "<project> — MotionAI".
  static void setTitle(String? project) {
    if (!Platform.isWindows) return;
    try {
      final h = _find();
      if (h == 0) return;
      final setText = DynamicLibrary.open('user32.dll').lookupFunction<_SetTextN, _SetTextD>('SetWindowTextW');
      using((arena) => setText(h, (project == null || project.isEmpty ? 'MotionAI' : '$project — MotionAI').toNativeUtf16(allocator: arena)));
    } catch (_) {
      // Cosmetic only.
    }
  }
}
