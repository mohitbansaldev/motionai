# v4-text: After Effects / Alight Motion grade text (manual text for the lead to merge)

Suggested place: a new section in the text chapter, plus rows in A.2 (component `ring_text` | Ring Text (logo ring)).

## Range animators — `text_animator`

`text_animator {layer, id?, by?: char|word|line (char), props: {opacity?, offset?: [x, y], scale?, rotation?, blur?,
tracking?, color?}, start? (s after the layer start, 0), duration? (s per unit: 0.5; loop 1.2), stagger? (0.04 char /
0.12 word / 0.25 line), order?: forward|reverse|center|random, ease? (ease_out; out: ease_in), mode?: in|out|loop,
seed?, replace?: true}`

- The After Effects "text animator" on one text layer: every letter / word / line gets the same move, one after
  another, `stagger` seconds apart in `order`.
- `props` is the state the units come **from** (`in`), go **to** (`out`) or swing to and back (`loop`, one cycle =
  `duration`). `opacity` 0–100 (100 = unchanged), `offset` px, `scale` % (100 = unchanged), `rotation` degrees,
  `blur` px, `tracking` px between letters (letters spread out from the middle of the text), `color` tint.
- `out` without `start` ends together with the layer. `center` plays from the middle outwards; `random` uses a
  stable shuffle (`seed`).
- Letters are whole clusters: Hindi / Devanagari conjuncts and matras (स्था, क्ष, श्री) never split. Lines are the
  laid-out lines (wraps included). A word / line animator turns and scales its letters around the middle of the
  word / line.
- Up to 8 per layer; they add up (one `in` + one `out` + one `loop` is normal). The same `id` replaces.
- `remove_text_animator {layer, id?}` removes one, or all without `id`. `add_layer` / `update_layer` take
  `text_animators: [{by, props, …}, …]` (replaces the list) or `"none"`.
- Range animators show on layers whose `animator` is `none` (or a plain one), without marks or extrude. Once the
  last unit has settled, the layer is drawn exactly like plain text.

WHEN to use: a title that needs a hand-made entrance or exit (words rising out of a blur, letters tracking in from
wide, a line opening from the centre), or a slow breathing loop on one keyword. Overlap the in-move with the
camera move; never leave a hard hold.

```json
{"op": "text_animator", "layer": "title", "by": "word", "props": {"opacity": 0, "offset": [0, 40], "blur": 14},
 "duration": 0.6, "stagger": 0.1, "order": "forward", "ease": "ease_out", "mode": "in"}
```

## Named text animators (`animator` + `anim_duration`)

| animator | what it does | WHEN |
|---|---|---|
| `outline_fill` | hollow outlined letters come on left to right, then the fill wipes in behind a soft edge (`outline` = line width, `stroke_color` = line colour) | hero titles, chapter names that should build, not pop |
| `neon_on` | a neon tube striking: flicker steps, words catching a moment apart, then a steady hot core with a glow in the text colour (`outline` > 0 = hollow tube) | night / city / bar sign words on a dark frame; no extra glow effect needed |
| `glass_word` | glossy cut-glass letters (bright top, hard gloss line, light rim) fade in while one slanted highlight crosses them | premium brand / money / luxury words |
| `type_cursor` | typewriter with a block cursor: solid while typing, blinking after (`lead_color` = cursor colour) | terminal, search box, chat, "being typed now" lines |
| `blur_in_words` | each word comes out of a blur with a small rise, words overlapping across `anim_duration` | calm narration lines, quotes |

```json
{"op": "add_layer", "type": "text", "id": "sign", "text": "OPEN ALL NIGHT", "text_color": "#FF3D7F",
 "font_size": 120, "animator": "neon_on", "anim_duration": 1.4}
```

## Component `ring_text`

`ring_text {text, radius? (0.22 of the height | px), x?, y?, size? (0.045 | px), color? (#FFFFFF), spin? (deg per s,
+ clockwise), start_angle? (deg clockwise from the top; default centres the text on the top), draw?: true | seconds
(letters fade on one after another, 0.9 s), arc? (degrees the text is spread over; 360 = closed ring), flip?: true
(set on the bottom, reading left to right), spacing? (0.08), font?, weight? (800), border?: true (thin circles inside
and outside), shadow?}` — also as op `ring_text`.

- Text set around a circle: one text layer per letter cluster (`<id>_ch0…`), turned to the tangent, inside the null
  `<id>_ring` (which spins) inside the group `<id>_g` (move / scale the group). Letters fade in and out; text longer
  than the circle is squeezed onto it.

WHEN to use: logo rings, seals, agency badges, a slowly turning ring of words around a photo or an emblem.

```json
{"op": "ring_text", "id": "seal", "text": "RESEARCH & ANALYSIS WING • NEW DELHI • ", "arc": 360, "radius": 0.2,
 "size": 0.035, "spin": 8, "draw": true, "border": true}
```

## Counter number formats

`counter {…, format?: indian | lakh | crore | indian_short}` on the `counter` component and in the text key
`counter: {from, to, format, decimals, prefix, suffix, delay, duration}`.

| format | 1234567 shows | notes |
|---|---|---|
| (none) | 1,234,567 | default, unchanged |
| `indian` | 12,34,567 | Indian digit grouping |
| `lakh` | 12 LAKH | value / 1,00,000; `suffix: "+"` gives 10 LAKH+ |
| `crore` | 0 CRORE | value / 1,00,00,000; use `decimals: 1` → 1.2 CRORE |
| `indian_short` | 12 LAKH | plain → LAKH → CRORE as the number grows |

`decimals` counts on the number that is shown. `format: "none"` on update_layer goes back to the default.

WHEN to use: every Indian money / population figure on Mohitflix.

```json
{"op": "add_component", "type": "counter", "to": 12000000, "format": "crore", "decimals": 1, "prefix": "₹ "}
```
