# v4-trans: more documentary transitions (manual text for the lead to merge)

Merge target: chapter "Transitions" (after the V3 list) and Appendix A.3 (the count goes from 36 to 46).
Effects go into the effects appendix.

## New transition types

Same op as before: `transition {from, to, type, duration?, at?, sound?, snap_to_beat?, params?}`. These
types can also be used as `sequence` transition types. Each one is one undo step. It writes eased,
overlapping keyframes, masks and effects on the two shots, plus helper layers `tr_<to>_*`. Running it again
on the same pair replaces it. The default sound has its peak on the cut.

| Type | Label | Best for | Default s | Sound | Own params |
|---|---|---|---|---|---|
| `brush_wipe` | Brush Wipe | art, history, culture, painted / handwritten worlds: 2-6 overlapping painterly brush strokes with rough dry edges sweep the next shot on | 1.0 | swoosh_long | direction (right), strokes 3, angle -8, roughness 60 |
| `bubble_mask` | Bubble Mask | quotes, dialogue, a witness / speaker taking over: the next shot grows out of a circle or a speech bubble from a point | 0.8 | swoosh_short | shape (circle\|bubble), point \| cx, cy, tail 120, rim 8, rim_color |
| `light_door` | Light Door | revelations, a year / chapter title, a new era: a vertical slit of light opens in the old shot and swings wide | 1.2 | reverse_cymbal | x 50, color #FFF4E0, glow 80 |
| `cloud_clear` | Cloud Clear | map and aerial openings: cloud banks close over the old shot and part to reveal the next while the camera descends | 1.6 | swoosh_long | split (horizontal\|vertical), density 70, color, shade, descend 1.25 |
| `paper_slide_stack` | Paper Slide Stack | documents, files, evidence one after another: the shot becomes a sheet that slides off a stack (shadow), the sheet below rises to full frame | 1.3 | paper | direction (left), size 0.86, paper #EFE8D8, desk #1C1814 |
| `camera_whip_3d` | 3D Camera Whip | energetic jumps between places / rivals / before-after: both shots swivel in 3D perspective with motion blur and roll | 0.55 | whoosh | direction (left), swivel 65, tilt 6 |
| `spin_zoom` | Spin Zoom | montage beats, disorientation, chaos: the shot spins and crashes in, the next spins out of the blur and settles | 0.6 | whoosh | spin (cw\|ccw), angle 45, zoom 2.5, cx, cy, flash false |
| `seamless_push` | Seamless Push | calm continuity (map → next region, panorama → detail): both shots move as one strip on one matched ease while the camera creeps in | 1.0 | swoosh_long | direction (left), push 1.04, gap 0 |
| `tv_off_on` | TV Off / On | archive TV, broadcasts, propaganda, switching eras: CRT collapse to a glowing line and dot, then the next picture switches on | 0.9 | swoosh_reverse | color #E8F2FF |
| `match_shape` | Match Shape | graphic match (face → face, coin → planet, window → screen): a circle / rect region of the old shot travels and resizes into the matching region of the next, which then opens | 1.3 | swoosh_short | shape (circle\|rect), from_point, from_size, to_point, to_size, dim 70, feather 3 |

There is no `zoom_through` type because it would duplicate existing ones. For a zoom through a point of
the outgoing shot, use `zoom_blur {cx, cy}` (crash zoom about the point; the incoming settles out of the
same point) or `push_through {point, size}` (fly through that region).

### WHEN TO USE (Mohitflix)

- **brush_wipe**: chapters about art, culture, old manuscripts, or the Louis Vuitton style. Use
  `direction` for the reading direction. 3 strokes reads calm, 5-6 reads busy.
- **bubble_mask**: someone starts speaking, or a quote is answered by a person. Set `point` on the
  speaker's mouth or head and use `shape: "bubble"` with `tail` pointing back at the speaker (Kapil Dev
  reference). Use `circle` for a neutral iris from a point of interest.
- **light_door**: a reveal with a year or title card on the incoming shot (Partition reference). It works
  best on a dark outgoing shot. Set `x` where a real door or window is.
- **cloud_clear**: opening on a satellite map, or landing on a place after a map (Andes / aerial
  reference). Use `split: "vertical"` when the next shot is a horizon.
- **paper_slide_stack**: going through documents, reports or files one after another. Keep `size` around
  0.85 so the desk shows.
- **camera_whip_3d**: an energetic cut between two places or rivals. It reads more premium than
  `whip_pan`. Use it at most once or twice a minute.
- **spin_zoom**: chaos, confusion or a fast montage. Use it rarely; it is the loudest of the set.
- **seamless_push**: a calm move between two halves of one place, map to map, or panorama to detail. It
  is close to `parallax_slide` on plain layers and to a slow `whip_pan`. What it adds is the creep-in and
  an exact seam.
- **tv_off_on**: archive TV, propaganda broadcasts, or jumping decades.
- **match_shape**: two shots that share a shape (a face and the same face, a coin and a planet, a window
  and a screen). Point `from_point`/`from_size` at the shape in the outgoing shot and `to_point`/`to_size`
  at the shape in the incoming one.

Gotchas:

- `camera_whip_3d` turns both shots into 3D layers when the comp has no 3D camera. They look the same at
  rest under the default perspective, and the log says so. Under a 3D camera, 2D shots get a 2D squash
  instead (also logged).
- `seamless_push` leaves the incoming slightly pushed in (`push`, default 1.04). Set `push: 1` to keep
  its framing.
- `camera_whip_3d` and `spin_zoom` add a constant `motion_blur 100` like `whip_pan` (see 16).

Example:

```json
{"op": "transition", "from": "shot_speaker", "to": "shot_quote", "type": "bubble_mask",
 "params": {"shape": "bubble", "point": [1310, 420], "tail": 200, "rim": 8}}
```

```json
{"op": "transition", "from": "face_old", "to": "face_new", "type": "match_shape",
 "params": {"shape": "circle", "from_point": [820, 430], "from_size": 360, "to_point": [1100, 520], "to_size": 300}}
```

## New effects (appendix: Reveal & flash / Atmosphere)

The transitions drive these effects, but they can also be animated by hand with `add_effect` /
`set_keyframe`.

- `brush_reveal {progress 0-100, strokes 2-6 (3), angle ° (0 = left → right), roughness 0-100 (60)}`
  (reveal). Shows the layer through overlapping painterly brush strokes. 0 = hidden, 100 = full.
- `shape_reveal {progress, kind: circle|bubble, cx, cy (% of the layer), tail ° (120), rim px (0),
  rim_color}` (reveal). Shows the layer through a growing circle or speech bubble with an optional rim.
- `cloud_bank {open 0-100 (0 = closed, full cover; 100 = parted off-frame), axis: horizontal|vertical,
  density 0-100 (70), color, shade}` (atmosphere). Draws two banks of soft, shaded cloud puffs over the
  layer. Put it on a transparent overlay and keyframe `open`.
