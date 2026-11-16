# WP5-F3 status: fixes of the QA-3 real-input pass (round 5)

Branch `wt-f3` (worktree `/Users/eric/Github/IDEIL-wt-f3`), cut from main `46b955f`. Input:
`docs/qa/round6/FINDINGS-3.md`, the `QA8-3xx` rows of `docs/qa/BUGS.md` (each fixed row says
`fixed (F-3 <commit>, <test>)`). Stub checks: `LeanTests/TabStripRegressions.lean` (library `F3R5Tests`, run by
`ideil-gui-test`). Order: QA8-301 → 309 → 302 → 311 → P3s → P4s → visual list; each fix committed with
this file updated, so an interrupted run resumes from the table below.

## Findings

| ID | P | Fix | Commit | Test |
|---|---|---|---|---|
| QA8-301 | P1 | `Setup.lakePackageDirName`: a manifest name is parsed as a `Name` and printed unescaped (`«verso-slides»` → `verso-slides`, Lake's `packagesDir / name.toString (escape := false)`); `manifestEntryDirs`: an entry's own `dir` first (path packages and any entry carrying one), `packagesDir` override, `subDir`. `missingDeps` is now safe: a package is missing only when none of its candidates exists (Lake's directory or the name as written); an unreadable manifest or an entry without name / `dir` never blocks the engine | `acfb300` | `F3Round5` "QA8-301 …" (9 checks, the manifests of `/tmp/rok5` / `/tmp/noper5` as `tests/fixtures/manifests/*.json`); `tests/engine/run.sh` "rok" (guarded: an APFS clone of `/tmp/rok5`, supervised `--diags` on `RokickiConstant/Defs.lean` = zero diagnostics, a scratch file with `norm_num` gets its line-4 error and no import error); nestedpkg checks unchanged |
| QA8-309 | P2 | `c/ideil_gui_titlebar.m`: the title row's left-mouse-down monitor lets a press on a standard window button (close, minimise, zoom; their frames from `standardWindowButton:`) through to AppKit, so the buttons, their hover glyphs and the Option / long-press zoom menu are AppKit's; IDEIL's controls (`nodrag` rectangles) and drag / double-click on the empty row unchanged | `96a8979` | `tests/gui/mac_lights_check.sh` (in-process presses on the yellow / green / red lights: minimised, full screen, the unsaved-changes dialog; then AXPress on the same buttons; 9 of 9 PASS 17:48). A sample of the old failure mode's opposite: a press on the yellow light starts AppKit's own button tracking (`NSButtonCell trackMouse:`), i.e. the press is AppKit's, not a window drag |
| QA8-302 | P2 | `c/ideil_gui_mbtn.c` (new): GLFW's mouse-button callback queues every edge in order with the pointer and modifiers of that moment, the scroll callback sums a frame's offsets (raylib kept only the last); `ideil_gui_mouse` emits the queued presses / releases (drags from the held state as before). Script step `mouse click <col> <row>` / `mouse click @name`: press + release in the same frame, no hover frame first. `mac-drive.sh tap <x> <y> [ms]` | `bb66083` (C), `43440b5` (script, stub) | `F3Round5` "QA8-302 tap …" (8 checks: tab, tab ×, tree row, status item, activity bar, title button, panel pill, editor text, each a press + release in one frame); `tests/gui/mac_tap_check.sh` (in-process 1 / 8 / 16 / 30 ms presses through AppKit and GLFW: a tree folder, the Explorer activity item, two tabs): **240 of 240** (60 of 60 at each duration, 17:55). The press point now comes from the dispatched NSEvent (`ideil_gui_event_point`): GLFW's cursor is stale for a press with no motion before it |
| QA8-311 | P2 | `Layout.pxSidebar`: the side bar's rows run down to the find / message rows beside the panel (whose cells start right of the side bar: VS Code's default `workbench.panel.alignment` = center), capped by the 22-point rows its card holds; the editor area alone shrinks | `43440b5` | `F3Round5` "QA8-311 …" (panel 6 / 20 / 40 / 200 rows: the side bar keeps its rows and the Outline section, the panel card right of the side bar card) |
| QA8-305 | P3 | `Mouse.frac` (the point inside its cell, GUI only) from `Loop.cellFrac`; `Reduce.placeCursor` → `Width.listColNearest`: the caret goes to the nearest glyph boundary (right half → after it; a wide glyph rounds at its middle; combining marks stay with their base); presses and selection drags | `a8fcdf7` | `F3Round5` "QA8-305 …" (4) |
| QA8-313 | P3 | `RunTree.treeMouse`: a single press on a file row opens it and keeps the focus in the tree (`State.treeFocusFor`: when the file arrives, `App` puts the focus back on the side bar); its second press (double click) focuses the editor as before; Enter unchanged. New binding F2 in the side bar = Explorer: Rename… (`KeyMap`, scope `sidebar`; F2 in the editor stays Rename Symbol) | `5773dfe` | `F3Round5` "QA8-313 …" (2: the press opens `b.lean` with the focus in the tree; F2 starts the Explorer rename of `b.lean`, the text unchanged) |
| QA8-307 | P3 | `RunNav.kickSymbols`: a Lean tab whose outline was never shown (terminal without side bar / breadcrumbs) gets the syntactic scan when Ctrl-T opens, so the engine's empty answer (header failed) keeps the scanner's rows (WP5-O1's rule) | `f354b02` | `F3Round5` "QA8-307 …" |
| QA8-320 | P4 | `c/ideil_gui_webview4.m`: the failing URL from `NSURLErrorFailingURLErrorKey` only (the deprecated string key dropped); every project C / Objective-C object (27 `buildO` targets) now builds with `-Werror` — clean across all files | `8496160` | `scripts/purity-check.sh` "C warnings are errors" (27 of 27 with `-Werror`); `lake build --wfail` + `ideil-gui` + test exes: no warnings |
| QA8-312 | P4 | `Update.macTextKey` (GUI editor, before the key map): Cmd-Left / Right (smart home / end), Cmd-Up / Down (file top / bottom), Option-Left / Right (word), Shift variants, Cmd-Backspace / Delete (to line start / end), Ctrl-- / Ctrl-Shift-- (back / forward); audit and choice in `docs/decisions/WP5-F3-mac-keys.md` | `18111ab` | `F3Round5` "QA8-312 …" (6) |
| QA8-319 (part) | P4 | Cmd-J = View: Toggle Panel (new command `togglePanel`, key Ctrl-J GUI-only, View menu row; hides the panel or shows it on its tab); the tab menu gains Close to the Right / Close Saved / Close All (`RunMenu.closeWhere`; unsaved tabs stay, as Close Others; appended so the rows above keep their places); the second group's split button no longer joins (Split Editor says two groups is IDEIL's maximum) | `033c063`, `cdfc936` | `F3Round5` "QA8-319 …" (4); `Unit` / `M2Mouse` tab-menu rows updated |
| QA8-317 | P3 | the session keeps each tab's group (`SessionTab.group`, a fifth `tab =` field) and the GUI window size (`window = W H`); restore opens the left group's tabs first, the first right-group tab to arrive moves to a new right group (`State.takeSessionGroup`; the rest open there); `State.windowWant` → the GUI shell sizes the window once (`Backend.setWindowPt`). The point pane sizes (V5) were already restored | `4ff5c33` | `F3Round5` "QA8-317 …" (4) |
| QA8-306 | P4 | quick open's workspace scan skips what the root's `.gitignore` / `.git/info/exclude` ignore (`Ideil.Project.Ignore`: comments, `!`, trailing `/`, anchored and any-depth names, `*` `?`, leading `**/`) plus VS Code's / Lean's defaults (`_out/`, `.lake/`, `build/`, `.git/`, `node_modules/`); `IDEIL_QUICKOPEN_IGNORED=show` lists everything (the setting); the Explorer and Find in Files unchanged | `af0f41b` | `F3Round5` "QA8-306 …" (2) |
| QA8-304 | P4 | the gear runs the new command `manageMenu` (GUI only): a Manage menu beside the gear in the lower-left (Command Palette…, Keyboard Shortcuts, Color Theme…, Color Theme Editor), not the ≡ menu at the top | `3922a17` | `F3Round5` "QA8-304 …"; `V3Chrome` gear check updated |
| QA8-318 | P3 | (1) the breadcrumbs' / outline section's enclosing symbols are cached per frame in the tab (`EditorDoc.encCache`, keyed by the cursor and a fingerprint of the symbols; `prepareFrame` refreshes it; the scan walks backwards without copying and stops at the outermost symbol) — `enclosingSymbols` was the top Lean frame of the sample; (2) frames wanted only by background work (no input for 300 ms, no fade) come at most every 200 ms (5 Hz progress), and the idle waits are short only while input is recent. Measured on a 50 000-line file elaborating (same machine, same setup, `top`): **before 28–30 %, after 15–17 %** while the worker elaborates, falling as it finishes; idle 0 %. The < 10 % target is **not reached**: what remains is the main thread's drawing at 5 Hz (`ideil_gui_shape`, the rounded-rect shader), the external engine's JSON reading and the tick work; not traced further in this package | `a788b78` | `F3Round5` stub suite unchanged (2255); measurement above |
| QA8-314 | P4 | the targets file is written to `<file>.tmp` and renamed over the old one (`Raylib.setTargets`); a partly scrolled tab's `tab:` rectangle is cut to the strip's tab area (`PxTabs.targets`) | `9c18edf` | `F3Round5` "QA8-314 …" |
| V7 note | — | a menu under the pointer highlights the hovered row only (`PxMenu.levelOps`), not also its first / selected row | `5073e6d` | `F3Round5` "QA8-304 / V7 note …" |
| QA8-316 | P4 | defined: Git: Commit… must leave the index as it was when the commit fails. A tracked file is committed with `git commit --only -m <msg> -- <file>` (no `git add`: git stages it only for the commit and restores the index on failure); only an untracked file is added first, and IDEIL unstages it again (`git reset -q -- <file>`, `GitState.stagedForCommit`) when its commit fails | `b1c99f0` | `Unit` "U6: a tracked file: commit --only …", "U6: a failed commit of a file IDEIL staged: unstaged again …" |
| QA8-319 (Trash) | P4 | Explorer delete moves to the Trash (`Project.Tree.moveToTrash`: `/usr/bin/trash`, or `IDEIL_TRASH=<dir>`; `off`: deleted for good as before) with VS Code's wording and [Move to Trash]; the harnesses set `IDEIL_TRASH=off`. Split-adds-untitled and last-close-untitled kept and recorded (`docs/decisions/WP5-F3-trash.md`) | `e0e2069` | `F3Round5` "QA8-319 the Delete dialog with a Trash …", "QA8-319 moveToTrash …" |
| QA8-310 | P3 | the window's minimum is 640 × 420 points (`SetWindowMinSize`; VS Code's is 400 × 270, IDEIL chose larger: at QA's 423 × 323 the chrome could not fit); at the minimum, with the panel and two tabs, nothing overlaps (the panel's actions yield first) | `219f96a` | `tests/gui/f3_min_window_mouse.txt` (`docs/qa/round6/f3/f3_min_window.png`, looked at) |
| QA8-315 | P3 | not reproduced; one cause found by reading: a press that hit-tests to the page's host view itself (the page's frame not covering it) was swallowed by the host's empty `mouseDown:` — the QA trace's "focus only, no navigation". Such a press now goes to the page (frame re-synced), and the trace hook names the view (`focus <id> host|page` in `IDEIL_WEB_TRACE`) | `35ee3a0` | trace hook; gui-smoke's web scripts |
| V-4 / V-5 / V-7 | S3 | Go Forward lit only with somewhere to go, no hover pill on a dimmed arrow; quick open's file rows: name, then the folder dimmed; side bar minimum 170 points. The stale hover pill after the window moved under a still pointer: not fixed (no pointer-left / window-moved event reaches the loop; recorded) | `dd477fe`, `1dd1f0e` | `F3Round5` "V-4 …", "V-5 …", "V-7 …" |

