# v4-anim: After Effects style animation core

Everything here is an edit command (`run_commands`), atomic and one undo step. Times are composition
seconds. `target` is a layer id or `"camera"`; add `"effect": "<id>"` or `"mask": "<id>"` to address their
params. Projects saved before this batch load unchanged; a project that uses none of these features saves
byte-for-byte as before.

## 1. Property modifiers ("expressions" without a script engine)

A modifier sits on one property and changes its value every frame. A property holds at most one modifier of
each type; they always run in this order: **time → loop → keyframes → link → wiggle**. Preview and export
give the same result (the noise is a hash of time and seed, no random generator).

### set_modifier {target, prop, type, ...}

| type | fields | what it does |
|---|---|---|
| `wiggle` | `freq?` 1 (changes per second, 0–60), `amp?` 10 or `[x, y, z]` (property units), `seed?` 0, `octaves?` 1–6 | Smooth random drift added to the value, about ±amp. `"prop": "position.y"` wiggles one axis. |
| `loop` | `mode?` `cycle` \| `pingpong` \| `offset` \| `continue`, `direction?` `out` \| `in` \| `both` | Repeats the property's own keyframes after the last one (`out`), before the first (`in`) or both. `cycle` repeats, `pingpong` goes back and forth, `offset` repeats and each pass carries on from the last value (a wheel that keeps turning), `continue` keeps the speed the property has at its last key. Needs 2+ keyframes. |
| `time` | `rate?` 1, `delay?` 0 | Re-times the property's keyframes from its first key: 0.5 = half speed, 2 = double, negative = reversed; `delay` starts them later. |
| `link` | `layer` (the SOURCE layer id or `"camera"`), `source_prop?` (default: the same prop; `"position.x"` picks one component), `scale?` 1, `offset?` 0 or `[x, y, z]`, `delay?` 0, `add?` false | The property follows another layer's property live: `source × scale + offset`, `delay` seconds behind. `add: true` adds that to the property's own value instead of replacing it. Also accepted nested: `"link": {layer, prop, scale, offset, delay, add}`. |

Calling `set_modifier` again with the same type replaces it; fields you leave out of a `wiggle`, `loop` or
`time` keep their current value.

For a `link`, `target` is the follower and `layer` is the source, so `layer` cannot be used as an alias of
`target` in that one case. Sources are transform properties of a layer or camera properties in the same
composition. A link to itself or a loop of links (A → B → A) is rejected. If the source layer is later
removed the follower simply shows its own value again.

WHEN to use
- `wiggle`: handheld life on a camera (`pan`, amp 4–8, freq 0.5), cards that float instead of sitting dead
  still (position amp 3–6, rotation amp 0.3–0.8), a lamp that flickers (opacity amp 4, freq 6). Give each
  layer its own `seed`. Keep amplitudes small: it should feel photographed, not animated.
- `loop`: spinning reels and wheels (`offset`), radar pulses and breathing glows (`cycle` / `pingpong`), a slow
  push that must never stop before the cut (`continue`): no dead holds.
- `link` with `delay` 0.06–0.15: shadows, labels and glows that trail a hero element (follow-through);
  `scale: -1` for counter-moves and mirrored pairs.

```json
[
  {"op": "set_modifier", "target": "camera", "prop": "pan", "type": "wiggle", "freq": 0.5, "amp": 6, "seed": 2},
  {"op": "set_modifier", "target": "reel", "prop": "rotation", "type": "loop", "mode": "offset"},
  {"op": "set_modifier", "target": "card_shadow", "prop": "position", "type": "link",
   "layer": "card", "offset": [18, 26, 0], "delay": 0.08}
]
```

### clear_modifier {target, prop?, type?}

