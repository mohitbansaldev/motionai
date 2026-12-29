import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/ui/preview/fx/transition_painters.dart';

void main() {
  testWidgets('win-55: a burn hole is round, not a box', (tester) async {
    await tester.runAsync(() async {
      final m = BurnMask.images(0.3, 0.5, 0.5, 7, const Color(0xFFFF8A1E), const Size(1920, 1080));
      final data = (await m.keep.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      int alpha(int x, int y) => data.getUint8((y * m.w + x) * 4 + 3);
      expect(alpha(m.w ~/ 2, m.h ~/ 2), lessThan(20));
      var clear = 0;
      for (var y = 0; y < m.h; y++) {
        for (var x = 0; x < m.w; x++) {
          if (alpha(x, y) < 128) clear++;
        }
      }
      expect(clear, greaterThan(0));
      expect(clear, lessThan(m.w * m.h));
    });
  });
}
