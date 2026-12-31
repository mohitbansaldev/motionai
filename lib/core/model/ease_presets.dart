import 'easing.dart';

/// v4-anim: named cubic-bezier ease presets (After Effects "speed graph"
/// shapes most editors re-draw by hand). Accepted wherever an ease name is
/// parsed (`Easing.parse` / `Easing.fromJson`); stored as a plain bezier, so
/// older builds read the project unchanged.
class EasePresets {
  /// name → [x1, y1, x2, y2].
  static const Map<String, List<double>> curves = {
    // settle softly (the default documentary move)
    'smooth_out': [0.22, 1.0, 0.36, 1.0],
    'smooth_in': [0.64, 0.0, 0.78, 0.0],
    'smooth_in_out': [0.65, 0.0, 0.35, 1.0],
    'sine_in_out': [0.37, 0.0, 0.63, 1.0],
    'quart_out': [0.25, 1.0, 0.5, 1.0],
    'circ_out': [0.0, 0.55, 0.45, 1.0],
    // fast, decisive
    'expo_out': [0.16, 1.0, 0.3, 1.0],
    'expo_in': [0.7, 0.0, 0.84, 0.0],
    'expo_in_out': [0.87, 0.0, 0.13, 1.0],
    'snap': [0.05, 0.9, 0.1, 1.0],
    'whip': [0.9, 0.0, 0.1, 1.0],
    // overshoot / anticipation
    'overshoot_soft': [0.34, 1.3, 0.64, 1.0],
    'overshoot': [0.34, 1.56, 0.64, 1.0],
    'back_out_soft': [0.25, 1.25, 0.5, 1.0],
    'anticipate': [0.36, 0.0, 0.66, -0.56],
    'anticipate_overshoot': [0.68, -0.6, 0.32, 1.6],
    // win-60: S curves, from a gentle one to a hard one
    's_soft': [0.45, 0.05, 0.55, 0.95],
    's_curve': [0.7, 0.0, 0.3, 1.0],
    's_strong': [0.85, 0.0, 0.15, 1.0],
    's_late': [0.8, 0.0, 0.45, 1.0],
    's_early': [0.55, 0.0, 0.2, 1.0],
    'arrive_drift': [0.08, 0.82, 0.17, 1.0],
    // long drifts
    'drift': [0.4, 0.0, 0.2, 1.0],
    'decelerate': [0.0, 0.0, 0.2, 1.0],
    'accelerate': [0.4, 0.0, 1.0, 1.0],
  };

  static List<String> get names => curves.keys.toList();

  static String _norm(String name) => name.replaceAll('_', '').replaceAll('-', '').replaceAll(' ', '').toLowerCase();

  /// The preset called [name] ("expo_out", "expoOut", "expo-out"), or null.
  static Easing? find(String name) {
    final n = _norm(name);
    for (final e in curves.entries) {
      if (_norm(e.key) == n) {
        final c = e.value;
        return Easing.bezierCurve(c[0], c[1], c[2], c[3]);
      }
    }
    return null;
  }
}
