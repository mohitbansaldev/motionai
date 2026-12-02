# GLB / 3D model import in MotionAI: feasibility (v4-scene3d)

Status: **not implemented**. This note says what it would take in this engine and recommends a path.

## How the engine draws 3D today

- Every 3D layer is a flat rectangle ("postcard", like After Effects Classic 3D). `Evaluator` builds a
  per-layer 4×4 matrix (camera projection × world matrix, w-normalised for compositor blurs) and sorts 3D
  layers far → near (`stackedDepthKeys`); `layer_view.dart` draws each layer as a Flutter widget inside a
  perspective `Transform`, with effects applied as widgets/painters.
- There is no depth buffer, no triangle rasteriser and no GPU shader pipeline for geometry (the only
  shaders are fragment shaders declared in `pubspec.yaml`). Export renders the same widget tree frame by
  frame, so anything a model renderer produces must end up as an image a layer can draw.
- Packages that exist: `vector_math` (matrices), `image` (pure-Dart decode/encode). No glTF parser.
  New packages cannot be added in this build.

A model therefore has to become **an image per frame** (or a set of images) that one layer shows,
sorted against the other postcards by one depth (a model cannot interpenetrate a postcard).

## Option A: pure-Dart software rasteriser

Parse GLB (binary glTF 2.0: 12-byte header, JSON chunk, BIN chunk; meshes as typed accessor views),
transform vertices with the active `Camera3DState`, rasterise triangles into an RGBA buffer with a
z-buffer, shade (base colour texture + one or two lights from `SceneLights`), and hand the buffer to the
layer as a `ui.Image` each frame.

- Work: GLB/glTF parser (accessors, buffer views, sparse accessors, node hierarchy, materials, KHR
  texture transform; Draco / meshopt compressed files would be out), PNG/JPEG texture decode via
  `image`, clipping, perspective-correct UVs, z-buffer, MSAA or FXAA, a decode-to-`ui.Image` path that
  works in both preview and export. Roughly 2,500–4,000 lines plus tests.
- Speed: Dart on one core fills maybe 20–60 M pixels/s. A 1080p frame with a 30k-triangle model covering
  a third of the frame is ~0.7 M pixels shaded: workable at preview quality in an isolate, slow at
  export (seconds per frame with 4× supersampling). Android is 3–5× slower.
- Look: hard to make premium. No PBR, soft shadows or ambient occlusion without a lot more work; it
  tends to look "computer-made", the opposite of the hand-made documentary look Mohit wants.
- Risk: medium (pure Dart, testable headless), but high cost for a mediocre result.

## Option B: flutter_gpu (Impeller 3D)

`flutter_gpu` gives vertex/fragment shaders, render passes and depth textures from Dart; the
`flutter_scene` package builds a glTF scene renderer on top of it.

- Work: a model layer that renders its scene into an offscreen texture with the comp camera, then
  composites it like any layer. Much less code than A (the package does glTF + PBR).
- Blockers here: `flutter_gpu` is experimental, needs the Impeller backend and specific Flutter channel
  / engine flags; Impeller on **Windows desktop** (Mohit's main target) has not been the default
  backend; the Android build is Impeller already. It also needs new packages and an offline shader
  bundle build step, which this build may not add. API churn between Flutter releases is likely.
- Risk: high today (platform support and toolchain), best quality and speed once it is stable.

## Option C: pre-rendered turntable sprites (recommended now)

Render the model **outside** the app (Blender, which Mohit already uses with an RTX 4060, or any
glTF viewer) as a turntable: N frames around the vertical axis (e.g. 72 frames = every 5°, optionally
2–3 elevations), transparent PNGs, plus an optional shadow pass. MotionAI imports the folder as one
"model sprite" layer: a 3D postcard that always faces the camera (billboard) and picks the frame whose
angle matches the camera's angle to the model at that moment, so an `orbit_rig` really goes around it.

- Work in the engine: a sprite-sheet layer (a list of media ids + angles), the frame choice in
  `Evaluator` from the camera-to-layer azimuth/elevation, billboard orientation, a cross-fade between
  neighbouring frames, contact shadow from the existing `contact_shadow` effect, lighting through the
  same `<layer>_lit` grade as other layers. Roughly 400–700 lines, all in existing paths (image layers,
  `MediaAsset`, effects) and fully testable without a GPU.
- Look: the best of the three, because the frames come from a real renderer (Cycles/Eevee: PBR, soft
  shadows, AO, motion-blur-free sharp frames) and still get the app's grade, fog, DOF and grain.
- Limits: only the angles that were rendered (fine for orbits, dollies and cranes within the rendered
  elevations); no deformation/animation unless frames are rendered per time too (a second sprite axis);
  a model is one depth for sorting.
- A small Blender script (outside the app) can produce the frames + a JSON manifest that
  `import_layered`-style naming could pick up (`model_<name>_az###_el##.png`).

## Recommendation

1. **Now: Option C**, turntable sprites. It fits the postcard engine, the export path and the
   documentary look, needs no new packages and works the same on Windows and Android.
2. **Watch Option B**: when `flutter_gpu` / Impeller are stable on Windows desktop in the Flutter
   version the app ships with, add a real model layer on top of `flutter_scene` (render to texture,
   composite as a layer) behind a feature flag.
3. **Skip Option A**: a pure-Dart rasteriser costs the most and looks the most computer-made.
