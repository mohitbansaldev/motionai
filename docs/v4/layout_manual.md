### 7.x Multi-item 3D layouts (v4-layout)

Seven components that lay out **several photos / clips / products at once** and move them, following
the reference videos (Epstein files carousel, Tariff war TV wall, Kapil Dev angled collage, Louis
Vuitton fan-out, versus comparisons, network-around-a-logo, and the "large canvas" walk-through).
They are ordinary components: `add_component {type, id?, start?, duration?, ...}`. Each one is a group
`<id>_g` (big_canvas: a precomp `<id>_canvas` + comp layer `<id>_layer`) whose parts are normal layers
you can edit afterwards.

**Items, one convention for all:** `items: [media id | {media, label?, tint?, ...}]`, or `media: [ids]`
with `labels: [...]`. With no media, grey gradient placeholders are drawn so a shot can be blocked out
before the Flow images exist. Photos are cover-fitted and cropped with a mask; cards look like printed
photos (paper border, soft drop shadow, red caption chip), never flat icons.

Shared keys: `x, y` (comp px or 0–1 of the frame, where it applies), `sfx: false`, `enter: "none"` /
`exit: "none"` (switch off the 0.4 s fade in / out), `scale` (group scale %).

| Component | Fields · when |
|---|---|
| `ring_carousel` | `items (≤ 12), card_width (0.17 w; 0.2 w for ≤ 4), aspect (1.25 = h/w), radius (auto, no overlap), tilt (9°), dwell (1.6 s per item), direction: left|right, dim (58 % on the far cards), color (#C62828 chip)` · a list of products / apps / brands / suspects shown one by one |
| `tv_wall` | `items (≤ 15), layout: pyramid|grid, cols?, tv_width?, tint (#9FD8FF; per-item tint; "none"), tint_amount (14), scanlines (34 %), glow (true), push (9 % push-in), bg?` · media coverage, propaganda, "every channel was showing it" |
| `panel_collage` | `items (2–6, per-item tint: red|green|blue|gold|teal|mono|none|#RRGGBB; default cycles red, green, mono), angle (12°), from: alternate|top|bottom|left|right, stagger (0.14 s), line_color (#F4F0E6), line_width, tint_amount (88), label_size` · 2–6 people / places / events named in one breath; "meanwhile" montage |
| `fan_out` | `items (≤ 14), style: fan|grid|row, reverse (false), card_width?, aspect (1.3), spread (° of the fan), stagger (0.07 s), color` · a collection revealed (products, leaflets, files, receipts); `reverse: true` gathers it back into a pile |
| `versus_split` | `a: {name, media, color, stats?: [{label, value, unit?, prefix?, decimals?}]}, b: {…}, stats?: [{label, a, b, unit?}] (shared rows, ≤ 4), angle (6°), divider: {color (#F4F0E6), width}, badge ("VS" | false), count (1.1 s), dim: none|a|b, dim_at, dim_amount (62), bg (true)` · two people / countries / companies compared; a winner decided |
| `photo_ring_orbit` | `items (portraits), center (media: logo / emblem / photo), center_fit: cover|contain, center_text?, center_label?, radius (0.34 h), size?, center_size (0.24 h), tilt (28°), speed (12°/s), direction: cw|ccw, color (#E9C46A), thread_color?, threads (true), guide (true)` · a network / gang / cabinet / family around one organisation or leader |
| `big_canvas` | `items: [media | {media, label?, x?, y? (0–1 of the frame, free position), w? (≤ 3 = × frame width, else px)}], layout: grid|row|free, cols?, item_width (0.5 w), dwell (2.2 s), fill (0.62), swivel (7°), tilt (4°), roll (1.2°), overview: none|start|end|both, style: photo|plain, board? (texture media), bg (#141311), connect (false), jitter (2.5°), motion_blur (true), vignette (45), grain (12), enter?, exit?` · many documents / photos / headlines walked through as ONE continuous camera take |

**How they move**

- **ring_carousel** — a real 3D ring (`<id>_ring`, 3D null): a short spin-in, then the ring settles on
  each card for `dwell` s with a slow 5° drift through the stop (never a dead hold) and an eased turn to
  the next. The front card is centred at true size. Cards on the far half turn to face the centre (so
  they read the right way round, not mirrored) and darken by depth (`<id>_c<i>_shade`). Swoosh on each turn.
- **tv_wall** — sets stack as a pyramid (3-2-1 …) or grid, each slightly off-axis; every picture
  switches on as a thin line that opens (staggered 0.11 s), with CRT tint, flicker, glow, scan lines and
  glass glare; the whole wall pushes in slowly.
- **panel_collage** — panels are slanted strips that slide in **along the slant** (staggered, expo-out),
  so neighbours stay edge to edge; each photo is matted to its panel (`<id>_p<i>_matte`), duotone-tinted
  and slowly pushes in; dividers draw on.
- **fan_out** — top-down pile → fan / grid / row; the top card leaves first, each card lifts slightly
  while it travels; the group drifts in 5 %. `reverse` deals it back into a pile at the end.
- **versus_split** — divider draws from the middle, VS badge pops, portrait prints slide in from their
  own edges and keep drifting inwards, names pop with an accent rule, stat rows pop and **count up**
  while comparison bars grow (bar length = share of the larger value in that row). `dim` darkens a side.
- **photo_ring_orbit** — the orbit plane is tilted in real 3D (near portraits are larger and pass in
  front of the emblem) but each portrait stays upright (counter-rotated); threads draw from the emblem
  to each portrait, portraits pop in turn.
- **big_canvas** — builds precomp `<id>_canvas` (own 3D camera, motion blur, vignette + grain grade)
  with the items on a board far larger than the frame (serpentine rows so the camera never jumps back,
  or free `x, y`), and keyframes the camera: the **aim leads, the body follows** (overlapping eased
  moves), a slight swivel / tilt / roll on arrival that straightens out, and a slow push while each item
  is read. `overview: "start"` opens on the whole board, `"end"` pulls back to it at the end. Edit the
  camera afterwards with `set_keyframe {in_comp: "<id>_canvas", target: "camera", ...}`.

Example (product carousel, then a TV wall):

```json
{"op": "batch", "commands": [
  {"op": "add_component", "type": "ring_carousel", "id": "prod", "start": 12.4,
   "items": [{"media": "m_box1", "label": "Perfume"}, {"media": "m_box2", "label": "Watch"},
             {"media": "m_box3", "label": "Bag"}, {"media": "m_box4", "label": "Shoes"}, "m_box5"],
   "dwell": 1.4, "tilt": 8},
  {"op": "add_component", "type": "big_canvas", "id": "files", "start": 20,
   "items": ["m_doc1", "m_doc2", {"media": "m_photo3", "label": "1998"}, "m_doc4"],
   "dwell": 2.4, "overview": "end", "board": "m_desk"}
]}
```

WHEN TO USE (pattern hints)
  ring_carousel — a list of products / apps / brands named one by one
  tv_wall — media coverage, propaganda, "har channel pe yahi chal raha tha"
  panel_collage — several people / places named in one breath, a "meanwhile" montage
  fan_out — a collection revealed (products, leaflets, files) or gathered back
  versus_split — two sides compared with numbers, a winner decided
  photo_ring_orbit — a network of people around one organisation / leader
  big_canvas — many documents / photos walked through as one continuous take
