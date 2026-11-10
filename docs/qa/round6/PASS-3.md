# QA pass QA-3 of round 5 (QA8-3): real input over the rebuilt GUI, the whole app as a user would use it

Build: `wt-qa3` at `c72a60b` (= main). `~/.elan/bin/lake build --wfail` → `Build completed successfully` (default
targets), then `lake build --wfail ideil-gui ideil-engine ideil` (483 jobs; one clang deprecation warning in
`c/ideil_gui_webview4.m:33`, `NSURLErrorFailingURLStringErrorKey`, which `--wfail` does not see); `bash
scripts/bundle-app.sh --out /tmp/qa3/dist` → `bundle-app: OK /tmp/qa3/dist/IDEIL.app` (not installed). A user-launched
`/Applications/IDEIL.app` (pid 67360) ran the whole time and was never touched. Apple M2 Ultra, macOS 26.6, 5K display
(200 %), Lean 4.35.0 (+ 4.34.1 for the external engine).

Method: real input through `scripts/mac-drive.sh` behind `/tmp/qa3/bin/q.sh` (pins `IDEIL_PID` to the instance it
launched; refuses any key / click unless that pid is frontmost; `rawpress` for the first-click test refuses unless the
window under the point belongs to that pid) plus `/tmp/qa3/bin/x.js` (Quartz: a press at the current pointer with no
motion event, slow drags with many motion events, middle press, trackpad-like pixel wheel events with scroll and
momentum phases, the window under a point). Every instance: `open -n --env IDEIL_CONFIG=/tmp/qa3/config --env
IDEIL_RECENT=off --env IDEIL_THEME=off --env IDEIL_SESSION=off --env IDEIL_SCRATCH_HISTORY=off --env
IDEIL_BLUEPRINT_CACHE=/tmp/qa3/bpcache --env IDEIL_WEB_TRACE=1 --env IDEIL_BLUEPRINT_TRACE=/tmp/qa3/bptrace.txt --env
IDEIL_RECOVERY=off -a /tmp/qa3/dist/IDEIL.app` (variants named where used). GUI input only under `/tmp/ideil-gui.lock`
(stretches ≤ 10 min, never held while reading captures). Terminal `ideil` through the pty harness. Captures:
`/tmp/qa3/shots/<name>.png` (window captures, read with the Read tool); the ones cited as `qa3/<name>` are committed
downscaled in `docs/qa/round6/qa3/`.

Projects (all under `/tmp/qa3/`): `rok`, `noper` (APFS clones of `/tmp/rok5`, `/tmp/noper5`), `v3review` (copy of
`tests/fixtures/v3review`), `oldtc` (Lean 4.34.1 → external engine), `Eric's QA dir/old tc/` (space + apostrophe),
`empty/`, `loose.lean`, `big/Big50k.lean` (50 000 lines, 5 000 sections, 40 000 theorems), `many/` (2 001 files, 200
folders, one chain 12 deep, one 128-character file name), `gitrepo/` (staged `S.lean`, unstaged `A.lean`, untracked
`U.lean`, conflicted `K.lean`).

Order of the sections: A (chrome), D.7 (terminal, run first while the GUI lock was held elsewhere), B (window), D.1–D.6
(journeys), C (VS Code), E (robustness), F (performance), clean-up.

Verdicts: **pass**, **fail (QA8-3xx)**, **partial**, **blocked** (reason), **n.t.** (not tested, reason).

## A. Chrome controls by real mouse (project `v3review`, window 1440 × 900 pt unless stated)

Named targets of the first frame (`mac-drive.sh targets`, 41 on the Welcome tab at 980 × 724; 60–75 with files, the
panel and the infoview open): `card:*`, `tile:editor`, `activity:{explorer,search,scm,blueprint,settings}`,
`side.title`, `side.action:{newFile,newFolder,refresh}`, `tree:*`, `section:outline`, `outline:*`, `tab:*`,
`tab.close:*`, `tabs.split`, `tabs.more`, `sash:sidebar`, `title.{menu,back,forward,sidebar,panel,infoview,centre}`,
`status:*`, `panel.tab:*`, `panel.action:{close,max,refresh}`, `panel.sash`, `pick*`, `menu*`, `find*`.

