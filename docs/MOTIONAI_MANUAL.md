# MotionAI — Complete Control Manual for Claude

> **Read this first, every new chat.** This is the full manual for driving **MotionAI**, Mohit's
> After-Effects / Alight-Motion-style video editor, through its MCP control server. It covers how to
> connect, every tool, the whole edit-command language, camera/3D, components, maps, transitions,
> sound, captions, the Google Flow image pipeline, export, every known quirk with its workaround,
> worked recipes in the Mohitflix documentary style, and a quality checklist.
>
> The app serves this same text live: tool **`get_manual`** (whole manual, or one section with
> `{"section": "7"}` / `{"section": "camera"}`, or `{"section": "toc"}`), resource
> **`motionai://manual`**, and on disk in the repo at `docs/MOTIONAI_MANUAL.md`.
> The raw command reference the app's own AI uses is `get_command_spec` (= resource `motionai://spec`).
> When this manual and `get_command_spec` disagree, the **app is right**: trust `get_command_spec`,
> `list_effects`, `list_components`, `list_templates` and `list_transitions` (they are generated from
> the running build), and tell Mohit so the manual can be fixed.
>
> Written for build **win-41** (repo `mohitbansaldev/motionai`, branch `integ/v3`, MCP server 2.1.0).

---

## Contents

0. Golden rules (read before touching anything)
1. What MotionAI is: the mental model
2. Connecting to MotionAI (every route, tokens, health check)
3. The MCP tools (all 46, every argument)
4. The edit-command language: basics, layers, properties, keyframes, effects, masks, text, shapes
5. Camera, 3D, depth and shots
6. Precomps (nested compositions) and bulk operations
7. Components: documentary kit, evidence kit, data / HUD kit
8. Maps and geo layers
9. Transitions, mood and character FX
10. Sound: SFX, beds, music, beat sync, mix
11. Captions and text animation
12. Assets: import, library, templates, Google Flow pipeline
13. Director, story patterns and automatic building
14. Looking at your work: render_frame, preview_shot, check_scene, editor_screenshot
15. Export
16. Known quirks and workarounds (verified in code)
17. Recipes: full worked examples in the Mohitflix style
18. Quality checklist (the reference style)
19. Troubleshooting
20. Keeping this manual up to date
21. v4 features (Dec 2026): maps 2, animation core, text, evidence kit 2, layouts, 2.5D scenes, looks, transitions, automation
22. The Mohitflix method: how to build a scene (READ BEFORE PLANNING ANYTHING)
23. Visual library: which visual for which script line
24. Recipe packs: proven builds with reference frames (recipe_list / recipe_suggest / recipe_get)
- Appendix A: catalogues (effects with every parameter, components, transitions, templates)

---

## 0. Golden rules (read before touching anything)

### 0.1 Mohit's working rules (always)

1. **Never take control of Mohit's PC screen.** No computer-use on File Explorer, terminals or other apps.
   Work in the background: the device file tools (list / stage / commit), the Claude desktop app's
   built-in browser, and MotionAI through this MCP server. Driving the MotionAI editor through MCP
   is allowed and expected.
2. **Never push to `main` casually.** A push to `main` publishes the Android phone release (`build-N`,
   marked latest, picked up by the in-app updater). Windows builds come from the integration branch
   (`integ/v3` today) and publish `win-N` releases with `make_latest: false`. Commit / push only
   when Mohit asks. Wait for a running Windows build to finish before pushing the same branch again
   (a new push cancels it).
3. **Secrets stay secret.** The Android keystore lives only on Mohit's PC and in the repo secret
   `SIGNING_KEYSTORE_B64`; never commit it. API keys stay in encrypted storage. Never paste the
   MotionAI bearer token, a Flow token or any key into a document, a commit or a chat summary that
   leaves the session.
4. **No unofficial ChatGPT / Claude subscription hacks.**
5. **Reference videos are for learning techniques only.** Never reuse creators' footage, logos or
   designs. Design your own neutral cards, wordmarks and badges.
6. **Images, not AI video, for characters.** (A Flow clouds/sky video was allowed once.) **No fake
   depth maps** for Mohit's work: build **layered scenes** with separate background / mid / foreground
   images (cut-outs on green screen, plates without people). `photo_to_3d` exists in the app but is
   not the Mohitflix method.
7. **Maps of India must show India's official boundary.** The app's map engine always draws India
   with India's official boundary; never override it with outside map images that do not.
8. **No black screens, no hard cuts to black, very little on-screen text.** Continuous motion,
   parallax, and real music / SFX, like the reference channel.
