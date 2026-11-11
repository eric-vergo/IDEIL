# WP6-D2 status: the User Guide of the IDEiL manual

2026-11-11, Opus agent; one Sonnet subagent (read-only research of the `IDEIL_*` variables and the
command-line options, reviewed against the code before use). Branch `wt-d2` (worktree
`/Users/eric/Github/IDEIL-wt-d2`), cut from main `689695e`; paused 07:10–13:45 for the full disk (the
overseer's stop), then resumed: main `56ba5ef` (F-1, the research-slice removal, X1 crash-dump
guard, X2 theme sync) merged in (`c254365`; NIGHT-LOG keep-both), the chapters re-checked against
F-1, every screenshot regenerated, the acceptance run.

## What landed

| Part | Where |
|---|---|
| 19 new User Guide chapters (with the two of D1, 21): The Window, Files, Tabs and Editor Groups, Editing Text, Search and Replace (with the regular-expression syntax), Working with Lean, The Infoview, Math Preview, Blueprints and Web Tabs, Markdown, Source Control, The Terminal Panel, Themes, Settings and Files, The Terminal Editor, The macOS App, Troubleshooting, Key Reference, Command Reference, Environment Variables | `manual/Manual/Guide/*.lean`, `manual/Manual/Guide.lean` |
| Key Reference and Command Reference (+ the menu map) **generated** from the registry dump (`lake exe ideil-features`) and `manual/coverage.tsv`; app keys as `KeyMap.guiKeysFor` / `macLabel` give them, minus the keys `Update.macTextKey` takes first in the editor (below), terminal keys as `tuiKeysFor` | `scripts/docs-reference.sh` (`--check`) |
| Coverage gate: every FEATURES row (commands, menu items, keys, mouse targets, settings, pending) resolves to an existing section tag through `manual/coverage.tsv`; every `IDEIL_*` variable is described in Environment Variables; the references are current; Architecture module mapping report-only | `scripts/docs-coverage.sh`, run at the end of `scripts/docs-build.sh` (so in qa.sh's `docs` stage; `IDEIL_DOCS_COVERAGE=off` skips it) |
| `:::shot "name" "alt"` (dark / light pair shown by the page's theme, a missing file fails the build); table and screenshot CSS; `static/shots` in the site; shots in the docs fingerprint; docs-build checks every referenced shot | `manual/Manual/Meta.lean`, `Style.lean`, `manual/Main.lean`, `scripts/docs-build.sh` |
| Screenshot scripts and runner: `tests/gui/docs_{window,palette,hover,completion,math,search,markdown,theme,welcome,blueprint}.txt` on the fixture project `tests/gui/docs_project/`, `scripts/docs-shots.sh` (refuses to run without the GUI lock; the built `ideil-gui` through `gui-drive.sh`, never an installed app) | `tests/gui/`, `scripts/docs-shots.sh` |
| Fix of a documentation error: Getting Started said `ideil --help` lists the options; neither program has `--help` | `GettingStarted.lean` |

FEATURES.md is unchanged: the mapping lives in `manual/coverage.tsv` (keyed by command key, menu
path, setting, mouse area / target, pending-row prefix), so the hot spot needs no new column and F-1's
edits to it cannot conflict.

## Numbers

| Check | Result |
|---|---|
| `bash scripts/docs-build.sh` | PASS, no warnings: 31 pages, 11 MB site (screenshots 4.9 MB) |
| `bash scripts/docs-coverage.sh` (merged tree) | PASS: command 148/148, menu 132/132, key 98/98, mouse 162/162, setting 110/110, pending 33/33, **total 683/683**; `IDEIL_*` 87/87; modules named by Architecture 1/214 (report only, D3) |
| `bash scripts/docs-reference.sh --check` | current |

Chapter sizes (lines / words): Window 363 / 2247, Files 265 / 1930, Editing 214 / 1349, Search 176 / 1232,
Lean 340 / 2338, Infoview 92 / 567, Math 139 / 895, Blueprint 161 / 1170, Markdown 58 / 367, Git 82 / 499,
Terminal Panel 38 / 274, Themes 141 / 975, Settings 112 / 622, Terminal Editor 146 / 876, macOS App
119 / 748, Troubleshooting 149 / 907, Key Reference 427 / 1464 (generated), Command Reference 1115 / 4237
(generated), Environment 323 / 2067.

## Screenshots

12 pairs, 1600 px wide (gui-drive.sh's `IDEIL_GUI_SCALE=2`, on the new 1× display), dark = Dark 2026,
light = Light 2026 (`View ▸ Light 2026 Theme` as the script's first step; VS Code's current light
default), each looked at: window, palette, hover, completion, math, math-source, find, search-files,
markdown, theme-editor, welcome, blueprint (an APFS clone of `/tmp/noper5` with `-p`: the site is
`fresh (adopted)`, no `vbp` ran). The status bar shows `Basic.lean` (the `/private/tmp` fix).
`docs-shots.sh` sources `scripts/crashpad-off.sh`. Site captures (headless Chromium, 1280 px, light
and dark, looked at): `docs/qa/round7/d2/site-{guide,window,math,keys,search,blueprint}-{light,dark}.png`.

## Re-checked after F-1

Math preview on by default (the guide says so; `mathPreview` "on unless set"); no abbreviations in a
formula (QA9-101); Find in Files and `.*` (QA9-104: the tip describes F-1's behaviour); 1× inline
formulas keep the approximation (QA9-107, added); the scrollbar counts display rows (added); the
resident session's 20-minute idle end and `IDEIL_BLUEPRINT_RESIDENT_IDLE` (added); the dmg's
Applications link (Getting Started, `docs/MAC-APP.md`); quick open's path segments and "Documentation
viewer open" need no change. Toggle Line Comment by language (`#` in TOML / YAML / shell / Python,
JSON / Markdown / plain text left alone with a message) is documented as the behaviour, as the
overseer asked (it lands with B2).

## Pure documentation fixes outside the manual

- `docs/THEMES.md`: Reset Theme goes back to the built-in default (Dark 2026 in the GUI), not Dark+.
- `docs/MAC-APP.md`: the menu bar paragraph (now the shared `MenuTree` menus plus the native ones and
  Help) and the dmg (an `Applications` link since F-1).
- `mac/Credits.html`: a line for VS Code's theme colours (Microsoft, MIT), as `docs/THIRD-PARTY.md`.

## Product bugs and registry observations (not fixed: product code; for a later fix package)

1. **Shadowed keys shown by the app.** `Update.macTextKey` runs before the key map in the editor, so the
   palette, menus and Help ▸ Key Reference advertise keys that do something else there: Cursor Word
   Left / Right show `Cmd-Left` / `Cmd-Right` (line start / end), Delete Word Left / Right show
   `Cmd-Backspace` / `Cmd-Delete` (delete to line start / end), Move Line Up / Down show
   `Cmd-Shift-Up` / `Down` (select to the top / bottom), Go Back / Forward show `Option-Left` / `Right`
   (word moves in the editor), Sidebar Narrower / Wider `Cmd-Shift-Left` / `Right` (select to line
   start / end in the editor). The generated manual tables leave these out or mark them "outside the
   editor"; `Ctrl--` / `Ctrl-Shift--` (Go Back / Forward, `macTextKey`) are not in the registry.
2. The web toolbar's **Lean** button always answers "No Lean declaration for this page" on a blueprint
   page (it jumps only when the page's own URL is a `lean:` link).
3. Theme editor's live sample still draws the gutter letters glued to the text (`Wtheorem`, `Edef`;
   the editor itself was fixed in round 5 V5, VIS-053). See `manual/static/shots/theme-editor-*.png`.
4. With the external engine (used automatically for every project on another Lean version) hover,
   go to definition, references, rename, completion, code actions, docs, scratchpad and audit answer
   "Not available": documented, but a large limit for Mathlib projects on other toolchains.
5. `Ideil/Project/ThemeFile.lean`'s module docstring still says the built-in default is Dark+
   (it is `State.darkPreset`: Dark 2026 in the GUI); docs files fixed, the docstring is code.

## Follow-ups for other packages

- API reference (D4): `manual/Manual/Api/Ideil/Project/Serve.lean` documents
  `Ideil.Project.Serve.percentDecode`, which B2's refactor (`wt-b2`, not on main yet) turns into a
  compatibility alias of `Ideil.Core.Url.percentDecode`; the page is left as is until B2 lands.
- After B2: Toggle Line Comment by language is documented already; `docs-reference.sh --check` and
  `docs-coverage.sh` show any registry change.

## Acceptance (merged tree: main `56ba5ef` in, head `1377802` + this file)

| Run | Result |
|---|---|
| `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash scripts/qa.sh` | **QA PASS (full, 575 s)**: build, unit, gui-test, gui-test-home, purity, brand, crashdump-selftest, engine-unit, abbrev-sync, theme-sync, menu-check-guard, feature-coverage (148 commands, 132 menu entries, 98 keys, 15 config keys, 87 env vars), pty (225 tests OK), docs (with docs-coverage PASS), crashdump (0 new dumps) all ok. The first run of the day failed only `brand` on one line of my `docs-coverage.sh` (a bare `Ideil` in a `find`), fixed in `1377802` |
| `bash scripts/docs-build.sh` | PASS, no warnings, 31 pages, 11 MB; coverage 683/683, `IDEIL_*` 87/87 |
| `bash scripts/docs-reference.sh --check` | current |
| `scripts/docs-shots.sh` (GUI lock held and released; built `ideil-gui` only) | PASS, 24 pictures |
| `gui-smoke.sh` | not run: D2 added no script to it (the docs scripts write the manual's pictures and run through `docs-shots.sh`) |
