# v4 "100x" build: brief for every helper agent

You are adding one feature area to **MotionAI**, Mohit's Flutter (Dart) motion-graphics editor for Windows
and Android. Base: branch `feat/v4-100x` (win-46 + v4-maps batch 1). Read `docs/HANDOFF.md` section 3
(architecture) and `docs/MOTIONAI_MANUAL.md` chapters 1 and 4 before writing code.

## Hard facts
- **There is no Flutter or Dart SDK here and you cannot install one.** You cannot compile, analyze or run
  tests. So: write conservative Dart that mirrors patterns already in the file you touch; re-read every
  line you write for types (`num` vs `double`: `.clamp()` returns `num`, add `.toDouble()`), nullability,
  missing imports, unused imports and unused variables (`flutter analyze` runs with `flutter_lints` in CI).
  Only call methods you have opened and read the signature of. Never guess an API.
- Do **not** push, do not touch `main`, do not edit `.github/`, `android/`, signing files or `pubspec.yaml`
  dependencies (no new packages: none can be fetched or verified).
- Work only in your own worktree. Commit your work there with a clear message
  (end the message with `Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>`).

## Rules that avoid merge conflicts (several agents run in parallel)
- Put new code in **new files** wherever possible, named with your batch prefix (given in your task).
- Shared hot files: `lib/core/commands/edit_commands.dart`, `lib/ai/command_spec.dart`,
  `lib/core/model/effects_catalog.dart`, `lib/core/presets/components.dart`, `lib/core/model/layer.dart`,
  `lib/ui/preview/layer_view.dart`, `lib/ui/editor_screen.dart`. Touch them only with the **smallest
  possible insertion**, wrapped in `// v4-<batch> >>>` … `// <<< v4-<batch>` markers, following how earlier
  batches hooked in (search for `win-40 >>>` or `V3-C >>>` for examples). Never reformat or reorder them.
- Do **not** edit `docs/MOTIONAI_MANUAL.md` or `lib/remote/manual_text.dart`. Write your manual text to
  `docs/v4/<batch>_manual.md` instead (same style as the manual: op signatures, fields, WHEN to use, one JSON
  example). The lead merges these and regenerates the embedded manual.
- New ops must be listed in an `ops` list reachable from `EditCommands.ops`, dispatched in
  `edit_commands.dart`, and documented in `command_spec.dart` (it is a raw `r'''` string: no `'''` inside).
- Some existing tests assert catalog counts or that every component / effect / transition is documented in
  `commandSpec` (see `test/v3_*_test.dart`, `test/manual_test.dart`). Grep the tests for anything your change
  could break and keep them passing by reading them.
- Add tests in `test/v4_<batch>_test.dart`, modelled on `test/win40_test.dart` / `test/v4_maps_test.dart`
  (pure-Dart command tests first; one widget "paints without exceptions" test if you add a painter).

## Mohit's taste (the product owner)
- Premium, photographed, hand-made documentary look (Nitish Rajput / Vox / Magnates Media). Nothing that
  looks computer-made or cartoonish. Smooth continuous motion, overlapping keyframes, no dead holds.
- No stamps (CONFIDENTIAL / verdict stamps). No depth-estimation models. No AI video.
- India is always drawn with India's official boundary.
- See `docs/NR_CLIP_ANALYSIS.md` for what his reference videos do and which gaps matter most.

## Your final report (short)
1. Branch name and commit hash. 2. Files added / changed. 3. Each new op / component / effect with a
one-line description. 4. Anything you are unsure will compile, with file and line. 5. What you left out.