Removes modifiers. No `prop` = every property of the target (a layer's effects and masks included); no
`type` = every type.

```json
{"op": "clear_modifier", "target": "card_shadow", "prop": "position", "type": "link"}
```

Notes
- `clear_keyframes` and `set_keyframe` on one component (`position.x`) work on the keyframed value; a wiggle
  or link is never baked into keys.
- Ops that bake motion from other layers (for example `geo_attach`) read the modified value at the time
  they run.
- The graph editor (one keyframe's bezier) is unchanged; modifiers have no UI yet (the UI batch owns the panels).

## 2. Ease presets

Any `ease` field (`set_keyframe`, `set_ease`, `camera_move`, `camera_shot`, `geo_fly`, …) takes these names
besides `linear`, `hold`, `ease_in`, `ease_out`, `easy_ease`, `bounce`, `elastic`, `back`. They are stored as
a plain cubic bezier, so older builds open the project.

| group | names |
|---|---|
| settle softly | `smooth_out`, `smooth_in`, `smooth_in_out`, `sine_in_out`, `quart_out`, `circ_out` |
| fast, decisive | `expo_out`, `expo_in`, `expo_in_out`, `snap`, `whip` |
| overshoot / anticipation | `overshoot_soft`, `overshoot`, `back_out_soft`, `anticipate`, `anticipate_overshoot` |
| long drifts | `drift`, `decelerate`, `accelerate` |

`list_ease_presets {}` returns `{name: [x1, y1, x2, y2]}` in the log.

WHEN: `smooth_out` for entrances, `expo_in_out` for camera moves between two places, `drift` for long slow
pushes, `snap` for a hard emphasis, `overshoot_soft` / `back_out_soft` only on small cards and numbers
(never on a full-frame photo: it reads as cartoon).

### apply_ease {layers | target, prop?, preset, from?, to?, include_hold?}

Restyles keyframes that already exist. `layers`: a list of ids or `"all"`; or `target`: one layer id or
`"camera"` (with `effect` / `mask` for their params). `prop` limits it to one property, `from` / `to` to a
time range. `preset` is any ease name or `{"type": "bezier", "x1", "y1", "x2", "y2"}` (`ease` is accepted as
the field name too). Hold keyframes stay holds unless `include_hold: true`. Fails when nothing matched.

```json
{"op": "apply_ease", "layers": ["card1", "card2", "title"], "preset": "smooth_out", "from": 2, "to": 6}
```

### stagger_keys {layers, offset, prop?, reverse?}

Shifts the keyframes of each layer by `index × offset` seconds in the order given (`reverse: true` = last
layer first). Layer in / out points do not move. `prop` limits it to one property. WHEN several layers
animate at the same instant: 0.04–0.12 s between them gives overlapping motion.

```json
{"op": "stagger_keys", "layers": ["photo_a", "photo_b", "photo_c"], "offset": 0.08}
```

## 3. Markers

Stored on the composition as `markers` in the project JSON: `[{"t": seconds, "label", "color", "layer"}]`
(`layer` only on layer markers; `label` / `color` omitted when default). In code: `Composition.markers`, a
`List<Marker>` with `time`, `label`, `color` (ARGB), `layerId` (`lib/core/model/marker.dart`), kept sorted
by time. Marker times are composition seconds for both kinds.

- `add_marker {time?, label?, layer?, color?}`: `time` defaults to the playhead. `layer` makes it a layer
  marker. Adding at the time of an existing marker of the same kind updates it.
- `remove_marker {time? | label? | all: true, layer?}`: a bare `time` means the comp marker; give `layer`
  for a layer marker.
- `list_markers {layer?}`: JSON list in the log: `[{"time", "label", "color": "#RRGGBB", "layer"?}]`.
- `snap_to_markers {layers | "all", tolerance?: 0.25, mode?: start | end | keys, markers?: comp | all}`:
  `start` moves each layer so its in-point lands on the nearest marker (keyframes and the layer's own markers
  travel with it), `end` does the same for the out-point, `keys` moves each keyframe on its own. Nothing
  moves when no marker is within `tolerance` seconds. By default only comp markers are snap targets.

WHEN: mark the beats of the voice-over once (`add_marker` per line or keyword), then build freely and
`snap_to_markers` at the end so entrances hit the words.

```json
[
  {"op": "add_marker", "time": 3.4, "label": "1971", "color": "#E53935"},
  {"op": "add_marker", "time": 6.1, "label": "border"},
  {"op": "snap_to_markers", "layers": ["date_card", "map"], "tolerance": 0.3}
]
```

Limits: a layer marker does not follow its layer when the layer is moved by other ops (`update_layer start`,
`shift_time`, …); only `snap_to_markers` carries it along. Markers of a removed layer are dropped the next
time any marker op runs.

## 4. Speed ramps (time remap)

### speed_ramp {layer, points: [{t, speed}], ease?, steps?, mute?}

For video and comp layers. `points` give the playback speed at composition times; before the first point
the first speed applies, after the last point the last speed, and between two points the speed moves from
one to the other with `ease` (default `easy_ease`). Speeds are 0.05–16 (no freeze frame).

How it works: the existing model is one constant `speed` per layer, used by the preview player, the export
frame reader and the audio export. Instead of changing those, a ramp cuts the layer into short pieces, each
with its own `speed` and a `source_in` that carries on exactly where the piece before stopped. `steps`
(default 6, 1–24) is the number of pieces per change of speed; pieces are at least one frame long. The first
piece keeps the layer id, the others are `<layer>_r1`, `<layer>_r2`, … just above it. The length on the
timeline stays the same; the amount of source used changes (the log warns when the source is too short).

- Run it again on the same layer to re-shape the ramp (the old pieces are merged first).
- `speed_ramp {layer, clear: true, speed?: 1}` merges the pieces back into one layer.
- `mute: true` silences the pieces (audio pitch follows speed, as with `update_layer speed`).

WHEN: a hit, a fall, a door opening inside footage: 1 → 0.3 over about 0.4 s, hold, back to 1. On a shot
(comp layer) for a slow push that speeds up into the cut.

```json
{"op": "speed_ramp", "layer": "clip1", "ease": "smooth_in_out", "points": [
  {"t": 2.0, "speed": 1}, {"t": 2.4, "speed": 0.3}, {"t": 3.6, "speed": 0.3}, {"t": 4.0, "speed": 1.5}
]}
```

Limits
- It is a stepped ramp, not a continuous time-remap curve. With 6+ steps per change the steps are not
  visible in picture; in audio the pitch changes in steps (use `mute` and lay sound separately).
- Effects, masks and keyframes are copied to every piece, so style the layer BEFORE the ramp (or use
  `for_layers`). A track matte or parent that points at the layer keeps pointing at the first piece only.
- Do not ramp a layer that a `transition` already uses, and re-run the ramp after `update_shot` / `sequence`
  rebuild a shot layer.
