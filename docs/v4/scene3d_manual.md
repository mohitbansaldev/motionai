# v4-scene3d: 2.5D scenes from flat layers (manual text for the lead to merge)

After Effects / Magnates Media style depth built only from flat layers (no depth-estimation models).
Run `make_3d` (or `import_layered`) first: every op below works on 3D layers and the 3D camera.
Each op is one undo step. Code: `lib/core/commands/scene3d_commands.dart`,
`lib/core/presets/scene3d_lights.dart`, `lib/core/presets/scene3d_rigs.dart`.

## Lights

### add_light
`add_light {kind: point|spot|ambient, position?: [x, y, z], color?, intensity?, falloff?, cone?, target?, shadows?, id?, name?, start?, duration?, relight?}`

- A light is a 3D **null layer** (id `light_1`, `light_2`… unless `id` is given). Move, parent or keyframe it
  like any layer; its settings are extra props on the null (`light_kind`, `light_color`,
  `light_intensity`, `light_falloff`, `light_cone`, `light_target`, `light_shadow`).
- `position`: comp px, `z < 0` is toward the camera (home camera sits at `z = −2667` in a 1920 comp).
  Default: upper left, half-way to the camera.
- `intensity` % (100, up to 400). `falloff`: px where the light drops to half (default: the home camera
  distance; 0 = no falloff; ambient has none). `cone`: full spot angle in degrees (50), soft edge.
  `target`: `[x, y, z]` or a layer id, where a spot points. `shadows: false`: this light casts none.
- What it does (baked into things the renderer already draws, nothing new to render):
  - every 3D layer gets a `grade` effect `<layer>_lit`: gain per channel from the angle and distance of
    every light to the layer plane (half-Lambert, inverse-square falloff, spot cone). Without an ambient
    light layers keep 40 % of their own brightness, so lights read as pools in the dark;
  - a spot on a large plane (a wall, floor or backdrop covering ≥ 45 % of the frame) becomes a soft
    screen-blended pool layer `<plane>__pool_<light>` parented to the plane;
  - each cut-out gets a soft `shadow` effect `<layer>_cast` that lands where the strongest point/spot
    light throws it onto the nearest layer behind (offset, softness and opacity grow with the gap).
  - Moving lights or layers are sampled over time (linear keys); static scenes get static values.
- Helpers (light pools, light shafts, dust planes) take no light and cast no shadow.

WHEN TO USE: a lamp, window, torch, TV, police light or fire motivates the scene; dark interiors,
interrogation and noir looks; any time a cut-out looks pasted on (a cast shadow on the wall behind
sells the depth).

```json
{"op": "add_light", "id": "lamp", "kind": "spot", "position": [500, 120, -900], "target": "wall", "color": "#FFC98A", "intensity": 140, "cone": 45}
```

### update_light / remove_light / relight
`update_light {light, + any add_light key, time?, ease?}` — with `time` the change is a keyframe
(flicker, a light switching on). `remove_light {light | all: true}`. `relight {}` re-bakes after layers,
`make_3d` or the camera changed (the light ops relight by themselves).

```json
{"op": "batch", "commands": [
  {"op": "update_light", "light": "lamp", "intensity": 0, "time": 2.0},
  {"op": "update_light", "light": "lamp", "intensity": 140, "time": 2.4, "ease": "ease_out"}
]}
```

## Atmosphere through depth

### set_fog
`set_fog {color?, density?: 0-100, near?, far?, haze?: true, enabled?: false}` — depth fog / aerial
perspective on 3D layers. It is the comp's existing fog (`set_comp {fog}`), not a second system:
`near` / `far` are px from the camera or a band name (`sky` = 4×, `far` = 2×, `mid` = 1×, `near` = 0.7×,
`front` = 0.45× the home distance). `haze: true` also tints the haze `make_3d` put on far layers to the fog
colour. `density: 0` or `enabled: false` turns it off.

WHEN TO USE: mountains, cities at dawn, battlefields, anything where distance should fade.

```json
{"op": "set_fog", "near": "mid", "far": "sky", "density": 55, "color": "#9AA8B8", "haze": true}
```

### light_shafts
`light_shafts {from?: [x, y] | top_left|top|top_right|left|right, angle?, color?, amount?, depth?, flat?, start?, duration?, id?}`
— god rays on a large soft-edged plane placed in depth (default 1.5× the home distance, between the
mid set and the background), screen-blended, so they parallax with the camera. `angle` defaults to
pointing at the frame centre. `flat: true` puts them on top as a 2D overlay.

WHEN TO USE: window light into a room, churches, forests, dusty warehouses, a hopeful beat.

```json
{"op": "light_shafts", "from": "top_left", "color": "#FFE2B0", "amount": 40, "depth": 1.5}
```

### depth_dust
`depth_dust {depths?: [bands or factors], amount?, speed?, color?, start?, duration?, id?}` — floating
dust motes on several depth planes (default `[1.15, 1.7, 2.8]`). Each plane overfills the frame, near
motes are bigger and faster, so a camera move shows real parallax. Planes nearer than 1.0 limit how far
`camera_shot` can push in (the camera keeps 30 px from every layer).

WHEN TO USE: under every slow camera move in an interior, archive or desert scene.

```json
{"op": "depth_dust", "depths": [1.1, 1.8, 3], "amount": 30, "color": "#FFF1DC"}
```

