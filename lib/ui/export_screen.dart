import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart' show sha1;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/engine/part_key.dart'; // win-56
import '../core/engine/precomp.dart'; // PRECOMP (Agent L)
import '../core/model/layer.dart';
import '../core/model/project.dart';
import '../platform/ffmpeg_args.dart';
import '../platform/win_gpu.dart'; // win-30
import '../platform/win_media.dart';
import '../platform/win_tools.dart';
import '../remote/remote_export.dart'; // MCP (Agent P)
import '../remote/remote_control.dart'; // win-56
import '../services/app_log.dart';
import '../services/export_resume.dart'; // win-56
import '../services/export_process.dart'; // win-56
import '../core/engine/decode_sizes.dart'; // win-56
import 'preview/layer_view.dart' show LayerView; // win-56
import '../services/project_storage.dart'; // win-56
import '../services/memory_guard.dart'; // win-30
import '../services/media_bridge.dart';
import '../services/updater.dart'; // win-51
import 'common.dart';
import 'design/render_progress_card.dart'; // v4-ui
import 'preview/composition_canvas.dart';
import 'preview/fx/chroma_key.dart'; // CHROMA (Agent M)
import 'preview/fx/export_cache.dart'; // win-51

/// Renders the composition frame by frame and encodes an MP4 (phone:
/// MediaCodec; Windows: FFmpeg with the GPU encoder when available).
class ExportScreen extends StatefulWidget {
  final Project project;
  final RemoteExport? remote; // MCP (Agent P): started by Claude: preset options, starts at once
  const ExportScreen({super.key, required this.project, this.remote});

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

enum _Phase { setup, rendering, finishing, done, failed }

class _ExportScreenState extends State<ExportScreen> {
  final _boundary = GlobalKey();
  int _shortSide = 1080;
  bool _high = true;
  _Phase _phase = _Phase.setup;
  int _frame = 0;
  int _frames = 1;
  double _time = 0;
  Map<String, ui.Image> _videoFrames = {};
  bool _cancel = false;
  String? _cancelSource; // win-30: who stopped the export (reported to MCP)

