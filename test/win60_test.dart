// win-60: one-click looks, scene lock and length, sources, scene templates,
// backups, thumbs, words for what Claude does, curves.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Easing;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/commands/win60_commands.dart';
import 'package:motionai/core/engine/sharpness.dart';
import 'package:motionai/core/model/easing.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/core/presets/scene_pack.dart';
import 'package:motionai/core/presets/templates.dart';
import 'package:motionai/library/asset_library.dart';
import 'package:motionai/library/template_packs.dart';
import 'package:motionai/remote/action_words.dart';
import 'package:motionai/services/project_storage.dart';
import 'package:motionai/services/quick_preview.dart';
import 'package:motionai/services/taste_marks.dart';
import 'package:motionai/state/editor_controller.dart';
import 'package:motionai/ui/editor_screen.dart';
import 'package:motionai/ui/library/template_thumbs.dart';
import 'package:motionai/ui/preview/composition_canvas.dart';
import 'package:motionai/ui/preview/fx/win60_fx.dart';
import 'package:motionai/ui/preview/player_bar.dart';
import 'package:motionai/ui/quick_tools.dart';
import 'package:motionai/ui/theme.dart';
import 'package:motionai/ui/timeline/curve_strip.dart';

class _Mem extends ProjectStorage {
  @override
  Future<void> save(Project p) async {}
  @override
  Future<void> saveVersion(Project p, String why) async {}
}

Project _p([double d = 60]) => Project(id: 'p60', name: 'Film', main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: d));
CommandResult _run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);

/// Two scenes of 10 s with sounds, one voice, markers.
Project _film(String dir) {
  final p = _p(20);
  for (final n in ['man.png', 'pose2.png', 'place.png', 'other.png']) {
    final i = img.Image(width: 80, height: n == 'other.png' ? 120 : (n == 'place.png' ? 45 : 60), numChannels: 4);
    img.fill(i, color: img.ColorRgba8(200, 60, n.length * 20, 255));
    File('$dir/$n').writeAsBytesSync(img.encodePng(i));
    p.media[n] = MediaAsset(id: n, type: MediaType.image, path: '$dir/$n', name: n, width: 80, height: i.height.toDouble());
  }
  for (final n in ['whoosh-soft.wav', 'voice.wav']) {
    File('$dir/$n').writeAsBytesSync(List.filled(200, n.length));
    p.media[n] = MediaAsset(id: n, type: MediaType.audio, path: '$dir/$n', name: n, width: 0, height: 0, duration: n.startsWith('v') ? 18 : 1);
  }
  _run(p, {'op': 'batch', 'commands': [
    for (final (id, name, at) in [('A1', 'A1 Torn strip', 0), ('T5', 'T5 Cover opens', 10)]) ...[
      {'op': 'add_comp', 'id': id, 'name': name, 'duration': 10},
      {'op': 'add_layer', 'in_comp': id, 'type': 'image', 'id': 'bg', 'name': 'REPLACE place', 'media': 'place.png', 'start': 0, 'duration': 10},
      {'op': 'add_layer', 'in_comp': id, 'type': 'image', 'id': 'rim', 'name': 'rim light', 'media': 'man.png', 'fit': 'none', 'start': 0, 'duration': 10},
      {'op': 'add_layer', 'in_comp': id, 'type': 'image', 'id': 'man', 'name': 'REPLACE photo A pose 1', 'media': 'man.png', 'fit': 'none', 'start': 0, 'duration': 10},
      {'op': 'add_layer', 'in_comp': id, 'type': 'image', 'id': 'man2', 'name': 'REPLACE photo A pose 2', 'media': 'pose2.png', 'fit': 'none', 'start': 5, 'duration': 5},
      {'op': 'add_layer', 'in_comp': id, 'type': 'text', 'id': 'nm', 'name': 'REPLACE name', 'text': 'The Fixer', 'start': 0, 'duration': 10},
      {'op': 'add_layer', 'in_comp': id, 'type': 'text', 'id': 'fixed', 'name': 'small print', 'text': 'stays', 'start': 0, 'duration': 10},
      {'op': 'add_layer', 'type': 'comp', 'comp': id, 'id': 'm_$id', 'name': name, 'start': at, 'duration': 10},
      {'op': 'add_layer', 'type': 'audio', 'id': 's_$id', 'media': 'whoosh-soft.wav', 'start': at + 5, 'duration': 1},
      {'op': 'add_marker', 'time': at, 'label': name},
    ],
    {'op': 'add_marker', 'time': 12, 'label': 'a note'},
    {'op': 'add_layer', 'type': 'audio', 'id': 'vo', 'media': 'voice.wav', 'start': 0, 'duration': 18},
  ]});
  return p;
}

