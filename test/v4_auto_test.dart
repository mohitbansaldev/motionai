// v4-auto: auto_sound_design (SFX on real motion), script_to_slots (one empty
// scene precomp per voice-over line), align_to_words (layer starts on spoken
// words) and AudioPeaks (waveform data).
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:motionai/ai/command_spec.dart';
import 'package:motionai/audio/audio_cache.dart';
import 'package:motionai/audio/auto_mix.dart';
import 'package:motionai/audio/auto_peaks.dart';
import 'package:motionai/audio/auto_sound_design.dart';
import 'package:motionai/audio/sfx_library.dart';
import 'package:motionai/audio/wav.dart';
import 'package:motionai/core/commands/auto_commands.dart';
import 'package:motionai/core/commands/edit_commands.dart';
import 'package:motionai/core/model/layer.dart';
import 'package:motionai/core/model/project.dart';
import 'package:motionai/director/sfx.dart';

Project project({double duration = 10}) =>
    Project(id: 'p', name: 'Auto', main: Composition(id: 'main', name: 'Main', width: 1920, height: 1080, fps: 30, duration: duration));

CommandResult run(Project p, Map<String, dynamic> c) => EditCommands.runAtomic(p, c);

void solid(Project p, String id, {String? name, double? size, String? inComp, double duration = 10}) => run(p, {
      'op': 'add_layer', 'type': 'solid', 'id': id, 'name': name ?? id, 'start': 0, 'duration': duration,
      if (size != null) 'width': size,
      if (size != null) 'height': size,
      if (inComp != null) 'in_comp': inComp,
    });

void key(Project p, String id, String prop, double t, List<double> v, {String? ease, String? inComp}) => run(p, {
      'op': 'set_keyframe', 'target': id, 'prop': prop, 'time': t, 'value': v,
      if (ease != null) 'ease': ease,
      if (inComp != null) 'in_comp': inComp,
    });

/// A slide across the frame from [t] to [t] + [d].
void slide(Project p, String id, double t, {double d = 0.5, String? inComp}) {
  key(p, id, 'position', t, [-960, 540, 0], inComp: inComp);
  key(p, id, 'position', t + d, [960, 540, 0], inComp: inComp);
}

List<Layer> audio(Project p) => [for (final l in p.main.layers) if (l.type == LayerType.audio) l]..sort((a, b) => a.start.compareTo(b.start));

String mediaName(Project p, Layer l) => p.media[l.mediaId]!.name;

/// Composition time of the sound's peak.
double peakOf(Project p, Layer l) => l.start + Sfx.peak(SfxLibrary.kindOf(p.media[l.mediaId]!)!) - l.sourceIn;

