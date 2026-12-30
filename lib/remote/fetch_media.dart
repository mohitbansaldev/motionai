import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../platform/win_tools.dart';

/// win-59: archive footage and photos straight into a project. FFmpeg opens
/// the web address itself and reads only the part that is asked for, so ten
/// seconds of an hour-long film take seconds and no whole file is saved.
class FetchMedia {
  FetchMedia({Future<ProcessResult> Function(String exe, List<String> args)? run}) : _run = run ?? _process;

  final Future<ProcessResult> Function(String exe, List<String> args) _run;

  /// Libraries and public collections, nothing else.
  static const hosts = ['archive.org', 'wikimedia.org', 'loc.gov', 'archives.gov', 'nasa.gov', 'dvidshub.net', 'pexels.com', 'pixabay.com'];

  static const maxSeconds = 120.0;

  static Future<ProcessResult> _process(String exe, List<String> args) async {
    final p = await Process.start(exe, args);
    final out = <int>[], err = StringBuffer();
    final a = p.stdout.forEach(out.addAll);
    final b = p.stderr.transform(const SystemEncoding().decoder).forEach(err.write);
    final code = await p.exitCode.timeout(const Duration(minutes: 5), onTimeout: () {
      p.kill();
      return -1;
    });
    await Future.wait([a, b]);
    return ProcessResult(p.pid, code, Uint8List.fromList(out), code == -1 ? 'took longer than 5 minutes' : err.toString());
  }

  /// The address, checked: https and one of [hosts].
  static Uri check(String url) {
    final u = Uri.tryParse(url.trim());
    if (u == null || u.scheme != 'https' || u.host.isEmpty) throw ArgumentError('"url" must be an https:// address.');
    final h = u.host.toLowerCase();
    if (!hosts.any((d) => h == d || h.endsWith('.$d'))) {
      throw ArgumentError('Only these libraries are allowed: ${hosts.join(', ')}. This address is on $h.');
    }
    return u;
  }

  static bool isPicture(Uri u) => RegExp(r'\.(jpe?g|png|webp|tiff?)$', caseSensitive: false).hasMatch(u.path);

  static String fileName(String name, String ext) {
    final s = name.trim().replaceAll(RegExp(r'[^\w\- ]+'), '_').replaceAll(RegExp(r'\s+'), '_');
    return '${s.isEmpty ? 'clip' : s.substring(0, math.min(60, s.length))}.$ext';
  }

  static const _net = ['-hide_banner', '-loglevel', 'error', '-rw_timeout', '30000000', '-user_agent', 'MotionAI'];

  static List<String> clipArgs(Uri u, double start, double duration, String out, {bool audio = false}) => [
        '-y', ..._net, '-ss', start.toStringAsFixed(3), '-i', '$u', '-t', duration.toStringAsFixed(3),
        '-map', '0:v:0', if (audio) ...['-map', '0:a:0?'],
        '-vf', 'yadif=deint=interlaced,scale=trunc(iw*sar/2)*2:trunc(ih/2)*2,setsar=1',
        '-c:v', 'libx264', '-preset', 'fast', '-crf', '16', '-pix_fmt', 'yuv420p',
        if (audio) ...['-c:a', 'aac', '-b:a', '192k'] else '-an',
        '-movflags', '+faststart', out,
      ];

  static List<String> stillArgs(Uri u, double at, int width) => [
        ..._net, '-ss', at.toStringAsFixed(3), '-i', '$u', '-frames:v', '1', '-vf', 'scale=$width:-2', '-f', 'image2pipe', '-c:v', 'png', '-',
      ];

  Never _failed(ProcessResult r) {
    final e = '${r.stderr}'.trim().split('\n').where((l) => l.trim().isNotEmpty).toList();
    throw StateError('Could not read it: ${e.isEmpty ? 'FFmpeg stopped (${r.exitCode})' : e.skip(math.max(0, e.length - 3)).join(' | ')}');
  }

  /// Length and picture size.
  Future<Map<String, dynamic>> info(Uri u) async {
    final r = await _run(WinTools.ffprobe, [
      '-v', 'error', '-rw_timeout', '30000000', '-user_agent', 'MotionAI', '-select_streams', 'v:0',
      '-show_entries', 'stream=width,height,avg_frame_rate:format=duration', '-of', 'default=noprint_wrappers=1', '$u',
    ]);
    if (r.exitCode != 0) _failed(r);
    final raw = r.stdout;
    final text = raw is List<int> ? String.fromCharCodes(raw) : '$raw';
    final m = {for (final l in text.split('\n')) if (l.contains('=')) l.split('=').first.trim(): l.split('=').last.trim()};
    return {'width': int.tryParse(m['width'] ?? ''), 'height': int.tryParse(m['height'] ?? ''), 'fps': m['avg_frame_rate'], 'duration': double.tryParse(m['duration'] ?? '')};
  }

  /// Small PNG stills at [times]; null where there is no picture.
  Future<List<Uint8List?>> stills(Uri u, List<double> times, int width) async {
    final out = List<Uint8List?>.filled(times.length, null);
    ProcessResult? bad;
    var next = 0;
    Future<void> worker() async {
      while (next < times.length) {
        final i = next++;
        final r = await _run(WinTools.ffmpeg, stillArgs(u, times[i], width));
        final b = r.stdout;
        if (r.exitCode == 0 && b is List<int> && b.length > 100) {
          out[i] = Uint8List.fromList(b);
        } else {
          bad = r;
        }
      }
    }

    await Future.wait([for (var k = 0; k < 4; k++) worker()]);
    if (out.every((b) => b == null)) _failed(bad!);
    return out;
  }

  /// Cuts [start]..[start]+[duration] into [dir]; returns the file.
  Future<File> clip(Uri u, Directory dir, String name, {double start = 0, double duration = 10, bool audio = false}) async {
    await dir.create(recursive: true);
    final f = File('${dir.path}${Platform.pathSeparator}${fileName(name, 'mp4')}');
    final r = await _run(WinTools.ffmpeg, clipArgs(u, start, duration, f.path, audio: audio));
    if (r.exitCode != 0 || !await f.exists() || await f.length() < 1000) _failed(r);
    return f;
  }

  Future<File> picture(Uri u, Directory dir, String name) async {
    await dir.create(recursive: true);
    final f = File('${dir.path}${Platform.pathSeparator}${fileName(name, 'png')}');
    final r = await _run(WinTools.ffmpeg, ['-y', ..._net, '-i', '$u', '-frames:v', '1', f.path]);
    if (r.exitCode != 0 || !await f.exists()) _failed(r);
    return f;
  }
}
