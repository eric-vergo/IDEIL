# IDEIL night report, round 4 (2026-11-09)

Written by package R at the end of round 4. The contract is [`docs/PLAN-4.md`](PLAN-4.md); the designs
are [`docs/plan4/`](plan4/) (incl. the mouse-parity inventory
[`mouse-inventory.md`](plan4/mouse-inventory.md)); the timeline is [`docs/NIGHT-LOG-4.md`](NIGHT-LOG-4.md);
every deviation has a file in [`docs/decisions/`](decisions/) (`WP4-*.md`, 28 files, plus
`mac-sdk-tapi.md` and `mac-m2-ultra-timing.md`); package status files are `docs/status/WP4-*.md`; the QA
passes are [`docs/qa/round5/`](qa/round5/) (`PASS-1`..`PASS-3`, `FINDINGS.md` for the final round Q,
`VERIFY.md` for the real-input verification V and R's capture addendum) and the bug table is
[`docs/qa/BUGS.md`](qa/BUGS.md) (rows `QA7-*`). Round 3's report is
[`docs/NIGHT-REPORT-3.md`](NIGHT-REPORT-3.md).

## Machine, model and permissions

- **Two machines.** Round 4 started on the Apple M4 Pro (24 GB, macOS 26.5) on 2026-10-27 15:55 and ran
  there through B3's acceptance (2026-10-28 00:40: P1, C3, C1, W1, W3, C2, W2, C4, W5, QA-1, F-1, B3). It
  resumed on 2026-11-08 22:30 on an **Apple M2 Ultra (24 cores, 64 GB), macOS 26.6.2, Command Line Tools
  27**; B1 and B4, dispatched on the old machine but never pushed, restarted there. Bootstrap needed raylib,
  pexpect/pyte, the harness `npm install`, a local Playwright and `vendor/lean4lean`.
- **CLT 27 SDK fix.** The GUI link failed in Lean's bundled `ld64.lld`, which cannot read the macOS 27 SDK's
  TAPI stubs (`arm64e.x1-macos`); `macSdkPath` in `lakefile.lean` now falls back to the newest older SDK
  (26.5) when the default one names that target, `SDKROOT` still wins
  ([mac-sdk-tapi](decisions/mac-sdk-tapi.md)).
- **Timing re-baseline.** The unit check `50k first frame` measures 118–126 ms on the M2 Ultra (85 ms on the
  M4 Pro: single-core speed); threshold 100 → 150 ms, the keystroke check keeps 100 ms
  ([mac-m2-ultra-timing](decisions/mac-m2-ultra-timing.md)). Every other timing check passed unchanged.
- **Agent model.** The old-machine packages ran in the plan's Opus slots. On the resumed night the
  orchestrator dispatched without a model override, so **B1, B4, B2, B6, M1, M2, B5, M3, QA-2, F-2, QA-3
  and F-3 ran on Claude Fable 5.1** by inheritance from the session, not Opus as PLAN-4 says; all passed the
  full acceptance gate, nothing was redone, and **Q, F, V, F-V and R were dispatched with `model: opus`**
  ([WP4-agent-model](decisions/WP4-agent-model.md)).
- **Permissions and QA modes.** On the new machine the agents' shell runs inside VS Code, which at first had
  none of Automation, Accessibility or Screen Recording. B1/B4's real-input checks and `mac-menu-check` were
  blocked, so QA-2, QA-3 and Q ran in **scripted-GUI mode** (`IDEIL_GUI_SCRIPT` with `menu` / `mouse` steps,
  the real WKWebView, the real TUI through the pty harness: [WP4-QA2-mode](decisions/WP4-QA2-mode.md)).
  Automation and Accessibility were granted at 10:20 / 10:40 on 2026-11-09 (F's `mac-menu-check` PASS was
  the first of the night), so **V** re-ran every deferred row with **real input** (pictures from an in-app
  shot clock). **Screen Recording** arrived only after the user's full VS Code relaunch (≈ 13:40), at the
  start of R, so R did the capture addendum (hand pointers, the web window's typeset content,
  `mac-menu-check`'s sidebar step).
- **Rokicki.** The GUI runs used `/tmp/rok4`, a full copy of the Rokicki project at Lean 4.34.1 (external
  engine; Lake there only as `~/.elan/bin/lake`); supervised-engine runs used `/tmp/ideil-preflight-mathlib`
  (4.35.0).

## (a) Verdict

**Round 4 is done: every PLAN-4 package is merged (18 feature packages P1 W1 W2 W3 W5 C1 C2 C3 C4 B1–B6 M1–M3,
four QA passes QA-1 / QA-2 / QA-3 / Q with their fix passes F-1 / F-2 / F-3 / F, the real-input verification V
and its fix pass F-V), and the final regression is green in every suite.** `qa.sh` passes in full (unit 1073, GUI
stub 1762, engine-unit 303, pty 208, purity, abbreviations, HOME leak), the three-engine suite passes 289 checks
(290 with the Mathlib target) with embedded == supervised on every fixture incl. the scratchpad, `gui-smoke` runs
22 scripts with 108 shots (every `*_mouse.txt`), `gui-regress` (idle CPU 0 %), `mac-smoke`, `mathlib-check`
(both engines), `mac-menu-check` (the full M3 bar, and its sidebar step a real PASS now that Screen Recording is
granted) and `bundle-app --dmg --install` all pass; `/Applications/IDEIL.app` is reinstalled from the final tree.

What round 4 added, in one paragraph: IDEIL now opens like VS Code: a Welcome tab with recent projects, File ▸
Open Folder / Open File / Open Recent with the native panel, per-project session restore, and a command palette
that lists recently used commands first; non-Lean files get their own highlighting (Markdown with a live preview,
TOML, JSON, YAML, shell, Python) and no engine, images open in a zoomable tab; the editor splits into two groups
with tab drag-and-drop; the Rokicki-style **blueprint** is built and served from the Blueprint menu, read in a
reader tab whose `Lean:` links jump to the declaration, and shown typeset (KaTeX, the d3 dependency graph) in a
native WKWebView window; Go ▸ Open Documentation opens the Mathlib doc page for the symbol under the cursor; a Work
Queue and a project-wide Sorry Tracker list rows that jump; a Scratchpad runs `#eval` / `#check` in the file's
context with history and a memory cap. And the round-wide **mouse-parity rule** holds: every dialog has buttons,
every status item, gutter mark, tab, breadcrumb and panel button responds to a click, scrollbars drag, the tree has
New / Rename / Delete, the theme page is mouse-driven, and one menu tree feeds both the macOS bar (`Apple, IDEIL,
File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window`) and the terminal's `≡` menu (on by default at ≥ 100
columns).

QA found **47 QA7 rows** (1 P1, 8 P2, 38 P3): **42 fixed, 5 not reproduced, 0 open**. No P0/P1 is open; the open
older rows are QA6-102 (macOS Documents privacy prompt), QA6-503's project-wide part, QA6-514 (per-tab elaboration
state, for a *different* document), QA6-120 (Ctrl-Cmd-F) and three round-1/2 P3s (section h). R found nothing new:
no `QA7-6xx` row. The honest gaps: twelve dispatches on the new machine (B1, B4, B2, B6, M1, M2, B5, M3, QA-2, F-2, QA-3, F-3) ran on Fable 5.1 rather than Opus (machine
notes above); most of the GUI QA after the machine move ran in scripted-GUI mode, with the real pointer, native
panels, the macOS menus and the web window covered afterwards by V (real input) and R's capture addendum (Screen
Recording); PLAN-4 Verification items 2 and 3 were run in pieces by QA-1, Q, V and R, not as one person's walk from
Finder; and the user has not yet checked round 4 by hand.

**PLAN-4 "Verification (end of round)", item by item:**

| Item | Verdict | Evidence |
|---|---|---|
| 1. qa.sh, engine (embedded == supervised incl. scratchpad), gui-smoke (every `*_mouse.txt`), mac-smoke, mac-menu-check (11 menus), bundle `--dmg --install` | **PASS** | table below |
| 2. `/Applications/IDEIL.app` from Finder: Welcome, Open Folder on the Rokicki copy, tree / git marks / session, palette MRU, Blueprint Build and Serve / Open / Open in Web View, Open Documentation, Work Queue / Sorry Tracker, Scratchpad `#eval 2+2`, README preview, `lakefile.toml` no engine, PNG zoom, split + drag, theme by mouse, dialogs, scrollbars, status / gutter / tabs, nothing keyboard-only | **PASS in pieces** | QA-1 (Finder launch, Open panel, Welcome), Q (Rokicki end to end 12/12, soak, 21 mouse scripts), V (real input: `open -a`, native panel, split drag, scrollbars, status items, hunk menu, web window buttons), R addendum (hand pointer, KaTeX + d3 in the web window, Build and Serve by menu click); mouse parity (d2) |
| 3. Terminal `ideil` at 120x40 with no arguments: Welcome, path prompt by mouse, `≡` reaching every command, reader, Markdown preview, split, dialogs | **PASS (harness)** | QA-3 §3 (TUI with the command bar default), Q T1–T35 (pty harness; Terminal.app itself not driven this round) |
| 4. 20-min supervised soak with scratchpad < 400 MB parent; WebKit processes exit with the window; `--header-cycles 6` unchanged | **PASS** | Q soak: parent 60.5 → 68.6 MB, worker 819–847 MB; WebKit 18 → 18 (QA-2, V); R: supervised `parentRss=50` in all 6 cycles, six worker pids (round 3: 49) |
| 5. Language bar ≥ 90 % Lean; `PURITY.md` lists `ideil_gui_open.m`, `ideil_gui_image.c`, `ideil_gui_web.m`, each < 100 lines; `ideil_gui.c`, `ideil_gui_cocoa.m` < 100 | **PASS** | Lean 97.4 %, C 1.9 %, Objective-C 0.8 %; 82 / 58 / 99 lines; 94 / 82 lines; all 19 `c/` files in the ledger |

Final regression (R, on `274ecb4` — the F-V tree plus the night log; R changed no product code; logs in `/tmp/r/logs/`
and `.lake/qa/`; tails verbatim):

| # | Command | Tail |
|---|---|---|
| 1 | `lake build --wfail && lake build --wfail ideil-test ideil-gui-test ideil-engine-test` | `Build completed successfully (368 jobs).` / `Build completed successfully (446 jobs).` |
| 2 | `bash scripts/qa.sh` | `QA PASS (full, 436s): build=ok unit-build=ok unit=ok gui-test-build=ok gui-test=ok gui-test-home=ok purity=ok engine-unit-build=ok engine-unit=ok abbrev-sync=ok pty=ok` (`unit: 1073 passed, 0 failed`; `gui stub: 1762 passed, 0 failed`; `nothing written under HOME by ./.lake/build/bin/ideil-gui-test (exit 0)`; `purity-check: PASS`; `engine-unit: 303 passed, 0 failed`; `abbrev-sync: Ideil/Edit/AbbrevTable.lean up to date (1865 entries)`; `Ran 208 tests in 417.636s` / `OK (skipped=4)`, the four Mathlib tests, run in 3b) |
| 3 | `bash tests/engine/run.sh` | `engine tests: 289 passed, 0 failed`. Header cycles on `Lakeproj/B.lean`: supervised `parentRss=50` in all 6 cycles, a new worker each cycle (pids 20556 … 20686, `workerRss` 383–384 MB); embedded `parentRss` 794 → 1200 → 1605 → 2011 → 2417 → 2822 MB |
| 3b | `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash tests/engine/run.sh` + `python3 -m unittest test_mathlib test_fr4.FR4Test.test_qa7_405_switch_keeps_mathlib_worker` (after mathlib-check made `Check/*.lean`) | `engine tests: 290 passed, 0 failed`; `Ran 4 tests in 42.074s` / `OK` (external Basic open-to-idle 1.80 s, app RSS 62 MB) |
| 4 | `bash scripts/purity-check.sh` | `ok   c/ideil_gui_web.m: 99 lines` … `purity-check: PASS` (ledger below) |
| 5 | `bash scripts/home-leak-check.sh` × 3 | `nothing written under HOME by ./.lake/build/bin/ideil-test (exit 0)`, `nothing written under HOME by ./.lake/build/bin/ideil-gui-test (exit 0)`, `nothing written under HOME by ./.lake/build/bin/ideil-engine-test (exit 0)` |
| 6 | `bash scripts/gui-smoke.sh` (1332 s) | `gui-smoke: PASS (exit 0; window shots /tmp/ideil-gui-smoke/qa_smoke_palette.png … )`, 108 shots: `qa_smoke` 2, `quickpick_mouse` 5, `image_mouse` 2, `lang_mouse` 2, `welcome_mouse` 7, `palette_mru_mouse` 4, `markdown_mouse` 5, `session_mouse_1` 1 + `session_mouse_2` 3 (gui-session-check), `split_mouse` 9, `theme_mouse` 8, `web_view_mouse` 3, `blueprint_build_mouse` 6, `open_docs_mouse` 3, `scratchpad_mouse` 5, `dialogs_mouse` 6, `blueprint_reader_mouse` 5, `work_queue_mouse` 3, `sorry_tracker_mouse` 3, `targets_mouse` 15, `menus_mouse` 7, `input_picks_mouse` 4 |
| 7 | `bash scripts/gui-regress.sh` (335 s) | `infoview_click: goal-row ink 5319 before the click, 0 after` / `idle-cpu: ideil-gui used 20 ms of CPU in 10 s idle (0 %)` / `idle-cpu: PASS` / `gui-regress: PASS` |
| 8 | `bash scripts/mac-smoke.sh` (1421 s) | `MAC SMOKE PASS` (environment PASS with 1 warning `playwright not resolvable` (the local `--no-save` install; text dumps unaffected), `lake build --wfail` 368 jobs, TUI 3 s `engine idle (✓)`, native `20/20 functions match`, rt-test `IDENTICAL`, gui-smoke PASS, `bundle-app --test` OK, bundle ships `ideil-engine`, mathlib-check PASS 52.7 s) |
| 9 | `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash scripts/mathlib-check.sh --reuse-preflight` | `embedded: PASS   external: PASS` / `MATHLIB CHECK PASS` (TUI open-to-idle: embedded Basic 2.8 s 890 MB, Heavy 4.0 s 2174 MB; external Basic 1.9 s 1204 MB, Heavy 3.1 s 2525 MB; goals=yes; deterministic tier 7/7, `con-leche: accepted 5 declarations (84 ms …)`); `docs/qa/deps/shots/*.txt` restored with `git checkout` |
| 10 | `bash scripts/mac-menu-check.sh` (dist, then `/Applications/IDEIL.app`) | `menus: PASS (Apple, IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window)`, `frontmost: PASS`, `sidebar: PASS (/tmp/ideil-menu-shots/sidebar-before.png -> /tmp/ideil-menu-shots/sidebar-after.png)`, `save: PASS (File > Save wrote the typed Z (try 1))`, `quit: PASS` / `mac-menu-check: PASS` (both runs) |
| 11 | `bash scripts/bundle-app.sh --dmg --install` | `== codesign (-)` / `…/MacOS/IDEIL: replacing existing signature` / `…/dist/IDEIL.app: replacing existing signature` / `360M …/dist/IDEIL.app` / `== hdiutil …/dist/IDEIL-0.0.1-arm64.dmg` / `111M` (116,894,203 bytes) / `== installed /Applications/IDEIL.app` / `bundle-app: OK /Users/eric/Github/IDEIL/dist/IDEIL.app`. Installed `Contents/MacOS`: `IDEIL` 196,791,312 B, `ideil-engine` 180,918,864 B; `codesign --verify --deep` OK (ad hoc); `diff -rq` vs `dist`: identical |
| 12 | language bar (bytes over tracked `.lean .c .h .m` outside the `.gitattributes` vendored paths) | **Lean 97.4 %, C 1.9 %, Objective-C 0.8 %** (round 3: 96.6 %) |

Nothing failed and no test expectation was changed.

Purity ledger (`scripts/purity-check.sh`; every file under `c/` is in [`docs/PURITY.md`](PURITY.md), all under 100
lines). Round 4 added `ideil_gui_image.c` (C3), `ideil_gui_web.m` (B3) and `ideil_gui_open.m` (F-1):

| File | Lines | File | Lines |
|---|---|---|---|
| `c/ideil_term.c` | 99 | `c/ideil_sys.c` | 99 |
| `c/ideil_gui_web.m` | 99 | `c/ideil_gui_menu.m` | 98 |
| `c/ideil_gui_font.c` | 95 | `c/ideil_gui.c` | 94 |
| `c/ideil_gui_open.m` | 82 | `c/ideil_gui_cocoa.m` | 82 |
| `c/ideil_gui_glyphs.c` | 79 | `c/ideil_pty.c` | 78 |
| `c/ideil_gui_win.c` | 76 | `c/ideil_gui_main.c` | 73 |
| `c/ideil_mem.h` | 72 | `c/ideil_gui_input.c` | 63 |
| `c/ideil_rt_glue.c` | 58 | `c/ideil_gui_image.c` | 58 |
| `c/ideil_gui_keys.c` | 51 | `c/ideil_gui.h` | 39 |
| `c/ideil_gui_idle.m` | 35 | | |

19 files, 1,430 lines (round 3: 16 files, 1,191).

