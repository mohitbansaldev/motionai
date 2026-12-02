### Evidence & character kit 2 (v4-evid)

Eleven `add_component` types for the documentary evidence and character beats seen in the Nitish Rajput
references (magnifier, analyzing bar, faceless flag-head figures, hands, held polaroids, light-door reveal,
newspaper front pages, clipboards, web / post / document cards, cross-out grids, floating question marks).
Like every component: one command = one undo step, a null group `<id>_g` with children `<id>_<part>`, and
`start` / `duration` / `x` / `y` / `enter` / `exit` work as usual. Points and sizes: a value 0..1 is a fraction of the
frame (or of the stated reference), a larger value is in pixels. Everything is drawn photographed: paper textures,
soft drop and contact shadows, slight tilts, expo / back eases with overshoot. There are no stamps.

#### loupe
`{type: "loupe", target, points?, zoom?, size?, dwell?, travel?, from?, handle?, handle_angle?, ring_color?, exit?}`

- `target`: the layer to magnify. It must be a visible layer (image, video, text, shape or comp), not a group null.
  For an article, use its page image `<article id>_a0_img`.
- `points`: `[[x, y], ...]`, the lens stops in comp px or 0..1. The default is two spots on the target.
- `zoom` 2 · `size` 0.3 (× frame height) · `dwell` 0.9 s · `travel` 0.6 s (both shrink to fit a short duration) ·
  `from` [x, y], where the lens slides in from · `handle` true · `handle_angle` 42 · `exit` `"slide"` | `none`.
- Layers: `<id>_zoom` is a duplicate of the target, scaled about the lens centre and track-matted to `<id>_clip`.
  It sits above the target. Around it are a dark rim, an inner shadow, a glass tint, a gloss and a soft shadow.

WHEN: "look closely", or a small detail in a document or photo (a name, a signature, a date, a face in a crowd).

```json
{"op": "add_component", "type": "loupe", "id": "lp", "target": "ar_a0_img", "points": [[0.42, 0.38], [0.6, 0.55]], "zoom": 2.2, "start": 3, "duration": 3.5}
```

#### analyzing_bar
`{type: "analyzing_bar", label?, done?, from?, to?, time?, x?, y?, width?, color?}`

A small dark HUD plate with a pulsing lamp, `LABEL…` and a ticking `NN%`. A glowing bar fills over `time`
(by default it is full 1 s before the end). When the bar is full, `done` (e.g. "MATCH FOUND") replaces the label.
Defaults: `label` "ANALYZING" · `from` 0 · `to` 100 · `y` 0.8 h · `width` 0.26 w · `color` "#F2C230".

WHEN: an investigation, analysis or data-processing beat, next to an icon cluster or a photo.

```json
{"op": "add_component", "type": "analyzing_bar", "id": "ab", "label": "Analyzing black box", "done": "Data recovered", "time": 2.5, "start": 4, "duration": 4}
```

#### flag_head
`{type: "flag_head", person?, flag? | flag_media?, name?, role?, side?, x?, y?, height?, head?, flag_size?, flip?, mono?, exit?}`

A faceless figure. The person cut-out rises in from below (with no `person`, a dark faceless bust is drawn).
A round, shaded flag disc pops over the face, and a paper name plate (plus an optional red role tag) unfolds
under it. The figure drifts slowly and sinks out at the end (`exit: "sink"`).

- `flag`: a country code or name, drawn from flags.dart (unknown names get a disc with the code).
- `flag_media`: an image cropped to the circle, used instead of `flag`.
- `side`: left | center | right · `height` 0.72 (× h) · `head` [fx, fy], the face centre in the cut-out (0.5, 0.12) ·
  `flag_size` 0.25 (× figure height).

WHEN: a country, its leader or its people as a character ("India said…"). For two nations facing each other,
use two flag_heads with `side` left and right.

```json
{"op": "add_component", "type": "flag_head", "id": "in", "person": "suit_cutout", "flag": "IN", "name": "India", "side": "left", "start": 2, "duration": 5}
```

