<!-- v4-maps2: text for docs/MOTIONAI_MANUAL.md section 8.1 (Geo layers), to be merged by the lead after the v4-maps bullets. -->

- **v4-maps2 styles (+3 → 21):** `parchment_painted` (aged paper with stains, fibres and burnt edges; land and
  highlights painted with a soft burnt inner edge), `relief_light` and `relief_dark` (drawn shaded relief:
  embossed coasts lit from the upper left, soft terrain bumps and hachures that travel with the map and get
  finer as it zooms in; there is no elevation data, so it is a look, not real mountains). Aliases: parchment,
  painted, shaded_relief (`relief` still means `satellite`).
- **Flag fills (v4-maps2):** a highlight with `flag: true` is filled with its own country's flag, clipped to
  the country, stretched over the mainland (far islands are not counted), with a slow cloth shading that
  drifts over it and a soft inner shade. `flag: "Pakistan"` fills it with another country's flag (occupied /
  claimed territory). Solid `regions` take `flag: "Country"` too. About 50 flags are drawn (India, Pakistan,
  China, USA, Russia, UK, France, Germany, Japan, Iran, Turkey, Bangladesh, …); unknown ones keep the plain fill.
  The slab sides (`extrude`) take the flag's main colour. WHEN: "this is India / this is Pakistan" beats, the
  Nitish Rajput flag-on-the-map look.
- **edge_glow (v4-maps2):** `edge_glow: "#FFD23F"` on a highlight or a solid region sets the colour of its
  glowing edge (default: the style's glow colour) and adds a wide soft halo. Use with `glow` (strength).
- **routes `flow` (v4-maps2):** `flow: speed` (1 = normal, 2 = fast, negative = backwards, `true` = 1) sends
  bright light pulses travelling along the drawn route forever. WHEN rivers, pipelines, oil / supply lines,
  trade flows. Best with `arrow: false, comet: false, glow: 80`.
- **routes `front` (v4-maps2):** `front: true` draws an advancing front line: the thick line with small
  triangle teeth on the **left** of the point order (reverse the points to flip them), no arrow, no comet.
  Draws on with the reveal like any route; key `geo_progress` to advance it. WHEN war fronts, Line of
  Control, occupation lines.
- **charts (v4-maps2):** `charts: [{lon, lat (or at: [lon, lat]), kind: pie|bar|column, values: [numbers ≥ 0,
  max 12], colors?: [...] (missing ones use a muted documentary palette), labels?: [...], size?: px (pie
  diameter / width of the bar group, 180), height?: px (pie thickness, default 16 % of size / rise of the
  tallest bar, default 90 % of size), from?: 0.2, to?: 0.6}]` — small 3D data objects standing ON the map at a
  place, with soft contact shadows: a tilted pie with side walls whose slices sweep in clockwise over the
  reveal window (labels appear round the rim as the sweep passes them), box bars or round columns that rise
  one after another with overlap. Sizes are screen px (they do not scale with zoom). WHEN a number belongs to
  a place: vote share in a state, oil output per country, troops per front.
- **texts (v4-maps2):** `texts: [{lon, lat (or at), text, size?: px (72), color? (style label colour),
  rotate?: degrees clockwise, spacing?: em (0.14), ref_zoom?: geo_zoom at which size is exact (then the text
  grows and shrinks with the map like paint on it), from?: 0.1, to?: 0.35}]` — big thick condensed caps lying
  on the map with a soft shadow, under routes, pins and charts; they fade in while the letter spacing closes.
  Uses the map `font` (Oswald by default; Anton / Bebas Neue for heavier). WHEN "SEA ROUTE", "ARABIAN SEA",
  "LINE OF CONTROL", region names along a river or coast (use `rotate`).

Example — India in its flag with a gold edge, a front line, a flowing supply line, a pie over Delhi and a sea label:
```json
{"op":"add_geo","id":"map","style":"relief_dark","focus":"India",
 "highlight":[{"code":"India","flag":true,"edge_glow":"#FFD23F","glow":70,"extrude":12,"from":0,"to":0.2}],
 "routes":[{"points":[[74.0,34.6],[76.9,35.4],[79.6,34.2]],"front":true,"width":7,"color":"#E0201B","from":0.2,"to":0.5},
           {"points":[[72.8,19.0],[77.2,28.6]],"flow":1.5,"arrow":false,"comet":false,"glow":80,"from":0.3,"to":0.6}],
 "charts":[{"lon":77.2,"lat":28.6,"kind":"pie","values":[48,32,20],"labels":["BJP","INC","Others"],"size":200,"from":0.5,"to":0.9}],
 "texts":[{"lon":64,"lat":15,"text":"Arabian Sea","size":80,"rotate":-12,"spacing":0.3,"ref_zoom":4,"from":0.1,"to":0.4}],
 "reveal":{"start":0,"duration":5},"start":0,"duration":8}
```
