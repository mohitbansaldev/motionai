import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../../audio/auto_mix.dart';
import '../../audio/auto_sound_design.dart';
import '../../audio/sfx_library.dart';
import '../../captions/caption_track.dart';
import '../../director/cue_classifier.dart';
import '../../director/sfx.dart';
import '../engine/precomp.dart';
import '../model/layer.dart';
import '../model/project.dart';
import 'edit_commands.dart';

/// v4-auto: speed-of-work automation. Called from [EditCommands] by a hook
/// marked `v4-auto`; every op expands into ordinary edit commands, so each is
/// one undo step.
///
///   auto_sound_design {from?, to?, intensity?: subtle|normal|rich, replace?: false, ambience?, lead_frames?, level?, window?, dry_run?}
///     — sound effects on the real motion of the open comp (and its nested comps).
///   script_to_slots {lines: [{text, start?, end?, n?}], style?, fill?: true}
///     — one empty, named scene precomp per voice-over line on the main timeline.
///   align_to_words {layers: [{id, word, occurrence?, after?, lead?}], lines | words | captions, lead?, lead_frames?, keep_end?, strict?}
///     — moves layer starts onto spoken words.
class AutoCommands {
  static const ops = ['auto_sound_design', 'script_to_slots', 'align_to_words'];

  static void run(Project p, Map<String, dynamic> c, double now, CommandResult r, void Function(Map<String, dynamic>) exec) {
    switch (c['op']) {
      case 'auto_sound_design':
        _soundDesign(p, c, r, exec);
        return;
      case 'script_to_slots':
        _slots(p, c, r, exec);
        return;
      case 'align_to_words':
        _align(p, c, r, exec);
        return;
    }
    throw CommandError('Unknown auto op ${c['op']}');
  }

  // ---------------------------------------------------- auto_sound_design

  /// Layers this op made earlier: ids `asd<run>_…`.
  static final autoId = RegExp(r'^asd(\d+)_');

  /// Kinds whose synth uses noise, so another seed gives another take.
  static const _seeded = ['whoosh', 'powder_whoosh', 'swoosh_long', 'swoosh_short', 'paper', 'marker', 'hit', 'pop', 'shutter'];

  /// Small level changes (dB) so a repeated sound is never an exact copy.
  static const _wobble = [0.0, -1.5, 1.0, -0.8, 0.6, -2.0];