## Real-project journey (QA8-301)

17:42–17:48, the real GUI (`.lake/build/bin/ideil-gui`, supervised engine) on APFS clones `/tmp/f3-rok`,
`/tmp/f3-noper` of the rebuilt `/tmp/rok5` (`lean-4.35`, the manifest of `tests/fixtures/manifests/rok5.json`,
`lake exe cache get` + `lake build` exit 0) and `/tmp/noper5` (upstream + forks' requires, `lake build`
exit 0); keys to the pinned pid, no pointer input needed:

| step | result | capture (`docs/qa/round6/f3/`) |
|---|---|---|
| open `RokickiConstant/PartialSums.lean` | elaborated: `supervised ✓`, 0 errors 0 warnings, outline from the engine | `f3_journey_rok_01.png` |
| Go to Line 87 (`push_cast` in a `have … := by`) | the infoview: `Tactic state 1 goal` with the full context | `f3_journey_rok_02.png` |
| edit the proof (line 88 `field_simp` → `skip` via Cmd-Backspace + typing) | `unexpected identifier; expected command`, `unsolved goals` on 72 / 85, 3 errors in the status bar | `f3_journey_rok_03.png` |
| undo | `Goals accomplished ✓`, 0 errors | `f3_journey_rok_04.png` |
| Noperthedron `Noperthedron/Noperthedron/Basic.lean` (the path package), line 30 | `supervised ✓`, 0 / 0, `1 goal` | `f3_journey_noper_01.png` |


