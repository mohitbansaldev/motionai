# MotionAI v4 UI: "Obsidian & Champagne"

Batch `v4-ui`. This document describes the visual direction, the design tokens, the reusable widgets
and the editor features added in this batch (command palette, shortcut map, workspaces, timeline
polish, render progress card).

## 1. Visual direction

MotionAI should feel like a precision instrument built for documentary work, not a toy and not a clone.

- **Not After Effects** (grey on grey, dense panels), **not DaVinci** (flat charcoal with saturated
  module colours), **not CapCut** (bright, rounded, consumer). MotionAI is *obsidian*: near-black
  surfaces with a faint cool tint, lifted in four quiet steps, with **one** warm accent, champagne gold.
- **Gold means "this matters"**: the primary action of a view (Export), focus, the playhead time,
  the selected tab, keyframes. If everything is gold nothing is, so a view has at most one gold button.
- **Steel blue means "live value"**: numbers you can drag, connection status, links.
- **Hairlines, not boxes**: 1 px borders (`stroke`, `strokeHi`) and soft, wide shadows give depth.
  No hard drop shadows, no glossy gradients except the gold primary.
- **Calm motion**: short, decelerating transitions (130 to 300 ms, `easeOutCubic`). Nothing bounces.
- **Numbers never jitter**: timecode, frame counts and values use tabular figures.
- **Layer colours are muted jewel tones** (steel blue, jade, copper, rose, amethyst, teal, graphite,
  brass) so a busy timeline reads by type without shouting over the picture or the gold.

## 2. Tokens

Colours live in `MA` (`lib/ui/theme.dart`) so every existing screen keeps working. Scales live in
`lib/ui/design/tokens.dart`.

### Surfaces (elevation)

| Token | Colour | Use |
|---|---|---|
| `MElevation.canvas` = `MA.bg` | `#07080A` | app canvas, behind panels |
| `MElevation.e1` = `MA.surface` | `#0F1114` | panels, bars, timeline body |
| `MElevation.e2` = `MA.surface2` | `#15181C` | cards, fields, menus, alternate timeline rows |
| `MElevation.e3` = `MA.surface3` | `#1D2126` | hover / selected rows, raised controls, timeline header and ruler, clip body |
| `MElevation.e4` = `MA.surface4` | `#262B31` | floating: tooltips, toasts, selected tab chip |

`MElevation.level(n)` returns the surface for 0..4. Borders: `MA.stroke` `#23272D`, `MA.strokeHi` `#343A42`.
Washes: `MA.hover` (8 % white), `MA.pressed` (12 % white), `MA.scrim` (60 % black, behind dialogs and the palette).

### Accent and states

| Token | Colour | Use |
|---|---|---|
| `MA.accent` / `accentHi` / `accentLo` | `#E2B65D` / `#F4D592` / `#B8863A` | champagne gold; `MA.gradient` blends the three |
| `MA.onAccent` | `#1A1206` | text and icons on gold |
| `MA.accent2`, `MA.info` | `#7FB2E5` | steel blue: live values, info |
| `MA.success` / `warning` / `danger` | `#5FCB8B` / `#F0B44C` / `#EF6A6A` | states |
| `MA.text` / `textDim` / `textFaint` | `#EDEDE8` / `#8D939C` / `#5C626B` | type |

### Semantic layer colours (`MLayer`, also `MA.layer*`)

| Layer | Token | Colour |
|---|---|---|
| video | `MLayer.video` | `#5B8DD6` steel blue |
| image | `MLayer.image` | `#4FA98A` jade |
| text | `MLayer.text` | `#D9955B` copper |
| shape | `MLayer.shape` | `#C96A8E` rose |
| solid | `MLayer.solid` | `#8E78C8` amethyst |
| audio | `MLayer.audio` | `#3FA7B5` teal |
| null | `MLayer.nullObject` | `#7D838C` graphite |
| precomp | `MLayer.comp` | `#A89A52` brass |
| camera | `MLayer.camera` | `#E2B65D` champagne (the accent) |
| keyframe | `MLayer.keyframe` | `#F2C94C` |

`layerColor(type)` in `lib/ui/common.dart` now returns `MLayer.color(type)`, so every place that
already coloured by layer type (timeline, layer lists, bulk panel) picks the tokens up.

### Type (`MType`), Inter throughout

| Style | Size / weight | Use |
|---|---|---|
| `display` | 22 / 700 | screen titles |
| `title` | 16 / 700 | dialog titles |
| `heading` | 13.5 / 700 | card titles, empty-state titles |
| `body`, `bodyDim` | 13 / 400 | text |
| `label` | 12 / 600 | buttons, chips |
| `caption` | 11 / 500 dim | hints, footers |
| `overline` | 10.5 / 800, +1.4 tracking, upper case | panel titles ("LAYERS") |
| `timecode` | 13 / 700 gold, tabular | playhead time, progress numbers |
| `value` | 12 / 600 steel blue, tabular | slider read-outs |
| `key` | 10.5 / 700, tabular | keycaps |

