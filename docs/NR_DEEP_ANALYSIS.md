# Nitish Rajput reference videos: deep analysis (15 videos)

Scope: 15 videos from `C:\YT\Tools\Ref\Nitish-Rajput-Clip-Packs`, 2 to 3 clips each (about 42 s per clip),
read frame by frame as contact sheets at 1 to 2 frames per second, with Claude's own vision. Presenter
shots are skipped except where a graphic sits on top of them. Videos: Andes, Ghazi, Pager attack, Iran,
India-China, Balochistan, Partition, Tariff war, Epstein, Kapil Dev, Louis Vuitton, Syria, Kohinoor,
Tenerife, Naxalism. (`NR_CLIP_ANALYSIS.md` is the earlier one-clip pass over 18 videos.)

Limits: 35 of 676 clips. Timing is read at 0.5 to 0.7 s steps, so anything faster than that
(exact ease curves, 2 to 3 frame flashes) is inferred, not measured. Audio was not analysed.

## 1. The grammar that repeats in every video

| Rule | What it looks like | Numbers seen |
|---|---|---|
| Presenter / graphics alternation | Presenter talks, graphics prove it, back to presenter | Graphics blocks 8 to 22 s, presenter 5 to 12 s |
| Every claim gets a source | A card with "Source:" + site or book, a bold headline, body text, and a highlight that sweeps the key sentence | Highlight starts 0.5 to 1 s after the card lands; red underline or red ellipse follows 0.5 to 1 s later |
| Date ruler | Thin white ruler along the bottom with decade ticks; a marker slides to the date and a red date chip pops above it. Often starts over the presenter and carries into the graphic | On screen 3 to 6 s |
| One continuous move per shot | Slow push-in or drift on every still; nothing is ever static | About 3 to 6 % scale change per second on stills |
| Reveal on the word | Labels, pins, tags appear on the spoken keyword, one at a time | One new element every 0.7 to 2 s |
| Colour discipline | Red = danger / enemy / emphasis, yellow = highlight, green and saffron = country fills; backgrounds stay dark or paper-coloured | - |
| Name everything | People get a tag chip, places a white label box, groups a title | Tag pops 0.3 to 0.7 s after the subject settles |

## 2. Technique catalogue with build recipe

"Have" = one existing op does it. "v4" = being added in the v4 build. "Gap" = still missing after v4.

### Maps

| Technique | Seen in | Recipe | Status |
|---|---|---|---|
| Relief map, flat country fills, big serif or condensed labels, slow tilt and drift | Ghazi, Balochistan, India-China, Kohinoor | `add_geo` with a relief style, highlights, `is3d` + rotation X 25 to 35, slow `geo_fly` | Have fills; relief styles v4 |
| Province / princely-state fills inside a country (Kalat, Kharan, Makaran, Las Bela), revealed one by one with labels | Balochistan | `regions` with `from`/`to` staggered | v4 (regions) |
| Dashed outline around a disputed or special area | Pager, Syria, Epstein | `regions` with `dashed: true` | v4 |
| Pulse-ring pin on a capital, then a glowing yellow route arrow to another place | Ghazi | `pins` kind pulse + `routes` with glow, arrow | Have |
| Plane flying a dashed arc; ships on a dashed sea route; tanks, explosions on the map | Ghazi, Pager, Balochistan | cut-out layer + `geo_attach` with `path`, `orient`, `scale_with_zoom`; dashed route under it | v4 (geo_attach) |
| Photo card or source card floating above the map, tilting with it | Ghazi, Pager, Balochistan | card component + `geo_attach` (map `is3d`) | v4 |
| Huge 3D words lying on the terrain with the camera orbiting ("INDIA" / "CHINA" at Nathu La) | India-China | map-space `texts`, or 3D text layers + camera orbit | v4 (maps2 texts) |
| White label boxes for passes and towns with a thin leader line | India-China, Andes | `map_pin` tag_style box / `geo_label` | Have |
| Extruded country slab with thick sides, glowing edge, a flag on a pole standing on it and props (grain sacks) sitting on it | Tariff war, Iran, Bangladesh | highlight `extrude` + `flag`; props via `geo_attach` | Extrude have; flag fill and edge glow v4 |
| Bar chart or 3D pie between / on country shapes with a counting label | Tariff war | map `charts` | v4 (maps2) |
| Red tilted warning text with an X on a border ("AIR SPACE BLOCKED") | Ghazi | map-space text, red, rotated + route with X end | v4 |
| Map shown inside a newspaper photo, then pull back to the page | India-China, Osama | `zoom_out_of_photo` | Have |
| Satellite terrain flyover of real mountains with a 3D label pole | Andes, India-China | needs satellite tiles and elevation data | Gap (no tile source in the app) |
| Top-down airport or compound plan with a cut-out plane taxiing and a dashed pointer to an inset photo | Tenerife, Osama | image plate + path animation + `inset_circle` / framed inset | Have (manual) |
| Dark-world map where only the countries in the story are lit | Tariff war, Kohinoor | `dim_others: true` | Have |