  static void _soundDesign(Project p, Map<String, dynamic> c, CommandResult r, void Function(Map<String, dynamic>) exec) {
    final comp = p.editComp;
    final intensity = '${c['intensity'] ?? 'normal'}';
    if (!AutoSoundDesign.intensities.contains(intensity)) {
      throw CommandError('auto_sound_design "intensity" must be ${AutoSoundDesign.intensities.join(', ')}');
    }
    final tune = SoundDesignTuning.of(intensity);
    final from = math.max(0.0, _num(c, 'from') ?? 0.0);
    final to = math.min(comp.duration, _num(c, 'to') ?? comp.duration);
    if (to - from < 0.1) throw CommandError('auto_sound_design: "to" must be after "from" (comp length ${comp.duration} s)');
    final replace = c['replace'] == true, dry = c['dry_run'] == true;
    final frame = comp.frameDuration;
    final lead = (_num(c, 'lead_frames') ?? 3.0).clamp(0.0, 12.0).toDouble() * frame;
    final level = tune.levelDb + (_num(c, 'level') ?? 0.0);
    final window = math.max(0.1, _num(c, 'window') ?? tune.window);

    // Earlier runs: replace them, or work around them.
    var run = 1;
    final gone = <String>{};
    for (final l in comp.layers) {
      final m = autoId.firstMatch(l.id);
      if (m == null) continue;
      run = math.max(run, (int.tryParse(m.group(1)!) ?? 0) + 1);
      if (replace && l.start < to && l.end > from) gone.add(l.id);
    }
    if (!dry) {
      for (final id in gone) {
        exec({'op': 'remove_layer', 'layer': id});
      }
    }
    final pre = 'asd$run';

    // Sounds already on the timeline (by hand or from an earlier run).
    final taken = <double>[];
    final beds = <(double, double)>[];
    for (final l in comp.layers) {
      if (l.type != LayerType.audio || gone.contains(l.id)) continue;
      final m = l.mediaId == null ? null : p.media[l.mediaId];
      final k = m == null ? null : SfxLibrary.kindOf(m);
      if (k == null) continue;
      if (Sfx.isBed(k)) {
        beds.add((l.start, l.end));
      } else {
        taken.add(l.start + Sfx.peak(k) - l.sourceIn);
      }
    }

    final events = AutoSoundDesign.scan(p, comp, tuning: tune);
    final inRange = events.where((e) => e.time >= from - 1e-6 && e.time <= to + 1e-6).length;
    final picked = AutoSoundDesign.pick(events, window: window, from: from, to: to, taken: taken);

    double target(String family) => (AutoSoundDesign.targets[family] ?? -30.0) + level;
    String at(double t) => '${t.toStringAsFixed(2)} s';

    void oneShot(String kind, int variant, double time, double db, String id, String why, {double? duration}) {
      final t = math.max(0.0, time);
      final vol = AutoMix.volumeFor(SfxLibrary.lufs(kind), db);
      r.log.add('${at(t)}  $kind  ${db.toStringAsFixed(1)} LUFS (volume $vol) — $why');
      if (dry) return;
      if (variant == 0 || !_seeded.contains(kind)) {
        exec({'op': 'add_sfx', 'kind': kind, 'time': t, 'volume': vol, 'id': id, if (duration != null) 'duration': duration});
        return;
      }
      // Another take of the same sound (other noise seed); placed like add_sfx: the peak lands on [t].
      final a = _variant(p, kind, variant);
      final pk = Sfx.peak(kind);
      final start = math.max(0.0, t - pk);
      final skip = math.max(0.0, pk - t);
      final len = math.min(a.duration, duration ?? a.duration) - skip;
      if (len <= 0.01) return;
      exec({
        'op': 'add_layer', 'type': 'audio', 'media': a.id, 'id': id, 'name': SfxLibrary.nameFor(kind),
        'start': start, 'duration': len, if (skip > 0) 'source_in': skip, 'index': 1 << 20,
      });
      exec({'op': 'set_property', 'target': id, 'prop': 'volume', 'value': vol});
    }

    final lastKind = <String, String>{};
    final uses = <String, int>{};
    var n = 0, placed = 0;
    for (final e in picked) {
      final kind = _kindFor(e, tune, lastKind[e.family]);
      lastKind[e.family] = kind;
      final k = uses[kind] ?? 0;
      uses[kind] = k + 1;
      final db = target(e.family) + _wobble[k % _wobble.length];
      final id = '${pre}_s${n++}';
      final why = '${e.why} [${e.source}]';
      switch (e.family) {
        case 'tick':
          final count = math.max(2, math.min(tune.ticks, (e.span / 0.15).floor()));
          final offs = AutoSoundDesign.tickOffsets(count);
          for (int i = 0; i < count; i++) {
            // Quieter while it runs, a touch louder on the final number.
            oneShot('tick', 0, e.time + offs[i] * e.span - frame, target('tick') + (i == count - 1 ? 1.0 : (i.isOdd ? -2.0 : -1.0)), '${id}t$i',
                i == 0 ? why : 'tick ${i + 1}/$count');
            placed++;
          }
          break;
        case 'draw':
          // The stroke's sound starts with (a little before) the stroke.
          oneShot(kind, k % 3, e.time + Sfx.peak(kind) - lead, db, id, why, duration: e.span < 0.45 ? 0.4 : null);
          placed++;
          break;
        case 'impact':
        case 'shutter':
          oneShot(kind, k % 3, e.time - math.min(lead, frame), db, id, why);
          placed++;
          break;
        case 'paper':
          oneShot(kind, k % 3, e.time - lead, db, id, why);
          placed++;
          if (tune.stack) {
            // Rich: whoosh + texture.
            oneShot('powder_whoosh', (k + 1) % 3, e.time - lead, target('whoosh') - 4, '${id}w', 'soft air under the paper');
            placed++;
          }
          break;
        default:
          oneShot(kind, k % 3, e.time - lead, db, id, why);
          placed++;
      }
    }

    // One ambience bed per scene, lowest of all, starting a little early (J-cut).
    var bedCount = 0;
    final amb = c['ambience'];
    if (amb != false) {
      final byName = amb == 'by_name';
      String? fixed;
      if (amb is String && !byName) {
        fixed = AutoMix.bedForMood(amb);
        if (fixed == null) throw CommandError('auto_sound_design "ambience": no bed for "$amb". Beds: ${Sfx.beds.join(', ')}; or "by_name", or false');
      }
      final scenes = <(double, double, String)>[];
      final slots = [
        for (final l in comp.layers)
          if (l.type == LayerType.comp && l.visible && l.duration >= 1.5) l,
      ]..sort((a, b) => a.start.compareTo(b.start));
      var cursor = from;
      for (final l in slots) {
        final s = math.max(l.start, cursor), e = math.min(l.end, to);
        if (e - s < 1.5) continue;
        scenes.add((s, e, l.name));
        cursor = e;
      }
      if (scenes.isEmpty) scenes.add((from, to, comp.name));
      for (final (s0, s1, name) in scenes) {
        final kind = fixed ?? (byName ? AutoMix.bedForMood(name) : null) ?? 'room_tone';
        final start = math.max(0.0, s0 - lead * 2);
        if (beds.any((b) => b.$1 < s1 && b.$2 > start)) {
          r.log.add('${at(start)}  no bed for "$name": it already has ambience');
          continue;
        }
        final db = target('ambience');
        final vol = AutoMix.volumeFor(SfxLibrary.lufs(kind), db);
        r.log.add('${at(start)}  $kind bed to ${at(s1)}  ${db.toStringAsFixed(1)} LUFS (volume $vol) — scene "$name"');
        final tag = '${pre}_amb${bedCount++}';
        if (dry) continue;
        final media = _ensure(p, kind);
        for (final cmd in AutoMix.ambience(p, [(start, s1, kind)], {kind: media.id}, tag: tag, fade: 0.8, volume: vol)) {
          exec(cmd);
        }
      }
    }

    r.log.add('auto_sound_design ($intensity${dry ? ', dry run' : ''}): $placed sound(s) and $bedCount ambience bed(s) for ${picked.length} of $inRange '
        'movement(s) between ${at(from)} and ${at(to)}; ${inRange - picked.length} left silent (a more important movement or an existing sound within '
        '${window.toStringAsFixed(1)} s)${gone.isEmpty ? '' : '; replaced ${gone.length} earlier layer(s)'}');
  }

