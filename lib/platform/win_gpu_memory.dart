import 'dart:io';

/// win-56: graphics memory MotionAI itself uses, from Windows' own counters
/// (the numbers Task Manager shows). Null where Windows has none.
class WinGpuMemory {
  static bool _off = false;

  static Future<int?> megabytes() async {
    if (!Platform.isWindows || _off) return null;
    try {
      final r = await Process.run('typeperf', ['\\GPU Process Memory(pid_${pid}_*)\\Dedicated Usage', '-sc', '1']).timeout(const Duration(seconds: 8));
      final mb = parse('${r.stdout}');
      if (mb == null) _off = true; // no such counter (or another language): stop asking
      return mb;
    } catch (_) {
      _off = true;
      return null;
    }
  }

  /// Sum of the values in typeperf's CSV line, in MB.
  static int? parse(String csv) {
    for (final line in csv.split(RegExp(r'[\r\n]+'))) {
      final cells = [for (final m in RegExp(r'"([^"]*)"').allMatches(line)) m.group(1)!];
      if (cells.length < 2 || !RegExp(r'^\d').hasMatch(cells.first)) continue;
      final values = [for (final c in cells.skip(1)) double.tryParse(c.trim().replaceAll(',', '.'))];
      if (values.every((v) => v == null)) continue;
      return (values.fold<double>(0, (a, v) => a + (v ?? 0)) / (1 << 20)).round();
    }
    return null;
  }
}