### Evidence

| Technique | Seen in | Recipe | Status |
|---|---|---|---|
| Web headline montage: 3 headline cards in a row, each on screen about 0.5 to 0.7 s, keyword highlighted, soft vignette | Ghazi, Syria | `web_card` x3 with flash cuts | v4 (evid) |
| Newspaper wall: full-frame newsprint with one bold strip highlighted, slight tilt and push-in | Louis Vuitton, Kapil Dev, Syria, Kohinoor | `newspaper_page` | v4 (evid) |
| Book or report page: macro tilt with depth blur top and bottom, highlight sweep, red ellipse on one phrase, red underline | all 15 | `article` with marks | Have |
| Parchment scroll or treaty card on dark wood with props (spectacles) | Kohinoor | `article` on a desk plate, parchment look | Have + looks v4 |
| Folder / dossier cover that opens to a card with a photo and an X badge on the photo | Iran, Ghazi | `clipboard_doc` / folder variant | v4 (evid) |
| Photo turned into a sepia sketch set into a torn parchment card | Kapil Dev, Epstein | photo + threshold / mono + paper + torn_edge | Have (manual) |
| Shot shrinks into a photo frame on a newsprint wall, wall slides to the next frame, it grows to full frame | Kapil Dev | `shrink_to_card` then slide, or `slide_film` | Have (close) |
| Source strip bottom-left over footage: "SOURCE: site" + two lines, key phrase highlighted | Iran, Naxalism, Epstein | `source_card` / `lower_third` | Have |

### People and scenes

| Technique | Seen in | Recipe | Status |
|---|---|---|---|
| Framed photos as glass panels floating in dark 3D space, camera swings from one to the next | Ghazi | `big_canvas` / glass_screen items + `camera_path` | v4 (layout, scene3d) |
| Name tag chips over each person in a scene, popping in one by one as the camera pushes | Kapil Dev, Tenerife, Naxalism | `character_label` / `name_tag` | Have |
| Subject in colour against a black-and-white crowd; flag badge circle with a party label | Partition | `color_keep` + flag badge | v4 (looks) + have |
| Faceless figure (black head) with a glowing name | Louis Vuitton, India-China | silhouette head mask + `name_tag` | v4 (flag_head covers the badge variant) |
| Cut-out subject with a yellow rim glow, giant red word behind ("SECRET AGENCIES", "PRESIDENT") | Syria | outline effect + text-behind-subject | Have |
| Puppet hands with strings over a country | Syria | hand cut-outs + thread shapes | v4 (hand_prop) |
| Groups standing on glowing neon floor rings with a name chip; a crowd strip across the foreground | Naxalism | ellipse ring shapes with glow + cut-out groups + foreground crowd | Have (manual); worth a component later |
| Silhouette flow diagram on white: factory, people, shop joined by a red line that draws on while the camera pulls back | Louis Vuitton | silhouettes + trim-path line + camera pull-back | Have (manual); worth a component later |
| Big rolling number with an emblem on a throne, article panel beside it | Partition | `counter` + `stat_title` + source card | Have |
| Clock overlay with "For next 3 years" | Naxalism | `clock_overlay` | Have |
| Paper-collage look: white cloud paper, cut-out plane, torn paper cards, a paint blob, dusty rose and navy type | Tenerife | paper + torn_edge + cut-outs; a saved look | v4 (looks: parchment, archive looks) |
| Speech bubbles on reconstructed scenes | all | `speech_bubble` | Have |
| Red brush smear across eyes or a row of faces | Pager | `red_paint` / brush strokes | Have |
| Letters scattering in to form a title ("LOCATION FOUND") | Pager | `random_pop` animator | Have |
| 3D character scenes (cockpit mannequins, village, court) | Andes, Naxalism, Kohinoor, Balochistan | real 3D models | Gap (see scene3d feasibility note) |