### A.1 Title row

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 1.1 | `title.menu` (≡) | the app menu below the button | File … Terminal submenus at (90, 33), each opens its items | pass | `a10_title_menu` |
| 1.2 | `title.centre` (command centre) | quick open | `Go to file (> commands, @ symbols, : line)`, the recent files listed | pass | `a11_title_centre` |
| 1.3 | `title.sidebar` ×2, `title.panel` ×2, `title.infoview` ×2 | each toggles; icons filled / `-off` | each toggles and back; icons switch | pass | `a12`–`a14` |
| 1.4 | `title.back` / `title.forward` after opening two files | previous / next file; disabled arrow dim | Algebra ↔ Basic; the forward arrow stays bright and shows the hover pill when there is nothing forward | pass (S3 note) | `a15_back`, `a16_fwd` |
| 1.5 | double press on the empty title row | zoom (fills the 2560 × 1315 screen), again: back | `100 60 1440 900` → `0 31 2560 1315` → back to `100 60 1440 900` (a double press on the command centre opens quick open instead, as in VS Code) | pass | `a17_zoomed` |
| 1.6 | drag the title row 100 / 60 points | the window follows exactly | `100 60` → `200 120` | pass | — |

### A.2 Activity bar

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 2.1 | `activity:explorer` while active | hides the side bar (VS Code toggles) | hides / shows | pass | `c01` |
| 2.2 | `activity:search` | search | the `Find in Files` prompt (IDEIL has no search view; by design) | pass | `c02` |
| 2.3 | `activity:scm` (no git repo) | — | refreshes git, nothing visible | pass | `c03` |
| 2.4 | `activity:blueprint` (no blueprint) | a message | toast `No Verso blueprint in this workspace` | pass | `c04` |
| 2.5 | `activity:settings` (gear) | VS Code: the Manage menu next to the gear | the ≡ title menu opens at the top-left (x 95, y 33), 800 pt away from the gear | fail (QA8-304, P4) | `c05_gear` |

### A.3 Press without prior motion, short presses, first click