### Spacing, radius, shadow, motion

- `MSpace`: xxs 2, xs 4, sm 8, md 12, lg 16, xl 24, xxl 32.
- `MRadius`: xs 4, sm 6, md 10 (buttons, fields), lg 14 (panels, cards), xl 18 (sheets), pill 999.
- `MShadow`: `none`, `low` (8 blur), `mid` (18 blur, panels), `high` (40 blur + 6 blur contact, floating),
  `gold` (warm glow under a hovered primary button).
- `MMotion`: instant 80 ms, fast 130 ms (hover, chips), base 190 ms (collapse, toasts), slow 300 ms;
  curves `standard` = easeOutCubic, `emphasized` = easeInOutCubic, `exit` = easeInCubic.
- `mFormatDuration(seconds)`: "42 s", "1 m 05 s", "2 h 03 m".

### ThemeData

`MA.theme()` keeps every win-43 component theme and adds (marked `v4-ui`): hover / focus / highlight /
splash washes, a gold caret and text selection, `ExpansionTileThemeData`, FAB and badge themes. The
whole app picks these up without screen rewrites.

## 3. Widgets (`lib/ui/design/widgets.dart`)

| Widget | What it is |
|---|---|
| `MButton.primary / .ghost / .icon` | the app button. Primary = gold gradient (one per view); ghost = surface2 with hairline; icon = square, transparent until hover. `selected`, `dense`, `tooltip` + `shortcut` |
| `MPanel` | titled panel (overline title, optional icon and actions); `collapsible` folds the body with an animated chevron; `expand` fills a bounded parent |
| `MTabs` | compact segmented tabs; the selected tab is a raised e4 chip with a gold hairline |
| `MTooltip` | tooltip with the shortcut in gold after the message ("Split   S") |
| `MKbd` | keycap for shortcut hints |
| `MSlider` | label + tabular value read-out + slider (clamps out-of-range values) |
| `MChip` | pill: filter, tag or status (`color` adds a type dot) |
| `MEmptyState` | gold ring icon, title, why / what-to-do line, optional shortcut keycap and primary action; `compact` for side panels |
| `MToast.show(context, msg, kind:)` | floating message (info / success / warning / error), one at a time, leaves by itself |

## 4. Editor features

- **Command palette** (`lib/ui/design/command_palette.dart`): **Ctrl+K** in the editor, or the search icon
  in the top bar (desktop). Fuzzy search (`lib/ui/design/fuzzy.dart`: substring hits on word starts rank
  first, then letters in order; every typed word must match). ↑ ↓ / PgUp PgDn move, Enter runs, Esc closes.
  Entries: every op in `EditCommands.ops` with a human label, all effects (on the selected layer), all
  components (opens the Doc Kit form), all available templates (opens the gallery on that category),
  layer in/out animations, shot-to-shot transitions (on two selected layers), looks, camera modes and
  moves, panels and sheets, dock tabs, workspaces, transport, undo/redo, save, import, export, rename.
  Ops with a safe default run at once with the same defaults the Add panel uses (text layer, fade in/out,
  split at the playhead, parallax rig over all visual layers, cinematic look, 3D camera, India geo
  fly-in…). Other ops open a small JSON dialog prefilled with the op and the selected layer, with that
  op's line from the command reference above it.
- **Shortcut map** (`lib/ui/design/shortcuts.dart`): `MShortcuts.all` is the one list of shortcuts
  (id, keys, label, category). F1, `/`, the rail button and the menu now open a searchable cheat sheet
  grouped by category. Rows in the old list in `editor_screen.dart` that the map does not know yet are
  still shown (under "More"), so nothing disappears. Key handling itself is unchanged in `_onKey`; only
  Ctrl+K is new.
- **Workspaces** (`lib/ui/design/workspaces.dart`): Edit, Animate, Maps, Colour, Audio. Each shows or
  hides the existing panels (left Add drawer, right panel dock), puts a dock tab in front and sets the
  timeline height. Switch from the pill in the top bar (desktop) or the palette. The choice is saved to
  `<app support>/settings/workspace.txt`, next to `export_dir.txt` (the export screen's mechanism) and
  restored when a project opens.
- **Timeline polish**: surfaces from the elevation tokens; clips are an obsidian body tinted by layer
  type with a solid type bar on the left edge, lifting on hover and selection; a type colour bar in the
  row header (camera = champagne); keyframe diamonds use the keyframe token (dimmed when the layer is not
  selected). Marker drawing is deliberately not part of this batch.
- **Empty states**: Layer panel and Effects panel with nothing selected.
- **Render progress card** (`lib/ui/design/render_progress_card.dart`) on the export screen: phase,
  output size / fps / length, gold progress bar, percent, time left (after 2 %), elapsed, render speed
  (fps) and frames, with the win-30 unfocusable Cancel button that still asks for confirmation.
