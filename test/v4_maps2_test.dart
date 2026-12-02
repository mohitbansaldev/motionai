// v4-maps2: Nitish Rajput-style geo layers: flag fills + edge glow, 3D charts
// and big texts on the map, flowing routes, front lines, painted / relief styles.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/ai/command_spec.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/geo/geo_projection.dart';
import 'package:motionai/core/geo/geo_spec.dart';
import 'package:motionai/core/geo/geo_styles.dart';
import 'package:motionai/core/model/layer.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/core/presets/world_map.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';
import 'package:motionai/ui/preview/fx/maps2_geo_painter.dart';

Project project() => Project(id: 'p', name: 'Geo', main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: 10));

CommandResult run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);

// A rough box around Kalat (Balochistan), [lon, lat].
const kalat = [
  [65.0, 27.5],
  [67.5, 27.5],
  [67.5, 30.0],
  [65.0, 30.0],
];

Map<String, dynamic> fullMap() => {
      'op': 'add_geo', 'id': 'm', 'focus': 'India', 'style': 'parchment_painted',
      'highlight': [
        {'code': 'India', 'flag': true, 'edge_glow': '#FFD23F', 'extrude': 14},
        {'code': 'Nepal', 'flag': 'Pakistan'},
        {'code': 'Bhutan', 'edge_glow': '#00E5FF'},
      ],
      'regions': [
        {'points': kalat, 'flag': 'Pakistan', 'edge_glow': '#FFFFFF', 'label': 'Kalat'},
        {'points': kalat, 'dashed': true},
      ],
      'routes': [
        {'points': [[77.2, 28.6], [88.4, 22.6]], 'flow': 1.5, 'arrow': false, 'comet': false, 'glow': 80, 'from': 0, 'to': 0.4},
        {'points': [[74.0, 34.5], [77.0, 35.5], [79.5, 34.0]], 'front': true, 'width': 8, 'from': 0, 'to': 0.4},
      ],
      'charts': [
        {'lon': 77.2, 'lat': 28.6, 'kind': 'pie', 'values': [45, 30, 25], 'labels': ['A', 'B', 'C'], 'colors': ['#E2B65D', '#C8452E'], 'from': 0.4, 'to': 1},
        {'at': [72.8, 19.0], 'kind': 'bar', 'values': [3, 7, 5], 'labels': ['2019', '2021', '2023'], 'height': 160, 'from': 0, 'to': 0.6},
        {'lon': 88.4, 'lat': 22.6, 'kind': 'column', 'values': [12, 4], 'size': 120, 'from': 0, 'to': 1},
      ],
      'texts': [
        {'lon': 65, 'lat': 15, 'text': 'Sea Route', 'size': 90, 'rotate': -18, 'spacing': 0.3, 'color': '#2A170A', 'from': 0, 'to': 0.5},
        {'lon': 88, 'lat': 15, 'text': 'Bay of Bengal', 'ref_zoom': 4, 'from': 0, 'to': 1},
      ],
      'reveal': {'start': 0, 'duration': 2},
    };