Pointer positioned (motion), then the layout changed by keyboard so another widget is under the stationary pointer,
then a press with **no** motion event (`x.js press`: down / up at the current pointer).

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 3.1 | pointer on `tree:Order.lean`, Cmd-B (side bar hidden: the editor's line 9 is under it), press 120 ms | the caret where the pointer is | `Ln 9, Col 8` at the pointer | pass | `p01_tree_then_hidden` |
| 3.2 | pointer on the `Build` pill, Cmd-B (the panel's pills move 196 pt left: `Terminal` under it), press 120 ms | Terminal | Terminal active (the login shell) | pass | `p15_pill_shift_120` |
| 3.3 | the same with 30 ms presses (the first runs) | Terminal | nothing, twice (the pill shows the hover only) | fail → 3.5 | `p07a`–`p07c` |
| 3.4 | pointer on `Algebra.lean`'s tab, Cmd-B (`Basic.lean` under it), two 30 ms presses | Basic active | nothing (hover only) | fail → 3.5 | `p08a`, `p08b` |
| 3.5 | press duration (tree folder row `Review`, 4 tries each, pointer resting 0.15 s / 1.2 s before) | every press acts | **8 ms: 0 of 8**; 30 ms: 7 of 8; 120 ms: 8 of 8. Editor text: an 8 ms press does not move the caret, a 120 ms one does. Inactive tab ×: 30 ms presses after a 0.5 s rest lost 3 of 3, and 5 of 5 later; a 1 pt motion 30 ms before the same press closes it (`mac-drive.sh click` always moves first, which is why the scripted suites never see it) | fail (QA8-302, P2) | `p14_editor_8ms`, `p14b_editor_120ms` |
| 3.6 | first press on the inactive window (another IDEIL instance frontmost; the press checked to land on our window): an inactive tab, a tree file row, `title.sidebar`, the editor text, `status:problems` | VS Code: the press activates the window **and** acts | the window is activated, the press does nothing in all five | fail (QA8-303, P3) | `f01_firstclick_tab`, `f02`, `f03` |

### A.4 Caret precision (Basic.lean line 8; clicks at 25 % and 75 % of the cell of `s` in `succ_pos`)

| zoom / window | cell width (pt) | 25 % | 75 % | verdict |
|---|---|---|---|---|
| 0, 1440 × 900 | 7 | Col 9 | Col 9 | 25 % pass, 75 % see QA8-305 |
| +3 | 9 | Col 9 | Col 9 | same |
| +8 | 12 | Col 9 | Col 9 | same |
| −2 | 6 | Col 9 | Col 9 | same |
| −5 | 4 | Col 9 | Col 9 | same |
| 0, 900 × 600 | 7 | Col 9 | Col 9 | same |

The caret always lands on the clicked character's cell (no drift with the tile offsets at any zoom or size), but a
press on the right half of a character puts the caret before it; VS Code puts it after (nearest boundary): QA8-305
(P3). Captures `cz2_*` (status crops).

## D. Journeys (real input; timings from the first input of the step)

### D.7 Terminal `ideil` through the pty harness (`tests/harness/cli.mjs`, own port file; SGR mouse sequences)

| # | step | expected | actual | verdict |
|---|---|---|---|---|
| 7.1 | `ideil /tmp/qa3/rok` (160 × 45, `COLORTERM=truecolor`) | the Welcome page, the tree | Welcome — rok, tree, status `engine: - (read-only)` | pass |
| 7.2 | Ctrl-P `PartialSums`, Enter | the file | opens; the list also offers 8 copies under `_out/sbs/html-multi/…` and `_out/site/…` (git-ignored build output; VS Code's quick open leaves ignored files out by default) | pass (QA8-306, P4) |
| 7.3 | the engine on Rokicki (supervised) | elaborates | **`E` on `import Mathlib…`: `unknown module prefix 'Mathlib'`, message `dependencies not downloaded in rok («verso-slides»): Build (F7) fetches them`**; same on Noperthedron (`Noperthedron/Basic.lean`); F7 → `Build: exit 0 in 23.7 s`, Ctrl-R → still the error | fail (QA8-301, P1) |
| 7.4 | Ctrl-T (outline) on PartialSums / Defs (header failed) | the syntactic outline (O1: before / without the engine) | `No symbols` in both (14 theorems in PartialSums) | fail (QA8-307, P3) |
| 7.5 | palette `>blueprint` | the Blueprint commands | Open, Build, Stop Server, Ready to Prove, Build and Serve, Open in Browser, Rebuild (force), Reveal, Toggle Rebuild on Save | pass |
| 7.6 | Blueprint: Open with `IDEIL_VIEWER=off`, `IDEIL_OPEN_URL` logging | the browser opener gets the site | `Viewer disabled (IDEIL_VIEWER=off); opening in the browser`, `http://127.0.0.1:45337/` logged, status `blueprint :45337` | pass |
| 7.7 | mouse: press the `RokickiConstant` folder row, then `Defs.lean`; press the `PartialSums.lean` tab; Ctrl-W | expands; opens a second tab; switches; closes | all four | pass |
| 7.8 | 256 colours (`IDEIL_COLORS=256`, `attrs`) | indexed colours | `theorem` fg 74 bold, `✓` 114, gutter 8 | pass |
| 7.9 | truecolor (`attrs`) | 24-bit | comments `#8b949e` | pass |
| 7.10 | external engine: `"/tmp/qa3/Eric's QA dir/old tc/Oldtc/Outline.lean"` (4.34.1, apostrophe + spaces) | outline, diagnostics | `Project toolchain v4.34.1 differs … using the external engine`; Ctrl-T lists `Oldtc`, `Pair`, `Lemmas`, `pair_fst`, `helper`, `instance : Inhabited Pair`, `example`; `theorem qa_bad : 1 = 2 := rfl` → `E` on its line in ≈ 8 s; three Ctrl-Z → clean, Ctrl-Q quits at once (nothing written) | pass |

### A.5 Side bar (`many/`: 2 001 files; `v3review`; `gitrepo`)

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 5.1 | press folder rows `pkg00`, `sub0`; keyboard Down / Right ×7 into the 12-deep chain; Left Left Up Enter | expand / collapse, keyboard nav, indent guides at every level | as expected; indent guides drawn to depth 12 | pass | `s01_expand`, `s02_kbd_deep`, `s03_kbd_enter` |
| 5.2 | the 128-character file name | ellipsised | ellipsised with `…` | pass | `s04_longname` |
| 5.3 | trackpad pixel scroll (20 000 px with momentum) over the tree | scrolls, slider | scrolls; `scroll:tree` slider 8 pt | pass | `s05_tree_scrolled` |
| 5.4 | right press on a row | context menu | Open / Close Folder, Open as Workspace, New File…, New Folder…, Rename…, Delete…, Reveal in Sidebar, Copy Path, Refresh | pass | `s06_tree_menu` |
| 5.5 | `side.action:newFile`, type `QaNew.lean`, Enter | created in the focused folder, opened | `Created QaNew.lean` in `pkg00/sub0/deeper/…/deeper/` | pass | `s07`, `s08` |
| 5.6 | press the new file's row, F2 | VS Code: the explorer keeps the focus after a single press, F2 renames inline | the editor takes the focus: F2 is Lean's rename (`Nothing to rename here`) and the typed name went into the file | fail (QA8-313, P3) | `s10_outline_collapsed` |
| 5.7 | menu Rename… / Delete… | rename / delete with confirmation | renamed on disk; `Delete QaRenamed.lean? This cannot be undone.` (Cancel default), deleted (VS Code: to the Trash) | pass | `s12`–`s15` |
| 5.8 | `section:outline` header press ×2 | collapses / expands | as expected | pass | `s10` |
| 5.9 | OUTLINE rows (v3review `Basic.lean`) | press jumps | (covered by QA-1 1.4; seen working here) | pass | `b01_two_files` |
| 5.10 | git letters (`gitrepo`) | M / ! / U | `M` A, C, S; `!` K (conflict, red); `U` U.lean; badge 5 on the SCM icon | pass | `j4_09_diff` |
| 5.11 | panel maximised or the panel sash dragged up | the side bar keeps all its rows | the Explorer tree is cut to the editor's height (4 rows, then blank) and the Outline section disappears | fail (QA8-311, P2) | `P01_max` |

### A.6 Tab strip (`many/`, 32 tabs; `v3review`)

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 6.1 | 32 tabs | strip scrolls, active revealed | 8 visible, the active one revealed | pass | `t01_32tabs` |
| 6.2 | hover the strip | the 3 pt scrollbar | shown | pass | `t02_strip_hover` |
| 6.3 | trackpad horizontal pixel scroll (−600 px), then 900 px with momentum | the strip follows by points | to the start, then right with momentum | pass | `t03_hscroll`, `t04_hscroll_mom` |
| 6.4 | quick open the first file | its tab revealed | revealed and active | pass | `t05_reveal_first` |
| 6.5 | middle press on a tab | closes | closed | pass | — |
| 6.6 | right press on a tab | context menu | Close, Close Others, Save, Open to the Side, Move to Other Group, Copy Path, Reveal in Sidebar, Revert, Diff with HEAD, Compare With… (no Close to the Right / Close All / Close Saved, VS Code has them) | pass (P4 note) | `t06_tab_menu` |
| 6.7 | type into the active tab, hover its close, press × | dot → × on hover; Save / Discard / Cancel | as expected | pass | `t07_dirty`, `t08_dirty_hover`, `t09_dirty_close` |
| 6.8 | drag tab 2 onto the left part of tab 4 | dropped before tab 4 | dropped after it (`0_0_0 0_3_3 0_4_4 0_1_1`) | partial (one try) | — |
| 6.9 | `tabs.split`, then drag a tab into the second group's strip | the tab moves | moves; the empty `untitled-1.lean` the split had created closes (VS Code's split duplicates the active editor instead of opening an untitled one) | pass | `t10_drag_group`, `t11_drag_g2` |
| 6.10 | press × on an inactive tab repeatedly without moving the pointer | each press closes the tab now under it | see A.3.5 (short presses lost) | fail (QA8-302) | — |
| 6.11 | the targets file while the strip is scrolled | rectangles inside the strip | the first, partly scrolled-off tab's rectangle starts under the side bar (`tab:File_2_4_3.lean 141 …`, strip from 249); the file is rewritten in place, so a reader sometimes sees it half written | tooling (QA8-314, P4) | — |

### A.7 Editor, find widget, popups (`v3review` `Basic.lean`)

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 7.1 | double / triple press, drag selection across cells | word / line / exact range | as expected | pass | `e01_dbl`, `e02_triple`, `e03_drag_sel` |
| 7.2 | rest the pointer on `Nat` (line 6) | hover with type and doc | `Nat : Type`, doc, `import Init.Prelude`, `Go to Definition` after ≈ 1 s; placed below the line (VS Code: above; V6's surface, not filed) | pass | `e41_hover_16` |
| 7.3 | `#check Nat.ad` typed | suggest widget, press a row | opens by itself (add, add_eq, …, details panel); a press on row 1 inserts `Nat.add_eq` | pass | `e05_suggest_auto`, `e06_suggest_clicked` |
| 7.4 | F2 on `succ` | rename prompt | `Rename in this file to` quick pick with `succ` | pass | `e42_rename` |
| 7.5 | `example : 1 = 1 := by simpa`, Cmd-. | quick fix | `Try this: simp` | pass | `e22_codeaction` |
| 7.6 | F4 on whitespace | message | `No hover information` | pass | `e23_f4hover` |
| 7.7 | find widget: type, next ×2, prev, `Aa`, replace toggle, Replace, Replace All, close; undo; save | each acts | `2/5`; `Match case on`; `SUCCessor` replaced first, then all five; file restored by undo + save (VS Code also has whole-word and regex toggles: IDEIL has `Aa` only) | pass | `e10`–`e13` |
| 7.8 | Cmd-Up from line 9 | macOS: the top of the file | one line up (Cmd-Home goes to the top) | fail (QA8-312, P4) | `e30_cmdup` |
| 7.9 | gutter ✓ press | — | nothing | pass | `e09` |

### A.8 Panel, sashes, status bar

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 8.1 | each pill, `max`, `close` | switch, maximise, close | as expected (maximise leaves 3 editor lines visible) | pass | `P01_max` |
| 8.2 | panel sash dragged 2 000 pt up, then down; double press | min sizes; reset | editor card 93 pt (3 lines) / panel 73 pt; the double press resets to the default (sash y 665) | pass | `P02`, `P03` |
| 8.3 | side bar sash to both extremes; double press | min / max; reset | 112 pt (VS Code 170) / 917 pt (editor 467); double press → 196 pt | pass | `P04_side_min`, `P05_side_max` |
| 8.4 | every status item | its action | `file` → menu (Reveal / Copy Path / Revert), `gotoLine` → Go to Line, `kernel` and `check` → menus (Restart Engine, Build Project), `lang` → Select Language Mode, `problems` → Problems, `engine`, `help` → their pages | pass | `P1_*` |
| 8.5 | panel actions at a 423 pt wide window | not over the pills | the refresh icon is drawn over the `Terminal` pill's label (`Termi⟳al`) | fail (QA8-310, P3) | `ws_400x300` |

### A.9 Other surfaces

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 9.1 | Preferences: Color Theme Editor, pixel wheel 3 000 px over the slot list | the page, scrolls | the slot list scrolls (Editor … Tokens); its sample and picker are V6's (not judged) | pass | `m02_themeed`, `m03_themeed_scrolled` |
| 9.2 | window moved to the screen's bottom-right corner, right press 30 pt from its corner, Down Down Enter | the menu stays on screen; keyboard works | the menu opens up-left inside the window; keys move and choose | pass | `m04_menu_edge`, `m05_menu_kbd` |
| 9.3 | GUI Ctrl-T on Rokicki `Defs.lean` (header failing, QA8-301) | the scanner's symbols | `Real` (namespace), `rokickiDigit`, `rokickiConstant`, … (the TUI shows none: QA8-307) | pass | `ct01_gui_ctrlt` |
| 9.4 | `tabs.split` with two groups open | VS Code: a third group | the button joins the two groups (IDEIL has two groups at most; QA8-319) | partial | `sp01_three` |
| 9.5 | Welcome tab (no folder) | `Open Folder` etc. | rows and the side bar's `Open Folder` button work (journey 1) | pass | `j1_01_welcome` |

## B. Window behaviour

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| B.1 | live corner drag 1440 × 900 → minimum → 2300 × 1250 (80 + 80 motion steps, 52 window captures during the drag) | the layout follows; no black frames, no overlap | no black or white frame (all 52); the minimum is 423 × 323 pt; **during the drag the last frame is stretched to the window**: squashed text and the traffic lights over the tabs while shrinking, giant blurred text while growing, until the drag pauses | fail (QA8-308, P3 / S2) | `rs_shrink_7`, `_22`, `_33`, `_42` |
| B.2 | sizes 400 × 300 (→ 423 × 323), 640 × 400, 900 × 600, 2400 × 1300 | usable, nothing overlaps | 640 and up fine; at the minimum the back arrow touches the command centre, a tab label runs under the split icon, the panel's refresh icon covers `Terminal` | fail (QA8-310, P3) | `ws_*` |
| B.3 | the green traffic light; Ctrl-Cmd-F; View ▸ Enter Full Screen | full screen | the light does nothing (also with a 120 ms press and via AX `click`), Ctrl-Cmd-F nothing; the View menu item works (≡ ← → move to the left edge) and Exit Full Screen returns to 1440 × 900 | fail (QA8-309) | `fs_on`, `fs_menu_on` |
| B.4 | the yellow and red lights | minimise / close | nothing (the window stays; `AXMinimized` false). With `IDEIL_TITLEBAR=native` the same press minimises | fail (QA8-309, P2) | `cl1` |
| B.5 | Cmd-M, then AX restore | minimised, restored | `AXMinimized` true; restored, content intact | pass | `min_restored` |
| B.6 | Cmd-H, then unhide | hidden, back | `visible` false; back, content intact | pass | `hide_restored` |
| B.7 | double press on the title row; drag by it | zoom / unzoom; move | see A.1.5, A.1.6 | pass | — |
| B.8 | editor zoom −5 … +8 (Cmd-- / Cmd-=, Cmd-0) | text zooms, panes keep their points | cell 4 … 12 pt; side bar 196 pt and panel unchanged at every step | pass | `cz2_*` |
| B.9 | inactive vs active window | VS Code's inactive title bar colours | the shell switches (grey lights, `titleBar.inactiveBackground`) | pass | `j2_01_bp` |
| B.10 | Cmd-W on a dirty tab; Cmd-Q with a dirty file: Esc, Cancel, Discard | dialogs; nothing lost | `Save / Discard / Cancel`, `Save All / Discard / Cancel`; Esc and Cancel keep the app; Discard quits, file unchanged on disk | pass | `q01_quit_dialog` |
| B.11 | `IDEIL_TITLEBAR=native`, `IDEIL_UI_TEXT=stb`, `IDEIL_PX_CHROME=off` | start and usable | all three start, open a file from the tree, run the palette, edit, undo, quit | pass | `fb_*` |
| B.12 | Light 2026, Light+, Dark Modern, Dark+, Dark 16, Dark 2026 (palette) | each applies | each applies with its toast; quick pick and find widget in Light 2026 legible | pass | `th_*` |
| B.13 | `IDEIL_THEME=` a 5-line `theme.conf` (editor bg, keyword, comment, a bad slot) | applied, the bad line reported | green editor, cyan bold keywords, orange comments; `theme.conf: 1 line ignored (first: line 5)` | pass | `th_custom` |
| B.14 | Mission Control round trip | — | not run (it shows every window of the desktop, including VS Code's, and its dismissal key would go to whatever is frontmost) | n.t. | — |
| B.15 | multiple displays, sleep / wake | — | not available on this machine (one display), not testable | n.t. | — |

### D.1 First launch → Welcome → Rokicki → engine → infoview → broken proof → build (fresh config, no arguments)

| t (s) | step | actual | verdict |
|---|---|---|---|
| 1.0 | `open -n` with no arguments | first frame: Welcome tab, `You have not yet opened a folder` + `Open Folder` in the side bar | pass |
| 4.8 → 12.5 | File ▸ Open Folder… (the native panel), Cmd-Shift-G `/tmp/qa3/rok`, Enter, Enter | workspace `rok` (toast), tree, git branch `sbs-test` in the status bar | pass |
| 15.7 | Cmd-P `RokickiConstant/PartialSums.lean` | opens; side-bar OUTLINE filled at once (syntactic) | pass |
| 28 / 48 | wait for the engine | **`unknown module prefix 'Mathlib'` on every import**, toast `project: dependencies not downloaded in rok («verso-slides»): Build (F7) fetches them` | fail (QA8-301) |
| 54 | line 52 (`theorem exists_forall_abs_le`), F9 | infoview: `No goals at cursor`, `All messages (1)` | blocked by QA8-301 |
| — | break and fix a proof | not possible: nothing elaborates past the header | blocked (QA8-301) |
| 54.8 → 61.6 | F7 | `Build: exit 0 in 6.8 s, 0 errors`, the import error stays | fail (QA8-301) |

### D.2 Blueprint beside the code (Rokicki; second instance, the same project)

| t / step | actual | verdict | capture |
|---|---|---|---|
| Blueprint ▸ Open (`activity:blueprint` first: its press was lost while the window was not key after the Open panel, see QA8-303) | the web tab `Rokicki's constant is irrational` in ≈ 0.3 s (`nav`→`done` 199 ms) | pass | `j2_02_bp` |
| a press on the side-nav chapter link | **first instance: only `focus` events, no navigation — 5 presses, also in the detached window; a new web tab of the same instance navigates.** Not reproduced in two fresh instances (Open Folder panel, Lean file open, activity-bar route): there the first press navigates (`nav`/`done` 48 ms) | partial (QA8-315, P3, intermittent) | `j2_03_chapter`, `j2_05_detached` |
| Cmd-F `summation` Enter in the focused page; double press a word, Cmd-C | the page's find bar `2 of 5`; clipboard `sums` (key routing into the page works) | pass | `j2_10_pagefind` |
| toolbar `Lean` on a chapter page | `No Lean declaration for this page: click a node's Lean link (lean:decl/…) instead` | pass | `j2_11_lean_btn` |
| section 4.2, `open in editor` of Lemma 4.2.1 | `PartialSums.lean` Ln 98 at `theorem sum_range_succ_mul_eq_sum_mul_sub` in < 1 s | pass | `j2_13_jump` |
| web tab menu ▸ Move to Other Group | code in G1, page in G2 (one-column layout), the infoview yields | pass | `j2_14_split` |
| add a comment line in the proof, Cmd-S | `check stale [PartialSums, EulerProduct, CharacterSums, MainTheorem] in 3 ms`, `Rebuilding the blueprint … in the background`; **build 69.3 s**, `exit 0, 3 pages changed`; the page reloads in place (`restore-scroll`) | pass | `j2_15_saved`, `j2_16_rebuilt` |
| undo + save, Blueprint ▸ Reveal in Blueprint, Ready to Prove | a new background build (debounced); Reveal → `#--informal-preview-by_parts_identity--statement`; Ready to Prove page | pass | `j2_18_reveal`, `j2_19_ready` |

### D.3 External engine (Lean 4.34.1)

TUI: D.7.10 (outline, diagnostic, undo, quit). The GUI side was covered by QA-1 (PASS-1 1.1–1.6) on the same fixture; not
repeated.

### D.4 Search → replace → diff → commit (`gitrepo`)

| t (s) | step | actual | verdict | capture |
|---|---|---|---|---|
| 0 | open the folder | tree with `M M ! M U`, branch `main`, SCM badge 5 | pass | `j4_01_tree` |
| — | `activity:scm` | menu Commit…, Stash, Diff with HEAD, Refresh (no SCM view, no stage / unstage) | pass (by design) | `j4_02_scm` |
| 13.4 | Cmd-Shift-F `conflict` | Search panel, 2 results in `K.lean` (inside the conflict markers) | pass | `j4_03_search` |
| 20.9 | Cmd-Shift-H `def` → `definition` | `Replace "def" → "definition": 7 matches in 5 files?` → Replace: all five files written (the conflicted one included) | pass | `j4_05_replace` |
| — | tab menu ▸ Diff with HEAD on A.lean | `A.lean ⇄ HEAD` side by side, `2 rows differ` | pass | `j4_09_diff` |
| — | Git: Commit… `qa3 commit` | `Commit message for A.lean (Enter commits this file only …)`; `Git commit failed: fatal: cannot do a partial commit during a merge.` shown; **A.lean is left staged** (`M ` instead of ` M`) after the failed commit | pass (P4 note in QA8-316) | `j4_08_committed` |

### D.5 Scratchpad

Lean: Scratchpad → the panel's `Scratchpad` tab (`[Run] [Clear] [History]`); `#eval (List.range 10).foldl (· + ·) 0`
Enter → `✓ 45`; `#check Nat.succ_le` → `✓ Nat.succ_le {n m : Nat} : n.succ ≤ m ↔ n < m` (≈ 1 s each). Cmd-Enter in the
input runs nothing (toast `No build output (F7 builds)`). pass. Captures `j5_04_enter`, `j5_05_check`.

### D.6 Session restore (`IDEIL_SESSION=/tmp/qa3/session6.txt`, a directory keyed by the workspace)

Before quit: two groups (Algebra, Order | Basic, a web tab), panel on Problems, window 1300 × 850. After relaunch on the
folder: the three files in **one** group, Basic active, panel shown on Problems; the split, the window size (980 × 724)
and the web tab are not restored (web tabs by design). Relaunch with no argument: Welcome (the session is per
workspace). partial (QA8-317, P3). Captures `j6_01_before`, `j6_03_after`.

## C. Side by side with VS Code (passive capture of the running VS Code 1.145.2 window, id 7833, inactive, no interaction)

VS Code happened to show an image editor with three tabs, the panel on Terminal, the status bar. Compared with IDEIL in
the same regions (`vs_now` vs `b01_two_files`): the tab strip (heights, the active tab's caps, icon–label gaps), the
panel's pills, the status bar's type and spacing match at a glance; V4 / V5's accepted rows are not repeated. What still
looks off, outside the surfaces V6 is rebuilding:

| # | where | IDEIL | VS Code | sev | capture |
|---|---|---|---|---|---|
| C.1 | live resize | the stale frame stretched until the drag pauses | live reflow | S2 (QA8-308) | `qa3/qa3_resize_stretched_*.png` |
| C.2 | minimum window | pills under the panel actions, back arrow against the command centre, tab label under the split icon | items drop into overflow | S2 (QA8-310) | `qa3/qa3_min_window_overlaps.png` |
| C.3 | panel maximised | the side bar's tree cut to 4 rows and blank below; 3 editor lines left above the panel | the panel covers the editor area only, the side bar intact | S2 (QA8-311) | `qa3/qa3_panel_max_tree_cut_zoom.png` |
| C.4 | title bar ← → | the forward arrow stays bright (and takes the hover pill) when there is nothing to go forward to; a hover pill stays on → after the window moved under a still pointer (full screen) | disabled arrows dim, hover follows the pointer | S3 | `qa3/qa3_title_nav_arrows.png`, `qa3/qa3_fullscreen_via_menu.png` |
| C.5 | quick open rows | `Review/Basic.lean` (path first, one colour) | `Basic.lean` + dim `Review` description | S3 | `a11_title_centre` |
| C.6 | gear | the ≡ menu opens at the top-left | the Manage menu above the gear | S3 (QA8-304) | `qa3/qa3_gear_menu_top_left.png` |
| C.7 | side bar minimum | 112 pt, labels cut to 4 characters | 170 pt | S3 | `P04_side_min` |

## E. Robustness (30 minutes of random plausible real input, three 9-minute stretches under the lock)

`/tmp/qa3/bin/storm.py`: presses on random named targets (85 % left, 10 % right, 5 % middle), typing at random editor
points, zoom bursts, window resizes 500–2200 × 350–1250, quick open / palette with random queries and Esc / Enter /
Down, drags between random targets (pills, tabs, sashes, tree rows), trackpad pixel wheel bursts with momentum, Cmd-W,
Ctrl-R (engine restart), F7 (build), random keys (Esc, Enter, Tab, arrows, F2, F6, F8, F9), undo; dialogs mostly
cancelled. Every 25 actions a responsiveness probe (Cmd-B, time until the targets file changes; ≥ 1 s → `sample`).

| # | measure | result | verdict |
|---|---|---|---|
| E.1 | actions | 605 + 565 + 588 = **1 758** in 3 × 540 s (seeds 1–3): 296 presses, 227 typing bursts, 98 zoom bursts, 75 quick opens, 73 resizes, 68 wheel bursts, 64 palettes, 59 drags, 52 undos, 33 builds, engine restarts, tab closes | — |
| E.2 | crashes / exits | none (`alive` after each stretch) | pass |
| E.3 | hangs (> 1 s) | 69 probes: 52 at the probe's floor (0.49–0.60 s: osascript + file polling), 17 at 3.0 s — each sampled: the main thread idle in `mach_msg` every time (the probe's Cmd-B did nothing in that state: side bar hidden below 100 columns, a quick pick open), so no hang | pass |
| E.4 | wrong state | none found in the end state (11 tabs, edits, the Build log `exit 1`, zoom): consistent with the input; no stuck overlay, no orphan dialog | pass |
| E.5 | memory | RSS 281 MB before → 332 MB after (+51 MB after 1 758 actions, 11 open tabs) | pass (watch) |
| E.6 | children | before: the login shell of the terminal panel + 1 `ideil-engine`; after: the same two (the engine restarted, the old one gone); no `lake` left from the 33 builds | pass |
| E.7 | idle CPU after the storm | 0.19 s CPU in 15 s (1.3 %) | pass |
| E.8 | orphans after quit | see "Clean-up" at the end | — |
| E.9 | files outside the isolation dirs | see "Clean-up" | — |

## F. Performance as felt

| measure | result | status files | verdict |
|---|---|---|---|
| time to first frame, first launch of the new bundle | ≈ 1–2 s (pid detection failed on that run; window seen within the first poll after the pid) | — | pass |
| time to first frame, warm (`v3review`) | 0.93 s, 0.93 s (`open -n` → the targets file) | — | pass |
| first frame, no arguments (Welcome, fresh config) | 1.0 s | — | pass |
| 50 000-line file: first frame / outline rows | 1.06 s / 1.65 s (16 rows on screen) | V5: 50k frame 307–315 ms (stub) | pass |
| keystroke → pixels (v3review / 50k file; `screencapture -R` polling, 124 ms per grab, minus the 120 ms osascript start) | 50k file: 127–135 ms raw for 4 of 6 (≈ 0–15 ms after the overhead, within one grab), one 261 ms, the first 517 ms | V5: keystroke frame 8–9 ms | pass (coarse) |
| trackpad scroll, 40 000 px with momentum on the 50k file | 2.2 s of input; 2.56 s CPU over it (incl. the background elaboration, ≈ 35 %): the scroll itself ≈ 80 % of a core; `sample`: JSON parsing of the worker's messages and `Chrome.enclosingSymbols` | — | partial (QA8-318) |
| CPU while the Lean worker elaborates the 50k file (no input) | 35–66 % of a core in the GUI process for ≈ 10 min (6.6 s CPU in 10 s at the worst); after the worker finished: 1.6 % | V5: idle 0 % | fail (QA8-318, P3) |
| the Lean worker on the 50k file (external `lean --server`, a loose file) | 3.6 GB RSS while elaborating, 16.9 GB when done (Lean's, not IDEIL's; no cap for the external engine) | — | note |
| live resize | no black frames, but stretched stale frames during the drag (B.1) | — | fail (QA8-308) |
| blueprint: up-to-date Open → `done` | 199 ms; rebuild after a save 69.3 s (Rokicki, 4 chapters stale); check 3 ms | QA-2: 228 ms, 60.5 s | pass |
| terminal viewer: `open in editor` → the TUI at the declaration | 0.84 s | — | pass |

## Clean-up and isolation

- Every IDEIL instance this pass started was quit through Cmd-Q (dirty ones through `Discard`); afterwards no process
  under `/tmp/qa3/dist` or `IDEIL-wt-qa3` was left — no `ideil-engine`, `lean --server` / `--worker`, `lake`, viewer or
  harness daemon (the daemon stopped with `cli.mjs stop`); the terminal viewer (`ideil-gui --viewer`) exited with the
  terminal `ideil`. The user's `/Applications/IDEIL.app` (pid 67360) was never touched, nor VS Code.
- `~/.config/ideil`, `~/Library/Caches/ideil`, `~/Library/WebKit`, `~/Library/Caches/io.github.eric-vergo.ideil`,
  `~/Library/Caches/ideil-gui`, Saved Application State: no file changed since the pass started (stat listing before
  and after, `find -newer`).
- The storm saved some of its random edits (presses on `Save` in dialogs and menus): `/tmp/qa3/v3review` differs from
  the fixture; all projects are copies under `/tmp/qa3/`. `/tmp/qa3/rok/RokickiConstant/PartialSums.lean` was restored
  (undo + save, `git diff` empty).
- The GUI lock was taken for every stretch of input and window opening and released after it (waits: 460 s, 1 601 s,
  660 s and several shorter ones for the other slot's suites); never removed while held by someone else.
