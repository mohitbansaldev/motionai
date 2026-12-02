### v4-looks: colour, texture, looks, shape repeater and overlays

New in this batch: eight effects, saved and built-in looks, a shape repeater, stroke taper and full-frame overlays.
Every op runs as one undo step. Every effect parameter can be keyframed with `set_effect_param {..., time}`.

#### Look effects (`add_effect {layer, effect, id?, params?}`)

| Effect | Params (default) | WHEN |
|---|---|---|
| `curves` | `master`, `red`, `green`, `blue`: 5 output levels 0–100 at inputs 0/25/50/75/100 % (identity `[0,25,50,75,100]`); `amount` 100 | Exact contrast and toe/shoulder control. Use an S-curve `[0,20,50,80,100]` for punch and lifted blacks `[8,28,52,74,92]` for a faded print. |
| `color_keep` | `color` "#D61E24" (the hue to keep), `tolerance` 28 (hue range °), `softness` 35, `boost` 15, `amount` 100 | The red-on-black-and-white documentary look: blood, a flag, a red file, one person's coat. |
| `tv_scan` | `lines` 35, `pitch` 4 px, `split` 20 (RGB split), `roll` 30 (rolling bar), `speed` 1 | Archive footage shown "on a TV", surveillance feeds, broadcast inserts. |
| `dust_scratches` | `dust` 40, `hairs` 25, `scratches` 30, `color` (light specks), `fps` 12 (film frames per second) | Archive or 1950s footage. Combine it with `grain` and `gate_weave`. |
| `halftone` | `size` 10 px (dot cell), `angle` 45, `sharpness` 70, `ink` "#161412", `paper` "#F0E8D6", `amount` 100 | Old newspaper photos and propaganda posters. |
| `burnt_edges` | `amount` 45 (burn depth), `roughness` 60, `char` 70, `color` (scorch), `variant` 0 | Old letters, maps and treaties: a page "from history". The layer is cut to the burnt outline and gets a scorched rim. |
| `inner_shadow` | `distance` 8, `angle` 60, `blur` 10, `opacity` 60, `color` black | Pressed-in or cut-out paper, recessed screens. |
| `bevel` | `depth` 6, `softness` 4, `angle` 60 (the direction the light travels), `highlight` 55, `shadow` 55 | A raised edge on badges, plaques and title text. Keep it subtle (depth 3–8). |

Notes:
- `curves`, `color_keep`, `halftone`, `tv_scan`, `inner_shadow` and `bevel` render from a snapshot of the layer, like `bloom`.
  On a **live video** in the editor preview they show the video unaffected. Export uses decoded frames, so the effect is applied there.
- `curves` is drawn as 8 straight segments per channel (a 1D LUT per channel). A falling curve is flattened, so a curve can never invert.
- **`lut` (.cube) is not available.** The renderer has no 3D-LUT path: Flutter colour filters are 4×5 matrices, and there are no custom shaders here.
  Build looks with `curves` + `grade` instead.

Example:
```json
{"op":"add_effect","layer":"photo","effect":"color_keep","params":{"color":"#C8141E","tolerance":24,"boost":20}}
```

#### Saved and built-in looks

- `save_look {name, from: layer}`: saves the layer's whole effect stack in the project (`project.looks`, like recipes). Keyframes are stored relative to the layer start. `contact_shadow` and `chroma_key` are left out.
- `apply_look {name, layers?: [ids], start?, duration?, amount?, id?}`:
  - **Without `layers`:** puts the look on a full-frame **adjustment layer** `look_<name>` at the top, which affects every layer below it. `amount` sets that layer's opacity (%). Applying the same look again replaces it.
  - **With `layers`:** the look's effects go onto each listed layer, replacing effects of the same type. Keyframes start at the layer's start (or at `start`).
- `list_looks {}` prints `{"builtin": [...], "saved": [...]}` to the log. `delete_look {name}` removes a saved look.
- Built-in documentary looks:

| Look | What it does |
|---|---|
| `archive_warm` | lifted blacks, warm and desaturated, grain, light dust and scratches, vignette |
| `cold_case` | cold and blue, desaturated, deep vignette |
| `newsroom` | clean broadcast contrast with a slight cool tint |
| `night_ops` | dark green night look, heavy grain |
| `parchment` | sepia duotone with paper texture |
| `red_alert` | `color_keep` red, the rest black and white |
| `teal_orange` | teal shadows and orange skin |
| `mono_ink` | hard black and white with grain |

WHEN: use one look per chapter or mood. Use `red_alert` for blood or danger beats, `archive_warm` for flashbacks, `cold_case` for an investigation.
Never stack two looks on the same adjustment layer: replace one look with another instead.

```json
{"op":"apply_look","name":"archive_warm","start":12,"duration":8}
```

#### apply_look_to_below

`apply_look_to_below {layer, layers?: [ids], remove?: false}` copies a layer's effects onto every visual layer below it that is on screen at the same time, or onto the listed `layers`. Same-type effects are replaced and keyframe times are kept. `remove: true` deletes the source layer afterwards.

Real adjustment layers already exist (`add_layer {type:"solid", adjustment:true, color:"#00000000"}`) and are usually the better choice.
Use `apply_look_to_below` when each layer must carry the look itself, for example before `precompose`, or when only some layers below should get it.

```json
{"op":"apply_look_to_below","layer":"grade_tmp","remove":true}
```

#### Shape layers

- `repeater {layer, copies 5, offset [80,0] px, rotation 0 (° per copy), scale 100 (% per copy), opacity_end 100, stagger 0 (s per copy)}`:
  - Works like the After Effects shape repeater, built as real layers: `<layer>_rep1` … `_repN` go under the original.
  - Offset, rotation and scale compound per copy, and opacity ramps down to `opacity_end` %.
  - It works on any layer and copies its animation. Running it again replaces the copies.
  - WHEN: radiating rings, echo trails, stacked cards, sunbursts.
- `taper` on `add_layer` / `update_layer` of a shape: `taper: 30` (both ends, %), `[start %, end %]` or `"none"`.
  - The stroke thins to a point like a pen line, and it animates with `trim`.
  - It is not combined with `dash`.
  - WHEN: hand-drawn arrows, map routes, underlines.

```json
{"op":"repeater","layer":"ring","copies":6,"scale":115,"opacity_end":10,"stagger":0.08}
```

#### Overlays

`add_overlay {kind, blend?, amount?, start?, duration?, fade 0.4, id?}` adds a full-frame layer `overlay_<kind>` at the top. It is built from existing effects and fades in and out over `fade` s.

| kind | Built from | Default blend |
|---|---|---|
| `light_leak` | `light_leak` | screen |
| `film_burn` | fast `light_leak` + `flicker` | add |
| `vhs` | adjustment layer: `color` + `tv_scan` + `chromatic_aberration` + `grain` | (adjustment, blend ignored) |
| `grain_heavy` | `grain` size 3 | overlay |
| `bokeh` | `particles` bokeh | screen |
| `embers` | `particles` dust in orange + `deep_glow` | add |
| `smoke_drift` | `particles` smoke | screen |
| `cloud_clear` | `particles` clouds whose amount falls to 0 by the end (the clouds clear) | normal |

WHEN:
- Openings and flashbacks: `vhs`, `film_burn`.
- Fire and war stories: `embers`, `smoke_drift`.
- Dreamy or nostalgic beats: `bokeh`, `light_leak`.
- A reveal from the sky: `cloud_clear`.

```json
{"op":"add_overlay","kind":"film_burn","start":4.5,"duration":1.2,"amount":80}
```
