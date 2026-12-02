### v4-auto: speed-of-work automation (auto_sound_design, script_to_slots, align_to_words, AudioPeaks)

Three edit ops (each is one undo step, made of ordinary layers you can edit or delete) and one data API for the
timeline. Code: `lib/core/commands/auto_commands.dart`, `lib/audio/auto_sound_design.dart`,
`lib/audio/auto_peaks.dart`.

Typical order for a Mohitflix film: `script_to_slots` (one empty scene per VO line) → build each slot with
`in_comp` → `align_to_words` so every element lands on its word → `auto_mix` → `auto_sound_design` last.

#### auto_sound_design

`auto_sound_design {from?, to?, intensity?: subtle|normal|rich, replace?: false, ambience?: "room_tone" | bed kind
or mood | "by_name" | false, lead_frames? (3), level? (dB, 0), window? (s), dry_run?: false}`

Reads the open comp and every comp nested in it (through each comp layer's start, source_in and speed) and adds
built-in synthesised SFX on real motion only, Vox style:

| What it sees | Sound |
|---|---|
| position / scale / camera keyframe span faster than the threshold | soft whoosh (`whoosh`, `powder_whoosh`; `swoosh_long` for long moves, `swoosh_short` on rich) |
| a fast move that accelerates into its end and then holds (a slam) | `pop` (small) or `hit` / `sub_drop` (big) on the landing |
| the same moves on article / page / paper / document / book / poster layers (or their group), page_curl | `paper` (rich: + a soft air whoosh under it) |
| draw-on strokes: shape `trim`, `reveal` kind ink / wipe, text marks (highlight / circle / underline), `write_on` | `marker`, starting with the stroke |
| number counters | 3-6 `tick`s that slow down with the count, a touch louder on the final number |
| flash cuts: `flash` effect peaks, solids named "Flash" | `shutter` |
| each scene (every precomp on the timeline ≥ 1.5 s; else the whole range) | one ambience bed, the quietest layer |

- **Restraint:** only the most important movement in any 0.4 s window gets a sound (importance = how much of
  the frame moves × how fast; the camera counts as the whole frame; text counts little). subtle = fewer and
  quieter (0.8 s window), rich = more, slightly louder, stacked.
- **Variety:** repeats alternate kinds and use other takes of the same synth (assets `sfx_<kind>_v1`, `_v2`), with
  small level changes, so no two neighbours sound identical.
- **Timing:** J-cut: sounds lead the picture by `lead_frames` (3); slams and flashes by one frame; beds start
  two leads before their scene and fade in/out.
- **Levels:** whoosh −31, impact −27, paper / shutter −29, marker −30, tick −33, ambience −40 LUFS (the
  voice-over target is −16), plus `level`.
- Never doubles a moment that already has an SFX (hand-placed or earlier run) and skips scenes that already
  have a bed, so running it twice changes nothing. `replace: true` removes its own earlier layers (ids
  `asd<n>_…`) in the range and redoes them. `dry_run: true` only writes the plan to the log.
- The log has one line per sound: time, kind, level and why (layer, distance, duration, slam / draw / flash).
- `ambience: "by_name"` picks the bed from each scene's name (rain, night, war, crowd, desert, office…); a bed
  kind or mood uses that bed everywhere; `false` adds none.
- `auto_mix` re-levels every SFX to −20 LUFS; run auto_sound_design after it (or pass `level`).

WHEN: after the animation of a scene (or the film) is final, to get a complete first sound pass in one step.

```json
{"op": "auto_sound_design", "from": 12, "to": 30, "intensity": "normal", "ambience": "by_name"}
```

#### script_to_slots

`script_to_slots {lines: [{text, start, end, n?}] | ["text", …], style?, fill?: true}`

Makes one empty precomp per voice-over line and puts it on the MAIN timeline at the line's time. Comp id =
layer id = `slot_L<n>` (n = line number, 1-based, or `n`), name `"L12 · first words…"`. A slot lasts its line,
or up to the next line's start when the pause is under 2 s (`fill: false` to keep exact line times). Lines
without times follow each other (≈ 2.6 words/s). Existing slots (same id, or a comp layer named `L<n> …`) are
never touched, so you can re-run it after adding lines. The log lists the slots with cue hints (place, number,
date…) from the line. Build inside a slot with `in_comp: "slot_L12"` (times inside start at 0).

WHEN: at the start of a film, right after the VO is transcribed, to build scene by scene.

```json
{"op": "script_to_slots", "lines": [{"text": "North Korea closed its borders in 2020", "start": 0, "end": 3.2}, {"text": "Nobody could leave", "start": 3.5, "end": 5.0}]}
```

#### align_to_words

`align_to_words {layers: [{id, word, occurrence? (1), after? (s), lead?, keep_end?}], lines: [{text, start, end,
words?: [{word, start, end}]}] | words: [{word, start, end}] | captions: true, lead? (0.1 s), lead_frames?,
keep_end?: false, strict?: false, local?: false}`

Moves each layer's start (keyframes, marks and counters move with it) so it appears `lead` seconds before its
word is spoken. Word timings come from `words`, from `lines` (their `words`, or spread over the line by word
length), or from the caption layers when nothing is passed. `word` can be a phrase ("north korea"); case,
punctuation and Hindi / Hinglish spelling variants are ignored, and a single word also matches as a prefix
("Korea" finds "Korea's"). `occurrence: 2` = the second time it is said; `after` skips earlier mentions.
`keep_end: true` keeps the layer's end where it was. A word that is never spoken is logged and the layer is left
alone (`strict: true` fails instead). Inside a slot (`in_comp`) the main-timeline word times are mapped into the
slot (`local: true` uses them as they are).

WHEN: after a scene is built, to make every element land on its keyword (reveals 0.1-0.3 s after the word).

```json
{"op": "align_to_words", "in_comp": "slot_L1", "captions": true, "layers": [{"id": "map_g", "word": "North Korea"}, {"id": "year", "word": "2020", "lead": 0.05}]}
```

#### AudioPeaks (waveform data, for the UI)

`AudioPeaks` (`lib/audio/auto_peaks.dart`) reduces an audio / video file to min / max sample pairs, 100 buckets
per second, cached per file (path + size + modified time):

- `AudioPeaks.cached(media)` → peaks or null; `await AudioPeaks.load(media)` decodes any file the device can
  decode (WAV in Dart, others via `PcmSources`); `AudioPeaks.loadWavSync(media)` for WAVs (generated SFX).
- `peaks.columns(fromSec, toSec, widthPx)` → interleaved (min, max) per pixel column, ready to draw;
  `amplitude(i)`, `peak`, `duration`, `AudioPeaks.clear([path])`.
- For a layer: `columns(l.sourceIn, l.sourceIn + l.duration * l.speed, widthPx)`. Not drawn on the timeline yet.