## Camera rigs (one op each)

All rigs write dense linear keys along the exact curve, eased as a whole (so there is no stop between
keys), keep the start frame where the camera is, grow full-frame backgrounds that the move would uncover
and log a note if the camera passes closer than 30 px to a layer.

- `orbit_rig {target?: layer | point?: [x, y, z], angle? (30, + = right), direction?, centered?, lift?, push? (0.08), start?, duration? (4), ease?}`
  — level arc around the target; the aim settles on the target in the first 40 %. `centered: true`
  swings ± half the angle around the current view (starts with a cut). Over ~70° flat layers go edge-on.
- `dolly_rig {target? | point?, distance? | to? (0.5), truck?, direction?, dolly_zoom?, start?, duration?, ease?}`
  — travel toward the target (negative = pull out), optional sideways truck; `dolly_zoom: true` = the
  vertigo shot (target keeps its size while the background stretches). Stops 90 px in front of the target.
- `crane_rig {target? | point?, height?, direction?: up|down, swing?, reach?, look?: "level", start?, duration?, ease?}`
  — jib rise / sink, optional swing around the target and reach toward it; tilts to keep the target
  unless `look: "level"`.
- `handheld {amount? (35), speed? (1), seed? (1), roll? (true), start?, duration?}` — deterministic
  hand-held breathing on the camera's X/Y/Z Rotation; position and aim are untouched, so it rides on top
  of any other move. Same seed = same shake on every export. 2D camera: use `camera_shake`.

WHEN TO USE: orbit for a hero object or a person you introduce; dolly for "closer to the truth"; crane
for opening a location; handheld for tension, reconstructions, war and crime scenes.

```json
{"op": "batch", "commands": [
  {"op": "dolly_rig", "target": "suspect", "to": 0.4, "start": 1, "duration": 5},
  {"op": "handheld", "amount": 25, "seed": 7, "start": 0, "duration": 8}
]}
```

### camera_path
`camera_path {points: [{time, position: [x, y, z] | distance, look_at: [x, y, z] | layer id, ease?, zoom? | lens_mm?}, ...], overlap? (0.25)}`
— one continuous take through several sets (Magnates Media style). The camera follows a smooth spline
through every point and never stops at the middle ones; the aim runs ahead of the travel by `overlap`
of a segment, so the turn to the next set overlaps the move (no camera that moves, stops, then turns).
A point repeated without change becomes a slow 3 % push-in instead of a dead hold. `distance` places
the camera that many px in front of `look_at`. `ease` shapes the segment arriving at that point.

WHEN TO USE: a long voice-over paragraph walking through several 3D sets laid out side by side or one
behind the other.

```json
{"op": "camera_path", "overlap": 0.3, "points": [
  {"time": 0, "position": [960, 540, -2667], "look_at": [960, 540, 0]},
  {"time": 4, "look_at": "office_desk", "distance": 900},
  {"time": 8, "position": [3800, 500, -1400], "look_at": "factory", "lens_mm": 35},
  {"time": 12, "look_at": "factory_gate", "distance": 500}
]}
```

## Layered import

### import_layered
`import_layered {files: [media ids], naming?: "prefix" | {prefix: band}, fit?: cover|contain, start?, duration?, id_prefix?, make_3d? (true), haze?, contact_shadows?}`
— PNG layers exported from one artwork (Photoshop "Export Layers to Files", Midjourney/Flow cut-outs on
the same canvas) become a ready 2.5D stack. Bands from the file-name prefix: `bg_`, `background_`, `sky_`
→ sky; `far_` → far; `mid_` → mid; `char_`, `person_`, `subject_` → mid, in front of the mid set; `prop_`,
`object_` → near; `fg_`, `foreground_` → front. Unknown names are placed by `make_3d`'s guess (and
logged). All layers share one scale (cover by default) so they line up, then `make_3d` runs: the first
frame looks exactly like the flat artwork. PSD files are not read (export the layers as PNGs first).

WHEN TO USE: any illustrated or AI-generated scene that comes as separate layers.

```json
{"op": "import_layered", "files": ["bg_sky.png", "far_city.png", "mid_street.png", "char_officer.png", "fg_fence.png"]}
```

## Extruded 3D text upgrade

### extrude_text
`extrude_text {layer, depth?, color?, bevel?: true | amount | {amount, size, color}, sweep?: true | {start, duration, width, color, opacity, repeat}}`
— on a text layer: sets the existing `extrude` (default 12 % of the font size), adds a lit bevel rim on
the top-left edges (`<layer>_bevel`, a light copy just behind the face) and/or a reflection sweep
(`<layer>_sweep`, a bright copy over the face seen through a soft band that crosses the letters;
`repeat` seconds repeats it). Both are parented to the text, so they follow its moves and animator.
`bevel: false` / `sweep: false` remove them.

WHEN TO USE: big documentary titles, years and numbers that should feel like metal or stone.

```json
{"op": "extrude_text", "layer": "year", "depth": 22, "color": "#6B4A1E", "bevel": {"amount": 80}, "sweep": {"start": 1.2, "duration": 1.0}}
```

## Notes

- Lights are baked: after you move layers, re-run `make_3d` or change the camera, run `relight`.
- 3D models (GLB) are not supported; see `docs/v4/scene3d_models_feasibility.md`.