### Added from the third clips (Andes, Pager, Iran, India-China)

| Technique | Seen in | Recipe | Status |
|---|---|---|---|
| Territory that grows: a kingdom's fill pushes outward with small white arrows along the advancing edge, then meets a second fill at a dotted border | India-China | two `regions` (before / after outline) cross-faded with `from`/`to`, arrow cut-outs with `geo_attach`; a true outline morph would be better | v4 partly; region morph is a gap |
| Flag on a pole planted on a territory, speech bubble from the territory ("PLEASE HELP US!") | India-China | flag cut-out + `geo_attach`; `speech_bubble` attached to it | v4 |
| Three icons in glowing green circles appearing one by one with one-word labels (LAND / OIL / WORKERS) | Iran | `icon_badge` x3 staggered, typed labels | Have |
| Yellow sticky-note source card pinned beside a portrait, with the date ruler below | Iran | `note_card` + ruler | Have |
| Split comparison with glowing neon captions and a rising / falling arrow per side | Iran | `split_screen` / `versus_split` + neon text | Have + v4 (text neon_on) |
| Portrait framed in a plane window that turns red, then the camera slides to the next window | Andes | matte window frame + tint keyframes + continuous pan | Have (manual) |
| Words landing one at a time beside the subject ("AS SOON / AS POSSIBLE") | Andes | `word_pop` / per-word animator | Have; finer control v4 (text_animator) |
| Round icon badge beside the presenter that swaps its picture as he lists items | Andes | `icon_sticker` + `swap_layer` | Have |
| Date typed large over a satellite map while a white arc route draws from one country to another | Pager | text + `routes` with `arc` | Have |
| Twin filmstrips of portrait clips scrolling in opposite directions with a caption between | Pager (sponsor segment) | two rows of media with opposite position keyframes | Have (manual) |

### Transitions between shots

| Transition | Seen in | Status |
|---|---|---|
| Zoom blur with a short flash (the default cut into and out of the presenter) | all | Have (`zoom_blur`, `punch_in`) |
| Page curl from a corner | Tariff war, Balochistan | Have (`page_turn`) |
| Paint / brush stroke wipe | Louis Vuitton, Pager | v4 (`brush_wipe`) |
| Cloud clearing into a map | Ghazi, Andes | v4 (`cloud_clear`) |
| Powder / particle burst | Andes, Kohinoor | Have (`powder_burst`) |
| Shot becomes a card on a wall | Kapil Dev | Have (`shrink_to_card`) |
| Light door opening | Partition | v4 (`light_door`) |
| Whip with 3D swivel between panels | Ghazi | v4 (`camera_whip_3d`) |

## 3. What v4 still will not do

1. Real 3D models and characters (4 of 15 videos lean on them).
2. Satellite and elevation tiles for real-terrain flyovers (2 of 15).
3. Anything needing measured ease curves or sound: this analysis did not capture them.