  Future<void> _confirmCancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Stop the export?'),
        content: const Text('The finished part is kept: exporting again goes on from there.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep exporting')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Stop')),
        ],
      ),
    );
    if (ok == true && mounted) {
      if (_apart) return ExportProcess.current.value?.cancel(); // win-56
      _cancelSource = 'Cancel button';
      _cancel = true;
    }
  }
  String? _result; // gallery uri or path
  String? _error;
  final _sw = Stopwatch();

  // Windows options.
  static bool get _win => Platform.isWindows;
  static String? _savedDir;
  String _outDir = '';
  String _encoder = 'auto';
  List<String> _encoders = const [];
  double? _fpsChoice; // null = composition fps
  RangeValues? _part; // win-51: export only this part (seconds); null = all

  Project get p => widget.project;
  Composition get comp => p.main;
  double get _fps => _fpsChoice ?? comp.fps;

  // win-30 >>>
  bool _rechecking = false;
  int? _gpuPref;
  bool _gpuPrefLoaded = false;

  Future<void> _loadGpuPref() async {
    final v = await WinGpu.preference();
    if (mounted) setState(() {
      _gpuPref = v;
      _gpuPrefLoaded = true;
    });
  }

  Future<void> _useHighPerfGpu() async {
    final ok = await WinGpu.setPreference(2);
    if (!mounted) return;
    setState(() => _gpuPref = ok ? 2 : _gpuPref);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? 'MotionAI will use the high-performance GPU (NVIDIA/AMD) after a restart. Close and reopen the app.'
            : 'Could not change the GPU setting. Use Windows Settings → Display → Graphics.')));
  }

  Future<void> _recheckGpu() async {
    setState(() => _rechecking = true);
    try {
      final e = await WinMedia.workingEncoders(refresh: true);
      if (mounted) setState(() => _encoders = e);
    } finally {
      if (mounted) setState(() => _rechecking = false);
    }
  }

  Widget _encoderInfo() {
    final missing = [for (final e in const ['h264_nvenc', 'h264_qsv', 'h264_amf']) if (!_encoders.contains(e)) e];
    final compat = [for (final e in _encoders) if (WinMedia.encoderBinary[e] == WinTools.ffmpegCompat && WinTools.ffmpegCompat != null) e];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 4),
        for (final e in compat)
          Text('${encoderLabel(e)}: using the compatibility FFmpeg (older driver)',
              style: const TextStyle(color: Colors.white54, fontSize: 11.5)),
        for (final e in missing)
          if (WinMedia.encoderErrors[e] != null)
            Tooltip(
              message: WinMedia.encoderErrors[e]!,
              child: Text('${encoderLabel(e)} not available: ${_shortReason(WinMedia.encoderErrors[e]!)}',
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.orangeAccent, fontSize: 11.5)),
            ),
        if (_gpuPrefLoaded && _gpuPref != 2)
          TextButton.icon(
            onPressed: _useHighPerfGpu,
            icon: const Icon(Icons.memory, size: 16),
            label: Text('Use high-performance GPU (now: ${WinGpu.label(_gpuPref)})'),
          ),
        TextButton.icon(
          onPressed: _rechecking ? null : _recheckGpu,
          icon: const Icon(Icons.refresh, size: 16),
          label: Text(_rechecking ? 'Checking GPU…' : 'Re-check GPU'),
        ),
      ]),
    );
  }

  static String _shortReason(String err) {
    final l = err.toLowerCase();
    if (l.contains('driver does not support') || l.contains('minimum required nvidia driver') || l.contains('nvenc api version')) {
      return 'NVIDIA driver too old - update it (NVIDIA App or nvidia.com/drivers)';
    }
    if (l.contains('cannot load nvcuda') || l.contains('cannot load nvencodeapi')) return 'NVIDIA driver not found';
    if (l.contains('no capable devices') || l.contains('no nvenc capable')) return 'no NVENC-capable GPU active';
    return err.length > 90 ? '${err.substring(0, 90)}…' : err;
  }
  // <<< win-30

  @override
  void initState() {
    super.initState();
    if (_win) {
      _shortSide = 1080;
      _encoder = WinMedia.preferredEncoder;
      _outDir = _savedDir ?? WinTools.defaultExportDir();
      _loadDir();
      _loadGpuPref(); // win-30
      WinMedia.workingEncoders().then((e) {
        if (mounted) setState(() => _encoders = e);
      }).catchError((Object e) {
        if (mounted) setState(() => _error = 'FFmpeg was not found: $e');
      });
    }
    // MCP (Agent P) >>>
    final r = widget.remote;
    if (r != null) {
      _shortSide = r.shortSide;
      _high = r.high;
      _fpsChoice = r.fps;
      if (r.encoder != null) _encoder = r.encoder!; // win-56
      if (r.from != null || r.to != null) {
        final a = (r.from ?? 0).clamp(0.0, math.max(0.0, comp.duration - 0.1)).toDouble();
        _part = RangeValues(a, (r.to ?? comp.duration).clamp(a + 0.1, math.max(a + 0.1, comp.duration)).toDouble());
      }
      r.job.probe = () => {
            'phase': _phase.name, 'frame': _frame + 1, 'frames': _frames,
            // win-56: percent, speed and memory, live
            'percent': _phase == _Phase.done ? 100 : ((_frame + 1) * 100 / _frames).clamp(0, 100).round(),
            'at_seconds': (_time * 100).round() / 100,
            'ram_mb': ProcessInfo.currentRss >> 20,
            if (_reused > 0) 'reused_frames': _reused,
            if (_phase == _Phase.rendering) 'on_screen': _onScreen(),
            if (_restarting) 'restarting': true,
            if (_result != null) 'file': _result};
      r.job.onCancel = () {
        _cancelSource = 'cancel_job (MCP)';
        _cancel = true;
      };
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _run().whenComplete(() => r.finished(_phase.name, _result, _error, cancelledBy: _cancelSource));
      });
    }
    // <<< MCP (Agent P)
  }

  Future<File> _settingsFile() async => File('${(await WinTools.dataDir('settings')).path}${Platform.pathSeparator}export_dir.txt');

  Future<void> _loadDir() async {
    try {
      final f = await _settingsFile();
      if (await f.exists()) {
        final d = (await f.readAsString()).trim();
        if (d.isNotEmpty && mounted) setState(() => _outDir = _savedDir = d);
      }
    } catch (_) {}
  }

  Future<void> _pickDir() async {
    final d = await FilePicker.getDirectoryPath(dialogTitle: 'Export folder', initialDirectory: _outDir);
    if (d == null || !mounted) return;
    setState(() => _outDir = _savedDir = d);
    try {
      await (await _settingsFile()).writeAsString(d);
    } catch (_) {}
  }

  String _fileName() {
    if (widget.remote?.fileName != null) return widget.remote!.fileName!; // MCP (Agent P)
    final base = p.name.replaceAll(RegExp(r'[^\w\- ]'), '').trim();
    return '${base.isEmpty ? 'MotionAI' : base}_${DateTime.now().millisecondsSinceEpoch}.mp4';
  }

  /// Output size: multiple of 8, aspect of the composition.
  (int, int) _outSize() {
    final short = math.min(comp.width, comp.height);
    final scale = _shortSide / short;
    int even8(double v) => math.max(8, (v / 8).round() * 8);
    return (even8(comp.width * scale), even8(comp.height * scale));
  }

  final Map<String, ImageProvider> _loaded = {}; // pictures held for the frames around now

  /// win-51: loads the pictures shown from [from] to [to] (nested comps too)
  /// and lets go of the ones no longer near. A long video with hundreds of
  /// pictures then never sits in memory as a whole.
  Future<void> _precacheWindow(double from, double to) async {
    final want = <String, ImageProvider>{};
    void walk(Composition c, double a, double b, int depth) {
      if (depth > kMaxPrecompDepth) return;
      for (final l in c.layers) {
        if (!l.visible || l.end < a || l.start > b) continue; // (a hidden matte source is still drawn: see below)
        if (l.type == LayerType.comp) {
          final child = Precomp.childOf(p, l);
          if (child == null) continue;
          double at(double t) => l.sourceIn + (t - l.start) * l.speed;
          final x = at(math.max(a, l.start)), y = at(math.min(b, l.end));
          l.loop ? walk(child, 0, child.duration, depth + 1) : walk(child, math.min(x, y), math.max(x, y), depth + 1);
        }
      }
      for (final l in c.layers) {
        if (l.type != LayerType.image || l.end < a || l.start > b) continue;
        if (!l.visible && !c.layers.any((o) => o.matte?.layerId == l.id)) continue;
        final m = p.media[l.mediaId];
        if (m == null) continue;
        final width = LayerView.exportWidth(l, m.path); // win-56
        want['${m.path}|$width'] = ResizeImage(FileImage(File(m.path)), width: width);
      }
    }

    walk(comp, from, to, 0);
    for (final k in _loaded.keys.toList()) {
      if (!want.containsKey(k)) await _loaded.remove(k)!.evict();
    }
    for (final e in want.entries) {
      if (_loaded.containsKey(e.key) || !mounted) continue;
      _loaded[e.key] = e.value;
      await precacheImage(e.value, context, onError: (_, _) {});
    }
  }

  Future<ui.Image> _decode((int, int, Uint8List) f) {
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(f.$3, f.$1, f.$2, ui.PixelFormat.rgba8888, c.complete);
    return c.future;
  }

  /// Waits until the next export frame is painted, also while the window is
  /// hidden or minimised. Flutter turns normal frames off for a hidden window,
  /// so a frame is forced; if the engine still sends no vsync, the pipeline is
  /// run by hand (a warm-up frame needs no vsync).
  Future<void> _nextFrame() async {
    final binding = WidgetsBinding.instance;
    var painted = false;
    final done = binding.endOfFrame.then((_) => painted = true);
    binding.scheduleForcedFrame();
    while (!painted) {
      await Future.any([done, Future<void>.delayed(const Duration(milliseconds: 500))]);
      if (_cancel || !mounted) return;
      if (!painted) binding.scheduleWarmUpFrame();
    }
  }

  final List<String> _partFiles = [];

  /// win-56: folder of finished pieces, shared by all exports. Each piece is
  /// named by what is seen in it (see [PartKey]), so it is found again after a
  /// restart, and an export after an edit only makes the changed pieces.
  Future<Directory> _partsDir() async {
    final dir = await Directory(
            '${(await getTemporaryDirectory()).path}${Platform.pathSeparator}motionai_export${Platform.pathSeparator}parts')
        .create(recursive: true);
    // Old pieces go: after two days, and the oldest ones above 6 GB.
    try {
      final files = <(File, FileStat)>[];
      await for (final f in dir.list()) {
        if (f is File) files.add((f, await f.stat()));
      }
      files.sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
      var bytes = 0;
      for (final (f, st) in files) {
        bytes += st.size;
        if (DateTime.now().difference(st.modified).inHours > 48 || bytes > 6 << 30) f.delete().ignore();
      }
    } catch (_) {}
    return dir;
  }

  final Map<String, String> _stamps = {};
  String _stamp(String path) => _stamps[path] ??= () {
        try {
          final st = File(path).statSync();
          return '${st.size}:${st.modified.millisecondsSinceEpoch}';
        } catch (_) {
          return '';
        }
      }();

  String _partName(double a, double b, String settings) =>
      sha1.convert(utf8.encode(PartKey.text(p, a, b, settings, stamp: _stamp))).toString().substring(0, 24);

  // win-56 >>> the export goes on after the app was started again
  static const _maxRestarts = 3;
  ExportNote _note(int percent, {bool auto = false, int? tries}) => ExportNote(
        project: p.id,
        name: p.name,
        shortSide: _shortSide,
        high: _high,
        fps: _fpsChoice,
        from: _part?.start,
        to: _part?.end,
        encoder: _encoder,
        folder: _outDir.isEmpty ? null : _outDir,
        fileName: widget.remote?.fileName,
        tries: tries ?? widget.remote?.restarts ?? 0,
        auto: auto,
        percent: percent,
      );

  bool _restarting = false;
  bool get _child => widget.remote?.child ?? false;

  /// Starts MotionAI again; it opens this project and goes on with the export.
  Future<void> _restartApp({int? tries}) async {
    if (_child) exit(exportRestartCode); // the editor starts this process again
    setState(() => _restarting = true);
    await ProjectStorage().save(p).catchError((_) {});
    await ExportNote.write(_note((_frame * 100 / _frames).round(), auto: true, tries: tries ?? 0));
    AppLog.warning('export', 'Starting MotionAI again to go on with the export');
    try {
      await Process.start(Platform.resolvedExecutable, const [], mode: ProcessStartMode.detached);
      exit(0);
    } catch (e) {
      AppLog.error('export', 'Could not start MotionAI again: $e');
      if (mounted) setState(() => _restarting = false);
    }
  }

  /// Memory above the limit: first let the graphics driver catch up, then drop
  /// the pictures and load the ones needed now again.
  Future<void> _watchMemory() async {
    if (!MemoryGuard.exportIsHigh) return;
    final wait = Stopwatch()..start();
    while (MemoryGuard.exportIsHigh && wait.elapsedMilliseconds < 1500 && !_cancel) {
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    if (MemoryGuard.exportIsHigh && !_cancel && _frame - _lastFree > 60) {
      _lastFree = _frame;
      await _freeMemory();
    }
  }

  int _lastFree = -1000;

  /// Names of what is on screen now, largest first (for the log: which scene is heavy).
  String _onScreen() {
    final now = [for (final l in comp.layers) if (l.visible && l.type != LayerType.audio && l.isActiveAt(_time)) l.name];
    return now.take(4).join(', ');
  }
  // <<< win-56

  /// Drops every cached picture, lets the graphics driver catch up, then
  /// loads the pictures this video needs again.
  Future<void> _freeMemory() async {
    MemoryGuard.trim('export: memory full');
    setState(() => _hold = true); // nothing of the scene stays on screen
    await _nextFrame();
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    if (!mounted) return;
    setState(() => _hold = false);
    _loaded.clear();
    _windowEnd = null;
    await _precacheWindow(_time - 1, _time + 7);
    await _nextFrame();
    await _nextFrame();
  }

  bool _hold = false;
  double? _windowEnd; // pictures are loaded up to here

  // win-56 >>> export in a process of its own
  bool _separate = _win;
  bool _apart = false; // running there now

  /// The Export button.
  Future<void> _start() async {
    if (!_win || !_separate) return _run();
    if (ExportProcess.busy) {
      setState(() => _error = 'Another export is still running. Wait for it or cancel it first.');
      return;
    }
    final job = RemoteControl.instance.tools.jobs.start('export');
    final r = RemoteExport(
        job: job, shortSide: _shortSide, high: _high, fps: _fpsChoice, from: _part?.start, to: _part?.end, encoder: _encoder, folder: _outDir, fileName: _fileName());
    setState(() {
      _phase = _Phase.rendering;
      _apart = true;
      _error = null;
      _frame = 0;
      _frames = math.max(1, (((_part?.end ?? comp.duration) - (_part?.start ?? 0)) * _fps).floor());
    });
    _sw
      ..reset()
      ..start();
    void follow() {
      final s = ExportProcess.current.value?.status ?? const {};
      if (!mounted) return;
      setState(() {
        _frame = math.max(0, ((s['frame'] as num?) ?? 1).round() - 1);
        _frames = math.max(1, ((s['frames'] as num?) ?? _frames).round());
        _reused = ((s['reused_frames'] as num?) ?? 0).round();
      });
    }

    final ticker = Timer.periodic(const Duration(milliseconds: 500), (_) => follow());
    final ok = await ExportProcess.run(p, r, temp: await getTemporaryDirectory(), encoder: _encoder).whenComplete(ticker.cancel);
    _sw.stop();
    if (!mounted) return;
    if (!ok) {
      job.cancelled('The separate export did not start: exporting inside MotionAI');
      setState(() => _apart = false);
      return _run();
    }
    setState(() {
      _apart = false;
      _result = job.result is Map ? '${(job.result as Map)['file']}' : null;
      _error = job.error;
      _phase = switch (job.state) { 'done' => _Phase.done, 'failed' => _Phase.failed, _ => _Phase.setup };
    });
  }
  // <<< win-56

  Future<void> _run() async {
    final (w, h) = _outSize();
    final fps = _fps;
    final t0 = _part?.start ?? 0.0; // win-51: a part of the video
    final duration = (_part?.end ?? comp.duration) - t0;
    _frames = math.max(1, (duration * fps).floor());
    final dir = await getTemporaryDirectory();
    final tmp = '${dir.path}${Platform.pathSeparator}export_video_$pid.mp4';
    var finalPath = '${dir.path}${Platform.pathSeparator}MotionAI_${DateTime.now().millisecondsSinceEpoch}.mp4';
    if (_win) {
      if (widget.remote?.folder != null) _outDir = widget.remote!.folder!; // MCP (Agent P)
      WinMedia.preferredEncoder = _encoder;
      await Directory(_outDir).create(recursive: true);
      finalPath = '$_outDir${Platform.pathSeparator}${_fileName()}';
    }
    final bitrate = (w * h * fps * (_high ? 0.2 : 0.1)).round();

    setState(() {
      _phase = _Phase.rendering;
      _frame = 0;
      _reused = 0;
      _gpuLost = false;
      _cancel = false;
    });
    _sw
      ..reset()
      ..start();
    try {
      if (!mounted) return;
      MemoryGuard.exporting = true;
      _windowEnd = null;
      ExportFreeze.enabled = true; // win-51
      ExportFreeze.root = _boundary.currentContext?.findRenderObject(); // win-56
      _lastFree = -1000;
      LayerView.exportSizes = DecodeSizes.of(p, t0, t0 + duration, out: w / comp.width); // win-56
      if (_win && !_child) await ExportNote.write(_note(0)); // win-56: found again if the app dies
      _loaded.clear();
      await ChromaKeyer.load(); // CHROMA (Agent M): green screen shader ready before frame 1
      final parts = _win ? await _partsDir() : null; // win-51
      if (parts == null) await MediaBridge.encoderStart(outPath: tmp, width: w, height: h, fps: fps, bitrate: bitrate);
      // win-30: one frame in flight to the encoder while the next one renders.
      Future<void>? pendingWrite;
      var slowAt = -1000;
      Future<void> frame(int i) async {
        if (_cancel) throw _Cancelled();
        final t = t0 + i / fps;
        if (_windowEnd == null || t > _windowEnd! - 2 || t < _windowEnd! - 9) {
          _windowEnd = t + 7;
          await _precacheWindow(t - 1, t + 7);
        }
        // Exact video frames for active video layers.
        final frames = <String, ui.Image>{};
        for (final l in comp.layers) {
          if (l.type != LayerType.video || !l.isActiveAt(t)) continue;
          final a = p.media[l.mediaId];
          if (a == null) continue;
          final f = await MediaBridge.readerFrame(l.id, a.path, l.sourceTimeAt(t).clamp(0.0, a.duration),
              maxSize: math.min(2560, math.max(w, h)));
          if (f != null) frames[l.id] = await _decode(f);
        }
        // PRECOMP (Agent L): video layers inside nested comps, at their own comp time.
        for (final n in Precomp.nestedMedia(p, t)) {
          final a = p.media[n.layer.mediaId];
          if (n.layer.type != LayerType.video || a == null) continue;
          final f = await MediaBridge.readerFrame(n.layer.id, a.path, n.layer.sourceTimeAt(n.compTime).clamp(0.0, a.duration),
              maxSize: math.min(2560, math.max(w, h)));
          if (f != null) frames[n.layer.id] = await _decode(f);
        }
        if (_win) await _watchMemory(); // win-56
        final took = Stopwatch()..start(); // win-56
        final old = _videoFrames;
        setState(() {
          _time = t;
          _videoFrames = frames;
          _frame = i;
        });
        if (i % 150 == 0) AppLog.warning('export', 'frame $i/$_frames, RAM ${ProcessInfo.currentRss >> 20} MB, ${_sw.elapsed.inSeconds} s');
        await _nextFrame();
        // CHROMA (Agent M): CPU-fallback keying finishes → paint it.
        if (ChromaKeyer.busy) {
          await ChromaKeyer.settle();
          await _nextFrame();
        }
        for (final img in old.values) {
          img.dispose();
        }
        final boundary = _boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 4);
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        final iw = image.width, ih = image.height;
        image.dispose();
        if (iw != w || ih != h) throw StateError('Rendered ${iw}x$ih, expected ${w}x$h');
        if (took.elapsedMilliseconds > 3000 && i - slowAt > 30) { // win-56
          slowAt = i;
          AppLog.warning('export', 'Slow frame $i at ${t.toStringAsFixed(2)} s: ${(took.elapsedMilliseconds / 1000).toStringAsFixed(1)} s. Heavy: ${_onScreen()}');
        }
        await pendingWrite;
        pendingWrite = MediaBridge.encoderFrame(data!.buffer.asUint8List(), w, h)..ignore(); // errors surface at the next await
      }

      if (parts == null) {
        for (int i = 0; i < _frames; i++) {
          await frame(i);
        }
      } else {
        // win-51: the video is written in parts of 10 s. A finished part is
        // kept, so a stopped export goes on where it was; a part that fails
        // (graphics memory full) is made again after freeing memory.
        final per = math.max(1, (fps * 10).round());
        final enc = (await WinMedia.workingEncoders());
        final used = _encoder != 'auto' && enc.contains(_encoder) ? _encoder : enc.first;
        final settings = '$w|$h|$fps|$bitrate|$used|${Updater.current}';
        _partFiles.clear();
        final names = [
          for (int k = 0; k * per < _frames; k++)
            '${_partName(t0 + k * per / fps, t0 + math.min(_frames, (k + 1) * per) / fps, settings)}_${math.min(_frames, (k + 1) * per) - k * per}',
        ];
        bool have(String n) => File('${parts.path}${Platform.pathSeparator}$n.mp4').existsSync() && File('${parts.path}${Platform.pathSeparator}$n.mp4.ok').existsSync();
        final ready = names.where(have).length;
        if (ready > 0) {
          AppLog.warning('export', '$ready of ${names.length} pieces are already made: only the others are rendered');
          setState(() => _reused = ready * per);
        }
        for (int k = 0; k * per < _frames; k++) {
          final file = File('${parts.path}${Platform.pathSeparator}${names[k]}.mp4');
          final ok = File('${file.path}.ok');
          _partFiles.add(file.path);
          if (have(names[k])) {
            setState(() => _frame = math.min(_frames, (k + 1) * per) - 1); // the bar goes on from here, not from 0
            continue;
          }
          for (int attempt = 1;; attempt++) {
            try {
              await MediaBridge.encoderStart(outPath: file.path, width: w, height: h, fps: fps, bitrate: bitrate);
              for (int i = k * per; i < math.min(_frames, (k + 1) * per); i++) {
                await frame(i);
              }
              await pendingWrite;
              pendingWrite = null;
              await WinMedia.encoderClose();
              ok.writeAsStringSync('ok');
              if (!_child) await ExportNote.write(_note(((k + 1) * per * 100 / _frames).clamp(0, 99).round())); // win-56
              break;
            } on _Cancelled {
              rethrow;
            } catch (e) {
              pendingWrite = null;
              if (attempt >= 3 || !mounted || isGraphicsLost(e)) rethrow; // win-56: a lost context never comes back
              AppLog.warning('export', 'part $k failed at frame ${_frame + 1}, trying again ($attempt): $e');
              await WinMedia.encoderCancel();
              await _freeMemory();
            }
          }
        }
      }
      await pendingWrite;
      setState(() => _phase = _Phase.finishing);
      final audio = Precomp.audioPart(Precomp.timelineAudio(p), t0, duration); // win-51: main + comps, cut to the part
      if (parts == null) {
        await MediaBridge.encoderFinish(finalPath: finalPath, duration: duration, audio: audio);
      } else {
        await WinMedia.joinParts(_partFiles, tmp);
        await WinMedia.muxVideo(tmp, finalPath: finalPath, duration: duration, audio: audio);
        // win-56: the pieces stay for the next export (only changed ones are made again).
      }
      await MediaBridge.readerReleaseAll();
      if (_win) {
        _result = finalPath; // written straight into the export folder
      } else {
        final name = '${p.name.replaceAll(RegExp(r'[^\w\- ]'), '')}_${DateTime.now().millisecondsSinceEpoch}.mp4';
        _result = await MediaBridge.saveToGallery(finalPath, name);
        File(finalPath).delete().ignore();
      }
      if (_win && !_child) await ExportNote.clear();
      setState(() => _phase = _Phase.done);
    } on _Cancelled {
      AppLog.warning('export', 'Export cancelled at frame ${_frame + 1}/$_frames by ${_cancelSource ?? 'unknown (screen closed?)'}'); // win-30
      await MediaBridge.encoderCancel();
      await MediaBridge.readerReleaseAll();
      if (_win && !_child) await ExportNote.clear();
      if (mounted) setState(() => _phase = _Phase.setup);
    } catch (e) {
      AppLog.error('export', 'Export failed at frame ${_frame + 1}/$_frames: $e'); // win-30
      await MediaBridge.encoderCancel().catchError((_) {});
      await MediaBridge.readerReleaseAll().catchError((_) {});
      // win-56: with a lost graphics context only a new start helps; it goes on by itself.
      final lost = _win && isGraphicsLost(e);
      final tries = widget.remote?.restarts ?? 0;
      if (mounted) {
        setState(() {
          _phase = _Phase.failed;
          _gpuLost = lost;
          _error = lost ? 'The graphics card ran out of memory and stopped drawing for MotionAI ($e)' : '$e';
        });
      }
      if (lost && mounted && (_child || tries < _maxRestarts)) {
        _again = true;
      } else if (_win && !_child) {
        await ExportNote.clear();
      }
    } finally {
      MemoryGuard.exporting = false;
      ExportFreeze.enabled = false;
      ExportFreeze.root = null;
      LayerView.exportSizes = null;
      _sw.stop();
      for (final img in _videoFrames.values) {
        img.dispose();
      }
      _videoFrames = {};
    }
    if (_again) {
      _again = false;
      await _restartApp(tries: (widget.remote?.restarts ?? 0) + 1);
    }
  }

  bool _again = false, _gpuLost = false;
  int _reused = 0; // frames taken from earlier exports

  /// Volume keyframes → (time, gain) points for the audio mixer.
  @override
  Widget build(BuildContext context) {
    final (w, h) = _outSize();
    final logicalW = w / 4, logicalH = h / 4;
    final busy = _phase == _Phase.rendering || _phase == _Phase.finishing;
    return PopScope(
      canPop: !busy || _apart, // win-56: a separate export goes on behind the editor
      child: Scaffold(
        appBar: AppBar(title: const Text('Export video')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // The render target. Shown scaled to fit; captured at full size.
            Expanded(
              child: Center(
                child: FittedBox(
                  child: RepaintBoundary(
                    key: _boundary,
                    child: SizedBox(
                      width: logicalW,
                      height: logicalH,
                      child: FittedBox(
                        fit: BoxFit.fill,
                        child: _hold
                            ? SizedBox(width: comp.width, height: comp.height) // win-51: memory is being freed
                            : CompositionCanvas(project: p, time: _time, videoFrames: _videoFrames),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_phase == _Phase.setup) ..._setup(w, h),
            if (busy) ..._progress(),
            if (_phase == _Phase.done) ..._done(),
            if (_phase == _Phase.failed) ...[
              // win-56: a stopped export must look stopped
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: const Color(0x33FF5252), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.redAccent)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                      _restarting
                          ? 'MotionAI starts again and goes on with the export…'
                          : 'Export stopped at ${(_frame * 100 / _frames).round()} % (${formatTime(_time, comp.fps)})',
                      style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text('$_error', style: const TextStyle(color: Colors.white70)),
                  const SizedBox(height: 6),
                  if (!_restarting)
                    Text(
                        _gpuLost
                            ? 'MotionAI must start again. The finished pieces are kept: the export goes on from there.'
                            : 'The finished pieces are kept: exporting again goes on from there.',
                        style: const TextStyle(color: Colors.white70)),
                ]),
              ),
              const SizedBox(height: 8),
              if (!_restarting)
                Row(children: [
                  if (_win && _gpuLost) ...[
                    FilledButton.icon(onPressed: _restartApp, icon: const Icon(Icons.restart_alt), label: const Text('Start again and go on')),
                    const SizedBox(width: 8),
                  ] else ...[
                    FilledButton.icon(onPressed: widget.remote == null ? _start : _run, icon: const Icon(Icons.play_arrow), label: const Text('Go on')),
                    const SizedBox(width: 8),
                  ],
                  OutlinedButton(onPressed: () => setState(() => _phase = _Phase.setup), child: const Text('Back')),
                ]),
            ],
          ]),
        ),
      ),
    );
  }

  List<Widget> _setupWindows(int w, int h) => [
        Wrap(spacing: 28, runSpacing: 12, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const Text('Resolution', style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              for (final r in [360, 720, 1080, 1440, 2160]) // win-46: 360p = quick low-res preview render
                ChoiceChip(
                  label: Text(r == 2160 ? '4K' : r == 1440 ? '1440p (2K)' : r == 360 ? '360p · quick preview' : '${r}p'),
                  selected: _shortSide == r,
                  onSelected: (_) => setState(() => _shortSide = r),
                ),
            ]),
          ]),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const Text('Frame rate', style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              ChoiceChip(
                label: Text('Project (${ffNum(comp.fps)})'),
                selected: _fpsChoice == null,
                onSelected: (_) => setState(() => _fpsChoice = null),
              ),
              for (final f in const [24.0, 25.0, 30.0, 50.0, 60.0])
                if ((f - comp.fps).abs() > 0.01)
                  ChoiceChip(
                    label: Text('${f.round()}'),
                    selected: _fpsChoice == f,
                    onSelected: (_) => setState(() => _fpsChoice = f),
                  ),
            ]),
          ]),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const Text('Encoder', style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 6),
            DropdownButton<String>(
              value: _encoder == 'auto' || _encoders.contains(_encoder) ? _encoder : 'auto',
              onChanged: (v) => setState(() => _encoder = v ?? 'auto'),
              items: [
                DropdownMenuItem(
                  value: 'auto',
                  child: Text(_encoders.isEmpty ? 'Auto (checking GPU…)' : 'Auto · ${encoderLabel(_encoders.first)}'),
                ),
                for (final e in _encoders) DropdownMenuItem(value: e, child: Text(encoderLabel(e))),
              ],
            ),
            // win-30: why a GPU encoder is missing + re-check without a restart.
            if (_win && _encoders.isNotEmpty) _encoderInfo(),
          ]),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          const Icon(Icons.folder_outlined, size: 18, color: Colors.white54),
          const SizedBox(width: 8),
          Expanded(child: Text(_outDir, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70))),
          TextButton(onPressed: _pickDir, child: const Text('Change folder…')),
        ]),
        Row(children: [
          const Expanded(child: Text('High quality (bigger file)', style: TextStyle(color: Colors.white70))),
          Switch(value: _high, onChanged: (v) => setState(() => _high = v)),
        ]),
        Row(children: [
          const Expanded(
              child: Text('Separate export: the editor stays free, and stays open if the export fails', style: TextStyle(color: Colors.white70))),
          Switch(value: _separate, onChanged: (v) => setState(() => _separate = v)),
        ]),
        Text('$w × $h · ${ffNum(_fps)} fps · ${formatTime(comp.duration, comp.fps)}',
            style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
        if (_error != null && _phase == _Phase.setup) Text(_error!, style: const TextStyle(color: Colors.redAccent)),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(onPressed: _start, icon: const Icon(Icons.movie_creation), label: const Text('Export MP4')),
        ),
      ];

  List<Widget> _setup(int w, int h) => _win ? _setupWindows(w, h) : [
        const Text('Resolution', style: TextStyle(color: Colors.white70)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, children: [
          for (final r in [360, 720, 1080, 2160]) // win-46
            ChoiceChip(
              label: Text(r == 2160 ? '4K' : r == 360 ? '360p · quick preview' : '${r}p'),
              selected: _shortSide == r,
              onSelected: (_) => setState(() => _shortSide = r),
            ),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          const Expanded(child: Text('High quality (bigger file)', style: TextStyle(color: Colors.white70))),
          Switch(value: _high, onChanged: (v) => setState(() => _high = v)),
        ]),
        Text('$w × $h · ${comp.fps.round()} fps · ${formatTime(comp.duration, comp.fps)}',
            style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: _run, icon: const Icon(Icons.movie_creation), label: const Text('Export MP4')),
      ];

  List<Widget> _progress() {
    // v4-ui >>> render progress card: percent, time left, elapsed, speed, frames
    // (same numbers as before: frame counter + the export stopwatch). The card keeps
    // win-30's rule: Cancel has no keyboard focus and asks for confirmation.
    final (w, h) = _outSize();
    return [
      RenderProgressCard(
        frame: _frame + 1,
        frames: _frames,
        elapsed: _sw.elapsed,
        finishing: _phase == _Phase.finishing,
        detail: '$w × $h · ${ffNum(_fps)} fps · ${formatTime(comp.duration, comp.fps)}'
            '${_reused > 0 ? ' · ${(_reused * 100 / _frames).clamp(0, 100).round()} % was already made' : ''}',
        onCancel: _phase == _Phase.rendering ? _confirmCancel : null,
      ),
      if (_apart) ...[
        const SizedBox(height: 10),
        Row(children: [
          OutlinedButton.icon(
              onPressed: () => Navigator.pop(context), icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Keep editing')),
          const SizedBox(width: 10),
          const Expanded(child: Text('The export goes on. Its progress is in the bar at the bottom.', style: TextStyle(color: Colors.white54, fontSize: 12.5))),
        ]),
      ],
    ];
    // <<< v4-ui
  }

  List<Widget> _doneWindows() => [
        Row(children: [
          const Icon(Icons.check_circle, color: Colors.greenAccent),
          const SizedBox(width: 8),
          Expanded(
            child: Text('Saved ${_result ?? ''}${WinMedia.lastEncoder == null ? '' : '  ·  ${encoderLabel(WinMedia.lastEncoder!)}'}'
                '  ·  ${(_sw.elapsedMilliseconds / 1000).round()} s'),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            onPressed: _result == null ? null : () => launchUrl(Uri.file(_result!)),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Play'),
          ),
          OutlinedButton.icon(
            onPressed: _result == null ? null : () => WinTools.showInFolder(_result!),
            icon: const Icon(Icons.folder_open),
            label: const Text('Show in folder'),
          ),
          OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Back to editor')),
        ]),
      ];

  List<Widget> _done() => _win ? _doneWindows() : [
        const Row(children: [
          Icon(Icons.check_circle, color: Colors.greenAccent),
          SizedBox(width: 8),
          Expanded(child: Text('Saved to your Gallery (Movies/MotionAI)')),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          if (_result != null && _result!.startsWith('content://'))
            Expanded(
              child: FilledButton.icon(
                onPressed: () => MediaBridge.share(_result!),
                icon: const Icon(Icons.share),
                label: const Text('Share'),
              ),
            ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Back to editor')),
          ),
        ]),
      ];
}

class _Cancelled implements Exception {}