**Capture addendum (Screen Recording, R).** With the grant in place R drove `dist/IDEIL.app` on `/tmp/rok4` with
real input and real captures ([VERIFY §Addendum (R)](qa/round5/VERIFY.md)): the pointing hand on every clickable
target tried (`≡`, breadcrumbs, tab and `×`, both scrollbar thumbs, status items, reader buttons and rows, the Build
panel's `[Cancel]`), I-beam on text, arrow elsewhere; Blueprint ▸ Build and Serve by menu click → serving in 18 s; a
click on `[Open in Web View]` → the native window with the site; clicks in the page → a chapter with KaTeX-typeset
math and the d3 dependency graph; `◀` back. VERIFY's two deferred rows (6h, 12c) pass; nothing is deferred for want
of a permission any more.

## (b) Features delivered in round 4

Every PLAN-4 package, in both shells unless a column says otherwise, plus the user-visible fixes from
the fix passes. "Test evidence" names the main automated checks: a pty scenario
(`tests/scenarios/NN_*.txt`), a GUI stub check (quoted, from the package's own file
`LeanTests/<ID><Name>.lean` (`P1PickMouse`, `W1Welcome`, …, `M3Menus`) or a fix pass's
`F1Round4` / `F2Round4` / `F3Round4` / `FRound4` / `FVRound4`, run by `ideil-gui-test`), an engine unit
check (`LeanTests/Engine.lean`, run by `ideil-engine-test`), an engine fixture (`tests/engine/run.sh`,
embedded == supervised), a pty Python test (`tests/pty/test_*.py`), or a mouse-only GUI script
(`tests/gui/*_mouse.txt`, run by `scripts/gui-smoke.sh`; gui-smoke fails a `*_mouse.txt` that contains
a `key` step). Round 4's rule was mouse parity: every feature has a mouse path in both shells, and its
`*_mouse.txt` proves the GUI one. "real" means a check in the bundled app with real input
(`scripts/mac-drive.sh`), from the package's status file. On the resumed night macOS Automation was
not granted until 10:20, so B1–M3 real-input rows were deferred and run by QA-2/QA-3 (scripted-GUI
mode) and V (real input). GUI keys: Cmd acts as Ctrl except for keys macOS owns.

### Workspace and session

| Feature | Where (files) | TUI (how to use) | GUI (how to use) | Package | Test evidence |
|---|---|---|---|---|---|
| Quick pick by mouse: a row press accepts, `×` on a row runs its close action and keeps the pick open, wheel scrolls, right press opens the palette / bar menu, a press outside closes the pick (as Esc) and then acts where it landed | `Ideil/UI/QuickPick.lean` (`PickGeo`, `rowAt`, `scrollBy`, `PickItem.closeAction`), `Ideil/UI/RunPick.lean` (`quickPickMouse`), `Ideil/UI/ContextMenu.lean` (`forBar`), `IdeilGui/Script.lean` (`menu <Menu> <Item>` step) | SGR mouse on any pick (palette, quick open, Go to Line); right press on the command bar's centre box → bar menu | click / wheel / right-click; hand pointer over rows | P1 | `78_quickpick_mouse`; gui "P1 geometry: 80x24 palette box (5, 3, 70, 16), input 5, items 6..17", "P1 ×: a press runs the action and keeps the pick open", "P1 press outside: go-to-line preview restored before the press"; `quickpick_mouse.txt` |
| Welcome tab (recent projects with `×`, New File / Open Folder / Open File), Open Folder… / Open File… / Open Recent…, Close Folder, workspace switch at runtime, tree `Open as Workspace`, empty-sidebar `[Open Folder…]` row | `Ideil/UI/Welcome.lean`, `Ideil/UI/RunWorkspace.lean`, `Ideil/Project/Workspace.lean` (`find?` fix), `c/ideil_gui_open.m` (native NSOpenPanel; later the open-documents Apple Event), Info.plist folder type | `ideil` with no arguments shows Welcome; Open Folder uses the path prompt (click `..`, folder rows, `[Open this folder]`) | launched from Finder / Dock with nothing → Welcome; File > Open Folder… (native panel), File > Open Recent…, File > Close Folder, View > Welcome; `open -a IDEIL.app <dir>` roots there | W1 (+ F-1 row) | `80_welcome_tui`; gui "W1 initialState #[]: one Welcome tab, read-only, items = the 3 actions, the folder's tree", "W1 Workspace.find?: a folder with its own lakefile is its own root (and a file in it)"; `welcome_mouse.txt` (7 shots); real: Finder-style launch, NSOpenPanel on `/tmp/rok4` |
| Session restore per project: open tabs, active tab, cursors, infoview / panel layout come back on launch, Open Folder, Open Recent, Welcome, root switch; missing files skipped with a count; View: Reopen Session Tabs | `Ideil/UI/SessionText.lean`, `Ideil/UI/Session.lean`, `Ideil/Project/Session.lean` | automatic; file `~/.config/ideil/sessions/<hash>` (`IDEIL_SESSION=path\|off`), saved 2 s after a change and before quit; palette "View: Reopen Session Tabs" | same; View menu | W2 (+ F-1, F-V rows) | `84_session_restore`; gui "W2 Session.ofText (toText s) == s", "W2 ofState: the A and the dirty B tab only (active B, its cursor)"; `scripts/gui-session-check.sh` (two mouse-only runs, run by gui-smoke); real: relaunch on `/tmp/rok4` restored both tabs and the dragged infoview width |
| Palette lists recently used commands first (detail `recently used`, `×` forgets one), ≤ 10 kept; Palette: Clear Recently Used; palette right-press menu (Clear / Forget "<title>" / Close) | `Ideil/UI/Commands.lean` (`Command.key`, `ofKey?`, `noMru`), `Ideil/UI/RunMru.lean` | automatic; file `~/.config/ideil/commands` (under `IDEIL_CONFIG`); recorded only when a command is run from the palette or a menu | same; menu-bar picks are recorded too | W3 (+ F-1, F rows) | `82_palette_mru`; gui "W3 keys: unique over Command.all", "W3 noMru: setLanguage, clearCommandMru, palette, quit; not save"; `palette_mru_mouse.txt`; real: relaunch shows `View: Toggle Sidebar`, `File: Save`, `Redraw Screen` first |

### Theme page

| Feature | Where (files) | TUI (how to use) | GUI (how to use) | Package | Test evidence |
|---|---|---|---|---|---|
| Theme editor fully by mouse: picker fields `◂R 86 ▸` (click / Shift nudges), `[OK] [Cancel] [Default]` row, title `[✓][✗]` (both box sizes; compact box keeps the flags), wheel on hue strip / grid / fields / slot list, slot action row `[fg…] [fg=dflt] [bg…] [bg=dflt] [B][I][U][R]`, key `D` = bg default, a click on the sample selects the slot that painted that cell (double click opens its picker) | `Ideil/UI/ThemeEditor.lean` (`SampleGeo`, `slotAtSample`), `Ideil/UI/ColorPicker.lean` (`Picker.wheel`), `Ideil/UI/ThemeSlot.lean` (`ofToken` exhaustive), `scripts/mac-drive.sh` (`wheel`) | palette "Preferences: Color Theme Editor"; SGR wheel and clicks | View > Color Theme Editor; wheel, click, double click | W5 (+ F-1 rows QA7-109/110) | `86_theme_mouse`; gui "W5: wheel ×3 over the list moves its first row, keeps Ln", "W5: a Down key clears wheelTop?, the selection is visible"; `theme_mouse.txt` (8 shots); real: wheel / buttons / nudges / sample click, compact box at 800×450 pt |

### Files and languages

| Feature | Where (files) | TUI (how to use) | GUI (how to use) | Package | Test evidence |
|---|---|---|---|---|---|
| Per-type languages: Markdown (nested `lean` fences Lean-lexed), TOML, JSON, YAML, Shell, Python highlighting; Lake basenames; Outline for headings / tables / defs; no engine (and no worker) for non-Lean tabs, which stay editable (`engine: -`); Unicode abbreviations only in Lean / Markdown; status `{} <Lang>` → Change Language Mode pick; tree dims only plain text; project-config notice | `Ideil/Lang/Lang.lean`, `Ideil/Lang/Scan.lean` (`Scan.Cache`), `Ideil/Lang/{MarkdownLex,TomlLex,JsonLex,YamlLex,ShellLex,PythonLex}.lean`, `Ideil/UI/Outline.lean`, `Ideil/UI/RunLang.lean` | automatic by extension; click `{} <Lang>` in the status bar (chrome on) or palette "Change Language Mode" | same; View > Change Language Mode… | C1 (+ F-1 QA7-111/116, F QA7-405) | `79_language_modes`; gui "C1 Lang.ofPath table", "C1 md: heading → keyword, bold/em/code/link"; `lang_mouse.txt`; real: `README.md` / `lakefile.toml` on `/tmp/rok4`, no `ideil-engine` child |
| Markdown preview tab: headings, paragraphs, fenced / indented code (Lean highlighted), nested lists, task boxes, quotes, rules, GFM tables, images as `[image: alt]`, autolinks; live 300 ms after edits; toolbar `[Edit source] [Open to the side]`; Enter folds / follows a link; links open via `/usr/bin/open`; hover docstrings rendered as Markdown (code spans coloured, no backticks) | `Ideil/UI/Markdown.lean`, `Ideil/UI/MarkdownState.lean`, `Ideil/UI/RunMarkdown.lean`, `Ideil/UI/Hover.lean` | palette "Markdown: Open Preview" / Ctrl-K V (to the side); Esc closes; mouse on headings / links / toolbar | Cmd-Shift-V, Ctrl-K V, View menu, text and tab context menus | C2 (+ F-1 QA7-108) | `83_markdown_preview`; gui "heading in mdHeading bold (C2)", "code span in mdCode, no backticks (C2)"; `markdown_mouse.txt`; real: `/tmp/rok4` README, blueprint README, a Mathlib docstring |
| Image tabs: PNG / GIF / BMP drawn, fit / 1:1 / zoom; toolbar `[Fit] [1:1] [+] [−]`; images listed in the tree; SVG opens as text with a message; JPEG shows its header in the status line only (Homebrew raylib has no JPG decoder: decision) | `Ideil/UI/Image.lean` (`probe?`), `Ideil/UI/RunImage.lean`, `c/ideil_gui_image.c` (58 lines, 8-entry texture cache), `scripts/gen-img-fixtures.py` | centred box `[image W×H FMT]` + toolbar + status; `+` / `−` / `f` change the zoom indicator; Esc closes | tree click; toolbar, Cmd-= / Cmd-−, wheel zoom; View > Image: Fit / Actual Size | C3 | `81_image_tab`; gui "probe: truncated PNG → none (C3)", "probe: b.jpg has a 4 KB APP1 before the SOF (C3)"; `image_mouse.txt`; real: 2240×1600 PNG fitted, Cmd-= → 150 % |

### Split editor

| Feature | Where (files) | TUI (how to use) | GUI (how to use) | Package | Test evidence |
|---|---|---|---|---|---|
| Two editor groups: split / join (on last close), the same file never open twice, infoview and engine follow the focused group, G1 / G2 in the status bar, border drag and double click (`UIConfig.splitWidth`, saved in the session), hide / show below `splitMinCols` 80, tab drag-and-drop between groups (and split-on-drop), Markdown preview to the side; each group has its own scrollbar (F-3) | `Ideil/UI/State.lean` (`EditorGroup`, `other?`, `activeGroup`), `Ideil/UI/Layout.lean` (split rects), `Ideil/UI/RunSplit.lean`, `Ideil/UI/View.lean` | Ctrl-\ splits; F6 cycles both groups; Ctrl-K 1 / Ctrl-K 2 / Ctrl-K J / Ctrl-K O; `│` column between groups; mouse focus, drag | Ctrl-\ (Cmd-\ is taken by 1Password 7 on this machine: QA7-104), Cmd-1 / Cmd-2, View menu (Split Editor Right, Join Editors, Focus First / Second Group, Move Tab to Other Group, Open to the Side), tab context menu; drag tabs and the border | C4 (+ F-1 QA7-115, F-2 QA7-207, F-3 QA7-311, F QA7-406) | `85_split_editor`; gui "split: isSplit, the right group focused with a blank untitled tab (C4)", "layout: text and text2 disjoint, widths sum to the editor width (C4)", "TUI render: │ in the border column, the other group's tab and text, G2 (C4)"; `split_mouse.txt`; real (V): tab drag across groups, border drag |

### Blueprint and Lean tools

| Feature | Where (files) | TUI (how to use) | GUI (how to use) | Package | Test evidence |
|---|---|---|---|---|---|
| Blueprint build / serve / stop / cancel (`lake exe vbp`), output in the Build panel with a `[Cancel]` button row while running, status item `▤ blueprint [:port]` (click → Blueprint: Open), Build: Cancel (SIGSTOP → TERM → CONT → KILL), server killed on quit | `Ideil/Project/Build.lean` (`BuildKind`, `vbpArgs`, `Run.cancel`), `Ideil/Project/Workspace.lean` (`blueprint?`), `Ideil/UI/RunBlueprint.lean`, `Ideil/UI/BuildPanel.lean` | palette "Blueprint: Build" / "Build and Serve" / "Stop Server" / "Open" / "Open in Browser", "Build: Cancel"; `≡` ▸ Blueprint (M3); click the status item / panel buttons | Blueprint menu (Build, Build and Serve, Stop Server, Open, Open in Web View, Open in Browser); Lean ▸ Cancel Build | B1 (+ F-2 QA7-203) | gui "B1 vbpArgs", "B1 parsePreviewUrl?", "B1 isBlueprintProgress" (60 checks in `B1Blueprint`); `tests/pty/test_b1.py` (`test_build_cancel_serve_open_stop`, `test_open_builds_first_and_quit_kills_server`, fake toolchain); `blueprint_build_mouse.txt` (6 shots); QA-2/Q: real build on `/tmp/rok4` |
| Blueprint reader tab: TOC with `[Rebuild] [Open in Web View] [Open in Browser]` (TUI hides the web-view button), chapter cards `▾ Theorem (label) ✓ Lean: Name [uses: …]`, folds, `Lean:` links jump to the declaration (manifest location or `findDecl`), `uses:` links jump to labels, find in page; reads Verso manifest schema 9 (Lean 4.34) and 10 (4.35) | `Ideil/Project/Html.lean` (tolerant tokenizer + DOM, `texToUnicode`), `Ideil/Project/Blueprint.lean` (`readSite`), `Ideil/UI/BlueprintSite.lean`, `Ideil/UI/Blueprint.lean`, `Ideil/UI/RunBlueprintDoc.lean` | "Blueprint: Open" (palette, `≡`, status item); Enter / Left / Right / Backspace / F5 (rebuild) / Esc; Ctrl-F; mouse on rows and buttons | same, Blueprint menu; click cards, folds, links, buttons | B2 (+ F-2 QA7-201/204/206/208, F QA7-402) | `88_blueprint_reader`; gui "B2 html: block kinds of chap-a", "B2 html: inline math, em, strong, link, text" (100 checks in `B2Blueprint`); `blueprint_reader_mouse.txt` (5 shots); real: 9 chapters / 123 cards on `/tmp/rok4`, `Lean:` → `Defs.lean` Ln 147 |
| Native web window (GUI): NSWindow `ideil.web` beside the editor with `◀ ▶ ⟳ Lean` strip and WKWebView; frame saved and reused (`UIConfig.webFrame`); `Lean` / `jump` events move the editor to the declaration; WebKit processes exit with the app; 16 ms idle peek only while open | `c/ideil_gui_web.m` (99 lines), `IdeilGui/Backend.lean`, `Ideil/UI/RunWeb.lean`, `Ideil/UI/State.lean` (`State.web`), Info.plist ATS local networking, lakefile `-framework WebKit` | no web view: Open in Web View falls back to the browser | View > Open URL in Web View… (prompt with a clickable accept row) / Close Web View; Blueprint > Open in Web View; Cmd-W or the red button closes it | B3 | gui "B3 stub: Open URL in Web View → web open https://example.org/", "B3 prompt: prefilled https:// otherwise" (`B3Web`); `web_view_mouse.txt` (`IDEIL_WEB_TRACE`); real: Mathlib docs page, `◀ ▶ ⟳`, frame persisted, load 4.8 s cold / 0.33 s warm; V: `◀ ▶ ⟳ Lean` by AX |
| Open Documentation: the doc-gen4 page of the symbol under the cursor (hosted roots Mathlib / Init / Std / Lean / Lake / Batteries / Aesop / Qq / ProofWidgets / Plausible / LeanSearchClient; project-local symbols get a message) | `Ideil/UI/DocsUrl.lean`, `Ideil/UI/RunDocs.lean`, `NavKind.docs` (tag 9); `IDEIL_DOCS_BASE` for tests | palette "Go: Open Documentation", `≡` ▸ Go, text context menu → system browser | Cmd-Shift-D, Go menu, text context menu → web window | B4 | gui "B4 moduleOfPath: the 8 cases", "B4 fullNameOfSignature: plain, attribute + keyword, «», universes, anonymous instance" (27 checks in `B4Docs`); `open_docs_mouse.txt` (3 shots); V: `Std.HashMap.insert` anchor 964 ms |
| Work queue (blueprint statements ready to prove first, `○ proof` / `? proof`) and project-wide Sorry Tracker (skips `--`, strings, nested block comments; open buffers win over disk), `[Refresh]`, one-click jumps, status `? N sorries` (hidden when 0 and never scanned), re-scan on save / F5 | `Ideil/UI/Sorries.lean`, `Ideil/UI/WorkQueue.lean`, `Ideil/UI/RunSorries.lean`, `Ideil/Project/Search.lean` (`sorryHits`) | palette "Blueprint: Work Queue" / "Lean: Sorry Tracker", `≡`, status-bar right-press panel menu; click rows / `[Refresh]` / the status item | Blueprint menu ▸ Work Queue / Sorry Tracker; same clicks | B5 | `89_sorry_tracker`, `90_work_queue`; gui "B5 scanLines: words only, comments / strings / block comments skipped, columns", "B5 declBefore: the nearest declaring line above" (90 checks in `B5Sorries`); `work_queue_mouse.txt`, `sorry_tracker_mouse.txt`; real: tracker on `/tmp/rok4` → 1 row (`Comparator/Challenge.lean:26:3 rho_irrational`) == grep, in 0.5 s |
| Scratchpad: `#eval` / `#check` panel evaluated in the active file's context (`λ> ` input, `✓` / `✗` rows), `[Run] [Clear] [History]`, Up / Down history (200 in `~/.config/ideil/scratch`, `IDEIL_SCRATCH_HISTORY=path\|off`), Ctrl-L clears; runaway `#eval` handled per engine (F-2 respawn, F-3 RSS cap, F-V embedded refusal) | `Ideil/Engine/{Types,Protocol,Worker,Supervised,External}.lean` (`Engine.evalScratch`, last engine field), `Ideil/UI/Scratch.lean`, `Ideil/UI/RunScratch.lean`, `Ideil/Project/ScratchFile.lean`, `NavKind.scratch` (tag 10) | palette "Lean: Scratchpad", `≡` ▸ Lean ▸ Scratchpad, panel `[Scratchpad]` tab; Enter runs, Esc leaves | Lean menu ▸ Scratchpad (was Blueprint until M3); buttons, a click on an output row re-runs it | B6 (+ F-2 QA7-202, F-3 QA7-308/311, F-V QA7-502) | engine fixture `scratch` (embedded == supervised, run.sh 289); gui "B6 pushHistory caps at 200, newest last" (78 checks in `B6Scratch`); `tests/pty/test_b6.py` (`test_eval_check_history_clear_esc`, `test_runaway_eval_refused_embedded_then_restart`, `test_engine_off_is_refused`); `scratchpad_mouse.txt`; real: `#eval (Finset.range 5).sum id` → `✓ 10` in 0.27 s |

### Mouse parity and menus

| Feature | Where (files) | TUI (how to use) | GUI (how to use) | Package | Test evidence |
|---|---|---|---|---|---|
| Dialogs with buttons for quit / close / overwrite / revert / replace-all / delete (old keys kept), Key Reference `[×]` / wheel / outside, completion click / wheel, hover wheel + `Go to Definition` row, find bar `[↑] [↓] [Aa] [×]` + `[Replace] [All]` (Find: Toggle Match Case, Alt-C), drag-select auto-scroll, horizontal wheel (SGR 66/67) and Shift-wheel | `Ideil/UI/Dialog.lean` (`DialogAction`, `Dialog`), `Ideil/UI/RunDialog.lean`, `Ideil/UI/Find.lean`, `IdeilGui/Script.lean` (`mouse hwheel`) | dialogs drawn as boxes with clickable buttons; keys as before | same, rounded boxes | M1 (+ F-3 QA7-305) | `92_dialogs_mouse`; gui "M1 dialog: button cells right-aligned, one space apart", "M1 quit: Ctrl-Q again quits" (93 checks in `M1Dialogs`); `dialogs_mouse.txt` (6 shots); V: hwheel + Shift-wheel, completion click |
| Mouse targets everywhere: GUI scrollbars (editor, tree, infoview, panel, terminal; drag + track paging), gutter clicks (diagnostic, lightbulb, declaration marks, git bars → Show diff / Revert hunk / Diff with HEAD), every status item clickable (engine, kernel / check menu, `N fixes`, F1, file menu, `⑂ branch` menu), tab strip wheel / middle-click / reorder drag / `‹ ›`, breadcrumbs file menu, panel single-click jumps and `+` `⟳`, Explorer New File / New Folder / Rename / Delete (with M1's dialog), outline wheel | `Ideil/UI/Scrollbar.lean`, `Ideil/UI/RunMouse.lean` (`gutterMouse`, `tabStripMouse`, `crumbMouse`, `scrollbarMouse`), `Ideil/UI/RunChrome.lean` (`StatusHit`), `Ideil/UI/RunTreeOps.lean` | SGR mouse on the same targets (no scrollbars in the terminal); palette "Explorer: New File…" etc. | click / drag / middle-click / wheel; File ▸ Explorer group; tree context menu | M2 (+ F-V QA7-505) | `93_mouse_targets`; gui "M2 thumb: 200 lines in 35 rows", "M2 topFor ∘ thumb is the identity at every position (50 in 24)" (165 checks in `M2Mouse`); `targets_mouse.txt` (15 shots); V: scrollbar / border drags, status items, git hunk menu → Revert hunk |
| Menus everywhere: one menu tree (`MenuTree.lean`) feeds the macOS bar (IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window) and the TUI `≡` two-level menu; status-bar right press → panel menu (Problems / Build / Terminal / Search / Audit / Work Queue / Sorries / Scratchpad) + Key Reference; View: Toggle Scrollbars; coverage test (every command in a menu or context menu, with an exemption list); command bar on by default in the TUI at ≥ 100 columns (decision for the user) | `Ideil/UI/MenuTree.lean`, `IdeilGui/Menu.lean`, `Ideil/UI/RunMenu.lean` (`openSubmenu`), `Ideil/UI/ContextMenu.lean` (`forStatusPanel`), `Ideil/UI/RunBounds.lean` (`barPrefs`) | `≡` on the command bar (100+ columns, or `IDEIL_COMMAND_BAR=on`); Right / Enter opens a submenu, Left goes back; right press on the status bar | menu bar; `≡` on the bar too | M3 (+ F-3 QA7-302/303, F QA7-401) | `94_tui_menus`; gui "M3 bar: IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window", "M3 Git = Commit…, Stash, Refresh \| Diff with HEAD" (92 checks in `M3Menus`); `menus_mouse.txt` (7 shots); `scripts/mac-menu-check.sh` PASS (from F on) |

### Added by the fix passes

One row per user-visible fix (rows not reproduced or tooling-only are left out: QA7-104, 115, 206,
310, 503 not reproduced; QA7-504 is a test-script fix). BUGS rows in `docs/qa/BUGS.md`; decisions in
`docs/decisions/WP4-F1-fixes.md`, `WP4-F2-fixes.md`, `WP4-F3-fixes.md`, `WP4-F-fixes.md`,
`WP4-FV-fixes.md`.

| Feature | Where (files) | TUI (how to use) | GUI (how to use) | Package | Test evidence |
|---|---|---|---|---|---|
| `open -a IDEIL.app <path>` into a running instance opens the path, no freeze (GLFW replaced the app delegate; AppKit's failure alert ran `NSAlert runModal` inside the idle wait) (QA7-101, P1) | `c/ideil_gui_open.m` (owns the open-documents Apple Event, 82 lines), `c/ideil_gui_idle.m` (`ideil_gui_wake`), `IdeilGui/Backend.lean` (`pollOpen` → `AppMsg.openPaths`) | n/a | `open -a IDEIL.app <dir or file>`, Dock / Finder drops | F-1 | gui "QA7-101 openPaths: a folder becomes the workspace, then the file opens"; real: 20 `open -a` into one instance; V: ≤ 3 s, no freeze |
| Keyboard focus back in the editor after the native Open panel (QA7-102) | `c/ideil_gui_open.m` | n/a | File > Open Folder… | F-1 | real (F-1, V) |
| Path prompt checks the folder (`No such folder`), `//` restarts at `/`; `/` and temp dirs never recorded as projects (QA7-103, 105) | `Ideil/UI/RunWorkspace.lean` (`typedPath`, `AppJob.checkPath`) | path prompt | path prompt fallback | F-1 | gui "QA7-103 typedPath: an absolute path after the prefilled one starts at /", "QA7-105 / is refused (no switch, not recorded)"; `test_f1r4.py` `test_qa7_103_typed_folder_checked` |
| A corrupt session file is moved aside (`<file>.bad`) with one message; restored tabs no longer scrolled sideways (QA7-106, 107) | `Ideil/Project/Session.lean`, `Ideil/UI/SessionText.lean`, `Ideil/UI/App.lean` (`initialState`) | automatic | automatic | F-1 | gui "F1 QA7-106 loadFrom: ignored, moved to .bad, the reason said once", "QA7-107 restored at column 60: column 1 stays visible in a wide pane" |
| Markdown `<http://…>` autolinks (QA7-108) | `Ideil/UI/Markdown.lean` | preview | preview | F-1 | gui "QA7-108 <http://…> is a link, <span> stays HTML" |
| Theme picker: no `(edited)` after Cancel; wheel up raises values (QA7-109, 110) | `Ideil/UI/ColorPicker.lean`, `Ideil/UI/ThemeEditor.lean` | theme page | theme page | F-1 | gui "F1 QA7-109 picker", "QA7-110 wheel up on R raises it" |
| Non-text tabs (Welcome, theme, image) show no Spaces / UTF-8 / LF / `{}` items; MRU rows keep a `recent` tag at 80 columns (QA7-111, 112) | `Ideil/UI/Chrome.lean`, `Ideil/UI/QuickPick.lean` | status bar, palette | same | F-1 | gui "QA7-111 Welcome / theme tab: no Spaces / UTF-8 / LF / {} item", "QA7-112 each MRU row says `recently used` (or `recent`) at 80 columns" |
| Open File with no folder roots at the file's project (QA7-113) | `Ideil/UI/RunWorkspace.lean` | Open File | File > Open File… | F-1 | gui "QA7-113 Open File with no folder asks for the file's project first"; `test_f1r4.py` `test_qa7_113_open_file_no_folder` |
| Infoview auto-shows at the widest width that fits (≥ 40) (QA7-114) | `Ideil/UI/Layout.lean` (`autoInfoWidth`) | automatic | automatic | F-1 | gui "QA7-114 autoInfoWidth: 55 does not fit at 140 with the sidebar, a narrower one does" |
| Engine shut down when no open tab needs it (TOML → Lean → TOML) (QA7-116) | `Ideil/UI/EngineBridge.lean` (`pollNoEngine`) | automatic | automatic | F-1 | gui "QA7-116 a tab changed away from Lean: no tab needs the engine, .docSwitched" |
| Reader `Lean:` jump reuses the open tab when the manifest names the file under its realpath (`/private/tmp/…`) (QA7-201, P2) | `Ideil/Project/Blueprint.lean` (`respellUnder`), `Ideil/UI/App.lean` (`sameOpenFile`) | reader tab | reader tab | F-2 | gui "QA7-201 respellUnder: under the real root → under the root"; Q: jump to `Defs.lean` Ln 147 with no duplicate tab |
| Runaway scratchpad `#eval` on the supervised engine: the worker is replaced after the 10 s timeout (was: kept evaluating, 23 GB) (QA7-202, P2) | `Ideil/Engine/Supervised.lean` (`evalScratch`) | scratchpad | scratchpad | F-2 | engine-unit "QA7-202: a new worker (pid changed), the note says so", "QA7-202: the next scratch command answers in the new worker" |
| Blueprint build output: only lint lines for files under the root reach Problems, progress lines dropped (QA7-203) | `Ideil/Project/Build.lean` (`parseOutputFor`) | Build panel / Problems | same | F-2 | gui "QA7-203 parseOutputFor: the located lines, never a progress line" |
| TUI reader TOC hides `[Open in Web View]`; panel header hint truncated with `…` before the buttons; untitled split tab shows its bare name in the breadcrumbs; `View Full Graph` spaced (QA7-204, 205, 207, 208) | `Ideil/UI/Blueprint.lean` (`tocLines`), `Ideil/UI/Panel.lean` (`fitHint`), `Ideil/UI/Chrome.lean`, `Ideil/Project/Html.lean` (`isAtomTag`) | reader, panel, split | same | F-2 | gui "QA7-204 tocLines: the web-view button only when asked", "QA7-205 fitHint: whole, cut to `…`, dropped under the minimum", "QA7-208 Html.parse: `View Full Graph` …"; `test_f2r4.py` (`test_qa7_207_split_untitled_crumbs`, `test_qa7_205_hint_before_buttons_80_cols`) |
| Untitled placeholder writable after Open Folder, with its bare name in the breadcrumbs (QA7-301, 306) | `Ideil/UI/RunWorkspace.lean`, `Ideil/UI/State.lean`, `Ideil/UI/Chrome.lean` | automatic | automatic | F-3 | gui "F3 QA7-306 the placeholder's breadcrumb is its bare name, not the cwd's segments"; `test_f3r4.py` `test_qa7_301_placeholder_writable_after_open_folder` |
| Long menus scroll with `▲/▼ N more` (QA7-302) | `Ideil/UI/ContextMenu.lean`, `Ideil/UI/RunMenu.lean` | `≡` ▸ View at 24 rows | same | F-3 | gui "QA7-302 120×24 View: every item kept, the box is the screen's height, it scrolls"; `test_f3r4.py` `test_qa7_302_view_menu_scrolls_at_24_rows` |
| TUI below 100 columns: the status-bar menu gains `Menu ▸` (the whole tree) while the command bar is hidden (QA7-303) | `Ideil/UI/ContextMenu.lean` (`forStatusPanel`) | right press on the status bar | n/a (bar shown) | F-3 | gui "QA7-303 80 columns: no command bar"; `test_f3r4.py` `test_qa7_303_status_menu_opens_the_tree_without_the_bar` |
| `.input` quick picks get a clickable accept row: `[Search]` / `[Replace]` / `[Rename]` / `[Commit]` / `[Save]` (so Replace All is reachable by mouse) (QA7-304) | `Ideil/UI/RunSearch.lean`, `Ideil/UI/RunNav.lean`, `Ideil/UI/RunGit.lean`, `Ideil/UI/RunDisk.lean`, `Ideil/UI/RunCore.lean` | click the row | click the row | F-3 | gui "QA7-304 Find in Files… shows `[Search]` with the query as its detail"; `input_picks_mouse.txt` |
| `[Save]` on the Close Tab dialog saves and closes (QA7-305) | `Ideil/UI/RunDialog.lean` | dialog | dialog | F-3 | gui "QA7-305 the Close Tab dialog"; `test_f3r4.py` `test_qa7_305_close_dialog_save_closes_the_tab` |
| 12-row panel message fits; scratchpad with a TOML tab active hints "open a writable .lean tab"; Quick Fix with the engine off answers at once (QA7-307, 308, 309) | `Ideil/UI/RunPanel.lean`, `Ideil/UI/RunScratch.lean`, `Ideil/UI/CodeActions.lean` | automatic | automatic | F-3 | gui "QA7-307 40×12 GUI: the bar is shown, the panel cannot", "QA7-308 a TOML tab …", "F3 QA7-309 engine off: `No code actions (engine off)`, no request" |
| Scratchpad memory cap on the supervised worker: RSS growth over `IDEIL_SCRATCH_RSS_MB` (default 8192, polled every 500 ms) stops the runaway and replaces the worker (QA's 44 GB → peak ≈ 10 GB; Q: stopped at 11.5 GB) (QA7-311) | `Ideil/Engine/Supervised.lean` | scratchpad | scratchpad | F-3 | engine-unit "QA7-311: the runaway is stopped by the memory cap, long before the 10 s budget", "QA7-311: with the cap off a 2-million list evaluates" |
| Split's other group has its own scrollbar (QA7-311, second part) | `Ideil/UI/Scrollbar.lean`, `Ideil/UI/View.lean` | n/a | automatic | F-3 | gui "QA7-311 split: two text rects, the left group focused" |
| `≡`-tree picks recorded in the palette MRU (QA7-401) | `Ideil/UI/RunMenu.lean` (`runMenuItem`) | `≡` | `≡` | F | gui "QA7-401 GUI ≡ ▸ View ▸ Toggle Sidebar runs (the sidebar hides)"; `test_fr4.py` `test_qa7_401_menu_tree_pick_in_mru` |
| Blueprint Summary page: label, value, status as separate words (QA7-402) | `Ideil/Project/Html.lean` | reader | reader | F | gui "QA7-402 Html.parse: label, value and status are separate words" |
| GUI draws U+1D00–1DBF modifier letters (`ᵏ ᵢ ᵀ`) via Courier New as the last on-demand glyph file (QA7-403, P2) | `c/ideil_gui_glyphs.c` (79 lines) | n/a | automatic | F | gui "QA7-403 the on-demand fonts include Courier New (U+1D00-1DBF)"; gui-regress `qa7_403_modifiers.txt` |
| Path prompt resolves typed relative paths and `~/` against the listed folder (QA7-404) | `Ideil/UI/RunWorkspace.lean` (`resolveTypedDir`) | Open Folder prompt | prompt fallback | F | gui "QA7-404 resolveTypedDir: `../sB/` under the listed folder, `~/x/` under HOME, …"; `test_fr4.py` `test_qa7_404_relative_path_in_open_folder` |
| Lean → Markdown → Lean tab switch keeps the supervised worker (QA7-405) | `Ideil/UI/EngineBridge.lean` (`switchKeepsDoc`) | automatic | automatic | F | gui "QA7-405 switchKeepsDoc: back to the engine's own document (same kind, same workspace)"; `test_fr4.py` `test_qa7_405_switch_keeps_supervised_worker`, `test_qa7_405_switch_keeps_mathlib_worker` |
| Untitled tabs (New File, split / Close Tab placeholders) get no engine until Save As names them: status `engine: - (untitled)` (behaviour change; was elaborated against the app cwd's Lake project) (QA7-406, P2) | `Ideil/UI/EngineBridge.lean` | automatic | automatic | F | gui "QA7-406 the split's focused group is the untitled placeholder" |
| Rename Symbol refuses keywords / tactics / numbers / comments / strings: `Nothing to rename here` (QA7-407) | `Ideil/UI/RunNav.lean` | F2 / palette | same | F | gui "QA7-407 on `theorem`: `Nothing to rename here`, no prompt"; `test_fr4.py` `test_qa7_407_rename_on_keyword` |
| Session keyed on the folder's realpath: `/tmp/x` and `/private/tmp/x` share one session (QA7-501) | `Ideil/Project/Session.lean` (`Session.canonical`) | automatic | automatic | F-V | gui "QA7-501 canonical: /tmp and /private/tmp are one key"; `test_fvr4.py` `test_qa7_501_other_spelling_restores_the_tabs` |
| The app's embedded engine refuses `#eval` / `#eval!` / `run_cmd` / `run_elab` / `run_meta` / `#guard` in the scratchpad with a hint to use the supervised engine (no in-process cap is possible: 1.7 → 17 GB in 3 s); `#check` / `#print` / `#reduce` still run (QA7-502, P2, decision (a)) | `Ideil/Engine/Types.lean` (`guardEmbeddedScratch`), `Ideil/UI/EngineBridge.lean` | scratchpad with `IDEIL_ENGINE=embedded` | same | F-V | gui "QA7-502 guardEmbeddedScratch: #eval refused without running, #check goes through"; `test_b6.py` `test_runaway_eval_refused_embedded_then_restart` |
| GUI status bar: file label and `[i/n]` get a fixed width per window width, so items no longer shift ~10 columns (QA7-505) | `Ideil/UI/View.lean` (`chromeNameSlot`) | n/a | automatic | F-V | gui "QA7-505 120 cols: the short spelling, 160 cols: the whole path" |

---

## (c) Key map

Built from `KeyMap.table` (83 single-key bindings) and `KeyMap.chords` (11 second keys after `Ctrl-K`) in
`Ideil/UI/KeyMap.lean`, run through the same rules as `KeyMap.tuiKeysFor`, `KeyMap.guiKeysFor` and
`KeyMap.macLabel` / `macOwned`, for every command in `Command.all` (`Ideil/UI/Commands.lean`, **131 commands**, in
palette order; round 3 had 85). The rows were produced by a scratch script that parses the two tables,
`Command.all`, `title`, `guiOnly` and `hidden`, and applies those rules; nothing was typed in from memory. A diff of
the script's output against the round-3 table: every round-3 command keeps exactly the keys it had.

- **TUI** lists the bindings without `gui := true`. Commands with no key say "(palette)" (most of them are also in
  a menu, see (d)). `— (GUI only)`: `Command.guiOnly` (Zoom In/Out/Reset, Open URL in Web View…, Close Web View,
  Blueprint: Open in Web View, View: Toggle Scrollbars); the terminal's palette hides them. `(hidden)`:
  `Command.hidden` (Open Path = the path prompt's Enter, Explorer: Accept Name = the name prompt's Enter); the palette
  never lists them. So the palette lists 129 commands in the GUI and 122 in the TUI. (`setLanguage n` and
  `scratchFill t` carry an argument and are not in `Command.all`.)
- **GUI (macOS)** lists the GUI-only bindings first, then the shared ones, and writes `Ctrl-` as `Cmd-`
  (`KeyMap.macLabel`). The palette, the key reference (`helpLines gui`), the context menus, the `≡` menu and the
  menu bar all show this list (the menu bar only its first label, see (d)). 59 commands have a TUI key, 67 a GUI key.
- In the GUI, Cmd and Ctrl both set the Ctrl bit (`c/ideil_gui.c`, bit 24), so a physical Ctrl-S also saves. Cmd
  also sets `Mods.cmd` (bit 27), which the terminal panel and the scratchpad read (any Cmd key passes through to the
  IDE, `RunTerminal.termPassThrough`).
- `KeyMap.macOwned` keeps `Ctrl-` in the label for keys whose `Cmd-` form macOS takes for itself: Ctrl-H (Cmd-H is
  Hide), Ctrl-Space (Spotlight), Ctrl-Tab (the app switcher) and `` Ctrl-` `` (window cycling). Only these four keys are
  affected. Because Cmd-H is Hide, Replace in the GUI is Ctrl-Alt-F, shown as Cmd-Alt-F; a real Ctrl-H still works.
- **Cmd-\\ on this Mac.** Cmd-\\ is 1Password 7's global fill hotkey on the M2 Ultra: the key-down never reaches IDEIL
  and 1Password's overlay then eats the next keys until Esc (QA7-104, not reproduced as an IDEIL bug; V row 6a). Ctrl-\\
  (bound in both shells) split on real input in the GUI (V 6a); View ▸ Split Editor Right always works. In a terminal Ctrl-\\ is byte 0x1c.
- Editor-scoped bindings (`scope := .editor`) are unchanged: Toggle Line Comment (all three keys), Duplicate Line,
  Move Line Up/Down, Cursor Word Left/Right, Delete Word Left/Right, Rename Symbol and Trigger Completion. Every other
  binding works from any pane. F5 works from any pane and also refreshes git; on the blueprint reader tab it rebuilds
  the site (`bpKey`, which runs before the key map), and with the Sorries tab focused it also re-scans the sorries
  (`RunSorries` update hook). In the TUI, Shift-F5..F12 also arrive in Terminal.app's VT220 form (unchanged since F-V
  of round 3).
- On an image tab, View: Zoom In / Zoom Out / Reset Zoom (Cmd-= / Cmd-- / Cmd-0) zoom the image instead of the font
  (`IdeilGui.Loop.zoomEvents` leaves them to the reducer; `RunImage.handle`: Reset = fit).

| Command | TUI | GUI (macOS) |
|---|---|---|
| File: Save | Ctrl-S | Cmd-S |
| Quit | Ctrl-Q | Cmd-Q |
| Undo | Ctrl-Z | Cmd-Z |
| Redo | Ctrl-Y | Cmd-Shift-Z, Cmd-Y |
| Redraw Screen | Ctrl-L | Cmd-L |
| Lean: Restart Engine | Ctrl-R | Cmd-R |
| Lean: Build Project (lake build) | F7 | Cmd-Shift-B, F7 |
| Cut | Ctrl-X | Cmd-X |
| Copy | Ctrl-C | Cmd-C |
| Paste | Ctrl-V | Cmd-V |
| Select All | Ctrl-A | Cmd-A |
| Find | Ctrl-F | Cmd-F |
| Replace | (palette) | Cmd-Alt-F, Ctrl-H |
| Find Next | F3 | F3 |
| Find Previous | Shift-F3 | Shift-F3 |
| Replace One | (palette) | (palette) |
| Replace All | (palette) | Cmd-Alt-Enter |
| Go to Line… | Ctrl-G | Cmd-G |
| Show All Commands | F1 | Cmd-Shift-P, F1 |
| Go to File… | Ctrl-P | Cmd-P |
| Go to Symbol in File… | Ctrl-T | Cmd-Shift-O, Cmd-T |
| Help: Key Reference | (palette) | (palette) |
| Toggle Line Comment | Ctrl-/, Ctrl-K Ctrl-C, Ctrl-K Ctrl-U | Cmd-/, Cmd-K Cmd-C, Cmd-K Cmd-U |
| Duplicate Line | Ctrl-D | Cmd-D |
| Move Line Up | Alt-Up, Ctrl-Shift-Up | Alt-Up, Cmd-Shift-Up |
| Move Line Down | Alt-Down, Ctrl-Shift-Down | Alt-Down, Cmd-Shift-Down |
| Cursor Word Left | Ctrl-Left, Esc b | Cmd-Left, Esc b |
| Cursor Word Right | Ctrl-Right, Esc f | Cmd-Right, Esc f |
| Delete Word Left | Alt-Backspace | Cmd-Backspace, Alt-Backspace |
| Delete Word Right | Alt-D, Alt-Delete | Cmd-Delete, Alt-D, Alt-Delete |
| Next Problem | F8, Ctrl-E | F8, Cmd-E |
| Previous Problem | Shift-F8 | Shift-F8 |
| View: Problems | F10 | Cmd-Shift-M, F10 |
| View: Toggle Sidebar | Ctrl-B | Cmd-B |
| Focus Next Pane | F6 | F6 |
| Lean: Toggle Infoview | F9 | Cmd-Shift-Enter, F9 |
| Infoview: Pin/Unpin | Ctrl-K Ctrl-P | Cmd-K Cmd-P |
| Go to Definition | F12, Ctrl-] | F12, Cmd-] |
| Go Back | Alt-Left, Ctrl-O | Alt-Left, Cmd-O |
| Go Forward | Alt-Right | Alt-Right |
| Show Hover | F4, Ctrl-K Ctrl-I | Cmd-K Cmd-I, F4 |
| Find All References | Shift-F12 | Shift-F12 |
| Rename Symbol | F2 | F2 |
| Trigger Completion | Ctrl-Space | Ctrl-Space |
| File: New File | (palette) | (palette) |
| Close Tab | Ctrl-W | Cmd-W |
| Next Tab | Ctrl-PgDn | Cmd-PgDn |
| Previous Tab | Ctrl-PgUp | Cmd-PgUp |
| Reveal in Sidebar | (palette) | (palette) |
| Sidebar: Refresh | F5 | F5 |
| View: Zoom In | — (GUI only) | Cmd-= |
| View: Zoom Out | — (GUI only) | Cmd-- |
| View: Reset Zoom | — (GUI only) | Cmd-0 |
| Toggle Unicode Abbreviations | (palette) | (palette) |
| File: Save All | (palette) | (palette) |
| Focus Previous Pane | Shift-F6 | Shift-F6 |
| Sidebar: Narrower | Ctrl-Shift-Left | Cmd-Shift-Left |
| Sidebar: Wider | Ctrl-Shift-Right | Cmd-Shift-Right |
| File: Restore from Recovery Copy | (palette) | (palette) |
| Show Context Menu | Shift-F10 | Shift-F10 |
| Close Other Tabs | (palette) | (palette) |
| File: Copy Path | (palette) | (palette) |
| Preferences: Color Theme… | (palette) | (palette) |
| Preferences: Save Theme | (palette) | (palette) |
| Preferences: Dark+ Theme (Reset) | (palette) | (palette) |
| Preferences: Light Theme | (palette) | (palette) |
| Preferences: Dark 16-Colour Theme | (palette) | (palette) |
| Preferences: Custom Theme (theme.conf) | (palette) | (palette) |
| View: Toggle Terminal | `` Alt-` `` | `` Ctrl-` ``, `` Alt-` `` |
| Terminal: Kill Shell | (palette) | (palette) |
| Infoview: Wider | Ctrl-Alt-Left | Cmd-Alt-Left |
| Infoview: Narrower | Ctrl-Alt-Right | Cmd-Alt-Right |
| View: Toggle Error Lens | (palette) | (palette) |
| Search: Find in Files… | Alt-Shift-F, Ctrl-K Ctrl-F | Cmd-Shift-F, Alt-Shift-F, Cmd-K Cmd-F |
| Search: Replace in Files… | (palette) | Cmd-Shift-H |
| Git: Commit… | (palette) | (palette) |
| Git: Stash | (palette) | (palette) |
| Git: Refresh | (palette) | (palette) |
| Git: Diff with HEAD | (palette) | (palette) |
| Compare: Active File with… | (palette) | (palette) |
| Comparator: Audit Challenge vs Solution | (palette) | (palette) |
| Preferences: Color Theme Editor | (palette) | (palette) |
| Preferences: Reset Theme | (palette) | (palette) |
| Quick Fix… | Alt-Enter | Cmd-., Alt-Enter |
| File: Revert File | (palette) | (palette) |
| File: Open Folder… | (palette) | (palette) |
| File: Open File… | (palette) | (palette) |
| File: Open Recent… | (palette) | (palette) |
| View: Welcome | (palette) | (palette) |
| File: Close Folder | (palette) | (palette) |
| Open Path | (hidden) | (hidden) |
| Image: Fit to Window | (palette) | (palette) |
| Image: Actual Size | (palette) | (palette) |
| Change Language Mode | (palette) | (palette) |
| Palette: Clear Recently Used | (palette) | (palette) |
| Markdown: Open Preview | (palette) | Cmd-Shift-V |
| Markdown: Open Preview to the Side | Ctrl-K V | Cmd-K V |
| View: Split Editor Right | `Ctrl-\` | `Cmd-\` |
| View: Join Editors | Ctrl-K J | Cmd-K J |
| View: Focus First Editor Group | Ctrl-K 1 | Cmd-1, Cmd-K 1 |
| View: Focus Second Editor Group | Ctrl-K 2 | Cmd-2, Cmd-K 2 |
| View: Focus Other Editor Group | Ctrl-K O | Cmd-K O |
| View: Move Tab to Other Group | (palette) | (palette) |
| View: Open to the Side | (palette) | (palette) |
| View: Reopen Session Tabs | (palette) | (palette) |
| View: Open URL in Web View… | — (GUI only) | (palette) |
| View: Close Web View | — (GUI only) | (palette) |
| Blueprint: Build | (palette) | (palette) |
| Blueprint: Build and Serve | (palette) | (palette) |
| Blueprint: Stop Server | (palette) | (palette) |
| Blueprint: Open | (palette) | (palette) |
| Blueprint: Open in Web View | — (GUI only) | (palette) |
| Blueprint: Open in Browser | (palette) | (palette) |
| Build: Cancel | (palette) | (palette) |
| Go: Open Documentation | (palette) | Cmd-Shift-D |
| Lean: Scratchpad | (palette) | (palette) |
| Scratchpad: Run | (palette) | (palette) |
| Scratchpad: Clear | (palette) | (palette) |
| Scratchpad: History… | (palette) | (palette) |
| Find: Toggle Match Case | (palette) | (palette) |
| Explorer: New File… | (palette) | (palette) |
| Explorer: New Folder… | (palette) | (palette) |
| Explorer: Rename… | (palette) | (palette) |
| Explorer: Delete… | (palette) | (palette) |
| Explorer: Accept Name | (hidden) | (hidden) |
| Terminal: New Shell | (palette) | (palette) |
| Search: Run Last Search Again | (palette) | (palette) |
| Blueprint: Work Queue | (palette) | (palette) |
| Blueprint: Refresh Work Queue | (palette) | (palette) |
| Lean: Sorry Tracker | (palette) | (palette) |
| View: Toggle Scrollbars | — (GUI only) | (palette) |

**New in round 4** (all of `KeyMap.table` / `KeyMap.chords` that is new; the rest of the table is round 3's):

| Key (TUI / GUI label) | Command | Package | Notes |
|---|---|---|---|
| `Ctrl-\` / `Cmd-\` | View: Split Editor Right | C4 | Cmd-\\ is taken by 1Password 7 on this Mac (QA7-104); Ctrl-\\ (0x1c in a terminal) is bound in both shells and split on real input in the GUI (V 6a) |
| Ctrl-K 1 / Cmd-K 1, and Cmd-1 (GUI only) | View: Focus First Editor Group | C4 | Ctrl-1 has no terminal byte, so the TUI has the chord only |
| Ctrl-K 2 / Cmd-K 2, and Cmd-2 (GUI only) | View: Focus Second Editor Group | C4 | as above |
| Ctrl-K O / Cmd-K O | View: Focus Other Editor Group | C4 | |
| Ctrl-K J / Cmd-K J | View: Join Editors | C4 | |
| Ctrl-K V / Cmd-K V | Markdown: Open Preview to the Side | C2 | the second key is a plain `v` |
| Cmd-Shift-V (GUI only; `Ctrl-Shift-V` in the table) | Markdown: Open Preview | C2 | TUI: palette, View menu, the tab / text context menus |
| Cmd-Shift-D (GUI only; `Ctrl-Shift-D` in the table) | Go: Open Documentation | B4 | TUI: palette, Go ▸ Open Documentation, the text context menu |

The other 38 new commands of round 4 (W1 Open Folder / File / Recent / Close Folder / Welcome and the hidden Open Path, C1 Change Language
Mode, C3 Image: Fit / Actual Size, W2 Reopen Session Tabs, W3 Palette: Clear Recently Used, C4 Move Tab to Other
Group / Open to the Side, B3 the web view pair, B1 the seven Blueprint / Build: Cancel commands, B5 Work Queue /
Refresh Work Queue / Sorry Tracker, B6 Scratchpad and its Run / Clear / History, M1 Find: Toggle Match Case, M2 the
Explorer group (Accept Name hidden) / Terminal: New Shell / Search: Run Last Search Again, M3 View: Toggle Scrollbars) have no global key:
palette and menus. The round-4 keys that are local to a tab or panel are below; they do not go through `KeyMap.table`
and so are not in the key reference.

**Tab- and panel-local keys** (handled before the key map, only while that tab / panel / overlay has the focus and
no overlay or mode is open; a key not listed falls through to the key map):

| Where | Keys | Source |
|---|---|---|
| Find bar (focused) | Enter next (Alt-Enter replaces all; on the replace field Enter replaces one); Up/Down, F3/Shift-F3 next/previous; Tab switches fields; Ctrl-F again shows the replace row; **Alt-C** cycles match case smart → on → off (`[Aa]`, M1); Esc closes | `RunPanel.findKey` |
| Blueprint reader tab (B2) | **Esc** closes the tab; **Enter** runs the action under the cursor (fold a card, open a chapter, `◀ Contents`, a button, the row's first link); **Left** folds the card / proof (again: to the card's first row), **Right** unfolds; **Backspace** back to the contents; **F5** rebuilds and re-reads the site. Movement keys, the wheel and Ctrl-F as on any tab | `RunBlueprintDoc.bpKey` |
| Markdown preview tab (C2) | **Esc** closes; **Enter** folds / unfolds a heading row, or follows the row's first link | `RunMarkdown.mdKey` |
| Image tab (C3) | `+` / `=` zoom in, `-` zoom out, `1` actual size, `f` fit, Esc closes; Cmd-= / Cmd-- / Cmd-0 (GUI) zoom the image (Cmd-0 = fit) | `RunImage.imageKey`, `RunImage.handle` |
| Scratchpad panel (B6, focused) | text keys edit the input; **Enter** runs; Up/Down browse the history; PgUp/PgDn scroll the rows; Home/End, Ctrl-A/Ctrl-E line start/end; Ctrl-U clears the input; Ctrl-W / Alt- or Ctrl-Backspace delete a word; Ctrl-V pastes; **Ctrl-L** clears the rows (a physical Ctrl-L: in the GUI Cmd-L passes through to Redraw Screen, as every Cmd key does); Esc gives the keys back to the editor; Tab is swallowed. F6/Shift-F6, Ctrl-Q, `` Alt-` ``, zoom pass through; other Ctrl chords (Ctrl-R) act as usual | `RunScratch.scratchKey` |
| Sorries tab (B5, focused) | F5 re-scans (besides F5's tree / git refresh) | `RunSorries` update hook |
| Theme editor tab, slot list (W3-U10b + W5) | Enter fg picker, `b` bg picker, `i` / `u` italic / underline, `d` fg → default, **`D` bg → default** (W5), Ctrl-S saves the theme, Esc closes; a movement key leaves the wheel's scrolled view | `ThemeEditor.themeEditorKey` |
| Theme editor, colour picker | Esc cancels (restores), Enter applies, Tab next field, Left/Right adjust the field (Shift: hue 1° / grid fine / R G B ±16), Space toggles a flag on the flags row, hex digits / `#` / paste type a colour, Backspace edits it | `ColorPicker.Picker.key` |
| Dialogs (M1: quit, close, overwrite, replace-all, delete) | Left/Up, Right/Down, Tab/Shift-Tab move the button; Enter or Space presses it; Esc cancels; the old message-line keys still work (Ctrl-Q again, Ctrl-S, Ctrl-W again) | `RunDialog.dialogKey`, `Dialog.keys` |
| Context menus and the `≡` menu (M3, F-3) | Up/Down; Home/PgUp first, End/PgDn last (a menu taller than its box scrolls, `▲ N more` / `▼ N more` rows); Enter runs (on a `≡` top-level row opens the submenu); Right opens a submenu, or in a submenu goes to the next menu; Left back to the parent; Esc closes everything | `RunMenu.menuKey` |
| Key Reference (M1) | Esc / F1 close; Up/Down/PgUp/PgDn/Home scroll | `Update` |
| Web window (B3, GUI) | Cmd-W closes it and the keys return to the editor (V row 5i) | native window |

The non-command keys of round 3 still hold: Esc's close order, Alt-1..9 for tab N, Ctrl-click / Cmd-click to the
definition, Shift + movement to select, the infoview / panel / sidebar keys, the terminal pass-through, and the
macOS Option-key caveat (Option + a letter or digit composes a character, so Alt-1..9, Alt-D, Alt-Shift-F, Alt-C and
`Esc b` / `Esc f` type text in the GUI; from reading `IdeilGui.Keys.decodeEvents`, not re-tested in round 4).

## (d) Menus

### macOS menu bar and the `≡` menu (one tree, M3)

Both shells' command menus now come from one table, `MenuTree.menus` in `Ideil/UI/MenuTree.lean` (round 4 M3;
`docs/decisions/WP4-M3-menus.md`). The macOS bar is `IdeilGui/Menu.lean`'s `menus = appMenu ++ MenuTree.names.map
ofTree ++ windowMenu`, displayed by `c/ideil_gui_menu.m` (unchanged). The bar reads **Apple, IDEIL, File, Edit, View,
Go, Lean, Git, Blueprint, Terminal, Window** (`mac-menu-check.sh` on real input: `menus: PASS (Apple, IDEIL, File,
Edit, View, Go, Lean, Git, Blueprint, Terminal, Window)`, V row 1). In both shells the command bar's `≡` button
(`Layout.barMenuCol = 6`, shown whenever the command bar is: the TUI's default since M3 is the bar at 100+ columns)
opens the same tree as a two-level context menu: the eight menu names, and beside the chosen one its items
(`MenuTree.items isGui name`).

Differences between the two renderings (from `MenuTree`, not from memory):

- `tuiOnly` entries (File ▸ Quit, View ▸ Redraw Screen) are only in the terminal's `≡` menu; the bar's app menu has
  Quit IDEIL.
- `Command.guiOnly` entries (View ▸ Zoom In / Zoom Out / Reset Zoom / Scrollbars / Open URL in Web View… / Close Web
  View, Blueprint ▸ Open in Web View) are dropped from the terminal's `≡` menu.
- The `≡` menu has no separator rows. Item counts: bar (command menus) 110 items, plus 5 in IDEIL and 3 in Window;
  terminal `≡` 105 rows (File 19, Edit 21, View 30, Go 12, Lean 9, Git 4, Blueprint 7, Terminal 3); the GUI's own `≡`
  has the bar's 110. (`WP4-M3-menus.md` says "36 in the GUI" for View; the code gives 35 items, plus 8 separators in the bar.)
- **Key shown.** Bar: the first label of `guiKeysFor` (`keyEquiv`) rendered by `keySpec`; chords (`Cmd-K …`),
  `Esc b` and the keys macOS owns (`Ctrl-Space`, ``Ctrl-` ``) get no key equivalent. `≡` menu: the first label of
  `shellKeysFor` (`ContextMenu.keyOf`), so the TUI shows its own key (chords included, e.g. `Ctrl-K Ctrl-P`), and the
  GUI's `≡` shows the GUI label, chords included.
- **F-3 (QA7-302):** a menu taller than its box keeps every item and scrolls: the first and last rows become `▲ N
  more` / `▼ N more` indicators (dim when there is nothing more), Up/Down past the edge, Home/End, the wheel and a
  press on an indicator scroll. So the terminal's 30-row View menu is usable at 24 rows (TUI) and the GUI's at 30 rows.
- **F-3 (QA7-303):** when the command bar (and its `≡`) is hidden, below 100 columns in the TUI, the status bar's
  right-press panel menu gets a first row `Menu ▸` that opens the same two-level tree there (`MenuAction.menuTree`).
  With the bar shown the row is absent.

Routing (unchanged from round 3 apart from the source of the items):

- **Mouse choice** on the bar: the item's id goes into a 64-slot ring; `IdeilGui.Menu.eventOf` turns it into
  `AppMsg.command c`; `State.menuCommand` closes the palette, prompts, popups, the key reference and a pending chord,
  then runs `c` (and records it in the palette's recently-used list).
- **Fired by a key equivalent:** `-fire:` sets bit 16 on the id and `eventOf` turns it back into the item's key
  (`KeyMap.guiBindingFor`), so a pending Cmd-K chord, the quit / close dialogs' keys, the terminal pass-through and the
  find bar see the key itself.
- **Native items** (About, Hide, Hide Others, Show All, Minimize, Zoom, Bring All to Front) send their AppKit selector.
- **`≡` rows** run `MenuAction.command c` (`State.runMenuItem`); since F (QA7-401) a `≡`-tree row is recorded in the
  palette's recently-used list like a bar choice (context-menu rows are not). Keys in the two-level menu: Enter / Right
  open a submenu row, Right on a plain row goes to the next menu, Left back to the parent, Esc closes everything; a
  press on another parent row (or, in the GUI, the pointer resting on it once a submenu is open, V row 12a) switches
  menus; `≡` again closes.
- The bar's items are always enabled (no `validateMenuItem:`) and toggles carry no check mark (View ▸ Pin / Unpin
  Infoview has none, V row 8b). While an NSMenu is open the app draws no frames (V row 12b).

| Menu | Item | macOS key | TUI `≡` key | Command | Notes |
|---|---|---|---|---|---|
| IDEIL | About IDEIL | | — | native `orderFrontStandardAboutPanel:` | GUI only |
| IDEIL | Hide IDEIL | Cmd-H | — | native `hide:` | GUI only |
| IDEIL | Hide Others | Cmd-Alt-H | — | native `hideOtherApplications:` | GUI only |
| IDEIL | Show All | | — | native `unhideAllApplications:` | GUI only |
| IDEIL | Quit IDEIL | Cmd-Q | — | `quit` | IDEIL's own confirmation, not `terminate:`; the TUI has File ▸ Quit |
| File | New File |  |  | `newFile` |  |
| File | Open File… |  |  | `openFileDialog` |  |
| File | Open Folder… |  |  | `openFolder` |  |
| File | Open Recent… |  |  | `openRecent` |  |
| File | Close Folder |  |  | `closeWorkspace` |  |
| File | Save | Cmd-S | Ctrl-S | `save` |  |
| File | Save All |  |  | `saveAll` |  |
| File | Revert File |  |  | `revertFile` |  |
| File | Explorer: New File… |  |  | `treeNewFile` |  |
| File | Explorer: New Folder… |  |  | `treeNewFolder` |  |
| File | Explorer: Rename… |  |  | `treeRename` |  |
| File | Explorer: Delete… |  |  | `treeDelete` |  |
| File | Explorer: Refresh | F5 | F5 | `refreshTree` |  |
| File | Copy Path |  |  | `copyPath` |  |
| File | Reveal in Sidebar |  |  | `revealInSidebar` |  |
| File | Restore from Recovery Copy |  |  | `restoreRecovery` |  |
| File | Close Tab | Cmd-W | Ctrl-W | `closeTab` |  |
| File | Close Other Tabs |  |  | `closeOtherTabs` |  |
| File | Quit | — | Ctrl-Q | `quit` | TUI `≡` only |
| Edit | Undo | Cmd-Z | Ctrl-Z | `undo` |  |
| Edit | Redo | Cmd-Shift-Z | Ctrl-Y | `redo` |  |
| Edit | Cut | Cmd-X | Ctrl-X | `cut` |  |
| Edit | Copy | Cmd-C | Ctrl-C | `copy` |  |
| Edit | Paste | Cmd-V | Ctrl-V | `paste` |  |
| Edit | Select All | Cmd-A | Ctrl-A | `selectAll` |  |
| Edit | Find | Cmd-F | Ctrl-F | `find` |  |
| Edit | Replace | Cmd-Alt-F |  | `findReplace` |  |
| Edit | Find Next | F3 | F3 | `findNext` |  |
| Edit | Find Previous | Shift-F3 | Shift-F3 | `findPrev` |  |
| Edit | Replace One |  |  | `replaceOne` |  |
| Edit | Replace All | Cmd-Alt-Enter |  | `replaceAll` |  |
| Edit | Find: Toggle Match Case |  |  | `findToggleCase` |  |
| Edit | Find in Files… | Cmd-Shift-F | Alt-Shift-F | `findInFiles` |  |
| Edit | Replace in Files… | Cmd-Shift-H |  | `replaceInFiles` |  |
| Edit | Run Last Search Again |  |  | `searchAgain` |  |
| Edit | Toggle Line Comment | Cmd-/ | Ctrl-/ | `toggleComment` |  |
| Edit | Duplicate Line | Cmd-D | Ctrl-D | `duplicateLine` |  |
| Edit | Move Line Up | Alt-Up | Alt-Up | `moveLineUp` |  |
| Edit | Move Line Down | Alt-Down | Alt-Down | `moveLineDown` |  |
| Edit | Trigger Completion |  | Ctrl-Space | `completion` | no key equivalent (Ctrl-Space) |
| View | Toggle Sidebar | Cmd-B | Ctrl-B | `toggleSidebar` |  |
| View | Toggle Infoview | Cmd-Shift-Enter | F9 | `toggleInfoview` |  |
| View | Pin / Unpin Infoview |  | Ctrl-K Ctrl-P | `pinInfoview` | no key equivalent (Cmd-K Cmd-P) |
| View | Problems | Cmd-Shift-M | F10 | `problems` |  |
| View | Command Palette… | Cmd-Shift-P | F1 | `palette` |  |
| View | Key Reference |  |  | `help` |  |
| View | Zoom In | Cmd-= | — | `zoomIn` | GUI only |
| View | Zoom Out | Cmd-- | — | `zoomOut` | GUI only |
| View | Reset Zoom | Cmd-0 | — | `zoomReset` | GUI only |
| View | Error Lens |  |  | `toggleErrorLens` |  |
| View | Unicode Abbreviations |  |  | `toggleAbbrev` |  |
| View | Scrollbars |  | — | `toggleScrollbars` | GUI only |
| View | Color Theme… |  |  | `colorTheme` |  |
| View | Color Theme Editor |  |  | `openThemeEditor` |  |
| View | Save Theme |  |  | `saveTheme` |  |
| View | Dark+ Theme |  |  | `resetThemeDark` |  |
| View | Dark Theme (16 Colours) |  |  | `themeDark16` |  |
| View | Light+ Theme |  |  | `themeLight` |  |
| View | Custom Theme (theme.conf) |  |  | `themeCustom` |  |
| View | Change Language Mode… |  |  | `changeLanguage` |  |
| View | Markdown: Open Preview | Cmd-Shift-V |  | `mdPreview` |  |
| View | Open Preview to the Side |  | Ctrl-K V | `mdPreviewSide` | no key equivalent (Cmd-K V) |
| View | Image: Fit to Window |  |  | `imageFit` |  |
| View | Image: Actual Size |  |  | `imageActual` |  |
| View | Welcome |  |  | `showWelcome` |  |
| View | Reopen Session Tabs |  |  | `restoreSession` |  |
| View | Split Editor Right | `Cmd-\` | `Ctrl-\` | `splitEditor` |  |
| View | Join Editors |  | Ctrl-K J | `joinEditors` | no key equivalent (Cmd-K J) |
| View | Focus First Editor Group | Cmd-1 | Ctrl-K 1 | `focusGroup1` |  |
| View | Focus Second Editor Group | Cmd-2 | Ctrl-K 2 | `focusGroup2` |  |
| View | Focus Other Editor Group |  | Ctrl-K O | `focusOtherGroup` | no key equivalent (Cmd-K O) |
| View | Move Tab to Other Group |  |  | `moveTabToOther` |  |
| View | Open to the Side |  |  | `openToSide` |  |
| View | Open URL in Web View… |  | — | `openUrlInWebView` | GUI only |
| View | Close Web View |  | — | `closeWebView` | GUI only |
| View | Redraw Screen | — | Ctrl-L | `redraw` | TUI `≡` only |
| Go | Go to Definition | F12 | F12 | `gotoDefinition` |  |
| Go | Open Documentation | Cmd-Shift-D |  | `openDocs` |  |
| Go | Find All References | Shift-F12 | Shift-F12 | `references` |  |
| Go | Back | Alt-Left | Alt-Left | `back` |  |
| Go | Forward | Alt-Right | Alt-Right | `forward` |  |
| Go | Go to File… | Cmd-P | Ctrl-P | `quickOpen` |  |
| Go | Go to Line… | Cmd-G | Ctrl-G | `gotoLine` |  |
| Go | Go to Symbol… | Cmd-Shift-O | Ctrl-T | `outline` |  |
| Go | Next Problem | F8 | F8 | `nextDiag` |  |
| Go | Previous Problem | Shift-F8 | Shift-F8 | `prevDiag` |  |
| Go | Next Tab | Cmd-PgDn | Ctrl-PgDn | `nextTab` |  |
| Go | Previous Tab | Cmd-PgUp | Ctrl-PgUp | `prevTab` |  |
| Lean | Build Project | Cmd-Shift-B | F7 | `build` |  |
| Lean | Cancel Build |  |  | `buildCancel` |  |
| Lean | Restart Engine | Cmd-R | Ctrl-R | `restartEngine` |  |
| Lean | Quick Fix… | Cmd-. | Alt-Enter | `quickFix` |  |
| Lean | Show Hover |  | F4 | `hover` | no key equivalent (Cmd-K Cmd-I) |
| Lean | Rename Symbol | F2 | F2 | `rename` |  |
| Lean | Comparator: Audit |  |  | `comparatorAudit` |  |
| Lean | Compare With… |  |  | `compareWith` |  |
| Lean | Scratchpad |  |  | `scratchpad` |  |
| Git | Commit… |  |  | `gitCommit` |  |
| Git | Stash |  |  | `gitStash` |  |
| Git | Refresh |  |  | `gitRefresh` |  |
| Git | Diff with HEAD |  |  | `gitDiffHead` |  |
| Blueprint | Build |  |  | `blueprintBuild` |  |
| Blueprint | Build and Serve |  |  | `blueprintServe` |  |
| Blueprint | Stop Server |  |  | `blueprintStop` |  |
| Blueprint | Open |  |  | `blueprintOpen` |  |
| Blueprint | Open in Web View |  | — | `blueprintOpenWeb` | GUI only |
| Blueprint | Open in Browser |  |  | `blueprintOpenBrowser` |  |
| Blueprint | Work Queue |  |  | `blueprintWorkQueue` |  |
| Blueprint | Sorry Tracker |  |  | `sorryTracker` |  |
| Terminal | New Shell |  |  | `newTerminal` |  |
| Terminal | Kill Shell |  |  | `killTerminal` |  |
| Terminal | Toggle Terminal |  | `` Alt-` `` | `toggleTerminal` | no key equivalent (`` Ctrl-` ``) |
| Window | Minimize | Cmd-M | — | native `performMiniaturize:` | GUI only |
| Window | Zoom | | — | native `performZoom:` | GUI only |
| Window | Bring All to Front | | — | native `arrangeInFront:` | GUI only |

Separators in the bar (the `≡` menu has none): File: `New File … Close Folder | Save, Save All, Revert File | Explorer:
New File… … Explorer: Refresh | Copy Path, Reveal in Sidebar | Restore from Recovery Copy | Close Tab, Close Other Tabs` (TUI: `| Quit`). Edit: `Redo | Cut
… Select All | Find … Find: Toggle Match Case | Find in Files… … Run Last Search Again | Toggle Line Comment … Move
Line Down | Trigger Completion`. View: after Problems, Key Reference, Reset Zoom, Scrollbars, Custom Theme, Image:
Actual Size, Reopen Session Tabs, Open to the Side (TUI: and before Redraw Screen). Go: after Forward, Go to Symbol…,
Previous Problem. Lean: after Restart Engine, Rename Symbol, Compare With…. Git: before Diff with HEAD. Blueprint:
after Stop Server and Open in Browser. IDEIL: after About IDEIL and Show All. Window: before Bring All to Front.

Moves in M3 (a command appears once in the bar): Build Project and Cancel Build View → Lean, Quick Fix… Edit → Lean,
Git: Diff with HEAD Go → Git (as Diff with HEAD), Scratchpad Blueprint → Lean. Open… (= Go to File…) is no longer in
File; File has Open File… / Open Folder… / Open Recent… (W1) and Go has Go to File….

**Coverage test** (`LeanTests/MenusMouse.lean`, part 2): every command in `Command.all` must be in the tree
(`MenuTree.commands`, 112 commands) or in a context menu (`ContextMenu.for*`, every variant with its options on,
`.command` and `.tabThen` rows), or on the exemption list; it also fails when an exempt command gains an entry, when
an exemption has no reason, or when a hidden command is not exempt. The one command covered by a context menu only is
Palette: Clear Recently Used (the palette's right-press menu). The exemption list (18 commands, with the test's
one-word reasons):

| Reason | Commands |
|---|---|
| cursor | Cursor Word Left, Cursor Word Right |
| editing | Delete Word Left, Delete Word Right |
| focus (a click on a pane) | Focus Next Pane, Focus Previous Pane |
| drag (a border drag) | Sidebar: Narrower, Sidebar: Wider, Infoview: Wider, Infoview: Narrower |
| mouse (the right button itself) | Show Context Menu |
| hidden (a prompt's accept) | Open Path (`acceptPathPick`), Explorer: Accept Name (`treeOpAccept`) |
| button (a panel's / the theme editor's own button) | Scratchpad: Run, Scratchpad: Clear, Scratchpad: History…, Blueprint: Refresh Work Queue, Preferences: Reset Theme |

112 + 1 + 18 = 131 = `Command.all`.

### Context menus

`Ideil/UI/ContextMenu.lean` defines the items as data (`ContextMenu.for*`); `Ideil/UI/RunMenu.lean`
(`openContextMenu`), `RunChrome` (status items), `RunMouse` (gutter, breadcrumbs) and `RunPick` (quick picks) open
them. Both shells have them. A **right press** opens the menu of the region under the pointer (no Ctrl / Cmd held,
normal mode, no overlay); **Shift-F10** opens the focused pane's (editor: at the cursor; sidebar: the selected row;
panel: the selected row or the header; infoview: its title row; elsewhere "No context menu here"). The Menu/Apps key
is not bound. A right press in the text or gutter first moves the cursor there unless it is inside the selection. While a
menu is open the keys are those of the table in (c); a left press on a row runs it, GUI motion selects, the wheel
scrolls a long menu, a press outside closes it and then acts as usual. The key column shows `ContextMenu.keyOf`
(the shell's first key for the command).

| Region / trigger | Items (in order) | Conditions |
|---|---|---|
| Editor text or gutter, right press / Shift-F10 | Cut, Copy, Paste, Go to Definition, Show Hover, Find All References, Rename Symbol, Open Documentation (B4), Quick Fix…, Toggle Line Comment, Open Preview, Open Preview to the Side (C2), Select All | Cut: selection and writable; Copy: selection; Paste: writable; the identifier group (Definition / Hover / References / Open Documentation): an identifier under the press (not a comment, string, keyword or tactic) on a writable tab, Rename also writable; Quick Fix…: the cursor line has code actions and writable; Toggle Line Comment: writable; the two previews: a Markdown source tab; Select All always |
| Gutter git bar, left press (M2) | Show diff, Revert hunk, Diff with HEAD | on a git hunk marker (other markers: `E`/`W`/`I` puts the cursor on the diagnostic with its message, and opens the Quick Fix pick when the line has fixes; the bulb runs Quick Fix) |
| File tree row, right press (M2, W1) | Open (folder: Open / Close Folder), Open as Workspace (folders only), New File…, New Folder…, Rename…, Delete…, Reveal in Sidebar, Copy Path, Refresh (F5) | the row is selected and the sidebar focused first; New File… / New Folder… go into the folder, or the file's directory; Rename… / Delete… open a name prompt with `[Rename]` / a `[Delete] [Cancel]` dialog |
| File tree below the last row | New File…, New Folder…, Refresh | the two New rows only when the tree has a root |
| Tab, right press | Close, Close Others, Save, Open Preview, Open Preview to the Side, Open to the Side, Move to Other Group, Copy Path, Reveal in Sidebar, Revert, Diff with HEAD, Compare With… | key shown on Close / Save / the previews only for the active tab; Save and Revert: not read-only; the previews: a Markdown source tab; Copy Path / Reveal: a text tab with a file on disk (not untitled); a diff tab or the blueprint reader: Close only |
| Panel list row (Problems, References, Search, Audit, Work Queue, Sorries) | Jump (Enter), Hide Panel | the row is selected and the panel focused first |
| Panel header, Build or Scratchpad tab, below the last row | Hide Panel | |
| Terminal tab (body or header) | Copy, Paste, Kill Shell, Hide Panel | Copy only with a terminal selection |
| Infoview | Pin / Unpin, Toggle Infoview | |
| Command bar centre box, right press (W/P1); also a right press on an anchored quick pick's input row | Command Palette…, Go to File…, Go to Symbol…, Go to Line… | |
| Inside the command palette, right press (W3) | Clear recently used, Forget "‹title›", Close (Esc) | Forget only on a recently-used row; in other quick picks a right press is swallowed |
| `≡` button, left press (M3) | File, Edit, View, Go, Lean, Git, Blueprint, Terminal, each opening its items (table above) beside it | `≡` again closes |
| Status bar, right press (M3, F-3) | Menu ▸, Problems, Build, Terminal, Search, Audit, Work Queue, Sorries, Scratchpad, Key Reference | `Menu ▸` (opens the `≡` tree) only when the command bar is hidden (QA7-303); a tab row shows that panel tab and never hides it |
| Status `⑂ branch`, left press (M2) | Commit…, Stash, Diff with HEAD, Refresh | |
| Status kernel / check label, left press (M2) | the two labels in full (rows that only close the menu), Restart Engine, Build Project | |
| Status file name, left press (M2) | Reveal in Sidebar, Copy Path, Revert | Revert: not read-only |
| Breadcrumbs file segment, left press (M2) | Reveal in Sidebar, Copy Path, then up to 12 sibling files of its directory | a text tab with a file; the siblings appear once the tree has listed the directory |
| Message line, find bar, borders, the rest of the command bar | (none) | |

The other status items act directly on a left press (M2, B1, B5, C1): `Ln, Col` → Go to Line, `⊗ N ⚠ N` →
Problems, the language → Change Language Mode, `▤ blueprint` → Blueprint: Open, the engine label → Restart Engine,
`N fixes` → Quick Fix, `F1 help` → Key Reference, `? N sorries` → Lean: Sorry Tracker. Close Others leaves tabs with
unsaved changes open, as in round 3.

## (d2) Mouse parity

**The rule** (user, 2026-10-27; `docs/PLAN-4.md`): "besides directly editing text, every interaction must also be
reachable with the mouse or a GUI control (menu item, button, clickable row, context-menu entry, wheel)", in both
shells; every package ships a mouse-only GUI script (`tests/gui/<pkg>_mouse.txt`, run by `gui-smoke.sh`) proving it.
The documented exemptions are M3's coverage list in (d) (word motions, focus cycling, the width keys, Show Context
Menu, the prompts' hidden accepts, buttons that are already buttons). `docs/plan4/mouse-inventory.md` listed the gaps at the start of the round, section
by section; P1 (the quick pick by mouse, the bar-box menu), M1 (overlays, dialogs, find bar, key reference), M2 (targets: tabs, gutter, status items, breadcrumbs,
panel buttons, tree operations, scrollbars), M3 (menus everywhere), W5 (theme page) and the B / C packages' own
mouse scripts closed them. QA pass 3 (`docs/qa/round5/PASS-3.md`, scripted GUI + harness TUI) re-ran the inventory;
the real-input pass V (`docs/qa/round5/VERIFY.md`, Quartz / System Events on `dist/IDEIL.app`) took the rows that
needed a real pointer; F-3 and F-V fixed what failed (`docs/qa/BUGS.md`).

**Counts.** PASS-3's own tally over the inventory: **118 checks: 95 pass, 6 fail, 9 n.a., 8 deferred** (its tables
have 93 rows; a row often carries a GUI and a TUI verdict, so the 118 does not map one-to-one onto the rows below). The
bugs behind PASS-3's fails (QA7-302, 303, 304, 305, 307, 309, and QA7-311's split-scrollbar follow-up) are all fixed
(F-3; "Q holds" in BUGS.md). V resolved the deferred real-pointer rows: completion popup, horizontal / trackpad scroll, the infoview `⌖` / `‖`
buttons, goal-term hover, the git bar hunk menu, the `⑂ branch` menu, the real macOS menu bar and the `≡` hover
switching all pass. The two that needed **Screen Recording** (not granted during V), the **hand
pointer** shapes and the **web-window content** (KaTeX, the d3 graph), **pass in R's capture addendum**. One row V did not
run (drag-select auto-scroll) and a few PASS-3 left not concluded (declaration marks, kernel / check menus, `N
fixes`, the infoview and panel scrollbar thumbs) are marked as such.

Tally of the table below (PASS-3's 93 rows, its "commands with no menu entry" row, one row for V's status-item
finding, and 4 rows from PASS-3's deferred list): **99 rows: 68 pass, 8 fail → fixed (QA7-302, 303, 304, 305, 307,
309, 311, 505), 8 deferred → pass (V), 2 deferred → pass (R addendum), 1 deferred (not run), 7 not concluded / not run /
not reached, 5 n.a.** "pass" counts a row that passed in the shell(s) it applies to (the other shell's "not run" is in the
Evidence column).

Key: G = GUI, T = TUI; `q3_*` = PASS-3 shots, `t*` / `p*` = PASS-3 TUI dumps; "V n" = VERIFY row n; "Q" = the final
QA round's re-check (FINDINGS.md / BUGS.md "Q holds").

| § | Target | Mouse action | Result | Evidence |
|---|---|---|---|---|
| 1 Overlays | Quick pick | click a row accepts | pass | G `q3_quickpick_*`; T `t07`–`t11` |
| 1 Overlays | Quick pick | wheel scrolls | pass | G 18 notches; T `t08` |
| 1 Overlays | Quick pick | press outside cancels | pass | G `quickpick_mouse_menu`; T `t09` |
| 1 Overlays | Quick pick (palette) | `×` on a recently-used row; right-press menu | pass | G `q3_mru_*`; T not run |
| 1 Overlays | Quick pick `.input` modes | an accept button | **fail → fixed QA7-304** | `t73`–`t75`, `q3_ma_find_in_files`; F-3 `withInputRow`: `[Search]` `[Replace]` `[Rename]` `[Commit]` `[Save]`; Q holds |
| 1 Overlays | Quick pick query | click to place the caret | n.a. | out of scope (decision P1) |
| 1 Overlays | Quit dialog | `[Save All] [Discard] [Cancel]` | pass | G `q3_dialogs_dialogs_quit`; T `t13`, `t14`, `p20` |
| 1 Overlays | Close dialog | `[Save] [Discard] [Cancel]` | **fail → fixed QA7-305** | `[Save]` kept the tab open (`t16`); F-3 closes after the save; Q T29 |
| 1 Overlays | Overwrite dialog (file changed on disk) | `[Overwrite] [Revert] [Cancel]` | pass | T `t71`, `t72`; G not run (script cannot edit the disk) |
| 1 Overlays | Replace-in-Files confirmation | `[Replace N] [Cancel]` | **not reached** | behind QA7-304 in PASS-3 (fixed since); not re-run by V |
| 1 Overlays | Key Reference | `[×]`, wheel, press outside | pass | G `q3_dialogs_dialogs_help`; T `t44`–`t46` |
| 1 Overlays | Context menus | press a row, motion, press outside | pass | every menu (both shells) |
| 1 Overlays | Hover box | Go to Definition link, wheel | pass | G `q3_dialogs_dialogs_hover`, `dialogs_hover_jump`; T n.a. (no rest hover; Lean ▸ Show Hover) |
| 1 Overlays | Completion popup | click an item, wheel | **deferred → pass (V)** | V 7f: supervised engine, 2 notches scroll, click inserts `Nat.add_comm` |
| 1 Overlays | `Overlay.popup` | — | n.a. | dead code; `.prompt` is the dialog now |
| 2 Command bar | `◀ ▶` | back / forward | pass | G `q3_targets_*`; T not exercised |
| 2 Command bar | Centre box | press → quick open | pass | G; T `t10` |
| 2 Command bar | `▯ ▭ ▯` | toggle sidebar / panel / infoview | pass | G `q3_iv2_toggled_off/on`; T not exercised |
| 2 Command bar | Centre box | right press → bar menu | pass | G `quickpick_mouse_palette`; T `t06` |
| 2 Command bar | `≡` menu | two-level tree, every item | **fail → fixed QA7-302** | every menu and item listed (`q3_ma_*`, `t02_menu_*`), but View cut on short windows (`t50` 120×24, `q3_ma_view_30rows`); F-3 scrolling menus; Q T15 |
| 2 Command bar | Command bar in the TUI by default | `≡` reachable at any width | **fail → fixed QA7-303** | on at 120 cols; at 80 cols no `≡` (`t51`–`t54`); F-3 `Menu ▸` on the status right-press menu; Q T15, T34 |
| 2 Command bar | Terminal / Build entry point | by mouse | pass | `≡` ▸ Terminal, Lean ▸ Build Project, status menu (`t04`, `t05`) |
| 3 Tab strip | Tab label | press switches | pass | G; T `p13` |
| 3 Tab strip | Tab `×` | closes (dirty → dialog) | pass | G `q3_split_*`; V 6f; T n.a. (chrome off; Close Tab dialog via menu) |
| 3 Tab strip | `‹ ›` overflow markers | press scrolls | pass | G `q3_targets_targets_tabs_wheel`; T not run |
| 3 Tab strip | Tab strip | wheel scrolls | pass | G `targets_tabs_wheel`; T not run |
| 3 Tab strip | Tab | middle press closes | pass | G `targets_tabs`; T scenario 93, Q T14; V 6e: unfocused group did nothing → QA7-503, not reproduced by F-V (real Quartz button 2 closes it) |
| 3 Tab strip | Tab | drag reorders / to the other group | pass | G `targets_tabs`, V 6b, 6g (real drag); T n.a. in PASS-3, works in Q T14 / T16 |
| 3 Tab strip | Tab | right-press menu (see (d)) | pass | G `q3_split_split_mouse_tabmenu`; T `t41` |
| 4 Editor and gutter | Text | click / double / drag; right-press menu | pass | G `q3_dialogs_dialogs_find`; T `t42` |
| 4 Editor and gutter | Text | drag-select auto-scroll past the edge | **deferred (not run)** | M1 stub covers; V 12d not run |
| 4 Editor and gutter | Vertical scrollbar | thumb drag, track paging | pass | G §4 of PASS-3 (40×12, 300×80), V 6c; T n.a. (decision 5) |
| 4 Editor and gutter | Horizontal scroll | trackpad / horizontal wheel / Shift-wheel | **deferred → pass (V)** | V 6d (axis-2 notches, pixel scroll, Shift-wheel); T scenario 92 |
| 4 Editor and gutter | Gutter line number | press places the cursor | pass | G `q3_targets_targets_gutter`; T not run |
| 4 Editor and gutter | Declaration marks | press → status / Problems | **not concluded** | no mark cell reached; M2 stub covers |
| 4 Editor and gutter | Diagnostic marker `E/W/I` | press → message / Quick Fix | pass | G `targets_gutter`; T not run |
| 4 Editor and gutter | Lightbulb | press → Quick Fix | **fail → fixed QA7-309** | no fixture with fixes; the menu path `Lean ▸ Quick Fix…` with the engine off never answered; F-3 `No code actions (engine off)`; Q T32 |
| 4 Editor and gutter | Git bar | press → hunk menu, Revert hunk | **deferred → pass (V)** | V 7e: `Show diff / Revert hunk / Diff with HEAD`, `Hunk reverted` |
| 4 Editor and gutter | Error lens | toggle by mouse | pass | View ▸ Error Lens (G menu step; T listed) |
| 4 Editor and gutter | Font zoom | by mouse | pass | G View ▸ Zoom In/Out/Reset (`q3_ma_view_30rows`); T n.a. |
| 5 Breadcrumbs | Directory segment | press → quick open in that folder | pass | W1 pins (not re-run) |
| 5 Breadcrumbs | Symbol segment | press → outline pick | pass | pins |
| 5 Breadcrumbs | File segment | press → Reveal / Copy Path / siblings | pass | G `q3_targets_targets_crumbs` |
| 6 Status bar | `Ln, Col` | press → Go to Line | pass | G (M2 pin; menu step `q3_ma_goto_line`); T not run |
| 6 Status bar | `⊗ N ⚠ N` | press → Problems | pass | G `q3_menus_menus_status_build`; T `t05` |
| 6 Status bar | `⑂ branch` | press → Commit… / Stash / Diff / Refresh | **deferred → pass (V)** | PASS-3 not concluded; V 7b popup above the item; T n.a. (git off) |
| 6 Status bar | File name | press → Reveal / Copy Path / Revert | pass | G `targets_status_file`; T `t43` |
| 6 Status bar | Engine label | press → Restart Engine | pass | T `t47`; G V 7a |
| 6 Status bar | Kernel / check labels | press → menu | **not run** | neither PASS-3 nor V |
| 6 Status bar | `N fixes` | press → Quick Fix | **not run** | no fixture produced fixes; V 12d not run |
| 6 Status bar | Language | press → Change Language Mode | pass | G `q3_lang_lang_mouse_pick`; T n.a. (chrome off) |
| 6 Status bar | `F1 help` | press → Key Reference | pass | G M2 pins; T `t44` |
| 6 Status bar | `▤ blueprint`, `? N sorries` | press → reader / tracker | pass | G `q3_reader_*`, `q3_sorry_*`, V 7c (V 7d: sorries item not shown on rok4, not concluded) |
| 6 Status bar | Status bar | right press → panel menu | pass | G `q3_menus_menus_status_menu`; T `t04`, `t52` (80×24) |
| 6 Status bar | Status items | stay put between frames (a click lands on the item aimed at) | **fail → fixed QA7-505** | V notes: the file label flipped `…/Defs.lean` ↔ `RokickiConstant/Defs.lean`, shifting items ≈ 10 cols; F-V fixed slot `chromeNameSlot` |
| 6 Status bar | Message line | — | n.a. | no handler, by decision |
| 7 Infoview | Body rows | press toggles; message row jumps | pass | G `q3_iv2_goals`; T `p09` |
| 7 Infoview | Goal span | press / rest → hover / jump | **deferred → pass (V)** | G V 8c (supervised; none with the external engine, by design); T a press jumps to the binder (`p11`, noted) |
| 7 Infoview | Title `⌖` / `‖` | press pins / pauses | **deferred → pass (V)** | G V 8a; T n.a. (chrome off), right-press Pin / Unpin `p04` |
| 7 Infoview | Infoview | wheel scrolls | pass | G M2 stub, `q3_sb_300x80_infoview`; T not run |
| 7 Infoview | Border | drag, double-click reset | pass | G `q3_iv2_border`, V 4a (real drag 40 → 52); T n.a. |
| 7 Infoview | Infoview | right press → Pin / Unpin, Toggle Infoview | pass | T `t49`, `p03`; G not run |
| 7 Infoview | `[ Restart File ]` row | press restarts | **not run** | G shown (`q3_dialogs_dialogs_find`), not pressed |
| 8 Bottom panel | Header tabs | press switches | pass | G `targets_panel_jump`; T `t05` |
| 8 Bottom panel | `⤢ ×` | maximise / hide | pass | G `targets_*`; T n.a. (chrome off; status menu shows, Esc hides) |
| 8 Bottom panel | Header | drag resizes, double-click resets | **not run** | M2 stub only; T n.a. |
| 8 Bottom panel | Problems / References / Audit rows | single press jumps | pass | G `targets_panel_jump`; T not run |
| 8 Bottom panel | Search rows | single press jumps | pass | pins |
| 8 Bottom panel | Build rows / `[⟳]` | press jumps / re-runs the build | pass | G `targets_panel_rerun`; V 5d real `[Cancel]` click |
| 8 Bottom panel | Terminal | `[+]` new shell; body select | pass | G `targets_terminal_new`, `q3_ma_new_shell`, V 5c |
| 8 Bottom panel | Panel without the command bar | open by mouse | pass | status right press, 80×24 `t52` |
| 9 Sidebar | Tree rows | press: folder toggles, file opens | pass | G `q3_welcome_welcome_mouse_folder`; T `t25` |
| 9 Sidebar | Tree row | right-press menu incl. New / Rename / Delete | pass | G `targets_tree_menu`; T `t25` |
| 9 Sidebar | New File / New Folder | prompt + `[Create]` | pass | G `targets_tree_new`; T `t26`, `t27` |
| 9 Sidebar | Rename | prompt + `[Rename]`, open tab re-pointed | pass | T `t29`, `t30`; G not run |
| 9 Sidebar | Delete | dialog `[Delete] [Cancel]`, its tabs closed | pass | G `targets_tree_deleted`; T `t32`–`t36` |
| 9 Sidebar | OUTLINE | header folds, rows jump, wheel | pass | G pins; T n.a. |
| 9 Sidebar | Sidebar border | drag, double-click reset | pass | G W2 `session_mouse_1`; T n.a. |
| 9 Sidebar | Outline | keyboard focus stop | n.a. | decision 8 (not a mouse row) |
| 10 Find bar | `[↑] [↓] [Aa] [×]` | press | pass | G `q3_dialogs_dialogs_find`; T `t37`–`t40` |
| 10 Find bar | `[Replace] [All]` | press | pass | G M1 pins; T not run |
| 10 Find bar | Fields | click to place the caret | n.a. | out of scope |
| 11 Theme editor | Slot swatches / flags | press; double press → picker | pass | G `q3_theme_tm_picker` |
| 11 Theme editor | Slot action row `[fg…] [fg=dflt] [bg…] [bg=dflt] [B][I][U][R]` | press | pass | G `q3_theme_tm_actions` |
| 11 Theme editor | Picker | hue strip, grid, `◂ ▸`, `[OK] [Cancel] [Default]`, `✓ ✗` | pass | G `tm_picker` |
| 11 Theme editor | Slot list / picker | wheel | pass | G `tm_wheel`, `tm_picker` |
| 11 Theme editor | `[Save] [Reset] [Light+]`, tab `×` | press | pass | G `tm_closed` |
| 11 Theme editor | Dark 16 / Custom / Color Theme | by mouse | pass | View menu items (`q3_ma_view_30rows`) |
| 12 Scrollbars | Editor thumb | present, drag, track paging, hidden when the text fits | pass | G `q3_ss_40x12*`, `q3_sb_300x80*`, `targets_scrollbar*` |
| 12 Scrollbars | Tree thumb | when the tree overflows | pass | M2 pins; none at 300×80 with 3 rows (correct) |
| 12 Scrollbars | Infoview thumb | when the infoview overflows | **not concluded** | content never overflowed |
| 12 Scrollbars | Panel / terminal thumb | when the panel overflows | **fail → fixed QA7-307** | thumb not concluded (content fit); at 40×12 the refusal said `needs at least 12 rows (now 12)`; F-3 `13 rows`; Q `q4_m1_40x12` |
| 12 Scrollbars | Quick pick, Key Reference, hover, completion, tab strip, theme list | wheel | pass | above rows |
| 12 Scrollbars | Split: the other group | its own scrollbar | **fail → fixed QA7-311** | G `q3_sb_300x80_split`, `_split_moved` (no thumb in G2); F-3 gave G2 its own scrollbar; Q `q4_m1_split_long` |
| Commands | Every command without a menu entry | reachable from a menu | pass | M3 tree + context menus (`t02_menu_*`, `q3_ma_*`); exemption list in (d) |
| Deferred list | macOS menu bar, real clicks; `mac-menu-check.sh` | real pointer on the bar | **deferred → pass (V)** | V 1 (`menus: PASS …`), V 12b (real click on View ▸ Toggle Sidebar); its sidebar step was unproven without shots → QA7-504 fixed (prints `SKIP`) |
| Deferred list | `≡` submenu switching | pointer resting on a parent row | **deferred → pass (V)** | V 12a |
| Deferred list | Hand pointer | over links, buttons, thumbs, marks, `‹ ›`, `[+] [⟳]`, `≡`, status items | **pass (R addendum)** | V 6h deferred (no Screen Recording); R: hand on every clickable target, I-beam on text, arrow elsewhere (VERIFY §Addendum (R)) |
| Deferred list | Web window content | KaTeX math, d3 graph, the `◀ ▶ ⟳ Lean` strip as a picture | **pass (R addendum)** | V 12c deferred (window, buttons and `Lean` jump passed by AX: V 5f–5l); R: KaTeX on the chapter page, the d3 graph, `◀` back, by real clicks and `webshot` |

## (e) Packages

Merge = the commit the night log (`docs/NIGHT-LOG-4.md`) names for the package: a merge commit for
worktree packages, the last (status) commit for fast-forwards (B1, B6, M3), the pass's own commit for
QA passes, and the docs commit for the solo fix passes (code commit in brackets). Size = `git diff
--shortstat <merge>^1 <merge>` for merge commits and `git show --shortstat` for single commits; for a
fast-forward or a multi-commit solo pass, the diff from the main tip before the package to its last
commit (B1 `b7a844c..7354b61`, B6 `12f5443..d801c5d`, M3 `192d7c1..73e5953` (the main side of
`25bb7cd`), F-2 `b176f74..408a4d3`, F-3 `8f6f476..7ceb73b` without `fad4007` (the agent-model
decision), F `c72c158..4b25824`, F-V `8e30e35..39ad9d0`); W1 adds the one-line fix `423e0d2`. Agent
model from `docs/decisions/WP4-agent-model.md`: that file covers the resumed night (2026-11-08/09, M2
Ultra), where B1 through F-3 inherited the orchestrator's Claude Fable 5.1 and Q onward were dispatched
with `model: opus`; the 2026-10-27/28 packages on the old M4 Pro ran as the plan's Opus slots (the file
does not discuss them). Acceptance tail = the night log's tail on the merged tree (unit / gui stub /
engine-unit / pty; all also had purity PASS, home-leak clean ×3, gui-smoke, gui-regress and `bundle
--test` OK unless noted); for QA passes, their findings. Min = dispatch (the explicit time in the log
entry, else the night-log commit that records it) to the merge commit; the QA and fix passes' own
durations from the log are given in brackets. B1 and B4 were first dispatched on the old machine
(2026-10-27 23:12 and 2026-10-28 00:18); their worktrees were never pushed before the machine move, so
both restarted on the new machine after the 2026-11-08 22:30 resume, and their minutes count from the
bootstrap commit `b7a844c` (23:37), not from the first dispatch. Decision files are under
`docs/decisions/`, status files under `docs/status/`; QA passes write to `docs/qa/round5/` and
`docs/qa/BUGS.md`.

| ID | What | Agent model | Merge | Size | Decision file | Status file | Acceptance tail | Min |
|---|---|---|---|---|---|---|---|---|
| P1 | Quick pick mouse, bar-box menu, `menu` script step, `*_mouse.txt` lint, gui-drive `GUI_DRIVE_NOFILE/WORK` | Opus (old machine) | `a5a4e0e` | 21 files, +803 / -48 | `WP4-P1-pick-mouse.md` | `WP4-P1.md` | unit 1071, stub 462, engine-unit 269, pty 175 OK | 23 |
| C3 | Image tabs (`c/ideil_gui_image.c`), toolbar, zoom; JPEG header only | Opus (old machine) | `182a8d2` | 37 files, +942 / -21 | `WP4-C3-image.md` | `WP4-C3.md` | unit 1071, stub 505, engine-unit 269, pty 176 OK | 38 |
| C1 | Per-type languages: six scanners, Outline, no engine for non-Lean, Change Language Mode | Opus (old machine) | `11fef4d` | 40 files, +1872 / -47 | `WP4-C1-languages.md` | `WP4-C1.md` | unit 1071, stub 553, engine-unit 269, pty 177 OK | 59 (incl. the ~17:00–17:12 Claude Code restart) |
| W1 | Welcome, Open Folder / File / Recent, workspace switch, Close Folder | Opus (old machine) | `1f5c0a6` + `423e0d2` | 51 files, +1494 / -86 | `WP4-W1-welcome-workspace.md` | `WP4-W1.md` | on `423e0d2`: unit 1071, stub 603, engine-unit 269, pty 177 OK, mac-menu-check PASS (rerun) | 94 (incl. the restart) |
| W3 | Palette MRU (`~/.config/ideil/commands`), Clear Recently Used, palette menu | Opus (old machine) | `8421691` | 24 files, +672 / -17 | `WP4-W3-palette-mru.md` | `WP4-W3.md` | unit 1071, stub 637, engine-unit 269, pty 179 OK | 30 |
| C2 | Markdown preview tab, hover Markdown, `Cmd.openUrl` | Opus (old machine) | `911a180` | 39 files, +1600 / -20 | `WP4-C2-markdown.md` | `WP4-C2.md` | unit 1071, stub 690, engine-unit 269, pty 180 OK | 70 |
| W2 | Session restore per project | Opus (old machine) | `5e257ae` | 29 files, +1008 / -20 | `WP4-W2-session.md` | `WP4-W2.md` | unit 1071, stub 730, engine-unit 269, pty 181 OK, gui-session-check two runs | 61 |
| C4 | Split editor (two groups, drag-and-drop, border, keys, menus) | Opus (old machine) | `e2395df` | 45 files, +1198 / -98 | `WP4-C4-split.md` | `WP4-C4.md` | unit 1071, stub 783, engine-unit 269, pty 182 OK, mac-menu-check PASS | 88 |
| W5 | Theme page by mouse | Opus (old machine) | `37285c4` | 14 files, +1018 / -50 | `WP4-W5-theme-mouse.md` | `WP4-W5.md` | unit 1071, stub 843, engine-unit 269, pty 183 OK, mac-menu-check PASS | 74 |
| QA-1 | Manual QA pass 1 (opening, palette, theme, viewers): ~90 GUI + ~24 TUI checks, 16 bugs QA7-101..116 (`PASS-1.md`) | Opus (old machine) | `790ea69` | 2 files, +249 / -2 | — | — | GUI 72 pass / 13 fail, TUI 21 pass / 3 fail | 80 (69) |
| F-1 | Fix pass 1: 14 of 16 rows (open-documents Apple Event freeze, panel focus, path prompt, session, theme, infoview width, engine shutdown); 104, 115 not reproduced | Opus (old machine) | `7b9fd62` | 36 files, +780 / -58 | `WP4-F1-fixes.md` | `WP4-F1.md` | unit 1071, stub 869, engine-unit 269, pty 185 OK (incl. `test_f1r4`), mac-menu-check PASS | 53 |
| B3 | Native web window (`c/ideil_gui_web.m`, WKWebView), Open URL in Web View… | Opus (old machine) | `f11c112` | 31 files, +693 / -18 | `WP4-B3-web-window.md` | `WP4-B3.md` | unit 1071, stub 894, engine-unit 269, pty 185 OK, mac-menu-check PASS | 60 |
| B1 | Blueprint build / serve / stop / cancel, Blueprint menu, status item, panel button row | Fable 5.1 (inherited) | `7354b61` (ff) | 34 files, +1350 / -59 | `WP4-B1-blueprint-build.md` | `WP4-B1.md` | with B4 on `f06bba2`: qa.sh PASS (unit 1074, stub 981, engine-unit 269, pty 187 OK skipped=3); mac-menu-check blocked (Automation) | 94 (restarted; see above) |
| B4 | Open Documentation (DocsUrl, `NavKind.docs`), web window / browser | Fable 5.1 (inherited) | `f06bba2` | 20 files, +603 / -9 | `WP4-B4-docs-lookup.md` | `WP4-B4.md` | as B1 (accepted together on `f06bba2`) | 95 (restarted; see above) |
| B6 | Scratchpad (`Engine.evalScratch`, panel tab, history) | Fable 5.1 (inherited) | `d801c5d` (ff) | 44 files, +1522 / -25 | `WP4-B6-scratchpad.md` | `WP4-B6.md` | qa.sh PASS (unit 1074, stub 1061, engine-unit 283, pty 190 OK skipped=3), engine run.sh 289 | 42 |
| M1 | Dialogs with buttons, Key Reference / completion / hover / find bar by mouse, horizontal wheel | Fable 5.1 (inherited) | `0d99bec` | 36 files, +1484 / -215 | `WP4-M1-dialogs.md` | `WP4-M1.md` | with B2 on `0e04904` + `7057909` (`String.ofList` for `--wfail`): unit 1073, stub 1258, engine-unit 283, pty 192 OK | 49 |
| B2 | Blueprint reader tab (Html, `readSite`, TOC, cards, `Lean:` jumps) | Fable 5.1 (inherited) | `0e04904` | 36 files, +2998 / -21 | `WP4-B2-blueprint-reader.md` | `WP4-B2.md` | as M1 (accepted together) | 100 |
| B5 | Work queue + sorry tracker, status `? N sorries` | Fable 5.1 (inherited) | `a924a03` | 32 files, +1382 / -19 | `WP4-B5-work-queue-sorries.md` | `WP4-B5.md` | qa.sh PASS (unit 1073, stub 1330, engine-unit 283, pty 194 OK skipped=3) | 53 |
| M2 | Scrollbars, gutter, status items, tabs, breadcrumbs, panel, Explorer New / Rename / Delete | Fable 5.1 (inherited) | `13963e4` | 31 files, +2229 / -22 | `WP4-M2-mouse-targets.md` | `WP4-M2.md` | + `192d7c1` (two unused bindings for `--wfail`): unit 1073, stub 1495, engine-unit 283, pty 195 OK | 102 |
| M3 | Menu tree for both shells, `≡` menu, status-bar panel menu, coverage test, TUI command bar default | Fable 5.1 (inherited) | `73e5953` (ff) | 30 files, +1141 / -81 | `WP4-M3-menus.md`, `WP4-M3-command-bar-default.md` | `WP4-M3.md` | qa.sh PASS (unit 1073, stub 1587, engine-unit 283, pty 196 OK skipped=3), gui-smoke 20 scripts | 53 |
| QA-2 | Manual QA pass 2 (blueprint, web, tools, split), scripted-GUI mode: 8 bugs QA7-201..208 (`PASS-2.md`) | Fable 5.1 (inherited) | `8e4bcc8` | 3 files, +310 / -0 | `WP4-QA2-mode.md` | — | GUI 61 checks (52 pass, 5 fail, 4 not concluded), TUI 44 (40 pass, 4 fail), 14 rows deferred to real input | 32 (27) |
| F-2 | Fix pass 2: 7 of 8 rows (realpath jump, supervised scratch respawn, vbp lint filter, TOC / hint / crumbs / graph); 206 not reproduced | Fable 5.1 (inherited) | `408a4d3` (code `6d3a0cf`, `ab07cc9`) | 25 files, +723 / -30 | `WP4-F2-fixes.md` | `WP4-F2.md` | on `ab07cc9`: qa.sh PASS (unit 1073, stub 1617, engine-unit 289, pty 198 OK), engine run.sh 289 | 106 (100) |
| QA-3 | Manual QA pass 3: mouse-parity audit, inventory 118 rows (95 pass, 6 fail, 9 n.a., 8 deferred); 11 bugs QA7-301..311 (`PASS-3.md`) | Fable 5.1 (inherited) | `662e7f9` | 3 files, +422 / -0 | `WP4-QA3-mode.md` | — | GUI 74 checks (68 pass, 4 fail, 2 not concluded), TUI 63 (58 pass, 5 fail) | 36 (42) |
| F-3 | Fix pass 3: 10 of 11 rows (scratch RSS cap, scrolling menus, `.input` accept rows, Close Tab `[Save]`, `Menu ▸`); 310 not reproduced | Fable 5.1 (inherited) | `7ceb73b` (code `fbdaaa2`) | 47 files, +1157 / -66 | `WP4-F3-fixes.md` | `WP4-F3.md` | on `fbdaaa2`: qa.sh PASS (unit 1073, stub 1703, engine-unit 298, pty 202 OK), engine run.sh 289 | 72 (80) |
| Q | Final QA round: 58 scenarios (35 TUI, 23 GUI), Rokicki end to end 12/12, 20-min supervised soak, 21 `*_mouse.txt` re-run; 7 bugs QA7-401..407 (`FINDINGS.md`) | Opus | `32f66b8` | 3 files, +380 / -0 | `WP4-Q-mode.md` | — | 49 pass, 1 partial, 7 fail, 1 not concluded; soak PASS (parent 60.5 → 68.6 MB) | 37 (45) |
| F | Final fix round: 7 of 7 rows (MRU from `≡`, Summary words, U+1D00–1DBF glyphs, relative paths, worker kept on tab switch, no engine for untitled tabs, Rename on keywords) | Opus | `4b25824` (code `b30ded6`) | 21 files, +634 / -57 | `WP4-F-fixes.md` | `WP4-F.md` | on `b30ded6`: qa.sh PASS (unit 1073, stub 1743, engine-unit 298, pty 207 OK), engine run.sh 289, mac-menu-check PASS (first this round) | 63 (70) |
| V | Real-input verification of the deferred rows (Automation + Accessibility granted): 46 rows → 36 pass, 1 note, 3 fail / partial, 3 not concluded / not run, 2 deferred (Screen Recording); 5 bugs QA7-501..505 (`VERIFY.md`) | Opus | `8dba8a1` | 2 files, +166 / -7 | — | — | mac-menu-check PASS with the full bar list; QA6-120 still reproduces | 36 (35) |
| F-V | Fix pass for QA7-501..505: 4 of 5 (realpath session key, embedded scratch refusal, mac-menu-check SKIP instead of a false PASS, fixed-width status label); 503 not reproduced | Opus | `39ad9d0` (code `977bd87`) | 22 files, +584 / -71 | `WP4-FV-fixes.md` | `WP4-FV.md` | on `977bd87`: qa.sh PASS (unit 1073, stub 1762, engine-unit 303, pty 208 OK), engine run.sh 289, mac-menu-check PASS (sidebar SKIP) | 63 (60) |
| R | Final regression (12 commands, all PASS), Screen Recording capture addendum (VERIFY 6h, 12c pass), `bundle-app --dmg --install`, this report, HANDOFF / MAC-APP / QA-GUI updates | Opus | `d688282` (results), `d652d6a` (addendum), final docs commit after | docs only | — | `WP4-R.md` | section (a) | ≈ 80 (13:45 →) |

Consolidated QA7 table after F-V (`docs/qa/BUGS.md`): 47 rows → 42 fixed, 5 not reproduced, 0 open.
Phase 0 (2026-10-27 16:03, `7b587e8`) to the last feature merge (M3, 2026-11-09 05:33) and to F-V
(13:39) spans the 11-day machine-move gap (old machine idle after B3's acceptance at 2026-10-28 00:38,
resumed 2026-11-08 22:30). Working time on the old machine: 16:03 → 00:38 (8 h 35 min); on the new
machine: 22:30 → 13:39 (15 h 09 min) to F-V.

## (f) Measurements (from the QA and package files)

Apple M2 Ultra (24 cores, 64 GB), macOS 26.6.2, Lean 4.35.0 (IDEIL) / 4.34.1 (`/tmp/rok4`), unless a row says
the old M4 Pro (P1 to B3 ran there, before 2026-10-28). Every number comes from the file in its Source column;
the final regression's own figures are in section (a).

**Blueprint (Rokicki, `/tmp/rok4`, `~/.elan/bin/lake exe vbp …`).**

| What | Value | Source |
|---|---|---|
| First build (Verso + blueprint library compile, schema 9, 58 nodes, 9 chapters) | ≈ 16 min | [B2](status/WP4-B2.md), NIGHT-LOG-4 03:10 |
| Rebuild, Lean modules cached (`lake exe vbp build`, background) | 40.9 s | [FINDINGS](qa/round5/FINDINGS.md) §8 |
| Blueprint ▸ Build from the menu, cached `_out` | 10.4 s (Q), 22.3 s (QA-2); F5 rebuild 10.3 s | FINDINGS §8, [PASS-2](qa/round5/PASS-2.md) §13 |
| Build and Serve → `Preview URL` | 12 s (Q, TUI, warm), ≈ 30–35 s (QA-2, incl. rebuild), ≤ 62 s (V, GUI, real menu click) | FINDINGS, PASS-2, [VERIFY](qa/round5/VERIFY.md) |
| Build `[Cancel]` (real click) → `exit 130`, descendants killed | within 2 s | VERIFY |
| Reader open (`Blueprint: Open`, TUI, incl. the harness poll) | 581 ms (Q), 591 ms (QA-2) | FINDINGS, PASS-2 |
| Work Queue (manifest read) | 65 ms (QA-2), 98 ms (Q) | PASS-2, FINDINGS |
| Sorry scan (rok4, 221 files outside `.lake`) | 65 ms (QA-2 dump), < 3 s to the first `(1)` view (Q); == `grep -rnw sorry` (1 row) | PASS-2, FINDINGS, [B5](status/WP4-B5.md) (0.5 s) |
| Mathlib-sized sorry scan | not measured (next steps) | — |

**Web window (B3, WKWebView, `IDEIL_WEB_TRACE=1`, `open` → `done`).**

| What | Value | Source |
|---|---|---|
| Served blueprint site | 421 ms (Q), 443 ms cold / 108 ms warm (QA-2), 487 ms first / 119 / 100 ms cached (V) | FINDINGS, PASS-2, VERIFY |
| `file://` fixture | 437 / 344 ms (V), 348 ms (QA-3), 396 ms (B3, gui-drive) | VERIFY, PASS-3, B3 |
| Docs pages over the network (Open Documentation) | 628–996 ms (Q), 1074 ms cold / 530 ms (QA-2), `Std.HashMap.insert` anchor 964 ms (V) | FINDINGS, PASS-2, VERIFY |
| First page from the network, cold WebKit (old M4 Pro) | 4791 ms; same page warm in a new app 554 ms, same app 332 ms, reload 2013 ms | [B3](status/WP4-B3.md) |
| `◀ ▶ ⟳` (AX click → `done`) | 60 / 78 / 47 ms | VERIFY |
| Idle CPU with the window open (16 ms idle peek, M4 Pro) | 2.3–3.4 % | B3 |
| WebKit XPC processes | 18 before, 18 after every session (they exit with the window / app) | PASS-2, VERIFY |

**Scratchpad (B6, F-2, F-3, F-V).**

| What | Value | Source |
|---|---|---|
| Answer latency, supervised (`#eval (Finset.range 5).sum id`, `#check`, factorial, `Real.pi`) | 0.27–0.29 s (B6), ≈ 110 ms poll-bound (QA-2), every answer by the 2 s read over the 20-min soak (Q) | [B6](status/WP4-B6.md), PASS-2, FINDINGS |
| Supervised start on the preflight project | 25.5 s first open (B6); `supervised ✓` 2.6 s after launch (F-3, warm) | B6, [F-3](status/WP4-F3.md) |
| Runaway `#eval`, supervised, before F-2/F-3 | 23.3 GB at 4 s (QA-2), 11.4 / 22.4 / 33.5 / 44.4 GB at 2 / 4 / 6 / 8 s (QA-3) | PASS-2, PASS-3 |
| …after F-2 (respawn on the timeout row) | 23 GB → new worker 832 MB at 10 s; next `#eval` works without Ctrl-R | [WP4-F2](decisions/WP4-F2-fixes.md) |
| …after F-3 (growth cap 8192 MB, poll 500 ms) | cap tripped at +2 GB in 0.8 s (cap 2048); default cap: stopped at RSS 11 534 MB (Q soak), ≈ 10 GB peak | F-3, FINDINGS §3 |
| Scratch restart after a runaway | new worker `supervised ✓` 15.8 s after `[Run]` incl. the 10 s budget (QA-3); 1.0 s idle again (B6) | PASS-3, B6 |
| Embedded engine runaway (app process) | 1.73 → 6.5 → 11.9 → 17.3 GB in 3 s (≈ 5 GB/s); a watchdog + Ctrl-R cannot stop it (6.3 → 13.1 GB in 1.1 s after the restart) → refused since F-V | VERIFY, [WP4-FV](decisions/WP4-FV-fixes.md) |

**Memory (RSS).**

| Case | Parent | Worker | Source |
|---|---|---|---|
| 20-min soak, supervised, scratchpad + goals + Markdown preview + a runaway `#eval` at minute 10 (TUI 120×40, preflight `QaSoak.lean`) | **60.5 → 68.6 MB** (+8 MB over 21 min; PLAN-4 bound 400 MB) | 819–847 MB for each of six workers, no growth within a worker's life | FINDINGS §3 |
| Supervised worker idle, preflight (Mathlib) | — | 820–845 MB (Q), 880 MB (QA-3), 1388 MB (QA-2, `BinaryExpansion`-sized file), 1.50 GB (V, `Std` + `Mathlib.Tactic.Ring`); app 271 MB | FINDINGS, PASS-3, PASS-2, VERIFY |
| External engine, rok4 (4.34.1) | — | `lean --worker` 5537 MB + `lean --server` 311 MB | PASS-2 |
| CharacterSums.lean open → idle (rok4, external) | 28.4 s | 5.1 GB idle | [PASS-1](qa/round5/PASS-1.md) |
| Tab switch Lean → Markdown → Lean, supervised (QA7-405) | — | worker pid stable over two trips since F (before: a new worker each return) | [WP4-F](decisions/WP4-F-fixes.md) |

**Latency and CPU.**

| What | Value | Source |
|---|---|---|
| TUI `≡` menu open (SGR press → names) | 104–111 ms, poll-bound | PASS-3 |
| macOS menu, AX `click menu item` (instance without the shot clock) | 0.19–0.21 s | VERIFY |
| `open -a IDEIL.app <file>` into the running instance | ≤ 3 s, no freeze (QA7-101) | VERIFY |
| Cmd-Q with external engine + shell + blueprint server + web window → no process left | ≤ 3–4 s (5 quits) | VERIFY |
| Idle CPU, no web window (`tests/gui/idle_cpu.sh`) | 20–40 ms in 10 s (0 %) at every acceptance; final in (a) | status files, (a) |
| `50k first frame` (unit test) | 118–126 ms on the M2 Ultra (85 ms on the M4 Pro), threshold 100 → 150 ms | [mac-m2-ultra-timing](decisions/mac-m2-ultra-timing.md) |
| gui-smoke wall time | ≈ 26 min for 21 scripts: each `$(…)` capture waits a full `GUI_DRIVE_TIMEOUT` for the orphaned watchdog `sleep` (≈ 60 s per script), not the app | FINDINGS §8, [WP4-QA3-mode](decisions/WP4-QA3-mode.md) |

## (g) Product decisions to review

Every place where round 4 departed from `docs/PLAN-4.md`, from the round-3 behaviour, or from a
VS Code default, where the decision file says it chose. Values are as the code and decision files
stand after F-V (`977bd87`, docs `39ad9d0`). **(user)** marks a decision the user sees and should
confirm or reverse.

### Decision files written in round 4

Round 4 started on 2026-10-27 (P1, W1 to W5, C1 to C4, B3, F-1). It went on from 2026-11-08 on
the new Mac (bootstrap, then B1 to B6, M1 to M3, QA-2, F-2, QA-3, F-3, Q, F, V, F-V). 30 files.
`docs/decisions/mac-case-insensitive-tests-dir.md` dates from round 3 (2026-10-24, `05538da`), so it
is not on this list.

- [WP4-P1-pick-mouse.md](decisions/WP4-P1-pick-mouse.md): mouse in the quick pick (click a row to accept, `×` per row, wheel, right-press menus on the bar box and the palette, press outside = Esc), plus the `menu` script step and the gui-drive work-dir knobs.
- [WP4-W1-welcome-workspace.md](decisions/WP4-W1-welcome-workspace.md) **(user)**: Welcome tab; Open Folder / Open File / Open Recent; the runtime workspace switch (tabs outside the new root become read-only); a directory argument opens as a workspace; the active Welcome tab is replaced by the document opened from it.
- [WP4-W2-session.md](decisions/WP4-W2-session.md) **(user)**: per-project session restore (`~/.config/ideil/sessions`, `IDEIL_SESSION`). It saves tabs, cursors, scroll and layout. Tabs outside the root and preview tabs are not saved, and the split is not restored. There is also `View: Reopen Session Tabs`.
- [WP4-W3-palette-mru.md](decisions/WP4-W3-palette-mru.md) **(user)**: recently used commands at the top of the palette (≤ 10, `~/.config/ideil/commands`). Palette and menu-bar picks are recorded. Keys and context menus are not, and `palette` / `quit` never are. `Palette: Clear Recently Used` and `Forget "<title>"` remove entries.
- [WP4-W5-theme-mouse.md](decisions/WP4-W5-theme-mouse.md): every Color Theme control by mouse. It adds `◂ ▸` nudges, `[OK] [Cancel] [Default]`, title `[✓][✗]`, a slot action row and click-on-sample. The wheel moves the list without the selection, and the compact picker drops only its button row.
- [WP4-C1-languages.md](decisions/WP4-C1-languages.md) **(user)**: per-file language (Markdown, TOML, JSON, YAML, shell, Python, plain text). Only Lean gets an engine. `{} Lean 4` status item, `Change Language Mode…`; the plain bar shows the language only for non-Lean tabs.
- [WP4-C2-markdown.md](decisions/WP4-C2-markdown.md) **(user)**: Markdown preview tab (Ctrl-Shift-V GUI, Ctrl-K V to the side); hover docstrings rendered as Markdown (soft line breaks now join).
- [WP4-C3-image.md](decisions/WP4-C3-image.md) **(user)**: image tab (PNG / GIF / BMP drawn; JPEG probed but **not decoded**); zoom steps from fit; fit upscales; `.svg` opens as text; images now shown in the tree.
- [WP4-C4-split.md](decisions/WP4-C4-split.md) **(user)**: two editor groups. A file is never open twice. "Open to the Side" moves the tab, and a new group starts with a blank untitled tab. A split needs at least 80 editor columns. Ctrl-\ / Cmd-\ splits.
- [WP4-B3-web-window.md](decisions/WP4-B3-web-window.md) **(user)**: one reused native `WKWebView` window (GUI only; the terminal falls back to the browser), `◀ ▶ ⟳ Lean` strip, Cmd-W closes it, ATS local networking.
- [WP4-F1-fixes.md](decisions/WP4-F1-fixes.md): QA7-101..116. It owns the open-documents Apple Event, so `open -a` into a running instance works. Focus comes back after the native panel. QA7-104 is not an IDEIL bug (1Password owns Cmd-\). The sidebar shows `[Open Folder…]` when no folder is open.
- [mac-sdk-tapi.md](decisions/mac-sdk-tapi.md): GUI link falls back to an older `MacOSX*.sdk` whose `.tbd` stubs Lean's `ld64.lld` can read (CLT 27).
- [mac-m2-ultra-timing.md](decisions/mac-m2-ultra-timing.md): unit check `50k first frame` threshold 100 → 150 ms on the M2 Ultra (measured 118–126 ms).
- [WP4-B4-docs-lookup.md](decisions/WP4-B4-docs-lookup.md) **(user)**: `Go: Open Documentation` (Ctrl-Shift-D GUI only) to the hosted doc-gen pages. ImportGraph is not hosted (404) and gets the project-local message.
- [WP4-B1-blueprint-build.md](decisions/WP4-B1-blueprint-build.md) **(user)**: Blueprint Build / Build and Serve / Stop / Cancel, and a `[Cancel]` button row in the Build panel. The status glyph is `▤`, not `📘`, and the serve run shares the build slot.
- [WP4-B2-blueprint-reader.md](decisions/WP4-B2-blueprint-reader.md) **(user)**: blueprint reader tab in both shells with collapsible cards, `Lean:` jumps and `uses:` links. It uses its own node status rule, and the manifest schema is not checked.
- [WP4-B6-scratchpad.md](decisions/WP4-B6-scratchpad.md) **(user)**: scratchpad panel (`#eval` / `#check` in the current file's context). The budget is 2 × goal timeout. History is global in `~/.config/ideil/scratch` (200 entries). The pass-through keys are the terminal's plus every unused Ctrl chord.
- [WP4-M1-dialogs.md](decisions/WP4-M1-dialogs.md) **(user)**: modal dialogs for quit / close / overwrite / Replace in Files (the message-line prompt stays under them); clickable completion and hover; find-bar buttons incl. `[Aa]`; drag auto-scroll; horizontal wheel.
- [WP4-M2-mouse-targets.md](decisions/WP4-M2-mouse-targets.md) **(user)**: GUI scrollbars, gutter / status / tab strip / breadcrumb / panel clicks, Explorer New / Rename / Delete (**Delete is permanent and recursive**), git hunk menu with `Revert hunk`, `Terminal: New Shell`.
- [WP4-B5-work-queue-sorries.md](decisions/WP4-B5-work-queue-sorries.md) **(user)**: Work Queue and project-wide Sorry Tracker panel tabs, `? N sorries` status item, scanner semantics close to `grep -w sorry`.
- [WP4-M3-menus.md](decisions/WP4-M3-menus.md) **(user)**: one menu tree for both shells. Bar: `IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window`. The terminal gets a `≡` two-level menu and the status bar a right-press panel menu. Items moved, among them **Scratchpad from Blueprint to Lean**. A coverage test puts every command in a menu.
- [WP4-M3-command-bar-default.md](decisions/WP4-M3-command-bar-default.md) **(user)**: `IDEIL_COMMAND_BAR` on by default in the terminal at ≥ 100 columns.
- [WP4-QA2-mode.md](decisions/WP4-QA2-mode.md): QA-2 ran in scripted-GUI mode (Automation / Accessibility not granted); what that cannot cover.
- [WP4-F2-fixes.md](decisions/WP4-F2-fixes.md): QA7-201..208. Manifest real paths are respelled under the root. A runaway supervised scratch evaluation replaces the worker. Blueprint builds keep only Problems entries in files that exist.
- [WP4-agent-model.md](decisions/WP4-agent-model.md) **(user)**: B1 through F-3 on 2026-11-08/09 ran on Claude Fable 5.1, inherited from the session (not Opus as PLAN-4 says); not redone; `model: opus` explicit from Q on.
- [WP4-QA3-mode.md](decisions/WP4-QA3-mode.md): QA-3 in scripted-GUI mode, as QA-2; notes the gui-drive watchdog `sleep` holding the capture pipe (~60 s per script).
- [WP4-F3-fixes.md](decisions/WP4-F3-fixes.md): QA7-301..311. Menus scroll. `Menu ▸` is in the status-bar menu while the bar is hidden. `[Save]` on Close Tab saves then closes. Scratch evaluations get an RSS growth cap, and the other group gets its scrollbar.
- [WP4-Q-mode.md](decisions/WP4-Q-mode.md): final round Q in scripted-GUI mode; one harness session wrote `~/.config/ideil/scratch` (left for the user to delete).
- [WP4-F-fixes.md](decisions/WP4-F-fixes.md) **(user)**: QA7-401..407. **Untitled tabs get no engine until saved** (QA7-406). Courier New is the fallback for modifier letters. Back to the engine's own document sends `update` (QA7-405). Rename refuses keywords.
- [WP4-FV-fixes.md](decisions/WP4-FV-fixes.md) **(user)**: QA7-501..505. **The embedded engine refuses `#eval` & co in the scratchpad** (option (a)). **The session is keyed on the folder's realpath** and nothing is migrated. `mac-menu-check` gives SKIP without shots. The chrome file-label slot is fixed per layout.

### Workspace, session, palette

| Decision | Now | Alternative |
|---|---|---|
| Directory argument **(user)** | a folder on the command line (or the first existing directory among the arguments) is the workspace; no argument → the Welcome tab with the cwd as root (unless `/`). The QA1-14 / QA2-02 "Cannot open … directory" expectations became the Welcome tab ([W1](decisions/WP4-W1-welcome-workspace.md)) | refuse a directory, as before |
| Welcome tab replaced **(user)** | the active Welcome tab gives its place to the document opened from it (New File, recent file, tree, Open File); opened while inactive it stays ([W1](decisions/WP4-W1-welcome-workspace.md)) | keep Welcome as its own tab (VS Code) |
| Workspace switch | tabs outside the new root become read-only (`roByWorkspace`); a modified one stays editable until saved; P7's read-only definition targets never flip; the old root's session is saved first ([W1](decisions/WP4-W1-welcome-workspace.md), [W2](decisions/WP4-W2-session.md)) | close the outside tabs; or leave them writable |
| `/` as a workspace | refused with a message, never recorded (QA7-105) ([F-1](decisions/WP4-F1-fixes.md)) | allow it |
| Open File with no folder | the file's project (`rootOfDir parent`) becomes the workspace, in the native panel, the TUI prompt (QA7-113) and `open -a` ([F-1](decisions/WP4-F1-fixes.md)) | open the file with no root |
| Path prompt | a typed folder is checked: missing → `No such folder: <p>`, prompt again on the parent (QA7-103); `//` restarts the path; relative and `~/` paths resolve against the listed folder / `$HOME` (QA7-404); file-kind paths may name a new file ([F-1](decisions/WP4-F1-fixes.md), [F](decisions/WP4-F-fixes.md)) | accept as typed |
| NSOpenPanel file types | any type (no `.lean` filter), so Markdown / TOML / images open ([W1](decisions/WP4-W1-welcome-workspace.md)) | `.lean` only |
| Session restore **(user)** | per project, `~/.config/ideil/sessions/<hex of the root's hash>`, `IDEIL_SESSION=<dir>\|off`; saved 2 s after every change and at once on quit / switch / Close Folder; only text tabs with a path inside the root (not untitled, not previews, not `roByWorkspace`); both groups' tabs restored as one group, **the split itself is not restored**; missing files skipped with a message ([W2](decisions/WP4-W2-session.md), [C4](decisions/WP4-C4-split.md)) | restore the split too; a single global session; VS Code's workspace storage |
| Session key **(user)** | `Session.canonical root` = `realPath` (else the root as given): `/tmp/rok4` and `/private/tmp/rok4` (or a symlink and its target) share one session; `root =` is still written as given. **Nothing migrated**: a session saved under a non-canonical spelling before F-V is no longer found (QA7-501) ([F-V](decisions/WP4-FV-fixes.md)) | key on the spelling (pre-F-V); migrate old files once |
| Bad session file | moved aside to `<file>.bad`, reason said once (`version 7 (this IDEIL reads version 1)`); a fresh file is written (QA7-106) ([F-1](decisions/WP4-F1-fixes.md)) | overwrite silently (pre-F-1); refuse to start |
| Palette MRU **(user)** | ≤ 10 commands first, detail `recently used`, in `~/.config/ideil/commands` (off with `IDEIL_CONFIG=off`). Recorded: palette accepts in commands mode, macOS menu-bar picks, `≡` tree picks (QA7-401). Never: keys, context-menu rows, `palette`, `quit`, `setLanguage`, panel-button commands. Recorded before the command runs ([W3](decisions/WP4-W3-palette-mru.md), [F](decisions/WP4-F-fixes.md)) | record keys too; frequency instead of recency |
| `Clear Recently Used` placement | palette row and the palette's right-press menu only, not in the menu bar ([W3](decisions/WP4-W3-palette-mru.md)) | an Edit or View entry |
| Quick pick outside press | closes as Esc and the press goes on to what is under it; a wheel outside an open pick is swallowed (VS Code scrolls the editor) ([P1](decisions/WP4-P1-pick-mouse.md)) | scroll the editor under it |
| Theme picker wheel | wheel up raises R/G/B and the hue (a spinner; QA7-110 reversed W5's "down = Right"); the grid keeps the list's convention (wheel up = the row above) ([W5](decisions/WP4-W5-theme-mouse.md), [F-1](decisions/WP4-F1-fixes.md)) | W5's direction (down = +) |
| Theme list wheel | the wheel scrolls the list without moving the selection; a movement key or a sample press brings it back; a press on a visible row keeps the wheel position ([W5](decisions/WP4-W5-theme-mouse.md)) | the selection follows the wheel |

### Files, languages, preview, image

| Decision | Now | Alternative |
|---|---|---|
| Engine per language **(user)** | only `.lean` (and `lakefile.lean`) gets an engine; other languages show `engine: -` and `(Markdown file; no engine)`, no worker spawned; a tab switched to Lean starts one and back again shuts it down when no tab needs it (QA7-116) ([C1](decisions/WP4-C1-languages.md), [F-1](decisions/WP4-F1-fixes.md)) | keep the engine attached to every tab |
| Language status **(user)** | chrome bar always `{} <Lang>` (`{} lean4` became `{} Lean 4`); the plain bar appends ` \| <name>` only for non-Lean tabs; special tabs (Welcome, image, theme, preview, diff) show no language or Spaces (QA7-111) ([C1](decisions/WP4-C1-languages.md), [F-1](decisions/WP4-F1-fixes.md)) | show `Lean 4` in the plain bar too (would move every pty pin) |
| Verso blueprint chapters | `.lean` files stay Lean tabs (engine, abbreviations); only `.md` files preview ([C1](decisions/WP4-C1-languages.md), [C2](decisions/WP4-C2-markdown.md)) | a Verso-aware mode |
| Untitled tabs and the engine **(user)** | New File's tab, the split's placeholder and the Close Tab placeholder have **no engine until Save As names them**: status `engine: - (untitled)`, navigation `No engine for this file (untitled: save it first)`. Before F a New File buffer was elaborated against whatever Lake project the cwd was in and ran `lake setup-file` there (QA7-406) ([F](decisions/WP4-F-fixes.md)) | elaborate untitled buffers in a scratch, project-less engine |
| Untitled predicate | `EditorDoc.isUntitled` = the `untitled` flag, or the never-saved `untitled.lean` placeholder; shown by its bare name in the breadcrumbs (QA7-207/301/306); the placeholder stays writable across a workspace switch. The split placeholder is `Lean 4` (QA7-308) ([F-2](decisions/WP4-F2-fixes.md), [F-3](decisions/WP4-F3-fixes.md)) | set `untitled := true` on the placeholder (changes Save to Save As) |
| Back to the engine's document | switching back to the document the supervised engine already holds (Lean → Markdown → Lean) sends `update 0` instead of `openDoc`, so the worker is kept; a switch to **another** Lean document still starts a new worker (QA6-514) (QA7-405) ([F](decisions/WP4-F-fixes.md)) | a grace delay before the shutdown; a worker per tab |
| Project config notice | saving `lakefile.*` / `lake-manifest.json` / `lean-toolchain` says once per session `project config changed: Restart Engine (<Ctrl-R>) …` ([C1](decisions/WP4-C1-languages.md)) | restart automatically |
| Markdown preview **(user)** | a separate tab (`Plain Text`, no engine, infoview hidden), re-rendered 300 ms after an edit; heading rows fold on click, links follow (`http(s)`/`mailto` → browser, `#anchor` → heading, else the file); no scroll sync, no inline images (`[image: alt]`), `<http://…>` autolinks are links (QA7-108) ([C2](decisions/WP4-C2-markdown.md), [F-1](decisions/WP4-F1-fixes.md)) | live split preview with scroll sync (VS Code) |
| Hover docstrings | rendered as Markdown; soft line breaks now join into paragraphs (a docstring shown one line per row now flows) ([C2](decisions/WP4-C2-markdown.md)) | keep raw lines |
| "To the side" too narrow | below 80 editor columns `Open Preview to the Side` opens a tab in the focused group; `Split Editor` / `Open to the Side` refuse with `Split needs at least 80 editor columns (now N)` ([C4](decisions/WP4-C4-split.md)) | refuse in all cases |
| Image formats **(user)** | PNG, GIF, BMP drawn; **JPEG probed (size in the status) but not decoded** (Homebrew's raylib 6.2 has no `SUPPORT_FILEFORMAT_JPG`): toolbar over an empty area; `.svg` opens as text with `SVG preview is not supported`; `.pdf` still refused as non-UTF-8 ([C3](decisions/WP4-C3-image.md)) | build raylib with JPG; decode via ImageIO |
| Image zoom | from fit, zoom in → 100 %, zoom out → 75 %; Cmd-0 = fit; 1:1 = one image pixel per canvas pixel; fit upscales small images (bilinear); no panning; the TUI shows the indicator only ([C3](decisions/WP4-C3-image.md)) | fit never upscales; Ctrl-wheel zoom |
| Images in the tree | `.png .jpg .jpeg .gif` are no longer hidden (`.icns` still is); only `Lang.text` rows are dimmed ([C3](decisions/WP4-C3-image.md), [C1](decisions/WP4-C1-languages.md)) | hide them as before |
| Modifier letters (GUI) | Courier New (stock macOS) is the last on-demand fallback, covering U+1D00–1DBF (`ᵏ ᵢ ᵀ`); glyphs another font already supplies keep their source (QA7-403) ([F](decisions/WP4-F-fixes.md)) | bundle a font with full coverage |

### Split editor

| Decision | Now | Alternative |
|---|---|---|
| Same file twice **(user)** | never: opening a file the other group shows focuses that group (one buffer, undo, dirty flag, engine text per path); a Markdown preview beside its source is the only "same content twice" ([C4](decisions/WP4-C4-split.md)) | VS Code's duplicate editors on a shared model |
| Open to the Side **(user)** | **moves** the tab (VS Code duplicates); a lone tab leaves a blank tab behind ([C4](decisions/WP4-C4-split.md)) | duplicate |
| New group content | a blank untitled tab, replaced by the first file opened / moved there; no engine (QA7-406), `Lean 4` language (QA7-308) ([C4](decisions/WP4-C4-split.md), [F-3](decisions/WP4-F3-fixes.md), [F](decisions/WP4-F-fixes.md)) | an empty group with no tab |
| Keys | Split Ctrl-\ (both shells; Cmd-\ on macOS, **taken by 1Password on this Mac**, QA7-104); Join Ctrl-K J; focus Ctrl-1/2 (Cmd-1/2) and Ctrl-K 1/2/O; F6 stops left group, right group, sidebar, infoview, panel ([C4](decisions/WP4-C4-split.md), [F-1](decisions/WP4-F1-fixes.md)) | another chord for split |
| Width | right group width `splitWidth` saved in the UI config (0 = half, clamped `[30, ew-30]`); dropped below 80 editor columns (the groups kept); the infoview's auto-show never hides a visible split (F9 still does) ([C4](decisions/WP4-C4-split.md)) | let the infoview win |
| Engine follows focus | the engine and infoview follow the focused group; the other group keeps the diagnostics it had; git hunks for the focused group only ([C4](decisions/WP4-C4-split.md)) | an engine per group |
| Unfocused group mouse | any press or wheel in the other group focuses it and re-dispatches once, so a press on its tab focuses and starts the drag, and a middle press closes it (QA7-503 not reproduced); the strip's first cell belongs to the sidebar border ([C4](decisions/WP4-C4-split.md), [F-V](decisions/WP4-FV-fixes.md)) | — |
| Other group scrollbar | its own track at `text2`'s last column, scrolled in place without moving the focus (F-3 follow-up to QA7-311) ([F-3](decisions/WP4-F3-fixes.md)) | focused group only (M2) |

### Blueprint, web, docs, work queue, scratchpad

| Decision | Now | Alternative |
|---|---|---|
| Blueprint status glyph **(user)** | `▤ blueprint` (`⟳` building, `:port` served): the GUI font renders `📘` (U+1F4D8) as `?` and it is 2 cells wide; the status hit tests are now cell-width aware anyway ([B1](decisions/WP4-B1-blueprint-build.md)) | ship a colour-emoji font and use `📘` |
| Blueprint workspace | the open folder's Lake workspace, else the active document's; detection once per root change ([B1](decisions/WP4-B1-blueprint-build.md)) | always the document's (as `lake build`) |
| Serve run in the build slot | the serve run shows in the Build panel (`vbp serve: serving :8123`); `Blueprint: Build` while serving takes the slot back, the server keeps running; `[Cancel]` on the serve run stops the server ([B1](decisions/WP4-B1-blueprint-build.md)) | a separate server panel |
| Cancel | SIGSTOP the child, SIGTERM it and its descendants, SIGCONT, SIGKILL after 300 ms; exit 130 written by the waiter ([B1](decisions/WP4-B1-blueprint-build.md)) | SIGTERM only |
| Blueprint Problems | for `vbp` runs, only entries whose file exists under the root (drops the VersoBlueprint dependency lint replayed twice per run); `lake build` unchanged (QA7-203) ([F-2](decisions/WP4-F2-fixes.md)) | filter `lake build` too |
| Blueprint with engine off | the Blueprint commands do nothing with `IDEIL_ENGINE=off` (the hooks live in the engine bridge); pre-existing, not filed ([F-2](decisions/WP4-F2-fixes.md) side notes, [B1](decisions/WP4-B1-blueprint-build.md)) | move the hooks out of the bridge |
| Reader node status | with declarations: worst of `sorry` > `missing` > `axiom` > `proved`; without: from the graph statuses; the manifest schema version (9 on 4.34, 10 on 4.35) is not checked; real manifest paths respelled under the root as given (QA7-201) ([B2](decisions/WP4-B2-blueprint-reader.md), [F-2](decisions/WP4-F2-fixes.md)) | show both statuses; refuse unknown schemas |
| Reader text | JS pages show their static text; form controls and the summary card classes get word breaks (QA7-208, QA7-402), plain adjacent spans still join (Verso's glued code tokens) ([F-2](decisions/WP4-F2-fixes.md), [F](decisions/WP4-F-fixes.md)) | a space between every pair of elements; read the CSS |
| Reader in the terminal | `[Rebuild]  [Open in Browser]` (no `[Open in Web View]`, QA7-204) ([F-2](decisions/WP4-F2-fixes.md)) | — |
| Web window **(user)** | one native window, reused and retitled, placed beside the main window (or its saved frame); `◀ ▶ ⟳ Lean`; `target=_blank` loads in the same view; Cmd-W closes it, Cmd-Q quits, other menu keys stay in the page (Cmd-C: use the page's context menu); the editor becomes key again when it closes; 16 ms idle wait while open (2.3–3.4 % CPU) ([B3](decisions/WP4-B3-web-window.md)) | tabs in the web window; route all menu keys |
| Web view in the terminal **(user)** | `Web view is GUI only; opening in the browser` and `/usr/bin/open <url>` ([B3](decisions/WP4-B3-web-window.md), [B1](decisions/WP4-B1-blueprint-build.md)) | refuse |
| Docs lookup **(user)** | `Go: Open Documentation` (GUI Cmd-Shift-D, no TUI key: the terminal sends Ctrl-D), Go menu and text context menu; hosted roots Mathlib, Batteries, Aesop, Plausible, ProofWidgets, Qq, Init, Std, Lean, Lake, LeanSearchClient; **ImportGraph (404) and project code → `No hosted docs for <name> (project-local)`**; external engine / read-only tab / no identifier → a message ([B4](decisions/WP4-B4-docs-lookup.md)) | local doc-gen; a TUI chord |
| Sorry rows | `? <rel>:<line>:<col>  <decl>`, `(engine)` for engine-only hits; one click jumps; status item `? N sorries` shown from the open buffers before the first scan ([B5](decisions/WP4-B5-work-queue-sorries.md)) | `path:line decl ?` (design note) |
| Sorry scanner | the word `sorry` outside comments / strings / char literals (`sorry'`, `sorry₁` are not hits; `grep -w` differs on `sorry'`); `.lake`, `.git`, hidden skipped; 2 MB per file, 5000 hits ([B5](decisions/WP4-B5-work-queue-sorries.md)) | engine-only |
| Work queue | statements ready first, then proofs ready (`○`), then incomplete proofs (`?`), each in site order; `needs:` lists `uses` labels; `[Refresh]` re-reads the site ([B5](decisions/WP4-B5-work-queue-sorries.md)) | — |
| Scratchpad in the Lean menu **(user)** | M3 moved `Scratchpad` from Blueprint to Lean ("a `#eval` tool, not a blueprint one"); `Sorry Tracker` stays in Blueprint beside `Work Queue` ([M3](decisions/WP4-M3-menus.md), [B6](decisions/WP4-B6-scratchpad.md)) | keep it under Blueprint (B6's placement) |
| Scratchpad context | evaluated in the active file's context; a non-Lean / read-only tab says `… open a writable .lean tab first` rather than using the last Lean tab's engine (QA7-308) ([F-3](decisions/WP4-F3-fixes.md)) | fall back to the last Lean tab |
| Scratchpad runaway, supervised | budget 2 × goal timeout (10 s), then the worker is **replaced** and the row says so (QA7-202); and every 500 ms the worker's RSS is sampled: replaced when it grew by more than **`IDEIL_SCRATCH_RSS_MB` (default 8192 MB) over its RSS at the start of the evaluation** (a growth cap, not an absolute one; `off`/`0` disables; overshoot ≈ one poll of allocation; Q saw it trip at 11.5 GB) (QA7-311) ([F-2](decisions/WP4-F2-fixes.md), [F-3](decisions/WP4-F3-fixes.md)) **(user)** | an absolute cap; a lower default; Ctrl-R only (B6) |
| Scratchpad runaway, embedded **(user)** | the app's embedded engine **refuses** `#eval`, `#eval!`, `run_cmd`, `run_elab`, `run_meta`, `#guard` up front: `#eval is not available with the embedded engine (use the default supervised engine); #check/#print/#reduce work`. Measured: Ctrl-R did not stop the growth (6.3 → 13.1 GB in 1.1 s), so a watchdog (option b) could only report. The engine CLI and `#eval` in the file are unchanged (QA7-502, option (a)) ([F-V](decisions/WP4-FV-fixes.md)) | (b) an RSS watchdog on the app that marks the engine failed |
| Scratchpad history | global (not per project) `~/.config/ideil/scratch`, oldest first, 200 kept, read the first time the tab opens, written after each run; `IDEIL_SCRATCH_HISTORY=path\|off` ([B6](decisions/WP4-B6-scratchpad.md)) | per project in the W2 session |
| Scratchpad keys | Ctrl-R, Ctrl-S, Ctrl-B, function keys pass through; Ctrl-L clears the rows; Enter while pending supersedes the run; a click on a result row re-runs its command ([B6](decisions/WP4-B6-scratchpad.md)) | the terminal's pass-through set only |

### Dialogs, mouse, menus

| Decision | Now | Alternative |
|---|---|---|
| Dialogs | quit / close / overwrite / Replace-in-Files confirmations are modal dialogs; the old message-line prompt text and keys stay under them (Ctrl-Q / Ctrl-S / Ctrl-W still act) ([M1](decisions/WP4-M1-dialogs.md)) | dialog only |
| `[Save]` on Close Tab **(user)** | **saves, then closes** the tab once the save completed (VS Code); Esc / Cancel on Save As, an empty name, the overwrite dialog's Cancel / Revert drop the close (QA7-305). M1 kept the tab open ([F-3](decisions/WP4-F3-fixes.md), [M1](decisions/WP4-M1-dialogs.md)) | save and keep the tab (M1) |
| Overwrite dialog | `[Overwrite] [Revert] [Cancel]`, Cancel selected ([M1](decisions/WP4-M1-dialogs.md)) | Overwrite selected |
| Hover `Go to Definition` row | on every text hover (asks the engine at the anchor; the hover carries no location) ([M1](decisions/WP4-M1-dialogs.md)) | only when a location is known |
| Find bar | `[↑] [↓] [Aa] [×]` and replace buttons; `[Aa]` cycles smart → on → off (Alt-C); dropped on narrow bars ([M1](decisions/WP4-M1-dialogs.md)) | — |
| Tree Delete **(user)** | `Explorer: Delete…` **deletes permanently and recursively** (`Rt.IO.removeAll`), nothing goes to the Trash; dialog `This cannot be undone.` with `[Cancel]` selected (Enter cancels); tabs under the path close in both groups; the workspace folder itself cannot be deleted or renamed ([M2](decisions/WP4-M2-mouse-targets.md)) | move to the Trash (Finder / `NSFileManager trashItemAtURL`) |
| New File / Folder prompts | prefilled `new-file.lean` / `new-folder` (selected), so the `[Create]` row works mouse-only (VS Code starts empty) ([M2](decisions/WP4-M2-mouse-targets.md)) | empty |
| Rename in the tree | re-points open tabs by path prefix in both groups, keeping text, undo and dirty state ([M2](decisions/WP4-M2-mouse-targets.md)) | close them |
| Revert hunk | refuses a dirty tab; otherwise puts the HEAD lines back as one undoable edit (not saved); `Show diff` is a summary in the message line ([M2](decisions/WP4-M2-mouse-targets.md)) | `git checkout -p` on disk |
| Status bar clicks | engine → Restart Engine; kernel / check → a small menu (full labels, Restart, Build), not a toggle; file item = the whole shown path → Reveal / Copy Path / Revert; branch → Commit / Stash / Diff / Refresh ([M2](decisions/WP4-M2-mouse-targets.md)) | a kernel toggle command |
| Chrome file-label slot | the file label and tab counter take a width fixed per layout (engine label reserved at 36 cells), so they do not move as the engine text changes; long paths are therefore always shortened at some widths (`…/Defs.lean` at 120 cols); the plain bar is unchanged (QA7-505) ([F-V](decisions/WP4-FV-fixes.md)) | a fixed engine slot too; let it move (pre-F-V) |
| Scrollbars | GUI only, drawn as overlays on the last text column; no overscroll for the thumb; `View: Toggle Scrollbars` (GUI, not saved); none in the terminal or on the Scratchpad ([M2](decisions/WP4-M2-mouse-targets.md), [M3](decisions/WP4-M3-menus.md)) | terminal scrollbars |
| Panel header buttons | `[+]` (Terminal), `[⟳]` (Build, Search, Audit) in the header before ` ⤢ ×`, not a body row; the key hint is cut with `…` before them (QA7-205) ([M2](decisions/WP4-M2-mouse-targets.md), [F-2](decisions/WP4-F2-fixes.md)) | B1's body button row |
| Menu tree **(user)** | one table for both shells; items **moved, not copied** (Build / Cancel Build View → Lean, Quick Fix Edit → Lean, Diff with HEAD Go → Git, Scratchpad Blueprint → Lean); every command in a menu except a named exemption list, enforced by a test ([M3](decisions/WP4-M3-menus.md)) | copies in several menus |
| Command bar in the TUI **(user)** | `IDEIL_COMMAND_BAR` **on by default in the terminal at ≥ 100 columns and ≥ 8 rows**, whatever `IDEIL_CHROME` says; `off` removes it, `on` forces it at any width; no UI-config key. `IDEIL_CHROME`'s default is unchanged (terminal off). The pty harness keeps the pre-M3 default so 44 scenarios keep their rows ([M3 default](decisions/WP4-M3-command-bar-default.md)) | off by default (round 3); on at 120+ (round-3 next step) |
| `Menu ▸` row **(user)** | the status bar's right-press panel menu gains a first row `Menu ▸` (the `≡` tree, opening upward) **only while the command bar is hidden** (below 100 cols or `IDEIL_COMMAND_BAR=off`); with the bar the menu is unchanged (QA7-303) ([F-3](decisions/WP4-F3-fixes.md)) | always a lone `≡` in the top-left (costs a row) |
| Panel menu | shows, never hides; Search opens the tab, not the Find in Files prompt ([M3](decisions/WP4-M3-menus.md)) | toggle |
| Tall menus | scroll inside their box with `▲ N more` / `▼ N more` rows (QA7-302); menus that fit draw as before ([F-3](decisions/WP4-F3-fixes.md)) | clip (M3) |
| Input prompts | every `.input` prompt has a clickable accept row (`[Search]`, `[Replace]`, `[Rename]`, `[Commit]`, `[Save]`, `[Create]`, `[Rename]`, URL) (QA7-304) ([F-3](decisions/WP4-F3-fixes.md)) | Enter only |
| Rename Symbol | refused on a keyword, tactic, number, comment or string: `Nothing to rename here` (QA7-407) ([F](decisions/WP4-F-fixes.md)) | — |
| Quick Fix with no engine | answers at once `No code actions (engine off)` / `(no engine for this tab)` (QA7-309) ([F-3](decisions/WP4-F3-fixes.md)) | — |
| Panel size message | `The panel needs at least 13 rows` when the command bar takes a row (threshold unchanged: 12 under the bar) (QA7-307) ([F-3](decisions/WP4-F3-fixes.md)) | lower the threshold |

### QA mode and process

| Decision | Now | Alternative |
|---|---|---|
| QA in scripted-GUI mode **(user)** | QA-2, QA-3 and Q ran the real `ideil-gui` under `IDEIL_GUI_SCRIPT` through `gui-drive.sh` (`menu` steps fire the same `AppMsg.command` as the macOS bar; shots are the window content) and the TUI with real input through `tests/harness`, because macOS Automation / Accessibility was not granted to the agent's terminal (`osascript … System Events` exit 124, `screencapture` refused). The real-input items were pooled for V ([QA2](decisions/WP4-QA2-mode.md), [QA3](decisions/WP4-QA3-mode.md), [Q](decisions/WP4-Q-mode.md)). QA-1 and V used real input (`mac-drive.sh`); V had no Screen Recording, so hand pointers and the web window's content are still unverified | grant Automation + Screen Recording to the terminal before the next round |
| `mac-menu-check.sh` without shots | the sidebar step prints `sidebar: SKIP (…)` when the window shots are missing / empty and does not fail the run; two real shots still PASS / FAIL by `cmp` (QA7-504) ([F-V](decisions/WP4-FV-fixes.md)) | FAIL |
| Agent model **(user)** | B1, B4, B2, B6, M1, M2, B5, M3, QA-2, F-2, QA-3, F-3 ran on Claude Fable 5.1, inherited from the session's `/model`, not Opus as PLAN-4 says; all passed the full acceptance gate on the merged tree, so nothing was redone; from Q on every dispatch passes `model: opus` ([agent-model](decisions/WP4-agent-model.md)) | redo those packages on Opus |
| Stray file | one Q harness session ran without the `…=off` flags and wrote `~/.config/ideil/scratch` (4 commands); deleting it was refused by the permission classifier, so it is left for the user (`rm ~/.config/ideil/scratch`) ([Q](decisions/WP4-Q-mode.md)) | — |

### Machine (new Mac: M2 Ultra, macOS 26.6.2, CLT 27)

| Decision | Now | Alternative |
|---|---|---|
| SDK for the GUI link | `macSdkPath` (`lakefile.lean`): `xcrun --show-sdk-path` (so `SDKROOT` still wins); if that SDK's `Cocoa.tbd` names `arm64e.x1`, the newest sibling `MacOSX<digit>*.sdk` without it (26.5 on CLT 27). C objects still compile against the default SDK's headers ([mac-sdk-tapi](decisions/mac-sdk-tapi.md)) | link with Apple's `ld` (`-fuse-ld=ld`, untested against U3b / F-A); `SDKROOT` in `env.sh` |
| `50k first frame` threshold | 150 ms (was 100) on the M2 Ultra (118–126 ms measured; M4 Pro had 85 ms); the keystroke check keeps 100 ms; the report's budget stays "< 100 ms on the M4 Pro" ([mac-m2-ultra-timing](decisions/mac-m2-ultra-timing.md)) | a per-machine threshold; speed up the first lex |

## (h) Open bugs and known limits

State of [`docs/qa/BUGS.md`](qa/BUGS.md) after F-V (`977bd87`, docs `39ad9d0`). **No P0 or P1 is
open.** The consolidated QA7 table ("Round 4: consolidated QA7 status") has **47 rows: 42 fixed,
5 not reproduced, 0 open.**

### Round-4 rows (QA7) by pass

| Pass | Build | Found | Severity | Fixed (by) | Not reproduced | Open |
|---|---|---|---|---|---|---|
| QA-1 (QA7-1xx, real input) | `37ed060` | 16 | P1 1, P2 3, P3 12 | 14 (F-1) | 2 (104, 115) | 0 |
| QA-2 (QA7-2xx, scripted GUI) | `75802fc` | 8 | P2 2, P3 6 | 7 (F-2, `6d3a0cf`) | 1 (206) | 0 |
| QA-3 (QA7-3xx, scripted GUI) | `cf8a404` | 11 | P3 11 | 10 (F-3, `fbdaaa2`) | 1 (310) | 0 |
| Q (QA7-4xx, scripted GUI) | `4ab3900` | 7 | P2 2, P3 5 | 7 (F, `b30ded6`) | 0 | 0 |
| V (QA7-5xx, real input) | `18557b2` | 5 | P2 1, P3 4 | 4 (F-V, `977bd87`) | 1 (503) | 0 |
| **Total** | | **47** | **P1 1, P2 8, P3 38** | **42** | **5** | **0** |

Q re-verified 24 fixed rows (all held, none regressed). V confirmed QA7-101 and QA7-102 with real
input.

| ID | Sev | Title | State |
|---|---|---|---|
| QA7-101 | P1 | `open -a` into a running instance opens nothing, and the instance then freezes | fixed (F-1; V holds with real input) |
| QA7-102 | P2 | Keyboard focus is not returned after the native open panel | fixed (F-1; V holds) |
| QA7-103 | P2 | Path prompt accepts a non-existent folder (and builds odd paths) | fixed (F-1) |
| QA7-104 | P2 | Cmd-\ and Ctrl-\ do not split with real key events | not reproduced (F-1): 1Password 7's global Cmd-\ hotkey; V: real Ctrl-\ splits |
| QA7-105 | P3 | `/` accepted as a workspace and a recent project | fixed (F-1) |
| QA7-106 | P3 | Corrupt or other-version session is discarded silently and overwritten | fixed (F-1) |
| QA7-107 | P3 | A restored tab is horizontally scrolled | fixed (F-1) |
| QA7-108 | P3 | Markdown preview drops `<http://…>` autolinks | fixed (F-1) |
| QA7-109 | P3 | Theme header says `(edited)` after Cancel | fixed (F-1) |
| QA7-110 | P3 | Picker wheel direction reads inverted | fixed (F-1) |
| QA7-111 | P3 | Special tabs show Lean facts in the status bar | fixed (F-1) |
| QA7-112 | P3 | 80-column palette hides `recently used` behind a long key hint | fixed (F-1) |
| QA7-113 | P3 | TUI Open File with no folder sets no root; `/private/tmp` recorded as a project | fixed (F-1) |
| QA7-114 | P3 | Infoview auto-show silently off at the default size after widening it | fixed (F-1) |
| QA7-115 | P3 | Click into the unfocused split group leaves status/title on the other group | not reproduced (F-1; 1Password overlay was up during QA) |
| QA7-116 | P3 | A worker started by changing the language to Lean stays after changing back | fixed (F-1) |
| QA7-201 | P2 | `Lean:` jump from the reader opens the file under the manifest's realpath; the same file can be opened twice | fixed (F-2) |
| QA7-202 | P2 | Scratchpad runaway `#eval`: the 10 s timeout only reports; the worker keeps allocating until Ctrl-R | fixed (F-2; F-3 added the RSS cap) |
| QA7-203 | P3 | vbp build progress lines land in the Problems tab and accumulate across builds | fixed (F-2; the entries were dependency lint) |
| QA7-204 | P3 | TUI reader shows the GUI-only `[Open in Web View]` button; a click does nothing | fixed (F-2) |
| QA7-205 | P3 | Panel header hint clipped by the `[⟳]` button | fixed (F-2) |
| QA7-206 | P3 | Reader buttons: the brackets are not part of the hit area | not reproduced (F-2; QA's column was the gap before `[`) |
| QA7-207 | P3 | The untitled file of a new split group takes the app's cwd as its path | fixed (F-2; engine half → QA7-406) |
| QA7-208 | P3 | Dependency Graph reader page renders `ViewFull Graph` | fixed (F-2) |
| QA7-301 | P3 | The untitled placeholder tab becomes read-only after Open Folder | fixed (F-3) |
| QA7-302 | P3 | Long View submenu is clipped on short windows, no scrolling | fixed (F-3) |
| QA7-303 | P3 | TUI below 100 columns: no `≡`, the menu tree is unreachable by mouse | fixed (F-3, `Menu ▸`) |
| QA7-304 | P3 | `.input` quick picks have no clickable accept | fixed (F-3) |
| QA7-305 | P3 | `[Save]` on the Close Tab dialog saves but leaves the tab open | fixed (F-3, decision) |
| QA7-306 | P3 | The Close-Tab placeholder `untitled.lean` shows the app's cwd as breadcrumbs | fixed (F-3) |
| QA7-307 | P3 | Panel refused at 12 rows with a self-contradicting message | fixed (F-3) |
| QA7-308 | P3 | Scratchpad refuses on a non-Lean tab although the worker runs; TUI split placeholder is `Plain Text` | fixed (F-3, decision: the hint) |
| QA7-309 | P3 | `Lean ▸ Quick Fix…` with the engine off never resolves | fixed (F-3) |
| QA7-310 | P3 | TUI `Open Folder…` prompt starts at the process cwd, not the workspace | not reproduced (F-3) |
| QA7-311 | P3 | Runaway `#eval` still allocates 44 GB inside the 10 s window; the split's other group has no scrollbar | fixed (F-3, RSS growth cap) |
| QA7-401 | P3 | Commands picked from the `≡` menu tree are not recorded in the palette's recently used list | fixed (F) |
| QA7-402 | P3 | Blueprint Summary reader page glues label, value and status spans | fixed (F) |
| QA7-403 | P2 | The GUI draws the U+1D00–1DBF modifier letters as `?` | fixed (F, Courier New fallback) |
| QA7-404 | P3 | The Open Folder… prompt ignores a typed relative path | fixed (F) |
| QA7-405 | P3 | Lean → Markdown → Lean tab switch replaces the supervised worker | fixed (F) |
| QA7-406 | P2 | The split's untitled placeholder is checked as `<cwd>/untitled-1.lean`: `lake setup-file` in the app's cwd | fixed (F, decision: no engine until saved) |
| QA7-407 | P3 | `Lean ▸ Rename Symbol` on a keyword offers to rename the keyword | fixed (F) |
| QA7-501 | P3 | Session restore misses when the folder is reached by another spelling (`/tmp/rok4` vs `/private/tmp/rok4`) | fixed (F-V, realpath key) |
| QA7-502 | P2 | `IDEIL_ENGINE=embedded`: a runaway scratch `#eval` grows the app ≈ 5 GB/s with no cap | fixed (F-V, decision (a): refuse) |
| QA7-503 | P3 | Middle-click on a tab of the unfocused editor group does nothing | not reproduced (F-V: reducer, scripted GUI and a real Quartz middle click all close it) |
| QA7-504 | P3 | (tooling) `mac-menu-check.sh` reports `sidebar: PASS` when both window shots failed | fixed (F-V, SKIP) |
| QA7-505 | P3 | Status bar items move as the file label flips `…/Defs.lean` ↔ `RokickiConstant/Defs.lean` | fixed (F-V, slot per layout) |

### Older rows still open

| ID | Sev | Title | State / why |
|---|---|---|---|
| QA6-102 | P2 | The terminal and the engine hang on `~/Documents` behind a macOS privacy prompt | open, mitigated (F-4's `worker not responding` hint after 10 s). Not retested with a Documents path (rule); QA7-1 and V: no prompt in any run. The ad hoc signature still makes every rebuild ask again |
| QA6-503 | P2 | Rename and Find References are file-local | the minimum fix is in (round 3 F: `in this file` + other-file count); **project-wide, engine-confirmed rename / references still open**; round 4 did not touch it (PASS-3: "deferred by F, not re-run") |
| QA6-514 | P3 | Going back to an unedited tab re-elaborates it from line 1 | deferred (one document per supervised worker, by design). QA7-405 fixed the non-Lean-tab case (Lean → Markdown → Lean keeps the worker); V still saw it between two Lean documents (Defs re-elaborated from L1 after joining the split) |
| QA6-120 | P3 | Ctrl-Cmd-F opens Find instead of full screen | open; **V reproduces it with real keys** (`Find:` opens, `AXFullScreen` stays false). Ctrl and Cmd share one modifier bit in the GUI |
| QA2-09 | P3 | An external-engine panic fills the 3 message rows with the backtrace | open since round 1's QA round 2 |
| QA3-01 | P3 | The Ctrl-E build counter counts warnings and infos (`build 3/3` next to `1 error`) | open (no status in the row) |
| QA3-02 | P3 | The Build panel on a Mathlib project is mostly Lake's module-system warnings | open (no status in the row) |
| QA6-209 | P3 | Infoview `‖` does nothing when clicked with the editor focused | not reproduced (three times in round 3; not re-run in round 4) |
| QA6-512 | P3 | A local variable's context menu has no symbol items (GUI) | not reproduced (round 3 F; not re-run) |
| QA5-10, QA5-14 | P3 | Palette / engine messages per shell; GUI dot pixels and 4-digit gutter | checked after the report (15:10): both **fixed**, the row text was stale. QA5-10: F1b `9f47342` + F1a `962f926` (`isGui := true` in `IdeilGui/Loop.lean`, external F2 refuses before the prompt); QA5-14: F1a `d24d5bf` (atlas) + F1b `9f47342` (gutter). Unit `QA5-10 *` / `QA5-14 *` and the GUI stub rename check pass on `7210719`; BUGS rows rewritten |

That is **5 open rows** (QA6-102 at P2; QA6-120, QA2-09, QA3-01 and QA3-02 at P3), **1
deferred** (QA6-514), **1 partly open** (QA6-503's project-wide part) and **2 not reproduced**
(QA6-209, QA6-512). Two more rows carried stale half-fixed text (QA5-10, QA5-14); both are fixed (checked after the report). The same set was
open after round 3, and round 4 added no open row.

Items V could not run for want of Screen Recording (hand pointers; the web window's content; a real
`mac-menu-check.sh` sidebar step) were done by R once the grant landed: all pass
([`VERIFY.md`](qa/round5/VERIFY.md) §Addendum (R)).

### Known limits (from the decision files)

- Images: JPEG is probed but not decoded in the GUI (Homebrew raylib 6.2 has no JPG support), so a
  `.jpg` tab shows its toolbar and size over an empty area. There is no SVG or PDF preview, no
  panning and no Ctrl-wheel. The TUI zoom changes only the indicator ([C3](decisions/WP4-C3-image.md)).
- Embedded scratchpad: `#eval`, `#eval!`, `run_cmd`, `run_elab`, `run_meta` and `#guard` are
  refused with the app's embedded engine (only `#check` / `#print` / `#reduce` run there). Use the
  default supervised engine. Interpreted code cannot be cancelled, so under supervised the remedy
  is replacing the worker, and the RSS cap overshoots by one 500 ms poll of allocation
  ([F-V](decisions/WP4-FV-fixes.md), [F-3](decisions/WP4-F3-fixes.md), [B6](decisions/WP4-B6-scratchpad.md)).
- Scratchpad: evaluated only in a writable `.lean` tab's context. Its rows have no scrollbar thumb
  ([F-3](decisions/WP4-F3-fixes.md), [M2](decisions/WP4-M2-mouse-targets.md)).
- Web view: GUI only. The terminal and `Blueprint: Open in Web View` fall back to the browser. In
  the web window only Cmd-W and Cmd-Q are routed, and other menu keys stay in the page (Cmd-C: use
  the page's context menu) ([B3](decisions/WP4-B3-web-window.md), [B1](decisions/WP4-B1-blueprint-build.md)).
- Docs lookup: ImportGraph's docs are not hosted (404) and project-local names get `No hosted docs
  for <name> (project-local)`. There is no TUI key, and it does not work with the external engine,
  on a read-only tab or without an identifier ([B4](decisions/WP4-B4-docs-lookup.md)).
- Blueprint on Rokicki: the project's `lean-toolchain` is Lean 4.34.1 (IDEIL is on 4.35.0), so
  `/tmp/rok4` runs on the external engine (round 3's foreign-toolchain rule), with no completion
  or goal-term hover. Run `lake` there only through `~/.elan/bin/lake`: IDEIL's PATH `lake` (4.35.0)
  rebuilt Verso with the wrong toolchain ([F-2](decisions/WP4-F2-fixes.md), [QA2](decisions/WP4-QA2-mode.md)).
- Blueprint commands do nothing with `IDEIL_ENGINE=off`, because the hooks live in the engine
  bridge. This is pre-existing and not filed ([F-2](decisions/WP4-F2-fixes.md) side notes,
  [B1](decisions/WP4-B1-blueprint-build.md)).
- Blueprint reader: the JS-driven Summary and Dependency Graph pages show static text only.
  `texToUnicode` covers the common macros (`\mathcal`, `\operatorname` arguments stay text). There
  is no per-chapter scroll memory ([B2](decisions/WP4-B2-blueprint-reader.md)). The TUI status bar
  drops ` | blueprint` first when full ([B1](decisions/WP4-B1-blueprint-build.md)).
- Supervised worker per document (QA6-514): a switch to another Lean document still starts a new
  worker and re-imports. Only a return to the engine's own document keeps it
  ([F](decisions/WP4-F-fixes.md)).
- Untitled tabs have no diagnostics, goals or navigation until Save As names them
  ([F](decisions/WP4-F-fixes.md)).
- Split: the split layout is not restored by the session. The Comparator audit may say "could not
  open" when its pair sits in different groups (join first). Git hunks and diagnostics of the other
  group are as of when it lost the focus ([C4](decisions/WP4-C4-split.md)).
- Cmd-\ is taken by 1Password 7's global fill hotkey on this Mac, and its overlay then eats the next
  keys until Esc. Use Ctrl-\ or `View ▸ Split Editor Right` ([F-1](decisions/WP4-F1-fixes.md)).
- Session: a session saved before F-V under a non-canonical spelling (e.g. `/tmp/rok4`) is not found
  any more (no migration). Tabs outside the root and preview tabs are not saved
  ([F-V](decisions/WP4-FV-fixes.md), [W2](decisions/WP4-W2-session.md)).
- Tree Delete cannot be undone (no Trash). The workspace folder itself cannot be renamed or deleted
  from the Explorer ([M2](decisions/WP4-M2-mouse-targets.md)).
- Languages: bracket matching and the word-at-cursor / context-menu lookups in non-Lean files still
  use the Lean lexer, so brackets inside TOML / JSON strings may match
  ([C1](decisions/WP4-C1-languages.md)).
- Markdown preview: no scroll sync, no inline images, no syntax colours for non-Lean fences, no HTML
  beyond `<br>` / `<img alt>`, no nested quotes. A theme change waits for the next render
  ([C2](decisions/WP4-C2-markdown.md)).
- Theme page: the mini infoview's message row is mapped but never on screen. In a very small window
  the picker's flags row can be cut ([W5](decisions/WP4-W5-theme-mouse.md)).
- Quick pick: a wheel outside an open pick is swallowed, and a right press in non-palette picks does
  nothing ([P1](decisions/WP4-P1-pick-mouse.md)).
- Outline: no keyboard focus stop, only the wheel, a click and Ctrl-T
  ([M2](decisions/WP4-M2-mouse-targets.md)).
- Chrome file label: at some widths a long path is now always shortened (`…/Defs.lean` at 120
  columns). The kernel / check label lengths can still move the slot
  ([F-V](decisions/WP4-FV-fixes.md)).
- Apple Events other than open-documents (print) still take AppKit's default path. The empty
  sidebar's `[Open Folder…]` row has no hand pointer ([F-1](decisions/WP4-F1-fixes.md)).
- GUI link: when a future CLT drops the 26.x SDK, the `arm64e.x1` TAPI error comes back. The fix
  then is Apple's `ld` or a Lean toolchain with a newer lld ([mac-sdk-tapi](decisions/mac-sdk-tapi.md)).
- Timing: `50k first frame` is ~120 ms on the M2 Ultra (threshold 150). The < 100 ms budget is an
  M4 Pro figure ([mac-m2-ultra-timing](decisions/mac-m2-ultra-timing.md)).
- Tooling: gui-drive's watchdog `( sleep $GUI_DRIVE_TIMEOUT; kill … ) &` keeps the captured pipe open
  after the app exits, so each `gui-smoke.sh` script, or any `$(bash scripts/gui-drive.sh …)`
  capture, waits about 60 s. It is still unfixed in `scripts/gui-drive.sh` (line 52). Redirecting
  to a file, `exec sleep` or killing the sleep's pid avoids it ([QA3](decisions/WP4-QA3-mode.md)).
- QA environment: without Screen Recording `mac-menu-check.sh`'s sidebar step SKIPs (F-V) and only
  in-app shots are possible; without Automation / Accessibility only scripted-GUI QA is possible
  ([QA2](decisions/WP4-QA2-mode.md), [Q](decisions/WP4-Q-mode.md), [F-V](decisions/WP4-FV-fixes.md)).
  All three are granted to VS Code on this Mac since 2026-11-09 ≈ 13:40, and R's regression and
  addendum used them.
- `~/.config/ideil/scratch` (4 commands, 2026-11-09 10:26) was written by a Q harness session and is
  left for the user to delete ([Q](decisions/WP4-Q-mode.md)).

## (i) How to run and verify

```sh
cd ~/Github/IDEIL && source scripts/env.sh       # in every shell (elan + the real toolchain bin first)
bash scripts/qa.sh                  # build, unit, gui stub, gui-test-home, purity, engine-unit, abbrev-sync, full pty
bash scripts/qa.sh --quick          # same without tests/pty/test_stress.py
lake build --wfail ideil-test ideil-gui-test ideil-engine-test   # qa.sh does this; run it before reporting a package
bash tests/engine/run.sh            # embedded, supervised, external per fixture incl. the scratchpad fixture
bash scripts/purity-check.sh
for b in ideil-test ideil-gui-test ideil-engine-test; do bash scripts/home-leak-check.sh ./.lake/build/bin/$b; done
bash scripts/gui-smoke.sh           # qa_smoke + every tests/gui/*_mouse.txt (lint: no key/type steps) + input_picks
bash scripts/gui-regress.sh         # pixel checks + tests/gui/idle_cpu.sh + the glyph script (F, QA7-403)
bash scripts/mac-smoke.sh           # environment … bundle --test … mathlib-check when /tmp/ideil-preflight-mathlib exists
IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash scripts/mathlib-check.sh --reuse-preflight
git checkout docs/qa/deps/shots     # mathlib-check rewrites the timing shots; restore unless you keep them
bash scripts/mac-menu-check.sh      # real menu bar (Automation + Accessibility; sidebar step needs Screen Recording)
bash scripts/bundle-app.sh --test --dmg --install   # dist/IDEIL.app, dist/IDEIL-0.0.1-arm64.dmg, /Applications/IDEIL.app
./.lake/build/bin/ideil             # terminal: Welcome tab, `≡` menu at ≥ 100 columns
open -a IDEIL /tmp/rok4             # the app on a folder (session restore, tree, git marks)
```

**The Rokicki copy.** GUI and blueprint runs use `/tmp/rok4`, a full `cp -a` of the Rokicki project (never a
symlink into `~/Documents`, never the user's own checkout `/Users/eric/Github/Rokicki-s-Constant`). Its
`lean-toolchain` is 4.34.1, so IDEIL uses the external engine there (`external ✓ [v4.34.1]`), and Lake must be run
in it only as `~/.elan/bin/lake` (the 4.34.1 proxy; `scripts/env.sh` puts the 4.35.0 toolchain first on `PATH`).
The blueprint site is built (`_out/site/html-multi`); a rebuild is 10–41 s, a first build ≈ 16 min. Supervised
engine runs (scratchpad, soak, mathlib-check) use `/tmp/ideil-preflight-mathlib` (4.35.0, made by
`scripts/preflight.sh`).

**Agents and QA launches.** Never use the user's `~/.config/ideil/`: launch with
`open -n --env IDEIL_CONFIG=/tmp/x/config --env IDEIL_RECENT=off --env IDEIL_THEME=off --env IDEIL_SESSION=off
--env IDEIL_SCRATCH_HISTORY=off -a dist/IDEIL.app …` (in zsh quote the whole assignment: Q's unquoted `$E` once
dropped the `=off` and wrote `~/.config/ideil/scratch`), pin `IDEIL_PID`, and never type into or kill a process you
did not start. Real input: `scripts/mac-drive.sh` (`activate`, `clickcell`, `drag`, `wheel`, `key`, `menu`, `shot`,
`webwindow`, `webshot`; [`QA-GUI.md`](QA-GUI.md)); scripted GUI: `IDEIL_GUI_SCRIPT` through `scripts/gui-drive.sh`.

## (j) Verified by hand (real input), and scripted

Round 4 ran on two machines and under three permission states, which decides what "by hand" means for each pass:

| Pass | Machine / permissions | Input | Pictures | File |
|---|---|---|---|---|
| package agents P1 … B3 | M4 Pro, all three grants | own real-input checks via `mac-drive.sh` (bar menu, palette row, Open panel, wheel, theme sample click, web window) | `screencapture -l` | `docs/status/WP4-*.md` |
| QA-1 | M4 Pro, all grants | real input, `/Applications/IDEIL.app` | real window captures | [PASS-1](qa/round5/PASS-1.md) |
| package agents B1 … M3 | M2 Ultra, **no Automation / Accessibility / Screen Recording** | scripted only; real TUI input through the pty harness | in-app shots | status files |
| QA-2, QA-3, Q | M2 Ultra, none at the start (Automation + Accessibility from 10:20 / 10:40) | **scripted-GUI mode**: `IDEIL_GUI_SCRIPT` with `menu` / `mouse` steps, the real WKWebView, the real TUI through the pty harness ([WP4-QA2-mode](decisions/WP4-QA2-mode.md), [QA3](decisions/WP4-QA3-mode.md), [Q](decisions/WP4-Q-mode.md)) | in-app shots (main window only) | PASS-2, PASS-3, FINDINGS |
| V | M2 Ultra, Automation + Accessibility, no Screen Recording | **real input** (Quartz clicks / drags / wheel / middle button, System Events keys and menus, AX buttons) | in-app shot clock every 1.5 s; native panels, web window and menus by AX, traces, `ps` | [VERIFY](qa/round5/VERIFY.md) |
| R addendum | M2 Ultra, all three grants (Screen Recording after the user's VS Code relaunch at ≈ 13:40) | real input | `screencapture` (window, web window, cursor) | VERIFY §Addendum (R) |

What was checked with real input on the final tree (V, F-V, R): `open -a` into a running instance (QA7-101), the
native Open panel and keyboard focus after it (QA7-102/103), Ctrl-\ split (Cmd-\ belongs to 1Password 7, QA7-104),
`mac-menu-check` with the full bar (`Apple, IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window`),
the web window's `◀ ▶ ⟳ Lean` buttons (Lean → `Defs.lean`), Cmd-W / red button / Cmd-Q with the web window,
`webFrame` reuse, WebKit processes exiting, tab drag across groups, split border / scrollbar / tab drags, horizontal
wheel and Shift-wheel, the status items and the git hunk menu → Revert hunk, completion click (supervised),
infoview pin / pause, the Build `[Cancel]` click, Open Documentation's `Std` anchor; and in R's addendum the hand
pointer and the web window's typeset content (below and VERIFY).

What only the scripted mode checked: the Welcome tab and path prompt flows in both shells, session restore and the
corrupt-session move-aside, the palette MRU, the theme page wheel / nudges / sample clicks, Markdown and image
tabs, the reader tab's every chapter, the Work Queue / Sorry Tracker, the scratchpad incl. the soak, every dialog
button, the `≡` tree and every context menu, scrollbars at 40×12 and 300×80, tree New / Rename / Delete; each of
these drives the same `AppMsg` path a real event does (`IdeilGui/Script.lean`), and 21 `*_mouse.txt` scripts hold
them in `gui-smoke.sh`.

Not done in round 4: PLAN-4 Verification item 2 as one uninterrupted Finder-launched walk of
`/Applications/IDEIL.app` by a person (its pieces ran in QA-1, Q and V); item 3 in Terminal.app by a person (the
harness ran it); QA6-102 (the Documents privacy prompt is never retested by rule).

## (k) Next steps, ranked

1. **Per-tab elaboration state (QA6-514).** Switching to a *different* Lean document still starts a new
   supervised worker and re-elaborates from line 1 (F fixed only the same-document return, QA7-405); on Mathlib
   that is ~1–5 GB and seconds per switch. A worker or snapshot per tab under the watchdog's budget.
2. **Single-instance app.** F-1 made `open -a` deliver files and folders to the running copy, but `open -n`, a
   second Dock launch or a Finder double-click on the bundle can still start a second process with its own session
   writer; one instance per user (or per root) with a hand-off.
3. **Project-wide rename and references (QA6-503).** Engine-confirmed hits across files, one undo group per
   file; today rename is file-local with a count of other files (F of round 3), and Rename now refuses keywords
   (QA7-407).
4. **Regex Find / Replace** (in the file and in files): `Aa` match case is in (M1), regex is not.
5. **Unknown-identifier auto-import**: a code action `import Mathlib.X` from the docs index / `#find` when the
   engine reports `unknown identifier`.
6. **Mathlib-sized sorry scan.** Timed only on rok4 (221 files, < 3 s); a Mathlib project's tree (thousands of
   files) needs a measurement and maybe an incremental scan. Also compare `sorry'` / `sorry_proof` forms with the
   word-boundary grep the tracker matches today.
7. **gui-smoke watchdog sleep.** Each script's `$(…)` capture waits for the orphaned watchdog `sleep` (~60 s per
   script, 21+ scripts ≈ 26 min); kill the sleep on exit in `gui-drive.sh`.
8. **Status bar width.** The `kernel: …` / `check: …` labels are long; with a long engine label (external
   `[v4.34.1]`, the permission hint) they drop off first. F-V fixed the file label's width (QA7-505); the
   kernel/check pair needs the same treatment or a shorter form.
9. **Scrolling-menu polish.** F-3's `▲/▼ N more` rows on long context menus work but scroll one row per press;
   wheel paging and a taller first page on short windows.
10. **Housekeeping for the user.** Remove `~/.config/ideil/scratch` (written by a Q session with a dropped
    `=off`, 10:26); the user's `config` and `recent` are untouched. Cmd-\ is 1Password 7's global hotkey on this
    Mac, so Split Editor Right is Ctrl-\ or the View menu here (rebind 1Password or IDEIL).
11. **QA6-120** (Ctrl-Cmd-F): needs a separate Ctrl key bit through `c/ideil_gui.c`; V reproduced it again.
