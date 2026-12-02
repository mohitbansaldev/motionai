# HANDOFF: push and finish MotionAI v4 ("100x" build)

For **Claude Code on Mohit's PC**. Read all of this before running anything.

## What this is
A large feature build for MotionAI, written in a cloud chat that **could not compile, test or push**.
About 19,000 new lines across 10 feature batches (all 10 included, transitions too). It has **never been compiled**. Your job is to get it
onto GitHub and make the CI build green.

Files in this folder (`Documents\MotionAI\v4-100x`):
- `v4-100x.bundle` — git bundle with every v4 commit. Base: `feat/windows` at `0bcd5f6` (win-46).
- `v4-100x.patch` — the same change as one diff, fallback only.
- `HANDOFF_V4.md` — this file. `README.txt` — short version for Mohit.

## Rules (Mohit's)
- Push only to branch **`feat/v4-100x`**. **Never push to `main`** (main publishes the phone build).
  Never force-push `main` or `feat/windows`.
- Do not touch `.github/`, `android/`, signing files, or add packages to `pubspec.yaml`.
- No tokens or keys pasted anywhere. Work yourself; don't hand Mohit manual steps.
- Don't take control of his screen.

## Step 1: get the commits
```
cd <a clone of https://github.com/mohitbansaldev/motionai>   (clone it if there is none; do NOT use Documents\MotionAI itself, that is an old V1 copy)
git fetch origin feat/windows
git bundle verify "%USERPROFILE%\Documents\MotionAI\v4-100x\v4-100x.bundle"
git fetch "%USERPROFILE%\Documents\MotionAI\v4-100x\v4-100x.bundle" +feat/v4-100x:feat/v4-100x
git checkout feat/v4-100x
git log --oneline -15
```
If the bundle fails: `git checkout -b feat/v4-100x 0bcd5f6` then `git apply --index v4-100x.patch` and commit.

Use the `+` (force) form above: an earlier, buggier copy of this bundle was delivered first; this one replaces it.
Nothing from the earlier copy was ever pushed.

## Step 2: compile locally if Flutter is installed (fastest loop)
```
flutter pub get
flutter analyze
flutter test
```
If Flutter isn't installed on the PC, use CI: push and read the logs (`gh run list`, `gh run view --log-failed`).
`.github/workflows/check.yml` runs analyze + tests on every branch push.

## Step 3: fix until green
- Fix compile errors first, then analyzer warnings (`flutter_lints`), then failing tests.
- Each batch's own tests are `test/v4_<batch>_test.dart`. Several tests assert **hand-computed numbers**
  (positions, counts, tolerances) because the authors could not run them. If a v4 test fails only on a
  numeric expectation and the behaviour is right, correct the expectation; if behaviour is wrong, fix code.
- Pre-existing tests must keep passing. Don't weaken them.
- After editing `docs/MOTIONAI_MANUAL.md`, run `python tool/gen_manual.py` (test/manual_test.dart checks it).
- Already checked in the cloud: every Dart file has balanced brackets and terminated strings (a real tokenizer,
  not the compiler), no duplicate op names, component types or dispatch cases across batches.
- Commit in small steps; push to `feat/v4-100x`.

## Where each batch lives (commit messages start with `v4-<batch>`; code marked `// v4-<batch>`)
| Batch | New files | Risk notes from the authors |
|---|---|---|
| maps (batch 1) | `geo_spec.dart` regions, `geo_commands.dart` geo_attach, `test/v4_maps_test.dart` | written by the lead |
| maps2 | `lib/core/geo/maps2_geo_spec.dart`, `lib/ui/preview/fx/maps2_geo_painter.dart` | `ui.Gradient.linear` with TileMode, `saveLayer(null, …)`; flag fill perf |
| anim | `anim_modifiers.dart`, `ease_presets.dart`, `marker.dart`, `anim_links.dart`, `anim_commands.dart` | touches `AnimProp.valueAt` (core!), evaluator, easing parse; nullable promotion in closures |
| text | `text_range.dart`, `text_v4.dart`, `text_commands.dart`, `components_text.dart`, `text_fx_v4.dart` | `TextPainter.getLineBoundary`, `computeLineMetrics`; pixel tests |
| evid | `components_v4_evid.dart` | Matrix4 use in loupe; `clear_keyframes` usage |
| layout | `components_v4_layout.dart` | depth order of 3D cards; numeric test tolerances |
| scene3d | `scene3d_commands.dart`, `scene3d_lights.dart`, `scene3d_rigs.dart` | null-aware map entries, definite assignment of `look` |
| looks | `looks_math.dart`, `looks_painters.dart`, `looks_commands.dart` | colour-matrix assumptions; records in a const map; `shape_painter.dart` taper |
| trans | `doc_transitions_v4_trans.dart`, `v4_trans_painters.dart` (if present) | template families `doc_tr_<type>` must exist for each new transition |
| auto | `auto_sound_design.dart`, `auto_peaks.dart`, `auto_commands.dart` | Dart 3 record patterns |
| ui | `lib/ui/design/*` (tokens, widgets, palette, shortcuts, workspaces, render card) | edits `editor_screen.dart`, `timeline_view.dart`, `theme.dart`; `MButton` named constructors |

Full author reports are summarised in each batch's `docs/v4/*` and in the manual chapter 21.

## Step 4: when green
1. Tell Mohit it's green, with the commit hash.
2. Ask him before making a release / merging anywhere. Don't merge to main.
3. If the release workflow builds Windows installers from a tag, give him the exact command and let him choose.

## Known not done
- Real 3D models (GLB) and `.cube` LUTs: the engine can't render them; see `docs/v4/scene3d_models_feasibility.md`.
- UI for modifiers, markers, range text animators (commands only).
- Analysis docs: `docs/NR_DEEP_ANALYSIS.md`, `docs/NR_CLIP_ANALYSIS.md`.