void main() {
  late Directory tmp;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('win60');
    TasteMarks.instance.reset();
    TasteMarks.folder = () async => Directory('${tmp.path}/taste');
    MyLook.saved = null;
  });
  tearDown(() {
    AssetLibrary.setShared(null);
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('one click', () {
    test('glow behind and running light: on, changed, off', () {
      final p = _p();
      _run(p, {'op': 'add_layer', 'type': 'solid', 'id': 'a', 'color': '#223344', 'start': 0, 'duration': 5});
      _run(p, {'op': 'glow_behind', 'layer': 'a', 'color': '#1E9BC0'});
      final l = p.main.requireLayer('a');
      expect(l.effects.single.type, 'aura');
      expect(l.effects.single.params['color']!.staticValue, [0x1E, 0x9B, 0xC0]);
      _run(p, {'op': 'glow_behind', 'layer': 'a', 'amount': 30});
      expect(l.effects.length, 1, reason: 'a second time changes it');
      expect(p.main.requireLayer('a').effects.single.params['amount']!.staticValue, [30.0]);
      _run(p, {'op': 'edge_light', 'layers': ['a']});
      expect([for (final e in p.main.requireLayer('a').effects) e.type], ['aura', 'edge_light']);
      _run(p, {'op': 'glow_behind', 'layer': 'a', 'remove': true});
      expect([for (final e in p.main.requireLayer('a').effects) e.type], ['edge_light']);
      expect(() => _run(p, {'op': 'glow_behind'}), throwsA(isA<CommandError>()));
    });

    test('the light goes round at an even speed', () {
      const w = 1600.0, h = 400.0;
      double x(double q) => math.cos(edgeAngle(q, w, h));
      double y(double q) => math.sin(edgeAngle(q, w, h));
      expect(x(0), lessThan(0));
      expect(y(0), lessThan(0)); // top left
      expect(edgeAngle(0.2, w, h), closeTo(-math.pi / 2, 1e-6)); // middle of the top: 800 of 4000
      expect(edgeAngle(0.45, w, h), closeTo(0, 1e-6)); // middle of the right side
      expect(edgeAngle(1.2, w, h), closeTo(edgeAngle(0.2, w, h), 1e-9));
      expect(edgeAngle(-0.8, w, h), closeTo(edgeAngle(0.2, w, h), 1e-9));
    });

    testWidgets('both paint on shapes, texts, pictures and scenes', (tester) async {
      final p = _film(tmp.path);
      _run(p, {'op': 'add_layer', 'type': 'shape', 'kind': 'star', 'id': 'st', 'width': 300, 'height': 200, 'fill': '#FFFFFF', 'start': 0, 'duration': 10});
      _run(p, {'op': 'add_layer', 'type': 'text', 'id': 'tx', 'text': 'Glow', 'start': 0, 'duration': 10});
      _run(p, {'op': 'glow_behind', 'layers': ['st', 'tx', 'm_A1']});
      _run(p, {'op': 'edge_light', 'layers': ['st', 'tx', 'm_A1'], 'speed': -0.4});
      for (final t in [0.0, 0.4, 3.3]) {
        for (final draft in [true, false]) {
          await tester.pumpWidget(MaterialApp(home: FittedBox(child: CompositionCanvas(project: p, time: t, draft: draft, playing: draft))));
          await tester.pump(const Duration(milliseconds: 20));
          expect(tester.takeException(), isNull, reason: '$t $draft');
        }
      }
      await tester.pumpWidget(const SizedBox());
    });

    test('my look: by role, for a scene, learned from a layer', () {
      final p = _film(tmp.path);
      p.editCompId = 'A1';
      final a = p.comps['A1']!;
      expect(MyLook.roleOf(a, a.requireLayer('bg')), 'background');
      expect(MyLook.roleOf(a, a.requireLayer('man')), 'hero');
      expect(MyLook.roleOf(a, a.requireLayer('nm')), 'text');
      _run(p, {'op': 'my_look', 'scene': true});
      expect([for (final e in p.comps['A1']!.requireLayer('bg').effects) e.type], ['blur', 'color', 'duotone']);
      expect(p.comps['A1']!.layers.expand((l) => l.effects).where((e) => e.type == 'aura').length, 1);
      expect(p.comps['A1']!.requireLayer('nm').text!.fontFamily, 'Playfair Display');
      _run(p, {'op': 'my_look', 'scene': true});
      expect(p.comps['A1']!.requireLayer('bg').effects.length, 3, reason: 'not twice');
      _run(p, {'op': 'set_effect_param', 'layer': 'bg', 'effect': p.comps['A1']!.requireLayer('bg').effects.last.id, 'param': 'light', 'value': '#D9B283'});
      MyLook.saved = MyLook.learn(p.comps['A1']!, [p.comps['A1']!.requireLayer('bg')]);
      p.editCompId = 'T5';
      _run(p, {'op': 'my_look', 'layers': ['bg']});
      expect(p.comps['T5']!.requireLayer('bg').effects.last.params['light']!.staticValue, [0xD9, 0xB2, 0x83]);
    });
  });

  group('scenes', () {
    test('a locked scene stays as it is, with the comps inside it', () {
      final p = _film(tmp.path);
      _run(p, {'op': 'lock_scene', 'layer': 'm_A1'});
      final before = jsonEncode(p.comps['A1']!.toJson());
      for (final c in <Map<String, dynamic>>[
        {'op': 'update_layer', 'in_comp': 'A1', 'layer': 'nm', 'text': 'x'},
        {'op': 'batch', 'in_comp': 'A1', 'commands': [{'op': 'remove_layer', 'layer': 'nm'}]},
        {'op': 'remove_layer', 'layer': 'm_A1'},
        {'op': 'set_property', 'layer': 'm_A1', 'prop': 'opacity', 'value': 10},
        {'op': 'fit_scene', 'layer': 'm_A1', 'duration': 5},
      ]) {
        expect(() => _run(p, c), throwsA(isA<CommandError>().having((e) => e.message, 'message', contains('locked'))), reason: '$c');
      }
      expect(jsonEncode(p.comps['A1']!.toJson()), before);
      _run(p, {'op': 'update_layer', 'layer': 'm_A1', 'start': 1}); // it may still be moved
      _run(p, {'op': 'update_layer', 'in_comp': 'T5', 'layer': 'nm', 'text': 'x'}); // others are free
      final back = Project.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
      expect(back.comps['A1']!.locked, isTrue);
      _run(p, {'op': 'unlock_scene', 'layer': 'm_A1'});
      _run(p, {'op': 'update_layer', 'in_comp': 'A1', 'layer': 'nm', 'text': 'x'});
    });

    test('a scene fits a length: its sounds go along, the voice stays, the rest moves up', () {
      final p = _film(tmp.path);
      _run(p, {'op': 'fit_scene', 'layer': 'm_A1', 'duration': 8});
      final c = p.main;
      expect(c.requireLayer('m_A1').duration, closeTo(8, 1e-9));
      expect(c.requireLayer('m_A1').speed, closeTo(1.25, 1e-9));
      expect(c.requireLayer('s_A1').start, closeTo(4, 1e-9));
      expect(c.requireLayer('s_A1').speed, 1);
      expect(c.requireLayer('m_T5').start, closeTo(8, 1e-9));
      expect(c.requireLayer('s_T5').start, closeTo(13, 1e-9));
      expect(c.requireLayer('vo').start, 0);
      expect([for (final m in c.markers) m.time], [0, 8, 10]);
      expect(c.duration, closeTo(18, 1e-9));
      _run(p, {'op': 'fit_scene', 'layer': 'm_A1', 'duration': 10});
      expect(c.requireLayer('m_A1').speed, closeTo(1, 1e-9));
      expect(p.main.requireLayer('s_A1').start, closeTo(5, 1e-9));
      expect(() => _run(p, {'op': 'fit_scene', 'layer': 'm_A1', 'duration': 100}), throwsA(isA<CommandError>()));
    });

    test('sources and credits', () {
      final p = _film(tmp.path);
      _run(p, {'op': 'add_source', 'text': 'The Daily Harbour, 1961', 'layer': 'm_A1'});
      final s = p.main.layers.firstWhere((l) => l.name == 'SOURCE');
      expect(s.text!.text, 'Source: The Daily Harbour, 1961');
      expect((s.start, s.duration), (0, 10));
      p.media['place.png']!.description = 'Newsreel, archive.org, public domain';
      _run(p, {'op': 'add_layer', 'in_comp': 'T5', 'type': 'text', 'id': 'src', 'text': 'Source: your source name', 'start': 0, 'duration': 3});
      expect(Win60Commands.credits(p), ['The Daily Harbour, 1961', 'Newsreel, archive.org, public domain']);
      final r = _run(p, {'op': 'credits_list', 'add': true});
      expect(r.log, contains('The Daily Harbour, 1961'));
      expect(p.main.layers.any((l) => l.name == 'Credits' && l.start >= 19.9), isTrue);
      expect(p.main.duration, greaterThan(24));
    });

    test('pictures stretched beyond their size are found', () {
      final p = _film(tmp.path);
      final a = p.comps['A1']!;
      final soft = Sharpness.of(p, a);
      expect(soft['bg'], greaterThan(10)); // 80 px over 1920
      expect(soft.containsKey('man'), isFalse);
      _run(p, {'op': 'set_property', 'in_comp': 'A1', 'layer': 'man', 'prop': 'scale', 'value': [180, 180, 100]});
      expect(Sharpness.of(p, p.comps['A1']!)['man'], closeTo(1.8, 0.02));
    });
  });

  group('scene templates', () {
    test('marked parts become templates with fields; into another project, filled', () async {
      final p = _film(tmp.path);
      final ts = ScenePack.fromMarkers(p);
      expect([for (final t in ts) t.name], ['Torn strip', 'Cover opens']);
      final t = ts.first;
      expect(t.id, 'pack_a1');
      expect([for (final s in t.slots) (s.key, s.kind)], [('photo_1', 'media'), ('photo_2', 'media'), ('photo_3', 'media'), ('text_1', 'text')]);
      expect(t.layers.length, 3, reason: 'the scene, its sound and the voice that starts with it');

      final lib = await AssetLibrary.open(Directory('${tmp.path}/lib'));
      AssetLibrary.setShared(lib);
      final (ok, failed) = await TemplatePacks.storeProject(lib, p);
      expect(failed, isEmpty);
      expect(ok.length, 2);
      expect(File('${tmp.path}/lib/templates/pack_a1.json').existsSync(), isTrue);
      await lib.save();
      expect(lib.indexFile.readAsStringSync(), isNot(contains('pack_a1')), reason: 'big ones have their own file');

      // A fresh start of the app finds them; the first project may be gone.
      final again = await AssetLibrary.open(Directory('${tmp.path}/lib'));
      AssetLibrary.setShared(again);
      final kept = [for (final j in again.index.templates) SceneTemplate.fromJson(j)];
      expect([for (final x in kept) x.id], ['pack_a1', 'pack_t5']);
      final man = kept.first.slots.firstWhere((s) => s.label == 'Photo A pose 1');
      expect('${man.initial}', startsWith('lib:'));
      expect(TemplateThumbs.scratch(kept.first, _p()), isNotNull);

      final q = _p(5);
      q.media['mine'] = MediaAsset(id: 'mine', type: MediaType.image, path: '${tmp.path}/other.png', name: 'mine', width: 80, height: 120);
      final store = _Files(tmp);
      final ready = await TemplatePacks.resolve(q, store, kept.first);
      final r = SceneTemplates.insert(q, ready, start: 3, values: {man.key: 'mine', 'text_1': 'Bond'});
      final scene = q.main.requireLayer(r.createdIds.first);
      expect(scene.start, 3);
      expect(q.main.duration, greaterThanOrEqualTo(13));
      final inside = q.comps[scene.compId]!;
      expect(inside.requireLayer('nm').text!.text, 'Bond');
      expect(inside.requireLayer('fixed').text!.text, 'stays');
      expect(inside.requireLayer('man').mediaId, 'mine');
      expect(inside.requireLayer('rim').mediaId, 'mine', reason: 'its light follows the new picture');
      expect(inside.requireLayer('man2').mediaId, 'mine', reason: 'a pose that was not changed shows the new person too');
      expect(inside.requireLayer('bg').mediaId, isNot('mine'));
      expect(File(q.media[inside.requireLayer('bg').mediaId]!.path).existsSync(), isTrue);
      // Twice in one project: two scenes of their own.
      final r2 = SceneTemplates.insert(q, ready, start: 20, values: {});
      expect(q.main.requireLayer(r2.createdIds.first).compId, isNot(scene.compId));
      expect(q.comps[q.main.requireLayer(r2.createdIds.first).compId]!.requireLayer('nm').text!.text, 'The Fixer');
    });

    test('a pack file is taken in once', () async {
      final p = _film(tmp.path);
      final d = Directory('${tmp.path}/packs')..createSync();
      File('${d.path}/a.json').writeAsStringSync(jsonEncode({'category': 'Mohitflix', 'project': p.toJson()}));
      File('${d.path}/broken.json').writeAsStringSync('{');
      final lib = await AssetLibrary.open(Directory('${tmp.path}/lib2'));
      expect((await TemplatePacks.installNew(library: lib, from: d)).length, 2);
      expect(await TemplatePacks.installNew(library: lib, from: d), isEmpty);
    });

    test('a pack can name a project on this computer', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path);
      final p = _film(tmp.path);
      final own = File('${tmp.path}/motionai/projects/${p.id}.json')..createSync(recursive: true);
      own.writeAsStringSync(jsonEncode(p.toJson()));
      final d = Directory('${tmp.path}/packs2')..createSync();
      File('${d.path}/mohitflix.json').writeAsStringSync(jsonEncode({'category': 'Mohitflix', 'project': p.id}));
      final lib = await AssetLibrary.open(Directory('${tmp.path}/lib3'));
      expect((await TemplatePacks.installNew(library: lib, from: d)).length, 2);
      expect(await TemplatePacks.installNew(library: lib, from: d), isEmpty);
      own.writeAsStringSync('${jsonEncode(p.toJson())}\n');
      expect((await TemplatePacks.installNew(library: lib, from: d)).length, 2, reason: 'the project was changed');
    });
  });

  group('nothing is lost', () {
    test('an empty project does not go over a full one', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path);
      final s = ProjectStorage();
      final p = _film(tmp.path);
      await s.save(p);
      final f = File('${tmp.path}/motionai/projects/p60.json');
      final full = f.readAsStringSync();
      expect(Directory('${tmp.path}/MotionAI_Backups').listSync(recursive: true).whereType<File>().length, 1);
      p.main.layers.clear();
      p.comps.clear();
      await s.save(p);
      expect(f.readAsStringSync(), full);
      expect(s.keptFull.value, {'p60'});
      expect(ProjectStorage.contentOf(jsonDecode(await s.savedJson('p60')) as Map<String, dynamic>), greaterThan(5));
      await s.allowEmpty(p);
      expect(s.keptFull.value, isEmpty);
      expect(ProjectStorage.contentOf(jsonDecode(f.readAsStringSync()) as Map<String, dynamic>), 0);
      expect((await s.versions(p)).map((v) => v.label), contains('full before it was emptied'));
      final n = _p()..id = 'new';
      await s.save(n); // a new one may be empty
      expect(File('${tmp.path}/motionai/projects/new.json').existsSync(), isTrue);
    });
  });

  group('thumbs', () {
    test('kept in one place; the last word counts; readable', () async {
      final p = _film(tmp.path);
      await TasteMarks.instance.add(TasteMark.of(p, p.main, 2, 5, true));
      await TasteMarks.instance.add(TasteMark.of(p, p.main, 12, 14, true));
      await TasteMarks.instance.add(TasteMark.of(p, p.main, 12.1, 14.2, false));
      final all = TasteMarks.instance.of(p, p.main);
      expect([for (final m in all) m.good], [true, false]);
      expect(all.last.scene, 'T5 Cover opens');
      expect(all.last.shown, contains('T5 Cover opens'));
      final md = File('${tmp.path}/taste/taste.md').readAsStringSync();
      expect(md, contains('A1 Torn strip, 0:02.0–0:05.0'));
      TasteMarks.instance.reset();
      await TasteMarks.instance.load();
      expect(TasteMarks.instance.all.length, 2);
    });

    testWidgets('held while it plays', (tester) async {
      await tester.runAsync(TasteMarks.instance.load);
      final c = EditorController(_film(tmp.path), _Mem())..attachTicker(tester);
      addTearDown(c.dispose);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(width: 900, child: PlayerBar(c: c)))));
      final g = await tester.startGesture(tester.getCenter(find.byIcon(Icons.thumb_down_alt_rounded)));
      await tester.pump();
      expect(c.playing, isTrue);
      expect(c.markFrom, 0);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));
      await g.up();
      await tester.pump();
      expect(c.playing, isFalse);
      expect(c.markFrom, isNull);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      final m = TasteMarks.instance.all.single;
      expect(m.good, isFalse);
      expect(m.to - m.from, closeTo(3, 0.3));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpWidget(const SizedBox());
    });
  });

  test('what Claude does, in words', () {
    final p = _film(tmp.path);
    expect(ActionWords.of('run_commands', {'commands': [
      {'op': 'batch', 'in_comp': 'T5', 'commands': [{'op': 'add_layer', 'type': 'image'}, {'op': 'add_layer', 'type': 'solid'}, {'op': 'set_keyframe'}]},
    ]}, p), 'Adding 2 layers, setting a movement in “T5 Cover opens”');
    expect(ActionWords.of('run_commands', {'say': 'लाल धागा लगा रहा हूँ', 'commands': const []}), 'लाल धागा लगा रहा हूँ');
    expect(ActionWords.of('preview_shot', {'from': 72, 'to': 84}), 'Looking at the pictures 1:12–1:24');
    expect(ActionWords.of('some_new_tool', const {}), 'Some new tool');
  });

  test('curves and the short preview', () {
    for (final (name, ease, tip) in CurveStrip.curves) {
      expect(Easing.parse(ease).transform(1), closeTo(ease == 'hold' ? 1 : 1, 0.02), reason: name);
      expect(tip, isNotEmpty);
    }
    final s = Easing.parse('s_curve');
    expect(s.transform(0.5), closeTo(0.5, 0.01));
    expect(s.transform(0.2), lessThan(0.1));
    expect(Easing.parse('arrive_drift').transform(0.25), greaterThan(0.8));
    expect(QuickPreview.around(10, 60), (9.5, 17.5));
    expect(QuickPreview.around(59, 60), (52, 60));
    expect(QuickPreview.around(1, 4), (0, 4));
  });

  testWidgets('the editor with all of it: buttons, menu, look', (tester) async {
    tester.view.physicalSize = const Size(1600, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: MA.theme(), home: EditorScreen(project: _film(tmp.path), storage: _Mem())));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    final c = tester.widgetList<PlayerBar>(find.byType(PlayerBar)).first.c;
    c.select('m_A1');
    await tester.pump();
    expect(find.byType(QuickToolsBar), findsOneWidget);
    await tester.tap(find.text('Glow behind it'));
    await tester.pump();
    expect(c.comp.requireLayer('m_A1').effects.single.type, 'aura');
    await tester.ensureVisible(find.text('I like this scene: lock it'));
    await tester.tap(find.text('I like this scene: lock it'));
    await tester.pump();
    expect(c.project.comps['A1']!.locked, isTrue);
    expect(find.text('Unlock this scene'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9)); // on Windows the graphics memory query waits up to 8 s
  });
}

class _Files extends _Mem {
  final Directory d;
  _Files(this.d);
  @override
  Future<String> mediaDir() async => (await Directory('${d.path}/media').create()).path;
}