  static String _kindFor(SoundEvent e, SoundDesignTuning tune, String? last) {
    final List<String> options = switch (e.family) {
      'whoosh' => e.span >= 1.2
          ? const ['swoosh_long', 'whoosh']
          : (tune.stack && e.span < 0.35 ? const ['swoosh_short', 'powder_whoosh', 'whoosh'] : const ['whoosh', 'powder_whoosh']),
      'impact' => e.strength >= 0.6 ? const ['hit', 'sub_drop'] : const ['pop', 'hit'],
      'paper' => const ['paper'],
      'draw' => const ['marker'],
      'tick' => const ['tick'],
      'shutter' => const ['shutter'],
      _ => const ['whoosh'],
    };
    for (final o in options) {
      if (o != last) return o;
    }
    return options.first;
  }

  static MediaAsset _ensure(Project p, String kind) {
    try {
      return SfxLibrary.ensureSync(p, kind);
    } on ArgumentError catch (e) {
      throw CommandError('${e.message}');
    } on FileSystemException catch (e) {
      throw CommandError('Could not write the sound file: ${e.message}');
    }
  }

  /// Take [v] (1, 2, …) of a generated sound: the same synth with another
  /// seed. The asset keeps the name `SFX <kind>`, so the mixer and
  /// SfxLibrary.repair treat it like the original.
  static MediaAsset _variant(Project p, String kind, int v) {
    final id = 'sfx_${kind}_v$v';
    final have = p.media[id];
    final String path;
    if (have != null) {
      path = have.path;
    } else {
      final dir = SfxLibrary.dir ?? '${Directory.systemTemp.path}${Platform.pathSeparator}motionai_sfx';
      path = '$dir${Platform.pathSeparator}sfx_${kind}_v$v.wav';
    }
    try {
      final f = File(path);
      if (!f.existsSync()) {
        f.parent.createSync(recursive: true);
        f.writeAsBytesSync(Sfx.wav(kind, seed: 7 + 13 * v));
      }
    } on FileSystemException catch (e) {
      throw CommandError('Could not write the sound file: ${e.message}');
    }
    if (have != null) return have;
    final a = MediaAsset(id: id, type: MediaType.audio, path: path, name: SfxLibrary.nameFor(kind), width: 0, height: 0, duration: Sfx.length(kind));
    p.media[id] = a;
    return a;
  }

