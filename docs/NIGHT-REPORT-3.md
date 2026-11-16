# IDEIL night report, round 3 (2026-10-26)

Written by package R at the end of round 3. The contract is [`docs/PLAN-3.md`](PLAN-3.md); the
designs are [`docs/plan3/`](plan3/) (`ui.md`, `engine.md`, `terminal.md`); the timeline is
[`docs/NIGHT-LOG-3.md`](NIGHT-LOG-3.md); every deviation has a file in
[`docs/decisions/`](decisions/) (`WP3-*.md`, 29 files); the six QA passes are
[`docs/qa/round4/`](qa/round4/) (`PASS-A`, `PASS-1`..`PASS-4`, `FINDINGS.md` for the final round Q) and
the bug table is [`docs/qa/BUGS.md`](qa/BUGS.md). Round 2's report is
[`docs/NIGHT-REPORT-2.md`](NIGHT-REPORT-2.md), round 1's [`docs/NIGHT-REPORT.md`](NIGHT-REPORT.md).

Machine: Apple M4 Pro, 24 GB, macOS 26.5 (Darwin 25.5), Lean 4.35.0, raylib 6.2 (static). Round 3
ran from `610d802` (round 2 complete) through Phase 0 (21:27 EDT, 2026-10-25) to F's merge `4584f34`
(18:25 EDT, 2026-10-26); the final regression ran on `b80fc55` (R's test tweak on top of
`3d8eca8`), 18:10-18:55 EDT.

## (a) Verdict

**Round 3 is done: every PLAN-3 package is merged (19 feature packages, QA-0 tooling, six QA
passes and six fix passes), and the final regression is green in every suite.** `qa.sh` passes
in full (unit 1071, GUI stub 380, engine-unit 257, pty 173, purity, abbreviations, and the new
HOME-leak stage), the three-engine suite passes 253 checks with embedded == supervised on every
fixture, the kernel suite 11, `gui-smoke`, `gui-regress` (idle CPU 0 %), `mac-smoke`,
`mathlib-check` (both engines), the bundle with the dmg, and `mac-menu-check` against the
installed app all pass. The IDE now looks and behaves like VS Code with the Lean extension in
both shells: a command bar, breadcrumbs, tab `×`, status items, indent guides, an OUTLINE
section, pane borders you can drag, context menus everywhere, a native macOS menu bar, colour
themes (Dark+, Light+, a 16-colour dark, your own) with a live theme editor, an integrated
terminal (a real pty and a Lean VT emulator), declaration marks in the gutter (`✓ ✓✓ ? ! ✗ ⟳`),
a progress bar and error lens, coloured goals with hover inside the infoview, clickable
infoview sections, code actions with a lightbulb, Find/Replace in Files, git marks and commit,
a side-by-side diff view and a Comparator audit of Challenge vs Solution. The engine runs by
default in a supervised worker process (`ideil-engine --serve`): the editor stays at ~49-75 MB
however many headers you re-import (embedded grows 0.4 GB per import), a watchdog respawns a
worker that grows or spins, and the kernel check runs through it. QA found 102 QA6 rows
(10 P1, all fixed; R filed 2 more); 97 are fixed, 2 were not reproduced. Open: no P0 or P1. **6 rows are open**
(QA6-102 the macOS Documents privacy prompt, P2, mitigated by a hint; QA6-120, QA6-514 per-tab
elaboration, QA2-09, QA3-01, QA3-02, all P3; QA6-518, a test-fixture nit found here, was closed by the orchestrator right after R) plus
QA6-503's project-wide part (rename and references are file-local). The honest gaps: no QA pass
ran after F, so F's 16 fixes are checked only by their own tests and a few real-window shots; the
GUI on the Rokicki project was not run on the final build before the end-of-round check V: V then ran
PLAN-3 Verification items 2 and 3 by hand with real input on the final build (installed app identical to `dist`,
Rokicki full copy in `/tmp/rok3`, no privacy prompt): 25 of 26 GUI checks and 6 of 7 TUI checks pass; the
failures are Alt-Enter on a bare `sorry` (no `exact?` action, QA6-522) and Shift-F10 in Terminal.app (QA6-519),
and V filed QA6-519..523 (2 × P2, 3 × P3), see [VERIFY](qa/round4/VERIFY.md). **The fix pass F-V fixed all five**
([WP3-FV-fixes](decisions/WP3-FV-fixes.md)) and re-ran both items with real input on its build: Shift-F10 in
Terminal.app opens the context menu, and Alt-Enter on a bare `sorry` offers `Try exact? here`, whose `Try this: exact
Nat.add_comm a b` is inserted with no worker respawn, so **items 2 and 3 now hold in full** (VERIFY addendum F-V). Final acceptance on the merged tree `0101f9b` (orchestrator, 20:13-20:31): build OK, unit 1071, GUI stub 409, HOME-leak clean for both test binaries, engine-unit 269, purity PASS, pty 174 OK, engine 278, gui-smoke PASS, gui-regress PASS (idle 0 %), `bundle-app --dmg --install` OK (dmg 109 MB; `/Applications/IDEIL.app` byte-identical to `dist`), mac-menu-check PASS, MAC SMOKE PASS. Open
rows are back to the 6 above; and the user has checked by hand only U1's look this round (section j).

Final regression (R, on `b80fc55`, logs in `/tmp/r3/` and `.lake/qa/`; tails verbatim):

| # | Command | Tail |
|---|---|---|
| 1 | `bash scripts/qa.sh` | `QA PASS (full, 370s): build=ok unit-build=ok unit=ok gui-test-build=ok gui-test=ok gui-test-home=ok purity=ok engine-unit-build=ok engine-unit=ok abbrev-sync=ok pty=ok` (`unit: 1071 passed, 0 failed`; `gui stub: 380 passed, 0 failed`; `nothing written under HOME by ./.lake/build/bin/ideil-gui-test (exit 0)`; `purity-check: PASS`; `engine-unit: 257 passed, 0 failed`; `abbrev-sync: Ideil/Edit/AbbrevTable.lean up to date (1865 entries)`; `Ran 173 tests in 360.664s` / `OK`) |
| 2 | `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash tests/engine/run.sh` | `engine tests: 253 passed, 0 failed` (embedded, supervised, external per fixture; every `[embedded vs supervised]` check passes). Header cycles on `Lakeproj/B.lean`: supervised `parentRss=49` in all 6 cycles, a new worker each cycle (pids 62254 … 62394, `workerRss` 383-384 MB); embedded `parentRss` 789 → 1195 → 1601 → 2007 → 2412 → 2818 MB. The run also prints `sed: …/docdecl.diags.expected: No such file or directory` three times (QA6-518) |
| 2b | `bash tests/kernel/run.sh` | `kernel tests: 11 passed, 0 failed` |
| 3 | `lake exe ideil-gui-test` | `gui stub: 380 passed, 0 failed` |
| 3 | `bash scripts/gui-smoke.sh` | `gui-smoke: PASS (exit 0; window shots /tmp/ideil-gui-smoke/qa_smoke_palette.png /tmp/ideil-gui-smoke/qa_smoke.png )` |
| 3 | `bash scripts/gui-regress.sh` | `infoview_click: goal-row ink 5319 before the click, 0 after` / `idle-cpu: ideil-gui used 70 ms of CPU in 10 s idle (0 %)` / `idle-cpu: PASS` / `gui-regress: PASS` |
| 4 | `bash scripts/purity-check.sh` | `purity-check: PASS` (ledger below) |
| 5 | `bash scripts/mac-smoke.sh` | `MAC SMOKE PASS` (environment, `lake build --wfail`, TUI 3 s `engine idle (✓)`, native `20/20 functions match`, rt-test `IDENTICAL`, gui-smoke, bundle-app --test incl. `worker: PASS`, bundle ships `ideil-engine`, mathlib-check) |
| 5 | `bash scripts/mathlib-check.sh --reuse-preflight` | `embedded: PASS   external: PASS` / `MATHLIB CHECK PASS` (TUI open-to-idle: embedded Basic 2.1 s 888 MB, Heavy 2.8 s 2183 MB; external Basic 1.5 s 1232 MB, Heavy 2.1 s 2523 MB; goals=yes everywhere) |
| 6 | `bash scripts/bundle-app.sh --dmg --install` | `== hdiutil …/dist/IDEIL-0.0.1-arm64.dmg` (109 MB, 113,916,757 bytes) / `== installed /Applications/IDEIL.app` / `bundle-app: OK /Users/eric/documents/github/ideil/dist/IDEIL.app` (354 MB) |
| 6 | `bash scripts/mac-menu-check.sh` (installed app) | `menus: PASS (Apple, IDEIL, File, Edit, View, Go, Window)`, `frontmost: PASS`, `sidebar: PASS`, `save: PASS (File > Save wrote the typed Z (try 1))`, `quit: PASS` / `mac-menu-check: PASS` |
| 7 | language bar (bytes over tracked `.lean .c .h .m`, Linguist rules from `.gitattributes`: no `docs/ vendor/ tests/ scripts/ native-test/ rt-test/`; no `github-linguist` or `cloc` installed) | **Lean 96.6 %, C 2.8 %, Objective-C 0.6 %** (target ≥ 90 %; round 2: 95.7 %). Over every tracked source file including the tooling: Lean 84.3 %, Shell 5.2 %, Python 4.9 %, JavaScript 2.6 %, C 2.5 %, Objective-C 0.5 % |
| 8 | `./.lake/build/bin/ideil-engine --engine supervised --header-cycles 6 tests/fixtures/ok.lean` | `cycle 1..6: parentRss=49 workerPid=74454 workerRss=389` (one worker: `ok.lean` has no import to re-run, so the worker is kept) |
| 9 | `bash scripts/home-leak-check.sh` × 3 (after QA6-517) | `nothing written under HOME by ./.lake/build/bin/ideil-test (exit 0)`, `nothing written under HOME by ./.lake/build/bin/ideil-gui-test (exit 0)`, `nothing written under HOME by ./.lake/build/bin/ideil-engine-test (exit 0)` |

