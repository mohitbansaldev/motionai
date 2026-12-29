import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../audio/pcm_source.dart';
import 'win_tools.dart';

/// win-51: mp3 / m4a / mp4… → mono PCM with the bundled FFmpeg. Without it
/// only WAV files had a waveform or could be measured on Windows.
class FfmpegPcmSource implements PcmSource {
  const FfmpegPcmSource();

  @override
  Future<PcmBuffer?> load(String path, {int sampleRate = 22050, double sourceIn = 0, double duration = 0}) async {
    if (!File(path).existsSync()) return null;
    try {
      final p = await Process.start(WinTools.ffmpeg, [
        '-v', 'error', '-nostdin',
        if (sourceIn > 0) ...['-ss', sourceIn.toStringAsFixed(3)],
        if (duration > 0) ...['-t', duration.toStringAsFixed(3)],
        '-i', path,
        '-vn', '-ac', '1', '-ar', '$sampleRate', '-f', 's16le', '-',
      ]);
      unawaited(p.stderr.drain<void>());
      final b = BytesBuilder(copy: false);
      await for (final chunk in p.stdout) {
        b.add(chunk);
      }
      if (await p.exitCode != 0 && b.length == 0) return null;
      final bytes = b.takeBytes();
      final d = ByteData.sublistView(bytes);
      final out = Float32List(bytes.length ~/ 2);
      for (int i = 0; i < out.length; i++) {
        out[i] = d.getInt16(i * 2, Endian.little) / 32768;
      }
      return PcmBuffer(out, sampleRate);
    } on ProcessException {
      return null;
    }
  }
}