  // ------------------------------------------------------ script_to_slots

  /// Id of the slot (precomp and its comp layer on the main timeline) of line [n].
  static String slotId(int n) => 'slot_L$n';

  /// "L12 · first few words".
  static String slotName(int n, String text) {
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final b = StringBuffer();
    var count = 0;
    for (final w in words) {
      if (count >= 4 || (count > 0 && b.length + 1 + w.length > 32)) break;
      if (count > 0) b.write(' ');
      b.write(w);
      count++;
    }
    final more = count < words.length ? '…' : '';
    return count == 0 ? 'L$n' : 'L$n · $b$more';
  }

  static void _slots(Project p, Map<String, dynamic> c, CommandResult r, void Function(Map<String, dynamic>) exec) {
    final main = p.main;
    final raw = c['lines'];
    if (raw is! List || raw.isEmpty) {
      throw CommandError('script_to_slots needs "lines": [{"text": "...", "start": seconds, "end": seconds}, ...]');
    }
    final fill = c['fill'] != false;
    final lines = <(int, String, double, double)>[];
    var cursor = 0.0;
    for (int i = 0; i < raw.length; i++) {
      final e = raw[i];
      var text = '';
      double? s, en;
      var n = i + 1;
      if (e is String) {
        text = e;
      } else if (e is Map) {
        text = '${e['text'] ?? ''}';
        if (e['start'] is num) s = (e['start'] as num).toDouble();
        if (e['end'] is num) en = (e['end'] as num).toDouble();
        if (e['n'] is num) n = (e['n'] as num).toInt();
      } else {
        throw CommandError('script_to_slots: lines[$i] must be {"text", "start", "end"} or a string');
      }
      text = text.trim();
      final start = math.max(0.0, s ?? cursor);
      final end = en ?? start + CueClassifier.estimateDuration(text);
      if (end - start < main.frameDuration) throw CommandError('script_to_slots: lines[$i] ends before it starts ($start to $end)');
      if (lines.any((l) => l.$1 == n)) throw CommandError('script_to_slots: line number $n is used twice');
      lines.add((n, text, start, end));
      cursor = end;
    }

    bool exists(int n) {
      final id = slotId(n);
      if (main.layerById(id) != null || p.comps.containsKey(id)) return true;
      final named = RegExp('^L$n\\b');
      return main.layers.any((l) => l.type == LayerType.comp && named.hasMatch(l.name));
    }

    final made = <Map<String, dynamic>>[];
    final skipped = <int>[];
    for (int i = 0; i < lines.length; i++) {
      final (n, text, start, lineEnd) = lines[i];
      if (exists(n)) {
        skipped.add(n);
        r.log.add('L$n already has a slot: left as it is');
        continue;
      }
      // No dead air: a slot runs until the next line starts (short pauses only).
      var end = lineEnd;
      if (fill && i + 1 < lines.length) {
        final next = lines[i + 1].$3;
        if (next > end && next - end <= 2.0) end = next;
      }
      final id = slotId(n);
      final name = slotName(n, text);
      final dur = end - start;
      exec({'op': 'add_comp', 'id': id, 'name': name, 'width': main.width, 'height': main.height, 'fps': main.fps, 'duration': dur});
      exec({'op': 'add_layer', 'in_comp': 'main', 'type': 'comp', 'comp': id, 'id': id, 'name': name, 'start': start, 'duration': dur, 'index': made.length});
      final cues = <String>{for (final cue in CueClassifier.classify(text, start: start, end: lineEnd)) '${cue.type}: ${cue.match}'}.take(4).toList();
      made.add({'n': n, 'id': id, 'name': name, 'start': _r3(start), 'end': _r3(end), if (cues.isNotEmpty) 'cues': cues});
    }
    r.log.add(jsonEncode({
      'slots': made,
      if (skipped.isNotEmpty) 'kept': skipped,
      if (c['style'] is String) 'style': c['style'],
      'next': 'build each scene with in_comp: "slot_L<n>" (times inside a slot start at 0)',
    }));
  }