9. **Google Flow:** never rapid-fire prompts. If Flow shows a CAPTCHA or an "unusual activity"
   warning, **stop immediately**, never try to bypass it, and give Mohit the prompts to run by hand.
   Prefer one Flow **Agent** batch (Mohit's flow-mcp `flow_agent_images`) over many single prompts.
10. If Mohit refuses access to a folder, do not work around it.
11. Mohit wants things **fast and complete**, at a premium quality bar. Be honest when output is not
    at that level; show frames before claiming success.
12. Reply in simple English (Mohit often writes Hinglish with typos). Scripts and narration are Hindi /
    Hinglish; on-screen text is mostly English or Roman Hinglish.
13. **Before planning or building any scene, read chapter 22 (the Mohitflix method)**, then use chapter 23
    (visual library) and chapter 24 (recipe packs: `recipe_suggest`, `recipe_get`). Build to the reference
    frames, check with `render_frame`, and never "decorate words".

### 0.2 Editing safety rules

- Every `run_commands` call is **one atomic undo step**: all commands succeed or nothing changes. Build
  in batches that make sense as one undo step (one shot, one component, one fix).
- Never delete Mohit's projects. Work in a **new project** (`new_project`) for tests, or ask before
  rebuilding an existing one. `close_project` / `open_project` save first; `save_project` saves now.
- Edits are blocked while an export or a Director job runs (`kMcpEditTools`). Wait for `export_status`
  / `job_status` first.
- Don't press keys inside MotionAI during an export (focus steals can cancel it). Keep the window
  restored (not minimised): Windows does not draw minimised apps, so `render_frame` / export fail.
- After any build: **look** (`preview_shot`, `check_scene`, `editor_screenshot`) before telling Mohit
  it is done.

---

## 1. What MotionAI is: the mental model

MotionAI is a Flutter app (Windows desktop + Android phone) with a pure-Dart engine. Think of it as
After Effects with a JSON command API:

```
Project
 ├─ media[]          imported files (image / video / audio) → media ids "m_…"
 ├─ main             the main Composition (what export renders)
 ├─ comps{}          nested compositions (precomps, shots)  → comp ids
 ├─ recipes / shots  saved camera moves, saved layer recipes, add_shot shots
 └─ Composition
      ├─ width, height, fps, duration, background, motion_blur, dof
      ├─ camera      2D or 3D camera (one-node / two-node, lens, DOF, keyframes)
      └─ layers[]    layers[0] is the TOP layer
           Layer: id, name, type (video|image|text|solid|null|audio|shape|comp),
                  start, duration (end = start + duration), source_in, speed,
                  is3d, visible, locked, parent, matte, path, blend,
                  transform props: position [x,y,z], anchor [x,y,z], scale [%x,%y,%z],
                                   rotation [x,y,z °], opacity 0-100, volume 0-200,
                  effects[] (each with animatable params), masks[], text style, shape, geo spec
```

- **Units.** Time in **seconds** (composition time). Positions in **composition pixels**: x right,
  y down, z away from the viewer; (0,0) = top-left; frame centre = (width/2, height/2). Scale in
  percent. Rotation in degrees. Colours `"#RRGGBB"` (alpha `"#RRGGBBAA"` for transparent solids).
- **Animatable properties.** Every transform prop and every effect / mask parameter is an `AnimProp`:
  either a static value or a list of keyframes with an ease each. An ease controls motion **from that
  keyframe to the next** (`linear, hold, ease_in, ease_out, easy_ease, bounce, elastic, back`).
- **2D vs 3D.** A 2D camera (pan / zoom / rotate / shake) affects every layer. The 3D camera only
  affects layers with `is3d: true`; 2D layers stay flat on screen (good for text / UI on top of a 3D
  scene). With `make_3d` the first frame looks identical and depth appears when the camera moves.
- **Parenting.** A child's transform is relative to its parent (like AE). Null layers are invisible
  handles: components are built as a null `<id>_g` with children `<id>_<part>`.
- **Precomps.** A `comp` layer shows another composition (with time remap / loop). `in_comp: <id>`
  runs any command inside that comp. `open_comp` switches what the editor shows. Shots made by
  `add_shot` are precomps with their own 3D camera.
- **Rendering.** The live editor preview and the export renderer share the engine. `render_frame` /
  `preview_shot` use the export renderer (offscreen); `editor_screenshot` is exactly what Mohit sees.
- **Undo.** Every `run_commands` batch, template insert, Director run and caption run is one undo step
  (`undo` / `redo` tools or Ctrl+Z / Ctrl+Y).
- **Autosave.** The project autosaves after edits; `save_project` forces it.

---

## 2. Connecting to MotionAI

MotionAI runs an MCP server **inside the app** (Windows build). It is **off by default**.
Mohit turns it on once: home screen → **robot icon** (or project → **AI** tab → settings) →
**Claude control** → **Allow Claude to control MotionAI**. It stays on until switched off.

Server facts:

| Item | Value |
|---|---|
| Address | `http://127.0.0.1:7820` (port changeable under Claude control → Port) |
| MCP endpoint | `POST /mcp` — MCP "Streamable HTTP", JSON-RPC 2.0, JSON responses (SSE only when a `progressToken` is sent) |
| Health (no token) | `GET /health` → `{"ok":true,"app":"motionai","mcp":"2025-06-18"}` |
| Auth | every route except `/health` needs `Authorization: Bearer <token>` |
| Token | 256-bit random, shown and copyable under **Claude control**; refresh icon makes a new one (all clients must then use it). Also written for the stdio bridge to `%APPDATA%\MotionAI\mcp.json` and `%USERPROFILE%\.motionai\mcp.json` (removed when control is switched off) |
| Protocol versions | 2025-06-18 (newest), 2025-03-26, 2024-11-05 |
| Guards | loopback Host only; foreign `Origin` refused (except `POST /api/upload` from Flow origins) |
| REST mirror (debug) | `GET /api/tools`, `GET /api/state`, `GET /api/spec`, `POST /api/tools/<name>` with a JSON body of arguments |
| Upload (Flow → MotionAI) | `POST /api/upload?folder=<f>&name=<file.png>` with the bearer token, body = image bytes, from `https://labs.google` / `https://flow.google.com` pages → `Documents\MotionAI_Flow\<folder>\` |
| While Claude works | MotionAI shows an orange **Claude connected** pill; click it to see the action log |

### 2.1 Route A — Claude Desktop / Claude Code on the PC (stdio bridge)

`motionai-mcp.exe` (installed next to MotionAI.exe) is a stdio MCP bridge. It answers
`initialize`, `tools/list`, `resources/list` (and `get_manual`) offline, and forwards everything else
to the running app (it starts MotionAI through Explorer if it is closed and control is on).

- **Claude Desktop:** Claude control → **Add to Claude Desktop** (writes every config it finds:
  `%APPDATA%\Claude\claude_desktop_config.json` and every Microsoft Store package
  `%LOCALAPPDATA%\Packages\Claude_<id>\LocalCache\Roaming\Claude\claude_desktop_config.json`), then
  **fully quit** Claude Desktop from the tray and reopen. By hand:
  ```json
  { "mcpServers": { "motionai": { "command": "C:\\Users\\<you>\\AppData\\Local\\Programs\\MotionAI\\motionai-mcp.exe", "args": [] } } }
  ```
- **Claude Code:** `claude mcp add --scope user motionai -- "C:\Users\<you>\AppData\Local\Programs\MotionAI\motionai-mcp.exe"`
  or over HTTP: `claude mcp add --scope user --transport http motionai http://127.0.0.1:7820/mcp --header "Authorization: Bearer <token>"`.
- Tools then appear as normal MCP tools (`motionai:get_state`, …). Progress notifications work.

### 2.2 Route B — a claude.ai / cloud session linked to the PC (built-in browser)

A cloud session cannot open sockets to the PC. It drives MotionAI through the **Claude desktop app's
built-in browser pane**, which runs on the PC and can reach `127.0.0.1`. This is how most Mohitflix
work is done.

1. Open the pane at the server (same origin, so `fetch('/mcp')` works and the Origin check passes):
   `Claude_Browser__preview_start {url: "http://127.0.0.1:7820/"}` (or `navigate`). The page shows a
   401 JSON error — that is fine; it is only the origin you need. If navigation fails, MotionAI is not
   running or control is off: ask Mohit to open MotionAI (and switch control on).
2. Get the token: ask Mohit to copy it from **Claude control** (or use the one from the last session —
   it only changes when he presses refresh). Never write it into files or commits.
3. Install helpers in the page with `Claude_Browser__javascript_tool` (tabId of that tab; other tabs
   such as a Flow tab may become active, so always pass the tabId):
   ```js
   window.T = '<token>';
   window.rpc = async (method, params = {}) => {
     const r = await fetch('/mcp', { method: 'POST', headers: { 'Content-Type': 'application/json',
       'Accept': 'application/json, text/event-stream', 'Authorization': 'Bearer ' + window.T },
       body: JSON.stringify({ jsonrpc: '2.0', id: Date.now(), method, params }) });
     return r.json();
   };
   window.call = async (name, args = {}) => {
     const j = await rpc('tools/call', { name, arguments: args });
     if (j.error) return 'ERR ' + JSON.stringify(j.error);
     return (j.result.content || []).map(c => c.type === 'text' ? c.text : '[' + c.type + ']').join('\n');
   };
   window.run = (commands) => call('run_commands', { commands });
   'ok'
   ```
   Then e.g. `await call('get_state')`, `await run([{op:'add_layer', …}])`.
4. **Globals vanish** when the page reloads or the pane restarts: if `call is not defined`, run step 3
   again. Long outputs: `slice()` strings (tool results over ~40k characters get cut by the browser tool).
5. **Seeing images in a cloud session.** Tool results with images come back as base64 in
   `content[].data`. The browser tool returns only text, so draw the image into the page and take a
   `Claude_Browser__computer {action:"screenshot"}` (or `zoom` for detail). The fastest way:
   ```js
   window.show = async (name, args) => {
     const j = await rpc('tools/call', { name, arguments: args });
     const img = (j.result.content || []).find(c => c.type === 'image');
     document.body.innerHTML = img ? `<img style="max-width:100%" src="data:${img.mimeType};base64,${img.data}">` : '<pre>no image</pre>';
     return (j.result.content || []).filter(c => c.type === 'text').map(c => c.text).join('\n').slice(0, 2000);
   };
   // await show('preview_shot', {from: 0, to: 8, count: 8, format: 'jpeg'}) → then screenshot the pane
   ```
   Use `format: "jpeg"` (≈5× smaller). The pane screenshot can be stale for a second: wait or re-take.
6. Per-call cost is one browser round trip, so use the **`batch`** tool (up to 50 calls in one
   request) and `export_status {wait_s}` instead of polling.

### 2.3 Route C — any HTTP MCP client on the PC

```json
{ "mcpServers": { "motionai": { "type": "http", "url": "http://127.0.0.1:7820/mcp",
  "headers": { "Authorization": "Bearer <token>" } } } }
```
Debug with curl: `curl -H "Authorization: Bearer <token>" http://127.0.0.1:7820/api/state` and
`curl -H "Authorization: Bearer <token>" -X POST -d "{\"time\": 2}" http://127.0.0.1:7820/api/tools/seek`.

### 2.4 First calls in every new chat

1. `get_manual {"section":"toc"}` (this manual's table of contents) — or read the sections you need.
2. `get_state` — screen, open project, layers, media, running jobs, RAM.
3. `get_command_spec` once (the exact command reference of this build).
4. If no project is open: `list_projects` → `open_project {id}`, or `new_project {name, format}`.
5. Before building, check the build has what you plan to use: `list_effects`, `list_components`,
   `list_templates`, and `run_commands [{"op":"list_transitions"}]` (catalog in the log).

### 2.5 Connection troubleshooting

| Symptom | Cause / fix |
|---|---|
| `navigation … denied or failed` / fetch fails | MotionAI not running, or Claude control off, or a different port. Ask Mohit to open MotionAI and switch control on |
| `401 Unauthorized: send "Authorization: Bearer <token>"` on `/` | Normal for the page itself. For `/mcp` it means a wrong/old token: get the current one from Claude control |
| `404 Not found. MCP endpoint: POST /mcp` | You posted to `/` — use `/mcp` |
| `403 Forbidden origin` | The request came from another site's page. Open the pane at `http://127.0.0.1:7820/` first |
| `ReferenceError: call is not defined` | Page reloaded; re-install the helpers (2.2 step 3) |
| `SyntaxError: Unexpected token '<'` | The JS ran in a different tab (e.g. the Flow tab became active). Pass the right `tabId` |
| Tool says control is off / app unavailable | Switch on *Allow Claude to control MotionAI* |
| `render_frame` says the window is minimised | Ask Mohit to restore the MotionAI window |
| Claude Desktop shows no `motionai` | Add to Claude Desktop again, fully quit Claude from the tray, check Settings → Developer |

## 3. The MCP tools (all 46, every argument)

Conventions: *(ro)* = read-only, never changes the project. *(edit)* = blocked while an export or
Director job runs. Optional arguments have defaults shown in brackets. Every tool returns MCP
`content` (text, JSON as text, or images) and `isError: true` with a reason on failure.

### 3.1 Orientation

**`get_manual`** *(ro)* — this manual. `section` (string, optional): `"toc"` (table of contents),
a chapter number (`"7"`, `"16"`), or words of a heading (`"camera"`, `"quirks"`, `"maps"`); `"spec"`
returns the live command reference (same as `get_command_spec`); `"all"` / omitted = the whole manual.
Answered even when no project is open (and by the stdio bridge while the app is closed).

**`get_state`** *(ro)* — snapshot: `app`, `screen` (home / editor / export…), `perf` (`ram_mb`,
`peak_ram_mb`, `errors_logged`), `project` (id, name, comp size / fps / duration, playhead, selection,
undo / redo availability, `editing_comp`, precomps, media ids, `shots`, every layer top-to-bottom with
id, type, start / end, transform values or keyframes, effects, masks) and running jobs. With no project
open it lists saved projects. **Call it first and after edits** to get ids.
  **Faster (win-43):** `brief: true` (layers as id / name / type / start / end only), `layers: [ids]` (only those),
  `media: false` (no media list), `since: "<revision>"` (the `revision` of your last answer) → just
  `{unchanged: true, revision, playhead, selection}` when nothing changed. Use `since` before re-reading a big
  project and `brief` for overviews; read full layers only for the ones you edit.

**`get_command_spec`** *(ro)* — the full JSON edit-command reference of this build (~72 000 chars).
Ignore its "answer with one JSON object / reply" section: that is for the in-app assistant; you pass the
`commands` array to `run_commands`. Read it once per chat (or `get_manual {"section":"spec"}`).

**`list_effects`** *(ro)* — every effect: id, label, category, params (key, default, min, max, options).
**`list_components`** *(ro)* — every `add_component` type with its label.
**`list_templates`** *(ro)* — `category?`. Every insertable scene template: id, name, category,
duration, slots (key, kind text / media / medias / color, default).
Transitions catalog: `run_commands [{"op":"list_transitions"}]` (JSON in the log).

### 3.2 Editing

**`run_commands`** *(edit)* — `commands` (array of `{op, …}` objects, required). Runs them **in
order as ONE atomic batch = ONE undo step**, live in the editor. If any command fails nothing changes
and the error names the failing command (index + op). Returns created ids and a log. Give new layers
an `id` (and `start` / `duration`) so later commands in the same batch can address them. Use
`in_comp: "<comp id>"` on any command to run it inside a precomp.
win-56: `project` refuses the call when another project is open. `group: "name"`: calls in a row with the same group are
one undo step. Layers you changed get an orange edge in the user's timeline for a minute.

**`get_layer`** *(ro)* — `layer` (required), `comp?` ("main" = main; default the open comp). Complete
JSON of one layer: keyframes with eases, effect params, masks, text style, shape, geo spec. The user's
view does not change.

**`get_layers`** *(ro)* — `comp?`, `full?` [false]. Every layer of any comp, top to bottom: id, name,
type, start, end, is3d, parent; `full:true` = complete layer JSON. No `open_comp` needed.

**`undo`** / **`redo`** *(edit)* — `steps?` [1] (1–50). Like Ctrl+Z / Ctrl+Y.

**`select`** — `layers?` (ids; `[]` deselects), `filter?` (layer filter as in `for_layers`, e.g.
`{"type":"text"}`), `mode?` replace | add | remove [replace], `camera?` (select the camera). Not an undo
step. Commands then accept `"layers": "selection"`.

**`seek`** — `time` (seconds, required). Moves the playhead. Commands without `time` / `start` use the
playhead, so **always pass explicit times** instead of relying on it.

**`play`** / **`pause`** — preview playback for Mohit to watch.

**`open_comp`** *(edit)* — `comp` (comp id from `get_state` "comps", or `"main"`). Editing, `get_state`
and rendering then use that composition. Prefer `in_comp` / `comp` arguments, which don't change
Mohit's view.

### 3.3 Projects

**`list_projects`** *(ro)* — saved projects, newest first: id, name, size, duration, layers, modified.
**`open_project`** *(edit)* — `id` (project id or exact name). Saves the current project first.
**`new_project`** *(edit)* — `name?` ["Project N"], `format?` youtube 1920×1080 | shorts 1080×1920 |
square 1080×1080 | portrait 1080×1350 | 4k 3840×2160 [youtube], `width?` / `height?` (override format),
`fps?` [30], `duration?` [10] (change later with `set_comp`), `template?` doc_intro | shorts_hook |
quote | title_3d. Creates, saves and opens it.
**`save_project`** — saves now (it also autosaves). **`rename_project`** — `name`.
**`close_project`** *(edit)* — saves and goes back to the home screen.

### 3.4 Media and files

**`import_media`** *(edit)* — `paths` (absolute paths on the PC, required), `add_to_timeline?` [false]
(also add each file as a layer, one after another), `start?` [playhead]. Copies photos / videos / audio
into the project and returns **media ids** for `add_layer {"media": …}`. Images larger than 4096 px on
the long side are downsized to 4096 on import (see 16). Paths must exist on Mohit's PC: Flow images in
`Documents\MotionAI_Flow\…`, Mohit's working folders (e.g. `C:\Users\1234\Downloads\NK_EP01\…`), or a
file you wrote with `write_file`.

**`list_media`** *(ro)* — media of the open project: id, type, name, pixel size, duration, file path,
AI description.

**`list_files`** *(ro)* — `path?`. Lists the user's `Documents\MotionAI*` folders (no path) or one
folder inside them (`"MotionAI_Flow/nk_ep01"`). Flow uploads land in `MotionAI_Flow`; your own files go
in `MotionAI_Files`.
**`read_file`** *(ro)* — `path` (starting with a MotionAI… folder, required), `encoding?` text | base64
[text], `max_bytes?` [2 000 000].
**`write_file`** — `path` (e.g. `"MotionAI_Files/plan.json"`, required), `text?` or `base64?`,
`append?`. Creates folders; returns the absolute path (feed it to `import_media`). Never writes outside
`Documents\MotionAI*`. (Mohit once refused Claude device access to `Documents\MotionAI_Files`; using the
app's own file tools for app work is fine, but don't use them to work around a refusal.)

### 3.5 Looking at the result

**`render_frame`** *(ro)* — `time?` [playhead], `width?` 160–1920 [960], `comp?`, `format?` png | jpeg
[png]. One frame rendered like the export (effects, 3D camera, text animation). Slow with particles /
light rays (~5–10 s). Prefer `preview_shot`.

**`preview_shot`** *(ro)* — `from?` [0], `to?` [comp end], `count?` 1–12 [6] (GIF: default 12, max 20),
`width?` tile width 160–960 [480] (GIF max 480), `comp?`, `format?` png | jpeg | gif [png]. Returns ONE
contact sheet (grid; each tile labelled `#n` and its time) plus the list of times. `gif` = small
animated GIF (≤ 20 frames, ≤ 2 s, ≤ 480 px; some clients show only the first frame). **The main way to
judge a move or a whole shot.**
win-56: `joins: true` = four frames for every cut in `from`..`to` (0.25 s before, last frame, first frame, 0.25 s after), one
row per cut, up to 12 cuts: the quick way to check transitions. Pictures still being read are waited for, never left out.

**`check_scene`** *(ro)* — `comp?`, `from?` [0], `to?` [end]. Lint without rendering. Returns JSON
problems, each with layer id(s), time, severity and a `fix` list of ready `run_commands` commands:
black gaps; layers ending before their set / starting at the playhead; 3D moves uncovering empty
canvas edges; cut-outs floating above the ground; text overlapping, off-frame or outside the safe area;
known-broken effects (blur on a 3D layer, scramble on Devanagari); missing media. `fix_all` collects
every fix. **Review fixes before applying them.**

**`editor_screenshot`** *(ro)* — `width?` 160–1920 [960]. PNG of the live editor preview exactly as
Mohit sees it (the editor's draw path, not the export renderer). Use it to confirm what Mohit will see.

**`get_logs`** — `limit?` 1–300 [50], `level?` error | warning | info [info = all], `clear?`. Recent app
errors and events (Flutter errors, async errors, export / encoder failures), newest last.

**`voice_markers`** *(edit, win-51)* — no arguments. A marker L1, L2… where each spoken line of the voice-over
starts (selected sound, else the first voice layer); returns start / end of every line.

**`audio_levels`** *(ro, win-51)* — `from?`, `to?`, `step?` seconds. Loudness of the mix without an export:
dB per second for voice / music / SFX, every clip's level, the peak and the times that clip. Aim for music
about 10 dB under the voice and a peak below 0 dB.

### 3.6 Batching

**`batch`** — `calls` (1–50 `{name, arguments}`), `continue_on_error?` [false]. Runs several tool calls
in ONE request, in order, returning every result (images included), each headed `[#n tool] ok|ERROR`.
Stops at the first error unless `continue_on_error`. `batch` cannot contain `batch`. Standard loop:

```json
{"calls": [
  {"name": "run_commands", "arguments": {"commands": [ ... ]}},
  {"name": "check_scene",  "arguments": {"from": 0, "to": 8}},
  {"name": "preview_shot", "arguments": {"from": 0, "to": 8, "count": 8, "format": "jpeg"}}
]}
```

### 3.7 Export and jobs

**`export_video`** *(edit)* — `resolution?` 720 | 1080 | 1440 | 2160 (short side) [1080], `fps?`
[project fps], `folder?` (absolute) [last used; Windows default `Videos\MotionAI`], `file_name?`
["<project>_<time>.mp4"], `high_quality?` [true], `wait?` [false], `timeout?` (with wait: default 540 s
with a progressToken, else 50 s; max 540). Saves and exports the **main** composition to MP4 (Mohit
sees the export screen). Without `wait` returns a job id at once.
win-51: `from` / `to` (seconds) export only a part of the video, with its sound.
win-56: finished 10 s pieces are kept and named by what is seen in them: exporting again (after a stop, a restart or an
edit) renders only the missing or changed pieces. `export_status` also gives `percent`, `ram_mb`, `at_seconds` and
`on_screen`. If the graphics driver drops the app, MotionAI starts again by itself (at most 3 times) and goes on.
`separate` [true, Windows]: the export runs as its own program, so a crash there never closes the editor and he can keep
editing; if it cannot start, the export runs inside the app as before.
`project` (id or exact name, on any tool that works on the open project): the call is refused when another project is open.

**`export_status`** *(ro)* — `job?` [latest], `wait_s?` 0–120 [0]. Phase setup / rendering /
finishing / done / failed, frame N of M, output file, error. `wait_s` holds the call until the export
finishes (or the time runs out): one call instead of polling.

**`job_status`** *(ro)* — `job?`. A background job (director, captions, export, depth):
running / done / failed / cancelled, message, result. Without `job`: all recent jobs.
**`cancel_job`** — `job` (required). Asks a running export or Director job to stop.

### 3.8 Automatic building

**`director_run`** *(edit)* — MotionAI's own Director (needs **MotionAI's own AI connection**, set in
the app's AI tab; without it build with `run_commands`). `brief` (required), `script?`, `narration?`
aroll | voiceover | phone_voice | silent, `aroll_media?`, `voice_media?`, `music_media?`, `language?`
hi | en | auto, `roman?` (Hinglish captions), `minutes?` 1–30 [3] (when the AI writes the script),
`captions?` [true], `sfx?` [true], `depth?` [true] (AI cut-outs), `review?` [true] (render and fix),
`look?` auto | cinematic_doc | shorts_punch | retro_film | noir | warm_travel | clean_minimal,
`wait?`, `timeout?`. Builds the whole timeline as one undo step. Returns a job id (minutes).

**`captions_generate`** *(edit)* — Whisper on the PC. `layer?` (video / audio layer; default selected,
else the first one), `style?` karaoke | word_pop | keyword | boxed | neon | punchy | typewriter | minimal
| hinglish | devanagari | decode [karaoke], `language?` hi | en | auto [hi], `roman?` (Hindi in Roman
script), `max_words?` 0–12 (0 = style default), `emphasis?` [true] (numbers, money, years, names),
`ai_emphasis?` (needs the app AI), `wait?`, `timeout?`. Adds caption layers with per-word timing.

**`suggest_patterns`** *(ro)* — `lines` (required: `[{"text":"…","start":0,"end":3.2}]`, times
optional, or one line per row), `style?` nr_doc, `tone?` auto | snow | desert | neutral, `presenter?`
[true], `asl?` [3.4], plus `presenter_min_gap?` [12], `presenter_max_gap?` [25], `cta_every?` [40],
`handle?` ["Mohitflix"] (see 13). Plans documentary patterns per beat; build with
`run_commands [{"op":"apply_patterns","plan":…,"assets":{…}}]`.

### 3.9 Templates and the asset library

**`apply_template`** *(edit)* — `id` (required), `slots?` (key → text | "#RRGGBB" | media id | "lib:<id>" |
list of ids), `start?` [playhead]. Inserts a scene template as one undo step (see 12.4).

**`library_search`** *(ro)* — `query?` (fuzzy; empty = newest), `role?` character | object | plate |
overlay | set_piece, `tags?`, `kit?`, `type?` image | video | audio, `transparent?`, `limit?` 1–100 [30].
Returns `lib:<id>` ids from Mohit's shared asset library.
**`library_insert`** *(edit)* — `id` ("lib:<id>", required), `add_to_timeline?` [true], `start?`,
`duration?`. Imports into the project (returns the media id) and optionally adds a layer.
**`library_import_folder`** *(edit)* — `path` (absolute folder, required), `recursive?` [true], `kit?`
[folder name], `tags?`, `green_screen?` auto | true | false [auto], `remove_mark?` [false]. Imports a
whole folder as one kit. Roles from file prefixes: `char_` character, `prop_` object, `plate_` / `bg_`
plate, `fx_` overlay, `cut_` set piece; a PNG wins over a same-named green-screen JPEG; duplicates are
reused. Slow for big folders.
**`library_clean`** *(edit)* — `ids?`, `kit?`, `all?`, `green_screen?` [auto], `remove_mark?` [true],
`restore?`. Keys flat green / blue screens to transparent PNG and / or inpaints the small AI sparkle
mark bottom-right (only when detected). Originals kept; `restore:true` undoes.
**`library_suggest`** *(ro)* — `brief` (required), `roles?`, `kit?`, `limit?` 1–30 [5] per role. Ranks
library assets for a shot.

### 3.10 Resources

- `motionai://manual` — this manual (text/markdown).
- `motionai://spec` — the command reference (text/plain), same as `get_command_spec`.
- `motionai://project` — the open project as complete JSON (all comps, layers, keyframes, media).

### 3.11 Long jobs and timeouts

`export_video`, `director_run`, `captions_generate` accept `wait:true`. With a client
`progressToken` (`params._meta.progressToken`) the server answers that request as `text/event-stream`
and sends `notifications/progress` (export: frame N of M) so the client timeout keeps resetting; it waits
up to `timeout` (default 540 s). Without a token it waits at most ~50 s (clients give up after about a
minute) and then returns the current status: follow up with `export_status {wait_s: 60}` /
`job_status`. In a browser-pane session there is no progress token: use `wait:false` + `export_status
{wait_s: 100}` in a loop.

## 4. The edit-command language

### 4.1 How a batch works

```json
{"commands": [
  {"op": "set_comp", "duration": 30, "background": "#000000"},
  {"op": "add_layer", "type": "image", "id": "bg", "media": "m_abc", "start": 0, "duration": 8, "fit": "cover"},
  {"op": "set_keyframe", "target": "bg", "prop": "scale", "time": 0, "value": [100, 100, 100], "ease": "easy_ease"},
  {"op": "set_keyframe", "target": "bg", "prop": "scale", "time": 8, "value": [112, 112, 100]}
]}
```

- Commands run **in order**; later commands can use ids created earlier in the same batch.
- Only reference ids that exist (from `get_state` / `get_layers`) or were created in the same batch.
- **Timing defaults (V2-B):** no `start` → 0 (NOT the playhead); no `start` and no `duration` → the
  whole comp (inside a shot / precomp: the whole shot). With only `start`, stills last 5 s.
  Video / audio / comp layers last their source. Pop-up components default to 5 s; "set" components
  (map, room, board, tv_frame, glass_screen, map_fly, route_follow, silhouette_crowd, poster, plaque,
  article) without start / duration span the whole comp. **Always give explicit `start` and
  `duration`** — it avoids every timing surprise.
- `layers[0]` is the **top** layer. `add_layer` inserts at the top unless `index` is given
  (`index: 0` = top; a larger index = lower). To put a new background under everything use a big index
  or `reorder_layer` afterwards.
- `in_comp: "<comp id>"` on ANY command runs it inside that comp.
- An unknown parameter on an effect is an error ("an effect only accepts its own params").

### 4.2 Values, properties, targets, eases

- Value = number or list `[x, y, z]`. Property paths: `position`, `anchor`, `scale` (percent),
  `rotation` (`[x, y, z]` degrees; 2D rotation is z), `opacity` (0–100), `volume` (0–200). One
  component: `"position.x"`, `"position.y"`, `"scale.x"`, `"rotation.z"` …
- `target` = a layer id or `"camera"`. Add `"effect": "<effect id>"` or `"mask": "<mask id>"` to address
  an effect's or mask's params (`prop` = the param key, e.g. `amount`).
- Colours `"#RRGGBB"`; transparent solids `"#00000000"`; many effect colours also accept `[r,g,b]`,
  and chroma accepts `"green"` / `"blue"`.
- Eases: `linear, hold, ease_in, ease_out, easy_ease, bounce, elastic, back`. **The ease on a keyframe
  shapes the motion FROM it to the next keyframe.**

### 4.3 Layers

**`add_layer`** `{type, id?, name?, media?, start?, duration?, source_in?, index?, is3d?, fit?, position?,
scale?, text?, font_size?, font_weight?, text_color?, align?, color?, width?, height?, animator?,
anim_duration?, box_color?, highlight_color?, shadow?, parent?, adjustment?, font?, text_style?, …}`

| type | needs | notes |
|---|---|---|
| `image` | `media` (image media id or `lib:<id>`) | `fit: contain | cover | none` (cover = fill the frame) |
| `video` | `media` | lasts its source; `source_in` = where in the clip it starts; `speed` via update_layer |
| `audio` | `media` | volume 0–200 (`set_keyframe prop volume` for fades) |
| `text` | `text` | font_size 90–160 for 1080p titles; `font`, `text_style`, `animator`, `box_color`, `shadow` |
| `solid` | `color` | `width` / `height` default = comp; `"#00000000"` transparent (for particles / adjustment) |
| `null` | — | invisible handle for parenting / grouping |
| `shape` | `kind` (+ size / points) | see 4.8 |
| `comp` | `comp` (comp id) | shows a precomp; `source_in`, `loop: true` |

- At creation only `position` and `scale` (and `is3d`, `parent`, timing, text / shape fields) are
  applied. **`anchor`, `rotation`, `opacity` and `blend` given to `add_layer` are ignored** — set them
  afterwards with `set_keyframe` at the layer start (anchor / rotation / opacity) and
  `update_layer {blend}` (see 16).
- `parent` must be an existing id. **Omit it when empty** — `"parent": ""` is an error.
- Adjustment layer: `{"op":"add_layer","type":"solid","adjustment":true,"color":"#00000000"}` — its
  effects apply to everything BELOW it (global grade, vignette, letterbox, grain, bloom, lens). Its
  opacity mixes the effect.

**`update_layer`** `{layer, name?, start? (moves keyframes too), duration?, source_in?, speed?, is3d?,
visible?, locked?, parent? (id or null), color?, text?, font_size?, font_weight?, text_color?, align?,
width?, height?, animator?, anim_duration?, box_color? ("none" removes), highlight_color?, shadow?,
outline?, extrude?, matte?, path?, blend?, font?, text_style?, stroke?, letter_spacing?, …}`.
**It does not change transform props:** `scale` / `position` / `rotation` / `opacity` on update_layer are
ignored — use `set_property` (static) or `set_keyframe`.

Other layer ops: `remove_layer {layer}` (children are un-parented, mattes cleared) ·
`duplicate_layer {layer, new_id?}` · `reorder_layer {layer, index}` · `trim_layer {layer, in?, out?}` ·
`split_layer {layer, time, new_id?}` · `replace_media {layer, media}` (keeps size / animation) ·
`swap_layer {layer, with, at, transition: pop|cut|fade|flash, duration 0.2, sfx}` (see 9.3).

### 4.4 Properties and keyframes

- `set_property {target, prop, value}` — static value; if the prop is animated it sets a keyframe at the
  playhead (so prefer `set_keyframe` with an explicit `time` on animated props).
- `set_keyframe {target, prop, time, value, ease?}` — adds / replaces a keyframe.
- `remove_keyframe {target, prop, time}` · `clear_keyframes {target, prop}` · `set_ease {target, prop,
  time, ease}`.
- `offset_property {layer, prop, by? | factor?}` — changes the value AND every keyframe (bulk nudge).
- Ken Burns: scale 100 → 112 over the clip with `easy_ease`; for documentary push-ins 100 → 106–110 in
  5–8 s is the reference speed.
- Anchor-point zoom (zoom into a point P without it moving): set `anchor` = P (in layer pixels) and
  `position` = P (in comp pixels) at the start keyframe, then animate `scale`.

### 4.5 Effects

`add_effect {layer, effect, id?, params?}` · `remove_effect {layer, effect}` ·
`set_effect_param {layer, effect, param, value, time?}` (with `time` it keyframes). Address the effect
by its id (default id = effect type). Animate params also with `set_keyframe {target, effect, prop:
<param>, time, value}`. The full list with every parameter, default and range is **Appendix A.1**
(57 effects). Highlights:

- Look: `color`, `tint`, `grade {lift, gain, saturation, contrast, amount}`, `mono`, `duotone`,
  `vignette`, `grain`, `light_leak`, `gradient`, `letterbox`, `halation`, `bloom`, `chromatic_aberration`,
  `lens_distortion`, `gate_weave`, `flicker`.
- Glow: `glow`, `deep_glow {amount 0-200, radius, threshold, spread, aspect %, chromatic, tint}`.
- Blur / focus: `blur` (not on 3D layers — use DOF), `edge_blur`, `motion_blur`, `radial_blur`.
- Atmosphere: `particles {kind confetti|leaves|stars|rain|snow|smoke|dust|bokeh|streaks|birds|clouds|
  debris|snow_spray|ice, amount, speed, color, direction}` (on a full-frame transparent solid),
  `dust`, `light_rays {angle, amount, color}`, `haze`.
- Distort: `curve {bend}`, `sway`, `glass_frame`, `torn_edge {side, amount}`, `page_curl`, `burn_edge`.
- Reveal / exit: `reveal {kind iris|ink|smoke|wipe, progress 0-100, softness, cx, cy}`,
  `disintegrate {progress, size, drift}`, `shatter`, `flash {amount (keyframe it), color}`, `glitch`.
- Keying: `chroma_key {color "green"|"blue"|"#RRGGBB", tolerance 50, softness 20, spill 50, choke
  -50..50, contrast, view "final"|"matte"}`.
- Compositing realism: `contact_shadow`, `light_wrap`, `shadow {distance, angle, blur, opacity}`,
  `outline {width, color}`, `silhouette {color, glow}`.

Looks in one command: `apply_style {style, layers?}` with `cinematic_doc, shorts_punch, retro_film, noir,
warm_travel, clean_minimal` (image / video layers) — or put a doc look on an **adjustment layer**:
`doc_golden_hour, doc_cold_night, doc_archive_sepia, doc_teal_orange, doc_noir_contrast,
doc_desaturated_war`, the win-43 cinematic looks `cine_blockbuster, cine_print_film, cine_bleach_bypass,
cine_moody_green, cine_dreamy_glow, cine_desert_heat, cine_arctic, cine_neon_noir, cine_monochrome_silver,
cine_vintage_70s`, plus `film_look` (grain + gate weave + halation + vignette + flicker; combine with a
doc_* or cine_* look).
- win-43 **depth fog** (aerial perspective, 3D layers): `set_comp {fog: {start: depth px, end: depth px,
  amount: 0-100, color: "#8FA0B4"}}` · `set_comp {fog: false}` turns it off. Far layers fade toward the
  colour (smooth ramp from start to end), exactly like distance through air — use it on every deep
  parallax scene (cool haze outdoors, warm dust in deserts, night blue, smoke). Also in Camera → Atmosphere.

### 4.6 Masks, track mattes, blend modes, motion paths

- `add_mask {layer, shape: ellipse|rect, center? [x,y] (layer px), size? [w,h], feather?, invert?, id?}` ·
  `update_mask {layer, mask, shape?, invert?}` · `remove_mask {layer, mask}`. Animate `center` / `size` /
  `feather` with `set_keyframe {target, mask, prop, time, value}`. Masks also clip what effects draw past
  the layer edge.
- Track matte: `update_layer {layer, matte: {layer: <matte id>, mode: alpha|inverse}}` — show the layer
  only inside / outside the matte layer (the matte is hidden). A keyed layer can be a matte.
- Blend: `update_layer {layer, blend: normal|screen|add|lighten|multiply|overlay|darken|soft_light|
  hard_light|color_dodge|difference}` — real blending over everything below. Not together with a track
  matte on the same layer. Double exposure = `screen` a photo over footage; highlighter / ink on paper =
  `multiply`.
- Motion path: `update_layer {layer, path: {points: [[x,y], …], smooth: true, orient: false}}` or
  `{from:[x,y], to:[x,y], bend: px, orient}`, then keyframe `path_progress` 0 → 100. Points are in the
  parent's space (comp px without a parent); while a path is set, `position` x/y is an offset from it.
  `path: "none"` removes it. Works on nulls too (children follow).

### 4.7 Composition, playback-wide settings, animate in / out

- `set_comp {name?, width?, height?, fps?, duration?, background?, motion_blur?: bool, dof?: {focus,
  aperture}}`. Make the duration fit the content.
- `animate_in` / `animate_out {layer, preset, duration?}` — presets: `fade, zoom_in, zoom_out, slide_left,
  slide_right, slide_up, slide_down, blur, spin, pop, whip, shatter, iris, ink, smoke, flash, glitch_flash,
  punch_in, swing_in {rotation 20, scale_from 2.5, background: layer id}, exposure_in {from 3.0}`.
  For scene changes prefer the `transition` op (9.1).

### 4.8 Shapes

`add_layer {type: "shape", kind: rect|ellipse|polygon|star|line|path, width, height, fill, fill2 (gradient),
stroke, stroke_width, corner, sides, inner, dash: [on, off], arrow_end, arrow_start, points: [[x,y],…]
(comp px, for line / path), smooth, closed}` (`shape` is accepted as an alias of `kind`).
Animate drawing with `set_keyframe prop "trim" [start%, end%]`, e.g. `[0,0]` → `[0,100]` (a pen
circle: ellipse, no fill, red stroke 6, trim 0 → 100 in 0.35 s). Highlighter bar: rect, fill
`#F5DE28`, opacity 60, blend multiply, scale.x 0 → 100 with the anchor at the left edge.

### 4.9 Text

Fields on `add_layer` / `update_layer` text layers:

- `text`, `font_size`, `font_weight` (100–900), `text_color`, `align` (left | center | right),
  `box_color` (background box; `"none"` removes), `highlight_color`, `shadow`, `outline` (outline-only
  stroke width), `stroke` (px edge behind FILLED letters, or `{width, color}`; `"none"` removes),
  `stroke_color`, `italic`, `letter_spacing`, `extrude` (depth px or `{depth, color}` = thick 3D edge;
  0 removes), `lead_color` + `lead_chars` (typewriter: newest letters coloured), `word_times` [s after the
  layer start, one per word] + `dim_color` (word_fade_grey).
- **Fonts** (`font: "<family>"`, unknown names rejected): condensed Anton, Bebas Neue, Oswald, Teko,
  Barlow Condensed · serif Playfair Display, DM Serif Display, Cinzel · script Great Vibes, Dancing
  Script · display Permanent Marker · mono / typewriter Special Elite, Roboto Mono, Share Tech Mono ·
  sans Inter, Montserrat, Poppins (incl. Poppins 800) · comic Comic Neue · Hindi (Devanagari + Latin)
  Noto Sans Devanagari, Hind, Mukta, Baloo 2, Rozha One, Yatra One, Kalam (Teko and Poppins cover
  Devanagari too). Devanagari in a Latin-only font automatically uses a matching Hindi font
  (Anton→Teko, serif→Rozha One, script→Kalam, sans→Mukta).
- **Text styles** (`text_style: "<preset>"`, explicit keys override): `doc_title` (Anton + 3D extrude),
  `gold_word`, `date_serif` (Playfair 900 years), `script_name`, `neon_outline`, `typewriter` (Special
  Elite typing on), `headline_red` (Oswald on a red box), `roman_caps` (Cinzel gold), `marker_note`,
  `caption_bold`, `hindi_bold`, `hindi_title`, `hindi_handwritten`, `caption_red_outline`,
  `stat_red_outline`, `osd_timestamp` (VCR stamp), `label_yellow_outline`, `stat_yellow`.
- **Animators** (`animator`, with `anim_duration` = whole animation): `none, typewriter, word_pop,
  fade_up, slide_up, karaoke, random_pop, scramble, write_on (handwriting wipe per word),
  typewriter_soft, letter_drop, word_fade_grey`. `scramble` is broken on Devanagari (check_scene flags
  it).
- **Marks** on text: `marks: [{phrase, style: highlight|circle|underline|color, delay (s after layer
  start), duration, color}]`. **Counters:** `counter: {from, to, prefix, suffix, decimals, delay,
  duration}`.
- Typing sound synced per letter: `add_sfx {kind: "typewriter", layer: <text layer with animator
  typewriter>}`.

## 5. Camera, 3D, depth and shots

### 5.1 Camera modes and simple moves

- `set_camera_mode {mode: off|2d|3d}`.
- `camera_move {preset, start?, duration?, amount?, ease?, direction?: left|right|up|down}` — each move
  starts from the camera state at `start`.
  - 3D presets: `push_in, pull_out, orbit (amount = degrees), dolly_zoom, drone_reveal, truck, pedestal`.
  - 2D presets: `pan_2d, zoom_in_2d, zoom_out_2d, rotate_2d, shake (amount = px)`.
  - `punch_in {point? [x,y] | target?, amount? (×2.6), duration? (0.45), ease? (ease_in), layer? | map?,
    center?: true, blur?: true, sound?: true | "whoosh" | false}` — fast zoom punch with motion blur and
    whoosh (emphasis / right before a twist). With a 3D camera pass `layer`/`map` to punch a group.
- Keyframe the camera directly: `set_keyframe {target: "camera", prop: "position" | "point_of_interest"
  | "rotation" | "zoom", time, value}` (check `get_state` → camera for the exact prop names of this
  build).
- `camera_shake {start, duration?, amount? 0-100 (40), style: handheld|walk|impact|earthquake}`.

### 5.2 After-Effects camera (win-40)

`set_camera {type?: one_node | two_node, lens_mm?: 15|20|24|28|35|50|80|135|200 (any 5..1000),
focus_lock?: true, blur_level?: % (DOF strength), aperture?, focus?, orientation? [pitch, yaw, roll],
time? (keyframe these at a time)}`.

- `one_node` aims with `orientation`; `two_node` looks at its point of interest (orientation is applied on top,
  like AE). Switching between them keeps the current aim.
- win-43: camera `rotation` [x tilt (+ = look down), y pan (+ = turn right), z roll]° — AE's X/Y/Z Rotation, on top
  of the aim, for both types: `set_property {target: "camera", prop: "rotation", value: [x, y, z]}` (or
  `"rotation.y"`); keyframe it like any property. The editor shows it with Position, Point of Interest,
  Orientation, Zoom / focal length / angle of view and Depth of Field as AE-style scrub fields; Mohit can also
  drag on-screen gizmos (W move, E rotate, R scale, C camera orbit / pan / dolly, X world/local) in every view.
- `focus_lock: true` keeps the focus distance on the point of interest (AE "Lock to Zoom" style).
- `set_view_layout {layout: "1"|"2"|"4"|"1+3", views?: [active|front|left|top|back|right|bottom|custom1|
  custom2|custom3], custom?: {custom1: [yaw, pitch, distance]}}` — editor viewer panes. Working views
  show 3D layers, the camera frustum and the point of interest. This only changes Mohit's editor
  panes, not the render.

### 5.3 Depth of field and rack focus

- `set_dof {focus: "target" (follows the camera_shot target) | layer id | px | "off", aperture?
  (20 default; 10 subtle, 40 strong)}` or `set_comp {dof: {focus, aperture}}`.
- Rack focus: `set_dof {keys: [{t: 3.0, focus: "fg_layer"}, {t: 4.2, focus: "wall_layer"}],
  aperture: 30}` — keyframed focus between subjects (3D layers).
- 2D fallback rack focus: keyframe `blur` amount on the layers (0 ↔ 12) in opposite directions.
  `blur` on a 3D layer is a known-broken combo (check_scene flags it): use DOF for 3D layers.

### 5.4 "Compose flat, play deep": make_3d + camera_shot

1. Lay the shot out flat (2D): plate at the back, cut-outs in front, foreground objects on top.
2. `make_3d {layers?: [ids] (default: everything visible at start), bands?: {id: sky|far|mid|near|front},
   start?, haze? 0-100 (25; 0 = off), contact_shadows?: true}` — puts each layer on a depth band (guessed
   from name / type / size / position if not given), converts to 3D, keeps the first frame identical.
   Parented layers move with their group root. Far / sky layers get atmospheric haze; near / mid cut-outs
   standing in the lower frame get a contact shadow.
3. `camera_shot {move, target?: layer id, point?: [x,y], start, duration, ease?, intensity? 0-1,
   direction?: left|right, cut_to?: layer id}`.

| move | what it does |
|---|---|
| `drift` | slow push-in + drift (the default documentary feel) |
| `fly_to` | flies toward a target layer / point |
| `push_through` | flies through the target (door / window); turns motion blur on |
| `pass_by` | camera passes by sideways (direction) |
| `reveal` | starts behind the nearest front layer, reveals the scene |
| `pull_back` | starts in extreme close-up, pulls back |
| `orbit` | orbits ≤ 25° (direction) |
| `truck` | real sideways dolly (camera and aim slide together: strongest parallax) |
| `arc` | orbit up to 40° with a slight push-in |
| `crane` | rises while tilting to the target (direction down = sinks) |

The camera always stays ≥ 30 px from every layer and full-frame backgrounds grow so no edge shows.
`cut_to` cuts to that shot at the end behind a white flash (the 3D set ends there) — avoid for
Mohitflix (prefer continuous moves).

- Reuse: `save_shot {name, from?, to?}` / `load_shot {name, start, layers?: {savedId: newId}}`;
  `save_recipe {name, layer}` / `apply_recipe {name, layer, start?}` / `delete_recipe {name}` (a layer's
  move + transition + atmosphere + look + frame, keyframes relative to its start).

### 5.5 Manual 2.5D parallax rig (Mohit's proven method)

When `make_3d` framing is not what you want, build parallax by hand with null rigs per depth (this is
what the NK cold open used): per comp `C`, a back rig `C_rgB` (k = 0.55) and a front rig `C_rgF`
(k = 1.4). For a camera scale move s(t) around centre C and drift D:

- rig scale `s_k = 1 + (s − 1) · k`
- rig position `pos = C − (P − C) · (s_k − 1) + D · k · t / d` (P = push point the camera moves toward,
  D = ±70 px drift, d = shot length) — this keeps P fixed on screen while the rig scales
- background plate parented to `C_rgB` (scale it to ~126 % so edges never show); foreground pieces
  (table, radio, door edge, lamp) parented to `C_rgF`; mid layers unparented (k = 1).
- Set the rig's anchor / rotation by `set_keyframe` at t0 (not at `add_layer`).

### 5.6 Shots and sequences (one command = one parallax shot)

`add_shot {id?, name?, start? (default: end of the last shot in main), duration? (6), style?, plate: media
id, layers: [{media, role?: sky|far|mid|near|front|ground, id?, name?, x? (0..1 centre), ground? (0..1
where its BOTTOM stands), height? (0..1 of frame height), flip?, hero?: true, effects?: ["sway" |
{effect, params}]}], floor? (0.55–1.2, default 0.88), ground?: "auto" | "shadows" | "none" | floor media,
ground_color?, camera?: [{move, target?: layer | media | role | "hero", start, duration, intensity, ease?,
direction?}] | "none", atmosphere?: "dust" | ["dust","haze"] | {dust: 40, haze: 30} (dust, rain, snow,
smoke, fog, haze, light_rays, birds, leaves, bokeh, embers, clouds, stars), look?, title?: "text" |
{text, subtitle?, font?, text_style?, at?, position?}, caption?: "text" | {text, at?, duration?,
position?, font?}, keep_far_visible? (true)}`

- Builds a precomp (own 3D camera) with the plate + cut-outs auto-sized by role (front ≤ 45 % of frame
  height, people at mid ≈ 62 %, far ≈ 27 %), feet on one floor so nothing floats, depth bands, camera
  moves that never touch a layer or show an empty edge; then ONE comp layer in main. Shot id = precomp
  id = comp layer id (`in_comp: <shot id>` edits inside).
- Styles: `opening_reveal` (reveal from behind the foreground + drift, haze, cinematic_doc),
  `character_focus` (drift → fly_to hero), `crowd_pass` (pass_by, warm_travel), `slow_push_detail` (one
  slow fly_to, light rays), `crash_pull_back` (tight → crash back to wide, noir).
- `sequence {shots: [add_shot specs], start?, transition?: type, transition_duration?, transitions?:
  [{between: [i, i+1], type, duration? (0.6), overlap?: true, …params}]}` — shots back to back; a
  transition overlaps the next shot ("cut" = none).
- `update_shot {shot, …fields, ripple?}` rebuilds with changed fields (refuses if the shot comp is used
  elsewhere) · `remove_shot {shot, ripple?: true}`. `get_state` → `shots` lists them.
- Known: `add_shot` frames **exteriors** well; **interiors** via add_shot / make_3d + camera_shot were
  framed badly in tests — for rooms prefer the `room` component (5.7) or the manual rig (5.5).

### 5.7 Real 3D sets: the `room` component

`add_component {type: "room", back?|wall?, left?, right?, floor?, ceiling? (media ids, one image per plane),
items?: [media id | {media, x (0..1 across the floor, or px), z (0 front .. 1 back), height px, role:
person|prop, shadow}], foreground?: [{media, x 0..1, z -0.9..0 (in front of the room), height, y}],
width?, depth?, height? (px), color?, shadows? (true)}` — walls / floor / ceiling are 3D planes, so camera
moves show true perspective; people stand ON the floor at their depth with contact shadows; foreground
objects near the lens give depth and natural wipes. **Prefer it to one flat plate whenever the camera
moves sideways.** Template `set_room` (3D sets) builds one from slots back / left / right / floor /
people / foreground. Street equivalent: template `set_street`.

`board {media, curve 0-100 (or bend), frame: wood|glass, pop: true|false, title?}` — curved board, the
picture pops out with overshoot.

### 5.8 Photo → 3D (exists; not the Mohitflix method)

`photo_to_3d {media | layer, layers?: 3-6 (4), start?, duration?, camera?: move | {move, intensity,
direction, start, duration} | "none", intensity? 0-1 (0.5), model?: auto|depth|fake}` — estimates depth
(AI model on Windows), cuts the photo into depth layers, fills behind, adds the move. Background job
(`depth_N`, poll `job_status`). `depth_map {media, model?}` → a grayscale depth image. **Mohit's rule: no
fake depth maps — build layered scenes from separate images instead.** Use only if he asks.

### 5.9 Realism: make cut-outs look photographed

- `match_colour {layer: cut-out, to?: plate | "below", amount? 0-100 (60; exposure capped 75–140 %),
  light_wrap?: true}` — run for every pasted person / prop.
- Effects: `contact_shadow {opacity 55, softness, length, angle (light direction: 0 right, 90 overhead,
  180 left), color, cast 0-100}`, `light_wrap {amount, width, color}`, `grade`, `haze`, `bloom`,
  `halation`, `chromatic_aberration`, `lens_distortion`, `gate_weave`.
- Recipe: make_3d → match_colour on each cut-out → camera_shot → set_dof {focus:"target"} → a doc_* look
  (+ film_look) on an adjustment layer → camera_shake handheld (amount 15–25) for a filmed feel.

### 5.9b A whole shot in one command: `build_shot` (win-56)

`build_shot {start?, duration?, camera?: [{t, position?, poi?, zoom?, roll?, ease?}], floor_y?, layers: [{layer, media?,
at?: [sx, sy], height? | width?, distance? | z? | on_floor?, stand?, face?, cover?}], focus?: [{t, layer, ease?}],
aperture?}`. Only the maths, no template and no default look: choose every value for the shot in hand.
- `at`, `height`, `width` = what is SEEN in the first frame (px); the command works out position and scale at that depth.
- `on_floor: true`: `at` = the feet; the distance is found so the feet touch `floor_y` (world y). `stand` = `at` is the
  feet, distance given. `face` turns the layer to the camera. `media` makes the layer (`layer` = its new id).
- `cover: true`: a backdrop grows until no edge shows during the whole move.
- `t` counts from `start`. `focus` pulls the lens from layer to layer. The log gives each distance and warns when the
  camera passes through a layer.

```json
{"op": "build_shot", "start": 12, "duration": 5, "floor_y": 900, "aperture": 12,
 "camera": [{"t": 0, "position": [900, 520, -2600], "poi": [960, 540, 0]},
            {"t": 5, "position": [1020, 520, -2250], "poi": [960, 540, 0], "ease": "ease_in_out"}],
 "layers": [{"layer": "yard", "distance": 5200, "width": 1920, "cover": true},
            {"layer": "guard", "media": "img_3", "at": [700, 830], "height": 520, "on_floor": true},
            {"layer": "wire", "distance": 700, "width": 2300}],
 "focus": [{"t": 0, "layer": "wire"}, {"t": 2, "layer": "guard"}]}
```

### 5.10 Classic parallax helper

`parallax_rig {layers: [backId … frontId], depth? (px between layers, 500), push? (350), start?,
duration?}` — quick 3D parallax for a stack of layers.

---

## 6. Precomps (nested compositions) and bulk operations

### 6.1 Precomps

- `precompose {layers: [ids], name?, id? (new comp id), layer_id? (new comp layer id), move_attributes?:
  true}` — moves the layers into a new comp and puts ONE comp layer in their place (picture identical).
  Effects / masks / curve / glass_frame / 3D on the comp layer then apply to the whole group.
  `move_attributes: false` (one layer) keeps its transform / effects on the comp layer.
- `unprecompose {layer, keep_comp?, force?}`.
- `add_comp {id?, name, width?, height?, duration?, fps?, background?}` — new empty comp; fill it with
  `in_comp`.
- `add_layer {type: "comp", comp, start?, duration?, source_in?, loop?: true}` — reuse a comp any number of
  times. Time remap: `update_layer {layer, source_in, speed (0.05–16), loop}`.
- `open_comp {comp | "main"}` switches what later commands edit (CURRENT PROJECT shows `editing_comp`).
  A comp cannot contain itself.
- Building pattern for long videos: **one precomp per scene** (`S01`, `S02`, …) placed on main back to
  back, transitions between the comp layers on main. Edit inside with `in_comp`, look with
  `preview_shot {comp}`.

### 6.2 Bulk operations

- `for_layers {layers: [ids] | "selection", filter?: {type?: "text" | ["image","video"], name_contains?,
  is3d?, in_range?: [t0, t1], visible?, locked?, has_effect?, parent?}, command: {…single-layer op with
  "$layer"…} | commands: [...], skip_errors?: true}` — `$layer` → id (also inside strings, e.g.
  `"new_id": "$layer_b"`), `$index` → 0,1,2…, `$layer_start` / `$layer_end` → its times.
  E.g. fade in every text: `{"op":"for_layers","filter":{"type":"text"},"command":{"op":"animate_in",
  "layer":"$layer","preset":"fade"}}`.
- `select {layers | filter, mode?}` (also the `select` tool).
- `align {layers, mode: left|center|right|top|middle|bottom, to?: selection|comp|<layer id>}` ·
  `distribute {layers, axis: horizontal|vertical, by?: center|gap}`.
- `align_time {layers, mode: start|end|stagger|sequence, time?, step? | frames?, gap?, order?:
  given|stack|time}` · `shift_time {layers, by}`.
- `transform_layers {layers, move?: [dx, dy], scale? (factor), rotate? (deg), center?: [x, y]}`.
- `offset_property {layer, prop, by? | factor?}` (value and every keyframe).
- `parent_layers {layers, parent: id | null}` (keeps them in place) · `group_layers {layers, name?}`
  (null parent at their centre).
- `paste_layers {layers: [layer JSON], media?, comps?, time?, index?}` · `paste_effects {layer, effects,
  replace?}` · `paste_animation {layer, props, from_start?}` (the editor's copy / paste formats).

## 7. Components

`add_component {type, id?, start?, duration?, x?, y?, scale?, enter?, exit?, sfx?, …fields}`.
`x`, `y`, `size`, `width`, `height`, `*_size` accept a **fraction 0–1 of the frame** or pixels.
Every component is a group: null layer **`<id>_g`** with children **`<id>_<part>`** — move / scale /
fade / parent the group to move everything; `get_layers` shows the parts. One `add_component` = one
undo step. Sounds (pop / tick / paper / ui_click…) are added automatically unless `sfx: false`.
Full list of types: Appendix A.2 (76). `list_components` gives the live list.

### 7.1 Basic documentary kit

| Component | Fields |
|---|---|
| `source_card` | `source, headline, body, highlights: [phrases in body], circle: "word/date", underline, style: white|paper, width, tilt` — quote card with highlights |
| `lower_third` | `source, text, highlights` · V3: `style: "bar_wipe", text, gradient: [c1, c2], kicker?, animator` (CTA / chapter line, bar wipes L→R) |
| `badge` | `label, color, media?, size, break_at? (s → shatters)` — organisation badge |
| `photo_card` | `media, caption, width, tilt` · V3: `frame: polaroid|white_border|torn_white|curl_corner, backdrop: grunge_navy|grunge_red|paper_grey, mono (true for torn_white), title, key_phrase (cyan), key_color, reveal_prop (cut-out that rolls across and reveals the key phrase), push (5 %/4 s)` |
| `pin` | `x, y, label, color` |
| `route_arrow` | `from: [x,y], to: [x,y], bend, color, dashed, stroke_width, draw` |
| `speech_bubble` | `text, width` · V3-D: `messages: [{text, at}], style: comic|clean|radio, tail_to: [x,y] | layer, attach: layer (follows it), cps 30, type_delay 0.15, exit: pop|puff|fade|none, blink, auto_fade, sound` |
| `cta` | `text, color` — subscribe pop-up |
| `glow_word` | `text, behind?: layer id` |
| `timeline` | `from, to, step, marker, label, spacing, slide` — year ruler sliding under a fixed red marker, stopping on `marker` (`style: "classic"` = old dot timeline) |
| `counter` | `from, to, prefix, suffix, decimals, color` |
| `tv_frame` | `width` |
| `map` / `map_pin` / `map_route` | see chapter 8 |

### 7.2 Doc kit V1

| Component | Fields |
|---|---|
| `name_tag` | `name, role, color (bar, default #FFD400), x, y, size` — name + role on a yellow highlighter bar sweeping in (introduce a person) |
| `character_label` | `text, x, y | attach: layer (+ at: [fx, fy]), side: left|right, style: black|red, glow` · V3: `style: plain|print, name, role, on?: layer` (small red role over a big name, no box) |
| `arrow_callout` | `from: [x,y], to: [x,y], radius, text?, color, bend` · V3: `circle: false, role, name, sweep 180` (≈180° arc arrow drawn in 0.25 s) |
| `censor_bar` | `x, y, width, height, rotation, color, glow_color, glow, text?` — glowing bar over the eyes. **Always over AI likenesses of real people** |
| `plaque` | `title, name, dates, text, style: stone|bronze|wood, width` |
| `poster` | `title, subtitle, body, footer, media?, tilt` or `items: [{title, subtitle, body, media}]` |
| `glass_screen` | `media: id | [ids] (cycled every "every" s), width, bend, color (light-leak sweeps), backdrop: true` |
| `title_slam` | `title, subtitle, color, color2, title_color, subtitle_color, edge_color, leak_color, size, drop (2.6 s), hit?: sfx id | "none", music?: audio id | "none"` — viral 3D intro |
| `foreground_wipe` | `media? (cut-out PNG), direction: left|right, at, length` — object sweeps past the lens; put a cut at start+at+length/2 |
| `icon_badge` | `media? or text, shape: rounded|circle, color, size, glow` |
| `icon_stream` | `icons: [media | text | {media|text, color}], from, to, bend (0.35), count, interval, travel, size, shape` |
| `scanner` | `logo?, logo_text, targets: [{media?, label, x?, y?}], origin, color, dwell, swing, beam_angle, target_size` |
| `silhouette_crowd` | `media: [cut-outs], count, color (#FFC107), glow, labels, highlight: index (+ eye_bar), confetti` |
| `number_tiles` | `text ("200 Y"), word? ("AGO"), size, roll, stagger, tile_color, text_color` |
| `date_title` | `text ("1831"), subtitle?, color, streak: true` |

### 7.3 The `article` component (the most-used evidence element)

V1 fields: `media: screenshot id or [ids], marks: [{box: [x0,y0,x1,y1] (0..1 of the screenshot) |
boxes: […] | phrase: "exact words" (the app finds it with vision), style: highlight|circle|underline|
redact|box, delay, duration, color, word (redact: scramble settles to it), item}], tilt, width, torn:
top|bottom|both|none, backdrop: stars|dust|plain|none, bg, bg2, curve?, edge_blur?, scroll: true|false,
coming_up: true|"text"`. Tall screenshots scroll and stop on each mark.

win-43 `theme`: `stars` (default, purple night) | `obsidian` (black + gold dust, premium) | `newsroom` (charcoal desk) |
`paper_desk` (warm brown) | `cold_case` (blue-grey) | `crimson` (dark red) — backdrop colours, dust and film grain in one word.

V3 extras: `fullbleed: true` (page fills the frame) · `enter: "slide_up_over"` (0.3 s expo-out over the
previous shot) · `exit: slide_left|slide_right|<animate_out preset>` · `tilt3d: true | {from: [22,0,-2],
to: [0,0,-1], duration: 0.5, at?}` (settles from a 3D tilt; lives in precomp `<id>_pc` shown by 3D layer
`<id>_3d`) · `perspective: {rx, ry}` · `drift` (push %, 5) · `theme: "dark"` (black page, text tint
#E8F07A + glow + chromatic aberration; `text_tint`) · `backdrop: newsprint_wall | newspaper_collage |
clean | grunge_red | grunge_navy | paper_grey | stars | dust | plain | none` · `lines: sequential (0.6 s per
line) | overlap | together` · `blend: "multiply"` (highlighter tints like real ink) · `highlight_color`
(lime #E5F51A on newsprint, pink #F0A0A0 on clean, yellow else), `pen_color` (#E0201B), `ellipse_style:
pen | loop` · `focus: [{mark, zoom: 1.9, duration: 0.35, at?}]` (punch-in centring a mark; zoom 1
returns) or a mark's `zoom: true | 1.7` · `scroll_whip: {to_mark, duration: 0.25}` · `embed: {media,
after_mark | box, width: 0.8, at?}` → photo layer `<id>_embed` (pair with `zoom_into_photo`) · `sfx: true`.

Mark extras: `style: brush | text_color (#D0202A / #E8F53A) | pen_circle (red pen ellipse 0.35 s with an
overlapping end) | counter_box {from, to, steps 6, prefix, suffix, decimals} | box | redact`, `at_word:
"spoken words"` (timed from caption word timings + 0.15 s) | `at` (comp s) | `delay`, `done: true` (already
drawn when returning to the page), `id, blend, lines, ellipse_style, duration, color`.

When: any document / web / news source is quoted → article (newsprint_wall + lime multiply highlight for
newspapers; clean + pink for web pages; dark theme for leaked / secret docs), 2 marks, hold 3–7 s, marks
0.1–0.3 s **after** the spoken keyword. **Evidence is always followed by a reenactment of the fact.**
Mohitflix: design our own neutral page images (no real logos / wordmarks); a `source_tag` under it.

### 7.4 Evidence kit V3-B

| Component | Fields · when |
|---|---|
| `circle_mark` | `x, y, width, height (px), attach? + at: [fx,fy], color "#F01818", stroke 0.012 (×h), glow, draw 0.5, hold 0.9, undraw: true` · a critical detail in a photo |
| `inset_circle` | `media, x, y, from: [x,y], size 0.3 (×h), ring: {color, width: 6}, label, label_style: yellow_outline|white, enter: grow_from_point, exit: shrink_to_point` · an object / place a character mentions (radio, gun, valley) |
| `book` | `title, author, colors: [cover, title, author], cover? (else generated — never a real cover), pages: [{text} | {media}], marks: [{phrase | box, style, delay?, page?}], bg: grunge_red|grunge_navy|paper_grey|"#hex"|none, enter: rise|side_popin, open_at 1.6, flips 1, zoom_to: page|none, tilt 4, height 0.3, read?` · a book is named (6–10 s) |
| `note_card` | `text (one word), paper: notebook|sticky|torn, text_color "#B3121E", font "Permanent Marker", x, y, width 0.32, tilt -6, glide 0.15, glide_from` · an abstract key concept (PLAN, PACT, RULE) |
| `list_card` | `items: [text | {text, at, color}], title?, paper: notebook|plain|torn|<media>, font "Kalam", ink "#1C2B5A", item_interval 0.4, write_cps 16, pop_scale 1.6, exit: drop|none` · inventory / list / plan items |
| `handwrite_card` | `text, font "Kalam", paper, write_cps 8, x, y, width 0.42, pen?: cut-out, pen_tip: [fx,fy]` · a handwritten note / letter quoted |
| `quote_hole` | `plate (seen through a ragged hole), source, body, highlights, hole: {w 0.55, h 0.4, x 0.5, y 0.42, roughness 60}, card_color "#1F2B45", source_color "#DDF06A", mark_color "#C8323A"` · a softer second source (podcast / interview) |
| `source_tag` | `text "Source – site.com", color "#F2A6A6", text_color "#5A1414", font "Playfair Display", x, y | attach` · under any photo / page from a source |
| `object_reveal` | `media (prop cut-out), reveals: [layer ids], path: roll_lr|roll_rl|slide_lr|slide_rl, y, size 0.22, start, duration 1.4` · playful reveal of a title word |
| `photo_wall` | `photos: [ids], bg: paper_grey, splatter: true, dwell 2.5, move: pan|whip, tilt_range 8, color_last: true, size 0.56` · archive montage |
| `stain` | `x, y, size 0.45, color "#D00010", tones 2, grow 0.5, roughness 70` |
| `doodle` | `paths: [[[x,y],…] | {points, arrow, closed, color, width}], color, width 4, draw 2.0, jitter: true, stamp?: {text, x, y, size, color}` · explaining a technique on a top-down plate |

### 7.5 Data / HUD / overlay kit V3-C

| Component | Fields · when |
|---|---|
| `unit_chart` | `total_label, groups: [{count, color, label, at?}], icon: person|seat|<icon>|media, cols (10), area: [x0,y0,x1,y1], stagger (0.03)` · a total and its breakdown |
| `people_grid` | `total, alive, alive_color (#C62828), dead_color (#8A8A8A), dead: fade|grey|x, dead_at (1.6), rows (2), names: [{name, role}], count_text, count_at, media?, alive_index?` · survivors vs casualties |
| `stat_figure` | `icon: scale|money|clock|fuel|<icon>|media, from, to, steps (6), step_time (0.25) | count, label, unit, prefix, decimals, figure: human|media|none, color_from, color_to` · a value changing over time |
| `calendar_flip` | `from (1), to, rate (4 pages/s), header_color (#E0245E), label, size (0.2), tilt [50,0,-20], caption?` · durations in days / "kitne din?" |
| `clock_stamp` | `lines: ["DAY 61", "12 DEC 1972", "03:21 PM"] | [{text, at}], x, y, size (0.058 h), cps (13), blink_colon, retype: [{text, at, line?}], darken_below (0.3), persist?, font (Share Tech Mono), italic` · an exact date / time spoken; retype on a time jump ("Raat ka waqt" → 22:47) |
| `clock_overlay` | `opacity (30), scale (140), spin (1), style: face|line, enter: fade|rise, glow, blend?: screen|add|lighten, sfx` · time passing |
| `split_screen` | `orientation: vertical|horizontal|diagonal, angle (10), a: {media|layer, label, value, note, color}, b: {…}, max?, unit?, divider: {color (#FFE000), width}, middle?` · two clashing sides ("ek taraf… doosri taraf") |
| `gauge_hud` | `from, to, step, unit, label_every, side: right|left | top|bottom, pointer_color, scroll, spacing` · altitude / speed / depth |
| `icon_sticker` | `items: [{icon|media|text, at}], color (#FFE500), icon_color, x (0.8 w), y (0.45 h), size (0.13 h), swap: squash|pop|flip` · presenter lists items |
| `icon_drop` | `icon: stop|handshake|check|cross|warning|music|heart|… | media, enter: drop|rise, bounce, size (0.22 h), color?` · one concept lands hard |
| `social_cta` / `social_bug` | `platform: youtube|whatsapp|facebook|twitter|x|instagram|telegram|custom, line1, line2, handle ("Mohitflix"), color, x, y, hold (2.8), exit: fade|disintegrate|…` |
| `ui_toggle` | `from: off|on, to, at (0.5), size (0.1), on_color, off_color, label?, labels?` · a device starts / stops |
| `audio_wave` | `width (0.42), height (0.16), bars (40), color (#7FB2FF), bg (#0B1E6B), speed, levels?, label?` · a broadcast / radio message (the NK radio) |
| `flag_badge` | `country (ISO / name), size (0.12 h), ring, label?` · a country's people / broadcast named |
| `presenter_stats` | `lines: [{text, at, color?, lead_color?}], x (0.67 w), y (0.3 h), size (0.03 h), animator` |
| `info_card` | `title, lines, width (0.3), accent (#2EE6E6)` · an event's title / date / address |
| `stat_title` | `line1, line2 (number line), emphasis (1.6), style: red_outline|yellow|white, size` · a big stat is the sentence |

Vector icons (our own drawings): person, seat, scale, money, clock, fuel, stop, handshake, check, cross,
warning, music, heart, radio, plane, helicopter, globe.

## 8. Maps and geo layers

Two systems exist. **Use the geo layer (8.1) for new work**: it re-projects every frame (GEOlayers
style), so camera flights stay sharp at any zoom. The older map components (8.2) are image-based kits
that still work and power some templates / patterns. **India is always drawn with India's official
boundary** in both.

### 8.1 Geo layers (win-40)

`add_geo {id?, style?, projection?, focus? | center? [lon, lat], zoom? (1 = whole world / whole globe),
highlight?, routes?, pins?, graticule?, borders?, labels?, texture?, font?, label_size?, border_width?,
dim_others?, atmosphere?, is3d?, reveal?: {start, duration}, fly?: {to, zoom?, start, duration}, start?,
duration?}` — a shape layer with a `geo` field.

- **Styles (12, see win-43 below for 6 more):** `dark_political` (Dark Political), `satellite` (Satellite Relief), `paper_vintage`,
  `blueprint`, `neon` (Neon Night), `clean_light` (Clean Light — the 2025 reference "light-grey map with
  saturated fills"), `newsprint` (Newsprint Ink), `documentary_gold`, `night_lights` (Night Lights — dark
  north Korea at night), `hologram` (Hologram HUD), `clay` (Clay 3D), `military` (Military Ops). Aliases:
  dark, political, sat, relief, paper, vintage, light, ink, gold, night, hud, ops.
- **win-43 styles (+6 → 18):** `obsidian_gold` (black + champagne gold glow, premium documentary), `terrain` (natural relief atlas), `war_room` (red tactical scan), `cinematic_teal` (teal sea, orange highlight), `arctic_white` (icy light), `old_atlas` (aged atlas paper). Aliases: atlas, war, teal, arctic, gold_dark.
- **Projections:** `equirectangular`, `mercator`, `natural_earth`, `globe` (with `atmosphere` rim).
- **focus:** a country name / ISO code → centre + fitting zoom. `center: [lon, lat]` + `zoom` for exact
  framing (lon first!).
- **highlight:** a country, or a list `[{code, fill?, stroke?, glow?: 0-100, extrude?: px (3D slab),
  label?: text | true, flag?: true, from?, to? (reveal window 0..1 of geo_progress)}]`.
- **routes:** `[{points: [[lon,lat], …] (great-circle legs), color, width, dashed, glow, arrow, arc?: 0..1
  (flight lift), comet?, from, to, label}]`.
- **pins:** `[{lon, lat, label, color, kind: dot|ring|pulse|diamond, at: 0..1, size}]`.
- `dim_others` darkens everything but the highlights; `labels` country names; `graticule` grid lines;
  `borders`, `border_width`, `font`, `label_size`; `texture` for satellite styles.
- `is3d: true` → pitch it with rotation X + the 3D camera (map tilts back in perspective).
- **Animate:** `set_keyframe` on `geo_center` [lon, lat], `geo_zoom` [x], `geo_progress` [0..100]
  (draws routes, reveals highlights / pins / labels in order, by their from / to / at windows).
  `reveal {start, duration}` keys geo_progress 0 → 100 for you.
- **regions (v4-maps):** `[{points: [[lon,lat], …] (closed outline), fill?, stroke?, stroke_width?, dashed?,
  glow?, extrude?, label?, from?, to?}]` — anything the country data does not have: a province, a princely
  state, a disputed area, a compound. Solid regions look like a highlighted country (slab, glow, border);
  `dashed: true` draws a dashed outline that draws on with the reveal (fill only when given).
- **`geo_attach` (v4-maps)** `{layer, map, at: [lon, lat] | country  OR  path: [[lon,lat], …], start?,
  duration?, ease?, orient?, scale_with_zoom?, step?}` — pins any layer (cut-out ship, tank, explosion,
  photo card, big text) to a place on the map, or moves it along a route. The layer's position is baked as
  keyframes that follow the map's centre, zoom and own transform, so it stays on its spot during flights.
  `orient: true` turns it to face the route (art should face right); `scale_with_zoom: true` makes it grow
  with the map. Run it **after** the map's `geo_fly` / keyframes and re-run it if the map animation changes.
  The layer must not have a parent.
- **Glowing rivers and coasts:** a route with `arrow: false, comet: false, glow: 80` through the river points.
- `update_geo {layer, …any add_geo key}` · `geo_fly {layer, to: country | [lon, lat], zoom?, from?,
  from_zoom?, start?, duration? (2.5), ease?, arc?: true (pull back mid-flight on long hops)}`.

Example — Korea fly-in, NK highlighted teal with a slab, pin, labels:
```json
[{"op":"add_geo","id":"map","style":"clean_light","projection":"mercator","center":[100,30],"zoom":1.4,
  "highlight":[{"code":"PRK","fill":"#3F8C86","extrude":18,"glow":30,"label":"NORTH KOREA","from":0.25,"to":0.45}],
  "pins":[{"lon":125.75,"lat":39.03,"kind":"pulse","color":"#E0201B","at":0.6}],
  "dim_others":true,"start":0,"duration":6},
 {"op":"geo_fly","layer":"map","to":"PRK","zoom":7,"start":0.3,"duration":3.2,"ease":"easy_ease"},
 {"op":"set_keyframe","target":"map","prop":"geo_progress","time":0.5,"value":[0]},
 {"op":"set_keyframe","target":"map","prop":"geo_progress","time":4.0,"value":[100]}]
```
Huge 3D country names (2025 reference look): a text layer (Anton / Bebas, `extrude: 30`, is3d) above the
map, or the highlight `label`. Ghost word behind: `map_watermark` (8.2).

### 8.2 Map components and map grammar (V3-A)

- `map {countries: [name | ISO | {code, fill?, label?: text|false, at? (s when named), label_rotate?}],
  focus?, bounds?: [[lat, lon], [lat, lon]] (also flat list or {north, south, east, west}), zoom?, style:
  dark|paper|blue|road|satellite, clouds?: true, fill_opacity? (0.62), stroke_width? (1.6), label_size?
  (0.06), label_opacity?, label_rotate?: "auto" | deg | 0, label_animator?: pop|typewriter|fade_up,
  label_stagger? (0.6), focus_dim? (60), cities?: [{name, lat, lon, at?, side?}], tilt? (+ tilt_at, roll),
  zoom_rotation?}` — `satellite` = dark NASA Blue Marble texture, teal ocean, thin light borders, flat
  fills (red #A83232, magenta #B0309A, blue-violet #5560B8, teal). Note **lat, lon order** here (geo
  layers use lon, lat).
- `map_pin {map?, lat, lon, label, tag_style: "box", side?, label_size?}` — city tag (white box, black
  caps).
- `map_route {map, from, to, label?: "11 MINS", label_at?: 0.5, follow_tangent?: true, line_style?:
  solid|dashed, arrow_head?: true, draw?}`.
- `route_follow {from, to (country or [lat, lon]), map?, style?, avatar?, arrow_head?, line_style?, draw?
  (2.2), vehicle?: cut-out (facing right), orient: true, vehicle_angle, vehicle_size, trail_fade?,
  land_highlight?: {fill, label} | false, from_highlight?, label?, label_at?, follow_tangent?, follow?
  (0.35), fill?, clouds?}` — white arc draws A → B, the map keeps the tip in frame, motion blur on.
- `map_fly {map?, from, to, style?, colors?: [from, to], clouds?}` — pan / zoom from A out to both and in
  to B, highlighting each.
- `needle_pin {map?, country | lat+lon, label, color}` · `avatar_pin {map?, country | lat+lon, media
  (face), label}`.
- `map_tilt {map?, tilt? (38), roll? (-10), at?, duration? (0.6), scale?}` — map pitches back (moves into
  precomp `<map>_tilt`, comp layer `<map>_tilted`; later map ops need `in_comp: "<map>_tilt"`).
- `terrain_label {map?, text ("ANDES"), along: [[lat, lon], …], size? (0.045), spread? (0.8), glyphs?:
  peaks|none, stagger?}` — letter-spaced label along a range / river.
- `map_watermark {map?, code, text?, size? (0.35 h), opacity? (60), rotate?: auto|deg}` — giant ghost
  country word.
- `status_ring {attach | lat+lon | x, y, size? (0.06), color? (#D0202A), dashed?, spin? (4 s), glow?}` ·
  `signal_rings {attach | lat+lon | x, y, color?, count? (3), period? (0.75), flatten? (0.35),
  max_radius? (0.12)}` (radio / signals — use on the NK radio) · `pulse_rings {…}` ("here", epicentre).
- `geo_label {text, at: [x,y] | lat+lon | attach, pointer?: hook|line|none, side?, length?, size? (0.04),
  animator? (typewriter)}` · `path_text {text, path_layer? | points, offset?, size?, spacing?, lift?,
  typing?, cps? (14)}` (e.g. "ESCAPE ROUTE" typed along a dashed line).
- `search_sweep {place, label, vehicle?, ground?, beam_size? (0.12), path?, snow?, duration? (4.5)}` ·
  `sketch_map {items: [{icon: mountain|camp|crash|x|river|dot, x, y, label, arrow?, at?}], compass?,
  directions: [{label, side, at, reveal?}], paper?, duration? (7)}` (parchment ink sketch — good for the
  parents' escape plan).
- Map grammar: reveals 0.1–0.3 s after the keyword (`at`); one new map element every 1–2.5 s; red only
  for rings / marks / danger.
- Old Mohitflix plates: `tool/map_plate.py` / `plates2.py` render Natural Earth 10 m plates with India's
  official boundary when a static plate is needed.

---

## 9. Transitions, mood and character FX

### 9.1 The `transition` op

`transition {from: outgoing layer, to: incoming layer, type, duration? (s), at? (cut time, default =
to.start), sound?: true (matched whoosh / riser / impact with its PEAK on the cut) | false | "<sfx kind>" |
[kinds], snap_to_beat?: true (beat_tolerance 0.25 s, or beats: [s]), params?: {…}}` — one undo step. It
extends / trims the two layers so they overlap around the cut and adds eased keyframes, masks, effects
and helper layers (ids `tr_<to>_*`). Re-running it on the same pair replaces it. `list_transitions {}`
prints the catalog. All 36 types with "best for", default duration, sound and params: **Appendix A.3**.

Mohitflix preference order (from the reference study): **camera travels to the next element (no cut)**
> rack focus / `focus_pull` > `push_through` / `zoom_into_photo` > paper slide > `light_leak_wipe` /
double exposure (blend screen) > `paper_tear` / `shatter` / `ink_bleed` (rare) > `glitch_cut` (chapter
cards only). **Never `dip_to_black` / `cut_to_black` mid-story** (Mohit: no black screens).

Gotchas (see 16): transitions add a **constant `motion_blur 100`** to comp layers — keyframe it to 0
outside the transition window or remove it (it caused black / smeared frames). There is **no `flash`
transition type** — use `flash_cut` or `exposure_in`.

### 9.2 V3 documentary transitions (params)

`powder_burst {direction, kind: snow|dust|sand|ash, color, density 80, linger 0.3}` · `debris_burst {kind:
ice|snow|cloud|glass|dust|leaves, from: center|…|bottom_right, pre_roll 1.2, peak_cover 100, tail 0.5,
tone}` · `frost_shatter {corner}` · `zoom_blur {zoom 2.5, flash, grain, cx, cy}` (evidence →
reenactment) · `eye_reflection {point [x,y] pupil, size, opacity 70, linger 0.8}` · `holes {count 45,
size 10, rim}` · `shatter {tone: glass|ice|gold, lead_in 1.0, shard_color, cx, cy}` · `slice {bands 4,
stagger 30}` · `slant_wipe {direction, angle 10, edge 60}` · `shrink_to_card {size 0.45, bg, tilt -4,
hold 1.5, border}` · `emerge {target | point, from 0.05}` · `zoom_out_of_photo {layer | photo_box |
point+size}` · `slide_film {size 0.55, pink 30}` · `exposure_in {from 3.0, color}` · `punch_in` ·
`cut_to_black {silence: true}` · `ink_bleed {incoming: "duotone_of_outgoing"}`.

### 9.3 Mood and character FX (edit ops)

- `mood_flood {at, duration 0.9, hold 2.5, color "#E0283A", dark "#5A0A10", from: corner|side|center,
  keep: [ids in colour], sfx: braam|false}` — dread / despair (everything turns red mono from a corner).
- `tint_wipe {at, color "#D0101A", amount 70, from, duration 0.6, hold 2}`.
- `grade_swap {to: hope|warm|cold|dread|archive|normal, at, duration 0 (snap) | s, until?}` — **"Lekin
  woh galat hain" → snap to `cold`** with a punch-in and a bass hit.
- `spotlight_subject {keep: [ids], layers? | shot, others: {mono 100, dim 15, blur 0}, tint?, start,
  duration 3, attack 0.25, release 0.5}`.
- `pulse {layer, effect? tint | prop?, param?, from, to, period 1.0, start, duration 3, sync, sfx?:
  heartbeat}`.
- `lightning {at | [s, s+0.15], bolt, x 0.62, color, sfx: thunder}`.
- `montage {media: [ids], start, every 0.35, looks: [threshold, duotone_green, red_paint, magenta, grunge,
  crop], zoom 8, sound}` — one-breath recap.
- `swap_layer {layer, with: layer | media, at, transition: pop|cut|fade|flash, duration 0.2, sfx}` —
  in-place swap (day room → night room, empty frame → portrait).
- `set_dof {keys: [{t, focus}], aperture?}` — rack focus (5.3).
- `speech_bubble` (7.1), `animate_in` presets `punch_in`, `swing_in`, `exposure_in`.
- Effects used by these: `burst, radial_blur, holes, frost, cracks, threshold, red_paint, lightning,
  slices, slant_wipe, slide_mount, puff, burn_edge {progress, cx, cy, color, embers}, page_curl {progress,
  angle, shadow, back}`.

## 10. Sound: SFX, beds, music, beat sync, mix

All SFX are **synthesised on the device** — never ask for sound files for these. Real music / SFX files
(e.g. `Downloads\NK_EP01\music\*.mp3`, `sfx\*.wav`, `sfx_cc0\*.wav`) come in with `import_media` and an
`audio` layer.

- `add_sfx {kind, time? (the sound's PEAK lands here, e.g. on the cut), volume? (0-200, auto-levelled),
  duration? (beds loop to fill it, with fades), id?}`. Kinds:
  - transitions: `whoosh, swoosh_short, swoosh_long, swoosh_reverse` (sucks in, stops on the cut),
    `whoosh_silence` (builds then cuts to dead silence before a reveal), `reverse_cymbal, riser`;
  - impacts: `hit, impact` (slam decaying to silence), `braam, sub_drop`;
  - UI / text: `tick, pop, ui_click, ding, typewriter, glitch`;
  - foley: `shutter` (photo), `paper` (documents / articles), `pin_drop` (peak = landing), `heartbeat`,
    `marker` (handwriting), `radio_crackle`, `thunder`, `powder_whoosh`, `ice_crash`, `puff`;
  - loopable beds: `crowd_bed, wind_bed, room_tone, night_bed, rain_bed, fire_bed, clock_tick`.
- `add_sfx {mood: "rain|night|war|crowd|desert|suspense|office…", time, duration}` — ambience bed.
- `add_sfx {kind: "typewriter", layer: <text layer with animator typewriter>}` — one click per letter.
- `beat_sync {mode: "cuts", music?, tolerance? (0.25), layers?}` — moves every cut onto the nearest beat
  (SFX on cuts follow) · `{mode: "pops", layers?, downbeats?}` — text pops / cards start on beats ·
  `{mode: "drop", music, at, drop?, preroll?, fade_in?}` — re-cues the music so its drop hits at `at`.
  Beats come from the analysed music, else pass `bpm` (+ `offset`) or `beats: [s]`. (Windows: beat
  analysis of non-WAV music needs the ffmpeg PCM source; convert to WAV if analysis fails.)
- `auto_mix {roles?: {layerId: voice|music|sfx|ambience|none}, duck?: true, fades?: true, targets?:
  {voice: -16, music: -28, sfx: -20, ambience: -32}}` — loudness-normalises every audio track, ducks
  music under the voice, fades music / ambience in and out. **Run it last.**
- Volume automation: `set_keyframe {target: <audio layer>, prop: "volume", time, value}`.
- Good habits: whoosh / swoosh on every camera travel and transition, `pin_drop` on map pins, `paper` on
  articles, `shutter` on photo cards, `braam` / `sub_drop` under a big reveal, `whoosh_silence` before a
  shocking line, a mood bed under every scene (NK home: `room_tone` + `night_bed` at night + radio
  murmur), `auto_mix` at the end.

---

## 11. Captions and text animation

- Automatic: `captions_generate` (3.8) — Whisper on the PC, per-word timing, 11 styles: `karaoke,
  word_pop, keyword, boxed, neon, punchy, typewriter, minimal, hinglish, devanagari, decode`. Smart line
  breaks (Hindi particles, numbers, names), key-word emphasis, safe areas (avoid name tags, Shorts UI),
  per-word edit / retime, SRT / VTT import and export in the app.
- Mohitflix uses **very little on-screen text**: no running captions on the long-form documentary unless
  Mohit asks; key words only (names, dates, places, numbers).
- Kinetic lines: `kinetic_text` pattern / text with `typewriter` + `lead_color "#E53935"`.
- Question words (line 25 of the NK cold open style): big white words on dark, `word_pop` or
  `letter_drop`, one word per beat, `pop` SFX.
- Name plates: `name_tag` (yellow bar) on first mention, later a circle badge (`icon_badge` with the face
  media).

---

## 12. Assets: import, library, templates, Google Flow

### 12.1 Import rules

- `import_media {paths}` → media ids. Keep images ≤ 4096 px on the long side (bigger is downsized) and
  scale up with keyframes instead. 2752×1536 (2× a Flow 1376×768) is a good plate size.
- win-60, for every build: read `get_taste` first (what the user held thumbs up or down on), look at the liked stretches, avoid
  what the disliked ones do. Give long calls a short `say` in the user's language: it is shown on screen while they run. A scene in
  `locked_scenes` (get_state) is liked as it is: edits are refused, do not unlock without asking.
- win-60: finished scenes are templates: `list_templates {category:"Mohitflix"}` → `apply_template {id, start, slots}` (photo_1…, text_1…)
  → `fit_scene {layer, duration}` to the length of its line. `save_templates` keeps the marked parts of the open project (names that
  start with REPLACE become fields). Fill every field: placeholder names and texts must not stay in a finished video.
- win-60: `glow_behind`, `edge_light`, `my_look`, `add_source`, `credits_list`, `fit_scene`, `lock_scene` are one-step commands (get_command_spec).
- win-60: judge moves and sound with `preview_video {from, to}` (a small mp4 of a few seconds) besides the contact sheets.
- win-60: "render context" errors: MotionAI saves and starts itself again; wait half a minute (`restart_app` does it by hand). Keep sheets small (jpeg, width 480-640, ≤ 8 frames) in big projects.
- win-60: `flow_pull` takes only new pictures and stops scrolling when it has them; `match` or `limit` make it quicker still, `all:true` takes everything.
- win-59: `fetch_media {url, mode, ...}` brings real footage and photos from archive.org, wikimedia.org, loc.gov, archives.gov,
  nasa.gov, dvidshub.net, pexels.com and pixabay.com into the open project, only the seconds you ask for, with no download or
  save box. Order: `mode:"info"` (length) → `mode:"sheet", from, to, count` (find the shot) → `start, duration, name, source` (cut
  and import; `audio:true` keeps the sound). Public-domain newsreels: archive.org `universal_newsreels`. Check each licence.
- Transparent cut-outs: PNG with alpha. Green-screen images: key with `chroma_key` (or
  `library_clean {green_screen: "true"}` / `library_import_folder {green_screen: "auto"}`).
- Crop / inpaint the small Flow "sparkle" / "AI" mark bottom-right before use (`library_clean
  {remove_mark: true}` or do it before import).
- Tall pages (e.g. 1600×2000 article images) did not render in tests; landscape 1920×1300 works.

### 12.2 The shared asset library

Library ids `lib:<id>` work anywhere a media id does (`add_layer`, `apply_template` slots, Director).
`library_import_folder` (roles from prefixes `char_ prop_ plate_/bg_ fx_ cut_`), `library_search`,
`library_suggest {brief}`, `library_insert`, `library_clean`. Use plates as the back layer, characters /
objects / set pieces (transparent cut-outs) above, overlays on top, then make_3d / rigs.

### 12.3 Google Flow → MotionAI

0. **Fastest: the Flow panel** (win-43, Windows): Google Flow inside MotionAI (WebView2, its own sign-in
   that persists; home screen ✦ button). `flow_panel_open {url?}` opens it (a Flow project url opens that
   project; `show:false` keeps it off screen); `flow_pull {folder, match?, limit?, to_project?}` (win-56: `to_project: true` = keyed, cut to the subject and in the open
   project at once; use the returned media ids in `build_shot`) takes **every finished
   image** of the open project straight into the library in seconds: the signed-in page fetches the
   originals 4 at a time and hands them to the app over WebView2 (no browser download, no ZIP, no
   localhost request), saved to `Documents\MotionAI_Flow\<folder>\` and imported as one kit. Names come
   from Flow titles with a role prefix: a title already starting `char_`/`prop_`/`plate_`/`fx_` keeps it;
   otherwise a green-screen border → `char_` (person words) or `prop_`, a black border → `fx_`, else
   `plate_`. `flow_panel_eval {code}` runs page JavaScript (read titles, rename tiles); `flow_panel_close`
   hides it. Generate in Flow (flow-mcp's `flow_agent_images`, or by hand in the panel), then `flow_pull`.
   First use: the user signs in to Google once in the panel.
   **win-45 trusted input:** Flow ignores script-made clicks, so the panel has a loopback-only DevTools port
   and two tools that send *real* input (no screen control): `flow_generate {prompt, agent?, wait? (s)}` types the
   prompt, sets Agent mode and presses Start — one prompt listing every image ("Make N separate images … 1. …")
   gives a whole batch — then `flow_pull`; `flow_panel_click {label | text | selector}` clicks anything else
   (menus, tiles, collections). Needs one MotionAI restart after updating.
1. **Best for generating: Mohit's flow-mcp** (`C:\Users\1234\flow-mcp`, "Flow Studio"): `flow_agent_images {project,
   scenes: [≤ 50 prompts], aspect_ratio, references?, scene_references?}` hands the whole batch to Flow's
   own Agent mode (parallel, 0 credits, one ZIP back into `~/flow-mcp-out/<project>/`). It must be
   running (Claude Desktop config entry `flow`, or double-click `Flow Studio.cmd`; local API
   `127.0.0.1:8787` with the token in `~/.flow-mcp/token`). Lessons from its notes: green-screen cut-outs
   go **without** reference images (references contaminate backgrounds / props); don't share one long
   style paragraph across scenes (it breaks matching); stills cost 0 credits.
2. **Built-in browser + `tool/flow_helper.js`** (win-30): paste into a signed-in Flow tab;
   `flowSetup({token, folder})`, `flowQueue([{id, prompt}])`, `flowNext()` + a real Enter key press (Flow
   ignores synthetic clicks), `await flowCollect()` → images go straight to `POST
   http://127.0.0.1:7820/api/upload` → `Documents\MotionAI_Flow\<folder>\` (several per prompt kept as
   id_1, id_2 …). Then `list_files` / `import_media`.
3. Manual Flow settings that worked: Image mode, 16:9, Nano Banana 2.1, Thinking High, ×1–×4 (0
   credits). Make the wide plate first, then add it as an **ingredient** and start close-ups with "Same
   room as the reference image." ~30 s between prompts if driving by hand.
4. **Stop on any CAPTCHA / unusual-activity warning** (rule 0.1.9).

Prompting for layered scenes: plates **without people**; people / props as **full-body cut-outs on a flat
chroma-key green background, evenly lit, no shadow on the background, sharp edges**; foreground
elements (door edge, lamp, curtain) on green; photoreal 35–85 mm language; "no text, no logos".

### 12.4 Scene templates

`list_templates` → `apply_template {id, slots, start}`. Families (Appendix A.4 lists them):
- Built-ins: intros (viral_3d_intro, years_ago_tiles, date_title_intro), showcases (glass_montage,
  article_reveal, silhouette_reveal, scanner, icon_flow, year_ruler, day_counter, passenger_tally),
  transitions (flash_hit, light_leak, foreground_wipe, ink_reveal), captions (glow_word,
  word_pop_caption, scramble_title, stat_title), lower thirds (date_stamp), endings (subscribe_end,
  memorial, social_bug), maps (country_focus, map_journey, map_fly), 3D (village_flythrough,
  photo_parallax).
- 3D sets (each builds its own precomp, every slot optional, `look` slot warm | cold | noir | vintage):
  set_photo_pile_title, set_pieces_on_board, set_stage_lineup, set_topics_to_idea,
  set_pinned_portraits, set_room, set_street, set_push_through, set_character_intro, set_article_desk.
- `doc_tr_<type>` — one demo per transition (slots a, b media).
- `pattern_<id>` — one per story pattern (13.2).
- User templates: right-click a layer → Save as template (category "My templates").

---

## 13. Director, story patterns and automatic building

### 13.1 Director

`director_run` (3.8) plans a documentary storyboard from a brief / script and the project media and
builds the whole timeline (chapters hook / context / conflict / turning point / ending, pacing rules,
variety repair, B-roll moves, components, captions, SFX, music duck, frame review). It uses **MotionAI's
own AI connection** (AI tab: ChatGPT sign-in or API key). For Mohitflix premium work, Claude usually
builds by hand with `run_commands` for full control; the Director is good for rough cuts.

### 13.2 Story patterns (Nitish-Rajput grammar)

`suggest_patterns {lines, …}` (read-only) → a plan of beats `{pattern, role, start, end, reveal_at,
slots, transition_in, grade, overlays, sfx, events}` + `resolved` (what each pattern uses on this build) +
`stats` (asl, presenter_share, max_presenter_gap, same_pattern_repeats, max_element_gap). Build with
`run_commands [{"op":"apply_patterns","plan":…,"assets":{presenter: video id, broll: [ids], beats:
{"<i>": {media, places, quote, …}}},"tone":…,"sfx":true,"prefix":…}]`. `list_patterns {category?}` prints
the registry.

Grammar: a shot every ~3.4 s, a new element every 1–2.5 s; reveals 0.1–0.3 s after the keyword;
evidence (article / book / note) is ALWAYS followed by a reenactment; never the same pattern twice in a
row; presenter 25–30 % (Mohitflix cold opens have no presenter: pass `presenter: false`).

Pattern ids by trigger (category: ids):
- **maps:** satellite_country_map (country / city named), route_arrow_follow ("X se Y tak"),
  map_zoom_punch, map_tilt_3d (mountains, rivers, borders), giant_ghost_country, route_duration_label,
  signal_rings (radio calls), status_ring, geo_label, search_sweep, sketch_map (directions / plans),
  map_labels_typed.
- **evidence:** doc_highlight_circle (any source quoted), book_reveal_open, zoom_out_to_source,
  source_tag, grunge_photo_title, note_card (PLAN, RULE), photo_wall, handwrite_card, emblem_badge,
  montage, article_focus, circle_mark, inset_circle (an object mentioned — the radio), quote_hole,
  list_card, stain_doodle.
- **data:** unit_chart, people_grid_tally, stat_figure, comparison_split, gauge_hud, clock_stamp (exact
  time — "raat ka waqt"), stat_behind_silhouettes, ui_toggle, audio_wave_flag (broadcasts), calendar_flip,
  clock_overlay, stat_title.
- **overlay:** icon_sticker, icon_drop, kinetic_text.
- **presenter:** social_cta, presenter_stats, presenter_punch_in, social_bug, presenter.
- **character:** surface_labels (naming a person), speech_bubble_comic, swing_in, swap_layer, rack_focus,
  spotlight_subject, speech_bubble_puff, censor_bar (ALWAYS over AI likenesses of real people).
- **transition:** zoom_blur, debris_burst, slide_film, slice, slant_wipe, shrink_to_card, emerge,
  ink_bleed_duotone, eye_zoom_through, powder_burst, eye_reflection, holes, shatter_ice, push_through,
  foreground_wipe, map_drop, flash_cut, light_leak_wipe.
- **mood:** mood_flood, grade_swap, cut_to_black, lightning, pulse, sun_glare_entry, crash_to_black.
- **shot:** reenactment_shot, crane_down_reveal, push_between_subjects, rack_focus_encounter,
  fog_tracking, human_detail_insert.

---

## 14. Looking at your work

win-58, for the person at the editor: Page Up / Page Down (or the two marker buttons beside play) jump between comp markers
(`add_marker {time, label, color}`; one per act is a good habit), a marker's flag is a button, the bar above the timeline and
the one on the player show the whole video to drag through, coloured by marker.

- **Loop:** build → `batch [run_commands, check_scene, preview_shot]` → read the problems and the
  sheet → fix → look again. Apply `fix_all` only after reading it.
- `preview_shot {from, to, count: 8–12, format: "jpeg"}` for moves; `render_frame {time, width: 1920}`
  for one detail; `editor_screenshot` to confirm what Mohit sees in the editor.
- Watch for: black or empty frames (rule 0.1.8), edges of plates showing, floating cut-outs, text
  outside the safe area, a still frame longer than ~1 s (target ≤ 4 % still time), harsh pops.
- Side-by-side with references: render the key frames, put them next to the reference frames (Mohit's
  `C:\YT\Tools\Ref\All_Videos_No_Narrator` contact sheets) and judge honestly before sending.
- `render_frame` is slow with particles / light rays (~5–10 s per frame): use jpeg and fewer tiles.

## 15. Export

- `export_video {resolution: 1080, file_name: "NK_EP01_test.mp4", folder: "<abs path>", wait: false}` →
  job id; then `export_status {wait_s: 100}` until `done` (gives the output file) or `failed` (reason; also
  `get_logs {level: "error"}`).
- Exports the **main** comp. GPU encoders (NVENC on Mohit's RTX 4060 / QSV / AMF, else x264); 720p–4K;
  high_quality true by default. "Use high-performance GPU" button in the app if NVENC is not used.
- Don't edit, press keys in MotionAI, or minimise the window during an export. Cancel needs confirmation
  in the app (`cancel_job` asks it to stop).
- Deliver: tell Mohit the file path (default `Videos\MotionAI`), or stage it with the device tools and
  send it.

## 16. Known quirks and workarounds (verified in code, win-41)

| # | Quirk | Workaround |
|---|---|---|
| 1 | `add_layer` applies only `position` and `scale` from the transform. **`anchor`, `rotation`, `opacity` and `blend` given at creation are ignored** (also on nulls and shapes) | `set_keyframe` anchor / rotation / opacity at the layer's start time; `update_layer {blend}` |
| 2 | `update_layer` has no transform fields: **scale / position / rotation / opacity there are ignored** | `set_property` (static) or `set_keyframe` |
| 3 | `"parent": ""` → error "Parent "" does not exist" | Omit `parent` when there is none; `update_layer {parent: null}` to un-parent |
| 4 | Images over 4096 px (long side) are downsized on import | Keep plates ≤ 4096 px and scale up with keyframes |
| 5 | The `transition` op adds a **constant `motion_blur` (amount 100, some types 60–70)** to the comp layers it touches; it caused black / smeared frames when layers moved | After `transition`, keyframe that layer's `motion_blur` amount to 0 outside the transition window (or `remove_effect`) |
| 6 | There is no transition type `flash` (error) | `flash_cut`, `exposure_in`, or `animate_in {preset: "flash"}` |
| 7 | `add_shot` frames exteriors well; interiors via `add_shot` / `make_3d + camera_shot` framed badly | Rooms: `room` component (5.7) or the manual parallax rig (5.5) |
| 8 | `update_shot` refuses when the shot comp is used elsewhere | Duplicate / rebuild the shot, or remove the other use first |
| 9 | Tall page images (e.g. 1600×2000) did not render | Use landscape pages (1920×1300) |
| 10 | `blur` on a 3D layer is broken; `scramble` on Devanagari is broken (`check_scene` flags both) | DOF (`set_dof`) for 3D; another animator for Hindi |
| 11 | While the MotionAI window is **minimised**, Windows draws nothing: `render_frame` / export fail, and `new_project` / `open_project` time out with "The editor did not open" (the project is still created / saved) | Ask Mohit to restore the window, then `open_project {id}` |
| 12 | Commands without `start` / `time` used to use the playhead (V1); V2-B defaults `start` to 0 | Always pass explicit times |
| 13 | `blend` together with a track matte on one layer is not supported | Put the matte on a precomp, or drop the blend |
| 14 | `render_frame` with particles / light rays is slow (5–10 s) | jpeg, fewer frames, `preview_shot` |
| 15 | Browser-pane sessions lose `window.*` helpers on reload; another tab can become active | Re-install helpers; always pass `tabId` |
| 16 | Beat analysis of mp3 / m4a on Windows may be unavailable (PCM source) | Provide WAV music, or pass `bpm` / `beats` to `beat_sync` |
| 17 | Some features may read `project.main` instead of the open precomp | Prefer `in_comp` and check results with `preview_shot {comp}` |

If you hit a new quirk, add it here (section 20) with the verified workaround.

---

## 17. Recipes (full worked examples, Mohitflix style)

All times are examples; align them to the voice-over. Ids are yours to choose. Run each block as one
`run_commands` call, then `batch [check_scene, preview_shot]`.

### 17.1 New project + global look

```json
[{"op":"set_comp","duration":30,"background":"#0B0B0D","motion_blur":true},
 {"op":"add_layer","type":"solid","id":"look","adjustment":true,"color":"#00000000","start":0,"duration":30},
 {"op":"apply_style","style":"doc_teal_orange","layers":["look"]},
 {"op":"add_effect","layer":"look","effect":"grain","params":{"amount":18,"size":2}},
 {"op":"add_effect","layer":"look","effect":"vignette","params":{"amount":45,"size":65}}]
```
(`new_project {name:"NK EP01 test", format:"youtube", fps:30}` first; `import_media` the images.) Keep
the adjustment layer at the top (`reorder_layer {layer:"look", index:0}` after adding other layers).

### 17.2 Layered room with real parallax (manual rig)

Add layers back to front (each `add_layer` goes on top). Media: `m_bg` (room plate with furniture removed / back wall), `m_mid` (table + chairs cut-out),
`m_fg` (door-edge cut-out). Push toward P = (960, 520) over 0–7 s, drift D = −70.

```json
[{"op":"add_layer","type":"null","id":"rgB","start":0,"duration":7,"position":[960,540]},
 {"op":"add_layer","type":"null","id":"rgF","start":0,"duration":7,"position":[960,540]},
 {"op":"add_layer","type":"image","id":"bg","media":"m_bg","start":0,"duration":7,"parent":"rgB","position":[0,0],"scale":[126,126,100]},
 {"op":"add_layer","type":"image","id":"mid","media":"m_mid","start":0,"duration":7,"fit":"cover"},
 {"op":"add_layer","type":"image","id":"fg","media":"m_fg","start":0,"duration":7,"parent":"rgF","position":[-760,0]},
 {"op":"set_keyframe","target":"rgB","prop":"scale","time":0,"value":[100,100,100],"ease":"easy_ease"},
 {"op":"set_keyframe","target":"rgB","prop":"scale","time":7,"value":[103.3,103.3,100]},
 {"op":"set_keyframe","target":"rgB","prop":"position","time":0,"value":[960,540,0],"ease":"easy_ease"},
 {"op":"set_keyframe","target":"rgB","prop":"position","time":7,"value":[921,541,0]},
 {"op":"set_keyframe","target":"mid","prop":"scale","time":0,"value":[100,100,100],"ease":"easy_ease"},
 {"op":"set_keyframe","target":"mid","prop":"scale","time":7,"value":[106,106,100]},
 {"op":"set_keyframe","target":"rgF","prop":"scale","time":0,"value":[100,100,100],"ease":"easy_ease"},
 {"op":"set_keyframe","target":"rgF","prop":"scale","time":7,"value":[108.4,108.4,100]},
 {"op":"set_keyframe","target":"rgF","prop":"position","time":0,"value":[960,540,0],"ease":"easy_ease"},
 {"op":"set_keyframe","target":"rgF","prop":"position","time":7,"value":[862,542,0]},
 {"op":"add_effect","layer":"fg","effect":"blur","params":{"amount":14}}]
```
(rig scale s_k = 1 + (s − 1)·k with s = 1.06, k = 0.55 back / 1.4 front; position = C − (P − C)·(s_k − 1) +
D·k. Layers parented to a null use the parent's space: give them an explicit `position` ([0,0] = on the null),
because the default position is the comp centre.) Add dust: a transparent full-frame solid with `particles {kind:"dust", amount:30, speed:0.4}` and
`light_rays {angle:-35, amount:35, color:"#FFD9A0"}` from the window side.

### 17.3 Item light sweep + small label on the spoken word

Media `m_table_cut` (table cut-out, same framing as the plate). Word "table" at 9.4 s.

```json
[{"op":"add_layer","type":"image","id":"tbl_matte","media":"m_table_cut","start":9.2,"duration":1.6,"fit":"cover"},
 {"op":"add_layer","type":"shape","id":"sweep","kind":"rect","width":260,"height":1400,"fill":"#FFF1CF","start":9.2,"duration":1.6,"position":[300,540]},
 {"op":"set_keyframe","target":"sweep","prop":"rotation","time":9.2,"value":[0,0,18]},
 {"op":"set_keyframe","target":"sweep","prop":"opacity","time":9.2,"value":[55]},
 {"op":"set_keyframe","target":"sweep","prop":"position","time":9.25,"value":[700,540,0],"ease":"ease_in"},
 {"op":"set_keyframe","target":"sweep","prop":"position","time":10.2,"value":[1300,540,0]},
 {"op":"add_effect","layer":"sweep","effect":"blur","params":{"amount":40}},
 {"op":"update_layer","layer":"sweep","matte":{"layer":"tbl_matte","mode":"alpha"}},
 {"op":"add_layer","type":"text","id":"lbl_table","text":"table","font":"Inter","font_size":34,"font_weight":600,"text_color":"#F4EEE2","shadow":true,"start":9.45,"duration":1.8,"position":[980,700],"animator":"fade_up","anim_duration":0.3},
 {"op":"add_layer","type":"shape","id":"lbl_line","kind":"line","points":[[940,712],[880,760]],"stroke":"#F4EEE2","stroke_width":2,"start":9.45,"duration":1.8},
 {"op":"set_keyframe","target":"lbl_line","prop":"trim","time":9.45,"value":[0,0],"ease":"ease_out"},
 {"op":"set_keyframe","target":"lbl_line","prop":"trim","time":9.75,"value":[0,100]},
 {"op":"animate_out","layer":"lbl_table","preset":"fade","duration":0.3},
 {"op":"add_sfx","kind":"tick","time":9.45,"volume":60}]
```

### 17.4 Rack focus from the room to the wall frames (2D)

```json
[{"op":"add_effect","layer":"mid","effect":"blur","params":{"amount":0}},
 {"op":"set_effect_param","layer":"mid","effect":"blur","param":"amount","value":0,"time":13.4},
 {"op":"set_effect_param","layer":"mid","effect":"blur","param":"amount","value":16,"time":14.4},
 {"op":"add_effect","layer":"bg","effect":"blur","params":{"amount":6}},
 {"op":"set_effect_param","layer":"bg","effect":"blur","param":"amount","value":6,"time":13.4},
 {"op":"set_effect_param","layer":"bg","effect":"blur","param":"amount","value":0,"time":14.4},
 {"op":"add_sfx","kind":"reverse_cymbal","time":14.4,"volume":50}]
```
Then travel up to the frames: keyframe `rgB` / `rgF` position y + scale (tilt-up feel), and hand over to
the close-up plate with a 0.8 s cross-dissolve (opacity) while both keep moving — never a hard cut.

### 17.5 Portraits appear in the frames + name plates

Media `m_wall` (close-up of the empty frames), `m_wall_portraits` (the same plate with the portraits
composited, lit and under glass). Swap in place, then name tags on the words.

```json
[{"op":"add_layer","type":"image","id":"wall","media":"m_wall","start":19,"duration":7,"fit":"cover"},
 {"op":"add_layer","type":"image","id":"wallp","media":"m_wall_portraits","start":21.2,"duration":4.8,"fit":"cover"},
 {"op":"set_keyframe","target":"wallp","prop":"opacity","time":21.2,"value":[0],"ease":"easy_ease"},
 {"op":"set_keyframe","target":"wallp","prop":"opacity","time":22.0,"value":[100]},
 {"op":"for_layers","layers":["wall","wallp"],"commands":[
   {"op":"set_keyframe","target":"$layer","prop":"scale","time":19,"value":[100,100,100],"ease":"easy_ease"},
   {"op":"set_keyframe","target":"$layer","prop":"scale","time":26,"value":[109,109,100]}]},
 {"op":"add_component","type":"name_tag","id":"nt1","name":"KIM IL SUNG","role":"1912 – 1994","x":0.30,"y":0.80,"start":22.6,"duration":3.0},
 {"op":"add_component","type":"name_tag","id":"nt2","name":"KIM JONG IL","role":"1941 – 2011","x":0.70,"y":0.80,"start":24.0,"duration":2.0},
 {"op":"add_sfx","kind":"shutter","time":22.0,"volume":50}]
```

### 17.6 Our own article card over the moving scene, phrase highlighted as spoken

Media `m_card` (our neutral card image: cream crumpled paper, red date pill, serif headline, body,
source line, our own wordmark — **no real logos**). The phrase box in comp pixels after placement:
x 360–1180, y 610–650 (measure it from the card image and the layer scale).

```json
[{"op":"add_layer","type":"solid","id":"blurbg","adjustment":true,"color":"#00000000","start":25.5,"duration":4.5},
 {"op":"add_effect","layer":"blurbg","effect":"blur","params":{"amount":0}},
 {"op":"set_effect_param","layer":"blurbg","effect":"blur","param":"amount","value":0,"time":25.5},
 {"op":"set_effect_param","layer":"blurbg","effect":"blur","param":"amount","value":12,"time":26.0},
 {"op":"add_layer","type":"image","id":"card","media":"m_card","start":25.5,"duration":4.5,"position":[960,1500],"scale":[72,72,100]},
 {"op":"set_keyframe","target":"card","prop":"position","time":25.5,"value":[960,1500,0],"ease":"ease_out"},
 {"op":"set_keyframe","target":"card","prop":"position","time":26.0,"value":[960,560,0],"ease":"easy_ease"},
 {"op":"set_keyframe","target":"card","prop":"position","time":30.0,"value":[960,540,0]},
 {"op":"set_keyframe","target":"card","prop":"rotation","time":25.5,"value":[0,0,-4],"ease":"ease_out"},
 {"op":"set_keyframe","target":"card","prop":"rotation","time":26.0,"value":[0,0,-1.5]},
 {"op":"set_keyframe","target":"card","prop":"scale","time":26.0,"value":[72,72,100],"ease":"easy_ease"},
 {"op":"set_keyframe","target":"card","prop":"scale","time":30.0,"value":[77,77,100]},
 {"op":"add_layer","type":"shape","id":"hl","kind":"rect","width":820,"height":40,"fill":"#F5DE28","start":27.6,"duration":2.4,"position":[360,630],"parent":"card"},
 {"op":"set_keyframe","target":"hl","prop":"anchor","time":27.6,"value":[0,20,0]},
 {"op":"set_keyframe","target":"hl","prop":"opacity","time":27.6,"value":[70]},
 {"op":"set_keyframe","target":"hl","prop":"scale","time":27.6,"value":[0,100,100],"ease":"ease_out"},
 {"op":"set_keyframe","target":"hl","prop":"scale","time":28.3,"value":[100,100,100]},
 {"op":"update_layer","layer":"hl","blend":"multiply"},
 {"op":"add_sfx","kind":"paper","time":25.6},
 {"op":"add_sfx","kind":"marker","time":27.7,"volume":70}]
```
Notes: a child's position is in the parent's pixel space — convert the phrase box from card-image pixels, and check the bar with `render_frame` (shape anchor conventions can differ from image layers).
Simpler alternative: the `article` component with `media: m_card`, `fullbleed: false`, `backdrop:
"none"`, `blend: "multiply"`, marks `[{phrase:"…", style:"highlight", at: 27.6}, {phrase:"mandatory",
style:"pen_circle", at: 28.6}]`, `enter: "slide_up_over"`, `drift: 5` — it finds the phrase boxes itself.
Then a `source_tag` and, right after, a **reenactment** shot of the fact.

### 17.7 Radio close-up: slow zoom, broadcast waves, murmur

```json
[{"op":"add_layer","type":"image","id":"radio","media":"m_radio","start":30,"duration":6},
 {"op":"set_keyframe","target":"radio","prop":"anchor","time":30,"value":[1376,768,0]},
 {"op":"set_keyframe","target":"radio","prop":"scale","time":30,"value":[71,71,100],"ease":"easy_ease"},
 {"op":"set_keyframe","target":"radio","prop":"scale","time":36,"value":[83,83,100]},
 {"op":"add_component","type":"signal_rings","id":"rw","x":0.52,"y":0.42,"color":"#F2C14E","count":3,"period":0.9,"start":30.6,"duration":5.4},
 {"op":"add_layer","type":"audio","id":"static","media":"m_radio_static","start":30,"duration":6},
 {"op":"set_keyframe","target":"static","prop":"volume","time":30,"value":[0]},
 {"op":"set_keyframe","target":"static","prop":"volume","time":31,"value":[35]},
 {"op":"add_sfx","kind":"room_tone","time":30,"duration":6}]
```
(Anchor = image centre in layer pixels for a 2752×1536 plate; 71 % = 1954×1091, so it covers the 1920×1080 frame.
Or use `audio_wave` for a broadcast card.)

### 17.8 Map fly-in that becomes the building (no cut)

1. `add_geo` night_lights (dark north) 0–1.8 s → cross-dissolve into a `clean_light` geo layer with the
   same centre / zoom 1.6–2.4 s; NK highlight teal + extrude + huge 3D "NORTH KOREA" text 2.0 s; pin at
   3.2 s (`pin_drop`); `geo_fly` to the pin, zoom 9, 2.8–5.0 s.
2. From 4.2 s the exterior plate fades in **scaled down at the pin position** and scales up to fill the
   frame by 5.2 s while the map keeps zooming (matched motion = no cut); whoosh peak at 4.9 s.
3. Push into the lit window (anchor = window point, scale 100 → 260 over 5.2–7.0 s), cross-dissolve to the
   room as the window fills the frame, with a short `flash` effect (amount 0 → 30 → 0) on the room layer.

### 17.9 Time passes: same set, relit ("Raat ka waqt hai")

```json
[{"op":"swap_layer","layer":"room_day","with":"m_room_night","at":46.0,"transition":"fade","duration":1.2},
 {"op":"add_component","type":"clock_stamp","id":"cs","lines":["22:47"],"x":0.07,"y":0.86,"start":46.3,"duration":3.5},
 {"op":"add_sfx","kind":"night_bed","time":46,"duration":20},
 {"op":"add_sfx","kind":"clock_tick","time":46.3,"duration":3}]
```

### 17.10 "Ek taraf … doosri taraf" split + crack

`add_component {type: "split_screen", orientation: "diagonal", angle: 10, a: {media: m_parents_warm,
label: "PARENTS"}, b: {media: m_loyalty_cold, label: "LOYALTY"}, divider: {color: "#FFE000", width: 6},
start, duration}` + `grade_swap {to: "cold", at}` on the b side's layer, or two plates with masks and a
shape crack line drawn with trim.

### 17.11 Negation: "Na police … na padosi" (option appears, red strike)

Officer cut-out + label "POLICE" pops (pop SFX), then a red line shape across it with `trim` 0 → 100 in
0.2 s (`hit` SFX), dim the cut-out to 40 %; same for the neighbour; then the reveal of the boy.

### 17.12 Twist: "Lekin woh galat hain"

`camera_move {preset: "punch_in", point: [960, 500], amount: 1.25, duration: 0.35, blur: true, sound:
"whoosh"}` + `grade_swap {to: "cold", at, duration: 0}` + `add_sfx {kind: "sub_drop", time}`.

### 17.14 NR scene builders (win-46)

One command each, expanding into normal editable layers (see the command spec "NR SCENE BUILDERS"):
`light_pool`, `page_drop`, `page_turn`, `highlight_box` (marker | underline | glow_frame | censor), `frame_on`,
`wall_project`, `glow_crack`, `screen_popout`, `object_wipe`, `report_page`, `nr_name_tag`, `mood_look`,
`atmosphere_pack`, `map_flows`.

Dossier recipe (Squid Game x NK, L13–L15): 3D camera on; desk plate (z 1300); `report_page` per report with the
spoken phrases in `highlights` (frame: true flies the camera to the phrase so it can be read); `page_drop` each
page; `highlight_box` style glow_frame on a printed photo (never paste a second copy); `page_turn` to the next
page; censor style on names; `light_pool` lamp with flicker on the scary word. Hall: `wall_project`
"UNAUTHORIZED", `glow_crack` on "threat", then `screen_popout` / `object_wipe` into the next scene.
Editor: F = full-screen preview, Esc / U = back to the parent comp; Export 360p = quick preview render.

### 17.13 Series title / chapter card

Word-mask title "THE STORY OF NORTH KOREA" (Anton, extrude, `random_pop` or `letter_drop`), light leaks
(`light_leak_wipe` / `light_leak` effect), 10 small episode tiles; then "EP 01 · LIFE INSIDE NORTH KOREA"
on black with a red brush stroke, glitch, and a rack focus out (`set_dof` keys or blur 0 → 20) into the
next scene — the one place a dark card is fine, still with motion.

---

## 18. Quality checklist (the reference style)

From the study of 34 reference videos (785 narrator-free clips):

- **Something always moves.** Only 3.9 % of time is still (0 % in 2025 videos): target ≤ 4 %. Few hard
  cuts; shots often 15–50 s with the camera travelling element to element. A **new detail every 1.5–3 s**.
- **2025 style:** photoreal AI recreations of story moments + paper evidence laid over the moving scene
  (article cards, source notes, name tags, CCTV time stamps); light-grey relief maps with saturated country
  fills and HUGE 3D country names.
- **Article card:** cream crumpled paper; left text block ~55 % width: red date pill → bold serif headline
  → 3–6 body lines → wordmark bottom-left; yellow highlighter wipes the exact phrase as it is spoken; red
  pen circle on one word; B&W cut-out of the subject bleeding off the bottom-right; slow push 3–6 s.
- **Narration → visual:** imagine → slow push into an AI POV scene; place → map fly-in then the location
  + red location pill; date → timeline ruler pill or giant year; sourced fact → article card highlighting
  the spoken phrase; new person → cut-out + name plate (later a circle badge); listed items → each item lit
  / labelled on its word; number → big counter; contrast → split + crack; rule / law → document + stamp;
  negation → option appears then red strike; twist → snap push-in + bass hit + colder grade; question →
  big white words on dark; time passes → relight the same set + time stamp.
- **Look:** warm amber / teal-orange grade, film grain, soft vignette, shallow DOF, dust in light beams,
  subtle lens breathing; maps clean and bright.
- **Layers, not flat cut-outs:** every scene has bg / mid / fg with different motion; cut-outs get
  `match_colour`, contact shadows, light wrap; foreground objects pass the lens.
- **Sound:** music bed + room tone always; a whoosh on every travel; paper / marker / tick foley on cards
  and labels; braam / sub drop on reveals; `auto_mix` last.
- **Never:** black screens mid-story, hard cuts to black, long text blocks, real logos, reused creator
  footage, maps of India without the official boundary.
- Before sending: `check_scene` clean, `preview_shot` of every shot, frames side by side with the
  references, honest verdict.

---

## 19. Troubleshooting

| Problem | What to do |
|---|---|
| A command batch fails | The error names the command index + op; nothing changed. Fix that command and resend the whole batch |
| "Unknown effect param" | Check Appendix A.1 / `list_effects` for that effect's own params |
| Layer invisible | `get_layer`: start / duration, opacity keyframes, parent off-screen, matte hiding it, layer order (`layers[0]` is top), `visible` |
| Black frame / gap | `check_scene` (black gaps, layers ending early); transition motion blur (quirk 5) |
| Plate edges show during a move | Scale the plate up (≥ 120 % on the back rig), or `check_scene` 3D edge fix |
| Cut-out floats | contact_shadow, ground position, `check_scene` floating fix |
| Export fails | `export_status` error + `get_logs {level:"error"}`; GPU button; window not minimised; disk space |
| Edits refused "blocked" | An export / Director job is running: `job_status`, wait or `cancel_job` |
| App unresponsive / RAM high | `get_state` perf; MemoryGuard trims above 2 GB; save, close and reopen the project |
| Fonts wrong | Use a bundled family name exactly (4.9) |

---

## 20. Keeping this manual up to date

- Source: `docs/MOTIONAI_MANUAL.md` in the repo. The app embeds it as `lib/remote/manual_text.dart`
  (generated: `python tool/gen_manual.py`), served by `get_manual` and `motionai://manual`. A test
  (`test/manual_test.dart`) fails when the two differ or when a tool in `kMcpTools` is not mentioned
  here — so a new tool can't ship undocumented.
- When you add an op / component / effect: update `lib/ai/command_spec.dart` (authoritative for the app's
  AI and `get_command_spec`), this manual, regenerate `manual_text.dart`, run the tests, bump
  `kMcpServerVersion` when tools change.
- New quirk found while working → add it to section 16 with the verified workaround.
- Appendix A is generated from the Dart catalogues (`python tool/gen_manual.py --catalog`).


---


<!-- v4 >>> -->
## 21. v4 features (Dec 2026)

Added by the v4 build (branch `feat/v4-100x`). Each section is the reference for its ops / components / effects;
the live catalogues (`list_effects`, `list_components`, `list_transitions`) and `get_command_spec` stay authoritative.

### 21.1 Maps 2: flag fills, map charts, map text, flowing routes, front lines, new styles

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
- **Waving cloth (win-52):** flag fills are real waving cloth: woven fabric with folds that travel across the
  country, light on one side of each fold and shade on the other. `Soviet Union` (`USSR`) is in the flags too.
  The same cloth is the effect `flag_wave` (Waving Flag) for ANY picture, solid or text layer: `wave` 0-100,
  `folds` 0.5-10, `speed`, `light` 0-100, `hold` free | pole on the left.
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

### 21.2 Animation core: modifiers (wiggle, loop, time, link), ease presets, markers, speed ramps


Everything here is an edit command (`run_commands`), atomic and one undo step. Times are composition
seconds. `target` is a layer id or `"camera"`; add `"effect": "<id>"` or `"mask": "<id>"` to address their
params. Projects saved before this batch load unchanged; a project that uses none of these features saves
byte-for-byte as before.

#### 1. Property modifiers ("expressions" without a script engine)

A modifier sits on one property and changes its value every frame. A property holds at most one modifier of
each type; they always run in this order: **time → loop → keyframes → link → wiggle**. Preview and export
give the same result (the noise is a hash of time and seed, no random generator).

##### set_modifier {target, prop, type, ...}

| type | fields | what it does |
|---|---|---|
| `wiggle` | `freq?` 1 (changes per second, 0–60), `amp?` 10 or `[x, y, z]` (property units), `seed?` 0, `octaves?` 1–6 | Smooth random drift added to the value, about ±amp. `"prop": "position.y"` wiggles one axis. |
| `loop` | `mode?` `cycle` \| `pingpong` \| `offset` \| `continue`, `direction?` `out` \| `in` \| `both` | Repeats the property's own keyframes after the last one (`out`), before the first (`in`) or both. `cycle` repeats, `pingpong` goes back and forth, `offset` repeats and each pass carries on from the last value (a wheel that keeps turning), `continue` keeps the speed the property has at its last key. Needs 2+ keyframes. |
| `time` | `rate?` 1, `delay?` 0 | Re-times the property's keyframes from its first key: 0.5 = half speed, 2 = double, negative = reversed; `delay` starts them later. |
| `link` | `layer` (the SOURCE layer id or `"camera"`), `source_prop?` (default: the same prop; `"position.x"` picks one component), `scale?` 1, `offset?` 0 or `[x, y, z]`, `delay?` 0, `add?` false | The property follows another layer's property live: `source × scale + offset`, `delay` seconds behind. `add: true` adds that to the property's own value instead of replacing it. Also accepted nested: `"link": {layer, prop, scale, offset, delay, add}`. |

Calling `set_modifier` again with the same type replaces it; fields you leave out of a `wiggle`, `loop` or
`time` keep their current value.

For a `link`, `target` is the follower and `layer` is the source, so `layer` cannot be used as an alias of
`target` in that one case. Sources are transform properties of a layer or camera properties in the same
composition. A link to itself or a loop of links (A → B → A) is rejected. If the source layer is later
removed the follower simply shows its own value again.

WHEN to use
- `wiggle`: handheld life on a camera (`pan`, amp 4–8, freq 0.5), cards that float instead of sitting dead
  still (position amp 3–6, rotation amp 0.3–0.8), a lamp that flickers (opacity amp 4, freq 6). Give each
  layer its own `seed`. Keep amplitudes small: it should feel photographed, not animated.
- `loop`: spinning reels and wheels (`offset`), radar pulses and breathing glows (`cycle` / `pingpong`), a slow
  push that must never stop before the cut (`continue`): no dead holds.
- `link` with `delay` 0.06–0.15: shadows, labels and glows that trail a hero element (follow-through);
  `scale: -1` for counter-moves and mirrored pairs.

```json
[
  {"op": "set_modifier", "target": "camera", "prop": "pan", "type": "wiggle", "freq": 0.5, "amp": 6, "seed": 2},
  {"op": "set_modifier", "target": "reel", "prop": "rotation", "type": "loop", "mode": "offset"},
  {"op": "set_modifier", "target": "card_shadow", "prop": "position", "type": "link",
   "layer": "card", "offset": [18, 26, 0], "delay": 0.08}
]
```

##### clear_modifier {target, prop?, type?}

Removes modifiers. No `prop` = every property of the target (a layer's effects and masks included); no
`type` = every type.

```json
{"op": "clear_modifier", "target": "card_shadow", "prop": "position", "type": "link"}
```

Notes
- `clear_keyframes` and `set_keyframe` on one component (`position.x`) work on the keyframed value; a wiggle
  or link is never baked into keys.
- Ops that bake motion from other layers (for example `geo_attach`) read the modified value at the time
  they run.
- The graph editor (one keyframe's bezier) is unchanged; modifiers have no UI yet (the UI batch owns the panels).

#### 2. Ease presets

Any `ease` field (`set_keyframe`, `set_ease`, `camera_move`, `camera_shot`, `geo_fly`, …) takes these names
besides `linear`, `hold`, `ease_in`, `ease_out`, `easy_ease`, `bounce`, `elastic`, `back`. They are stored as
a plain cubic bezier, so older builds open the project.

| group | names |
|---|---|
| settle softly | `smooth_out`, `smooth_in`, `smooth_in_out`, `sine_in_out`, `quart_out`, `circ_out` |
| fast, decisive | `expo_out`, `expo_in`, `expo_in_out`, `snap`, `whip` |
| overshoot / anticipation | `overshoot_soft`, `overshoot`, `back_out_soft`, `anticipate`, `anticipate_overshoot` |
| long drifts | `drift`, `decelerate`, `accelerate` |

`list_ease_presets {}` returns `{name: [x1, y1, x2, y2]}` in the log.

WHEN: `smooth_out` for entrances, `expo_in_out` for camera moves between two places, `drift` for long slow
pushes, `snap` for a hard emphasis, `overshoot_soft` / `back_out_soft` only on small cards and numbers
(never on a full-frame photo: it reads as cartoon).

##### apply_ease {layers | target, prop?, preset, from?, to?, include_hold?}

Restyles keyframes that already exist. `layers`: a list of ids or `"all"`; or `target`: one layer id or
`"camera"` (with `effect` / `mask` for their params). `prop` limits it to one property, `from` / `to` to a
time range. `preset` is any ease name or `{"type": "bezier", "x1", "y1", "x2", "y2"}` (`ease` is accepted as
the field name too). Hold keyframes stay holds unless `include_hold: true`. Fails when nothing matched.

```json
{"op": "apply_ease", "layers": ["card1", "card2", "title"], "preset": "smooth_out", "from": 2, "to": 6}
```

##### stagger_keys {layers, offset, prop?, reverse?}

Shifts the keyframes of each layer by `index × offset` seconds in the order given (`reverse: true` = last
layer first). Layer in / out points do not move. `prop` limits it to one property. WHEN several layers
animate at the same instant: 0.04–0.12 s between them gives overlapping motion.

```json
{"op": "stagger_keys", "layers": ["photo_a", "photo_b", "photo_c"], "offset": 0.08}
```

#### 3. Markers

Stored on the composition as `markers` in the project JSON: `[{"t": seconds, "label", "color", "layer"}]`
(`layer` only on layer markers; `label` / `color` omitted when default). In code: `Composition.markers`, a
`List<Marker>` with `time`, `label`, `color` (ARGB), `layerId` (`lib/core/model/marker.dart`), kept sorted
by time. Marker times are composition seconds for both kinds.

- `add_marker {time?, label?, layer?, color?}`: `time` defaults to the playhead. `layer` makes it a layer
  marker. Adding at the time of an existing marker of the same kind updates it.
- `remove_marker {time? | label? | all: true, layer?}`: a bare `time` means the comp marker; give `layer`
  for a layer marker.
- `list_markers {layer?}`: JSON list in the log: `[{"time", "label", "color": "#RRGGBB", "layer"?}]`.
- `snap_to_markers {layers | "all", tolerance?: 0.25, mode?: start | end | keys, markers?: comp | all}`:
  `start` moves each layer so its in-point lands on the nearest marker (keyframes and the layer's own markers
  travel with it), `end` does the same for the out-point, `keys` moves each keyframe on its own. Nothing
  moves when no marker is within `tolerance` seconds. By default only comp markers are snap targets.

WHEN: mark the beats of the voice-over once (`add_marker` per line or keyword), then build freely and
`snap_to_markers` at the end so entrances hit the words.

```json
[
  {"op": "add_marker", "time": 3.4, "label": "1971", "color": "#E53935"},
  {"op": "add_marker", "time": 6.1, "label": "border"},
  {"op": "snap_to_markers", "layers": ["date_card", "map"], "tolerance": 0.3}
]
```

Limits: a layer marker does not follow its layer when the layer is moved by other ops (`update_layer start`,
`shift_time`, …); only `snap_to_markers` carries it along. Markers of a removed layer are dropped the next
time any marker op runs.

#### 4. Speed ramps (time remap)

##### speed_ramp {layer, points: [{t, speed}], ease?, steps?, mute?}

For video and comp layers. `points` give the playback speed at composition times; before the first point
the first speed applies, after the last point the last speed, and between two points the speed moves from
one to the other with `ease` (default `easy_ease`). Speeds are 0.05–16 (no freeze frame).

How it works: the existing model is one constant `speed` per layer, used by the preview player, the export
frame reader and the audio export. Instead of changing those, a ramp cuts the layer into short pieces, each
with its own `speed` and a `source_in` that carries on exactly where the piece before stopped. `steps`
(default 6, 1–24) is the number of pieces per change of speed; pieces are at least one frame long. The first
piece keeps the layer id, the others are `<layer>_r1`, `<layer>_r2`, … just above it. The length on the
timeline stays the same; the amount of source used changes (the log warns when the source is too short).

- Run it again on the same layer to re-shape the ramp (the old pieces are merged first).
- `speed_ramp {layer, clear: true, speed?: 1}` merges the pieces back into one layer.
- `mute: true` silences the pieces (audio pitch follows speed, as with `update_layer speed`).

WHEN: a hit, a fall, a door opening inside footage: 1 → 0.3 over about 0.4 s, hold, back to 1. On a shot
(comp layer) for a slow push that speeds up into the cut.

```json
{"op": "speed_ramp", "layer": "clip1", "ease": "smooth_in_out", "points": [
  {"t": 2.0, "speed": 1}, {"t": 2.4, "speed": 0.3}, {"t": 3.6, "speed": 0.3}, {"t": 4.0, "speed": 1.5}
]}
```

Limits
- It is a stepped ramp, not a continuous time-remap curve. With 6+ steps per change the steps are not
  visible in picture; in audio the pitch changes in steps (use `mute` and lay sound separately).
- Effects, masks and keyframes are copied to every piece, so style the layer BEFORE the ramp (or use
  `for_layers`). A track matte or parent that points at the layer keeps pointing at the first piece only.
- Do not ramp a layer that a `transition` already uses, and re-run the ramp after `update_shot` / `sequence`
  rebuild a shot layer.

### 21.3 Text: range animators, neon / glass / outline-fill / cursor animators, ring_text, Indian number formats


Suggested place: a new section in the text chapter, plus rows in A.2 (component `ring_text` | Ring Text (logo ring)).

#### Range animators — `text_animator`

`text_animator {layer, id?, by?: char|word|line (char), props: {opacity?, offset?: [x, y], scale?, rotation?, blur?,
tracking?, color?}, start? (s after the layer start, 0), duration? (s per unit: 0.5; loop 1.2), stagger? (0.04 char /
0.12 word / 0.25 line), order?: forward|reverse|center|random, ease? (ease_out; out: ease_in), mode?: in|out|loop,
seed?, replace?: true}`

- The After Effects "text animator" on one text layer: every letter / word / line gets the same move, one after
  another, `stagger` seconds apart in `order`.
- `props` is the state the units come **from** (`in`), go **to** (`out`) or swing to and back (`loop`, one cycle =
  `duration`). `opacity` 0–100 (100 = unchanged), `offset` px, `scale` % (100 = unchanged), `rotation` degrees,
  `blur` px, `tracking` px between letters (letters spread out from the middle of the text), `color` tint.
- `out` without `start` ends together with the layer. `center` plays from the middle outwards; `random` uses a
  stable shuffle (`seed`).
- Letters are whole clusters: Hindi / Devanagari conjuncts and matras (स्था, क्ष, श्री) never split. Lines are the
  laid-out lines (wraps included). A word / line animator turns and scales its letters around the middle of the
  word / line.
- Up to 8 per layer; they add up (one `in` + one `out` + one `loop` is normal). The same `id` replaces.
- `remove_text_animator {layer, id?}` removes one, or all without `id`. `add_layer` / `update_layer` take
  `text_animators: [{by, props, …}, …]` (replaces the list) or `"none"`.
- Range animators show on layers whose `animator` is `none` (or a plain one), without marks or extrude. Once the
  last unit has settled, the layer is drawn exactly like plain text.

WHEN to use: a title that needs a hand-made entrance or exit (words rising out of a blur, letters tracking in from
wide, a line opening from the centre), or a slow breathing loop on one keyword. Overlap the in-move with the
camera move; never leave a hard hold.

```json
{"op": "text_animator", "layer": "title", "by": "word", "props": {"opacity": 0, "offset": [0, 40], "blur": 14},
 "duration": 0.6, "stagger": 0.1, "order": "forward", "ease": "ease_out", "mode": "in"}
```

#### Named text animators (`animator` + `anim_duration`)

| animator | what it does | WHEN |
|---|---|---|
| `outline_fill` | hollow outlined letters come on left to right, then the fill wipes in behind a soft edge (`outline` = line width, `stroke_color` = line colour) | hero titles, chapter names that should build, not pop |
| `neon_on` | a neon tube striking: flicker steps, words catching a moment apart, then a steady hot core with a glow in the text colour (`outline` > 0 = hollow tube) | night / city / bar sign words on a dark frame; no extra glow effect needed |
| `glass_word` | glossy cut-glass letters (bright top, hard gloss line, light rim) fade in while one slanted highlight crosses them | premium brand / money / luxury words |
| `type_cursor` | typewriter with a block cursor: solid while typing, blinking after (`lead_color` = cursor colour) | terminal, search box, chat, "being typed now" lines |
| `blur_in_words` | each word comes out of a blur with a small rise, words overlapping across `anim_duration` | calm narration lines, quotes |

```json
{"op": "add_layer", "type": "text", "id": "sign", "text": "OPEN ALL NIGHT", "text_color": "#FF3D7F",
 "font_size": 120, "animator": "neon_on", "anim_duration": 1.4}
```

#### Component `ring_text`

`ring_text {text, radius? (0.22 of the height | px), x?, y?, size? (0.045 | px), color? (#FFFFFF), spin? (deg per s,
+ clockwise), start_angle? (deg clockwise from the top; default centres the text on the top), draw?: true | seconds
(letters fade on one after another, 0.9 s), arc? (degrees the text is spread over; 360 = closed ring), flip?: true
(set on the bottom, reading left to right), spacing? (0.08), font?, weight? (800), border?: true (thin circles inside
and outside), shadow?}` — also as op `ring_text`.

- Text set around a circle: one text layer per letter cluster (`<id>_ch0…`), turned to the tangent, inside the null
  `<id>_ring` (which spins) inside the group `<id>_g` (move / scale the group). Letters fade in and out; text longer
  than the circle is squeezed onto it.

WHEN to use: logo rings, seals, agency badges, a slowly turning ring of words around a photo or an emblem.

```json
{"op": "ring_text", "id": "seal", "text": "RESEARCH & ANALYSIS WING • NEW DELHI • ", "arc": 360, "radius": 0.2,
 "size": 0.035, "spin": 8, "draw": true, "border": true}
```

#### Counter number formats

`counter {…, format?: indian | lakh | crore | indian_short}` on the `counter` component and in the text key
`counter: {from, to, format, decimals, prefix, suffix, delay, duration}`.

| format | 1234567 shows | notes |
|---|---|---|
| (none) | 1,234,567 | default, unchanged |
| `indian` | 12,34,567 | Indian digit grouping |
| `lakh` | 12 LAKH | value / 1,00,000; `suffix: "+"` gives 10 LAKH+ |
| `crore` | 0 CRORE | value / 1,00,00,000; use `decimals: 1` → 1.2 CRORE |
| `indian_short` | 12 LAKH | plain → LAKH → CRORE as the number grows |

`decimals` counts on the number that is shown. `format: "none"` on update_layer goes back to the default.

WHEN to use: every Indian money / population figure on Mohitflix.

```json
{"op": "add_component", "type": "counter", "to": 12000000, "format": "crore", "decimals": 1, "prefix": "₹ "}
```

### 21.4 Evidence and character kit 2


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

### 21.5 Multi-item 3D layouts


Seven components that lay out **several photos / clips / products at once** and move them, following
the reference videos (Epstein files carousel, Tariff war TV wall, Kapil Dev angled collage, Louis
Vuitton fan-out, versus comparisons, network-around-a-logo, and the "large canvas" walk-through).
They are ordinary components: `add_component {type, id?, start?, duration?, ...}`. Each one is a group
`<id>_g` (big_canvas: a precomp `<id>_canvas` + comp layer `<id>_layer`) whose parts are normal layers
you can edit afterwards.

**Items, one convention for all:** `items: [media id | {media, label?, tint?, ...}]`, or `media: [ids]`
with `labels: [...]`. With no media, grey gradient placeholders are drawn so a shot can be blocked out
before the Flow images exist. Photos are cover-fitted and cropped with a mask; cards look like printed
photos (paper border, soft drop shadow, red caption chip), never flat icons.

Shared keys: `x, y` (comp px or 0–1 of the frame, where it applies), `sfx: false`, `enter: "none"` /
`exit: "none"` (switch off the 0.4 s fade in / out), `scale` (group scale %).

| Component | Fields · when |
|---|---|
| `ring_carousel` | `items (≤ 12), card_width (0.17 w; 0.2 w for ≤ 4), aspect (1.25 = h/w), radius (auto, no overlap), tilt (9°), dwell (1.6 s per item), direction: left|right, dim (58 % on the far cards), color (#C62828 chip)` · a list of products / apps / brands / suspects shown one by one |
| `tv_wall` | `items (≤ 15), layout: pyramid|grid, cols?, tv_width?, tint (#9FD8FF; per-item tint; "none"), tint_amount (14), scanlines (34 %), glow (true), push (9 % push-in), bg?` · media coverage, propaganda, "every channel was showing it" |
| `panel_collage` | `items (2–6, per-item tint: red|green|blue|gold|teal|mono|none|#RRGGBB; default cycles red, green, mono), angle (12°), from: alternate|top|bottom|left|right, stagger (0.14 s), line_color (#F4F0E6), line_width, tint_amount (88), label_size` · 2–6 people / places / events named in one breath; "meanwhile" montage |
| `fan_out` | `items (≤ 14), style: fan|grid|row, reverse (false), card_width?, aspect (1.3), spread (° of the fan), stagger (0.07 s), color` · a collection revealed (products, leaflets, files, receipts); `reverse: true` gathers it back into a pile |
| `versus_split` | `a: {name, media, color, stats?: [{label, value, unit?, prefix?, decimals?}]}, b: {…}, stats?: [{label, a, b, unit?}] (shared rows, ≤ 4), angle (6°), divider: {color (#F4F0E6), width}, badge ("VS" | false), count (1.1 s), dim: none|a|b, dim_at, dim_amount (62), bg (true)` · two people / countries / companies compared; a winner decided |
| `photo_ring_orbit` | `items (portraits), center (media: logo / emblem / photo), center_fit: cover|contain, center_text?, center_label?, radius (0.34 h), size?, center_size (0.24 h), tilt (28°), speed (12°/s), direction: cw|ccw, color (#E9C46A), thread_color?, threads (true), guide (true)` · a network / gang / cabinet / family around one organisation or leader |
| `big_canvas` | `items: [media | {media, label?, x?, y? (0–1 of the frame, free position), w? (≤ 3 = × frame width, else px)}], layout: grid|row|free, cols?, item_width (0.5 w), dwell (2.2 s), fill (0.62), swivel (7°), tilt (4°), roll (1.2°), overview: none|start|end|both, style: photo|plain, board? (texture media), bg (#141311), connect (false), jitter (2.5°), motion_blur (true), vignette (45), grain (12), enter?, exit?` · many documents / photos / headlines walked through as ONE continuous camera take |

**How they move**

- **ring_carousel** — a real 3D ring (`<id>_ring`, 3D null): a short spin-in, then the ring settles on
  each card for `dwell` s with a slow 5° drift through the stop (never a dead hold) and an eased turn to
  the next. The front card is centred at true size. Cards on the far half turn to face the centre (so
  they read the right way round, not mirrored) and darken by depth (`<id>_c<i>_shade`). Swoosh on each turn.
- **tv_wall** — sets stack as a pyramid (3-2-1 …) or grid, each slightly off-axis; every picture
  switches on as a thin line that opens (staggered 0.11 s), with CRT tint, flicker, glow, scan lines and
  glass glare; the whole wall pushes in slowly.
- **panel_collage** — panels are slanted strips that slide in **along the slant** (staggered, expo-out),
  so neighbours stay edge to edge; each photo is matted to its panel (`<id>_p<i>_matte`), duotone-tinted
  and slowly pushes in; dividers draw on.
- **fan_out** — top-down pile → fan / grid / row; the top card leaves first, each card lifts slightly
  while it travels; the group drifts in 5 %. `reverse` deals it back into a pile at the end.
- **versus_split** — divider draws from the middle, VS badge pops, portrait prints slide in from their
  own edges and keep drifting inwards, names pop with an accent rule, stat rows pop and **count up**
  while comparison bars grow (bar length = share of the larger value in that row). `dim` darkens a side.
- **photo_ring_orbit** — the orbit plane is tilted in real 3D (near portraits are larger and pass in
  front of the emblem) but each portrait stays upright (counter-rotated); threads draw from the emblem
  to each portrait, portraits pop in turn.
- **big_canvas** — builds precomp `<id>_canvas` (own 3D camera, motion blur, vignette + grain grade)
  with the items on a board far larger than the frame (serpentine rows so the camera never jumps back,
  or free `x, y`), and keyframes the camera: the **aim leads, the body follows** (overlapping eased
  moves), a slight swivel / tilt / roll on arrival that straightens out, and a slow push while each item
  is read. `overview: "start"` opens on the whole board, `"end"` pulls back to it at the end. Edit the
  camera afterwards with `set_keyframe {in_comp: "<id>_canvas", target: "camera", ...}`.

Example (product carousel, then a TV wall):

```json
{"op": "batch", "commands": [
  {"op": "add_component", "type": "ring_carousel", "id": "prod", "start": 12.4,
   "items": [{"media": "m_box1", "label": "Perfume"}, {"media": "m_box2", "label": "Watch"},
             {"media": "m_box3", "label": "Bag"}, {"media": "m_box4", "label": "Shoes"}, "m_box5"],
   "dwell": 1.4, "tilt": 8},
  {"op": "add_component", "type": "big_canvas", "id": "files", "start": 20,
   "items": ["m_doc1", "m_doc2", {"media": "m_photo3", "label": "1998"}, "m_doc4"],
   "dwell": 2.4, "overview": "end", "board": "m_desk"}
]}
```

WHEN TO USE (pattern hints)
  ring_carousel — a list of products / apps / brands named one by one
  tv_wall — media coverage, propaganda, "har channel pe yahi chal raha tha"
  panel_collage — several people / places named in one breath, a "meanwhile" montage
  fan_out — a collection revealed (products, leaflets, files) or gathered back
  versus_split — two sides compared with numbers, a winner decided
  photo_ring_orbit — a network of people around one organisation / leader
  big_canvas — many documents / photos walked through as one continuous take

### 21.6 2.5D scenes: lights, atmosphere, camera rigs, camera_path, layered import, extruded text


After Effects / Magnates Media style depth built only from flat layers (no depth-estimation models).
Run `make_3d` (or `import_layered`) first: every op below works on 3D layers and the 3D camera.
Each op is one undo step. Code: `lib/core/commands/scene3d_commands.dart`,
`lib/core/presets/scene3d_lights.dart`, `lib/core/presets/scene3d_rigs.dart`.

#### Lights

##### add_light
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

##### update_light / remove_light / relight
`update_light {light, + any add_light key, time?, ease?}` — with `time` the change is a keyframe
(flicker, a light switching on). `remove_light {light | all: true}`. `relight {}` re-bakes after layers,
`make_3d` or the camera changed (the light ops relight by themselves).

```json
{"op": "batch", "commands": [
  {"op": "update_light", "light": "lamp", "intensity": 0, "time": 2.0},
  {"op": "update_light", "light": "lamp", "intensity": 140, "time": 2.4, "ease": "ease_out"}
]}
```

#### Atmosphere through depth

##### set_fog
`set_fog {color?, density?: 0-100, near?, far?, haze?: true, enabled?: false}` — depth fog / aerial
perspective on 3D layers. It is the comp's existing fog (`set_comp {fog}`), not a second system:
`near` / `far` are px from the camera or a band name (`sky` = 4×, `far` = 2×, `mid` = 1×, `near` = 0.7×,
`front` = 0.45× the home distance). `haze: true` also tints the haze `make_3d` put on far layers to the fog
colour. `density: 0` or `enabled: false` turns it off.

WHEN TO USE: mountains, cities at dawn, battlefields, anything where distance should fade.

```json
{"op": "set_fog", "near": "mid", "far": "sky", "density": 55, "color": "#9AA8B8", "haze": true}
```

##### light_shafts
`light_shafts {from?: [x, y] | top_left|top|top_right|left|right, angle?, color?, amount?, depth?, flat?, start?, duration?, id?}`
— god rays on a large soft-edged plane placed in depth (default 1.5× the home distance, between the
mid set and the background), screen-blended, so they parallax with the camera. `angle` defaults to
pointing at the frame centre. `flat: true` puts them on top as a 2D overlay.

WHEN TO USE: window light into a room, churches, forests, dusty warehouses, a hopeful beat.

```json
{"op": "light_shafts", "from": "top_left", "color": "#FFE2B0", "amount": 40, "depth": 1.5}
```

##### depth_dust
`depth_dust {depths?: [bands or factors], amount?, speed?, color?, start?, duration?, id?}` — floating
dust motes on several depth planes (default `[1.15, 1.7, 2.8]`). Each plane overfills the frame, near
motes are bigger and faster, so a camera move shows real parallax. Planes nearer than 1.0 limit how far
`camera_shot` can push in (the camera keeps 30 px from every layer).

WHEN TO USE: under every slow camera move in an interior, archive or desert scene.

```json
{"op": "depth_dust", "depths": [1.1, 1.8, 3], "amount": 30, "color": "#FFF1DC"}
```

#### Camera rigs (one op each)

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

##### camera_path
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

#### Layered import

##### import_layered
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

#### Extruded 3D text upgrade

##### extrude_text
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

#### Notes

- Lights are baked: after you move layers, re-run `make_3d` or change the camera, run `relight`.
- 3D models (GLB) are not supported; see `docs/v4/scene3d_models_feasibility.md`.

### 21.7 Looks: colour, texture, saved looks, repeater, overlays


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

### 21.8 Transitions v4


Merge target: chapter "Transitions" (after the V3 list) and Appendix A.3 (the count goes from 36 to 46).
Effects go into the effects appendix.

#### New transition types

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

##### WHEN TO USE (Mohitflix)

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

#### New effects (appendix: Reveal & flash / Atmosphere)

The transitions drive these effects, but they can also be animated by hand with `add_effect` /
`set_keyframe`.

- `brush_reveal {progress 0-100, strokes 2-6 (3), angle ° (0 = left → right), roughness 0-100 (60)}`
  (reveal). Shows the layer through overlapping painterly brush strokes. 0 = hidden, 100 = full.
- `shape_reveal {progress, kind: circle|bubble, cx, cy (% of the layer), tail ° (120), rim px (0),
  rim_color}` (reveal). Shows the layer through a growing circle or speech bubble with an optional rim.
- `cloud_bank {open 0-100 (0 = closed, full cover; 100 = parted off-frame), axis: horizontal|vertical,
  density 0-100 (70), color, shade}` (atmosphere). Draws two banks of soft, shaded cloud puffs over the
  layer. Put it on a transparent overlay and keyframe `open`.

### 21.9 Automation: auto sound design, script to slots, align to words, waveform data


Three edit ops (each is one undo step, made of ordinary layers you can edit or delete) and one data API for the
timeline. Code: `lib/core/commands/auto_commands.dart`, `lib/audio/auto_sound_design.dart`,
`lib/audio/auto_peaks.dart`.

Typical order for a Mohitflix film: `script_to_slots` (one empty scene per VO line) → build each slot with
`in_comp` → `align_to_words` so every element lands on its word → `auto_mix` → `auto_sound_design` last.

#### auto_sound_design

`auto_sound_design {from?, to?, intensity?: subtle|normal|rich, replace?: false, ambience?: "room_tone" | bed kind
or mood | "by_name" | false, lead_frames? (3), level? (dB, 0), window? (s), dry_run?: false}`

Reads the open comp and every comp nested in it (through each comp layer's start, source_in and speed) and adds
built-in synthesised SFX on real motion only, Vox style:

| What it sees | Sound |
|---|---|
| position / scale / camera keyframe span faster than the threshold | soft whoosh (`whoosh`, `powder_whoosh`; `swoosh_long` for long moves, `swoosh_short` on rich) |
| a fast move that accelerates into its end and then holds (a slam) | `pop` (small) or `hit` / `sub_drop` (big) on the landing |
| the same moves on article / page / paper / document / book / poster layers (or their group), page_curl | `paper` (rich: + a soft air whoosh under it) |
| draw-on strokes: shape `trim`, `reveal` kind ink / wipe, text marks (highlight / circle / underline), `write_on` | `marker`, starting with the stroke |
| number counters | 3-6 `tick`s that slow down with the count, a touch louder on the final number |
| flash cuts: `flash` effect peaks, solids named "Flash" | `shutter` |
| each scene (every precomp on the timeline ≥ 1.5 s; else the whole range) | one ambience bed, the quietest layer |

- **Restraint:** only the most important movement in any 0.4 s window gets a sound (importance = how much of
  the frame moves × how fast; the camera counts as the whole frame; text counts little). subtle = fewer and
  quieter (0.8 s window), rich = more, slightly louder, stacked.
- **Variety:** repeats alternate kinds and use other takes of the same synth (assets `sfx_<kind>_v1`, `_v2`), with
  small level changes, so no two neighbours sound identical.
- **Timing:** J-cut: sounds lead the picture by `lead_frames` (3); slams and flashes by one frame; beds start
  two leads before their scene and fade in/out.
- **Levels:** whoosh −31, impact −27, paper / shutter −29, marker −30, tick −33, ambience −40 LUFS (the
  voice-over target is −16), plus `level`.
- Never doubles a moment that already has an SFX (hand-placed or earlier run) and skips scenes that already
  have a bed, so running it twice changes nothing. `replace: true` removes its own earlier layers (ids
  `asd<n>_…`) in the range and redoes them. `dry_run: true` only writes the plan to the log.
- The log has one line per sound: time, kind, level and why (layer, distance, duration, slam / draw / flash).
- `ambience: "by_name"` picks the bed from each scene's name (rain, night, war, crowd, desert, office…); a bed
  kind or mood uses that bed everywhere; `false` adds none.
- `auto_mix` re-levels every SFX to −20 LUFS; run auto_sound_design after it (or pass `level`).

WHEN: after the animation of a scene (or the film) is final, to get a complete first sound pass in one step.

```json
{"op": "auto_sound_design", "from": 12, "to": 30, "intensity": "normal", "ambience": "by_name"}
```

#### script_to_slots

`script_to_slots {lines: [{text, start, end, n?}] | ["text", …], style?, fill?: true}`

Makes one empty precomp per voice-over line and puts it on the MAIN timeline at the line's time. Comp id =
layer id = `slot_L<n>` (n = line number, 1-based, or `n`), name `"L12 · first words…"`. A slot lasts its line,
or up to the next line's start when the pause is under 2 s (`fill: false` to keep exact line times). Lines
without times follow each other (≈ 2.6 words/s). Existing slots (same id, or a comp layer named `L<n> …`) are
never touched, so you can re-run it after adding lines. The log lists the slots with cue hints (place, number,
date…) from the line. Build inside a slot with `in_comp: "slot_L12"` (times inside start at 0).

WHEN: at the start of a film, right after the VO is transcribed, to build scene by scene.

```json
{"op": "script_to_slots", "lines": [{"text": "North Korea closed its borders in 2020", "start": 0, "end": 3.2}, {"text": "Nobody could leave", "start": 3.5, "end": 5.0}]}
```

#### align_to_words

`align_to_words {layers: [{id, word, occurrence? (1), after? (s), lead?, keep_end?}], lines: [{text, start, end,
words?: [{word, start, end}]}] | words: [{word, start, end}] | captions: true, lead? (0.1 s), lead_frames?,
keep_end?: false, strict?: false, local?: false}`

Moves each layer's start (keyframes, marks and counters move with it) so it appears `lead` seconds before its
word is spoken. Word timings come from `words`, from `lines` (their `words`, or spread over the line by word
length), or from the caption layers when nothing is passed. `word` can be a phrase ("north korea"); case,
punctuation and Hindi / Hinglish spelling variants are ignored, and a single word also matches as a prefix
("Korea" finds "Korea's"). `occurrence: 2` = the second time it is said; `after` skips earlier mentions.
`keep_end: true` keeps the layer's end where it was. A word that is never spoken is logged and the layer is left
alone (`strict: true` fails instead). Inside a slot (`in_comp`) the main-timeline word times are mapped into the
slot (`local: true` uses them as they are).

WHEN: after a scene is built, to make every element land on its keyword (reveals 0.1-0.3 s after the word).

```json
{"op": "align_to_words", "in_comp": "slot_L1", "captions": true, "layers": [{"id": "map_g", "word": "North Korea"}, {"id": "year", "word": "2020", "lead": 0.05}]}
```

#### AudioPeaks (waveform data, for the UI)

`AudioPeaks` (`lib/audio/auto_peaks.dart`) reduces an audio / video file to min / max sample pairs, 100 buckets
per second, cached per file (path + size + modified time):

- `AudioPeaks.cached(media)` → peaks or null; `await AudioPeaks.load(media)` decodes any file the device can
  decode (WAV in Dart, others via `PcmSources`); `AudioPeaks.loadWavSync(media)` for WAVs (generated SFX).
- `peaks.columns(fromSec, toSec, widthPx)` → interleaved (min, max) per pixel column, ready to draw;
  `amplitude(i)`, `peak`, `duration`, `AudioPeaks.clear([path])`.
- For a layer: `columns(l.sourceIn, l.sourceIn + l.duration * l.speed, widthPx)`. Not drawn on the timeline yet.

<!-- <<< v4 -->

## 22. The Mohitflix method: how to build a scene (read before planning anything)

This chapter is how Mohit's scenes are made. It was learned by watching the 40 original Partition clips
frame by frame (Dec 2026), rebuilding them and fixing what Mohit rejected. Chapter 23 is the visual
library (which visual for which kind of script line), chapter 24 is the recipe packs (proven builds
with reference frames). A new chat must follow this order and must not fall back to "decorate the words".

### 22.1 The build order (always)

1. **Script and voice.** Get the VO. Transcribe it per clip (short chunks, `captions_generate` with
   `language: "hi"` for Hindi; filter music first: highpass 150 Hz, lowpass 4 kHz, denoise, loudnorm, 16 kHz).
   Whisper invents English sentences over music; if a transcript reads like "the organization was able to
   make a huge change", it is wrong: re-run in shorter chunks.
2. **Sort every line by its nature** (chapter 23 key types: place, person with photo, person without photo,
   group, date, number, event/verb, concept, source/proof, question, pivot, conflict, emotion, title).
   One line can have 2-3 keywords; each keyword gets a visual.
3. **Pick the device** for each line from chapter 23 (3-4 ways per type) and, when one fits, a recipe pack
   from chapter 24 (`recipe_suggest {line}` lists matches with their reference frames). Never use the same
   device twice in a row. Write the plan as a table: time | line | nature | device | assets | camera | sound.
4. **Look at the reference.** For every recipe you use, call `recipe_get {id}`: it returns the spec, the
   original's frames and (for proven recipes) the exact commands. Build to that level, never a copy.
5. **Gather assets to the standards** (24.1): real archive photos for real people (Commons, Bundesarchiv;
   never AI faces of real people), Flow plates for places/objects/unknown people, real page scans for sources,
   geo regions for maps. Upscale small images, remove Flow marks, cut out cleanly.
6. **Build** one comp per clip/scene; prefix every layer id with the comp id. Camera null with anchor [0,0]
   for pushes. Every scene: a camera move and an object transition into the next.
7. **Check** with `render_frame` on every reveal, every mark and every join (preview_shot can drop images
   mid-shot). Compare with the reference frames using the recipe's checks. Fix before showing Mohit.
8. **Put it on main** (Mohit judges in the editor; an empty main = "my timeline is empty"), VO on main,
   sound per move.
9. **Learn.** Add any new lesson to the library (Documents/MotionAI_Flow/styles/VISUAL_LIBRARY.md) and,
   when a new method is built and checked, save it as a recipe pack (24.3).

### 22.2 Mohit's standing rules for scenes

- India's official boundary on every map; never fill Indian territory as another country.
- No real logos (party logos, channel logos) and no stamps; use symbolic roundels (flag colours, crescent,
  saffron flag). Little on-screen text. No black screens, no hard cuts to black mid-story.
- Real people only from real archive photos. Facts (religion, numbers, dates) must show their source on
  screen (a page, a card, a chip "Source: ..."), and licences are credited.
- Every scene has camera moves and object transitions (through a frame, a TV, a page, a tear, ink, fire).
- Stop at any Flow CAPTCHA. Never take control of Mohit's screen. Do the work yourself.
- Lines are smooth curves (bezier, arrowheads, dashes, under-stroke, glow), never straight stiff lines.

### 22.3 Taste: what Mohit approves and what he rejected

Approved: the viewer is INSIDE a place (3 depth layers, motivated light, dust, grain); photos arrive on a
curved eased path with a print border and contact shadow, then ZOOM to the centre so the audience sees them;
articles are real-looking pages that enter physically and get a yellow highlighter + red pen with sound;
maps are simple, readable, with flags clipped into a single clean outline; one continuous journey.

Rejected (never again): black windows; sliding/walking cut-outs; cloud transitions; garbage hand-lettered
images; glow / shine / light sweeps on photos or articles; plain white cards on black; flags made from
province pieces; small photos never zoomed into; ambience-only soundtracks ("only air"); overlays left on
top after their shot; copying earlier scenes shot-for-shot; random or repeated SFX; stamps, real logos,
lots of text; straight stiff lines.

### 22.4 Camera and transition grammar (from the 40 clips)

- Inside a shot: slow pan across pages, slow push on portraits, a punch-in (about 3x) to the key words,
  a pull-back to add the next level of a diagram, slight rotation drift on maps, zoom out to context then
  dive back in.
- Between beats: fly into a picture frame; push into a TV screen; a torn paper edge rising from the bottom;
  ink/smoke bleed; a burn-through hole revealing a red duotone layer; a torn window; the old map slides away
  onto a desk; whip-zoom through giant letters; a short warm light flash; rack focus when a new person enters.
- Pace: clips are 10-15 s with 3-6 beats; each beat lands 0.3-1 s before its word; most beats ADD to the
  same frame instead of cutting away.

### 22.5 Sound per move

Pre-sound (whoosh/riser 0.2-0.6 s before) + hit on landing + object layer (paper for pages, pen for circles,
marker for highlights, tick for typing, pop for icons). 2-3 music cues per scene at about -22 dB, ducked under
VO. Silence 0.3-0.8 s before a big reveal. Never the same sample back-to-back.

### 22.6 Tools for this method

- `recipe_list` - every recipe pack: id, what line it is for, proven or spec-only.
- `recipe_suggest {line}` - the best 3 recipes for a script line (by its words and nature).
- `recipe_get {id}` - spec + reference frames (image) + proven commands. Reads
  `Documents/MotionAI_Flow/styles/recipes/<id>/` on the PC; the spec text is also in chapter 24.
- After building, compare your frame with the recipe's `ref/key.jpg` side by side before reporting.

### 22.7 Editor fixes in win-48 (older notes may say otherwise)

- Text `marks` (highlight / circle / underline / color) now work WITH the `typewriter` animator: letters type one
  by one and the marks animate on their own times (before, the whole text faded in at once).
- `update_layer` now sets `position`, `scale`, `rotation`, `opacity`, `anchor` (before: silently ignored). A
  property that has keyframes is refused with a clear error: use `set_keyframe` / `clear_keyframes`.
- Changing a layer's `width` / `height` with `update_layer` keeps the anchor at the same relative spot, so a
  centred shape stays centred (before, it slid away and looked like it had not resized).
- Opacity on a NULL parent now fades all its children (other parent types keep After Effects behaviour).
- `add_sfx {kind:"typewriter", layer}` finds the text layer in the comp being edited (scene precomps), not only on main.
- Still true: a null's default anchor is [50,50] (100x100 null) - set `anchor` [0,0] on camera nulls;
  preview_shot can drop images that start mid-shot - confirm with render_frame.

---

## 23. Visual library: which visual for which script line

The keyword-type library learned from the Partition clips (also on the PC as `Documents/MotionAI_Flow/styles/VISUAL_LIBRARY.md`, kept in step). Read 23 'THE EDITOR'S MIND' first.
No single theme to copy. Every line is broken into keywords, every keyword gets a visual, and each visual is picked from the ways below (borrowed from many sources: the original Partition video, Nitish Rajput, Vox, Mohit's approved scenes). Mix freely; never repeat the same way twice in a row.

### 23.0 THE EDITOR'S MIND (read first; learned from the original Partition clips 6-12)
The original editor does not decorate words. He sorts every line by its NATURE and uses one device per nature, then keeps that device on screen as long as the idea lasts.

| Line nature | His device | Rules |
|---|---|---|
| Where / which region (geography, rule over land) | **Map stage**: flat bold colour on a satellite/dark map | Colour = meaning, kept for the whole story: red = British-ruled, yellow = the place in focus, blue = Hindu side/west, green = Muslim side/east. The keyword is written big INSIDE the shape (BENGAL PROVINCE, EAST SIDE). |
| Who (a group: Hindu, Muslim, British, voters) | **Faceless token figure** with a pointer line onto the map + a 2-line tag (HINDU / MAJORITY) | Same costume = same group every time (saffron turban = Hindu, white cap = Muslim, khaki soldier = British). Faces blacked out. Soldiers scattered as many small tokens = "rule over". |
| A status changes (minority → majority) | **Same token, tag flips** (letters type out, new word types in) | Never a new picture; the person stays, the word changes. |
| Divide / split / partition | **The shape physically splits**, pieces slide apart, the rest goes grey | The new name replaces the old one in the same place (EAST SIDE → EAST BENGAL). |
| Somebody said / proof / opinion | **Small article card** peels in at a corner (page curl), 1-2 phrases highlighted | Proof sits beside the story, never replaces it. |
| A rule / system (separate electorate) | **Concept diagram**: the place becomes an icon, people attached with curved arrows, excluded groups shown as crossed-out symbols | Keep the same yellow shape from the map so the viewer knows which place the rule is about. |
| An example with numbers | **Plain dot grid** on an empty background, counters typed under it | Clean, no camera tricks; colours fill in the order the VO says the numbers. |
| Emotion / conflict / struggle | **Cinematic scene** (storm, two sides in one frame, body language) | Only here: big camera moves, weather, object transitions. |
| A person is introduced / born | **Room + real photo card + date** | Name on the subject; date counter beside. |

**His rhythm**: one stage per idea, held across lines and even across clips (the Bengal map lives through clips 9, 10 and 11). Inside one idea he only adds, removes or changes things on the stage and pushes the camera a little. He changes the world only when the IDEA changes (place → system → numbers → emotion).
**His economy**: 3-5 elements on screen, flat bold colours, big type, everything readable in half a second. No extra people, no extra worlds.
**My mistakes against this**: too many worlds, realistic plates where a flat graphic is clearer, photo cards for groups, new pictures where a tag flip was enough, cinematic camera on explanatory lines.


### 23.0b MORE METHODS (learned from the original clips 13-18)
| Line nature | Their device | How to build it |
|---|---|---|
| "Only these people do X" (vote, act) | **Dashed rounded selection box** around the group + an action hand cut-out (inked voting finger) over the dots; excluded group gets red X over the same hand | shape rect dash + cut-out hands; X = two red strokes with glow |
| A group is introduced as a TYPE (candidates) | **Halftone B&W cut-out** + one bright vertical light beam behind + word with ONE coloured letter; pull back to show 3 copies = plural | effect halftone/mono on cut-out; yellow rect beam with glow; duplicate layers |
| War / event in time | **Object fly-over**: WW1 planes cross the map (literal object = the event), then the map stays | AI cut-out planes with motion blur crossing frame |
| A side's territory worldwide | Embossed red territories **appear one by one** across a whole world map (not only near the story) | regions fill in sequence |
| A small label on a map | **Tiny tag box** (dark box, small text) pinned on the shape, never big text | text box_color small |
| A role / title (Caliph) | **Symbol roundel** (calligraphy/emblem medallion) on the map instead of a person | round badge with glow + rim |
| Belief / devotion (spiritual leader) | **Cinematic metaphor**: people from behind looking up at a glowing symbol in a heavenly sky | AI plate: back-view crowd + sky light; symbol rises as halo |
| "These areas" (sub-region of a shape) | **Glowing red outline** drawn around just that part, inner fill changes colour | path stroke follows region border, trim draw-on |
| Places inside a region | **Thick white-border photo cards** placed ON the map, overlapping, CAPS label on top | card with border 10%+ of width |
| Map style change = new chapter | Light paper/natural-earth map for history-old-world, dark satellite for modern | swap base style |
| A province becomes the subject | **Extract the shape**: everything else goes dark, shape floats with name; then **crowd of that people** behind a giant 3D word (MUSLIM in green) | geo region only + dark bg; AI crowd plate + big extruded word |
| Authority acts (British bring a law) | **Officer from behind pointing at a torn paper sign** with the law's name; the crowd behind **desaturates to grey** | torn_edge paper + back-view cut-out; mono on crowd |
| A committee / body | **Room with members on chairs, eyes covered by a coloured bar**; members change colour (red→green) as seats shift; extra chairs slide in at the sides | AI room plate + seated cut-outs, tint per group |
| Big outlined title word | Two-line title: solid top word + outline/stroke bottom word behind the subjects | text outline effect |
| Anger / protest | **Crowd surges into foreground** over the scene (object transition) | crowd cut-out moving toward camera with blur |
| A list of measures | **Checklist row**: green tick + 2-3 word label, items add one by one and slide left | tick badge + text, shift row |
| Divide-and-rule | Two crowds facing each other in fog → red smoke rises; **British figure arms wide (puppet-master)** before a waving Union flag with fire | flag sway + fire particles + cut-out |
| Year / new chapter | **Camera flies through a giant year in the sky** (digits fill frame, then settle) | huge extruded text, scale from 800% to 100% |
| Link to the next subject | **Laser line** drawn from off-screen to the next emblem (Congress flag roundel) | thin red glowing line, trim |

#### Lines (Mohit: "lines very straight and not properly made")
- Never a plain straight 2-point line. Use `smooth:true` bezier (curve() with 8-10 points), `arrow_end:true` for direction, `dash:[16,10]` for routes/influence, a soft dark under-stroke (+6 px, blur 6, 45 %) and deep_glow. Helper: lib13.nice_line().
- Draw on with trim (0.35-0.6 s, ease_out); arrows always point at the subject; curves bow away from the content.
- A path's position = bbox centre of its points. New layers go on top: reorder (reorder_layer index, 0 = top) so ropes/links sit behind people.

### 23.x Pre-build checklist (tick every line before building; show it to Mohit with the plan table)
1. **Story moment**: who is the subject AT THIS POINT of the story (age, place, state)? The visual must match (a baby at birth, not the adult).
2. **Continuity**: the clip starts from the previous clip's last frame, in the same world, unless the script moves place.
3. **Every claim has proof**: each fact (especially religion, caste, family, numbers, dates) is shown with a real source on screen, words highlighted in VO order.
4. **Nothing extra**: every person or object on screen is named or meant by the VO.
5. **Unclear words stay small**: if a phrase is unclear, keep the current subject; ask Mohit, never build a big visual on a guess.
6. **Library check**: go through the plan line by line against this library (not from memory).

### 23.x The method (always, in this order)
1. **Write the line out** with VO times.
2. **Mark every keyword** and label its type (table below). Do not skip small ones: the verb (born, split, killed) is often the most important.
3. **Pick a way** for each keyword from its section. Choose by: how important it is, how long it is on screen, what came just before (vary it).
4. **Source it**: real first (real map, real photo, real document, real footage). AI only for filler backgrounds or faceless/no-photo subjects. Never AI likeness of a real person.
5. **Link beats**: the subject stays on screen across lines; pivot words change the world.
6. **Mood last**: light, music, grade.
7. **Show Mohit the keyword table first** (keyword | type | way | source) before building.
8. **Mute test** after building: watch without VO. Every keyword must be understandable from the screen alone.

### 23.x Plan table format
| Time | Words | Keyword | Type | Way | Source |
|---|---|---|---|---|---|
| 0.0-1.6 | "Karachi ke" | Karachi | Place | P1 map dive + pin | geo satellite |

---

### 23.1 PLACE (country, province, city, neighbourhood)
- **P1 Map dive**: satellite map, highlight country, fly in, pin + bold label on dark box at each level (country → city → area). Swap to a real satellite photo (Planet Labs / NASA) at street level (geo blurs at zoom 40+). *Original Partition clip 6.*
- **P2 Province labels**: flat regional map, provinces lit one by one with labels. *Clips 9, 15.*
- **P3 Map as stage**: dark map stays as background while cards, photos and people land on it. *NR style.*
- **P4 Place photo card**: real photo of the street or skyline lands as a print with the place name. Use after P1 or alone if the map was just shown.
Pick: first mention → P1; list of regions → P2; long story in one area → P3; second mention → P4.
- **P5 Real map print as proof of a border change**: a real period map (e.g. 1907 Imperial Gazetteer "Eastern Bengal and Assam") drops in as a small print with a one-line caption while the live map shows the split. *Clip 11 (F11).*
- **P6 Then vs now outline**: draw today's border (dashed, white) inside the historical piece + small tag "AAJ: BANGLADESH" when the VO says "aaj ki date mein". *Clip 10 (F10).*

### 23.2 BUILDING / LANDMARK / OBJECT THAT EXISTS
- **B1 Pinned photo card**: real photo card pops beside the map pin, then zooms to centre big. *Clip 6 (Wazir Mansion).*
- **B2 Landmark card row**: several real photos fly in as cards one after another. *Clip 15.*
- **B3 Through-the-object transition**: photo becomes the next full-screen place.
- **B4 3D tile on map**: building lifts off the map as a tile.

### 23.3 REAL PERSON (photo exists)
- **R1 Name reveal card**: real photo card drops in, name in big bold + one-line role under it; card stays while the next beats happen. *Clips 3, 6.*
- **R2 Layered leaders**: several cut-outs layered in depth, names reveal one by one, rim light. *Clip 3.*
- **R3 Portrait collage**: grid or collage of portraits for "transfer of power", "the leaders". *Clip 38.*
- **R4 Backlit silhouette → name build**: silhouette first, then light reveals the real photo while the name types. For dramatic first introductions.
- **R5 Name behind the subject**: huge yellow name sits BEHIND the subject's head (depth), second line in front below. Works even when the subject is a baby or a faceless figure. *Clip 7.*
Always: real archive photo, colourised (DDColor) if it helps, name card readable in half a second.

### 23.4 PERSON WITH NO PHOTO (a baby, an unknown man, "a soldier", common people)
- **N1 Faceless figure**: back view, silhouette or cloth/cap hiding the face; generic, never a fake portrait. *Clip 6 baby.*
- **N2 Silhouette icon**: flat dark silhouette with a rim light.
- **N3 Hands / object of the person**: hands writing, a pen, a cradle, boots. Shows them without a face.

### 23.5 GROUP / COMMUNITY / CROWD
- **G1 Archival crowd footage** or photo (real). *Clips 19, 37.*
- **G2 Dot grid**: one dot = N people; dots light, split, change colour. *Clips 12, 13.*
- **G3 Three-group build**: groups as labelled blocks that join, split, regroup with connectors. *Clips 24-26.*
- **G4 Icon row**: people icons only if they clearly mean people (Mohit rejected unclear icons).
- **G5 Same person, changing tag**: one faceless figure stays on screen while his tag flips MAJORITY → MINORITY → MAJORITY as the VO moves through time; never swap him for a new person. *Clips 10-11 (F10/F11).*
- **G6 Professions rise from the place**: generic faceless figures (politician, lawyer, intellectual) rise out of the province with small role tags, when the VO names roles but no people. *Clip 9.*

### 23.6 DATE / YEAR
- **D1 Big counter**: day counts 1 → 25, month/year drops under it, bold yellow, next to the subject. *Clip 6.*
- **D2 Timeline bar**: year marker slides along a timeline. *Clip 8 (1903).*
- **D3 Fog → title**: year as a big title out of fog or dust for a new chapter. *Clip 18 (1925).*
- **D4 Date highlight in a document**: highlighter on the date inside a real page. *Clip 31.*

### 23.7 NUMBER / AMOUNT / STATISTIC
- **M1 Number animation**: big counter with suffix (lakh, %, crore). *Clip 23.*
- **M2 Growth chart**: bars or line grow with icons. *Clip 21.*
- **M3 Dot grid / fill** (see G2) when the number is people.
- **M4 Object pile**: coins, files, coffins multiplied to feel the size.

### 23.8 EVENT / VERB (show the action literally)
- **Born** → baby (N1), cradle, date counter beside the father.
- **Died / killed** → grave, empty chair, photo turning grey, candle out.
- **Split / partition / divided** → map cracks along the REAL borders, pieces drift apart, sequential colour fills. *Clips 10, 32, 33.*
- **Before / after a split ("pehle ... lekin ab")** → the two pieces slide back together for "pehle" (small tag PEHLE: EK BENGAL) and crack apart again on "lekin". *Clip 11 (F11).*
- **Protest / trouble from a region** → small crowd with raised fists rises on that region of the map, red smoke glow behind (re-use the crowd from the previous clip). *Clip 9 (F9).*
- **Migrated / fled** → people walking footage, routes drawing on a map in the direction of travel. *Clip 5.*
- **Riot / violence** → headlines + street footage, fire, burn-through. *Clips 27, 28, 39.* (no gore)
- **Voted / election** → map fills by result, party colours, checkmarks. *Clips 17, 22.*
- **Law / act passed** → document slams, torn-paper reveal of the act name. *Clip 16.*
- **Announced / broadcast** → vintage radio/TV, quote typing on screen. *Clips 29, 30, 31.*
- **Attack / war / army** → aircraft overlays, military collage. *Clips 8, 14.*
- **Agreed / deal** → two cards join, handshake symbol, agreement graphic. *Clip 29.*

### 23.9 CONCEPT (empire, rule, blame, religion, plan, power, idea)
- **C1 Symbol on map**: flag on a pole over the highlighted area (British India + Union flag). *Clip 6, 35.*
- **C2 Framed object metaphor**: light bulb = idea, chain = control, scale = justice. *Clip 19.*
- **C3 Network graphic**: desk scene turns into nodes and connectors for plans and conspiracies. *Clip 34.*
- **C4 Split composition**: two halves for two sides. *Clip 20.* (no stamps)

### 23.10 SOURCE / CLAIM / PROOF
- **S1 Highlighted source**: real page or book, camera pushes into the sentence, yellow highlight with marker sound. *Clip 5.*
- **S2 Source card with callouts**: small source card in the corner of a map with arrows. *Clip 11.*
- **S3 Headline stack**: real newspaper headlines slide in. *Clip 27.*
- **S4 Archival reveal by burn-through**: frame burns away to the archive photo. *Clip 39.*
- **S5 Census number card**: a source line with the exact numbers ("18,036,688 Muslims", "12,036,538 Hindus") highlighted on the word "majority"/"minority". Numbers beat opinion articles. *Clip 11 (F11).*
- **S6 Multi-phrase law card**: one card, three highlights in VO order (separate electorates → Muslim members → only Muslim voters). *Clip 12 (F12).*

### 23.11 QUESTION / MYSTERY
- **Q1 Glowing question mark** over the map. *Clip 2.*
- **Q2 Blurred subject** that sharpens later.
- **Q3 Empty frame/card with "?"** filled in later in the scene.

### 23.12 PIVOT WORDS (but, then, suddenly, lekin, phir)
Change the world: new place, new colour, new camera move, or a hard sound hit. Never continue the same shot through a pivot.

### 23.12a CAMERA + OBJECT TRANSITIONS (every scene, no exceptions)
- **Camera**: every shot is a camera move, never static layers sliding. Use the parallax rig (bg k 0.3, mid k 1.0, fg k 1.5; rig scale = 1+(z-1)k, rig pos = C - v*zk, v = C + (cam - C)k) with camera keys per beat: slow truck while a line is spoken, push-in on the key word, pull-back to reveal the other side, crane up at the climax. Impact shakes on hits.
- MotionAI's auto camera_shot on make_3d layers framed subjects out of shot (Clip 8 test) - prefer the rig, check every beat with render_frame.
- **Object transitions between worlds**: an object from the story passes the lens and the world swaps behind it (people walking past, a soldier's red back, a door, a flag, smoke). Scale 230-330 %, motion blur, 0.6 s, swap at the moment it fully covers the frame; jump the camera under the object.
- **Colour match cut**: push into a colour in the last frame (clip 8's red smoke) until it fills the frame, then the next world is the same colour (red British India) and the camera pulls back. *Clip 9 (F9).*
- **Shape carry-over**: the key shape of the last clip (green East Bengal) stays at the same screen spot, turns colour (yellow) as the background changes, then moves to centre to carry the new idea. *Clip 12 (F12).*
- **Start from the previous clip's last frame**: put the previous clip's comp in as a held frame (comp layer, source_in = last frame, speed 0.05) for 0.5-1.2 s and transition out of it; or rebuild the same world with the same camera numbers so frame 0 is identical. *Clips 9-12.*

### 23.12b CONFLICT / CONFRONTATION / STRUGGLE (fight, protest, troubled, oppose, rule over)
Not cards. Shoot it like a film scene with BOTH SIDES IN ONE FRAME:
- **K1 Two-sides frame**: one side in the background (crowd, leader with raised fist), the other side huge in the foreground seen from behind (soldier, officer), in a real place with weather (storm, dust). *Clip 8.*
- **K2 Whip to the other side**: whip pan to the opposing line (officers, troops, police) under the same weather, faces shadowed. *Clip 8.*
- **K3 Rising crowd**: the people rise from the bottom of frame toward the other side, backs to camera, red smoke/glow between. *Clip 8.*
Body language says the verb: raised fist = protest, arms on shoulders = unity, marching = advance. Generic groups ("freedom fighters", "the British") = generic AI people with no famous faces; name real people only if the VO names them.
Date during a conflict = small lower-third timeline tag (decades + red year tag), never a giant counter that stops the story.

### 23.13 EMOTION / MOOD (always last)
Light (warm lamp, cold blue, backlight), music cue, grade, dust, slow push. Mood never replaces a keyword visual.

### 23.14 TITLE / CHAPTER
- **T1 Distressed title over a map or ship**. *Clip 1.*
- **T2 Archival title sequence** with film grain. *Clip 40.*
- **T3 Freedom title over archival flag footage**. *Clip 36.*

---

### 23.0c MORE METHODS (watched clips 19-40, with camera)
Each line: what the script line is about -> the device -> how to build it in MotionAI.

**People and groups**
- Party / group = head replaced by its emblem. A person cut-out stands in for the group, its head covered by a round emblem badge, with a white pill label under it (CONGRESS / MUSLIM / HINDU). Build: cut-out + circle image parented to the head + rounded text label.
- Blame / accusation = cut-out pointing hands come in from both sides, aimed at one person.
- New player joins = a third person slides in from the side while the others get blurred (rack focus: blur 0 -> 12 on the old layers, 0.4 s).
- Selective colour per group: b/w crowd, but one community tinted (green / red) with a colour effect on a masked copy, so "which group" reads without text.
- Group label on a crowd: a b/w crowd cut-out at the bottom + a big white two-line label ("NEW ELIGIBLE VOTERS").
- Criteria list = round icon badges dropping in one by one above the crowd (EDUCATED cap, TAX PAYER paper, LAND OWNER land chunk), each with a small label. Bounce-in scale 0 -> 110 -> 100.
- Leader "between" two others = a small b/w cut-out with a white glow placed in the gap between two big colour portraits (the Viceroy between Nehru and Jinnah).
- Power / crown = a gold crown floating above the head (slow bob), flag-map behind him, source text with a red highlight beside him.
- Power word = a glowing neon word ("POWER") above each leader, with a flicker-on.
- Name plate (UK style): a round portrait (b/w cut-out on a mint circle, gold ring) + a white box name in black bold + a sub line. Type it on letter by letter, then the portrait slides aside for the article.

**Numbers and data**
- Growth = a group cut-out shrinks to the left corner (BEFORE), a white curved arrow rises, yellow bars grow one by one, and a counter rolls to the final figure ("3-3.5 CRORE").
- Election result = a slot-machine number (468 -> 482 -> 466 -> 425, settling) above a red throne with the party emblem on it (throne = seats/power). The source card slides in on the right with a red highlight on the number.
- Population share = a dot grid fills colour row by row (from clip 12-13).
- Votes = three party roundels in a row over a blurred map, ballot boxes under each, a hand drops a vote slip into each box on the beat.

**Maps**
- Old province map overlay on a dark satellite map; regions flip colour (blue <-> orange) to show who won where.
- Person pins: black head silhouettes in white circles popping across provinces (= leaders/candidates in many places).
- Sequential fills: provinces fill one by one, each with a small white label tag, synced to each name. A light ghost fill comes 0.2 s before the solid fill.
- Princely states: fill yellow with a thick black outline, one by one, on a green/grey base.
- Zoom out for context: dive out from the region to all of Asia and back in (2 s each way, ease in-out).
- Violence spreading = an OLD printed paper map (paper texture), districts filling in red/brown one at a time.
- New border = a neon line (green/pink glow) drawing along the border on an old district map, with a light "spark" travelling at the tip.
- "Still under the British" = the British flag waving inside the top part of India's shape, India filled red, a gold round "INDIA" badge in the middle. Keep India's official boundary.
- Flag-in-shape maps: waving flags clipped into each country shape on dark grunge, then the two shapes drift apart (split).
- Map on a desk: top-down wooden desk (cup, glasses, notebook, plant), a parchment scroll with the map slides onto it, camera dives into the scroll.
- A plan made by someone: a faceless man (face in shadow) drawing on a big map at a candle-lit desk, globe beside him. No real face is generated.

**Diagrams (plans, structure)**
- Nested hierarchy (3 levels): states as small map pieces -> dashed rounded boxes around each group with a scroll icon (GROUP LEVEL) -> one big dashed box around all with the biggest scroll on the India map (UNION LEVEL). The camera pulls out as each level is added.
- "States decide on their own" = white curved arrows flowing out of the boxes to a label.
- Strong centre = a yellow hand-drawn circle scribbles around it, it fills red, flexed-arm icons pop on both sides.
- Regrouping = a map piece hops on an arc from one box to another ("AFTER EVERY 5 YEARS" types above).
- Failure = everything fades except the map, then a red X + "NO SINGLE GOVT".
- Two sides agree = two party roundels with name pills, cut-out hands come from each and meet in a handshake in the middle; a paper agreement with a pen flies through; a glowing title types ("AGREEMENT" -> "DECISION").
- Network of people = dark floor with white connecting lines and node rings, white/black pawn figures on glowing blue bases; callout lines with coloured dots (HINDU orange, MUSLIM green); the old map then spreads out of the network like ink.

**Sources and articles**
- Newspaper on a desk: a slow push, red pen underline/circle first, then a yellow highlighter sentence by sentence.
- Big red ink circle drawn around the photo on the page; a red block behind a key word in the headline.
- Many-sources stack: 3-4 web pages, each a fast blurred-in vignette card (0.7 s) with the title highlighted yellow = "every source agrees".
- Quote card: a rounded white card, "Source:" chip at the top, b/w portrait in a circle on the left, the quote TYPES in sync with the voice. The camera punches into the key phrase (scale ~3x) while a yellow highlight follows the typing, then pulls back.
- Dark article: a web article in dark mode scrolls up beside the portrait; yellow box on the date, red underline on the claim.
- Encyclopedia page (tilted, paper texture) with a photo; a GREEN highlighter on the death-toll estimate (green for numbers is a nice change from yellow).
- Glowing keyword inside a TV: a wall of old CRT TVs, the centre TV plays archive footage with a glowing word ("PEOPLE DYING"), slight glitch; the camera pushes into the TV screen to go to the next scene.

**Titles**
- Year over a cracked flag roundel on a stormy sky, a red trend line passing behind.
- Two-tier title over footage: small white line + huge yellow condensed word ("India Got / FREEDOM").
- Text as a window: giant letters ("AUG") full-frame with footage inside them, the camera flies through the letters into "15 AUG 1947".
- Closing title: soft pink/lavender light-leak film look, double exposure of archive photos, a huge serif word (INDIA, PAKISTAN, PARTITION) laid over each photo with multiply; warm light flares as cuts.
- Idea / ideology = a lit bulb inside a gold frame, a silhouette man with a raised fist inside the bulb, religion symbols around it, a curved word on the bulb ("Secular Bharat"); a red hand-drawn circle marks one symbol.
- Caption for violence: small white caption at the lower side that DECODES through scrambled letters ("HINDU MUSLIM RIOTS", "KILLING EACHOTHER").

### 23.0d CAMERA AND TRANSITION GRAMMAR (from clips 19-40)
- Through a frame: the camera flies into a gallery of ornate gold frames and pushes INTO one frame until its picture is full screen (C19). Frames on the sides pass the lens = parallax.
- Paper tear wipe: a torn paper edge rises from the bottom and the new scene is on the paper (C19 0.4 s).
- Ink / smoke bleed: dark ink clouds spread over the frame and reveal the next background (C23, about 0.5 s).
- Burn-through: a hole burns in the photo with an orange burning edge and reveals a red duotone layer under it (C39, about 2 s, slow and dramatic).
- Torn window: a torn-paper-edge hole shows the next photo inside a red layer, then the red tears away.
- Push into a screen: the camera pushes into a TV screen and the screen becomes the next scene (C29).
- Map slides off: the old map slides up and away and the desk scene is under it (C35, 0.3 s).
- Whip through letters: a fast zoom through giant text with a light flash into the next shot (C36).
- Light flash / light leak: a soft warm white flash between AI shots and between title words (C28, C40).
- Whip across paper: fast white motion blur across the page into the map (C28).
- Rack focus: background people blur while a new person comes in.
- Moves inside a shot: slow pans across pages, slow push on portraits, a punch-in to the key words, a pull-back to add the next level of a diagram, a slight rotation drift on maps, a zoom out to context then a dive back in.
- Pace: clips are 10-15 s with 3-6 beats; each beat lands on its word, and most beats add to the same frame rather than cutting away.

### 23.x TEMPLATES (candidates for the next app update)

**Recipe packs (Dec 2026):** every template above now has a folder in `Documents/MotionAI_Flow/styles/recipes/<name>/` with `ref/strip.jpg` (frames from the original), `spec.md` (beats with times, every asset with source + size, camera, sound, checks). Quality rules for all assets: `recipes/ASSET_STANDARDS.md`. Proven in MotionAI with builder + `recipe.json` + `proof.jpg`: quote_card, name_plate_round, sequential_map_fill, newspaper_markup, nested_hierarchy (builders in `recipes/rlib.py`). Before building a template: look at its ref strip, read its spec, then build.
Each is a reusable pattern with slots. These are notes for building into MotionAI later, not built yet.
1. quote_card - slots: portrait, source name, quote text, highlight phrase, punch-in on/off. (C31)
2. name_plate_round - slots: portrait cut-out, circle colour, name, subline, side (left/right). (C30)
3. emblem_head - slots: person cut-out, emblem image, label text; options: blame hands, rack-focus others. (C20)
4. slot_counter_throne - slots: number list (rolls), final number, emblem, source card + highlight. (C23)
5. growth_bars - slots: before cut-out + label, bar values, counter end value, arrow on/off. (C21)
6. icon_criteria_row - slots: crowd cut-out, label, 2-5 icons with labels. (C21)
7. party_vote_row - slots: 2-4 roundels with names, ballot boxes, vote-drop times. (C22)
8. nested_hierarchy - slots: groups (map pieces + colour), level names, scroll icon; build order with camera pull-out. (C24-26)
9. handshake_agreement - slots: left emblem, right emblem, title words. (C29)
10. tv_wall_keyword - slots: footage, keyword list, push-in exit. (C29)
11. sequential_map_fill - slots: region list in order, colour, label tags, times; ghost fill before solid. (C32-33, C9-10)
12. neon_border_draw - slots: border path, colour, glow, travelling spark. (C34-35)
13. flag_in_shape_split - slots: two country shapes, flags, split distance. (C37, C4)
14. map_on_desk - slots: map image; desk scene, scroll slide-in, camera dive. (C35)
15. source_stack - slots: 2-6 page screenshots, highlighted titles; fast vignette cards. (C27)
16. newspaper_markup - slots: page image, pen circle boxes, highlight boxes, push target. (C23, C27, C39, C5, C11)
17. burn_through - slots: top photo, red duotone under-layer, next photo in torn window. (C39)
18. text_window_title - slots: word, footage; fly-through on/off. (C36, C40)
19. decode_caption - slots: text, position, start time. (C39)
20. crown_power - slots: portrait, flag-map, crown, source text + highlight. (C38)
21. bulb_ideology - slots: silhouette, symbols, curved word, red circle target. (C19)
22. dot_grid_share - slots: total, groups with % and colours, caption. (C12-13)
23. timeline_bar - slots: years, marker year, background shot (seen in C8: 1890s-1920s ruler with a marker).
24. person_pins_on_map - slots: points, pin style (head silhouette in white circle). (C22)
25. ship_route_title - slots: ships, route, label; distressed title before it (C1).
26. right_or_wrong_question - slots: two coloured question words over a map, big 3D "?" (C2, C35).
27. portrait_collage_names - slots: 2-4 colour cut-outs with names on a flag-map background, entering in layers (C3).
28. photo_card_on_map - slots: point, photo card with rounded corners, camera dive to city (C6).
29. backlit_door_reveal - slots: silhouette at a lit door, big name text behind/around, date in green (C7).
30. split_province - slots: region, two halves, colours, labels, majority/minority cut-outs with labels (C9-10).
Also from 13-18 (already in 0b): dashed selection box with votes, plane fly-over, puppet master, year fly-through, committee chairs.

### 23.x Learnt the hard way (from Partition clips 4-6)
- Clip 6 v1 (1/10): mood room + portrait only. Five keywords never shown. Fix: plan table first.
- Clip 6 v2: forgot the verb "born" until Mohit said "u haven't made that baby". Always visualise the verb.
- Clip 5: icons that did not look like people and a weak article = 7/10.
- Maps must be historically right (pre-1947 = undivided, split along the real borders). Keep India's official boundary.

- Clip 7 v1 (5/10): jumped to an adult photo at the moment of birth, read an unclear phrase ("centre") as a leader board, and showed a temple/mosque instead of proof for a religion/caste claim. Original: the name sits on the baby (big yellow text BEHIND the baby's head), then a real source page with the key words highlighted on top of the father's card, family silhouettes around, all in the same room.
- **Story-time rule**: show the subject as they were at that moment in the story (a baby at birth, not the adult).
- **Sensitive facts (religion, caste, family origin) need a source on screen** with the words highlighted in VO order, never a symbol plate.
- **Unclear VO words never drive a big visual**: keep the current subject instead.
- **Stay in one world across connected clips**; change what is inside it, not the place.
- Clip 8 v1 (rejected): stayed in the room and used photo cards + named leaders for a conflict line. Original: new world (stormy field), both sides in one frame, body language, small date tag. **Rule: when time or place jumps, change the world. Ask "what scene would a director shoot?" not "what card shows this word?"**
- Adding a video with visible:false does not hide it; hide it with update_layer afterwards and check a frame.
- render_frame can show a white frame on a cold seek (images not decoded yet). Render the same time again before calling it a bug.

- **Clips 9-12 judge (Agent 3, 6 Dec)**: script-only build (S) vs visual reference (V) vs original:
  - Script-only missed the **original's concepts** (yellow province on red British India, Hindu/Muslim figures with MAJORITY/MINORITY tags, pieces pulling apart, the East Bengal shape as the electorate). Rule: after the keyword table, ask "what ONE picture explains this whole line?" and keep it on screen across lines.
  - Script-only chose **real famous faces for unnamed roles** ("politicians, lawyers, intellectuals"). Rule: VO names no one → generic faceless figures with role tags; real faces only when the VO names them.
  - Script-only used **dot grids too early** (clip 11) so the clip-12 dot grid lost its punch. Rule: save a big device for the line that needs it; never use the same device in two clips in a row.
  - Visual-only (V10) was **3 s late on every beat** because the transcript times were not checked against the original frames. Rule: check every key word time against the waveform/original frame before building; a correct picture on the wrong word is wrong.
  - Visual-only had **no proof for numbers/religion** in clip 10/12 and used an opinion article in clip 11. Rule: religion share / law claims need an encyclopaedia or census line with the exact phrase highlighted.
  - Both drew the clip-12 electorate as **all of India**; the original uses the East Bengal shape. Rule: the shape on screen must be the place the VO is talking about.
- A static geo map used as a background must be bigger than the frame for the whole camera move: scale it 150 % and set its zoom to 2/3 (same picture, more coverage), or the edge shows as a grey band.
- geo_attach bakes the map camera at the moment you attach: set all geo_center/geo_zoom keys first, and re-attach (remove + add) after any camera change.
- Regions with no from/to still follow geo_progress: start progress just above 0 (e.g. 4.9) so the base region shows from frame 0.
- An 'add'-blend full-frame solid washes the frame white; use a radial-blur kick or a tiny flash instead.
- Someone can toggle layer visibility in the app while you work: re-check that VO reference layers are hidden right before the final render.


- (clips 13-18) Shape paths: MotionAI stores path points around their bounding-box centre, so a path's position must be the bbox centre of its points (position [0,0] puts the line at the comp corner). a2lib.line() now does this.
- (clips 13-18) Null layers have anchor [50,50]: set_property anchor [0,0] on camera nulls, or framing drifts by 50*(scale-1) px.
- (clips 13-18) Seat diagrams / many repeated dots: render them as 2-3 PNG states in the sandbox and cross-fade, instead of 40+ shape layers (keeps a clip under ~25 KB of commands).
- (clips 13-18) A yellow pin on a yellow region is invisible: pins must contrast with the shape under them.
- (clips 13-18) One map stage can live across clips (S14 -> S15 share the same projection and pieces; S16 whips east to a new geo).

### 23.x Keep growing
- Clips 19-40 and template list added Dec 2026 (sections 0c, 0d, TEMPLATES).
Every time Mohit shows a reference or gives feedback, add the new way under its keyword type here, with the clip it came from. Ways that he rejects go into "Learnt the hard way".

---

## 24. Recipe packs: proven builds with reference frames


Each recipe is a folder on the PC `Documents/MotionAI_Flow/styles/recipes/<id>/`: `ref/strip.jpg` and `ref/key.jpg` (frames from the original clip), `spec.md` (beats, assets, camera, sound, checks), and for PROVEN recipes `recipe.json` (exact builder call + full command list) and `proof.jpg` (original vs our build). Use `recipe_get {id}` to see them. The spec text of every recipe is below so it works even without the folder.


### 24.1 Asset standards (apply to every recipe)

These are the quality rules for every asset. A recipe's spec.md only lists what is different.

#### Sizes
| Asset | Min size | Format | Notes |
|---|---|---|---|
| Background plate (Flow) | 2752x1536 after 2x Lanczos upscale | JPG q92 | UnsharpMask(2,60,2); Flow sparkle removed at (0.906w,0.833h); check corners |
| Plate the camera pushes into (>1.5x) | 4096 wide | JPG | upscale 3x or generate 2 tiles; never let push show soft pixels |
| Cut-out person (archive) | face >= 300 px tall | PNG alpha | rembg u2net_human_seg, alpha erode 1px + feather 1px, no halo; colourise only if the recipe says |
| Cut-out person (AI, unknown people only) | 1536 tall | PNG alpha | faceless or ordinary people only - never a real person |
| Emblem / roundel | 1024x1024 | PNG alpha | flat colours, 6-8 px white ring; symbolic (colours + symbol), never an official party logo |
| Icon badge | 512x512 | PNG alpha | round, soft inner shadow, label added as text layer in MotionAI (not baked) |
| Map base | 4096 wide | JPG | dark satellite or shaded relief; India official boundary |
| Map region pieces | from geo (add_geo) | vector | never raster pieces for fills - they crack when scaled |
| Old printed map | 3000 wide | JPG | real public-domain scan (Commons) with paper texture |
| Source page | 2400x1600 render | PNG | real quote text, source named as plain text chip ("Source: Britannica"); no site logo |
| Newspaper scan | 2400 wide | JPG | real public-domain scan, or render on newsprint texture |
| Texture / grunge | 1920x1080 tileable | JPG | used as multiply/overlay 20-40% |
| Overlay video (fire, light leak, ink) | 1920x1080 | MP4 | screen/add blend; from library fx_ kit |

#### Look rules
- Grade every plate to the scene: contrast +14, saturation -10 unless the recipe gives a palette.
- Every cut-out gets a contact shadow or rim light; nothing floats.
- Grain 15-20, vignette 40-50 on the final adjustment layer.
- Text: Montserrat 900 or Poppins 800 for labels; serif (Playfair/DM Serif) only for page headlines and closing titles.
- Highlights: yellow #F5E400 multiply; green #7CFF6B multiply for numbers; red pen #E01818.
- Glow words: text #FFD36B with deep_glow (amount 120, radius 20).

#### File naming in the library
plate_<scene>_<what>.jpg, cut_<who>.png, prop_<thing>.png, icon_<thing>.png, fx_<effect>.mp4, page_<source>_<topic>.png
Kit name = recipe id, so library_search("quote_card") finds its parts.

### 24.2 How recipes are used and saved

One folder per method. Before building any method, open its folder:

1. `ref/strip.jpg` - frames from the original clip. LOOK at it first.
2. `spec.md` - when to use it, beats with times, every asset (what it looks like, where it comes from, size), camera, sound, checks.
3. `recipe.json` - (proven ones) the exact builder call, slots, and the full MotionAI command list that was built and checked.
4. `proof.jpg` - original on top, our MotionAI build below.

Quality rules for every asset: `ASSET_STANDARDS.md`.
Builders: `rlib.py` (python). `cmds = rlib.<recipe>(**slots)` then run_commands(cmds). Each recipe builds its own comp; place it on main after.
Assets used by the proven recipes: `Documents/MotionAI_Flow/recipes_assets/`.

#### How to use in a build
- Script line -> find its type in VISUAL_LIBRARY.md -> pick a recipe here -> read spec.md + look at ref -> gather assets to ASSET_STANDARDS -> call the builder with new slots -> render_frame the key beats -> compare with ref/strip.jpg using the spec checks.
- A recipe is a starting point, not a copy: change entry direction, colours, timing to the VO.
- When a spec-only method is built and checked, save its builder in rlib.py, its recipe.json and proof.jpg - then it becomes PROVEN.

#### Index
| Recipe | Use for | Status |
|---|---|---|
| [quote_card](quote_card/spec.md) | A real person's own words (a statement, a promise, a speech). | PROVEN recipe |
| [name_plate_round](name_plate_round/spec.md) | Introducing a real person for the first time. | PROVEN recipe |
| [emblem_head](emblem_head/spec.md) | A party / community / side shown as a person (Congress, League, Hindus). | spec + refs |
| [slot_counter_throne](slot_counter_throne/spec.md) | Election seats / any result number that matters. | spec + refs |
| [growth_bars](growth_bars/spec.md) | Something grew (voters, money, people) from small to big. | spec + refs |
| [icon_criteria_row](icon_criteria_row/spec.md) | A list of conditions / categories (who could vote, three reasons). | spec + refs |
| [party_vote_row](party_vote_row/spec.md) | An election between parties / a vote. | spec + refs |
| [nested_hierarchy](nested_hierarchy/spec.md) | A plan / system with levels (state, group, union; local, district, national). | PROVEN recipe |
| [handshake_agreement](handshake_agreement/spec.md) | Two sides agree / a deal / a treaty. | spec + refs |
| [tv_wall_keyword](tv_wall_keyword/spec.md) | News / reports / 'everyone was talking about it'. | spec + refs |
| [sequential_map_fill](sequential_map_fill/spec.md) | A list of places named one after another. | PROVEN recipe |
| [neon_border_draw](neon_border_draw/spec.md) | A new border is drawn / a line is decided. | spec + refs |
| [flag_in_shape_split](flag_in_shape_split/spec.md) | Two countries are born / split. | spec + refs |
| [map_on_desk](map_on_desk/spec.md) | A plan / map / document being made or handed over. | spec + refs |
| [source_stack](source_stack/spec.md) | Many sources say the same thing. | spec + refs |
| [newspaper_markup](newspaper_markup/spec.md) | A fact from a newspaper / article (proof). | PROVEN recipe |
| [burn_through](burn_through/spec.md) | Violence / destruction / a turn to tragedy. | spec + refs |
| [text_window_title](text_window_title/spec.md) | A big date / a title word / chapter start. | spec + refs |
| [decode_caption](decode_caption/spec.md) | Naming the horror in a few words (riots, killing). | spec + refs |
| [crown_power](crown_power/spec.md) | Someone gets power / becomes head of state. | spec + refs |
| [bulb_ideology](bulb_ideology/spec.md) | An idea / ideology / belief (secular, nationalism). | spec + refs |
| [dot_grid_share](dot_grid_share/spec.md) | A share / percentage of people. | spec + refs |
| [timeline_bar](timeline_bar/spec.md) | A year in a period (when in history). | spec + refs |
| [person_pins_on_map](person_pins_on_map/spec.md) | People / leaders in many places. | spec + refs |
| [ship_route_title](ship_route_title/spec.md) | Arrival from far away (British came by sea). | spec + refs |
| [right_or_wrong_question](right_or_wrong_question/spec.md) | A question for the viewer / doubt. | spec + refs |
| [portrait_collage_names](portrait_collage_names/spec.md) | Several leaders of one side. | spec + refs |
| [photo_card_on_map](photo_card_on_map/spec.md) | A real building / place in a city. | spec + refs |
| [backlit_door_reveal](backlit_door_reveal/spec.md) | Birth / early life / a person's origin. | spec + refs |
| [split_province](split_province/spec.md) | A province divided into two. | spec + refs |

#### MotionAI lessons found while proving these (also in each recipe.json)
- Text `marks` + typewriter animator = whole text shows at once. Use a separate multiply rect for highlights.
- update_layer does not move a layer; set_property position does. Shapes: remove + re-add to resize.
- Opacity on a parent null does not fade children - fade each child.
- add_sfx typewriter works only on main.
- geo region labels are tiny - use white box_color text pinned with geo_attach.
- Measure mark boxes on the real image (render at camera 1) - guesses were 20-40 px off.
- preview_shot drops images mid-shot; confirm with render_frame.
- Give every layer id a comp prefix (rlib.uniq) so a recipe can be built many times.

### 24.3 Saving a new recipe

When a method from chapter 23 is built and checked: (1) make `recipes/<id>/ref/` frames from the original (5 frames, strip + key); (2) write `spec.md` like the ones below; (3) keep the exact command list that worked as `recipe.json` with `slots`, `example_call`, `lessons`, `commands` (ids prefixed with the comp id); (4) make `proof.jpg` (original top, ours below); (5) add one line to the index (24.2) and to this chapter (docs/MOTIONAI_MANUAL.md, then `python tool/gen_manual.py`).


### 24.4 quote_card

**Use for:** A real person's own words (a statement, a promise, a speech).

**Reference:** clip 31 at 0.3, 3.0, 6.4, 13.0 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #E2E2E2 33%, #0F070B 28%, #1F1E1E 26%, #4A4949 6%

#### Beats (times from the original)
- 0.0 card already on, portrait in a circle at left, 'Source: X' chip top
- 0.0-5.0 quote types word by word in sync with VO (about 3 words/s)
- 5.0 camera punches in about 3x on the key phrase; yellow highlight grows WITH the typing
- 7.6 pull back to the whole card; typing continues to the end
- whole time: card drifts slowly (1-2 % scale)

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| bg | dark grid + waving flag of the speaker's country, darkened 70 % | library texture + Flow flag plate | 1920x1080 |
| card | rounded white rect r=40, #F2F2F2, soft shadow | shape layer | ~1150x900 |
| portrait | b/w archive photo, cut-out, bottom of circle cropped by card edge | Commons / Bundesarchiv | face >=300 px |
| circle | dark radial circle behind portrait (#1A1A1A -> #6A6A6A) | shape layer |  |
| quote | Segoe/Open Sans 400, #333, 46 px, centred block right half | text layer typewriter |  |
| source chip | 'Source: <name>' 22 px on yellow highlight | text layer |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
static card, one punch-in on the key phrase (0.4 s ease_out, hold, 0.4 s ease_in back)

#### Sound
keyboard ticks under typing (soft), whoosh on punch-in, low impact when highlight lands

#### Checks (compare with ref/strip.jpg)
- [ ] typing is in sync with the VO words
- [ ] key phrase is fully readable during the punch-in
- [ ] portrait has no halo
- [ ] source is named on screen

#### Status
Proven recipe: `recipe.json` (built, rendered, compared - see `proof.jpg`).

### 24.5 name_plate_round

**Use for:** Introducing a real person for the first time.

**Reference:** clip 30 at 0.5, 1.6, 2.4, 4.3 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #040304 41%, #141313 26%, #130305 23%, #ADE4D6 5%

#### Beats (times from the original)
- 0.0 round portrait pops in centre-left (scale 0 -> 105 -> 100, 0.35 s)
- 0.7 portrait slides to the right side
- 1.4 white name box types the name, sub line types 0.15 s later
- 2.9 portrait slides back left; name card fades; article comes in on the right

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| bg | dark grid over the person's country flag, 30 % brightness | texture + flag plate | 1920x1080 |
| portrait | b/w cut-out on a mint circle #A8F0E0 with a 6 px gold ring #E8C66A | Commons + shape | face >=300 px |
| name | white box, black Poppins 800 54 px | text + rect |  |
| sub line | white box, black Poppins 600 24 px | text + rect |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
no camera move; objects move. Slight push 100->104 % over the shot

#### Sound
pop on portrait, whoosh on slides, tick per letter (soft)

#### Checks (compare with ref/strip.jpg)
- [ ] name matches the VO word
- [ ] circle crop never cuts the chin
- [ ] box widths fit the text

#### Status
Proven recipe: `recipe.json` (built, rendered, compared - see `proof.jpg`).

### 24.6 emblem_head

**Use for:** A party / community / side shown as a person (Congress, League, Hindus).

**Reference:** clip 20 at 3.8, 5.2, 8.8, 11.4 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #09180A 23%, #26492E 21%, #DFE0DF 18%, #536F52 18%

#### Beats (times from the original)
- 0.0 person cut-out rises from the bottom
- 0.3 round emblem lands on the head (scale 130 -> 100)
- 0.5 label pill under the chest
- 1.5 optional: two pointing hands enter from both sides (blame)
- 4.0 background changes behind (crowd -> boardroom)
- 6.0 a new person enters; the others blur (rack focus)
- 8.0 optional: real hand with stamp slams on one emblem

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| person | ordinary man in white kurta, waist up, front, no face needed | Flow AI (generic person) cut-out | 1536 tall |
| emblem | symbolic roundel: flag colours / crescent / saffron flag; NOT an official logo | drawn PNG | 1024 |
| label | white rounded pill, black Montserrat 900 30 px | shape+text |  |
| hands | two pointing hands, b/w, cut-out | Flow AI cut-out | 1024 |
| bg | green-graded crowd, then empty dark boardroom | Flow plates | 2752x1536 |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
slow push 100->108 % per beat; rack focus by blur on old layers

#### Sound
whoosh on rise, pop on emblem, swoosh_short per hand, impact on stamp

#### Checks (compare with ref/strip.jpg)
- [ ] emblem covers the face completely
- [ ] labels are readable
- [ ] no real party logo used

#### Status
Spec only - recipe.json not built yet.

### 24.7 slot_counter_throne

**Use for:** Election seats / any result number that matters.

**Reference:** clip 23 at 7.9, 9.3, 10.8 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #1C2A33 55%, #404A4F 18%, #EFEFED 11%, #9F8773 9%

#### Beats (times from the original)
- 0.0 ink bleed reveals teal grunge bg
- 0.2 number rolls fast (slot machine) 0.8 s then settles on the real figure
- 0.3 red throne with the emblem on its seat rises from the bottom
- 1.6 source card slides in from the right; red highlight on the number

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| bg | teal-blue grunge #1C2A33 | texture | 1920x1080 |
| throne | red velvet + gold royal chair, front view | Flow AI prop cut-out | 1536 |
| emblem | roundel as in emblem_head | drawn | 1024 |
| number | Montserrat 900 260 px white, soft glow | text |  |
| source | real article text on white, highlight red #FF3355 50 % | page render | 2400x1600 |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
push 100->110 % over the whole shot

#### Sound
clock_tick under the roll, hit when it settles, paper on source

#### Checks (compare with ref/strip.jpg)
- [ ] final number = sourced number
- [ ] number never covers the throne
- [ ] source text readable

#### Status
Spec only - recipe.json not built yet.

### 24.8 growth_bars

**Use for:** Something grew (voters, money, people) from small to big.

**Reference:** clip 21 at 1.4, 2.4, 3.6 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #280204 38%, #090001 26%, #471A13 19%, #7A5644 10%

#### Beats (times from the original)
- 0.0 'BEFORE' group cut-out big in centre with label
- 0.8 group shrinks to the lower-left corner
- 1.0 white curved arrow draws up to the right
- 1.2 5 yellow bars grow one by one (0.15 s apart)
- 1.4 counter rolls to the final value at the top

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| bg | dark red grunge wall #280204 | texture | 1920x1080 |
| group | 4 rich men (old period clothes), waist up | Flow AI cut-out (generic people) | 1536 |
| bars | gradient #FFE000 -> #E08A00 | shape |  |
| arrow | white 8 px bezier with arrow_end | path |  |
| value | serif 70 px white small caps | text |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
static frame, slight push

#### Sound
riser under the bars, ding on the final value

#### Checks (compare with ref/strip.jpg)
- [ ] bars grow in order
- [ ] value matches the source

#### Status
Spec only - recipe.json not built yet.

### 24.9 icon_criteria_row

**Use for:** A list of conditions / categories (who could vote, three reasons).

**Reference:** clip 21 at 7.2, 9.4, 12.0 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #0F0000 33%, #290506 28%, #430103 20%, #5C5555 10%

#### Beats (times from the original)
- 0.0 crowd cut-out at the bottom with a 2-line label
- 0.4 first icon badge drops in top-left (bounce)
- +1.5 s each next icon
- icons stay; slight drift

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| bg | dark red grunge | texture | 1920x1080 |
| crowd | b/w crowd cut-out, many people, front | Flow AI or archive cut-out | 3000 wide |
| icons | round badges 512: grad cap, tax paper, floating land chunk | Flow AI props on round bg | 512 |
| labels | white Montserrat 900 24 px under each | text |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
static

#### Sound
pop per icon + small whoosh

#### Checks (compare with ref/strip.jpg)
- [ ] each icon lands on its word
- [ ] 3-5 icons max

#### Status
Spec only - recipe.json not built yet.

### 24.10 party_vote_row

**Use for:** An election between parties / a vote.

**Reference:** clip 22 at 3.8, 6.0, 8.0, 12.8 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #646E71 36%, #141413 27%, #655A3D 23%, #3C3B33 8%

#### Beats (times from the original)
- 0.0 map behind blurs (blur 0 -> 18, 0.5 s)
- 0.3 roundels pop one by one (0.6 s apart)
- 2.0 ballot box under each
- 3.0 hands drop VOTE slips into each box on the beat
- 7.0 roundels fade, map unblurs

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| map | dark satellite + old province overlay | map | 4096 |
| roundels | 3 symbolic emblems + label text | drawn | 1024 |
| box | pink ballot box | Flow AI prop | 512 |
| hand | hand holding a vote slip | Flow AI cut-out | 512 |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
slow push in the map

#### Sound
pop per roundel, paper + tick per vote

#### Checks (compare with ref/strip.jpg)
- [ ] map is clearly blurred behind
- [ ] each vote on a beat

#### Status
Spec only - recipe.json not built yet.

### 24.11 nested_hierarchy

**Use for:** A plan / system with levels (state, group, union; local, district, national).

**Reference:** clip 24 at 0.2, 1.6, 4.6, 8.4, 12.9 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #010613 33%, #000105 31%, #030D1E 28%, #288326 3%

#### Beats (times from the original)
- 0.0 map pieces in groups, labels GROUP A/B/C
- 0.7 small scroll icons pop on each piece ('STATE LEVEL')
- 3.2 dashed rounded boxes draw around each group, bigger scroll 'GROUP LEVEL'
- 6.5 camera pulls out; one big dashed box around all + map + biggest scroll 'UNION LEVEL'
- 12.0 all fades except the map; red X + 'NO SINGLE GOVT'

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| bg | navy dark grunge #010613 | texture | 1920x1080 |
| pieces | provinces as add_geo regions, orange #F2A71B / green #3DBB2F | geo | vector |
| scroll | parchment scroll with seal icon | drawn PNG | 512 |
| boxes | white dashed 3 px rounded rects | shape dash [12,8] |  |
| chapter tag | '1.' cyan + 3 small caps lines top-left | text |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
pull-out at each level (z 1.0 -> 0.8 -> 0.62), 0.8 s ease_in_out

#### Sound
pop per scroll, pen scratch per dashed box, whoosh on pull-out

#### Checks (compare with ref/strip.jpg)
- [ ] each level is readable after pull-out
- [ ] boxes don't overlap labels
- [ ] official boundary on the full map

#### Status
Proven recipe: `recipe.json` (built, rendered, compared - see `proof.jpg`).

### 24.12 handshake_agreement

**Use for:** Two sides agree / a deal / a treaty.

**Reference:** clip 29 at 4.8, 5.8, 6.8, 9.8 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #141414 53%, #252524 36%, #E0DFE2 4%, #2E9330 3%

#### Beats (times from the original)
- 0.0 left roundel pops, 0.17 s later right roundel slides in
- 0.5 glowing title types ('AGREEMENT')
- 0.8 a paper with a pen flies through between them
- 1.4 two cut-out hands come from each roundel and meet (handshake)
- 4.5 title retypes ('DECISION')

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| bg | dark grid #141414 | texture |  |
| roundels | 2 symbolic emblems + white name pill | drawn | 1024 |
| hands | b/w forearms shaking hands, split into left and right halves | Flow AI cut-out | 2048 wide |
| paper | agreement sheets + pen | Flow AI prop | 1024 |
| title | Montserrat 900 60 px #FFD36B deep_glow | text |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
static, slight push

#### Sound
whoosh on the paper, soft impact on the handshake

#### Checks (compare with ref/strip.jpg)
- [ ] hands meet exactly in the middle
- [ ] title glow not blown out

#### Status
Spec only - recipe.json not built yet.

### 24.13 tv_wall_keyword

**Use for:** News / reports / 'everyone was talking about it'.

**Reference:** clip 29 at 0.2, 1.6, 3.4 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #060403 30%, #16100D 27%, #2D241F 20%, #574B42 14%

#### Beats (times from the original)
- 0.0 wall of old CRT TVs, centre TV plays archive footage
- 0.5 glowing keyword appears inside the screen with glitch
- 2.0 keyword changes
- 3.3 camera pushes INTO the TV screen -> next scene

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| plate | wall of stacked vintage CRT TVs, dark room, centre TV empty screen | Flow plate | 2752x1536 |
| footage | real archive film in the screen (corner pin) | archive | 720p+ |
| keyword | Montserrat 800 #FFD36B glow + chromatic | text |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
push into the screen 1 -> 4x in 0.5 s ease_in, radial blur 25

#### Sound
TV static, whoosh on push

#### Checks (compare with ref/strip.jpg)
- [ ] footage sits inside the screen corners
- [ ] push lands on the next scene with no black

#### Status
Spec only - recipe.json not built yet.

### 24.14 sequential_map_fill

**Use for:** A list of places named one after another.

**Reference:** clip 32 at 0.3, 7.9, 9.4, 12.6 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #D8D1C7 41%, #BAB4A5 28%, #536055 17%, #A29E56 9%

#### Beats (times from the original)
- 0.0 shaded-relief map with labels
- 2.5 zoom out to Asia (context) 1.5 s
- 4.5 dive back in
- 7.5 first province: ghost fill 0.2 s then solid green, label tag pops
- +0.8-1.2 s per next province, synced to each name

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| map | Natural Earth shaded relief, light #D8D1C7, water #536055 | map tiles | 4096 |
| regions | add_geo provinces, green #2EAD32, 85 % | geo | vector |
| tags | small white rect + black 12 px caps | text |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
zoom out/in on geo_zoom; slight drift 1 %/s

#### Sound
soft pop per fill

#### Checks (compare with ref/strip.jpg)
- [ ] fill lands on the spoken name
- [ ] labels never overlap
- [ ] official boundary

#### Status
Proven recipe: `recipe.json` (built, rendered, compared - see `proof.jpg`).

### 24.15 neon_border_draw

**Use for:** A new border is drawn / a line is decided.

**Reference:** clip 35 at 0.1, 0.9, 1.6 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #E4DFC3 29%, #88B283 26%, #CE718D 17%, #1A1107 14%

#### Beats (times from the original)
- 0.0 old district map on screen
- 0.0-2.0 neon green line draws along the border with a bright spark at the tip
- 2.2 map tears away

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| map | real old district map scan, colourised zones | Commons | 3000 |
| line | green #7CFF6B 6 px + glow, white core 2 px | path trim |  |
| spark | small white glow dot | shape |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
slow push 100 -> 106 %

#### Sound
electric riser under the draw, zap at the end

#### Checks (compare with ref/strip.jpg)
- [ ] line follows the real border
- [ ] spark sits on the line tip

#### Status
Spec only - recipe.json not built yet.

### 24.16 flag_in_shape_split

**Use for:** Two countries are born / split.

**Reference:** clip 37 at 6.4, 7.2, 8.0 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #070D12 33%, #665848 26%, #3C3B2C 21%, #4F071E 13%

#### Beats (times from the original)
- 0.0 one land shape with a waving flag inside
- 0.8 shape splits: the other country's flag takes its parts
- 1.6 pieces drift apart; portraits rise under each

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| bg | dark grunge #070D12 | texture |  |
| shapes | country outlines (single path) as track mattes | geo |  |
| flags | waving cloth flag video/images | library fx | 1920 |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
slight push

#### Sound
paper tear + whoosh on split

#### Checks (compare with ref/strip.jpg)
- [ ] no province cracks inside shapes
- [ ] official boundary

#### Status
Spec only - recipe.json not built yet.

### 24.17 map_on_desk

**Use for:** A plan / map / document being made or handed over.

**Reference:** clip 35 at 3.2, 4.4, 5.4, 6.6 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #533933 36%, #634640 33%, #C3C2C5 12%, #725B58 9%

#### Beats (times from the original)
- 0.0 old map tears away -> top-down desk (0.3 s)
- 1.2 parchment with the map slides in from the right and settles with a small rotation
- 2.4 camera dives into the parchment map -> full map scene

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| desk | top-down dark wooden desk, cup, glasses, notebook, plant at the edges, empty centre | Flow plate | 4096 |
| parchment | torn-edge old parchment, empty | Flow prop | 2048 |
| map | partition map image on the parchment (multiply) | map render |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
dive: 1 -> 5x in 0.6 s ease_in + radial blur

#### Sound
paper slide, whoosh on dive

#### Checks (compare with ref/strip.jpg)
- [ ] centre of desk empty
- [ ] parchment shadow on the desk

#### Status
Spec only - recipe.json not built yet.

### 24.18 source_stack

**Use for:** Many sources say the same thing.

**Reference:** clip 27 at 10.8, 11.5, 12.2, 12.9 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #E2E1DE 48%, #B7AEA7 18%, #552719 13%, #726050 10%

#### Beats (times from the original)
- 4 cards, 0.7 s each
- each card: blurred-in (blur 20 -> 0, 0.2 s), vignette edges, title highlight wipes yellow

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| cards | page renders of real articles, title line only readable | page render | 2400x1600 |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
each card slight push 100 -> 104 %

#### Sound
shutter/click per card

#### Checks (compare with ref/strip.jpg)
- [ ] every title is a real source
- [ ] highlight on the exact words

#### Status
Spec only - recipe.json not built yet.

### 24.19 newspaper_markup

**Use for:** A fact from a newspaper / article (proof).

**Reference:** clip 27 at 0.4, 1.5, 8.6, 9.9 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #E2E0DE 41%, #463B2D 28%, #BAB7B4 15%, #827A71 9%

#### Beats (times from the original)
- 0.0 page on desk, slow push
- 0.7 red pen circle on a name
- 1.4 yellow highlighter sentence by sentence (0.5 s each)
- after cut: second page tilted; big red ink circle around its photo; headline highlight + red block on a key word

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| page | newspaper layout with headline, archive photo, columns | real scan or newsprint render | 2400 |
| pen | red #E01818 hand-drawn ellipse path | path trim |  |
| highlight | #F5E400 multiply rect | shape |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
slow push to the marked line (z 1 -> 1.4)

#### Sound
pen scratch, marker squeak per stroke, paper on enter

#### Checks (compare with ref/strip.jpg)
- [ ] marked words are exactly covered
- [ ] page text readable at push

#### Status
Proven recipe: `recipe.json` (built, rendered, compared - see `proof.jpg`).

### 24.20 burn_through

**Use for:** Violence / destruction / a turn to tragedy.

**Reference:** clip 39 at 6.6, 8.6, 9.6, 12.4 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #D6D0BF 27%, #A2392B 24%, #A69C8A 16%, #482A26 16%

#### Beats (times from the original)
- 0.0 archive photo (sepia) with ink-bleed edge
- 1.0 a hole burns from the bottom (orange burning edge) 2 s
- 3.0 red duotone layer under it fully shows
- 4.0 torn-paper window opens showing the next b/w photo

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| photos | real archive photos (trains, camps) | Commons | 2400 |
| red layer | same/other photo duotone #A2392B | effect |  |
| burn | fx burn edge (burn_edge effect) | effect |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
slow push 100->110 %

#### Sound
fire crackle, low boom when the hole opens

#### Checks (compare with ref/strip.jpg)
- [ ] burn edge glows orange
- [ ] no black hole frames

#### Status
Spec only - recipe.json not built yet.

### 24.21 text_window_title

**Use for:** A big date / a title word / chapter start.

**Reference:** clip 36 at 0.1, 5.0, 5.4, 5.8 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #4F4C4C 32%, #7E7D7A 25%, #1B1819 21%, #E7F70E 16%

#### Beats (times from the original)
- 0.0 giant word full frame, footage inside the letters
- 0.2 camera flies through a letter with a white flash
- 0.4 lands on footage with a 2-line date ('15 AUG' white / '1947' yellow)

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| word | Montserrat/Oswald 900 condensed, 600 px | text as track matte |  |
| footage | archive film | archive |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
fly-through 1 -> 8x in 0.4 s ease_in

#### Sound
whoosh + braam on landing

#### Checks (compare with ref/strip.jpg)
- [ ] letters readable before the fly-through
- [ ] flash not pure white for long (<3 frames)

#### Status
Spec only - recipe.json not built yet.

### 24.22 decode_caption

**Use for:** Naming the horror in a few words (riots, killing).

**Reference:** clip 39 at 0.3, 2.2, 4.4, 5.2 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #1F161C 40%, #9F271C 18%, #514648 16%, #581817 13%

#### Beats (times from the original)
- caption decodes through random letters in 0.4 s, holds, fades

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| caption | Montserrat 700 32 px white, 2 lines, lower third | text decode |  |
| plate | archive or AI scene with fire at the bottom | plate + fx_fire |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
slow push

#### Sound
glitch tick during decode

#### Checks (compare with ref/strip.jpg)
- [ ] 2-3 words only
- [ ] readable on the background

#### Status
Spec only - recipe.json not built yet.

### 24.23 crown_power

**Use for:** Someone gets power / becomes head of state.

**Reference:** clip 38 at 8.6, 9.6, 10.7 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #161111 59%, #36342A 18%, #6E5C54 8%, #B28F7A 7%

#### Beats (times from the original)
- 0.0 bg swaps to dark-red grunge
- 0.2 portrait rises
- 0.6 gold crown drops above the head and bobs
- 1.0 flag-map left, source text right with red highlight

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| portrait | colourised archive cut-out | Commons | face >=400 |
| crown | gold crown with red gems, soft glow | Flow prop | 1024 |
| bg | dark red grunge with paint strokes | texture |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
slight push

#### Sound
ding on crown, paper on source

#### Checks (compare with ref/strip.jpg)
- [ ] crown above the head, not touching
- [ ] source names the office

#### Status
Spec only - recipe.json not built yet.

### 24.24 bulb_ideology

**Use for:** An idea / ideology / belief (secular, nationalism).

**Reference:** clip 19 at 1.6, 2.9, 4.3, 5.8 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #050505 45%, #BCB081 18%, #867F79 17%, #53484C 14%

#### Beats (times from the original)
- 0.0 camera flies into a gallery of gold frames
- 0.5 inside one frame: a lit bulb with a silhouette with raised fist
- 1.3 symbols pop around the bulb
- 2.0 a curved word on the bulb
- 4.0 red hand circle on one symbol

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| frames | ornate gold picture frames, black wall | Flow props | 1536 |
| bulb | glowing yellow bulb | drawn | 1536 |
| silhouette | man with raised fist, black | drawn | 512 |
| symbols | white religious symbols | drawn icons | 256 |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
push through frames (z 1 -> 2.6 in 2 s), side frames pass the lens

#### Sound
whoosh per frame, pop per symbol, pen on circle

#### Checks (compare with ref/strip.jpg)
- [ ] one coloured element only (the circled symbol)
- [ ] word fits the bulb curve

#### Status
Spec only - recipe.json not built yet.

### 24.25 dot_grid_share

**Use for:** A share / percentage of people.

**Reference:** clip 12 at 8.6, 10.5, 12.2 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #2C1328 66%, #2F132A 22%, #2A1126 9%, #6D5669 0%

#### Beats (times from the original)
- 0.0 dots fill row by row (white)
- 2.0 groups colour row by row (green etc.)
- caption types 'Total people: 100 / X: 60'

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| dots | circle shapes grid 20x5 | shape |  |
| bg | dark purple #2C1328 | solid + grain |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
static

#### Sound
tick per row

#### Checks (compare with ref/strip.jpg)
- [ ] counts match the percentage
- [ ] caption readable

#### Status
Spec only - recipe.json not built yet.

### 24.26 timeline_bar

**Use for:** A year in a period (when in history).

**Reference:** clip 8 at 0.3, 2.0, 3.6 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #5B4C2F 29%, #393121 23%, #0D0A07 19%, #8E7649 16%

#### Beats (times from the original)
- 0.0 ruler with decades at the bottom
- 0.3 marker slides to the year, red year tag pops above it
- background scene behind (AI period scene)

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| ruler | white 2 px line + ticks + decade labels | shape+text |  |
| tag | red rounded rect + white year | shape+text |  |
| plate | period scene | Flow plate | 2752 |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
slow truck

#### Sound
tick per decade passed, pop on the tag

#### Checks (compare with ref/strip.jpg)
- [ ] year on the correct tick

#### Status
Spec only - recipe.json not built yet.

### 24.27 person_pins_on_map

**Use for:** People / leaders in many places.

**Reference:** clip 22 at 11.4, 12.4, 13.6 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #69747B 31%, #101010 22%, #726441 18%, #484948 16%

#### Beats (times from the original)
- pins pop one by one (0.15 s apart) across regions

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| pin | black head silhouette in a white circle with a small tail | drawn | 256 |
| map | dark satellite + regions | map | 4096 |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
slow push

#### Sound
pop per pin (vary pitch)

#### Checks (compare with ref/strip.jpg)
- [ ] pins inside the right regions

#### Status
Spec only - recipe.json not built yet.

### 24.28 ship_route_title

**Use for:** Arrival from far away (British came by sea).

**Reference:** clip 1 at 0.3, 2.2, 4.0, 6.2 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #0E0B13 51%, #B7B5B7 17%, #7F787B 11%, #2D242B 11%

#### Beats (times from the original)
- 0.0 distressed title
- 1.5 ships sail across a stylised map with wake trails
- 3.0 'BRITISH INDIA' label with flag letters

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| ships | old sailing ships, 3/4 view | Flow prop | 1536 |
| map | stylised flat map (teal sea, ochre land) | map render | 4096 |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
track the ships

#### Sound
sea + whoosh

#### Checks (compare with ref/strip.jpg)
- [ ] ships move along the sea, not land

#### Status
Spec only - recipe.json not built yet.

### 24.29 right_or_wrong_question

**Use for:** A question for the viewer / doubt.

**Reference:** clip 2 at 2.0, 5.8, 10.8 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #9B8956 40%, #6F571A 25%, #986E12 25%, #162B0C 5%

#### Beats (times from the original)
- map with border
- 'IS IT RIGHT?' green and 'OR WRONG?' red pop on opposite sides
- big 3D pink '?' drops at the end

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| map | shaded old-style map | map |  |
| ? | 3D question mark pink #D03A62 | drawn/3D text |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
slow zoom out

#### Sound
pop + ding on '?'

#### Checks (compare with ref/strip.jpg)
- [ ] words don't cover the border

#### Status
Spec only - recipe.json not built yet.

### 24.30 portrait_collage_names

**Use for:** Several leaders of one side.

**Reference:** clip 3 at 0.5, 4.3, 7.9, 10.0 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #0D0707 36%, #211516 31%, #3F2626 17%, #916D50 9%

#### Beats (times from the original)
- layers of colour cut-outs enter one by one with names, over a flag-map bg

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| portraits | colourised archive cut-outs | Commons | face >=400 |
| names | white Montserrat 900 + dark shadow | text |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
slow push; each new portrait from a different side

#### Sound
whoosh per person

#### Checks (compare with ref/strip.jpg)
- [ ] names on the right person
- [ ] faces never cut by the frame edge

#### Status
Spec only - recipe.json not built yet.

### 24.31 photo_card_on_map

**Use for:** A real building / place in a city.

**Reference:** clip 6 at 0.2, 2.2, 3.6, 5.0 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #565758 28%, #737474 25%, #101010 21%, #213654 15%

#### Beats (times from the original)
- map dives to the city
- rounded photo card pops at the point
- then enters the room (next plate)

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| card | real photo, rounded corners 24, white edge | Commons | 1600 |
| map | satellite | map |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
dive (geo_zoom) then push into the card

#### Sound
whoosh on dive, pop on card

#### Checks (compare with ref/strip.jpg)
- [ ] card pointer on the right place

#### Status
Spec only - recipe.json not built yet.

### 24.32 backlit_door_reveal

**Use for:** Birth / early life / a person's origin.

**Reference:** clip 7 at 0.2, 1.6, 3.6, 6.4 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #060203 34%, #150C0C 24%, #322823 17%, #5F6548 12%

#### Beats (times from the original)
- silhouette at a lit doorway
- name in big green/yellow letters around the silhouette
- date pops in green

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| plate | old room with a bright open door, a silhouette in it | Flow plate | 2752 |
| text | Montserrat 900 yellow/green | text |  |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
slow push to the door

#### Sound
soft riser, hit on the name

#### Checks (compare with ref/strip.jpg)
- [ ] text does not cover the silhouette's head

#### Status
Spec only - recipe.json not built yet.

### 24.33 split_province

**Use for:** A province divided into two.

**Reference:** clip 9 at 1.4, 3.6, 6.4, 10.8 s - see `ref/strip.jpg` (look at it before building).

**Colours seen in the original:** #C6CDB4 42%, #B03236 21%, #237C9D 16%, #1F8AA9 10%

#### Beats (times from the original)
- province glows on a dark map
- two majority/minority cut-outs with labels
- province splits: halves drift apart and recolour (blue/green)
- source card curls in

#### Assets
| Part | What it looks like | Source | Size |
|---|---|---|---|
| map | dark map | map |  |
| halves | 2 add_geo shapes | geo |  |
| people | faceless cut-outs with label pills | Flow AI | 1536 |

All other quality rules: `../ASSET_STANDARDS.md`.

#### Camera
dive to the province, then pull back on the split

#### Sound
tear on split, paper on source

#### Checks (compare with ref/strip.jpg)
- [ ] halves meet exactly before splitting
- [ ] official boundary

#### Status
Spec only - recipe.json not built yet.

---

## Appendix A: catalogues

Generated from the Dart source of win-41 (effects, components, transitions) and from the running app (templates). The live lists are `list_effects`, `list_components`, `list_transitions` (op) and `list_templates`.

### A.1 Effects (71) — `add_effect {layer, effect, id?, params?}`

Every effect, its category and every parameter with default and range (extracted from `lib/core/model/effects_catalog.dart`). Choice parameters accept the name (e.g. `kind: "snow"`). Animate any parameter with `set_effect_param {..., time}` or `set_keyframe {target, effect, prop: <param>, time, value}`.

| Effect id | Label | Category | Parameters |
|---|---|---|---|
| `blur` | Gaussian Blur | blur | `amount` (Blurriness; default 10; 0..100) |
| `color` | Color Adjust | color | `brightness` (Brightness; default 0; -100..100)<br>`contrast` (Contrast; default 0; -100..100)<br>`saturation` (Saturation; default 0; -100..100) |
| `tint` | Tint | color | `color` (Color (R,G,B); default 255, 170, 80; 0..255; colour (R,G,B) or "#RRGGBB")<br>`amount` (Amount; default 50; 0..100) |
| `vignette` | Vignette | stylize | `amount` (Amount; default 60; 0..100)<br>`size` (Size; default 60; 0..100) |
| `glow` | Glow | stylize | `amount` (Intensity; default 50; 0..100)<br>`radius` (Radius; default 20; 1..100) |
| `deep_glow` | Deep Glow | stylize | `amount` (Intensity; default 80; 0..200)<br>`radius` (Radius; default 40; 1..200)<br>`threshold` (Threshold; default 45; 0..95)<br>`spread` (Spread; default 50; 0..100)<br>`aspect` (Aspect Ratio %; default 100; 10..400)<br>`chromatic` (Chromatic Aberration; default 0; 0..100)<br>`tint` (Tint; default 255, 255, 255; 0..255; colour (R,G,B) or "#RRGGBB") |
| `aura` | Glow Behind | atmosphere | `color` (Color; default 216, 106, 18; 0..255; colour (R,G,B) or "#RRGGBB")<br>`amount` (Strength; default 60; 0..100)<br>`size` (Size %; default 100; 20..400)<br>`x` (Sideways %; default 10; -100..100)<br>`y` (Down %; default 8; -100..100)<br>`rim` (Light on the edge; default 70; 0..100)<br>`rim_color` (Edge color; default 255, 178, 87; 0..255; colour (R,G,B) or "#RRGGBB")<br>`breathe` (Breathing; default 6; 0..40)<br>`grow` (Grows in (s); default 0.8; 0..5) |
| `edge_light` | Light Round The Edge | atmosphere | `color` (Color; default 255, 196, 92; 0..255; colour (R,G,B) or "#RRGGBB")<br>`width` (Width; default 5; 1..40)<br>`speed` (Rounds per second; default 0.35; -3..3)<br>`length` (Length %; default 22; 2..100)<br>`glow` (Glow; default 60; 0..100)<br>`base` (Faint full outline; default 12; 0..100) |
| `grain` | Film Grain | stylize | `amount` (Amount; default 25; 0..100)<br>`size` (Size; default 2; 1..8) |
| `light_leak` | Light Leak | atmosphere | `amount` (Amount; default 45; 0..100)<br>`speed` (Speed; default 1; 0..5) |
| `gradient` | Gradient Overlay | stylize | `amount` (Darken bottom; default 60; 0..100)<br>`top` (Darken top; default 0; 0..100) |
| `letterbox` | Letterbox | stylize | `amount` (Bar size %; default 12; 0..40) |
| `outline` | Outline Stroke | stylize | `width` (Width; default 8; 0..60)<br>`color` (Color (R,G,B); default 255, 214, 0; 0..255; colour (R,G,B) or "#RRGGBB") |
| `shadow` | Drop Shadow | stylize | `distance` (Distance; default 14; 0..200)<br>`angle` (Angle; default 60; 0..360)<br>`blur` (Softness; default 12; 0..80)<br>`opacity` (Opacity; default 55; 0..100) |
| `dust` | Dust Particles | atmosphere | `amount` (Amount; default 40; 0..100)<br>`size` (Size; default 2; 0.5..8) |
| `shatter` | Shatter | reveal | `progress` (Progress; default 0; 0..100)<br>`color` (Shard color (R,G,B); default 255, 200, 40; 0..255; colour (R,G,B) or "#RRGGBB") |
| `paper` | Paper Texture | stylize | `amount` (Amount; default 60; 0..100) |
| `grunge` | Grunge Texture | stylize | `amount` (Amount; default 60; 0..100) |
| `flicker` | Light Flicker | atmosphere | `amount` (Amount; default 30; 0..100) |
| `silhouette` | Silhouette Fill | color | `color` (Color; default 255, 193, 7; 0..255; colour (R,G,B) or "#RRGGBB")<br>`glow` (Glow; default 40; 0..100) |
| `mono` | Black & White | color | `amount` (Amount; default 100; 0..100) |
| `duotone` | Duotone | color | `dark` (Dark color; default 0, 0, 0; 0..255; colour (R,G,B) or "#RRGGBB")<br>`light` (Light color; default 255, 32, 32; 0..255; colour (R,G,B) or "#RRGGBB")<br>`amount` (Amount; default 100; 0..100) |
| `edge_blur` | Edge Blur (tilt-shift) | blur | `amount` (Amount; default 50; 0..100) |
| `motion_blur` | Motion Blur | blur | `amount` (Shutter; default 50; 0..100) |
| `curve` | Curve (curved screen) | distort | `bend` (Bend; default 35; -100..100) |
| `sway` | Wind Sway | distort | `amount` (Amount; default 30; 0..100)<br>`speed` (Speed; default 1; 0..5) |
| `flag_wave` | Waving Flag | distort | `wave` (Wave; default 45; 0..100)<br>`folds` (Folds; default 3; 0.5..10)<br>`speed` (Wind speed; default 1; 0..5)<br>`light` (Fold light; default 60; 0..100)<br>`hold` (Held; default 0; 0..1; free / pole on the left) |
| `glass_frame` | Glass Frame | stylize | `thickness` (Thickness; default 18; 0..120)<br>`gloss` (Gloss; default 60; 0..100) |
| `torn_edge` | Torn Paper Edge | stylize | — |
| `particles` | Particles | atmosphere | `kind` (Kind; default 0; 0..13; choices: confetti, leaves, stars, rain, snow, smoke, dust, bokeh, streaks, birds, clouds, debris, snow_spray, ice)<br>`amount` (Amount; default 50; 0..100)<br>`speed` (Speed; default 1; 0..5)<br>`color` (Color; default 255, 255, 255; 0..255; colour (R,G,B) or "#RRGGBB")<br>`direction` (Direction °; default 0; -180..180) |
| `light_rays` | Light Rays | atmosphere | `angle` (Angle; default 60; 0..360)<br>`amount` (Amount; default 50; 0..100)<br>`color` (Color; default 255, 230, 170; 0..255; colour (R,G,B) or "#RRGGBB") |
| `reveal` | Reveal Mask | stylize | — |
| `flash` | Flash | reveal | `amount` (Amount; default 0; 0..100)<br>`color` (Color; default 255, 255, 255; 0..255; colour (R,G,B) or "#RRGGBB") |
| `glitch` | Glitch | reveal | `amount` (Amount; default 50; 0..100) |
| `chroma_key` | Green Screen (Chroma Key) | stylize | `color` (Key color; default 0, 177, 64; 0..255; colour (R,G,B) or "#RRGGBB")<br>`tolerance` (Tolerance; default 50; 0..100)<br>`softness` (Edge softness; default 20; 0..100)<br>`spill` (Spill suppression; default 50; 0..100)<br>`choke` (Choke (− grow / + shrink); default 0; -50..50)<br>`contrast` (Matte contrast; default 0; 0..100) |
| `burn_edge` | Burn Away | reveal | `progress` (Progress; default 0; 0..100)<br>`cx` (Start X %; default 50; 0..100)<br>`cy` (Start Y %; default 50; 0..100)<br>`color` (Glow color; default 255, 140, 40; 0..255; colour (R,G,B) or "#RRGGBB")<br>`embers` (Embers; default 60; 0..100) |
| `page_curl` | Page Curl | reveal | `progress` (Progress; default 0; 0..100)<br>`angle` (Direction °; default 200; 0..360)<br>`shadow` (Shadow; default 60; 0..100)<br>`back` (Back of page; default 238, 230, 214; 0..255; colour (R,G,B) or "#RRGGBB") |
| `contact_shadow` | Contact Shadow | stylize | `opacity` (Opacity; default 55; 0..100)<br>`softness` (Softness; default 50; 0..100)<br>`length` (Length; default 50; 0..100)<br>`angle` (Light direction °; default 120; 0..360)<br>`color` (Color; default 12, 10, 8; 0..255; colour (R,G,B) or "#RRGGBB")<br>`cast` (Cast shadow; default 0; 0..100)<br>`x0` (Feet left %; default 25; 0..100)<br>`x1` (Feet right %; default 75; 0..100)<br>`bottom` (Feet line %; default 100; 0..100) |
| `grade` | Colour Grade (lift/gain) | color | `lift` (Lift (R,G,B) %; default 0, 0, 0; -50..50)<br>`gain` (Gain (R,G,B) %; default 100, 100, 100; 0..200)<br>`saturation` (Saturation; default 0; -100..100)<br>`contrast` (Contrast; default 0; -100..100)<br>`amount` (Amount; default 100; 0..100) |
| `haze` | Atmospheric Haze | atmosphere | `amount` (Amount; default 25; 0..100)<br>`color` (Haze color; default 196, 210, 224; 0..255; colour (R,G,B) or "#RRGGBB") |
| `light_wrap` | Light Wrap | color | `amount` (Amount; default 40; 0..100)<br>`width` (Width; default 12; 1..80)<br>`color` (Light color; default 255, 236, 210; 0..255; colour (R,G,B) or "#RRGGBB") |
| `bloom` | Bloom | stylize | `threshold` (Threshold; default 70; 0..100)<br>`amount` (Amount; default 40; 0..100)<br>`radius` (Radius; default 30; 1..120) |
| `halation` | Film Halation | stylize | `amount` (Amount; default 35; 0..100)<br>`radius` (Radius; default 18; 1..80)<br>`threshold` (Threshold; default 72; 0..100) |
| `chromatic_aberration` | Chromatic Aberration | distort | `amount` (Amount; default 25; 0..100) |
| `lens_distortion` | Lens Distortion | distort | `amount` (Amount (+ barrel / − pincushion); default 20; -100..100) |
| `gate_weave` | Film Gate Weave | atmosphere | `amount` (Weave; default 30; 0..100)<br>`flicker` (Flicker; default 25; 0..100) |
| `map_texture` | Map Texture (satellite) | stylize | `amount` (Opacity; default 100; 0..100) |
| `burst` | Debris / Powder Burst | reveal | `kind` (Kind; default 0; 0..7; choices: snow, dust, sand, ash, ice, glass, cloud, leaves)<br>`origin` (From; default 0; 0..8; choices: right, left, center, top, bottom, top_left, top_right, bottom_left, bottom_right)<br>`density` (Density; default 80; 0..100)<br>`color` (Color; default 255, 255, 255; 0..255; colour (R,G,B) or "#RRGGBB")<br>`cut` (Full cover at (s after layer start); default 0.4; 0..30)<br>`rise` (Burst time (s); default 0.3; 0.02..5)<br>`hold` (Full cover (s); default 0.08; 0..2)<br>`clear` (Clearing (s); default 0.25; 0.02..5)<br>`linger` (Flakes linger (s); default 0.3; 0..5)<br>`pre_roll` (Sparse lead-in (s); default 0; 0..5)<br>`cover` (Peak cover; default 100; 0..100) |
| `radial_blur` | Radial (Zoom) Blur | blur | `amount` (Amount; default 0; 0..100)<br>`cx` (Center X %; default 50; 0..100)<br>`cy` (Center Y %; default 50; 0..100) |
| `holes` | Burn Holes | reveal | `progress` (Progress; default 0; 0..100)<br>`count` (Holes; default 45; 5..120)<br>`size` (Largest hole % of width; default 10; 1..40)<br>`rim` (Rim color; default 96, 50, 18; 0..255; colour (R,G,B) or "#RRGGBB") |
| `frost` | Frost Crystals | stylize | `progress` (Progress; default 0; 0..100) |
| `cracks` | Cracks | reveal | `progress` (Progress; default 0; 0..100)<br>`cx` (Impact X %; default 55; 0..100)<br>`cy` (Impact Y %; default 45; 0..100)<br>`color` (Color; default 235, 245, 255; 0..255; colour (R,G,B) or "#RRGGBB") |
| `threshold` | Threshold (B&W) | color | `level` (Level; default 50; 0..100)<br>`softness` (Softness; default 10; 0..100)<br>`amount` (Amount; default 100; 0..100) |
| `red_paint` | Red Paint Strokes | stylize | `amount` (Amount; default 70; 0..100)<br>`color` (Color; default 200, 16, 26; 0..255; colour (R,G,B) or "#RRGGBB") |
| `lightning` | Lightning | atmosphere | `flash` (Sky flash; default 0; 0..100)<br>`bolt` (Bolt; default 0; 0..100)<br>`x` (Bolt X %; default 62; 0..100)<br>`variant` (Bolt shape; default 0; 0..99)<br>`color` (Color; default 221, 230, 255; 0..255; colour (R,G,B) or "#RRGGBB") |
| `slices` | Slice Bands | reveal | `progress` (Progress; default 100; 0..100)<br>`bands` (Bands; default 4; 2..12)<br>`stagger` (Stagger; default 30; 0..100) |
| `slant_wipe` | Slant Wipe | stylize | `progress` (Progress; default 100; 0..100)<br>`angle` (Slant °; default 10; -45..45) |
| `slide_mount` | Slide Mount (35 mm) | stylize | `color` (Mount color; default 236, 228, 206; 0..255; colour (R,G,B) or "#RRGGBB")<br>`print` (Print color; default 200, 40, 140; 0..255; colour (R,G,B) or "#RRGGBB")<br>`window` (Window % of the mount; default 78; 30..95)<br>`number` (Frame number; default 12; 0..99) |
| `puff` | Cartoon Puff | reveal | `amount` (Size; default 100; 0..200)<br>`color` (Color; default 255, 255, 255; 0..255; colour (R,G,B) or "#RRGGBB") |
| `disintegrate` | Disintegrate (pixel break-up) | reveal | `progress` (Progress; default 0; 0..100)<br>`size` (Block size px; default 14; 2..120)<br>`drift` (Drift; default 50; 0..100) |
| `curves` | Curves (master + RGB) | color | `master` (Master: output at 0 / 25 / 50 / 75 / 100 %; default 0, 25, 50, 75, 100; 0..100)<br>`red` (Red: output at 0 / 25 / 50 / 75 / 100 %; default 0, 25, 50, 75, 100; 0..100)<br>`green` (Green: output at 0 / 25 / 50 / 75 / 100 %; default 0, 25, 50, 75, 100; 0..100)<br>`blue` (Blue: output at 0 / 25 / 50 / 75 / 100 %; default 0, 25, 50, 75, 100; 0..100)<br>`amount` (Amount; default 100; 0..100) |
| `color_keep` | Colour Keep (one hue, rest B&W) | color | `color` (Hue to keep; default 214, 30, 36; 0..255; colour (R,G,B) or "#RRGGBB")<br>`tolerance` (Hue range °; default 28; 5..80)<br>`softness` (Softness; default 35; 0..100)<br>`boost` (Kept colour boost; default 15; 0..100)<br>`amount` (Amount; default 100; 0..100) |
| `tv_scan` | TV Scan Lines (CRT) | stylize | `lines` (Line darkness; default 35; 0..100)<br>`pitch` (Line pitch px; default 4; 2..24)<br>`split` (RGB split; default 20; 0..100)<br>`roll` (Roll bar; default 30; 0..100)<br>`speed` (Roll speed; default 1; 0..5) |
| `dust_scratches` | Film Dust & Scratches | atmosphere | `dust` (Dust; default 40; 0..100)<br>`hairs` (Hairs; default 25; 0..100)<br>`scratches` (Scratches; default 30; 0..100)<br>`color` (Light speck color; default 240, 234, 220; 0..255; colour (R,G,B) or "#RRGGBB")<br>`fps` (Film frames per second; default 12; 1..30) |
| `halftone` | Halftone (print dots) | stylize | `size` (Dot cell px; default 10; 3..80)<br>`angle` (Screen angle °; default 45; 0..90)<br>`sharpness` (Dot sharpness; default 70; 0..100)<br>`ink` (Ink; default 22, 20, 18; 0..255; colour (R,G,B) or "#RRGGBB")<br>`paper` (Paper; default 240, 232, 214; 0..255; colour (R,G,B) or "#RRGGBB")<br>`amount` (Amount; default 100; 0..100) |
| `burnt_edges` | Burnt Parchment Edges | stylize | `amount` (Burn depth; default 45; 0..100)<br>`roughness` (Roughness; default 60; 0..100)<br>`char` (Charring; default 70; 0..100)<br>`color` (Scorch color; default 70, 38, 14; 0..255; colour (R,G,B) or "#RRGGBB")<br>`variant` (Variation; default 0; 0..99) |
| `inner_shadow` | Inner Shadow | stylize | `distance` (Distance; default 8; 0..200)<br>`angle` (Angle; default 60; 0..360)<br>`blur` (Softness; default 10; 0..80)<br>`opacity` (Opacity; default 60; 0..100)<br>`color` (Color; default 0, 0, 0; 0..255; colour (R,G,B) or "#RRGGBB") |
| `bevel` | Bevel (raised edge) | stylize | `depth` (Depth; default 6; 0..60)<br>`softness` (Softness; default 4; 0..40)<br>`angle` (Light travels toward °; default 60; 0..360)<br>`highlight` (Highlight; default 55; 0..100)<br>`shadow` (Shadow; default 55; 0..100) |
| `brush_reveal` | Brush Stroke Reveal | reveal | `progress` (Progress; default 100; 0..100)<br>`strokes` (Strokes; default 3; 2..6)<br>`angle` (Direction °; default 0; 0..360)<br>`roughness` (Rough edges; default 60; 0..100) |
| `shape_reveal` | Shape Reveal (circle / bubble) | stylize | `progress` (Progress; default 100; 0..100) |
| `cloud_bank` | Cloud Bank (parting) | stylize | `open` (Open; default 0; 0..100) |

### A.2 Components (95) — `add_component {type, id?, start?, duration?, ...fields}`

Every component type (from `Components.types`). Fields for each are in the component chapter and in `get_command_spec`. A component is a group: null layer `<id>_g` plus children `<id>_<part>`; move/scale/fade the group.

| Type | Label |
|---|---|
| `source_card` | Source Card |
| `lower_third` | Source Line |
| `badge` | Badge |
| `photo_card` | Photo Card |
| `pin` | Pin + Label |
| `route_arrow` | Route Arrow |
| `speech_bubble` | Speech Bubble |
| `cta` | Subscribe Pop-up |
| `timeline` | Timeline |
| `counter` | Number Counter |
| `glow_word` | Glow Word |
| `map` | World Map |
| `map_pin` | Map Pin |
| `map_route` | Map Route |
| `tv_frame` | TV Frame |
| `name_tag` | Name Tag |
| `character_label` | Character Label |
| `arrow_callout` | Arrow Callout |
| `censor_bar` | Censor Bar |
| `plaque` | Plaque / Gravestone |
| `poster` | Vintage Poster |
| `glass_screen` | Glass Screen |
| `title_slam` | Title Slam Intro |
| `foreground_wipe` | Foreground Wipe |
| `icon_stream` | Icon Stream |
| `icon_badge` | Icon Badge |
| `scanner` | Scanner Beam |
| `silhouette_crowd` | Silhouette Crowd |
| `number_tiles` | Rolling Tiles |
| `date_title` | Date Title |
| `article` | Article Highlight |
| `room` | 3D Room |
| `board` | Curved Board |
| `needle_pin` | Needle Pin |
| `avatar_pin` | Avatar Pin |
| `map_fly` | Map Fly A→B |
| `route_follow` | Route Follow |
| `circle_mark` | Circle Mark |
| `inset_circle` | Inset Circle |
| `book` | Book Reveal |
| `note_card` | Note Card |
| `list_card` | List Card |
| `handwrite_card` | Handwritten Note |
| `quote_hole` | Quote Card (Torn Hole) |
| `source_tag` | Source Tag |
| `photo_wall` | Photo Wall |
| `stain` | Ink Stain |
| `doodle` | Doodle |
| `object_reveal` | Object Reveal |
| `map_watermark` | Ghost Country Word |
| `geo_label` | Geo Label (hook pointer) |
| `path_text` | Text on Path |
| `terrain_label` | Terrain Label |
| `status_ring` | Status Ring |
| `signal_rings` | Signal Rings |
| `pulse_rings` | Pulse Rings |
| `search_sweep` | Search Sweep |
| `sketch_map` | Sketch Map + Compass |
| `unit_chart` | Unit Chart (pictograms) |
| `people_grid` | People Tally |
| `stat_figure` | Stat Figure |
| `calendar_flip` | Calendar Flip |
| `clock_stamp` | Date / Time Stamp |
| `clock_overlay` | Clock Overlay |
| `split_screen` | Split Comparison |
| `gauge_hud` | Gauge HUD |
| `icon_sticker` | Icon Sticker |
| `icon_drop` | Icon Drop |
| `social_cta` | Social Call-out |
| `social_bug` | Social Bug |
| `ui_toggle` | UI Toggle |
| `audio_wave` | Audio Wave |
| `flag_badge` | Flag Badge |
| `presenter_stats` | Presenter Stats |
| `info_card` | Info Card |
| `stat_title` | Stat Title |
| `loupe` | Magnifier Loupe |
| `analyzing_bar` | Analyzing Bar |
| `flag_head` | Flag-Head Figure |
| `hand_prop` | Hand Prop |
| `held_photo` | Held Polaroid |
| `light_door` | Light Door Reveal |
| `newspaper_page` | Newspaper Page |
| `clipboard_doc` | Clipboard Document |
| `web_card` | Web / Post / Document Card |
| `cross_out_grid` | Cross-out Grid |
| `question_marks` | Floating Question Marks |
| `ring_carousel` | Ring Carousel (3D) |
| `tv_wall` | CRT TV Wall |
| `panel_collage` | Angled Panel Collage |
| `fan_out` | Fan-out Pile |
| `versus_split` | Versus Split |
| `photo_ring_orbit` | Photo Ring Orbit |
| `big_canvas` | Big Canvas (camera board) |
| `ring_text` | Ring Text (logo ring) |

### A.3 Transitions (46) — `transition {from, to, type, duration?, at?, sound?, params?}`

From `DocTransitions.catalog` (doc_transitions.dart + doc_transitions_v3.dart). Shared params: direction (left|right|up|down), tone (warm|cold|neutral), target (layer), point [x,y], size [w,h], cx/cy (% of frame). `list_transitions {}` prints the live catalog.

| Type | Label | Best for | Default s | Sound | Own params |
|---|---|---|---|---|---|
| `push_through` | Push Through | flying through a door, window, arch or screen into the next scene | 1.2 | whoosh | shape |
| `foreground_wipe` | Foreground Wipe | hiding a cut behind a pillar / tree / person passing the lens | 0.8 | whoosh | media, shape, width |
| `zoom_into_photo` | Zoom Into Photo | a framed photo / newspaper / screen in the scene becomes the next shot | 1.6 | swoosh_long | layer |
| `map_drop` | Map Drop | diving from a map or aerial view down through clouds to the place | 1.5 | swoosh_long, sub_drop | push |
| `match_cut` | Match Cut | two shots with the same shape (eye → moon, coin → planet) | 0.6 | swoosh_short | from_point, to_point, from_size, to_size |
| `whip_pan` | Whip Pan | energetic jumps between places or times | 0.45 | whoosh |  |
| `parallax_slide` | Parallax Slide | sliding between two 3D photo shots (make_3d precomps): layers move by depth | 1.0 | swoosh_long |  |
| `paper_tear` | Paper Tear | archive / newspaper stories: the shot is ripped away like paper | 0.9 | paper |  |
| `burn_edge` | Burn Edge | old letters, maps and photos burning away to the next scene | 1.6 | fire_bed |  |
| `page_turn` | Page Turn | book / diary / archive chapters: the page curls away | 1.2 | paper | angle |
| `focus_pull` | Focus Pull | calm, reflective moments; changing subject | 1.0 | reverse_cymbal |  |
| `dolly_zoom` | Dolly Zoom (Vertigo) | shock and realisation before a reveal | 1.6 | riser, hit |  |
| `film_burn` | Film Burn | flashbacks, memories, vintage footage | 1.0 | reverse_cymbal |  |
| `light_leak_wipe` | Light Leak Wipe | travel, warm nostalgic moments | 1.0 | swoosh_long |  |
| `ink_bleed` | Ink Bleed | history, art, handwritten documents | 1.2 | swoosh_long | tone, incoming |
| `smoke_reveal` | Smoke Reveal | war, mystery, legends | 1.4 | swoosh_long | tone |
| `bw_to_colour` | B&W to Colour | the past coming to life: an old photo blooms into colour | 2.0 | shutter |  |
| `glitch_cut` | Glitch Cut | tech, hacking, breaking news, tension | 0.6 | glitch |  |
| `flash_cut` | Flash Cut | camera-flash / impact cut on a beat | 0.5 | swoosh_reverse, hit | color |
| `dip_to_black` | Dip to Black | time passing, chapter ends, solemn moments | 0.9 | swoosh_reverse | color |
| `powder_burst` | Powder Burst | snowy / desert stories: a white powder cloud blasts across, full cover at the cut, flakes linger over the next shot (in/out of the presenter, any scene change) | 0.65 | powder_whoosh | kind, color, density, linger |
| `debris_burst` | Debris Burst | the most frequent documentary cut: ice / snow / glass / dust / leaves burst toward the lens, full cover for a few frames, debris clears over the next shot | 0.7 | ice_crash | kind, from, pre_roll, peak_cover, tail, tone, density |
| `frost_shatter` | Frost Shatter | cold / ice / mountain stories: frost crystals grow from a corner, then the shot shatters with a radial blur | 1.4 | ice_crash | corner |
| `zoom_blur` | Zoom Blur | evidence → reenactment / landscape, macro → presenter, leaving an archive photo on a pause | 0.45 | whoosh | zoom, flash, grain, cx, cy |
| `eye_reflection` | Eye Reflection | event → witness reaction: the event is seen in the pupil of the incoming eye close-up, which pulls back 5× → 1× | 0.9 | braam | point, size, opacity, linger |
| `holes` | Burn Holes | harsh exit from a gruesome still to the presenter: 30-60 burnt holes open and eat the shot | 0.5 | swoosh_reverse | count, size, rim |
| `shatter` | Shatter | impact moments: cracks spread, then the shot breaks into shards (tone ice = frozen glass) | 1.4 | ice_crash | tone, lead_in, shard_color, cx, cy |
| `slice` | Slice | fast topic changes: 3-4 horizontal bands of the next shot slide in from alternating sides | 0.4 | whoosh | bands, stagger |
| `slant_wipe` | Slant Wipe | a ~10° diagonal panel slides in from a side while the old shot (a map) compresses aside | 0.75 | whoosh | direction, angle, edge |
| `shrink_to_card` | Shrink to Card | footage shrinks into a bordered card with a shadow over the next shot (grunge red background): the shot becomes evidence | 1.0 | swoosh_short | size, bg, tilt, hold, border |
| `emerge` | Emerge | the next card / photo grows out of a point or layer (inverse of zoom_into_photo) | 0.75 | swoosh_short | target, point, from |
| `zoom_out_of_photo` | Zoom Out of Photo | proving a claim: pull back from a full-frame photo to reveal it inside an article / book page / screen | 1.1 | paper | layer, photo_box |
| `slide_film` | Slide Film | reconstruction → real archive photo: the frame shrinks into a 35 mm slide mount, the carousel moves to the next slide, it grows to full frame | 1.0 | shutter | size, pink |
| `exposure_in` | Exposure In (Sun Glare) | sun-glare entry: the incoming starts over-exposed with bloom and rays that fade | 0.75 | swoosh_short | from, color |
| `punch_in` | Punch In | presenter returns: the incoming enters at 150% blurred and snaps to 100% in 0.25 s | 0.25 | whoosh |  |
| `cut_to_black` | Cut to Black | crash → black: a hard cut into black and silence before the next beat | 1.5 | impact | silence |
| `brush_wipe` | Brush Wipe | art, history, culture, painted / handwritten worlds: 2-6 overlapping painterly brush strokes with rough dry edges sweep the next shot on | 1.0 | swoosh_long | direction, strokes, angle, roughness |
| `bubble_mask` | Bubble Mask | quotes, dialogue, a witness / speaker taking over: the next shot grows out of a circle or a speech bubble from a point | 0.8 | swoosh_short | shape, point, cx, cy, tail, rim, rim_color |
| `light_door` | Light Door | revelations, a year / chapter title, a new era: a vertical slit of light opens in the old shot and swings wide to the next | 1.2 | reverse_cymbal | x, color, glow |
| `cloud_clear` | Cloud Clear | map and aerial openings, establishing a place: cloud banks close over the old shot and part to reveal the next while the camera descends | 1.6 | swoosh_long | split, density, color, shade, descend |
| `paper_slide_stack` | Paper Slide Stack | documents, files, case evidence, one report after another: the shot becomes a sheet that slides off a stack with a shadow, the sheet below rises to full frame | 1.3 | paper | direction, size, paper, desk |
| `camera_whip_3d` | 3D Camera Whip | jumping between places, rivals, before / after with energy: both shots swivel in 3D perspective with motion blur and a camera roll | 0.55 | whoosh | swivel, tilt |
| `spin_zoom` | Spin Zoom | energetic montage beats, disorientation, chaos: the shot spins and crashes in, the next spins out of the blur and settles | 0.6 | whoosh | spin, angle, zoom, cx, cy, flash |
| `seamless_push` | Seamless Push | calm continuity (map → next region, panorama → detail, two halves of one place): both shots move as ONE strip on one matched ease while the camera creeps in | 1.0 | swoosh_long | push, gap |
| `tv_off_on` | TV Off / On | archive TV, broadcasts, propaganda, switching channels or eras: the picture collapses to a glowing line and dot like a CRT, the next one switches on | 0.9 | swoosh_reverse | color |
| `match_shape` | Match Shape | graphic match (face → face, coin → planet, window → screen): a circle / rect region of the old shot travels and resizes into the matching region of the next, which then opens | 1.3 | swoosh_short | shape, from_point, from_size, to_point, to_size, dim, feather |

### A.4 Scene templates — `apply_template {id, slots, start}`

From the running app (`list_templates`, 164 templates in 12 categories on win-41). Slot kinds: text, media (one id), medias (list), color.
Every slot is optional; `look` slots take warm | cold | noir | vintage.

| id | Name | Category | s | Slots |
|---|---|---|---|---|
| `viral_3d_intro` | Viral 3D Intro | Intros | 7 | title, subtitle, clips (medias), color, music (media) |
| `years_ago_tiles` | Number tiles "200 years ago" | Intros | 4.5 | text, word, tile (color) |
| `date_title_intro` | Big year title | Intros | 4 | text, subtitle, bg (color) |
| `glass_montage` | Glass screen montage | Showcases | 5 | clips (medias), color |
| `article_reveal` | Article reveal | Showcases | 6 | shot (media), coming, bg (color) |
| `silhouette_reveal` | Silhouette crowd reveal | Showcases | 5 | people (medias), labels, color |
| `scanner` | Scanner | Showcases | 6 | logo (media), logo_text, faces (medias), labels, color |
| `icon_flow` | Icon flow A→B | Showcases | 5 | icons (medias), glyphs, from, to |
| `year_ruler` | Year ruler | Showcases | 4 | from, to, marker, label, color |
| `day_counter` | Calendar day counter | Showcases | 5 | to, caption, bg (color) |
| `passenger_tally` | Unit chart tally | Showcases | 6 | label, a, b |
| `flash_hit` | White flash hit | Transitions | 0.5 | color |
| `light_leak` | Light-leak sweep | Transitions | 0.8 | color |
| `foreground_wipe` | Foreground wipe | Transitions | 0.8 | media, direction |
| `ink_reveal` | Ink bleed reveal | Transitions | 4 | media, title |
| `set_push_through` | Push through a frame | Transitions | 4 | frame, outside, inside (media), duration, look |
| `glow_word` | Glow word | Captions | 3 | text |
| `word_pop_caption` | Word-pop caption | Captions | 3 | text, highlight (color) |
| `scramble_title` | Scramble title | Captions | 3 | text |
| `stat_title` | Stat title | Captions | 4 | line1, line2, style |
| `date_stamp` | Date / time stamp | Lower thirds | 4 | line1, line2, line3 |
| `name_tag_intro` | Name tag intro | Lower thirds | 5 | photo (media), name, role, color |
| `source_line` | Source line | Lower thirds | 5 | source, text, highlights |
| `character_tag` | Character label | Lower thirds | 4 | text, style |
| `subscribe_end` | Subscribe end card | Endings | 5 | line, cta, bg (color) |
| `memorial` | In memory plaque | Endings | 5 | name, dates, text, style |
| `social_bug` | Social bug | Endings | 3.5 | platform, handle |
| `country_focus` | Country zoom | Maps | 5 | country, style |
| `map_journey` | Map journey | Maps | 6 | from, to, avatar (media) |
| `map_fly` | Map fly A→B | Maps | 6 | from, to |
| `village_flythrough` | Village fly-through | 3D | 6 | sky, houses (medias), hero, grass, plant, interior (media) |
| `photo_parallax` | Photo parallax title | 3D | 5 | photo (media), title |
| `set_photo_pile_title` | Photo pile → title | 3D sets | 6.4 | background, photos (medias), title, duration, look |
| `set_pieces_on_board` | Pieces placed on a board | 3D sets | 8.6 | left_piece, right_piece, hand, backdrop, floor, duration, look |
| `set_stage_lineup` | Stage line-up (real depth) | 3D sets | 12 | people (medias), backdrop, hold, look |
| `set_room` | Room set (real 3D) | 3D sets | 8 | back, left, right, floor, people (medias), foreground, duration, look |
| `set_street` | Street set (real 3D) | 3D sets | 8 | end, left, right, road, people (medias), duration, look |
| `set_topics_to_idea` | Topics → one idea | Explainers | 5.4 | photos (medias), labels, conclusion, background, look |
| `set_character_intro` | Character intro | Explainers | 5 | person, background, name, role, accent (color), duration, look |
| `set_pinned_portraits` | Pinned portraits on a map | Evidence | 9.2 | map, portraits (medias), labels, hold, look |
| `set_article_desk` | Article on a desk | Evidence | 6 | article, desk, duration, look |

Families (one template each, 6 s, slots `a` and `b` media unless noted):
- **`doc_tr_<type>`** — a demo of every transition in A.3 (push_through, foreground_wipe, zoom_into_photo,
  map_drop, match_cut, whip_pan, parallax_slide, paper_tear, burn_edge, page_turn, focus_pull, dolly_zoom,
  film_burn, light_leak_wipe, ink_bleed, smoke_reveal, bw_to_colour, glitch_cut, flash_cut, dip_to_black,
  powder_burst, debris_burst, frost_shatter, zoom_blur, eye_reflection, holes, shatter, slice, slant_wipe,
  shrink_to_card, emerge, zoom_out_of_photo, slide_film, exposure_in, punch_in, cut_to_black).
- **`pattern_<id>`** — one per story pattern in 13.2 (e.g. `pattern_doc_highlight_circle` {media, quote,
  highlight, circle, source}, `pattern_clock_stamp` {lines, plate}, `pattern_audio_wave_flag` {country,
  label}, `pattern_comparison_split` {a, a_value, b, b_value}, `pattern_rack_focus` {plate},
  `pattern_inset_circle` {media, label}, `pattern_sketch_map` {items}). `list_templates {category:
  "Doc patterns"}` shows each one's slots.
- Mohit's own: category **My templates** (right-click a layer → Save as template).