#### hand_prop
`{type: "hand_prop", hand?, tip?, from?, target? + at?, x?, y?, size?, bend?, angle?, travel?, carry?, contact_shadow?, exit?}`

A hand enters from a frame edge on an arc (motion path, motion blur). Its fingertip lands on the point,
pushes slightly past it and settles back, with a soft contact shadow under the fingers. At the end it
withdraws (`exit: "retreat"`).

- `hand`: a cut-out that points RIGHT in its file (it is mirrored when it comes from the right). Without it, a dark
  sleeve-and-hand silhouette with a shirt cuff is drawn.
- `tip`: [fx, fy], the fingertip in the file (0.96, 0.5) · `from`: left | right | top | bottom · `target`: a layer id,
  with `at` [fx, fy] as the point inside it (or give `x`, `y`) · `size` 0.55 (× h) · `travel` 0.7 s.
- `carry: true`: the target layer is parented to the hand. It rides in and ends exactly where it was (only for an
  unparented target with no position or rotation keyframes). The hand stays in frame.

WHEN: pointing at a person, place or item, or bringing a prop or photo into the frame (`carry`).

```json
{"op": "add_component", "type": "hand_prop", "id": "hd", "hand": "hand_point", "from": "right", "target": "map_india", "at": [0.4, 0.3], "start": 6, "duration": 3}
```

#### held_photo
`{type: "held_photo", media, caption?, caption_style?, hand?, grip?, from?, x?, y?, width?, tilt?, mono?, exit?}`

A polaroid (paper texture, sheen, photo recess) with a caption, held by a hand. It swings into frame,
overshoots and settles, drifts slowly, and is taken away at the end (`exit: "retreat"`).

- `caption_style`: `"marker"` (handwritten, written on) | `"strip"` (a black label strip).
- `hand`: a cut-out that comes from BELOW in its file, with `grip` [fx, fy] as the thumb tip. Without it, a dark
  hand silhouette is drawn.
- `from`: bottom | left | right · `width` 0.24 (× w).

WHEN: "this is the photo of…", evidence photos, or a person being remembered.

```json
{"op": "add_component", "type": "held_photo", "id": "hp", "media": "camp_1971", "caption": "Camp, 1971", "mono": true, "start": 8, "duration": 4}
```

#### light_door
`{type: "light_door", silhouette?, year?, label?, text_side?, height?, aspect?, hinge?, open?, color?, backdrop?, dust?, exit?}`

A slit of light opens on black into a glowing doorway (over `open` 1.6 s). Light spills on the floor, a
silhouette stands in the door with a long shadow, and the year (Anton, glowing) and the label (letter-spaced)
fade up beside it. The doorway closes at the end (`exit: "close"`).

- `silhouette`: a media id (drawn black). Without it a plain figure is drawn; `false` draws no figure.
- `hinge`: center | left | right · `backdrop` "#000000" | none · `dust` true.

WHEN: entering an era, a turning point, or a chapter opener.

```json
{"op": "add_component", "type": "light_door", "id": "ld", "silhouette": "man_walking", "year": "1947", "label": "The Partition", "start": 0, "duration": 5}
```

#### newspaper_page
`{type: "newspaper_page", masthead?, date?, edition?, headline, subhead?, photo? | photo: false, caption?, columns?, highlight?, highlight_column?, highlight_at?, zoom?, source?, paper?, backdrop?, tilt?, tilt3d?, mono?}`

A built front page. It has a masthead with double rules, a date line, a headline (DM Serif Display), a photo
slot (`mono` by default) and columns of greeked copy. There is a fold, a second sheet under it and aged
newsprint texture. The page rises in and settles from a 3D tilt (it lives in precomp `<id>_pc`, shown by 3D
layer `<id>_3d`; `tilt3d: false` keeps it flat in the comp).

- `highlight`: one readable sentence set in a column. It is swept yellow at `highlight_at`, and the page pushes in
  on it (`zoom` 1.35).
- `source`: a pink tag under the page.
- `backdrop`: none | newsprint_wall | paper_grey | grunge_navy | "#hex".

WHEN: a historical newspaper report, where the date and headline matter more than the text. With a real
screenshot, use `article` instead.