  // ------------------------------------------------------- align_to_words

  static void _align(Project p, Map<String, dynamic> c, CommandResult r, void Function(Map<String, dynamic>) exec) {
    final comp = p.editComp;
    final items = c['layers'];
    if (items is! List || items.isEmpty) {
      throw CommandError('align_to_words needs "layers": [{"id": layer id, "word": "spoken word or phrase"}, ...]');
    }
    final words = wordTimings(p, c);
    if (words.isEmpty) {
      throw CommandError('align_to_words found no word timings: pass "lines": [{text, start, end}] or "words": [{word, start, end}], '
          'or generate captions first');
    }
    final keys = [for (final w in words) _key(w.word)];
    final leadFrames = _num(c, 'lead_frames');
    final lead = leadFrames != null ? leadFrames / comp.fps : (_num(c, 'lead') ?? 0.1);
    final strict = c['strict'] == true;

    // Word times are main-timeline seconds; inside a slot / precomp they map through its comp layer.
    Layer? host;
    if (c['local'] != true && !identical(comp, p.main)) {
      final users = [
        for (final u in Precomp.usersOf(p, comp.id))
          if (identical(u.$1, p.main)) u.$2,
      ];
      if (users.length == 1) {
        host = users.first;
      } else {
        r.log.add('${comp.name} is not placed exactly once on the main timeline: word times used as they are');
      }
    }
    final via = host;
    double toLocal(double t) => via == null ? t : via.sourceIn + (t - via.start) * via.speed;

    var moved = 0;
    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      if (item is! Map) throw CommandError('align_to_words: layers[$i] must be {"id", "word"}');
      final id = item['id'] ?? item['layer'];
      final l = id is String ? comp.layerById(id) : null;
      if (l == null) {
        throw CommandError('align_to_words: no layer "$id". Layers: ${comp.layers.map((x) => '${x.id} (${x.name})').join(', ')}');
      }
      final phrase = [for (final w in '${item['word'] ?? ''}'.split(RegExp(r'\s+'))) if (_key(w).isNotEmpty) _key(w)];
      if (phrase.isEmpty) throw CommandError('align_to_words: layers[$i] needs "word"');
      final occurrence = item['occurrence'] is num ? math.max(1, (item['occurrence'] as num).toInt()) : 1;
      final after = item['after'] is num ? (item['after'] as num).toDouble() : double.negativeInfinity;
      final at = _find(words, keys, phrase, occurrence, after);
      if (at == null) {
        final msg = 'align_to_words: "${item['word']}" is not spoken${occurrence > 1 ? ' $occurrence times' : ''}; ${l.id} not moved';
        if (strict) throw CommandError(msg);
        r.log.add(msg);
        continue;
      }
      final itemLead = item['lead'] is num ? (item['lead'] as num).toDouble() : lead;
      final spoken = toLocal(words[at].start);
      final start = comp.snapToFrame(math.max(0.0, spoken - itemLead));
      final keepEnd = (item['keep_end'] ?? c['keep_end']) == true;
      final end = l.end;
      exec({
        'op': 'update_layer', 'layer': l.id, 'start': start,
        if (keepEnd && end - start > comp.frameDuration) 'duration': end - start,
      });
      moved++;
      r.log.add('${l.id} (${l.name}) starts at ${start.toStringAsFixed(2)} s: "${words[at].word}" is spoken at ${spoken.toStringAsFixed(2)} s');
    }
    r.log.add('align_to_words: moved $moved of ${items.length} layer(s), lead ${lead.toStringAsFixed(2)} s');
  }

  /// Word timings from the command: "words" [{word, start, end}], "lines" /
  /// "captions" [{text, start, end, words?}] (words spread over a line by
  /// their length when it has none), else the caption layers of the main comp.
  static List<WordTiming> wordTimings(Project p, Map<String, dynamic> c) {
    final out = <WordTiming>[];
    void word(dynamic w) {
      if (w is! Map || w['start'] is! num) return;
      final text = '${w['word'] ?? w['w'] ?? w['text'] ?? ''}'.trim();
      if (text.isEmpty) return;
      final s = (w['start'] as num).toDouble();
      out.add(WordTiming(text, s, w['end'] is num ? (w['end'] as num).toDouble() : s));
    }

    void lines(dynamic list) {
      if (list is! List) return;
      for (final e in list) {
        if (e is! Map) continue;
        if (e['words'] is List && (e['words'] as List).isNotEmpty) {
          (e['words'] as List).forEach(word);
          continue;
        }
        final text = '${e['text'] ?? ''}'.trim();
        if (text.isEmpty || e['start'] is! num) continue;
        final s = (e['start'] as num).toDouble();
        final en = e['end'] is num ? (e['end'] as num).toDouble() : s + CueClassifier.estimateDuration(text);
        out.addAll(CaptionTrack.cueFromText(text, s, en).words);
      }
    }

    if (c['words'] is List) (c['words'] as List).forEach(word);
    lines(c['lines']);
    lines(c['captions']);
    if (out.isEmpty && c['words'] == null && c['lines'] == null && c['captions'] is! List) {
      for (final cue in CaptionTrack.read(p.main)) {
        out.addAll(cue.words);
      }
    }
    out.sort((a, b) => a.start.compareTo(b.start));
    return out;
  }

  /// Index of the first word of the [occurrence]-th time [phrase] is spoken
  /// at or after [after]; a single word may also match as a prefix
  /// ("Korea" finds "Korea's").
  static int? _find(List<WordTiming> words, List<String> keys, List<String> phrase, int occurrence, double after) {
    for (final exact in [true, false]) {
      if (!exact && phrase.length != 1) break;
      var seen = 0;
      for (int i = 0; i + phrase.length <= keys.length; i++) {
        if (words[i].start < after) continue;
        var ok = true;
        for (int j = 0; j < phrase.length && ok; j++) {
          ok = exact ? keys[i + j] == phrase[j] : keys[i + j].startsWith(phrase[j]);
        }
        if (ok && ++seen == occurrence) return i;
      }
    }
    return null;
  }

  /// A word without punctuation, case and spelling variants (Hindi, Hinglish, English).
  static String _key(String word) => CueClassifier.tokens(word).map((t) => t.key).join();

  static double _r3(double v) => (v * 1000).roundToDouble() / 1000;

  static double? _num(Map<String, dynamic> c, String k) {
    final v = c[k];
    if (v == null) return null;
    if (v is num) return v.toDouble();
    throw CommandError('"$k" must be a number');
  }
}