Nothing failed. Two small things were found and filed: **QA6-517** (P3, fixed in `b80fc55`): the
pty unit check for `Pty.busy` spawned `/bin/sh -i`, which wrote `~/.bash_history`; `withPty` now
passes `HISTFILE=` (empty). **QA6-518** (P3, fixed after R in df85acd: an empty expected file, identical to the embedded engine's output): `tests/engine/fixtures/docdecl.diags.expected`
was never committed with F's `docdecl.lean` fixture; the three `docdecl.diags` checks compare
against nothing and pass only because the file has no diagnostics (fix: `tests/engine/run.sh
--update` or an empty file).

Purity ledger (`scripts/purity-check.sh`; every file under `c/` is listed in
[`docs/PURITY.md`](PURITY.md), all under 100 lines; R refreshed four stale counts in the ledger:
`ideil_gui_font.c` 91 → 95, `ideil_gui_glyphs.c` 57 → 77, `ideil_gui.c` 91 → 92, `ideil_gui.h`
36 → 37):

| File | Lines | File | Lines |
|---|---|---|---|
| `c/ideil_term.c` | 99 | `c/ideil_gui_font.c` | 95 |
| `c/ideil_sys.c` | 99 | `c/ideil_gui.c` | 92 |
| `c/ideil_gui_cocoa.m` | 98 | `c/ideil_pty.c` | 78 |
| `c/ideil_gui_menu.m` | 98 | `c/ideil_gui_glyphs.c` | 77 |
| `c/ideil_gui_win.c` | 76 | `c/ideil_mem.h` | 72 |
| `c/ideil_gui_main.c` | 70 | `c/ideil_gui_input.c` | 61 |
| `c/ideil_rt_glue.c` | 58 | `c/ideil_gui_keys.c` | 51 |
| `c/ideil_gui.h` | 37 | `c/ideil_gui_idle.m` | 30 |

16 files, 1,191 lines (C 965, Objective-C 226); round 2 had 11 files.

## (b) Features delivered in round 3

Every PLAN-3 package, in both shells unless a column says otherwise. "Test evidence" names the main
automated checks: a pty scenario (`tests/scenarios/NN_*.txt`), a unit check (`LeanTests/Unit.lean`,
quoted, run by `ideil-test`), a GUI stub check (`LeanTests/Gui.lean`, `GuiFeatures.lean`,
`U3Menus.lean`, `U9Bounds.lean`, `F*Fixes.lean`, quoted, run by `ideil-gui-test`), an engine unit
check (`LeanTests/Engine.lean`, run by `ideil-engine-test`), an engine fixture
(`tests/engine/run.sh`, `tests/engine/fixtures/<b>.<mode>…expected`, embedded == supervised), a pty
Python test (`tests/pty/test_*.py`), or a GUI script (`tests/gui/*.txt` through
`scripts/gui-drive.sh`; the ones run by `scripts/gui-regress.sh` / `gui-smoke.sh` are marked).
GUI keys: Cmd acts as Ctrl except for keys macOS owns (Cmd-H is Hide, Ctrl-Space stays Ctrl).

### Look and chrome

| Feature | Where (files) | TUI (how to use) | GUI (how to use) | Package | Test evidence |
|---|---|---|---|---|---|
| Pane borders as lines, lifted rounded active tab with accent underline | `Ideil/Term/Screen.lean` (`Deco`), `c/ideil_gui_win.c` (store + replay after the blit), `Ideil/UI/View.lean` (`decorations`), `Ideil/UI/Theme.lean` (`Theme.gui`) | always on: `│` borders, `┴` where the panel meets the sidebar | always on: 1 pt lines, `#474747` borders, rounded top corners on the active tab, `#3794FF` underline | U1 | `50_box_borders`; gui "deco: the active tab is a box with rounded top corners (U1)", "deco: an identical frame sends no decorations (U1)"; gui-smoke `qa_smoke.txt` |
| Draggable sidebar / infoview / panel borders, drag highlight, double-click reset | `Ideil/UI/Layout.lean` (wide hits), `Ideil/UI/RunBounds.lean`, `IdeilGui/Loop.lean` (`shapeAt`), `c/ideil_gui_input.c` | mouse drag on the `│` column (or the panel header); double click resets (sidebar 28, infoview 40) | same, a cell either side of the line; `resize-ew` / `resize-ns` pointer; thick accent line while dragging | U9 | `64_boundaries`; gui "U9 drag: sidebar border 28 -> 34", "U9 double click: sidebar 28, infoview 40, panel auto", "U9 deco: the dragged border is a thick accent line" |
| Layout persistence (widths, panel rows, pane visibility) | `Ideil/UI/Config.lean`, `Ideil/Project/Config.lean` | automatic, `~/.config/ideil/config` (`IDEIL_CONFIG=path\|off`), saved 2 s after a change and on quit | same | U9 | gui "U9 config: round trip", "U9 config: debounce emits one save", "U9 config: a quit saves at once" |
| Command bar (`◀ ▶`, `file — workspace` box hosting quick open, `▯ ▭ ▯` toggles) | `Ideil/UI/Layout.lean`, `Ideil/UI/View.lean` (`drawCommandBar`), `Ideil/UI/QuickPick.lean` (`drawAnchored`) | `IDEIL_CHROME=on` at 100+ columns, or `IDEIL_COMMAND_BAR=on`; click the parts | on by default; click the centre box for quick open, the glyphs toggle sidebar / panel / infoview | U9 | `64_boundaries`; gui "U9 bar: the quick pick's > query on row 0, cursor in the bar", "U9 bar: ◀ ▶ on the left, file — workspace in the centre" |
| Rounded popups (hover, completion, quick pick, context menu) | `Ideil/UI/View.lean`, `Ideil/UI/QuickPick.lean` (`Deco.box` radius, `boxFill`) | n/a (ASCII boxes) | automatic | U9 | gui "U9 deco: rounded top box around the active tab, rounded bar box" |
| VS Code chrome: breadcrumbs (`dir › file › symbol`, clickable), tab `×`, status items with drop order, indent guides, OUTLINE section, panel `⤢ ×` | `Ideil/UI/Chrome.lean`, `Ideil/UI/RunChrome.lean`, `Ideil/UI/Layout.lean` (`ChromePrefs`), `Ideil/UI/View.lean` | `IDEIL_CHROME=on` (off by default) | on by default (`IDEIL_CHROME=off` hides it) | U8 | `73_chrome_tui`; unit "U8 geometry: chrome off (and every part but breadcrumbs) is today's layout", "U8 hit: the breadcrumbs row"; gui "U8: breadcrumbs row in the GUI frame", "U8: tab labels end in ×", "U8: ⤢ × in the panel header"; `tests/gui/chrome.txt` (by hand) |
| Infoview title buttons `⌖ ‖`, `n goals`, `[ Restart File ]` | `Ideil/UI/Infoview.lean`, `Ideil/UI/RunChrome.lean` | with `IDEIL_CHROME=on`: click, or Enter on `[ Restart File ]` | click | U8 | unit `ChromeT` infoview pin / pause / restart checks; gui "U8: ⌖ ‖ in the infoview title" |
| Declaration marks in the gutter's leading cell: `✓` / `✓✓` (kernel verified) / `?` sorry / `!` warning / `✗` kernel failed / `⟳` pending | `Ideil/UI/Chrome.lean` (`declAt`), `Ideil/UI/DeclStatus.lean`, `Ideil/UI/View.lean` | always on (not gated by chrome) | always on | U8 (data E1a/E1b) | `74_decl_marks`; gui "U8: ✓ on the proved declaration's first line", "U8: the stub draws the ✓ mark" |
| Data-driven theme: 74 slots, presets Dark+ / Dark+ GUI / Dark 16-Colour / Light+, `theme.conf` text format, live switch | `Ideil/UI/ThemeSlot.lean`, `Ideil/UI/ThemeSpec.lean`, `Ideil/UI/RunTheme.lean`, `Ideil/Project/ThemeFile.lean` | palette "Preferences: Color Theme…", "Preferences: Light Theme", "Preferences: Save Theme"; `IDEIL_THEME=light\|dark\|off\|path`; file `~/.config/ideil/theme.conf` | same | U10a | `62_theme_light`; unit "theme slot count", "theme slot keys unique" (`ThemeTests`, 42 checks); gui "theme: GUI frame identical to Theme.gui's (U10a)", "theme: light in the GUI, full repaint (U10a)" |
| Theme editor tab + colour picker (hue strip, 16 × 8 S/L grid, RGB / hex fields, flags), live sample file, mini infoview, status strip; `[Save]` `[Reset]` `[Light+]` | `Ideil/UI/ThemeEditor.lean`, `Ideil/UI/ColorPicker.lean`, `tests/fixtures/theme_sample.lean` | palette "Preferences: Color Theme Editor"; Enter (fg) / `b` (bg) opens the picker, Esc restores, Enter keeps, Ctrl-S saves; mouse press | View > Color Theme Editor; same keys, plus drag in the picker, pointing hand | U10b | `72_theme_editor`; unit "U10b: every slot listed", "U10b: page shows slots and sample" (`ThemeEdT`); gui "theme editor: a press on a hue cell sets the colour (U10b)", "theme editor: rounded deco box around the picker (U10b)"; `tests/gui/f4_theme.txt` (by hand) |
| Infoview mouse: click toggles `▾ Tactic state` / `▾ case …` / `Messages` / `All messages`, message rows jump to the diagnostic, Left/Right fold, wheel keeps `sel` | `Ideil/UI/RunInfoview.lean`, `Ideil/UI/Infoview.lean`, `IdeilGui/Loop.lean` (`shapeAt`) | SGR mouse press on the row; F6 into the pane, Left / Right / Enter | click; pointing hand over toggle and message rows | U11 | `60_infoview_mouse`; unit "U11 press on Tactic state collapses", "U11 press on a hypothesis only selects"; gui "pointer: pointing-hand over the Tactic state row (U11)"; gui-regress `infoview_click.txt` (pixel check) |
| Right-click context menus in every region (text / gutter, tree, tab, panel, infoview, terminal); "Close Other Tabs", "File: Copy Path" | `Ideil/UI/ContextMenu.lean`, `Ideil/UI/RunMenu.lean`, `Ideil/UI/View.lean` | right press (SGR mouse) or Shift-F10 / palette "Show Context Menu"; Up/Down, Enter, Esc | right-click or Shift-F10; rounded box, pointing hand, motion selects | U2 | `51_context_menu`; unit "U2 text items: selection, identifier, writable", "U2 text items: read-only with a selection and an identifier"; gui "context menu: right press opens it (U2)", "context menu: a rounded deco box around it (U2)" |
| Native macOS menu bar (IDEIL / File / Edit / View / Go / Window), activation, single `IDEIL` binary, Cmd-H = Hide | `IdeilGui/Menu.lean`, `c/ideil_gui_menu.m`, `c/ideil_gui_cocoa.m` (U3b: launcher folded in), `scripts/mac-menu-check.sh` | n/a | the menu bar switches to IDEIL when frontmost; every menu item runs the same `Command` as its key; Replace moved to Cmd-Alt-F | U3 / U3b | `LeanTests/MacMenuBar.lean`: "menus: App, File, Edit, View, Go, Window", "a menu command closes the open palette, then runs", "pollMenu: Toggle Sidebar from the menu (unknown ids ignored)"; `scripts/mac-menu-check.sh` (menus, frontmost, sidebar, save, quit) |
| GUI QA tooling: full-window shots, scripted driver, real-input driver | `IdeilGui/Script.lean` (replaces `Demo.lean`), `c/ideil_gui.c` / `c/ideil_gui_win.c` (`LoadImageFromScreen`), `scripts/gui-drive.sh`, `scripts/mac-drive.sh` + `scripts/mac-drive.js`, `scripts/mac-window-shot.sh`, `docs/QA-GUI.md` | n/a | `IDEIL_GUI_SHOT=<png>` (whole window incl. decorations and cursor), `IDEIL_GUI_SCRIPT=<file>` (`wait`, `key`, `type`, `mouse …`, `shot`, `quit`); `mac-drive.sh click / rightclick / drag / key / menu / shot` for real Quartz input | QA-0 | gui "script: key/type/mouse/move events in one frame (QA-0)", "script: quit presses the close button once (QA-0)"; gui-smoke runs `tests/gui/qa_smoke.txt` |

### Terminal

| Feature | Where (files) | TUI (how to use) | GUI (how to use) | Package | Test evidence |
|---|---|---|---|---|---|
| Pty + poll shim, key encoder, Cmd modifier bit, TUI input via `poll` (Insert, Ctrl-\\, Ctrl-^ decoded) | `c/ideil_pty.c` (76 lines), `Ideil/Rt/Pty.lean`, `Ideil/Term/Encode.lean`, `Ideil/Term/Input.lean`, `IdeilGui/Keys.lean`, `Ideil/UI/App.lean` (`readInput`) | plumbing for the terminal panel; harness keys `<Ins>`, `<A-Grave>` | GUI bit 27 → `Mods.cmd` | T1 | unit "encode chars", "encode ctrl keys" (`EncodeT`, 14), "pty echo hi", "pty stty size 25 80" (`PtyT`, 8); gui "keys: Cmd bit" |
| VT emulator (UTF-8 across chunks, SGR 256 / truecolour / colon forms, regions, alt screens 47/1047/1049, bracketed paste, DSR/DA replies, OSC title, scrollback 2000) | `Ideil/Term/Vt.lean`, `scripts/gen-vt-fixtures.py`, `tests/fixtures/vt/*` | used by the terminal panel | same | T2 | unit `VtT`: 15 fixtures (pyte oracle + hand) × chunk sizes 1/7/64/4096/whole, "vt SGR colon forms", "vt 1 MB < 500 ms" (63-73 ms measured) |
| Integrated terminal panel: login shell in the workspace root, Cmd pass-through, Shift-Tab, wheel scrollback `[-N]`, resize sync, `[process exited N]` + Enter restarts, "Terminal: Kill Shell", shell closed on quit | `Ideil/UI/Terminal.lean`, `Ideil/UI/RunTerminal.lean`, `Ideil/UI/App.lean` (shell side, `drainTerminal`), `Ideil/UI/Panel.lean` | Alt-` toggles and focuses; F6 / Shift-F6 leave; palette "View: Toggle Terminal", "Terminal: Kill Shell"; `IDEIL_SHELL`, `IDEIL_SHELL_ARGS` | Ctrl-` (or Alt-`); right-click on the panel for Kill Shell; Cmd chords stay with the app | T3 | `61_terminal_echo`, `62_terminal_resize_scroll`, `63_terminal_focus_keys`; unit "T3: toggle shows the terminal tab, focused", "T3: toggle spawns 80x7" (`TermT`, 43); gui "terminal: Ctrl-` spawns, output drawn in the panel body (T3)", "terminal: the cursor after the prompt (T3)" |

### Engine

| Feature | Where (files) | TUI (how to use) | GUI (how to use) | Package | Test evidence |
|---|---|---|---|---|---|
| Message tags (`goalsAccomplished`, `hasSorry`, `unsolvedGoals`, `unusedVariable`, `deprecated`) and per-declaration status (`pending / error / sorry / warning / accomplished / ok`, constants, axioms); `StructuredGoals.accomplished` | `Ideil/Engine/Embedded/Status.lean`, `Ideil/Engine/Types.lean`, `EngineMain.lean` (`--decl-status`) | feeds the gutter marks; CLI `ideil-engine --decl-status FILE` | same | E1a | engine `status.status.expected` (`viaHoled sorry`, `dropsArg warning`, `fine accomplished`, `isOdd ok`, `complete=true`), `status.diags.expected`; engine-unit "tagOf: goalsAccomplished", "classify: transitive sorryAx is sorry"; new exe `ideil-engine-test` + qa.sh stage |
| Kernel merge (`✓✓` verified, `✗` failed, `pending` while lean4lean / the checker runs), progress label `⟳ L42`, audit data (`--audit`) | `Ideil/UI/DeclStatus.lean`, `Ideil/UI/EngineBridge.lean`, `Ideil/Kernel/Route.lean`, `Ideil/Kernel/Verify.lean` | automatic; status label `supervised ⟳ L42` while busy | same | E1b | unit "mergeKernel: running is pending", "mergeKernel: route ok lines verify (mutual members by their command), error line fails"; engine `status.audit.expected` (`viaHoled sorry=true axioms=sorryAx`) |
| Supervised engine: the embedded engine in an `ideil-engine --serve` worker (newline-delimited JSON, pushed status / diagnostics, crash → message, restart = respawn, header-change respawn) | `Ideil/Engine/Protocol.lean`, `Ideil/Engine/Worker.lean`, `Ideil/Engine/Supervised.lean`, `EngineMain.lean` | `--engine supervised` / `IDEIL_ENGINE=supervised`; `IDEIL_WORKER_*` knobs | same | E4a | `tests/engine/run.sh`: every mode run under embedded and supervised and diffed; `IDEIL_FAULT=worker-exit-on-goals` → exit 2 with `worker exited (exit code 3)`; engine-unit `protocolTests` (JSON round trips) |
| Supervised as the default in both shells; kernel check / verify through the engine (badge and marks under supervised); embedded fallback when the worker cannot start; `ideil-engine` bundled in the app | `Ideil/UI/EngineBridge.lean`, `Ideil/Project/Engines.lean` (`createSupervised`), `Main.lean`, `IdeilGui/Main.lean`, `scripts/bundle-app.sh` | default (status `supervised (pid N)`); Ctrl-R restarts the worker | same | E4b | `46_supervised_default`, `47_supervised_worker_crash`; `test_kernel.py` under both engines; `test_crash.test_supervised_runaway_eval_stopped_by_restart`, `test_supervised_stack_overflow_survives`; run.sh `--header-cycles 6` (parent < 400 MB, 6 worker pids: 49 MB flat vs 2.8 GB embedded); `bundle-app.sh --test` |
| Tagged goal spans (`const / local / keyword / sort / literal / mvar`), text byte-identical to `.pretty` | `Ideil/Engine/Embedded/Spans.lean`, `Ideil/Engine/Embedded/Goals.lean` | (drawn by E2b) CLI `--goals-structured L:C FILE --spans` | same | E2a | engine `features.goals2spans.{15_61,18_24,18_3,21_17,21_3}.expected` with `IDEIL_SPANS_CHECK=1`; engine-unit `flattenTests`, `ppSpansTests` (`stripTags == pretty` at 40 / 120) |
| Coloured goals in the infoview, `Goals accomplished ✓` row, hover on a goal term (name, type, where defined, docstring), definition from a goal term | `Ideil/Engine/Embedded/GoalHover.lean`, `Ideil/UI/Infoview.lean`, `Ideil/UI/RunInfoview.lean`, `Ideil/UI/RunNav.lean`, `Ideil/UI/Hover.lean` | F6 into the infoview, Left/Right move the span cursor, F4 / Ctrl-K Ctrl-I hover, Enter goes to the definition; click on a span | same, plus the mouse resting 600 ms on a span; Ctrl-click = definition; hand pointer over spans | E2b | `67_goal_hover`, `35_infoview_sections` / `36_infoview_pin_scroll` updated; engine `features.hovergoal.18_24_0_{h1_0_0,h2_0_0,t_0_2}.expected`; unit `GoalHoverTests` (+24); gui "E2b: Nat in the infoview frame in the function colour", "E2b: pointing hand over a goal span"; `tests/gui/goal_hover.txt` (by hand) |
| Code actions: `Try this:` from `exact?` / `apply?` / `simp?`, `#guard_msgs` update, Mathlib providers, unused variable → `_`; lightbulb, `N fixes (Alt-Enter)` status, apply as one undo step | `Ideil/Engine/Embedded/CodeActions.lean`, `Ideil/UI/CodeActions.lean`, `Ideil/UI/View.lean`, `Ideil/UI/KeyMap.lean` | lightbulb `*` in the marker cell; Alt-Enter or palette "Quick Fix…" or the text context menu; Enter applies | lightbulb `✦`; Cmd-. / Ctrl-. / Alt-Enter, Edit > Quick Fix… | E3 | `71_code_actions` (`exact?` applied, buffer contains `Nat.add_comm`); engine `actions.actions.{2_3,3_17,6_1}.expected`, `actions.diags.expected`; unit `CodeActionsT` (+36); gui "E3: lightbulb ✦ in the GUI frame and drawn by the stub", "E3: Ctrl-. opens the Quick Fix pick" |

### Tools

| Feature | Where (files) | TUI (how to use) | GUI (how to use) | Package | Test evidence |
|---|---|---|---|---|---|
| Elaboration progress bar: orange `▎` from the elaborating line to the end of the file, `⟳ L42` label | `Ideil/UI/View.lean` (`drawEditorRow`), `Ideil/UI/EngineBridge.lean` (`progressTagOf`), `Ideil/UI/Theme.lean` (`progress`) | automatic while the engine is busy | same | U4 | `65_progress_lens`; unit "U4: progress marker on rows ≥ 3", "U4: diagnostic marker beats progress"; gui "label: progress tag L42 (U4)" |
| Error lens: first line of the most severe diagnostic after the text, italic in the severity colour | `Ideil/UI/View.lean` (`drawLens`), `Ideil/UI/State.lean` (`errorLens`) | on by default; palette "View: Toggle Error Lens"; `IDEIL_ERROR_LENS=off` | same | U4 | `65_progress_lens`; gui "lens: in the GUI frame when on, absent when off (U4)" |
| Find in Files: workspace search on a job thread (2000-hit cap, binaries / `.lake` / `.git` skipped), merged with open buffers, Search panel tab, Enter / click jumps | `Ideil/UI/Search.lean`, `Ideil/UI/SearchHit.lean`, `Ideil/Project/Search.lean`, `Ideil/UI/RunSearch.lean` | Alt-Shift-F or Ctrl-K Ctrl-F; palette "Search: Find in Files…" | Cmd-Shift-F, Edit > Find in Files… | U5 | `66_find_in_files`; unit "U5: inLines lower = any case", "U5: cap 3 of 5 -> truncated" (`SearchT`); gui "find in files: Ctrl-Shift-F opens the quick pick (U5)" |
| Replace in Files: confirm `Replace N matches in M files?`, open buffers one undo step each, disk files keep CRLF / final newline | same files | palette "Search: Replace in Files…" | Cmd-Shift-H, Edit > Replace in Files… | U5 | `66_find_in_files` (replace flow added by F-3); unit `SearchT` two-document undo |
| Git marks: tree suffixes ` M` / ` A` / ` ?` / ` D`, folder `•`, gutter `▎` changed / `▔` deleted (priority diag > progress > git), status bar `⑂ branch` | `Ideil/UI/Git.lean`, `Ideil/Project/Git.lean`, `Ideil/UI/RunGit.lean`, `Ideil/UI/FileTree.lean`, `Ideil/UI/View.lean` | automatic in a git repo (`IDEIL_GIT=off` disables); refresh on save, F5, terminal focus | same | U6 | `68_git_marks` (temp repo, harness `run` step); unit "U6: parseStatus no upstream", "U6: parseStatus detached -> none" (`GitT`) |
| Git commands: Commit…, Stash, Refresh | `Ideil/UI/RunGit.lean`, `Ideil/UI/Commands.lean` | palette "Git: Commit…", "Git: Stash", "Git: Refresh" | same | U6 | `68_git_marks`; F3Fixes "QA6-306: `Committed: <sha> <subject>`" |
| Side-by-side diff view (read-only tab, LCS with a 4 M cell cap, synced scroll, Esc closes) | `Ideil/Edit/Diff.lean`, `Ideil/UI/Diff.lean`, `Ideil/UI/RunDiff.lean` | palette "Git: Diff with HEAD", "Compare: Active File with…"; F8 / Shift-F8 move between changes (F-3) | same, also Go > Git: Diff with HEAD | U7 | `69_diff_view`; unit "U7: empty left = all added", "U7: identical" (`DiffT`, 6+ cases); F3Fixes "QA6-308: F8 goes to the next change, wraps; Shift-F8 back" |
| Comparator audit: finds the Challenge / Solution pair, compares declarations by name and type, sorry counts, axioms of the main theorem; verdict + Audit panel tab, opens the diff | `Ideil/UI/RunDiff.lean`, `Ideil/UI/Panel.lean`, engine `auditDecls` (E1b) | palette "Comparator: Audit Challenge vs Solution"; Enter on a row jumps into the Solution | same | U7 | `70_comparator_audit`; engine `tests/engine/fixtures/comparator/{Challenge,Solution}.audit.expected` (embedded == supervised); F3Fixes "QA6-301: never a ✓ for an engine that answered nothing" |

### Added by the fix passes

| Feature | Where (files) | How to use | Pass | Test evidence |
|---|---|---|---|---|
| No dropped characters on fast input (> 16 a frame), F12 never writes a raylib screenshot (raylib linked statically, GLFW char ring + key hook) | `c/ideil_gui_keys.c`, `lakefile.lean` | GUI, automatic | F-A | `tests/gui/mac_qa6_a04_a08.sh` (real input, by hand) |
| Foreign toolchain routed to the external engine (`external ✓ [v4.34.1]`); 2 MB paste 30 s → 0.36 s; on-demand fallback glyphs (CJK, Hangul, subscripts); quit prompt names the dirty files, Ctrl-S there saves all; Replace on Cmd-Alt-F | `Ideil/UI/EngineBridge.lean` (`guardEngine`), `Ideil/Term/Input.lean`, `c/ideil_gui_glyphs.c`, `Ideil/UI/State.lean` | automatic; GUI Cmd-Alt-F | F-A | FAFixes "kindFor: external stays external (QA6-A11)", "quit prompt names the files (QA6-A14)"; `test_fa.test_qa6_a10_big_paste_is_fast`; `FA_QA6-A06_check_badge_tab_switch`, `FA_QA6-A13_sidebar_message_resize`; gui-regress `qa6_a12_ctrl_b.txt`, `qa6_a01_glyphs.txt` |
| Terminal select / copy / paste (drag selects, Cmd-C copies, context menu Copy / Paste / Kill Shell) | `Ideil/UI/Terminal.lean` (`selAnchor?`), `Ideil/UI/RunTerminal.lean` | drag in the terminal body; Cmd-C / Edit > Copy; right-click | F-1 (strip fix F-2) | F1Fixes "terminal drag selects (QA6-107)", "terminal Cmd-C copies the selection (QA6-107)"; F2Fixes "terminal drag from the strip left of the body selects (QA6-205)" |
| Terminal throughput 9.7 s → 0.24 s for `yes \| head -200000`; xterm-style resize (shrink pushes rows to scrollback); quit asks while a command runs in the terminal | `Ideil/UI/App.lean` (`drainTerminal`, `Pty.waitReadable`), `Ideil/Term/Vt.lean` (`resize`), `c/ideil_pty.c` (`ideil_pty_fg`) | automatic | F-1 | `62_terminal_resize_scroll` (`seq 1 100000` within 4 s); unit "vt feeds 2 MB of seq output under 1 s (QA6-108)"; F1Fixes "quit asks while a terminal command runs (QA6-121)" |
| Menu key equivalents act as keys (Cmd-Q twice quits a dirty session, Cmd-K Cmd-P pins); Infoview: Wider / Narrower | `c/ideil_gui_menu.m`, `IdeilGui/Menu.lean` (`eventOf`), `Ideil/UI/RunInfoview.lean` | Ctrl-Alt-Left / Right (GUI Cmd-Alt) | F-1 | F1Fixes "GUI: Cmd-Q twice on a dirty tab quits (QA6-101)", "GUI: Cmd-K Cmd-P pins, not Go to File (QA6-105)", "infoview wider / narrower by 2 (QA6-110)" |
| Supervised watchdog on growth over a post-import baseline (never during a request, ≥ 5 s after spawn, ≤ 1 respawn / 60 s, cap 60 % of RAM); stuck-worker respawn from CPU time (deleted runaway `#eval`); lost check / route re-run on the new worker | `Ideil/Engine/Supervised.lean` (`watchDecide`), `Ideil/UI/EngineBridge.lean` | automatic; `IDEIL_WORKER_GROWTH_MB`, `IDEIL_WORKER_MAX_RSS_MB`, `IDEIL_WORKER_STUCK_MS` | F-2 | engine-unit "watch: first idle sets the baseline", "watch: growth over baseline + growth respawns"; `tests/engine/watchdog.sh`; `test_crash.test_supervised_deleted_runaway_eval_respawns`; `test_mathlib.test_heavy_low_cap_no_respawn_loop` |
| GUI idle CPU 22 % → < 1 % (draw only on change, wait for Cocoa events without dequeuing) | `IdeilGui/Loop.lean` (`present`), `c/ideil_gui_idle.m` | automatic | F-2 | gui-regress `tests/gui/idle_cpu.sh` |
| Quick open path queries (`Check/Ba`), breadcrumb folder opens a filtered quick open; panel `⤢` cuts instead of hiding; Alt-` dead-key undo | `Ideil/UI/Fuzzy.lean` (`pathScore`), `Ideil/UI/Layout.lean` (`computeBase`), `IdeilGui/Keys.lean` (`undoDeadGrave`) | Ctrl-P with a `/` in the query | F-2 | F2Fixes "quick open: `Check/Ba` and `Ch/Hv` fuzzy inside segments (QA6-204)", "Alt-` then è types e (QA6-206)" |
| Worker search path includes the root's and every manifest package's `.lake/build/lib/lean` (Challenge opened before Solution no longer breaks imports) | `Ideil/Project/Setup.lean` (`computeSearchPath`, `projectLibDirs`) | automatic | F-3 | `75_comparator_lake_search_path`; run.sh F-3 block (`--then FILE2`); F3Fixes "QA6-302: manifest package dirs" |
| Audit needs real data (`Audit incomplete: …` instead of a false `✓`), waits for idle, asks the active tab first (6.0 s → 3.5 s); GUI input boxes take Cmd-V and `\R`-style abbreviations; lightbulb beats info / progress / git marks | `Ideil/UI/RunDiff.lean`, `Ideil/UI/QuickPick.lean`, `Ideil/UI/View.lean` | automatic | F-3 | `70_comparator_audit` (two new parts); F3Fixes "QA6-301: empty Challenge → Audit incomplete", "QA6-304: Cmd-V in Find in Files asks for the clipboard", "QA6-304: \\R Space → ℝ and the space"; gui-regress `qa6_214_nhds.txt` |
| Theme editor fixes: sample always drawn (theme tab drops the infoview), picker placed like a hover with a compact form, saturated colours reachable, Bg-only slots open the bg picker, hex validation, `(edited)` theme name, strict theme-file loader with an ignored-lines message, 16-colour border fallback; `UIConfig.clamp`; back history on tab switches | `Ideil/UI/ThemeEditor.lean`, `Ideil/UI/ColorPicker.lean`, `Ideil/UI/ThemeSpec.lean`, `Ideil/UI/Config.lean`, `Ideil/UI/Nav.lean` | as U10b | F-4 | F4Fixes "QA6-401: the sample is drawn beside the list, all of it", "QA6-402: 100×24: picker fits", "QA6-411: G is refused with a message", "QA6-413: five bad lines, numbered", "QA6-414: Light+ 16: borders visible"; `tests/gui/f4_theme.txt` |
| "worker not responding: a macOS permission prompt may be open" hint after 10 s | `Ideil/Engine/Supervised.lean` (`Conn.hello`), `Ideil/UI/EngineBridge.lean` (`supervisedStalled`) | automatic; `IDEIL_WORKER_HELLO_MS`; fault `IDEIL_FAULT=worker-hang-hello` | F-4 | engine-unit "QA6-102: stalled while the engine is created", "QA6-102: stalled by the worker's label" |
| Declaration marks on documented / attributed / `private` declarations (the Rokicki files now show `✓`) | `Ideil/UI/Chrome.lean` (`declAt`) | automatic | F | engine `docdecl.status.expected` (embedded + supervised); F5Fixes "decl marks on the keyword lines of documented/attributed/private decls (QA6-501)", "declMark ✓✓ on a1 (QA6-501)" |
| Reload on disk change: unmodified tabs reload on focus, tab switch, F5, before diff / audit and on a 2 s poll; modified tabs get `file changed on disk (Revert File to reload)` once; "File: Revert File" | `Ideil/UI/RunDisk.lean`, `Ideil/UI/Commands.lean` | automatic; palette "File: Revert File" | F | `76_reload_on_disk`; F5Fixes "disk: clean tab, new mtime reloads (QA6-502)", "disk: Revert File reloads a modified tab (QA6-502)" |
| "File: New File" (`untitled-N.lean`; Save asks for the path) | `Ideil/UI/RunDisk.lean` | palette "File: New File" | F | `77_new_file`; F5Fixes "New File: untitled-1.lean, modified, active (QA6-507)", "Save of an untitled tab asks for a path (QA6-507)" |
| References / rename say `in this file` with an other-files count; prompt titles under the command bar input; Git: Commit commits the active file only; quit kills the app's descendants; title bar follows the theme; rounded GUI Key Reference; test executables never touch `HOME` | `Ideil/UI/RunNav.lean`, `Ideil/Project/Search.lean` (`filesMentioning`), `Ideil/UI/QuickPick.lean`, `Ideil/UI/RunGit.lean`, `Ideil/Rt/IO.lean`, `c/ideil_gui_idle.m` (`ideil_gui_set_appearance`), `scripts/home-leak-check.sh` | automatic | F | `42_references_rename` updated; F5Fixes "filesMentioning counts the other .lean files (QA6-503)", "killAll: no child left (QA6-509)", "theme lightness for the title bar (QA6-112)", "GUI Key Reference: rounded box, no ASCII frame (QA6-111)", "tests: no recent file, no theme file, theme Save writes nothing (QA6-506)"; qa.sh `home-leak-check.sh` stage |

| `Try exact? here` code action on every `sorry` (runs `exact?` when chosen, offers its `Try this`; `exact? found nothing` otherwise); Terminal.app's Shift-F5..F12 (`ESC [25~`..`[34~`) understood; the watchdog never counts what a request or an elaboration grew; F5 rescans quick open; hover docstrings without markdown escapes | `Ideil/Engine/Embedded/CodeActions.lean` (`exactActionsAt`), `Ideil/UI/CodeActions.lean`, `Ideil/Term/Input.lean`, `Ideil/Engine/Supervised.lean` (`watchDecide`), `Ideil/UI/RunTree.lean`, `Ideil/UI/Hover.lean` | Alt-Enter (GUI Cmd-.) on a `sorry`, then `Try exact? here`; Shift-F10 in Terminal.app | F-V | `FVFixes` (29), engine-unit `sorryActionTests` and `watch F-V`, fixtures `sorryaction` / `sorryterm`, `watchdog.sh` 1b, scenario `FV_QA6-519_terminal_app_shift_f10` |

## (c) Key map

Built from `KeyMap.table` and `KeyMap.chords` in `Ideil/UI/KeyMap.lean`, run through the same
rules as `KeyMap.tuiKeysFor` and `KeyMap.guiKeysFor`, for every command in `Command.all`
(`Ideil/UI/Commands.lean`, 85 commands, in palette order). The rows were produced by a script
that parses the two tables and applies those rules; nothing was typed in from memory.

- **TUI** lists the bindings without `gui := true`.
- **GUI (macOS)** lists the GUI-only bindings first, then the shared ones, and writes `Ctrl-` as
  `Cmd-` (`KeyMap.macLabel`). The palette, the key reference (`helpLines gui`), the context
  menus and the menu bar all show this list.
- In the GUI, Cmd and Ctrl both set the Ctrl bit (`c/ideil_gui.c`, bit 24), so a physical Ctrl-S
  also saves. Cmd also sets `Mods.cmd` (bit 27), which only the terminal panel reads.
- `KeyMap.macOwned` keeps `Ctrl-` in the label for keys whose `Cmd-` form macOS takes for
  itself: Ctrl-H (Cmd-H is Hide), Ctrl-Space (Spotlight), Ctrl-Tab (the app switcher) and
  Ctrl-` (window cycling). Only these four keys are affected.
- Because Cmd-H is Hide, Replace in the GUI is Ctrl-Alt-F, shown as Cmd-Alt-F (F-A, QA6-A05). A
  real Ctrl-H still works in the GUI.
- Commands with no key say "(palette)". View: Zoom In/Out/Reset are GUI-only commands
  (`Command.guiOnly`), so the terminal's palette hides them.
- Editor-scoped bindings (`scope := .editor`) are Toggle Line Comment (all three keys),
  Duplicate Line, Move Line Up/Down, Cursor Word Left/Right, Delete Word Left/Right, Rename
  Symbol and Trigger Completion. Every other binding works from any pane. In the TUI, Shift-F5..F12
  also arrive in Terminal.app's VT220 form (`ESC [25~`..`[34~`, F-V, QA6-519): Shift-F10 works there; the
  table is unchanged (Terminal.app sends nothing for Shift-F1..F4, none of which is bound). F5 is no longer
  sidebar-only (F-A, QA6-A09), and it also refreshes the git state (`RunGit.handle`).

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
| View: Zoom In | (palette) | Cmd-= |
| View: Zoom Out | (palette) | Cmd-- |
| View: Reset Zoom | (palette) | Cmd-0 |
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
| View: Toggle Terminal | Alt-` | Ctrl-`, Alt-` |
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

**Keys changed in round 3** (compared with the round-2 table in NIGHT-REPORT-2.md):

- New: **Shift-F10** Show Context Menu (WP3-U2; F10 is still Problems).
- New: **Alt-`** View: Toggle Terminal (WP3-T3). The GUI also has **Ctrl-`**, shown as Ctrl-`
  because Cmd-` cycles windows. In a terminal, Ctrl-` is byte 0x00, the same as Ctrl-Space.
- New: **Alt-Shift-F** and **Ctrl-K Ctrl-F** Search: Find in Files (WP3-U5). In a terminal,
  Alt-Shift-F is `ESC F`. The GUI also has **Cmd-Shift-F**.
- New (GUI only): **Cmd-Shift-H** Search: Replace in Files. In the TUI it is palette only.
- New: **Alt-Enter** Quick Fix (E3). The GUI also has **Cmd-.** (it arrives as Ctrl-.).
- New: **Ctrl-Alt-Left / Ctrl-Alt-Right** Infoview: Wider / Narrower (F-1, QA6-110). In the GUI
  they are Cmd-Alt-Left / Cmd-Alt-Right.
- Moved: **Replace** in the GUI, from Cmd-H to **Cmd-Alt-F**. Cmd-H now hides the app (F-A /
  WP3-U3). A physical Ctrl-H still works and is listed as `Ctrl-H`. In the TUI, Replace is
  still palette only, or Ctrl-F twice (`findOpen`).
- Moved: **Replace All** lost Alt-Enter to Quick Fix. TUI: palette only. GUI: Cmd-Alt-Enter.
  Alt-Enter still replaces all in two cases: when the replace row is open
  (`CodeActions.lean`, "Alt-Enter was Replace All before E3"), and inside the focused find bar
  (`RunPanel.findKey`).
- Relabelled: **Trigger Completion** shows `Ctrl-Space` in the GUI, not Cmd-Space, because
  Spotlight takes Cmd-Space.
- Scope: **F5** (Sidebar: Refresh) now works from any pane and refreshes git too.
- New commands with no key (palette, some also in menus): Close Other Tabs, File: Copy Path,
  the six Preferences theme commands, Preferences: Color Theme Editor and Reset Theme,
  Terminal: Kill Shell, View: Toggle Error Lens, Git: Commit… / Stash / Refresh / Diff with
  HEAD, Compare: Active File with…, Comparator: Audit Challenge vs Solution, File: Revert File.

**Non-command keys** (they do not go through `KeyMap.table`):

- **Esc** closes the first open thing in this order (`Update.dispatchKey`, `commandKey`,
  `baseKey`, `Reduce.plainKey`):
  1. an overlay (palette or quick pick, which restores a go-to-line preview, a prompt, a popup,
     the context menu);
  2. the completion popup, then the hover box;
  3. the find bar;
  4. a pending Ctrl-K chord;
  5. the theme editor tab or a diff tab (Esc closes the tab);
  6. a pending Unicode abbreviation;
  7. the selection;
  8. the bottom panel;
  9. the message.

  In the sidebar, infoview or a list panel, Esc returns the focus to the editor. In a focused
  terminal, Esc goes to the shell.
- **Alt-1..9** switch to tab N, when there are two or more tabs (`Reduce.modKey`).
- **Ctrl-click** (GUI: Cmd-click too) goes to the definition (`RunNav.navMouse`). On a `const`
  span in the infoview's goals it jumps to that constant (`RunInfoview`). A right press with
  Ctrl or Cmd held opens no context menu.
- **Shift + movement keys** select. **Ctrl-Shift-Home/End** select to the start or end of the
  document.
- **Infoview** (when it has the focus):
  - Up/Down/PgUp/PgDn/Home/End move the selected row.
  - Enter toggles the section or goal on that row, or jumps to the diagnostic on a message row.
    On a `const` span under the span cursor, Enter goes to its definition; on any other span it
    shows its hover.
  - Left/Right collapse or expand a toggle row. On a goal or hypothesis row they move the span
    cursor instead (E2b, `Infoview.update`).
  - Enter on `[ Restart File ]` restarts the file (`RunChrome.infoKey`).
- **Panel** (list tabs): Left/Right switch tabs, Up/Down select a row, Enter jumps to it.
  **Sidebar:** Enter/Right open, Left collapses or goes to the parent.
- **Find bar** (focused):
  - Enter: next match. With Alt held, Enter replaces all; on the replace field it replaces one.
  - Up/Down and F3/Shift-F3: next or previous match.
  - Tab switches fields. Ctrl-F (again) shows the replace row.
  - Esc closes the bar.
- **Terminal panel** (it has the keys when it is visible and focused, with no overlay or mode;
  `RunTerminal.termCaptures`):
  - These keys pass through to the IDE (`termPassThrough`): any key with Cmd held, so Cmd-C /
    Cmd-V copy and paste, Cmd-S saves, and so on; and any key bound to Focus Next/Previous Pane
    (F6/Shift-F6), Quit (Ctrl-Q), Toggle Terminal (Alt-`/Ctrl-`) or Zoom.
  - Every other key goes to the shell, including Esc, Tab, the arrows and a physical Ctrl-C.
  - After the shell exits, Enter starts a new one.
- **macOS GUI, Option keys** (from reading the code, not tested): Option plus a letter or digit
  composes a character (`IdeilGui.Keys.decodeEvents` drops Alt from character events, and
  `ofKeyCode` maps letters only with Ctrl). So Alt-1..9, Alt-D, Alt-Shift-F and `Esc b` / `Esc f`
  type text in the GUI and do not act as their bindings. Option with arrows, Backspace, Delete,
  Enter and ` does work.

## (d) Menus

### macOS menu bar

`IdeilGui/Menu.lean` (`menus`) builds the menu bar and `c/ideil_gui_menu.m` displays it. The
bar is Apple, IDEIL, File, Edit, View, Go, Window. An item's key equivalent is the first label
of `guiKeysFor` for its command (`keyEquiv`), rendered by `keySpec`. Chords, `Esc b`, and the
keys macOS owns (`Ctrl-H`, `Ctrl-Space`) get no equivalent.

Routing:

- **Mouse choice.** The item's id goes into a 64-slot ring. `IdeilGui.Menu.eventOf` turns it
  into `AppMsg.command c`, and `State.menuCommand` closes the palette, prompts, popups, the key
  reference and a pending chord, then runs `c`. The find bar stays open.
- **Fired by a key equivalent.** AppKit fires the items of the command menus from their key
  equivalents, although the command menus have a delegate whose `menuHasKeyEquivalent:`
  answers NO (WP3-F1-fixes.md, QA6-101/105). So `-fire:` sets bit 16 on the id, and `eventOf`
  turns it back into the item's key (`KeyMap.guiBindingFor`, with Ctrl and Cmd set for a
  `Ctrl-` label). The reducer sees the key itself, so a pending Cmd-K chord, the quit and close
  prompts ("Cmd-Q again"), the terminal pass-through and the find bar all behave as they do
  for the key. This also applies to Quit IDEIL (Cmd-Q).
- **Native items** (About, Hide, Hide Others, Show All, Minimize, Zoom, Bring All to Front)
  send their AppKit selector.
- **About panel.** While a panel such as About is the key window, key-equivalent firings are
  ignored, and Cmd-W closes the panel (QA6-106).

| Menu | Item | Key shown | Routes to |
|---|---|---|---|
| IDEIL | About IDEIL | | native `orderFrontStandardAboutPanel:` |
| IDEIL | Hide IDEIL | Cmd-H | native `hide:` |
| IDEIL | Hide Others | Cmd-Alt-H | native `hideOtherApplications:` |
| IDEIL | Show All | | native `unhideAllApplications:` |
| IDEIL | Quit IDEIL | Cmd-Q | `quit` (IDEIL's own confirmation, not `terminate:`) |
| File | New File | | `newFile` |
| File | Open… | Cmd-P | `quickOpen` |
| File | Save | Cmd-S | `save` |
| File | Save All | | `saveAll` |
| File | Restore from Recovery Copy | | `restoreRecovery` |
| File | Close Tab | Cmd-W | `closeTab` |
| Edit | Undo | Cmd-Z | `undo` |
| Edit | Redo | Cmd-Shift-Z | `redo` |
| Edit | Cut | Cmd-X | `cut` |
| Edit | Copy | Cmd-C | `copy` |
| Edit | Paste | Cmd-V | `paste` |
| Edit | Select All | Cmd-A | `selectAll` |
| Edit | Find | Cmd-F | `find` |
| Edit | Replace | Cmd-Alt-F | `findReplace` |
| Edit | Find Next | F3 | `findNext` |
| Edit | Find Previous | Shift-F3 | `findPrev` |
| Edit | Find in Files… | Cmd-Shift-F | `findInFiles` |
| Edit | Replace in Files… | Cmd-Shift-H | `replaceInFiles` |
| Edit | Toggle Line Comment | Cmd-/ | `toggleComment` |
| Edit | Quick Fix… | Cmd-. | `quickFix` |
| View | Toggle Sidebar | Cmd-B | `toggleSidebar` |
| View | Toggle Infoview | Cmd-Shift-Enter | `toggleInfoview` |
| View | Problems | Cmd-Shift-M | `problems` |
| View | Build Project | Cmd-Shift-B | `build` |
| View | Command Palette… | Cmd-Shift-P | `palette` |
| View | Key Reference | | `help` |
| View | Zoom In | Cmd-= | `zoomIn` |
| View | Zoom Out | Cmd-- | `zoomOut` |
| View | Reset Zoom | Cmd-0 | `zoomReset` |
| View | Color Theme Editor | | `openThemeEditor` |
| Go | Go to Definition | F12 | `gotoDefinition` |
| Go | Back | Alt-Left | `back` |
| Go | Forward | Alt-Right | `forward` |
| Go | Go to File… | Cmd-P | `quickOpen` |
| Go | Go to Line… | Cmd-G | `gotoLine` |
| Go | Go to Symbol… | Cmd-Shift-O | `outline` |
| Go | Next Problem | F8 | `nextDiag` |
| Go | Previous Problem | Shift-F8 | `prevDiag` |
| Go | Next Tab | Cmd-PgDn | `nextTab` |
| Go | Previous Tab | Cmd-PgUp | `prevTab` |
| Go | Git: Diff with HEAD | | `gitDiffHead` |
| Window | Minimize | Cmd-M | native `performMiniaturize:` |
| Window | Zoom | | native `performZoom:` |
| Window | Bring All to Front | | native `arrangeInFront:` |

Separators are not listed. Open… and Go to File… both run `quickOpen` and show the same key,
Cmd-P. The menu bar does not list Close Other Tabs, Copy Path, Revert File, the terminal, git
commit/stash or the theme presets; those are in the palette. The items are always enabled (no
`validateMenuItem:`): an unavailable command answers in the message line.

### Context menus (WP3-U2)

`Ideil/UI/ContextMenu.lean` defines the menus as data and `Ideil/UI/RunMenu.lean` runs them.
Both shells have them; the TUI draws the box in text cells, and the GUI rounds its corners.

Opening:

- A **right press** opens the menu of the region under the pointer, without Ctrl or Cmd held,
  in normal mode, with no overlay open.
- **Shift-F10** (or the palette entry "Show Context Menu") opens the menu of the focused pane:
  - editor: at the cursor cell;
  - sidebar: at the selected tree row;
  - panel: at the selected row, or its header when no row is selected;
  - infoview: at its title row.

  Where a pane has no menu, Shift-F10 says "No context menu here".
- **No menu key.** The Menu/Apps key is not bound: neither `Ideil/Term/Input.lean` nor
  `IdeilGui/Keys.lean` maps it.

A right press in the text area or gutter first moves the cursor there (`pressText`), unless
the press is inside the selection, which is then kept.

While a menu is open:

- Up/Down move the selection, Home/PgUp and End/PgDn go to the first or last row, Enter runs
  the row and Esc closes the menu.
- Any other key, and any key with Ctrl or Alt, closes the menu and then acts as usual.
- A left click on a row runs it, and GUI motion over a row selects it.
- A press outside the menu closes it and then acts as usual, so a right press elsewhere opens
  a new menu there.

The key column shows the first key of the command in that shell (`keyOf` = `shellKeysFor`):
TUI keys in the terminal, `Cmd-` keys in the macOS GUI.

| Region | Items (in order) | Conditions |
|---|---|---|
| Editor text / gutter | Cut | selection and writable |
| | Copy | selection |
| | Paste | writable |
| | Go to Definition, Show Hover, Find All References | identifier under the press (not in a comment or string, not a keyword or tactic, QA6-115) and not a read-only tab |
| | Rename Symbol | as above, and writable |
| | Quick Fix… | the cursor line has code actions (E3) and writable |
| | Toggle Line Comment | writable |
| | Select All | always |
| Tab bar (a tab) | Close (key shown only on the active tab), Close Others, Save (key shown only on the active tab) | no Save on a read-only tab (QA6-113); a diff tab offers Close only (WP3-U7) |
| File tree row | Open (on a folder: Open / Close Folder), Reveal in Sidebar, Copy Path, Refresh (F5) | the row is selected and the sidebar focused first |
| File tree, below the last row | Refresh | |
| Panel list row (Problems, References, Search, Audit) | Jump (Enter), Hide Panel | the row is selected and the panel focused first |
| Panel header, Build tab, below the last row | Hide Panel | |
| Terminal tab (body or header) | Copy, Paste, Kill Shell, Hide Panel | Copy only with a terminal selection (F-1, QA6-107) |
| Infoview | Pin / Unpin (Ctrl-K Ctrl-P), Toggle Infoview (F9) | |
| Status bar, message line, find bar, command bar, breadcrumbs, borders | (none) | `openContextMenu` falls through |

Close Others (and the palette's Close Other Tabs) leaves tabs with unsaved changes open and
says "N tab(s) with unsaved changes kept open"; it does not ask about each tab.

---

## (e) Packages

Merge = the commit named in `docs/NIGHT-LOG-3.md` (a merge commit for coding and fix packages, the
pass's own commit for QA passes). Size = `git diff --shortstat <merge>^1 <merge>` for merge
commits, `git show --shortstat` for single commits. Minutes = from the dispatch time (the log entry
or night-log commit that records the dispatch, or the "since" time the log gives for the slot) to
the merge commit's timestamp. Log entries were written after acceptance, so a few dispatch times are
late and those minutes are low: the QA agents' own durations, from the log, are QA-1 45, QA-2 55
(+ 30-min soak), QA-3 105, QA-4 40, Q 67. Two Opus slots in worktrees for coding; QA and fix passes
ran solo. U3 includes U3b. Decision files are under `docs/decisions/`, status files under
`docs/status/`; QA passes write findings to `docs/qa/round4/` and rows to `docs/qa/BUGS.md`.

| ID | What | Merge | Size | Decision file | Status file | Min |
|---|---|---|---|---|---|---|
| E1a | Message tags, declaration status, `accomplished`, `--decl-status`, `ideil-engine-test` | `584fc57` | 16 files, +641 / -26 | `WP3-E1a-decl-status.md` | — | 18 |
| U1 | GUI decorations, lifted tabs, TUI `│` borders | `e54f0e8` | 29 files, +412 / -86 | `WP3-U1-decorations.md` | — | 19 |
| E1b | Kernel merge, decl-status push, progress line, audit data | `87a81be` | 16 files, +613 / -27 | `WP3-E1b-kernel-merge-audit.md` | — | 19 |
| E4a | Worker protocol, `ideil-engine --serve`, supervised core | `e36cc18` | 11 files, +1130 / -69 | `WP3-E4a-worker.md` | — | 36 |
| E4b | Kernel / verify behind the engine, supervised default, worker bundled | `9eb12bd` | 29 files, +692 / -116 | `WP3-E4b-supervised-default.md` | — | 21 |
| QA-0 | GUI QA tooling: full-window shots, script driver, `mac-drive.sh`, `docs/QA-GUI.md` | `40e9dc7` | 18 files, +1035 / -130 | `WP3-QA0-tooling.md` | — | 30 |
| QA-A | Manual QA of every round-1/2 feature with real input: 46 app + 24 TUI scenarios, 14 bugs QA6-A01..14 (`PASS-A.md`) | `cd28bcb` | 5 files, +471 / -0 | — | — | 34 |
| F-A | Fix pass A: all 14 QA6-A rows + 2 usability items | `c4623d6` | 44 files, +891 / -89 | `WP3-FA-fixes.md` | — | 40 |
| U11 | Infoview mouse interactions | `292ef68` | 13 files, +403 / -19 | `WP3-U11-infoview-mouse.md` | `WP3-U11.md` | 19 |
| U3 | Native menu bar, activation, single-binary IDEIL (U3b), macOS min 26.0 | `7f7e623` | 25 files, +707 / -109 | `WP3-U3-mac-menus.md` | `WP3-U3.md` | 42 |
| T2 | VT emulator | `8104317` | 36 files, +1432 / -0 | `WP3-T2-vt.md` | `WP3-T2.md` | 26 |
| U2 | Right-click context menus, Shift-F10 | `56f732f` | 19 files, +840 / -5 | `WP3-U2-context-menus.md` | `WP3-U2.md` | 28 |
| T1 | Pty + poll shim, Pty binding, key encoder, TUI poll read | `798a321` | 17 files, +626 / -13 | `WP3-T1-pty.md` | `WP3-T1.md` | 21 |
| T3 | Integrated terminal panel | `67be8fe` | 23 files, +802 / -15 | `WP3-T3-terminal-panel.md` | `WP3-T3.md` | 24 |
| U10a | Data-driven theme, presets, `theme.conf` | `6d7d1d7` | 21 files, +1382 / -6 | `WP3-U10a-theme-data.md` | `WP3-U10a.md` | 45 |
| QA-1 | Manual QA pass 1: look, menus, context menus, terminal, infoview checklist; 22 bugs QA6-101..122 (`PASS-1.md`) | `42bed60` | 2 files, +240 / -0 | — | — | 43 |
| F-1 | Fix pass 1: 18 of 22 rows (menu key equivalents, terminal select / copy, throughput, resize) | `b6f0c42` | 33 files, +707 / -90 | `WP3-F1-fixes.md` | — | 38 |
| U4 | Progress bar + error lens | `f940d6c` | 16 files, +289 / -19 | `WP3-U4-progress-lens.md` | `WP3-U4.md` | 21 |
| U9 | Draggable boundaries, config persistence, rounded popups, command bar | `c90b1e2` | 35 files, +846 / -41 | `WP3-U9-boundaries-commandbar.md` | `WP3-U9.md` | 37 |
| E2a | Tagged goal spans | `52bfb34` | 17 files, +519 / -35 | `WP3-E2a-spans.md` | `WP3-E2a.md` | 24 |
| U5 | Find / Replace in Files, Search panel tab | `f8a2f1a` | 24 files, +850 / -13 | `WP3-U5-search.md` | `WP3-U5.md` | 45 |
| U6 | Git marks, branch, Commit / Stash / Refresh | `f988296` | 22 files, +839 / -8 | `WP3-U6-git.md` | `WP3-U6.md` | 26 |
| E2b | Coloured goals, goal-term hover, `Goals accomplished ✓` | `e736f88` | 34 files, +1157 / -52 | `WP3-E2b-goal-hover.md` | `WP3-E2b.md` | 54 |
| U7 | Diff view, Compare with…, Comparator audit | `519a212` | 29 files, +1209 / -14 | `WP3-U7-diff-audit.md` | `WP3-U7.md` | 34 |
| E3 | Code actions, lightbulb, Quick Fix… | `544c25c` | 35 files, +902 / -14 | `WP3-E3-code-actions.md` | `WP3-E3.md` | 37 |
| U10b | Theme editor tab + colour picker | `b1a5126` | 22 files, +1193 / -8 | `WP3-U10b-theme-editor.md` | `WP3-U10b.md` | 52 |
| U8 | VS Code chrome, declaration marks (last coding package) | `ef01dbd` | 36 files, +1097 / -45 | `WP3-U8-chrome.md` | `WP3-U8.md` | 54 |
| QA-2 | Manual QA pass 2: engine, status, chrome, marks vs `lake build`, 30-min soak; 22 bugs QA6-201..222 (`PASS-2.md`) | `7afb70e` | 2 files, +255 / -0 | — | — | 45 |
| F-2 | Fix pass 2: 20 of 22 rows (watchdog baseline, stuck worker, idle CPU, terminal strip select) | `80ab3f2` | 40 files, +1075 / -86 | `WP3-F2-fixes.md` | — | 72 |
| QA-3 | Manual QA pass 3: search, git, diff, audit, code actions, goal hover; 10 bugs QA6-301..310 (`PASS-3.md`) | `cb10196` | 2 files, +201 / -2 | — | — | 87 |
| F-3 | Fix pass 3: all 11 rows (worker search path, audit verdict, GUI input boxes) | `be353e0` | 30 files, +842 / -86 | `WP3-F3-fixes.md` | — | 69 |
| QA-4 | Manual QA pass 4: boundaries, command bar, theme editor; 18 bugs QA6-401..418 (`PASS-4.md`) | `dbbb877` | 2 files, +244 / -4 | — | — | 33 |
| F-4 | Fix pass 4: all 18 rows + QA6-102 hint | `8e01741` | 35 files, +858 / -125 | `WP3-F4-fixes.md` | — | 45 |
| Q | Final QA round: 35 scenarios, Rokicki end to end, 22-min soak; 16 bugs QA6-501..516 (`FINDINGS.md`) | `5c2d9ba` | 2 files, +410 / -6 | — | — | 66 |
| F | Final fix round: 16 rows (QA6-501..511, 513, 515, 516, 111, 112) | `4584f34` | 45 files, +929 / -74 | `WP3-F5-fixes.md` | `WP3-F.md` | 54 |
| R | Final regression + this report (dispatched 18:25) | (this commit) | — | — | — | — |

Phase 0 (21:27) to the last coding merge (U8, 08:31) took 11 h 04 min; to the final fix round's
merge (F, 18:06), 20 h 39 min.

## (f) Measurements (from the QA and package files)

Apple M-series (M4 Pro), macOS 26 Retina, Lean 4.35.0. Every number below comes from the file named in its
Source column. Final (R) values come from section (a).

The final regression's own figures are in section (a).

**Worker and parent memory (RSS).** The supervised engine (default since E4b) keeps Lean's memory in the
`ideil-engine --serve` worker; the editor process stays small.

| Case | Parent | Worker | Source |
|---|---|---|---|
| Header cycles on `tests/fixtures/lakeproj/Lakeproj/B.lean`, 6 cycles (`ideil-engine --header-cycles`), supervised | **49 MB every cycle** | ≈ 385 MB, 6 distinct pids | [WP3-E4b](decisions/WP3-E4b-supervised-default.md) |
| Same, embedded (round 2's in-process engine) | 791 → 1196 → 1602 → 2007 → 2413 → **2818 MB** | (none) | WP3-E4b |
| QA-2 soak, TUI, 31 min, Rokicki `Soak.lean` (copy of `Chi4.lean`), 100 examples typed, 10 header edits | **66–73 MB** | 2993–3119 MB, 9 respawns (one per header edit 1–9), re-import ≈ 2 s each; no watchdog respawn | [PASS-2](qa/round4/PASS-2.md) §1 |
| Q soak, TUI, 22 min, Rokicki `Chi4.lean`: 47 typing cycles, 10 header edits, 3 runaway `#eval` + Ctrl-R, one `kill -9` | **72–75 MB** (limit 400) | 2700–3194 MB; 8 workers; the last one grew 3097 → 3194 MB over 16 min | [FINDINGS](qa/round4/FINDINGS.md) §2 |
| GUI on Rokicki Chi4 (QA-2) | 188 MB (about 200 MB over 30 min) | 3061 MB | PASS-2 §1, §8 |
| `import Mathlib` files (`Comparator/Challenge.lean`, `Solution.lean`) | | 5.5–7.2 GB per worker (before F-2 this was above the 4096 MB cap and the watchdog respawned it every ~3 s, QA6-201); after F-2 one worker at 5.8 GB, 0 % CPU, for over 150 s | PASS-2 §1, [PASS-3](qa/round4/PASS-3.md) §4, §8 |
| Rokicki / Mathlib workers during Q | | 2.7–6.3 GB, never killed in 22 min (QA6-201 held) | FINDINGS §4 |
| 50k-line file + 1 MB paste, GUI (external fallback) | 600 MB | | FINDINGS §1 #28 |

**Throughput and latency.**

| Measure | Before | After | Source |
|---|---|---|---|
| VT emulator, 1 MB of `ESC[3Xm wordN ESC[0m` lines at 80x24 | (new) | ~63 ms (63–73 ms in acceptance; bound 500 ms) | [WP3-T2-vt](decisions/WP3-T2-vt.md), [status/WP3-T2](status/WP3-T2.md), NIGHT-LOG-3 01:48 |
| Terminal output, `time (yes \| head -200000)` in the GUI | 9.7 s (~50 KB/s; `seq 1 100000` 10.9 s, QA6-108) | **0.24 s** | [PASS-1](qa/round4/PASS-1.md) §4, [WP3-F1-fixes](decisions/WP3-F1-fixes.md) |
| Terminal, `seq 1 100000` through the pty harness (scenario 62, bound 4 s) | | ~1 s | WP3-F1-fixes |
| Terminal, 2.3 MB of `seq` output through `Vt.feed` (unit, bound 1 s) | | ~240 ms | WP3-F1-fixes |
| GUI idle CPU, `ok.lean`, engine idle | 22–26 % frontmost, 23–32 % hidden (QA6-207) | **0.7 %** (`tests/gui/idle_cpu.sh`, bound 3 %); QA-3 1.3–1.8 % on CharacterSums; Q 0.5 %; F acceptance 0 % | PASS-2 §1, [WP3-F2-fixes](decisions/WP3-F2-fixes.md), PASS-3 §8, FINDINGS §4, [status/WP3-F](status/WP3-F.md) |
| GUI CPU while minimised | | 0.4 % | PASS-1 §2 |
| Comparator audit, TUI, Solution open and idle, until the verdict | 6.0 s (`e5e247e`) | **3.5 s**; cached second audit 0.5 s (both) | [WP3-F3-fixes](decisions/WP3-F3-fixes.md) |
| Comparator audit, GUI, cold page cache (QA-3) / fresh TUI session (Q) | ~20 s / 20 s | | PASS-3 §4, FINDINGS §1 #13 |
| 2.1 MB / 40,000-line bracketed paste, TUI end to end | 30 s frozen, 31 CPU s (QA6-A10) | **0.36 s** (`test_fa.py`; 0.35 s in QA-2); decode + apply + render 130 ms in the unit check | [PASS-A](qa/round4/PASS-A.md) E5, [WP3-FA-fixes](decisions/WP3-FA-fixes.md), PASS-2 §7 |
| 1 MB paste, GUI (Cmd-V) | | in place within 15 s | FINDINGS §1 #28 |
| Typed burst, GUI, real input | first 16 characters only (QA6-A04) | 64 / 65 characters arrive whole | PASS-A E3, PASS-1 §6, WP3-F2-fixes |
| macOS menu click through System Events (`mac-drive.sh menu`) | | ~5 s per click (the machine's AX latency; Finder's menu query takes 3.6 s too) | PASS-1 §2 |

**Open to idle (supervised, defaults).**

| File | Shell | Time | Source |
|---|---|---|---|
| Rokicki `Defs` / `Chi4` / `CharacterSums` / `EulerProduct` / `PartialSums` / `BinaryExpansion` | TUI | 3.6 / 3.6 / 5.9 / 4.4 / 5.2 / 3.3 s (workers 2297 / 2919 / 3589 / 3289 / 3169 / 2275 MB; measured while the soak's worker also ran) | PASS-2 §1 |
| Rokicki `Chi4` | GUI | < 10 s; `check: con-leche ✓ 20014 (6533 ms)` | PASS-2 §1 |
| Rokicki `Chi4`, after the reinstall (Q) | TUI | **12.2 s** to `supervised ✓`; `check: con-leche ✓` ~40 s later | FINDINGS §1 #1 |
| Rokicki `Chi4` | GUI (Q) | not measured: blocked by the macOS Documents prompt (QA6-102) | FINDINGS §1 #1 |
| Mathlib `Check/Heavy.lean` | GUI | `supervised ⟳` (no line yet) ~4 s, then the progress bar until `✓`; the total was not timed | PASS-2 §3 |
| Mathlib `Check/Basic.lean` | GUI (Q) | opened and used; not timed | FINDINGS §1 #2, #4 |
| Back from a Mathlib definition into Chi4 (re-elaboration from L1, QA6-514) | TUI | ~10 s | FINDINGS §1 #6, BUGS QA6-514 |

Mathlib open-to-idle times were not timed in any round-3 pass; round 2's values (Basic 2.2 / 1.6 s,
Heavy 3.0 / 2.4 s, embedded / external) were for engines that are no longer the default. Tonight (R, `mathlib-check`): embedded Basic 2.1 s / Heavy 2.8 s, external 1.5 s / 2.1 s (TUI; supervised is not part of that script).

**Recovery.**

| Event | Recovery | Source |
|---|---|---|
| `pkill -f 'ideil-engine --serve'` (GUI) | `supervised ×`, `worker exited (exit code 143) (restarting in 1 s)`, then `✓` with a new pid | PASS-A G1 |
| `kill -9` of the worker mid-elaboration (GUI) | `engine error: worker exited (exit code 137) (restarting in 1 s)`, `supervised ✓` after ~3 s; a second kill inside the window leaves `✗ (Ctrl-R restarts)` | PASS-2 §1 |
| `kill -9` during the Q soak (TUI) | `supervised ✓` within 4 s, no lost edits | FINDINGS §2 |
| Ctrl-R on a runaway `#eval` (TUI, soak) | `Restarting engine`, idle in ~1 s | FINDINGS §2 |
| Deleted runaway `#eval` (after F-2) | new worker ~6 s after the line was deleted (QA-3); new worker at 0.14 s CPU (Q) | PASS-3 §8, FINDINGS §1 #32 |
| Header edit (supervised respawn + re-import of Rokicki's Mathlib imports) | ≈ 2 s | PASS-2 §1 |

**Tests per suite, per merge** (from [`NIGHT-LOG-3.md`](NIGHT-LOG-3.md) acceptance lines; "-" = not
reported in that line). Round start = round 2's final run (NIGHT-REPORT-2 (e)); `engine-unit`
(`ideil-engine-test`) is new in round 3 (E1a).

| Time | Merge | unit | GUI stub | engine-unit | pty | engine | kernel |
|---|---|---|---|---|---|---|---|
| round start (`610d802`) | round 2 | 478 | 87 | (none) | 126 (2 skipped) | 94 | 7 |
| 22:00 | E1a + U1 | 480 | 92 | 25 | 127 | 106 | - |
| 22:37 | E1b + E4a | 498 | 92 | 127 | 127 | 190 (3 engines) | 7 |
| 23:16 | E4b + QA-0 | 498 | 98 | 157 | 148 | 191 | 11 |
| 00:45 | F-A | 499 | 118 | 157 | 151 | 191 | 11 |
| 01:16 | U11 | 518 | 120 | 157 | 152 | - | - |
| 01:41 | U3 + U3b | 518 | 133 | 157 | 152 | - | - |
| 01:48 | T2 | 639 | 133 | 157 | 152 | - | - |
| 02:21 | U2 + T1 | 690 | 139 | 157 | 153 | - | - |
| 02:56 | T3 | 733 | 141 | 157 | 156 | - | - |
| 03:22 | U10a | 775 | 145 | 157 | 157 | 191 | 11 |
| 05:02 | F-1 | 786 | 175 | 157 | 157 | 191 | 11 |
| 05:34 | U4 | 804 | 178 | 157 | 158 | - | - |
| 05:56 | U9 | 804 | 195 | 157 | 159 | - | - |
| 06:08 | E2a | 804 | 195 | 203 | 159 | 206 | 11 |
| 06:22 | U5 | 842 | 196 | 203 | 160 | - | - |
| 06:50 | U6 | 885 | 196 | 203 | 161 | - | - |
| 07:12 | E2b | 909 | 199 | 220 | 162 | 216 | 11 |
| 07:27 | U7 | 951 | 199 | 220 | 164 | 222 | - |
| 08:20 | E3 + U10b | 1015 | 205 | 235 | 166 | 238 | 11 |
| 09:08 | U8 (last coding package) | 1068 | 212 | 235 | 168 | 238 | 11 |
| 11:29 | F-2 | 1068 | 241 | 250 | 170 (Mathlib tests included) | 241 | 11 |
| 14:26 | F-3 | 1069 | 283 | 250 | 171 | 245 | 11 |
| 16:06 | F-4 | 1069 | 345 | 257 | 171 | 245 | - |
| 18:25 | F (`4584f34`) | **1071** | **380** | **257** | **173** | **253** | - |
| final (R, `b80fc55`) | | **1071** | **380** | **257** | **173** | **253** | **11** |

All counts are "passed, 0 failed" (pty: `OK`). The QA passes ran the same suites with a throwaway `HOME`
in Q (unit 1069, stub 345, engine-unit 257, engine 244: FINDINGS §8).

**Size.**

| Measure | Value |
|---|---|
| `dist/IDEIL.app` as installed by the QA passes (`du`, bundle-app tail) | 353–354 MB (PASS-2, PASS-3, PASS-4, FINDINGS); round 2: 177 MB. Final: **354 MB** (`Contents/MacOS/IDEIL` 190 MB, `ideil-engine` 181 MB) |
| `dist/IDEIL-0.0.1-arm64.dmg` | **109 MB** (113,916,757 bytes, UDZO; round 2: 55 MB) |
| Lean source (`wc -l` over tracked files) | `Ideil/` 110 files 27,331 lines, `IdeilGui/` 10 / 1,394, `IdeilSys/` 4 / 345, `IdeilNative/` 6 / 862, `LeanTests/` 15 / 6,902, root modules 987 (round 2: 15,936 / 796 / 345 / 862 / 2,562) |
| C / Objective-C | 965 / 226 lines in 16 files (section a) |
| Language bar | Lean 96.6 %, C 2.8 %, Objective-C 0.6 % (section a) |

## (g) Product decisions to review

Every place where round 3 departed from `docs/PLAN-3.md`, from the round-2 behaviour, or from a
VS Code default, and where the decision file says it chose. Values are as the code and decision
files stand after F (`4584f34`).

### Engine and kernel

| Decision | Now | Alternative |
|---|---|---|
| Default engine | `supervised` in both shells (`Launch.defaultEngine`; `--engine` / `IDEIL_ENGINE` override, an empty value counts as unset). If the worker cannot start, the tab falls back to `embedded` with one message and later tabs do not retry ([E4b](decisions/WP3-E4b-supervised-default.md)) | `embedded` as before (in-process, no respawn cost, but leaks ~0.4 GB / 3 GB per header change); or supervised only for Mathlib projects |
| Worker per document | every `openDoc` on a worker that already has a document respawns it (tab switch, project rebuild), and so does an import change in the header (`IDEIL_WORKER_RESPAWN_ON_HEADER`, default on; comment or whitespace edits do not count). On Mathlib each respawn re-imports (~3 GB, a few seconds) ([E4a](decisions/WP3-E4a-worker.md), [F3](decisions/WP3-F3-fixes.md), QA6-514 in [F5](decisions/WP3-F5-fixes.md)) | keep one worker per open tab, or a pool keyed by header (memory against switch time); see next steps |
| Worker RSS watchdog | baseline = the worker's RSS at its first idle poll with a document and no request (in practice after the on-open check); respawn when idle, no request pending, and `rss > min(baseline + IDEIL_WORKER_GROWTH_MB, IDEIL_WORKER_MAX_RSS_MB)`, with growth default 2048 MB and the cap default 60 % of `hw.memsize` (14 745 MB on this Mac); a cap below the baseline allows only the growth. Never within 5 s of a spawn (`IDEIL_WORKER_GRACE_MS`), at most once per 60 s (`IDEIL_WORKER_RESPAWN_GAP_MS`), polled every 3 s (`IDEIL_WORKER_RSS_POLL_MS`, 0 disables). Replaces E4a's flat 4096 MB cap, which killed every Mathlib worker ([F2](decisions/WP3-F2-fixes.md)) | a fixed absolute cap; growth only, with no hard cap; or no automatic respawn (Ctrl-R only) |
| Stuck worker | respawn when the worker reports idle, no request is pending, it used at least 80 % of a core over the last two polls, and the last `update` went out at least `IDEIL_WORKER_STUCK_MS` (5000) ago. Note `worker restarted (previous elaboration did not stop)`. Fires 5.5 to 7.5 s after the edit, so a deleted runaway `#eval` stops by itself ([F2](decisions/WP3-F2-fixes.md)) | ask before killing; or only Ctrl-R |
| Worker not responding | after `IDEIL_WORKER_HELLO_MS` (10 000) with no `hello`, or a supervised engine still being created 10 s after its op started: status `supervised ○ (worker not responding: a macOS permission prompt may be open)` and one message ([F4](decisions/WP3-F4-fixes.md)) | a longer delay; or a modal dialog |
| Dead worker | restarts once by itself after `autoRestartDelayMs`, re-armed only after a clean idle; a worker that dies on every replay stays `✗` until Ctrl-R (same as external) ([E4b](decisions/WP3-E4b-supervised-default.md)) | retry with backoff; or fall back to embedded |
| Guards under supervised | no import cap and no `#eval` `warn` message (the worker is killable); the line guard (`IDEIL_EMBEDDED_MAX_LINES`) and an explicit `IDEIL_EVAL_GUARD=external` still apply; the import cap stays for embedded tabs ([E4b](decisions/WP3-E4b-supervised-default.md)) | keep the line guard off too, since a worker OOM no longer takes the editor down |
| Kernel check through the engine | the lean4lean route, the on-open check and the `kernel:` badge run for every engine except `external` (they were embedded-only); `IDEIL_WORKER_KERNEL_TIMEOUT_MS` 600 000; an answer lost to a respawn is re-run on the next quiet poll, at most twice per document, then `n/a` ([E4b](decisions/WP3-E4b-supervised-default.md), [F2](decisions/WP3-F2-fixes.md)) | on-save check only; or a shorter kernel timeout |
| Foreign toolchain | a workspace whose `lean-toolchain` differs from IDEIL's uses the external engine for `embedded` and `supervised` alike, with a message and `external ✓ [v4.34.1]` ([F-A](decisions/WP3-FA-fixes.md)) | refuse to open; or build a worker per toolchain |
| Declined check | only `rejected` is a kernel failure (`✗`); `declined` (sorry, or an axiom the checker will not take) leaves the declaration's own mark (`?`) ([F5](decisions/WP3-F5-fixes.md)) | show declined as its own mark |
| Dependent sorry | when the file has an errored declaration, a `sorry` status that only comes from `sorryAx` in the axioms (no `declaration uses 'sorry'`) is shown `ok`; with no error in the file a transitive `sorryAx` stays `?` (QA6-212, [F2](decisions/WP3-F2-fixes.md)) | always `?` for any `sorryAx` |
| Declaration marks | always on (not behind `ChromePrefs`), in the gutter's leading cell: `✗` > `?` > `!` > `⟳` > `✓✓` (accomplished and kernel-verified) > `✓`; a plain `ok` def the kernel did not check has no mark; `✓` in `chrome.success` (#89D185), no separate slot; the mark clears when the body is edited ([U8](decisions/WP3-U8-chrome.md)) | gate with the chrome; a mark on every `ok` def; a `declProved` slot |
| Audit semantics | Challenge declarations are matched by name in the Solution; types compared as printed text; **definitions compared by type only** (real Comparator also pins values); allowed axioms `propext`, `Classical.choice`, `Quot.sound` (`sorryAx` counts as a sorry); "main" = the Challenge's last theorem; a Solution `axiom` fails the audit even if unused. A file not fully elaborated gives `✗ Audit incomplete: <reason>` (waits for the progress bar to clear, gives up after 60 s per file) instead of a verdict. The active tab is audited first. No pair: a message, no quick pick ([U7](decisions/WP3-U7-diff-audit.md), [F3](decisions/WP3-F3-fixes.md), [F5](decisions/WP3-F5-fixes.md)) | compare definition values; a configurable axiom list; a quick pick when no pair is found |

### macOS app and keys

| Decision | Now | Alternative |
|---|---|---|
| macOS minimum | 26.0 (`LSMinimumSystemVersion`, `-mmacosx-version-min=26.0`): F-A links Homebrew's static `libraylib.a`, built for 26.0, so the app has no `Contents/Frameworks/` ([U3](decisions/WP3-U3-mac-menus.md), [F-A](decisions/WP3-FA-fixes.md)) | build raylib from source for a lower floor (e.g. 14) |
| Single binary | U3b was needed: `CFBundleExecutable = IDEIL` is the GUI, the launcher became `c/ideil_gui_cocoa.m`, called before the Lean thread starts, and `mac/launcher.m` is gone. The exec'ing launcher left document launches with no menu bar ([U3](decisions/WP3-U3-mac-menus.md)) | keep the launcher (fails `mac-menu-check.sh`) |
| Menu key equivalents | a menu item fired by its key equivalent is turned back into the key it shows (`Menu.eventOf`), so prompts, chords, the find bar and the terminal see a key; a mouse choice is `AppMsg.command`, which closes overlays first. During the quit or close prompt, Quit or Close Tab from the menu confirms. U3's plan to have the command menus not consume keys did not hold in AppKit ([F1](decisions/WP3-F1-fixes.md), [U3](decisions/WP3-U3-mac-menus.md)) | menu commands for key equivalents too (breaks Cmd-V in inputs and Cmd-K chords) |
| Cmd-H | macOS Hide (HIG). Replace moved to `Ctrl-Alt-F`, shown `Cmd-Alt-F`; a real `Ctrl-H` still opens Replace in the GUI ([F-A](decisions/WP3-FA-fixes.md), [U3](decisions/WP3-U3-mac-menus.md)) | Cmd-H = Replace as on VS Code for Linux/Windows; Cmd-Alt-F only |
| macOS-owned keys | Cmd-for-Ctrl display skips `Ctrl-H`, `Ctrl-Space` (completion) and `Ctrl-Tab`; the terminal toggle is `Ctrl-\`` in the GUI (Cmd-\` cycles windows) and `Alt-\`` in both shells ([F-A](decisions/WP3-FA-fixes.md), [T3](decisions/WP3-T3-terminal-panel.md)) | rebind completion to a free Cmd chord |
| Alt-Enter | Quick Fix (code actions). It was Replace All; Replace All still runs while the find bar's replace row is open. GUI `Ctrl-.` / `Cmd-.` ([E3](decisions/WP3-E3-code-actions.md)) | Ctrl-. only, with Alt-Enter kept for Replace All |
| Alt-\` dead key | Alt-\` kept. The composed character is undone in Lean, and a backtick typed on purpose right after an odd number of Alt-\` is dropped ([F1](decisions/WP3-F1-fixes.md), [F2](decisions/WP3-F2-fixes.md)) | drop Alt-\` from the GUI and keep Ctrl-\` only |
| Menu contents | IDEIL, File, Edit, View, Go, Window. Not in the menus: Open Recent, Close Other Tabs, Copy Path, `File: Revert File` (palette only; the menu tests pin the layout); Edit items are always enabled (no `validateMenuItem:`) ([U2](decisions/WP3-U2-context-menus.md), [U3](decisions/WP3-U3-mac-menus.md), [F5](decisions/WP3-F5-fixes.md)) | add them (one line each in `IdeilGui/Menu.lean`) |
| Code signing | ad hoc by default; `bundle-app.sh` takes `IDEIL_SIGN_IDENTITY` (or `CODESIGN_IDENTITY`); there is no identity on this machine ([F1](decisions/WP3-F1-fixes.md)) | sign with a Developer ID (next steps) |
| Quit | kills every descendant of the app (`pgrep -P`, collected before the engine shutdown), so blocked `lake` / `git` children die too; asks when a terminal command runs (an idle shell does not count); Ctrl-S in the quit prompt saves all and keeps the app open ([F5](decisions/WP3-F5-fixes.md), [F1](decisions/WP3-F1-fixes.md), [F-A](decisions/WP3-FA-fixes.md)) | quit after a successful Save All |
| GUI idle | frames are drawn only when something changed; otherwise the main thread waits up to 100 ms for a Cocoa event (16 ms for 500 ms after a frame). Idle CPU 22 % → 0.7 % ([F2](decisions/WP3-F2-fixes.md)) | always 60 fps |

### Layout, chrome, theme

| Decision | Now | Alternative |
|---|---|---|
| Chrome defaults | breadcrumbs, tab `×`, indent guides, status items, Outline section, infoview and panel buttons: GUI on, TUI off; `IDEIL_CHROME=on\|off` wins over `config`'s `chrome`; no per-part toggles. Command bar: GUI on; TUI only with `IDEIL_CHROME=on` at 100+ columns; `IDEIL_COMMAND_BAR=on\|off` wins ([U8](decisions/WP3-U8-chrome.md), [U9](decisions/WP3-U9-boundaries-commandbar.md)) | on in the TUI at 120+ columns; per-part palette toggles |
| Config persistence | `~/.config/ideil/config` (`IDEIL_CONFIG=path\|off`): `sidebarWidth`, `infoWidth`, `panelRows`, `sidebar`, `infoview`, `chrome`; saved once a change has held for 2 s, and at quit; values clamped on load (sidebar 10..200, infoview 20..300, panel 3..100); an auto-shown infoview is not saved as "on"; test binaries never touch it ([U9](decisions/WP3-U9-boundaries-commandbar.md), [F4](decisions/WP3-F4-fixes.md), [F5](decisions/WP3-F5-fixes.md)) | `~/Library/Application Support/IDEIL` on macOS; per workspace |
| Border reset | a double click on a border resets it: sidebar 28, infoview 40, panel default ([U9](decisions/WP3-U9-boundaries-commandbar.md)) | reset to the last saved value |
| Rounded corners | lifted tab, command-bar box, popups, quick pick, context menu and Key Reference are rounded (6 px); the panes have no rounded outer frame (square cell backgrounds showed in its corners) ([U9](decisions/WP3-U9-boundaries-commandbar.md), [F5](decisions/WP3-F5-fixes.md)) | inset rounded panes with margins |
| Theme default and presets | the shell's Dark+ (GUI: Dark+ with the VS Code chrome overlay; a terminal without 256 colours: Dark 16); presets Dark+, Dark 16, Light+, Custom (`theme.conf`); file `~/.config/ideil/theme.conf`, `IDEIL_THEME=path\|light\|dark\|off`; nothing is written without Save; a `theme.conf` line with any bad word is ignored whole and reported at launch ([U10a](decisions/WP3-U10a-theme-data.md), [F4](decisions/WP3-F4-fixes.md)) | follow the macOS light/dark appearance |
| Theme editor saves | `[Save]` / Ctrl-S on the Color Theme tab writes the `IDEIL_THEME` path, else `theme.conf`, **even with `IDEIL_THEME=off`**; the first edit renames the spec `<name> (edited)`; no Save As ([U10b](decisions/WP3-U10b-theme-editor.md), [F4](decisions/WP3-F4-fixes.md)) | respect `off`; Save As to a named file |
| Theme tab hides the infoview | the infoview is dropped while the Color Theme tab is active (a layout override; the preference is kept); the panel stays (it is recoloured live). The sample's 16 lines win over the mini infoview ([F4](decisions/WP3-F4-fixes.md)) | hide the panel too; or let the sample shrink |
| Diff tabs drop the infoview | as the theme tab, with F9 saying `The infoview is hidden on diff tabs`; diff tabs have no syntax colours and close on Esc ([F5](decisions/WP3-F5-fixes.md), [U7](decisions/WP3-U7-diff-audit.md)) | keep the infoview |
| Infoview minimum editor | the infoview gives up width (down to 20) so the editor keeps 30 columns; the brief said 40 ([F2](decisions/WP3-F2-fixes.md)) | 40 columns |
| Error lens | on by default in both shells: the first line of the most severe diagnostic, italic, two cells after the text; `IDEIL_ERROR_LENS=off`, palette "View: Toggle Error Lens" (not saved to `config`) ([U4](decisions/WP3-U4-progress-lens.md)) | off by default; persisted toggle |
| Progress colour | orange `#E09030` `▎` from the progress line down (VS Code's progress is blue `#0E70C0`); a `theme.conf` saved before U4 keeps its blue ([U4](decisions/WP3-U4-progress-lens.md)) | VS Code blue |
| Lightbulb | `✦` in the GUI, `*` in the TUI (no colour emoji in the font); takes the marker cell over `I`, progress and git; `E` / `W` keep it ([E3](decisions/WP3-E3-code-actions.md), [F3](decisions/WP3-F3-fixes.md)) | a separate lightbulb column |

### Editing, files, git, terminal

| Decision | Now | Alternative |
|---|---|---|
| References / rename | file-local, and they now say so: `N references in this file`, `Renamed N occurrences in this file only`, prompt `Rename in this file to …`; a job counts other `.lean` files that mention the name as a whole identifier (`K other files mention <name>: Find in Files`), read from disk ([F5](decisions/WP3-F5-fixes.md)) | project-wide rename with engine-confirmed hits (QA6-503, next steps) |
| Reload on disk change | an unmodified text tab whose mtime changed is reloaded (cursor and scroll kept where possible, **undo history dropped**); a modified one gets `<name>: file changed on disk (Revert File to reload)` once per mtime. Checked when the window regains focus (TUI), for the active tab on a switch and every 2 s, and before F5 / Git / diff / audit. New palette `File: Revert File` ([F5](decisions/WP3-F5-fixes.md)) | ask before reloading; keep undo across the reload |
| Git: Commit | commits the **active file only** (`git add -- <file>`, then `git commit -m <msg> -- <file>`); prompt `Commit message for <name> (Enter commits this file only, Esc cancels)`; chosen over a file list ([F5](decisions/WP3-F5-fixes.md)) | U6's `commit -am` (every tracked change); a checklist of changed files |
| Git integration | palette only (Commit, Stash, Refresh, Diff with HEAD); `IDEIL_GIT=off` disables; git runs with a 5 s timeout and no index lock; gutter hunks are the saved file's (stale while typing) ([U6](decisions/WP3-U6-git.md)) | live diff of the buffer; a Source Control panel |
| New File | `untitled-N.lean` (Lean mode, engine attached); Save asks for a path (relative = under the workspace root, `.lean` added); Save All skips untitled tabs; no recovery copy for them ([F5](decisions/WP3-F5-fixes.md)) | a native Save panel; recovery for untitled tabs |
| Close Others | keeps dirty tabs open and says how many, instead of asking per tab ([U2](decisions/WP3-U2-context-menus.md)) | ask per tab |
| Find in Files | literal, smart case; cap 2000 hits (a `… N+ matches, search truncated` row); skips `.lake`, `.git`, files over 2 MB, binaries and non-UTF-8; a single click on a row jumps; open buffers win over disk; undo / redo re-runs the search ([U5](decisions/WP3-U5-search.md), [F3](decisions/WP3-F3-fixes.md), [F5](decisions/WP3-F5-fixes.md)) | regex / whole word; double click like Problems |
| Recent files | the list read at launch drops temporary paths (`$TMPDIR`, `/tmp`, `/private/tmp`, `/var/folders`) and missing files ([F1](decisions/WP3-F1-fixes.md)) | keep everything |
| Completion Enter | Enter on a popup not navigated with Up/Down, whose item is exactly the typed word, inserts a newline (VS Code); Tab, or Enter after Up/Down, accepts ([F-A](decisions/WP3-FA-fixes.md)) | Enter always accepts |
| Terminal shell | `IDEIL_SHELL`, else `$SHELL`, else `/bin/zsh`, as a login shell (`-l`; `IDEIL_SHELL_ARGS` overrides); `TERM=xterm-256color`, `COLORTERM=truecolor`, `IDEIL=1`, inherited `TERM_PROGRAM*` / `TERM_SESSION_ID` dropped; one shell; scrollback 2000 lines; cwd = the tree root, else the active file's directory ([T3](decisions/WP3-T3-terminal-panel.md)) | non-login shell; several terminals |
| Terminal mouse | no mouse reporting to programs; in the alternate screen the wheel sends 3 × Up/Down; terminal selection is a stream selection copied with Cmd-C ([T3](decisions/WP3-T3-terminal-panel.md), [F1](decisions/WP3-F1-fixes.md)) | xterm mouse modes (1000/1006) |
| Bracketed paste | a `CSI 201~` inside pasted text is stripped, so a paste cannot end itself and inject keys ([T1](decisions/WP3-T1-pty.md)) | none (keep as is) |

## (h) Open bugs and known limits

State of [`docs/qa/BUGS.md`](qa/BUGS.md) after F (`4584f34`). **No P0 or P1 is open.** Open rows:

| ID | Sev | Title | State / why |
|---|---|---|---|
| QA6-102 | P2 | The terminal and the engine hang on `~/Documents` behind a macOS privacy prompt | open, mitigated. The prompt belongs to macOS and only the user can answer it. Since F-4, after 10 s (`IDEIL_WORKER_HELLO_MS`) the status reads `supervised ○ (worker not responding: a macOS permission prompt may be open)` and a one-shot message appears (Q saw it from 11 s on). The long label pushes `kernel` / `check` off the status bar. See the paragraph below |
| QA6-503 | P2 | Rename and Find References are file-local | the minimum fix is in (F): messages say `in this file` and count the other `.lean` files that mention the name (`1 other file mentions double: Find in Files`); the prompt is `Rename in this file to …`. **Project-wide, engine-confirmed rename and references are still open** ([WP3-F5-fixes](decisions/WP3-F5-fixes.md)) |
| QA6-514 | P3 | Going back to an unedited tab re-elaborates it from line 1 (~10 s on Rokicki) | deferred (F). A tab switch starts a new worker for the active file by design (supervised = one document per worker); keeping an elaborated snapshot per tab is an engine change |
| QA6-120 | P3 | Ctrl-Cmd-F opens Find instead of full screen | open, documented in the row. The GUI folds Ctrl and Cmd into one modifier bit (`IdeilGui.Keys`, bit 24), so Ctrl-Cmd-F is Cmd-F; telling them apart needs a new key bit through `c/ideil_gui.c` and the key map. The View menu shows an `Enter Full Screen` item (Q; AppKit adds it to a menu titled View, it is not in `IdeilGui/Menu.lean`) |
| QA2-09 | P3 | An external-engine panic fills the 3 message rows with the backtrace | open since round 1's QA round 2 |
| QA3-01 | P3 | The Ctrl-E build counter counts warnings and infos (`build 3/3` next to `1 error`) | open (no status in the row) |
| QA3-02 | P3 | The Build panel on a Mathlib project is mostly Lake's module-system warnings | open (no status in the row; Lean/Lake behaviour that IDEIL could filter or fold) |
| QA6-209 | P3 | Infoview `‖` (pause) does nothing when clicked with the editor focused | not reproduced in QA-3, QA-4 and Q (three times); F-2's test is kept |
| QA6-518 | P3 | `tests/engine/fixtures/docdecl.diags.expected` missing | fixed (orchestrator, df85acd: empty expected file committed; found by R): `run.sh` prints three `sed: … No such file` lines and compares the `docdecl.diags` outputs against nothing; passes only because the fixture has no diagnostics |
| QA6-519 | P2 | Shift-F10 does nothing in Terminal.app | fixed (F-V): `ESC [25~`..`[34~` decode as Shift-F5..F12; real Terminal.app window opens the menu |
| QA6-520 | P2 | The watchdog replaced the worker after the first `exact?` on Mathlib, so it ran twice | fixed (F-V): growth is measured from the first idle poll after any update or request; idle growth, the stuck rule and the hard cap stay. Real GUI: one worker through `exact?` (5559 → 7631 MB) |
| QA6-521 | P3 | Quick open misses files created after launch, even after F5 | fixed (F-V): F5 / Sidebar: Refresh rescans; a first save joins the list |
| QA6-522 | P3 | No code action on `sorry` | fixed (F-V): `Try exact? here` (runs `exact?` when chosen, 30 s bound; `exact? found nothing` otherwise) |
| QA6-523 | P3 | Hover boxes show markdown escapes (`\(`…`\)`) | fixed (F-V): `Hover.unescapeMd` outside code spans |
| QA6-512 | P3 | A local variable's context menu has no symbol items (GUI) | not reproduced by F (TUI, embedded and supervised, chrome on and off; the GUI uses the same `RunMenu.textMenu`) |

That is **6 open rows** (1 × P2, 5 × P3; QA6-517 and QA6-518 were filed by R and are fixed; QA6-519..523 were filed by V and fixed by F-V), **1 partly open** (QA6-503's project-wide part) and **2 not
reproduced**.

Older rows that the round-2 report listed as open:

| ID | Round-2 state | Now |
|---|---|---|
| QA1-02 (P0) | partial | fixed in WP3-E4b: the default engine is supervised, so an overflow or an OOM kill ends the worker, not the editor (`supervised ✗`, one automatic restart, unsaved edits stay) |
| QA1-06 (P1) | partial | fixed in WP3-E4b: a runaway `#eval` runs in the worker; Ctrl-R kills it |
| QA5-17 (P2) | mitigated | fixed in WP3-E4b: the worker respawns on every header change, tab switch and restart, which frees the imported environment (parent flat at 49 / 66–75 MB in the measurements above) |
| QA2-10 (P2) | open | fixed in F-A with QA6-A11: a foreign toolchain uses the external engine for embedded and supervised |
| QA2-07 (P2) | fixed by P8, row stale | fixed (row updated in round 2) |
| QA2-09, QA3-01, QA3-02 (P3) | open | still open (table above) |

QA6 rows by pass (the rows as they stand in BUGS.md now):

| Pass | Found | Fixed | Not reproduced | Open |
|---|---|---|---|---|
| A (`60d9bb7`) | 14 | 14 (F-A) | 0 | 0 |
| 1 (`2a48c1c`) | 22 | 20 (18 in F-1; 111 and 112 in F) | 0 | 2 (102, 120) |
| 2 (`e7d5e25`) | 22 | 21 (F-2; 214 in F-3; 211 regressed in Q, fixed again in F with 501) | 1 (209) | 0 |
| 3 (`e5e247e`) | 10 | 10 (F-3) | 0 | 0 |
| 4 (`84fa1a2`) | 18 | 18 (F-4) | 0 | 0 |
| 5 = Q (`7a2700f`) | 16 | 14 (F; 503 as the minimum fix) | 1 (512) | 1 (514, deferred) + 503's project-wide part |
| **Total** | **102** | **97** | **2** | **3** (+ 1 partial) |

Severity of what was found: 10 × P1 (A: 4, 1: 1, 2: 1, 3: 2, 5: 2), all fixed.

**The macOS Documents privacy prompt (QA6-102).** macOS (TCC) asks once per app identity before a process
reads `~/Documents`, `~/Desktop`, `~/Downloads`, removable volumes or network shares: "“IDEIL” would like to
access files in your Documents folder". IDEIL's own children count as IDEIL: the shell in the terminal panel,
and `lake setup-file` / `lake env` with their `git remote get-url origin` children, which the supervised
engine runs before it starts a worker. Until the prompt is answered, the read waits inside `open()` (`sample`:
`__fts_open → __open_nocancel`), so `ls ~/Documents` in the terminal looks hung and, for a project
under `~/Documents` (or a copy whose `.lake` is a symlink into it), no worker starts and the file never
elaborates. The prompt is drawn by UserNotificationCenter, sometimes on another display or behind other
windows, and IDEIL did not open it. In QA-4 this blocked the Mathlib worker for over 3 minutes with only
`supervised ○` on the status bar (the audit ended `Audit incomplete: engine answered nothing…`, correctly no
✓). Since F-4, a worker that has not said `hello` within `IDEIL_WORKER_HELLO_MS` (default 10,000 ms; also when
the supervised engine is still being created) changes the label to `supervised ○ (worker not responding: a
macOS permission prompt may be open)` and shows the message once. Q saw `supervised ⟳` at 6 and 9 s and the
hint from 11 s on. Before F, quitting left the blocked `lake` / `git` children orphaned (QA6-509); F now kills
the app's descendants on quit. **Workaround:** answer the prompt (Allow), or grant IDEIL under System
Settings > Privacy & Security > Files and Folders, which lists the grant afterwards. Ctrl-C ends a terminal
command that is waiting. Projects kept outside the protected folders (e.g. `~/src`, `/tmp` copies with a
real `.lake`) never trigger it. **Why it comes back:** the grant belongs to the code signature.
`bundle-app.sh` signs ad hoc (`codesign --sign -`) and every build has a new cdhash, so every reinstall asks
again (QA-1, QA-4 and Q all hit it right after `bundle-app.sh --install`). A stable signing identity (a
code-signing certificate made in Keychain Access, as [`MAC-APP.md`](MAC-APP.md) describes, or a Developer
ID) gives every build the same designated requirement, so the grant would carry over to the next build
instead of being asked again. `IDEIL_SIGN_IDENTITY="IDEIL Dev" bash scripts/bundle-app.sh --install` (or
`CODESIGN_IDENTITY`) uses one, but this machine has none (`security find-identity -v -p codesigning`), so
the default stays ad hoc and **the persisted grant has not been observed**. The prompt has been left
unanswered on purpose since QA-1 (it is the user's permission decision), so IDEIL's behaviour after a grant
has not been observed either.

Known limits (decision and status files; not filed as bugs):

- Rename / references: project-wide is not done (QA6-503); the other-files mention count reads the
  files on disk, so a modified open tab is counted from its saved text ([WP3-F5](decisions/WP3-F5-fixes.md)).
- Every tab switch, header edit and Ctrl-R starts a new worker and re-imports (≈ 2 s on Rokicki, more on
  `import Mathlib` files at 5–7 GB); an audit that switches tabs pays for it (QA6-514, [WP3-F3](decisions/WP3-F3-fixes.md)).
- A worker that dies on every replay (deep recursion) restarts once, then stays `✗` until Ctrl-R
  ([WP3-E4b](decisions/WP3-E4b-supervised-default.md)).
- GUI glyphs: colour emoji stay `?` (QA6-A01 row); `ᶠ` (U+1DA0) draws `?`, `ℝ ℂ ℕ` draw small ([WP3-F3](decisions/WP3-F3-fixes.md)); `⌖` is small.
- Code actions: the lightbulb is not drawn where the marker cell holds a diagnostic (the status part
  `N fixes (Cmd-.)` is the reliable hint); `exact?` / `simp?` answer empty while the command elaborates
  ([WP3-E3](decisions/WP3-E3-code-actions.md)).
- Goal hover may describe the new goals' term when the goals are stale ([WP3-E2b](decisions/WP3-E2b-goal-hover.md)).
- macOS app: one window per process; a document sent to a running copy is ignored (a second `open -n`
  starts a second copy); Edit menu items are always enabled ([WP3-U3](decisions/WP3-U3-mac-menus.md)).
- Chrome: the outline has no keyboard focus; an empty symbol answer is asked again every 3 s while shown
  ([WP3-U8](decisions/WP3-U8-chrome.md)).
- The panel's open / closed state is not saved in `~/.config/ideil/config`; `chrome = off` in that file is
  stored but not applied (PASS-4 §2).
- Right-click on the breadcrumbs does nothing (Q, not filed); `Reveal in Sidebar` is offered on items that are
  already in the sidebar (PASS-1 §3, FINDINGS §7).
- The `–` / `+` before `⊢` or a hypothesis is Lean's goal diff and has no legend or hover (PASS-2 §5).

### Known limits (from the decision files)

- Engine: each supervised tab switch and header import change respawns the worker and
  re-imports (by design; [E4a](decisions/WP3-E4a-worker.md), [F3](decisions/WP3-F3-fixes.md));
  `kernelCheck` / `verify` answer nothing while the worker is busy, so the bridge only asks when
  idle ([E4b](decisions/WP3-E4b-supervised-default.md)); `--export` stays embedded (it needs the
  environment, which never crosses the pipe).
- The supervised CLI worker gets no `--interp`, like the CLI's embedded engine; the editor's
  does ([E4a](decisions/WP3-E4a-worker.md)).
- Generated instance names carry the document URI outside a package (`_external:file://…`);
  the CLI prints `$URI`, the Comparator cuts it ([E1a](decisions/WP3-E1a-decl-status.md),
  [U7](decisions/WP3-U7-diff-audit.md)).
- Declaration marks sit on the start line and disappear while the declaration's body is edited,
  until the next status ([U8](decisions/WP3-U8-chrome.md)).
- Code actions work only on the cursor line; `exact?` waits for its command to finish
  elaborating ([E3](decisions/WP3-E3-code-actions.md)).
- Comparator: one Challenge/Solution pair per workspace; definitions compared by type; the
  audit needs the embedded or supervised engine and cannot audit a read-only tab
  ([U7](decisions/WP3-U7-diff-audit.md)).
- Diff tabs: one buffer (right side) with aligned rows; no syntax colours; positional above the
  LCS cap ([U7](decisions/WP3-U7-diff-audit.md)).
- GUI keys: Ctrl and Cmd share one modifier bit (Ctrl-Cmd-F is Cmd-F, QA6-120); a chord
  released within one frame loses its modifier ([QA0](decisions/WP3-QA0-tooling.md),
  [F-A](decisions/WP3-FA-fixes.md)); a pending grave dead key can swallow the next non-text key
  (F9 right after Alt-\`) ([F2](decisions/WP3-F2-fixes.md)).
- GUI glyphs: colour emoji and `.ttc` fonts are not loaded; `ᶠ` is `?`; letterlike symbols are
  scaled fallbacks ([F-A](decisions/WP3-FA-fixes.md), [F3](decisions/WP3-F3-fixes.md)).
- macOS: the app needs macOS 26; it is signed ad hoc, so the privacy prompts come back after a
  rebuild; a document opened on a running instance is ignored
  ([U3](decisions/WP3-U3-mac-menus.md), [F1](decisions/WP3-F1-fixes.md)).
- Terminal: one shell; no mouse reporting; scrollback 2000 lines; SU and DL do not feed
  scrollback; combining marks are dropped (`e` + U+0301 shows `e`); G1–G3 and SO/SI are ignored
  ([T2](decisions/WP3-T2-vt.md), [T3](decisions/WP3-T3-terminal-panel.md)). Throughput: 1 MB
  through `Vt.feed` in ~63 ms; `yes | head -200000` in the GUI 0.24 s
  ([T2](decisions/WP3-T2-vt.md), [F1](decisions/WP3-F1-fixes.md)).
- Lossy key round trips through the pty (Ctrl-H/I/J/M are Backspace/Tab/Enter, Ctrl-Backspace
  is Backspace, Alt + non-ASCII is Esc + key) ([T1](decisions/WP3-T1-pty.md)).
- Git: the GUI gets no focus events, so window activation does not refresh git (the 2 s disk
  poll and F5 / save do); hunks show the saved file ([U6](decisions/WP3-U6-git.md),
  [F5](decisions/WP3-F5-fixes.md)).
- Reloading a file changed on disk drops its undo history; the mtime is the only signal (size is
  not compared) ([F5](decisions/WP3-F5-fixes.md)).
- Find in Files: literal only, 2000-hit cap, files over 2 MB skipped
  ([U5](decisions/WP3-U5-search.md)).
- References / rename: file-local; the other-file count reads files on disk
  ([F5](decisions/WP3-F5-fixes.md)).
- Theme editor: at 100 × 24 with the sidebar there is no room for the sample (list only, compact
  picker); the 16-colour TUI shows edited colours quantised ([F4](decisions/WP3-F4-fixes.md),
  `status/WP3-U10b.md`).
- Outline: mouse only (Ctrl-T is the keyboard way) ([U8](decisions/WP3-U8-chrome.md)).
- Soft wrap, multi-cursor and session restore are not implemented (not chosen in
  [PLAN-3](PLAN-3.md)); the minimap and the activity-bar icon strip were dropped by the user.

## (i) How to run and verify

```sh
cd ~/Documents/GitHub/IDEIL && source scripts/env.sh       # in every shell
bash scripts/qa.sh                  # build, unit, gui stub, gui-test-home (HOME leak), purity, engine-unit,
                                    # abbrev-sync, full pty incl. stress; one PASS/FAIL line
bash scripts/qa.sh --quick          # same without tests/pty/test_stress.py
IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash scripts/qa.sh   # pty incl. the Mathlib tests
IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash tests/engine/run.sh   # 3 engines + watchdog.sh + Mathlib targets
bash tests/kernel/run.sh            # con-leche / lean4lean routes, also under supervised
bash scripts/gui-smoke.sh           # raylib app under tests/gui/qa_smoke.txt (IDEIL_GUI_SCRIPT), close + confirm
bash scripts/gui-regress.sh         # QA6-A12 / A01 / 214 / U11 scripts with pixel checks + tests/gui/idle_cpu.sh
bash scripts/gui-drive.sh tests/gui/goal_hover.txt tests/fixtures/goalhover.lean   # any step script, prints PNGs
GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/f4_theme.txt tests/fixtures/theme_sample.lean
bash scripts/mac-menu-check.sh      # real menu bar: menus, View > Toggle Sidebar, File > Save, IDEIL > Quit
bash tests/gui/mac_qa6_a04_a08.sh   # real input (needs Accessibility): 65 typed chars saved, F12 writes no PNG
bash scripts/mac-smoke.sh           # environment ... mathlib-check; exit code = number of FAILs
bash scripts/mathlib-check.sh --reuse-preflight
bash scripts/home-leak-check.sh ./.lake/build/bin/ideil-gui-test   # fails if a test exe writes into HOME
bash scripts/purity-check.sh
bash scripts/bundle-app.sh --test --dmg --install   # dist/IDEIL.app, dist/IDEIL-0.0.1-arm64.dmg, /Applications/IDEIL.app
IDEIL_SIGN_IDENTITY="IDEIL Dev" bash scripts/bundle-app.sh --install   # stable signature (keeps privacy grants)
./.lake/build/bin/ideil a.lean b.lean            # terminal; IDEIL_CHROME=on for the VS Code chrome
open -a IDEIL tests/fixtures/lakeproj/Lakeproj/B.lean    # the app (or Finder > Open With)
```

Real-input driving (QA passes; the terminal needs Accessibility and Screen Recording, [`QA-GUI.md`](QA-GUI.md)):

```sh
open -n --env IDEIL_RECOVERY=off --env IDEIL_CONFIG=off --env IDEIL_RECENT=off -a /Applications/IDEIL.app /tmp/p/ok.lean
D="bash scripts/mac-drive.sh"; export IDEIL_PID=$($D pid)   # pin the instance you launched
$D activate; $D key s cmd; $D type 'abc'; $D clickcell 70 10; $D menu View 'Toggle Sidebar'
$D shot /tmp/w.png                  # screencapture -l of the IDEIL window (= scripts/mac-window-shot.sh)
node tests/harness/cli.mjs start --cols 120 --rows 40 -- ./.lake/build/bin/ideil x.lean   # TUI harness (H)
```

Environment knobs read by the product (`Ideil/`, `IdeilGui/`, `Main.lean`, `c/`); **bold** = new in round 3
or a changed default:

| Variable | Default | Effect | Read in |
|---|---|---|---|
| `IDEIL_ENGINE` | **`supervised`** (was `embedded`) | `supervised` \| `embedded` \| `external` \| `off`; empty = the default. Supervised falls back to embedded (with a message) when the worker cannot start | `UI/Launch.lean` |
| `IDEIL_EVAL_GUARD` | `warn` | `warn`: embedded warns once about `#eval` (**supervised says nothing**: Ctrl-R kills the worker); `external`: files with `#eval` use the external engine; `off` | `UI/EngineBridge.lean` |
| `IDEIL_EMBEDDED_MAX_LINES` | 10000 | larger files use the external engine (embedded and supervised); `0` = no limit | `EngineBridge.guardEngine` |
| `IDEIL_EMBEDDED_MAX_IMPORTS` | 4 | header imports per process before tabs move to external; **embedded only now**; `0` = no limit | `EngineBridge.maxImports` |
| **`IDEIL_WORKER_EXE`** | unset | path of the worker; else `ideil-engine` next to the program, else on `PATH` | `Engine/Supervised.lean` |
| **`IDEIL_WORKER_HELLO_MS`** | 10000 | a worker silent this long after its spawn is reported `worker not responding: a macOS permission prompt may be open` (QA6-102) | `Supervised.create` |
| **`IDEIL_WORKER_RESPAWN_ON_HEADER`** | on | `0`: no new worker on a header change | `Supervised.create` |
| **`IDEIL_WORKER_RSS_POLL_MS`** | 3000 | watchdog poll period (RSS and CPU via `ps`); `0` turns the watchdog off | `Supervised.create` |
| **`IDEIL_WORKER_GROWTH_MB`** | 2048 | an idle worker with no request in flight is replaced when it grew this much over its post-import baseline | `Supervised.WatchCfg` |
| **`IDEIL_WORKER_MAX_RSS_MB`** | 60 % of physical memory (`hw.memsize`; 14000 if unknown) | hard cap for an idle worker; a baseline above it only counts as growth | `Supervised.defaultHardMb` |
| **`IDEIL_WORKER_GRACE_MS`** | 5000 | no RSS respawn this soon after a spawn | `Supervised.WatchCfg` |
| **`IDEIL_WORKER_RESPAWN_GAP_MS`** | 60000 | at most one RSS respawn per gap | `Supervised.WatchCfg` |
| **`IDEIL_WORKER_STUCK_MS`** | 5000 | an idle worker that keeps ≥ 80 % of a core over two polls this long after the last update is replaced (deleted runaway `#eval`, QA6-208) | `Supervised.stuckDecide` |
| **`IDEIL_WORKER_KERNEL_TIMEOUT_MS`** | 600000 | bound on the worker's kernel check / lean4lean replay / export | `Supervised.create` |
| `IDEIL_KERNEL` | `cpp` | kernel route (as round 1) | `Main.lean`, `IdeilGui/Main.lean` |
| `IDEIL_CHECKER` | `con-leche` | on-save checker (as round 1) | same |
| `IDEIL_DEBOUNCE_MS` | 200 | wait after the last edit before sending the text | same |
| `IDEIL_TOOLCHAIN` | sysroot | `$IDEIL_TOOLCHAIN/bin` for the bundled checkers | `Kernel/Verify.lean` |
| `IDEIL_INTERP` | on | `off` turns off the `#eval` interpreter display (`info: interp: …`) | `Engine/Embedded.lean` |
| `IDEIL_ELAB_ASYNC` | off | `1` sets Lean's `Elab.async` | `Engine/Embedded.lean` |
| `IDEIL_INFOVIEW_AUTO` | on | `off` disables auto-show on the first goals (the pty harness sets it) | `EngineBridge` |
| `IDEIL_RECOVERY` | on | `off`: no `.ideil-recover` copies (also the 2 s periodic copy) | `UI/App.lean` |
| `IDEIL_RECENT` | `~/.config/ideil/recent` | another path, or `off` / empty; **temp paths are no longer recorded** (F-1) | `Project/Tree.lean` |
| **`IDEIL_CONFIG`** | `~/.config/ideil/config` | UI layout file (pane widths, sidebar / infoview on; clamped on load); a path, or `off` | `Project/Config.lean` |
| **`IDEIL_THEME`** | the file `~/.config/ideil/theme.conf` if present, else Dark+ | `off`: built-in Dark+, no file read; `dark` / `light`: that preset; else a theme file path (read and saved) | `Project/ThemeFile.lean` |
| **`IDEIL_CHROME`** | on in the GUI, off in the terminal (or the config's `chrome`) | `on` / `off`: breadcrumbs, tab `×`, status items, indent guides, OUTLINE, infoview and panel buttons; decl marks stay | `UI/RunBounds.lean` |
| **`IDEIL_COMMAND_BAR`** | on in the GUI; in the terminal only with `IDEIL_CHROME=on` and ≥ 100 columns | `on` / `off` | `RunBounds.barPrefs` |
| **`IDEIL_ERROR_LENS`** | on | `off`: no inline first line of the diagnostic | `UI/App.lean` |
| **`IDEIL_GIT`** | on | `off`: no git marks, branch or Git commands (`Git is off …`) | `UI/App.lean` |
| **`IDEIL_SHELL`** | `$SHELL`, else `/bin/zsh` | program of the terminal panel | `UI/App.lean` |
| **`IDEIL_SHELL_ARGS`** | `-l` (login shell) | its arguments, split on spaces (empty: none) | `UI/App.lean` |
| `IDEIL_COLORS` | from `COLORTERM` / `TERM` | `16` \| `256` \| `24` / `truecolor` | `Term/Ansi.lean` |
| `IDEIL_NO_MOUSE` | unset | `1` turns off SGR mouse and focus reporting in the terminal | `UI/App.lean` |
| `IDEIL_NO_ALT_SCREEN` | unset | `1` keeps the main screen (as round 1) | `UI/App.lean` |
| `IDEIL_GUI_SIZE` | `140x40` | window in cells | `IdeilGui/Main.lean` |
| `IDEIL_GUI_FONT` | SF Mono, then Apple Symbols, Arial Unicode (**STIX Two Math for U+1D400–1D7FF**, F-3) | a `.ttf` tried first | `IdeilGui/Main.lean` |
| `IDEIL_GUI_STDERR` | unset | `1` keeps the inherited stderr (else `$TMPDIR/ideil-gui-stderr-<pid>.log` when not a tty) | `c/ideil_gui_main.c` |

The terminal panel's shell gets `TERM=xterm-256color`, `COLORTERM=truecolor` and **`IDEIL=1`**; IDEIL's
own `IDEIL_SHELL*` settings are dropped from its environment (`UI/App.lean termEnv`).

Test and QA hooks read by the product (not for users):

| Variable | Default | Effect |
|---|---|---|
| `IDEIL_GUI_DEMO` | unset | `1`: built-in demo step script |
| **`IDEIL_GUI_SCRIPT`** | unset | a step script driving the real window (QA-0, `IdeilGui/Script.lean`; a parse error exits non-zero) |
| `IDEIL_GUI_SHOT`, `IDEIL_GUI_SHOT_MS` | unset, 6000 | write a PNG after N ms (**full window since QA-0**, was the canvas) |
| **`IDEIL_GUI_SHOT_CANVAS`** | unset | `1`: the canvas instead of the full window |
| **`IDEIL_GUI_SHOT_DIR`** | unset | directory for relative shot paths |
| `IDEIL_GUI_QUIT_MS` | 0 | quit after N ms |
| **`IDEIL_FAULT`** | unset | worker faults: `worker-exit-on-goals` (exit 3 on the first goals request), `worker-hang-hello` (sleep before `hello`) |
| **`IDEIL_FAULT_HANG_MS`** | 60000 | the `worker-hang-hello` sleep |
| **`IDEIL_WORKER_RSS_FAKE`** | unset | a file whose number replaces the worker's RSS (watchdog tests) |
| **`IDEIL_SPANS_CHECK`** | unset | `1`: check that goal spans concatenate to the pretty-printed string |
| `IDEIL_INTERP_DEBUG` | unset | print interpreter-hook errors |

Script and test-suite variables (not read by the product): `IDEIL_MATHLIB_DIR` (Mathlib project for the pty
Mathlib tests and `tests/engine/run.sh`), `IDEIL_TEST_ENGINES` (`test_engine_ui.py` default
`embedded,supervised,external`; `test_mathlib.py` default `embedded,external`), `IDEIL_QA_QUICK` (set by
`qa.sh --quick`), `IDEIL_QA_LOG_DIR` (default `.lake/qa`), `IDEIL_MONKEY_SECONDS` (stress, default 60),
`IDEIL_HARNESS_PORT`, `IDEIL_HARNESS_PORT_FILE`, `IDEIL_HARNESS_SHOTS`, `IDEIL_HARNESS_NO_BROWSER`
(harness daemon), **`IDEIL_PID`** (`mac-drive.sh`, `mac-window-shot.sh`, `mac-menu-check.sh`: which app
instance; default the newest), **`IDEIL_SIGN_IDENTITY`** (`bundle-app.sh`, same as `CODESIGN_IDENTITY`;
default ad hoc `-`), `IDEIL_RT_X` (an `Rt` unit test's own variable). Non-`IDEIL_` ones: `GUI_DRIVE_OUT`,
`GUI_DRIVE_TIMEOUT`, `GUI_DRIVE_ENV` (`gui-drive.sh`), `MAC_SMOKE_LOG` (`mac-smoke.sh`). `IDEIL_GUI_H`,
`IDEIL_PROT_RW`, `IDEIL_MAP_ANON_PRIVATE` in `c/` are C macros, not environment variables.

**Caveats:** `/tmp/ideil-preflight-mathlib` (made by `scripts/preflight.sh`) is gone after a reboot;
`mathlib-check.sh` rewrites `docs/qa/deps/shots/*.txt` (`git checkout -- docs/qa/deps` restores them). Every
`bundle-app.sh --install` with the ad-hoc signature brings back the Documents prompt (section h).

## (j) Verified by hand, and not

**With real input in the real app.** Agents had Screen Recording and Accessibility this round (granted to
Terminal by the user at 22:14 / 22:17), so every QA pass drove `/Applications/IDEIL.app`, freshly installed
from the build under test, with `scripts/mac-drive.sh`: Quartz key / mouse events, System Events
keystrokes and menu-bar clicks, a JXA wheel and press / hold helper. Every result was read from a real
`screencapture -l` window capture (`docs/qa/round4/shots/*.png`, git-ignored):

- QA-A ([PASS-A](qa/round4/PASS-A.md)): 46 GUI scenarios (37 pass) plus 24 TUI: editing, undo, clipboard
  round trips with `pbcopy` / `pbpaste`, abbreviations, find / replace, completion, F12 into Init and
  Mathlib, the tree, zoom, a resize storm, engine kill, 50k lines, the Rokicki v4.34.1 project.
- QA-1 ([PASS-1](qa/round4/PASS-1.md)): about 80 GUI checks: window sizes and full screen, every native
  menu and its key equivalent (read from AX), About, minimise, context menus in every region, the terminal
  (`ls`, `git log`, `less`, `vim`, job control, scrollback, resize storm), the infoview checklist.
- QA-2 ([PASS-2](qa/round4/PASS-2.md)): Rokicki (APFS copy with its own `.lake`) in the GUI: open, marks vs
  `lake build` on every file, kill -9, runaway `#eval`, chrome, status states, infoview hover by mouse rest.
- QA-3 ([PASS-3](qa/round4/PASS-3.md)): Find / Replace in Files on the Rokicki copy (disk edits checked with
  `git diff`), git marks, commit, stash, diff view, the Comparator audit on the real pair, code actions,
  goal hover.
- QA-4 ([PASS-4](qa/round4/PASS-4.md)): border drags (captured mid-drag with the pointer), persistence across
  restarts, command bar, theme editor and colour picker, Light+ on every pane.
- Q ([FINDINGS](qa/round4/FINDINGS.md)): 31 GUI scenarios (23 pass), the infoview checklist, the regression
  of every fixed P0–P2 row (30 held), 38 menu items.
- Package agents also used real input on their own builds: F-A (64-character `type` burst, F12 writes no
  PNG), U11 and U9 ("verified in the real app"), T3 (`ls -G`, Ctrl-C, `vim`), F-1 (Cmd-Q twice, About +
  Cmd-W, Option-` ×3), F-2 (`mac-drive.sh` on `ideil-gui`), F-3 (20 rounds of `⤢` by real clicks; Cmd-V
  of `ℝ`), and F (one real-GUI shot each for QA6-501, 502, 504 and 112, and Cmd-Q leaving no process).
  `scripts/mac-menu-check.sh` clicks the real menu bar through System Events in every acceptance run;
  `tests/gui/mac_qa6_a04_a08.sh` is real input but is run by hand only.

**Through the scripted driver or the stub only.** `IDEIL_GUI_SCRIPT` steps (`scripts/gui-drive.sh`) drive
the real raylib window with synthetic input and full-window PNGs: `gui-smoke.sh` (`qa_smoke.txt`),
`gui-regress.sh` (`qa6_a12_ctrl_b`, `qa6_a01_glyphs`, `qa6_214_nhds`, `infoview_click`, plus
`idle_cpu.sh`), and `goal_hover.txt`, `chrome.txt`, `f4_theme.txt` run by hand. The GUI stub backend
(`ideil-gui-test`, 380 checks after F) covers the key routing fixes (`F1Fixes` … `F5Fixes`), for example
Cmd-Q / Cmd-K Cmd-P after AppKit's key equivalents, the quick-pick paste, and the title text. The TUI is
covered by the pty suite and the node harness (pyte and xterm.js). F's own 16 fixes (QA6-501..516, 111,
112) were checked by F's unit / stub tests and scenarios 76 and 77, with one real shot for 4 of them. **No
QA pass has run after F**; R's regression is the first.

**By the user.** NIGHT-LOG-3 22:08: the user checked U1 on screen in `IDEIL.app` (pane lines and the
rounded active tab look right; that closed WP3-U1's open issue). The user also granted Screen Recording and
Accessibility to Terminal and asked for the Rokicki bump to v4.35.0 (done by the orchestrator, 09:08).
Nothing else in round 3 was checked by a human.

**End-of-round verification V (2026-10-26 18:55–19:20, on `4806b39`, the final build).**
[VERIFY](qa/round4/VERIFY.md): PLAN-3 Verification items 2 and 3, by hand, with real input
(`scripts/mac-drive.sh`; System Events keystrokes into a Terminal.app window V created), one real capture per
check (`shots/v3_*`). The installed app's `IDEIL` and `ideil-engine` were byte-identical to `dist`; the project was a
full copy of Rokicki (own `.lake`) in `/tmp/rok3`, and the Documents prompt never appeared.

| Item | Checks | Failed |
|---|---|---|
| 2: `/Applications/IDEIL.app` on Rokicki | 26 (menus; lines and rounded tabs; sidebar and infoview drags with the pointer; quick open from the command bar; ✓ marks, open-to-idle 10–19 s, worker 3055 MB; orange progress on a header edit; error lens; coloured goals, `1 goal`, hover by mouse rest and F4, `Goals accomplished ✓`, `▾ Tactic state` collapse / expand, `All messages` jump; context menu; definition into Mathlib + Alt-Left; Alt-Enter; Find in Files 42 = grep; `M` + change bar; Diff with HEAD; audit ✓ then `✗ … 1 sorry` and `✗ Audit incomplete …`; Ctrl-` zsh + `lake build`; theme editor live + Reset; Cmd-Q prompt) | **1**: Alt-Enter on a bare `sorry` offers no `exact?` (QA6-522; the `exact?` → `Try this` → `Nat.add_comm` path passes, but the watchdog restarted the worker on the way, QA6-520). Notes: `Copy` only with a selection; theme persistence not exercised (`IDEIL_THEME=off`) |
| 3: `ideil` at 120x40 in Terminal.app, `IDEIL_CHROME=on` | 7 (chrome row; ✓ marks and coloured goals; `│` / `┴`; Alt-` + `ls`; Shift-F10; F9; Ctrl-Q confirm) | **1**: Shift-F10 does nothing, Terminal.app sends `ESC [32~` (QA6-519) |

New rows: QA6-519 (P2, Shift-F10 in Terminal.app), QA6-520 (P2, watchdog respawn after `exact?` reruns it),
QA6-521 (P3, quick open misses new files), QA6-522 (P3, no action on `sorry`), QA6-523 (P3, markdown escapes in
hovers); all fixed by F-V.

**F-V (2026-10-26 20:00–20:12, fix pass, real input on its build):** Shift-F10 in a Terminal.app window at 120×40
opens the context menu (`v3_fv_tui_shift_f10`); in `dist/IDEIL.app` on `VTmp.lean` (`import Mathlib`), Alt-Enter on
`sorry` lists `Try exact? here`, choosing it offers `Try this: exact Nat.add_comm a b` after about 4 s and Enter
inserts it (`v3_fv_exact_applied`), with one worker (pid 22663, 5559 → 7631 MB) throughout and no respawn. **PLAN-3
Verification items 2 and 3 now hold in full** (VERIFY addendum F-V).

**Never run, or not covered:**

- **Rokicki in the GUI on the final build** (until V; see above). In Q the reinstall's new ad-hoc signature brought up the
  Documents prompt as soon as the app opened the Rokicki copy (its `.lake` points into `~/Documents`);
  `lake` / `git` hung, so the Rokicki end-to-end run was done in the TUI only. GUI not run in Q: scenarios
  6, 7, 8, 13 (definition into Mathlib, references, rename, audit), 15 (soak), 19, 30, 32. QA-4's GUI audit
  regression check on Rokicki was blocked the same way. The last GUI runs on Rokicki were QA-1 (external
  engine, v4.34.1), QA-2 and QA-3, all before F-3.
- **The privacy prompt itself:** never answered (left for the user since QA-1), so the behaviour after a
  grant, and a build with a stable signing identity, were never observed.
- **Rows marked fixed but not re-run in Q (40):** QA6-A03, A13, A14, 108 (terminal throughput not
  re-measured), 115–119, 121, 122, 204, 210, 212–216, 218–222, 307, 309, 310, 404–411, 413–418.
- **Infoview checklist gaps (Q):** width by dragging the border (covered in QA-1 / QA-4), the stale marker
  while busy (not captured; QA-3 inconclusive), a click on `[ Restart File ]` (never clicked in QA-2, QA-4 or
  Q; restart covered through Ctrl-R).
- **QA-A's time box:** Cmd-click with real modifiers (`mac-drive.sh` has no modifier click), spamming F6,
  hover while busy, `Heavy.lean`, Alt-1..9 (embedded was later covered by Q #26).
- **QA-1:** a second `open` while running (it would have hit the user's instance); a 300x80 GUI window (not
  reachable on the display; the largest was 195x44).
- **QA-3:** replace while a search runs (every search finished in < 1 s); code actions under the external
  engine; hover while the engine is busy (inconclusive).
- **QA-4:** the one allowed test of the default `~/.config/ideil` path (the directory already existed);
  `chrome = off` in the config file; the completion popup in Light+; the 20-jump history cap; a resize storm
  while a drag is held (only partly: System Events refused two resizes).
- **Q:** context menus on the panel, terminal, diff and theme tabs (last run in QA-1 / QA-3).
- **macOS app paths:** the no-document dialog path was checked once by the U3 agent; it is not in an
  automated test.
- **Mathlib open-to-idle under supervised:** never timed (section f).
- **Unexplained:** one GUI instance (QA-3, pid 73988) was gone a few minutes after the panel `⤢` test, with
  no crash report and nothing in `log show`; not reproduced in 20 rounds by F-3 or in Q.

## (k) Next steps, ranked

Ranked by how much each one costs the user day to day. Open items that a later package already
fixed are left out (listed at the end).

1. **Per-tab elaboration state (QA6-514).** A tab switch starts a new worker and re-elaborates
   from line 1; on Mathlib that is ~3 GB and seconds per switch, and the Comparator pays it once
   per audit. Keep a worker (or a snapshot) per open tab, capped by the RSS watchdog's budget.
   Sources: [F5](decisions/WP3-F5-fixes.md), [E4b](decisions/WP3-E4b-supervised-default.md) Open,
   [F3](decisions/WP3-F3-fixes.md) "Audit speed".
2. **A signing identity (QA6-102).** The macOS Documents privacy prompt blocks `lake` and the
   worker for projects under `~/Documents` (QA-4: no worker for 3+ minutes). F-4 shows the
   hint, but only a stable Developer ID signature (`IDEIL_SIGN_IDENTITY`) or the user's one-time
   grant makes it go away. Sources: [F1](decisions/WP3-F1-fixes.md) "Left open",
   [F4](decisions/WP3-F4-fixes.md), `qa/BUGS.md` QA6-102.
3. **Project-wide references and rename (QA6-503).** Engine-confirmed hits across files, one
   undo group per file through the Replace in Files path; today only the count of other files
   exists, and it counts saved text, not open modified buffers. Source:
   [F5](decisions/WP3-F5-fixes.md) "Open issues".
4. **Open a document on a running IDEIL.** An Apple Event after start-up is ignored; a second
   `open -n` starts a second copy. Source: [U3](decisions/WP3-U3-mac-menus.md) "Not done / open".
5. **Session restore** (offered in PLAN-3, not chosen): reopen the last tabs, cursors and layout.
   Source: [PLAN-3](PLAN-3.md) Context.
6. **Soft wrap** (offered, not chosen): long lines are still clipped with `»`. Source:
   [PLAN-3](PLAN-3.md) Context.
7. **Ctrl and Cmd as separate modifiers (QA6-120)**, which also gives Ctrl-Cmd-F full screen and
   lets fast chords keep their modifier (modifiers are read as key state per frame). Sources:
   `qa/BUGS.md` QA6-120, [F5](decisions/WP3-F5-fixes.md), [QA0](decisions/WP3-QA0-tooling.md),
   [F-A](decisions/WP3-FA-fixes.md) "Not covered".
8. **Comparator fidelity**: compare definition values, not only types; a quick pick when no
   Challenge/Solution pair is found; audit read-only files; Mathlib-sized files wait the whole
   goal timeout per side. Source: [U7](decisions/WP3-U7-diff-audit.md), `status/WP3-U7.md`.
9. **Multi-cursor** (offered, not chosen). Source: [PLAN-3](PLAN-3.md) Context.
10. **Unknown-identifier code action** (`handleUnknownIdentifierCodeAction` answers nothing: it
    needs a module index of the search path in place of the watchdog). Source:
    [E3](decisions/WP3-E3-code-actions.md) Open.
11. **Fix hint where the diagnostic is.** The lightbulb still loses the marker cell to `E` / `W`,
    where most fixes are; only the status part shows it there. `exact?` / `simp?` on
    Mathlib-backed goals answer empty while the command elaborates (not measured). Sources:
    [E3](decisions/WP3-E3-code-actions.md) Open, [F3](decisions/WP3-F3-fixes.md).
12. **Menus**: add `File: Revert File`, Close Other Tabs, Copy Path, Open Recent; validate Edit
    items. Sources: [F5](decisions/WP3-F5-fixes.md), [U2](decisions/WP3-U2-context-menus.md),
    [U3](decisions/WP3-U3-mac-menus.md).
13. **Git hunks of a dirty buffer** are the saved file's until the next save. Source:
    [U6](decisions/WP3-U6-git.md), `status/WP3-U6.md`.
14. **Worker that dies on every replay** stays `✗` until Ctrl-R (one automatic restart).
    Source: [E4b](decisions/WP3-E4b-supervised-default.md) Open.
15. **Kernel merge edge cases**: an exception in the route's replay task is reported at line 0
    and marks the first declaration `failed`; `parseFailingDecl?` splits a `«»`-escaped name at
    its dots. Source: [E1b](decisions/WP3-E1b-kernel-merge-audit.md) Open.
16. **Goal hover**: a hover asked while the goals are stale may describe the new goal at the same
    coordinates; the stretch `HoverInfo.signatureSpans` (coloured hover signatures) is not done;
    in the GUI, F6 reaches the sidebar before the infoview. Source:
    [E2b](decisions/WP3-E2b-goal-hover.md) Open.
17. **Glyphs**: `ᶠ` (U+1DA0) draws `?`, `ℝ ℂ ℕ` draw small (scaled fallback), `⌖` is small,
    colour emoji and `.ttc` fonts are unsupported. Sources: [F3](decisions/WP3-F3-fixes.md) Open,
    [U8](decisions/WP3-U8-chrome.md) Open, [F-A](decisions/WP3-FA-fixes.md).
18. **Outline section**: no keyboard focus; the tree's scroll still assumes the full sidebar, so
    a selection near the bottom can sit under the outline; an empty symbol answer is asked again
    every 3 s while shown. Source: [U8](decisions/WP3-U8-chrome.md) Open.
19. **Terminal**: mouse reporting for programs (vim, less); a dead-key state left by an odd
    number of Alt-\` presses can still swallow the next non-text key; `fork()` of a large IDE
    process may take tens of ms (a small exec helper would avoid it). Sources:
    [T3](decisions/WP3-T3-terminal-panel.md), [F1](decisions/WP3-F1-fixes.md),
    [F2](decisions/WP3-F2-fixes.md), [T1](decisions/WP3-T1-pty.md).
20. **Theme leftovers**: Light+ weak greys in a 16-colour terminal; no Save As; `b` / `d` are hex
    digits, so the list shortcuts do not work while typing hex; colours hard-coded outside
    `Theme` (U10a's list: some infoview styles, status-bar and prompt literals) not rechecked
    since U10a. Sources: [F4](decisions/WP3-F4-fixes.md) Deviations, `status/WP3-U10b.md`,
    `status/WP3-U10a.md`.
21. **Diff view**: above the 4 M-cell LCS cap the middle is aligned line by line (no hunk
    anchoring); no `⋯ N identical lines` folding. Source: [U7](decisions/WP3-U7-diff-audit.md).
22. **Cosmetic**: the context menu's selected row shows a square fill at the box's rounded
    corners (first and last row). Source: `status/WP3-U2.md`.
23. **Test gap**: the no-document dialog path (Open… / New… / Quit) has no automated test.
    Source: [U3](decisions/WP3-U3-mac-menus.md).

Open items in the package files that later packages fixed, so they are not listed above: terminal
selection and copy (T3 → QA6-107, F-1); open buffers not reloaded after `git stash` or a checkout
(U6 → QA6-502, F); theme spec name kept after edits and the picker cut in small windows (U10b →
QA6-412, QA6-402, F-4); `⤢` drawn as a box (U8 → QA6-403, F-4); Light+ not checked by eye (U10a →
U10b and F); the external-engine-only Rokicki pair (U7 → the toolchain bump and QA6-302, F-3).
