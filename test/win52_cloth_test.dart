import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/core/presets/flags.dart';
import 'package:motionai/ui/preview/fx/cloth.dart';

void main() {
  test('cloth folds travel, and stay still at a pole', () {
    const c = ClothWind();
    expect(Cloth.at(0.4, 0.5, 0, c).$1, isNot(closeTo(Cloth.at(0.4, 0.5, 0.4, c).$1, 1e-3)));
    expect(Cloth.at(0, 0.5, 0.3, const ClothWind(pole: true)).$1, 0);
    expect(Flags.find('USSR')?.name, 'Soviet Union');
  });

  testWidgets('waving flags (picture)', (tester) async {
    await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      canvas.drawColor(const Color(0xFF10242A), BlendMode.src);
      var i = 0;
      for (final n in ['Cuba', 'USA', 'Soviet Union', 'India']) {
        for (final t in [0.0, 0.5]) {
          Cloth.paint(canvas, Cloth.flag(Flags.find(n)!), Rect.fromLTWH(30.0 + (i % 2) * 500, 30.0 + (i ~/ 2) * 300, 440, 250), t,
              const ClothWind(wave: 60, folds: 3, light: 72));
          i++;
        }
      }
      final img = await rec.endRecording().toImage(1000, 1230);
      final png = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      expect(png.length, greaterThan(20000));
      final dir = Directory('test/shots')..createSync(recursive: true);
      File('${dir.path}/cloth.png').writeAsBytesSync(png);
    });
  });
}