void main() {
  late Directory tmp;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('motionai_auto_test');
    SfxLibrary.dir = tmp.path;
  });
  tearDown(() {
    AudioCache.clear();
    AudioPeaks.clear();
    SfxLibrary.dir = null;
    try {
      tmp.deleteSync(recursive: true);
    } on FileSystemException {
      // ignore
    }
  });

  group('auto_sound_design', () {
    test('a real move gets one soft whoosh, a few frames early and well under the voice', () {
      final p = project();
      solid(p, 'card', name: 'Card');
      slide(p, 'card', 1.0);
      final r = run(p, {'op': 'auto_sound_design', 'ambience': false});
      final a = audio(p);
      expect(a, hasLength(1));
      expect(a.single.id, startsWith('asd1_'));
      expect(mediaName(p, a.single), 'SFX whoosh');
      // The peak sits in the first half of the move (mid-move minus the lead).
      expect(peakOf(p, a.single), greaterThan(1.0));
      expect(peakOf(p, a.single), lessThan(1.3));
      final vol = a.single.prop(Props.volume).staticValue[0];
      expect(vol, greaterThan(0));
      expect(vol, lessThan(AutoMix.volumeFor(SfxLibrary.lufs('whoosh'), const MixTargets().sfx)));
      expect(AutoMix.roleOf(p, a.single), 'sfx');
      expect(r.log.any((l) => l.contains('"Card"') && l.contains('whoosh')), isTrue, reason: 'the log says what and why');
      expect(r.log.last, contains('1 sound(s)'));
    });

    test('a slow drift gets nothing', () {
      final p = project();
      solid(p, 'photo');
      key(p, 'photo', 'scale', 0, [100, 100, 100]);
      key(p, 'photo', 'scale', 5, [112, 112, 100]);
      final r = run(p, {'op': 'auto_sound_design', 'ambience': false});
      expect(audio(p), isEmpty);
      expect(r.log.last, contains('0 sound(s)'));
    });

    test('a fast move that lands and holds is an impact on the landing', () {
      final p = project();
      solid(p, 'title');
      key(p, 'title', 'position', 2.0, [960, -600, 0], ease: 'ease_in');
      key(p, 'title', 'position', 2.3, [960, 540, 0]);
      run(p, {'op': 'auto_sound_design', 'ambience': false});
      final a = audio(p);
      expect(a, hasLength(1));
      expect(['SFX pop', 'SFX hit', 'SFX sub_drop'], contains(mediaName(p, a.single)));
      expect(peakOf(p, a.single), closeTo(2.3, 0.06));
    });

    test('restraint: only the most important movement in a window', () {
      final p = project();
      solid(p, 'big', name: 'Big');
      solid(p, 'small', name: 'Small', size: 200);
      slide(p, 'big', 1.0);
      slide(p, 'small', 1.1);
      final events = AutoSoundDesign.scan(p, p.main);
      expect(events, hasLength(2));
      final picked = AutoSoundDesign.pick(events);
      expect(picked.single.source, 'big');
      final r = run(p, {'op': 'auto_sound_design', 'ambience': false});
      expect(audio(p), hasLength(1));
      expect(r.log.last, contains('1 of 2'));
    });

    test('repeats are varied: other kinds, other takes', () {
      final p = project();
      solid(p, 'card');
      for (final t in [1.0, 5.0]) {
        key(p, 'card', 'position', t, [-960, 540, 0]);
        key(p, 'card', 'position', t + 0.5, [960, 540, 0]);
        key(p, 'card', 'position', t + 2.0, [960, 540, 0]);
        key(p, 'card', 'position', t + 2.5, [-960, 540, 0]);
      }
      run(p, {'op': 'auto_sound_design', 'ambience': false});
      final a = audio(p);
      expect(a, hasLength(4));
      for (int i = 1; i < a.length; i++) {
        expect(a[i].mediaId, isNot(a[i - 1].mediaId), reason: 'two in a row never sound the same');
      }
      expect(a.map((l) => l.mediaId).toSet(), hasLength(4));
      final take = p.media['sfx_whoosh_v1'];
      expect(take, isNotNull);
      expect(File(take!.path).existsSync(), isTrue);
      expect(SfxLibrary.kindOf(take), 'whoosh');
      expect(a.every((l) => AutoMix.roleOf(p, l) == 'sfx'), isTrue);
    });

    test('paper, marker, ticks and shutter for what they belong to', () {
      final p = project();
      run(p, {'op': 'add_layer', 'type': 'shape', 'id': 'line', 'name': 'Underline', 'start': 0, 'duration': 10});
      key(p, 'line', 'trim', 1.0, [0, 0]);
      key(p, 'line', 'trim', 1.8, [0, 100]);
      run(p, {'op': 'add_layer', 'type': 'text', 'id': 'num', 'text': '0', 'start': 0, 'duration': 10});
      p.main.requireLayer('num').text!.counter = CounterSpec(from: 0, to: 100, start: 3, duration: 1.6);
      solid(p, 'fl', name: 'Flash');
      key(p, 'fl', 'opacity', 5.94, [0]);
      key(p, 'fl', 'opacity', 6.0, [100]);
      key(p, 'fl', 'opacity', 6.28, [0]);
      solid(p, 'art', name: 'Article page');
      slide(p, 'art', 8.0);

      final families = AutoSoundDesign.scan(p, p.main).map((e) => e.family).toList();
      expect(families, ['draw', 'tick', 'shutter', 'paper']);

      run(p, {'op': 'auto_sound_design', 'ambience': false});
      final a = audio(p);
      final names = a.map((l) => mediaName(p, l)).toList();
      expect(names.toSet(), {'SFX marker', 'SFX tick', 'SFX shutter', 'SFX paper'});
      expect(names.where((n) => n == 'SFX tick'), hasLength(4));
      final marker = a.firstWhere((l) => mediaName(p, l) == 'SFX marker');
      expect(marker.start, closeTo(0.9, 0.02), reason: 'starts with the stroke, three frames early');
      final shutter = a.firstWhere((l) => mediaName(p, l) == 'SFX shutter');
      expect(peakOf(p, shutter), closeTo(6.0, 0.05));
      final ticks = a.where((l) => mediaName(p, l) == 'SFX tick').toList();
      expect(ticks.first.start, greaterThan(2.9));
      expect(ticks.last.start, lessThan(4.6));
    });

    test('nested comps are read through the comp layer time mapping; one bed per scene', () {
      final p = project();
      run(p, {'op': 'add_comp', 'id': 'scene', 'name': 'Scene', 'duration': 4});
      solid(p, 'card', inComp: 'scene', duration: 4);
      slide(p, 'card', 1.0, inComp: 'scene');
      run(p, {'op': 'add_layer', 'type': 'comp', 'comp': 'scene', 'id': 'sc', 'start': 5});
      final e = AutoSoundDesign.scan(p, p.main).single;
      expect(e.source, 'sc/card');
      expect(e.time, greaterThan(6.0));
      expect(e.time, lessThan(6.5));

      run(p, {'op': 'auto_sound_design'});
      final a = audio(p);
      final whoosh = a.firstWhere((l) => mediaName(p, l) == 'SFX whoosh');
      expect(peakOf(p, whoosh), greaterThan(6.0));
      expect(peakOf(p, whoosh), lessThan(6.4));
      final bed = p.main.requireLayer('asd1_amb0_0');
      expect(AutoMix.roleOf(p, bed), 'ambience');
      expect(bed.start, closeTo(4.8, 0.01), reason: 'J-cut: the bed starts before the scene');
      expect(bed.end, closeTo(9.0, 0.01));
      expect(a.where((l) => AutoMix.roleOf(p, l) == 'ambience'), hasLength(1));
      final quietest = AutoMix.volumeFor(SfxLibrary.lufs('room_tone'), const MixTargets().ambience);
      expect(bed.prop(Props.volume).keyframes.map((k) => k.value[0]).reduce((x, y) => x > y ? x : y), lessThan(quietest));
    });

    test('running it again adds nothing; replace redoes its own layers; dry_run only logs', () {
      final p = project();
      solid(p, 'card');
      slide(p, 'card', 1.0);
      final before = ProjectSnapshot.take(p);
      final dry = run(p, {'op': 'auto_sound_design', 'dry_run': true});
      expect(ProjectSnapshot.take(p), before);
      expect(dry.log.length, greaterThan(1));

      run(p, {'op': 'auto_sound_design'});
      final first = audio(p).map((l) => l.id).toList();
      expect(first, isNotEmpty);
      run(p, {'op': 'auto_sound_design'});
      expect(audio(p).map((l) => l.id).toList(), first);

      run(p, {'op': 'auto_sound_design', 'replace': true, 'intensity': 'rich'});
      final again = audio(p);
      expect(again, hasLength(first.length));
      expect(again.every((l) => l.id.startsWith('asd2_')), isTrue);
      expect(again.every((l) => AutoCommands.autoId.hasMatch(l.id)), isTrue);
    });

    test('a hand-placed sound on the move is respected', () {
      final p = project();
      solid(p, 'card');
      slide(p, 'card', 1.0);
      run(p, {'op': 'add_sfx', 'kind': 'swoosh_short', 'time': 1.2, 'id': 'mine'});
      run(p, {'op': 'auto_sound_design', 'ambience': false});
      expect(audio(p).map((l) => l.id), ['mine']);
    });

    test('bad input is rejected and changes nothing', () {
      final p = project();
      solid(p, 'card');
      slide(p, 'card', 1.0);
      final before = ProjectSnapshot.take(p);
      expect(() => run(p, {'op': 'auto_sound_design', 'intensity': 'loud'}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'auto_sound_design', 'from': 5, 'to': 2}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'auto_sound_design', 'ambience': 'kazoo'}), throwsA(isA<CommandError>()));
      expect(ProjectSnapshot.take(p), before);
    });

    test('tick offsets slow down into the final number', () {
      final o = AutoSoundDesign.tickOffsets(5);
      expect(o, hasLength(5));
      for (int i = 1; i < o.length; i++) {
        expect(o[i], greaterThan(o[i - 1]));
      }
      expect(o.first, greaterThan(0));
      expect(o.last, lessThan(1));
      expect(o[4] - o[3], greaterThan(o[1] - o[0]));
    });
  });

  group('script_to_slots', () {
    const lines = [
      {'text': 'North Korea closed its borders in 2020', 'start': 0.0, 'end': 3.2},
      {'text': 'Nobody could leave', 'start': 3.5, 'end': 5.0},
      {'text': 'Then everything changed', 'start': 9.0, 'end': 11.0},
    ];

    test('one named, timed, empty precomp per line on the main timeline', () {
      final p = project();
      final r = run(p, {'op': 'script_to_slots', 'lines': lines, 'style': 'nr_doc'});
      final l1 = p.main.requireLayer('slot_L1');
      expect(l1.type, LayerType.comp);
      expect(l1.compId, 'slot_L1');
      expect(l1.name, startsWith('L1 · North Korea'));
      expect(l1.start, 0);
      expect(l1.end, closeTo(3.5, 1e-6), reason: 'runs to the next line: no dead air');
      expect(p.comps['slot_L1']!.layers, isEmpty);
      expect(p.comps['slot_L1']!.duration, closeTo(3.5, 1e-6));
      expect(p.comps['slot_L1']!.name, l1.name);
      final l2 = p.main.requireLayer('slot_L2');
      expect(l2.name, 'L2 · Nobody could leave');
      expect(l2.start, 3.5);
      expect(l2.end, closeTo(5.0, 1e-6), reason: 'a long pause is not filled');
      expect(p.main.requireLayer('slot_L3').start, 9.0);
      expect(p.main.duration, greaterThanOrEqualTo(11.0));
      expect(r.createdIds, containsAll(['slot_L1', 'slot_L2', 'slot_L3']));
      expect(r.log.last, contains('"slots"'));
      expect(r.log.last, contains('nr_doc'));
    });

    test('never overwrites existing slots', () {
      final p = project();
      run(p, {'op': 'script_to_slots', 'lines': lines});
      solid(p, 'bg', inComp: 'slot_L1', duration: 3);
      run(p, {'op': 'update_layer', 'layer': 'slot_L2', 'name': 'L2 · my own name'});
      final r = run(p, {
        'op': 'script_to_slots',
        'lines': [
          ...lines,
          {'text': 'The end', 'start': 11.0, 'end': 12.0},
        ],
      });
      expect(p.comps['slot_L1']!.layers.map((l) => l.id), ['bg']);
      expect(p.main.requireLayer('slot_L2').name, 'L2 · my own name');
      expect(p.main.requireLayer('slot_L4').name, 'L4 · The end');
      expect(p.main.layers.where((l) => l.type == LayerType.comp), hasLength(4));
      expect(r.createdIds, isNot(contains('slot_L1')));
      expect(r.log.any((l) => l.contains('L1 already has a slot')), isTrue);
    });

    test('lines without times follow each other; bad input is rejected', () {
      final p = project();
      run(p, {
        'op': 'script_to_slots',
        'lines': ['First line here', 'Second line here'],
      });
      final a = p.main.requireLayer('slot_L1'), b = p.main.requireLayer('slot_L2');
      expect(a.start, 0);
      expect(b.start, closeTo(a.end, 1e-6));
      expect(AutoCommands.slotName(12, ''), 'L12');
      expect(AutoCommands.slotName(12, 'एक दो तीन चार पांच'), 'L12 · एक दो तीन चार…');
      final before = ProjectSnapshot.take(p);
      expect(() => run(p, {'op': 'script_to_slots'}), throwsA(isA<CommandError>()));
      expect(
          () => run(p, {
                'op': 'script_to_slots',
                'lines': [
                  {'text': 'x', 'start': 20.0, 'end': 19.0, 'n': 9},
                ],
              }),
          throwsA(isA<CommandError>()));
      expect(ProjectSnapshot.take(p), before);
    });
  });

  group('align_to_words', () {
    const words = [
      {'word': 'North', 'start': 1.0, 'end': 1.3},
      {'word': 'Korea,', 'start': 1.3, 'end': 1.8},
      {'word': 'closed', 'start': 2.0, 'end': 2.4},
      {'word': 'Korea', 'start': 4.0, 'end': 4.4},
      {'word': 'कोरिया', 'start': 6.0, 'end': 6.5},
    ];

    test('layer starts land on the spoken word, minus the lead; keyframes move along', () {
      final p = project();
      for (final id in ['a', 'b', 'c', 'd']) {
        solid(p, id, duration: 2);
      }
      key(p, 'a', 'opacity', 0.5, [100]);
      final r = run(p, {
        'op': 'align_to_words',
        'words': words,
        'layers': [
          {'id': 'a', 'word': 'korea'},
          {'id': 'b', 'word': 'Korea', 'occurrence': 2, 'lead': 0},
          {'id': 'c', 'word': 'north korea'},
          {'id': 'd', 'word': 'कोरिया', 'lead': 0},
        ],
      });
      final a = p.main.requireLayer('a');
      expect(a.start, closeTo(1.2, 1e-6));
      expect(a.duration, 2);
      expect(a.prop(Props.opacity).keyframes.single.time, closeTo(1.7, 1e-6));
      expect(p.main.requireLayer('b').start, closeTo(4.0, 1e-6));
      expect(p.main.requireLayer('c').start, closeTo(0.9, 1e-6));
      expect(p.main.requireLayer('d').start, closeTo(6.0, 1e-6));
      expect(r.log.last, contains('moved 4 of 4'));
    });

    test('lines without word timings are spread over the line; lead_frames and keep_end', () {
      final p = project(duration: 20);
      solid(p, 'a', duration: 15);
      run(p, {
        'op': 'align_to_words',
        'lines': [
          {'text': 'alpha beta gamma', 'start': 10.0, 'end': 13.0},
        ],
        'layers': [
          {'id': 'a', 'word': 'gamma'},
        ],
        'lead_frames': 3,
        'keep_end': true,
      });
      final a = p.main.requireLayer('a');
      expect(a.start, greaterThan(11.0));
      expect(a.start, lessThan(12.9));
      expect(a.end, closeTo(15.0, 1e-6));
    });

    test('a word that is not spoken leaves the layer alone (or fails when strict)', () {
      final p = project();
      solid(p, 'a', duration: 2);
      final cmd = {
        'op': 'align_to_words',
        'words': words,
        'layers': [
          {'id': 'a', 'word': 'zebra'},
        ],
      };
      final r = run(p, cmd);
      expect(p.main.requireLayer('a').start, 0);
      expect(r.log.any((l) => l.contains('not spoken')), isTrue);
      expect(() => run(p, {...cmd, 'strict': true}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'align_to_words', 'words': words, 'layers': [{'id': 'nope', 'word': 'Korea'}]}), throwsA(isA<CommandError>()));
      expect(() => run(p, {'op': 'align_to_words', 'words': [], 'layers': [{'id': 'a', 'word': 'Korea'}]}), throwsA(isA<CommandError>()));
    });

    test('inside a slot, main-timeline word times are mapped into the slot', () {
      final p = project();
      run(p, {
        'op': 'script_to_slots',
        'lines': [
          {'text': 'North Korea closed', 'start': 0.0, 'end': 3.5},
          {'text': 'Nobody could leave', 'start': 3.5, 'end': 6.0},
        ],
      });
      solid(p, 'x', inComp: 'slot_L2', duration: 1);
      run(p, {
        'op': 'align_to_words',
        'in_comp': 'slot_L2',
        'lead': 0,
        'words': [
          {'word': 'leave', 'start': 4.5, 'end': 4.9},
        ],
        'layers': [
          {'id': 'x', 'word': 'leave'},
        ],
      });
      expect(p.comps['slot_L2']!.requireLayer('x').start, closeTo(1.0, 1e-6));
    });
  });

  group('AudioPeaks', () {
    test('min / max per bucket, and columns for a painter', () {
      const sr = 1000;
      final x = Float32List(sr);
      for (int i = 500; i < sr; i++) {
        x[i] = i.isEven ? 0.5 : -0.5;
      }
      final peaks = AudioPeaks.compute(x, sr, perSecond: 100);
      expect(peaks.length, 100);
      expect(peaks.duration, closeTo(1.0, 1e-9));
      expect(peaks.amplitude(10), 0);
      expect(peaks.amplitude(80), closeTo(0.5, 1e-6));
      expect(peaks.amplitude(-1), 0);
      expect(peaks.peak, closeTo(0.5, 1e-6));
      final cols = peaks.columns(0, 1, 10);
      expect(cols, hasLength(20));
      expect(cols[0], 0);
      expect(cols[1], 0);
      expect(cols[18], closeTo(-0.5, 1e-6));
      expect(cols[19], closeTo(0.5, 1e-6));
      expect(peaks.columns(2, 3, 4).every((v) => v == 0), isTrue, reason: 'past the end is silent');
      expect(peaks.columns(0, 1, 0), isEmpty);
      expect(AudioPeaks.compute(Float32List(0), sr).length, 0);
    });

    test('WAV files are read once and cached', () async {
      const sr = 8000;
      final x = Float32List(sr * 2);
      for (int i = sr; i < x.length; i++) {
        x[i] = i.isEven ? 0.5 : -0.5;
      }
      final f = File('${tmp.path}${Platform.pathSeparator}voice.wav')..writeAsBytesSync(Wav.encode([x], sr));
      final m = MediaAsset(id: 'vo', type: MediaType.audio, path: f.path, name: 'voice', width: 0, height: 0, duration: 2);
      expect(AudioPeaks.cached(m), isNull);
      final peaks = AudioPeaks.loadWavSync(m);
      expect(peaks, isNotNull);
      expect(peaks!.duration, closeTo(2.0, 1e-3));
      expect(peaks.amplitude(50), 0);
      expect(peaks.amplitude(150), closeTo(0.5, 1e-3));
      expect(identical(AudioPeaks.cached(m), peaks), isTrue);
      expect(identical(await AudioPeaks.load(m), peaks), isTrue);

      AudioPeaks.clear();
      expect(AudioPeaks.cached(m), isNull);
      final loaded = await AudioPeaks.load(m);
      expect(loaded, isNotNull);
      expect(loaded!.length, 200);
      expect(identical(AudioPeaks.cached(m), loaded), isTrue);

      final other = MediaAsset(id: 'mp3', type: MediaType.audio, path: '${tmp.path}${Platform.pathSeparator}missing.mp3', name: 'x', width: 0, height: 0);
      expect(AudioPeaks.loadWavSync(other), isNull);
    });

    test('generated SFX have a waveform', () {
      final p = project();
      final a = SfxLibrary.ensureSync(p, 'tick');
      final peaks = AudioPeaks.loadWavSync(a)!;
      expect(peaks.duration, closeTo(Sfx.length('tick'), 0.01));
      expect(peaks.peak, greaterThan(0.5));
    });
  });

  test('ops are registered and documented', () {
    for (final op in AutoCommands.ops) {
      expect(EditCommands.ops, contains(op));
      expect(commandSpec, contains('$op {'), reason: op);
    }
  });
}