## Not fixed

- QA8-308 (live resize stretches the last frame): not attempted (drawing from AppKit's live-resize run loop).
- QA8-318: partly (28–30 % → 15–17 %); < 10 % not reached.
- QA8-303: likely fixed by the press's own point, not verified (needs another app frontmost = global input).
- QA8-319: split opens `untitled-N.lean`, the last close leaves `untitled.lean`, whole word / regex find, > 2 groups:
  recorded (`docs/decisions/WP5-F3-trash.md`).
- V-4's stale hover pill after the window moved under a still pointer.

## Shutdown incident (16:28) and the guard

`docs/decisions/WP5-F3-shutdown-incident.md`; the guard in `scripts/mac-drive.{sh,js}` (`selftest` PASS) and
`docs/QA-GUI.md` "Safety". After the restart: no global-tap input; pointer input in-process (`IDEIL_GUI_INJECT`),
keys to the pinned pid, AX on the pinned pid only, test instances under the Apple Event guard (`c/ideil_aeguard.c`).
Slip: one tap-check run at 17:29 started without the lock (V7 held it) and its `rmdir` removed V7's lock; recreated
at 17:30:10 (recorded in the incident file).

## Merge

`claude/ideil-research-scope-az6yia` merged at `83083f7` (V7 862ad7c + the report draft 667db7d); conflict only in
`docs/NIGHT-LOG-5.md` (main's copy kept). Reconciled: F2 in the tree opens V7's inline rename (check added); the
session restore keeps V7's point split (`splitPt` through the V5 pane points); V7's note "a menu opened by a press
shows the first item and the hovered one" fixed (`5073e6d`).

## Acceptance (worktree, on the merged state)

| Check | Result |
|---|---|
| `lake build --wfail` (default targets) + `ideil-test` `ideil-gui-test` `ideil-engine-test` `ideil-gui` `ideil-engine` | OK, no warnings (C / ObjC with `-Werror`) |
| `scripts/qa.sh` | QA PASS (495 s): unit 1076, stub 2307, engine-unit 303, purity PASS, feature-coverage PASS (140 commands, 128 menu, 95 keys, 75 env vars), pty 222 OK (4 skipped) |
| `tests/engine/run.sh` (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | 301 passed, 0 failed (incl. the 2 guarded "rok" checks and the 6 nestedpkg checks) |
| `scripts/home-leak-check.sh` × ideil-test / ideil-gui-test / ideil-engine-test | nothing written under HOME ×3 |
| `scripts/gui-regress.sh` | first run: 4 goldens differ, all intended (QA8-311's full-height side bar moves the Outline section in v3_3 / v3_4 / v3_6; QA8-319's three new tab-menu rows in v3_5); two runs identical → those 4 regenerated (`ed0f4c7`); rerun: **PASS** (7 goldens 0 px, idle CPU 0 %) |
| `tests/gui/mac_tap_check.sh` (1 / 8 / 16 / 30 ms × 20 × 3 targets) | 240 of 240 |
| `tests/gui/mac_lights_check.sh` | 9 of 9 PASS |
| `scripts/mac-drive.sh selftest` | PASS |
| `scripts/gui-smoke.sh` (complete, inside mac-smoke) | PASS (656 s) |
| `scripts/bundle-app.sh --test` (inside mac-smoke) | PASS |
| `scripts/mac-smoke.sh` | MAC SMOKE PASS (environment, build, TUI, native-test 20/20, rt-test identical, gui-smoke, bundle --test, lights-check, bundle ships ideil-engine, mathlib-check) |
| `scripts/mac-menu-check.sh` | PASS (menus, sidebar, save, quit) |

Sites: `/tmp/rok5`, `/tmp/noper5` recreated after the restart (clones, the manifests of
`tests/fixtures/manifests/`, Noperthedron's lakefile on the forks, `lake exe cache get`, `lake build` exit 0), the
S3 / S4 local test edits restored (side by side, sidebar links, `{blueprint_work_queue}`) and both sites rebuilt
(`_out/site`, exit 0; Ready-to-Prove pages present).