void main() {
  setUpAll(() => WorldMap.load(File('assets/world_countries.json').readAsStringSync()));

  group('spec', () {
    test('new keys are kept; JSON round trip and copy keep the signature', () {
      final p = project();
      run(p, fullMap());
      final g = p.main.requireLayer('m').geo!;
      expect(g.highlights[0].flag, isTrue);
      expect(g.highlights[0].flagCode, isNull);
      expect(g.highlights[0].edgeGlow, 0xFFFFD23F);
      expect(g.highlights[1].flag, isTrue);
      expect(g.highlights[1].flagCode, 'Pakistan');
      expect(g.highlights[2].flag, isFalse);
      expect(g.regions.first.flag, 'Pakistan');
      expect(g.regions.first.edgeGlow, 0xFFFFFFFF);
      expect(g.regions.last.flag, isNull);
      expect(g.routes.first.flow, 1.5);
      expect(g.routes.first.front, isFalse);
      expect(g.routes.last.front, isTrue);
      expect(g.routes.last.flow, 0);
      expect(g.charts.map((c) => c.kind), ['pie', 'bar', 'column']);
      expect(g.charts[0].values, [45, 30, 25]);
      expect(g.charts[0].colorAt(0), 0xFFE2B65D);
      expect(g.charts[0].colorAt(2), GeoChart.palette[2]); // falls back to the palette
      expect(g.charts[1].lon, 72.8);
      expect(g.charts[1].height, 160);
      expect(g.charts[2].height, isNull);
      expect(g.texts.first.text, 'Sea Route');
      expect(g.texts.first.rotate, -18);
      expect(g.texts.first.color, 0xFF2A170A);
      expect(g.texts.last.refZoom, 4);
      expect(g.texts.last.color, isNull);
      expect(g.animated, isTrue);

      final back = Layer.fromJson(jsonDecode(jsonEncode(p.main.requireLayer('m').toJson())) as Map<String, dynamic>).geo!;
      expect(back.signature, g.signature);
      expect(back.charts.length, 3);
      expect(back.texts.length, 2);
      expect(back.highlights[1].flagCode, 'Pakistan');
      expect(back.regions.first.flag, 'Pakistan');
      expect(back.routes.first.flow, 1.5);
      expect(back.routes.last.front, isTrue);

      final copy = g.copy();
      expect(copy.signature, g.signature);
      copy.charts.first.values[0] = 99;
      copy.texts.first.text = 'Changed';
      expect(g.charts.first.values[0], 45, reason: 'copy() is deep');
      expect(g.texts.first.text, 'Sea Route');
    });

    test('every new field changes the signature', () {
      GeoSpec make() => GeoSpec.fromJson(GeoSpec.fromJson({
            'highlights': [{'code': 'India'}],
            'regions': [{'points': kalat}],
            'routes': [{'points': [[0, 0], [10, 10]]}],
            'charts': [{'lon': 1, 'lat': 2, 'values': [1, 2]}],
            'texts': [{'lon': 1, 'lat': 2, 'text': 'A'}],
          }).toJson());
      final base = make().signature;
      expect(make().signature, base);
      expect(make().animated, isFalse);
      final edits = <String, void Function(GeoSpec)>{
        'flag': (g) => g.highlights.first.flag = true,
        'flagCode': (g) => g.highlights.first.flagCode = 'Nepal',
        'edgeGlow': (g) => g.highlights.first.edgeGlow = 0xFF00FF00,
        'region flag': (g) => g.regions.first.flag = 'India',
        'region edgeGlow': (g) => g.regions.first.edgeGlow = 0xFF00FF00,
        'flow': (g) => g.routes.first.flow = 2,
        'front': (g) => g.routes.first.front = true,
        'chart kind': (g) => g.charts.first.kind = 'bar',
        'chart value': (g) => g.charts.first.values[1] = 5,
        'chart colour': (g) => g.charts.first.colors.add(0xFF112233),
        'chart label': (g) => g.charts.first.labels.add('x'),
        'chart size': (g) => g.charts.first.size = 300,
        'chart height': (g) => g.charts.first.height = 40,
        'chart window': (g) => g.charts.first.to = 0.9,
        'text': (g) => g.texts.first.text = 'B',
        'text size': (g) => g.texts.first.size = 100,
        'text colour': (g) => g.texts.first.color = 0xFF112233,
        'text rotate': (g) => g.texts.first.rotate = 30,
        'text spacing': (g) => g.texts.first.spacing = 0.5,
        'text ref zoom': (g) => g.texts.first.refZoom = 3,
        'no charts': (g) => g.charts.clear(),
        'no texts': (g) => g.texts.clear(),
      };
      for (final e in edits.entries) {
        final g = make();
        e.value(g);
        expect(g.signature, isNot(base), reason: e.key);
      }
      final flowing = make()..routes.first.flow = 1;
      expect(flowing.animated, isTrue);
      final waving = make()..highlights.first.flag = true;
      expect(waving.animated, isTrue);
    });

    test('flow: true means speed 1; bad charts and texts are rejected atomically', () {
      expect(GeoRoute.fromJson({'points': [[0, 0], [1, 1]], 'flow': true}).flow, 1);
      expect(GeoRoute.fromJson({'points': [[0, 0], [1, 1]]}).flow, 0);
      final p = project();
      run(p, {'op': 'add_geo', 'id': 'm'});
      final bad = <Map<String, dynamic>>[
        {'charts': [{'lon': 1, 'lat': 2, 'kind': 'donut', 'values': [1]}]},
        {'charts': [{'lon': 1, 'lat': 2, 'values': []}]},
        {'charts': [{'lon': 1, 'lat': 2, 'values': [0, 0]}]},
        {'charts': [{'lon': 1, 'lat': 2, 'values': [1, -2]}]},
        {'charts': [{'values': [1, 2]}]},
        {'charts': ['pie']},
        {'texts': [{'lon': 1, 'lat': 2}]},
        {'texts': [{'text': 'No place'}]},
      ];
      for (final b in bad) {
        expect(() => run(p, {'op': 'update_geo', 'layer': 'm', ...b}), throwsA(isA<CommandError>()), reason: '$b');
      }
      expect(p.main.requireLayer('m').geo!.charts, isEmpty);
      expect(p.main.requireLayer('m').geo!.texts, isEmpty);
      run(p, {'op': 'update_geo', 'layer': 'm', 'texts': [{'at': [70, 20], 'text': 'OK'}]});
      expect(p.main.requireLayer('m').geo!.texts.single.lon, 70);
    });
  });

  group('styles + flags', () {
    test('the three new styles exist with their aliases', () {
      expect(GeoStyles.byId('parchment_painted').texture, 'parchment');
      expect(GeoStyles.byId('parchment').id, 'parchment_painted');
      expect(GeoStyles.byId('painted').id, 'parchment_painted');
      expect(GeoStyles.byId('relief_light').texture, 'relief');
      expect(GeoStyles.byId('relief_dark').texture, 'relief');
      expect(GeoStyles.byId('Relief Dark').id, 'relief_dark');
      expect(GeoStyles.byId('parchment_painted').landEdgeWidth, greaterThan(0));
      expect(GeoStyles.byId('relief').id, 'satellite', reason: 'the old alias is unchanged');
      expect(GeoStyles.ids.toSet().length, GeoStyles.ids.length, reason: 'style ids are unique');
    });

    test('flags resolve from the highlight, another country, or nothing', () {
      final india = WorldMap.find('India')!;
      expect(Maps2Geo.flagFor(GeoHighlight('India', flag: true), india)!.code, 'IN');
      expect(Maps2Geo.flagFor(GeoHighlight('India'), india), isNull);
      expect(Maps2Geo.flagFor(GeoHighlight('India', flag: true, flagCode: 'Pakistan'), india)!.code, 'PK');
      expect(Maps2Geo.findFlag('IND')!.code, 'IN');
      expect(Maps2Geo.findFlag('Atlantis'), isNull);
    });

    test('the flag box takes the mainland and near islands, not far ones', () {
      final m = Maps2Geo(GeoSpec(), GeoStyles.all.first, GeoView('equirectangular', 1920, 1080, 0, 0, 1), 1, 0, true);
      final path = Path()
        ..addRect(const Rect.fromLTRB(900, 500, 920, 520)) // far island
        ..addRect(const Rect.fromLTRB(0, 0, 200, 100)) // mainland
        ..addRect(const Rect.fromLTRB(210, 20, 230, 40)); // near island
      final b = m.flagBox(path);
      expect(b.left, closeTo(0, 1e-3));
      expect(b.top, closeTo(0, 1e-3));
      expect(b.right, closeTo(230, 1e-3));
      expect(b.bottom, closeTo(100, 1e-3));
    });
  });

  testWidgets('flags, charts, texts, flow and front lines paint on every projection', (tester) async {
    final p = project();
    run(p, fullMap());
    for (final st in ['parchment_painted', 'relief_light', 'relief_dark', 'dark_political']) {
      for (final pr in GeoProjections.all) {
        run(p, {'op': 'update_geo', 'layer': 'm', 'style': st, 'projection': pr});
        for (final t in [0.4, 1.0, 3.0]) {
          await tester.pumpWidget(Directionality(
            textDirection: TextDirection.ltr,
            child: Center(child: FittedBox(child: CompositionCanvas(project: p, time: t, draft: true))),
          ));
          expect(tester.takeException(), isNull, reason: '$st / $pr / $t');
        }
      }
    }
  });

  testWidgets('relief and parchment paint zoomed far in and far out (not draft)', (tester) async {
    final p = project();
    run(p, {'op': 'add_geo', 'id': 'm', 'style': 'relief_light', 'center': [78, 22], 'zoom': 0.4, 'highlight': [{'code': 'India', 'flag': true}]});
    for (final st in ['relief_light', 'parchment_painted']) {
      for (final pr in GeoProjections.all) {
        for (final z in [0.4, 3.0, 60.0]) {
          run(p, {'op': 'update_geo', 'layer': 'm', 'style': st, 'projection': pr, 'zoom': z});
          await tester.pumpWidget(Directionality(
            textDirection: TextDirection.ltr,
            child: Center(child: FittedBox(child: CompositionCanvas(project: p, time: 1.0))),
          ));
          expect(tester.takeException(), isNull, reason: '$st / $pr / $z');
        }
      }
    }
  });

  test('the new keys are documented in the command spec', () {
    for (final k in ['charts?:', 'texts?:', 'flow?:', 'front?:', 'edge_glow', 'flag?:', 'parchment_painted', 'relief_light', 'relief_dark', 'ref_zoom']) {
      expect(commandSpec, contains(k), reason: k);
    }
    for (final st in GeoStyles.ids) {
      expect(commandSpec, contains(st), reason: st);
    }
  });
}