```json
{"op": "add_component", "type": "newspaper_page", "id": "np", "masthead": "THE STATESMAN", "date": "August 15, 1947", "headline": "Freedom at midnight", "photo": "nehru_speech", "highlight": "The flag was raised at the Red Fort.", "source": "Archive", "backdrop": "paper_grey", "start": 10, "duration": 6}
```

#### clipboard_doc
`{type: "clipboard_doc", title?, ref?, lines? | rows?, highlights?, interval?, desk?, pen?, width?, x?, y?, tilt?, tilt3d?}`

A clipboard lying on a desk, seen from above: a wooden board, a metal clip, a second sheet and a pen beside
it. The page has typewriter text (`lines`, Special Elite) or greeked lines (`rows` 7). The lines in `highlights`
(indexes; all by default) are highlighted one by one, `interval` 0.8 s apart.

- `desk`: "wood" | "#hex" | a media id | none.

WHEN: reports, case files, findings, or a checklist of facts.

```json
{"op": "add_component", "type": "clipboard_doc", "id": "cb", "title": "Crash findings", "lines": ["Engine 2 failed at 9,000 ft", "Fuel was low", "Radio was silent"], "highlights": [0, 2], "start": 12}
```

#### web_card
`{type: "web_card", kind?, title, source, body, highlight?, highlight_at?, avatar?, media?, date?, theme?, width?, tilt?, zoom?, scroll?, backdrop?, tilt3d?}`

- `kind: "web"`: a browser window with dots, an address pill and a scroll thumb. The page (source kicker,
  serif title, hero `media`, copy) scrolls inside the window to the quote.
- `kind: "tweet"`: a social post card with a round `avatar`, name, handle, body, an attached `media` and a meta
  line.
- `kind: "doc"`: a typed sheet with punch holes, a ref line, a title rule, typed lines and a photo paper-clipped
  to its corner.
- In every kind, the `highlight` phrase of `body` is highlighted and the card pushes in on it (`zoom` 1.4; 1 = no
  push). `theme: "dark"` gives dark cards.

WHEN: a website, a post or statement, or an official letter is quoted and you have no screenshot. With a
screenshot, use `article`.

```json
{"op": "add_component", "type": "web_card", "id": "wc", "kind": "tweet", "title": "Foreign Ministry", "source": "@MEAIndia", "body": "We categorically reject the claims made today.", "highlight": "categorically reject", "start": 14, "duration": 5}
```

#### cross_out_grid
`{type: "cross_out_grid", items, columns?, cross?, keep?, first?, interval?, dim?, color?, width?, size?}`

Paper tiles (`items`: text or {text, media}) pop in on a slight random tilt. Red brush X strokes (each made of
three passes: body, loaded edge, dry streak) cross the `cross` tiles out one by one, and crossed tiles dim to
`dim` %. The `keep` tiles lift at the end. By default every tile not in `keep` is crossed.

- `first` 1.0 s · `interval` 0.55 s · `color` "#C3141B".

WHEN: eliminating options, suspects or countries; "none of these worked"; "only one remained".

```json
{"op": "add_component", "type": "cross_out_grid", "id": "xg", "items": ["Iran", "Iraq", "Syria", "Turkey", "Egypt", "Jordan"], "keep": [3], "start": 18}
```

#### question_marks
`{type: "question_marks", subject? | x?, y? + radius?, count?, symbol?, symbols?, size?, color?, style?}`

Heavy extruded ? / ! marks (Anton, `style: "3d"`; `"flat"` has no extrude) pop up with a back-ease over and
beside the subject, never under it. They sit at different depths (far ones smaller, darker and slightly
blurred), bob and wobble gently, and shrink away at the end.

- `subject`: a layer id; the marks float around its box.
- `symbol`: "?" | "!" | "mix" · `count` 6 · `size` 0.11 (× h) · `color` "#FFD21F".

WHEN: confusion, a mystery, or an unanswered question about a person.

```json
{"op": "add_component", "type": "question_marks", "id": "qm", "subject": "pilot_cutout", "symbol": "mix", "count": 5, "start": 20, "duration": 3}
```
