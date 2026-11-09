# Round 4 real-input verification V (FINDINGS §10)

Who / when: V (QA, solo, main checkout; no product code changed), 2026-11-09 12:00–12:35, on
`claude/ideil-research-scope-az6yia` at `18557b2` (F landed). App: `bash scripts/bundle-app.sh --test` →
`document: PASS`, `argv: PASS`, `worker: PASS (ideil-engine --engine supervised from …/dist/IDEIL.app/Contents/MacOS)`,
`bundle-app: OK /Users/eric/Github/IDEIL/dist/IDEIL.app` (not installed). Apple M2 Ultra, 64 GB, macOS 26.6.2.

## Permissions (probed at the start and before each section)

| Permission | Probe | Result |
|---|---|---|
| Automation → System Events | `timeout 8 osascript -e '… name of first process whose frontmost is true'` | **granted** (`Code`, instantly) |
| Accessibility | `osascript -e '… key code 63'` | **granted** (exit 0) |
| Screen Recording | `screencapture -x /tmp/v/probe.png` (12:02 and 12:33) | **not granted** (`could not create image from display`) |

**Method.** Real input only: `scripts/mac-drive.sh` (Quartz clicks / drags / wheel / chords, System Events
keystrokes and menu clicks, AX `click button` on the web window) plus a scratch JXA helper for what the driver lacks
(`mclick` = Quartz other-mouse button 2, `hwheel` = line wheel on axis 2, `hpix` = continuous pixel scroll on axis 2,
i.e. trackpad-like). **Pictures without Screen Recording:** every instance ran with an in-app *shot clock*
(`IDEIL_GUI_SCRIPT=/tmp/v/clock.txt` = `wait 1500` / `shot NNNN.png` ×900, `IDEIL_GUI_SHOT_DIR=/tmp/v/s/<run>`): the
app writes its own window content every 1.5 s (no permission needed; no title bar, no native panels, no web window,
no open NSMenu). The script injects no events, so real input is unaffected; one side effect, below, is that AX
queries of the menu bar get slow (4–29 s) in clock-driven instances only (an instance without the clock: 0.18–0.21 s
per menu query, `Toggle Sidebar` by AX 0.20 s, `Quit IDEIL` 0.19 s). Plus: `IDEIL_WEB_TRACE=1` / `IDEIL_BUILD_TRACE=1`
on stderr (`$TMPDIR/ideil-gui-stderr-<pid>.log`), the `/tmp/v` config / recent / projects / sessions files, `ps`,
System Events window lists and AX attributes. Launch: `open -n dist/IDEIL.app --env IDEIL_CONFIG=/tmp/v/config --env
IDEIL_RECENT=/tmp/v/recent --env IDEIL_THEME=off --env IDEIL_SESSION=/tmp/v/sessions --env IDEIL_SCRATCH_HISTORY=off`
+ the clock + traces, `IDEIL_PID` pinned, one instance at a time. Evidence: `docs/qa/round5/shots/q5_*.png` (45 + 2,
git-ignored; in-app content captures, 2240×1600).

Projects: `/tmp/rok4` (Lean 4.34.1 → external engine; `git status` clean before and after), `/tmp/ideil-preflight-mathlib`
(supervised; scratch `VStd.lean` added and removed), `tests/fixtures` (read-only, as the non-`/tmp` folder).

## Measurements

| What | Value |
|---|---|
| Native Open panel: menu click → `Open` AXDialog listed | < 1.5 s; after Cmd-Shift-G / `/tmp/rok4` / Enter / Enter the tree is on the next shot (≤ 1.5 s) |
| `open -a IDEIL.app <file>` into the running instance → file shown | ≤ 3 s (open 12:03:26.6, shot 12:03:29 shows `Defs.lean`) |
| Cmd-Q (external engine, shell, blueprint server, web window) → no process left | ≤ 3–4 s every time (5 quits) |
| Web window open → done (trace) | served site 487 ms (first), 119 ms / 100 ms (cached); `file://` 437 ms / 344 ms; docs.github.io `Std/Data/HashMap/Basic` 964 ms |
| `◀ ▶ ⟳` (AX click → `done`) | 60 / 78 / 47 ms |
| Blueprint ▸ Build and Serve → `serving :8000` | ≤ 62 s (cached site; Q's 12 s was the TUI with `_out` warm) |
| Build `[Cancel]` (real click) → `exit 130`, descendants killed | trace `build cancel: child 81111 descendants #[81144, 81196]`; panel `exit 130 in 8.6 s … cancelled` within 2 s |
| Menu latency, AX `click menu item` (no clock) | 0.19–0.21 s; real pointer click on `View`, item click: sidebar state in config flipped within 2.5 s |
| Embedded runaway `#eval (List.range 100000000000).length`: app RSS | 1.73 GB → 6.5 → 11.9 → **17.3 GB in 3 s** (≈ 5 GB/s), QA guard killed at > 16 GB (QA7-502) |
| Supervised worker RSS, preflight `VStd.lean` (Std + Mathlib.Tactic.Ring) | 1.50 GB idle; app 271 MB |

## Rows (each: steps / expected / observed / evidence / verdict)

| # | Row | Steps | Expected | Observed | Evidence | Verdict |
|---|---|---|---|---|---|---|
| 1 | `mac-menu-check.sh` on `18557b2` | `bash scripts/mac-menu-check.sh` | bar list + PASS | `menus: PASS (Apple, IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window)`, `frontmost: PASS`, `sidebar: PASS`, `save: PASS (… try 1)`, `quit: PASS`, `mac-menu-check: PASS` (10.5 s). **But** both sidebar shots failed (`could not create image from window`) and the step still printed PASS (`cmp -s` of two missing files) → QA7-504 | text | **pass** (sidebar step unproven: QA7-504) |
| 2a | Finder-style launch | `open -n … dist/IDEIL.app` (no document) | Welcome tab | Welcome tab, `[Open Folder…]` sidebar row, `engine: - (read-only)` | `q5_r2_welcome` | **pass** |
| 2b | Native Open Folder panel (QA7-103/102) | `menu File "Open Folder…"`; System Events window list; `key g cmd shift`, `type /tmp/rok4`, Enter, Enter | NSOpenPanel; tree rooted at rok4; `… — rok4`; keys back in the editor | window list `Open, Welcome — IDEIL` with subroles `AXDialog, AXStandardWindow` (the native panel); after the two Enters only `Welcome — IDEIL`; tree `rok4` (`.github _out blueprint Comparator RokickiConstant scripts …`, `.gitignore`/`LICENSE` dimmed as ignored/untracked), bar `Welcome — rok4`, `⑂ main`, `Workspace: rok4`, Recent projects `rok4 /private/tmp/rok4`; then `key Down` moved the Welcome selection to `Open File…` (`Ln 2`): focus is back (QA7-102) | `q5_r2_after_panel`, `q5_r2_focus_down` | **pass** |
| 3a | `open -a` a file into the running instance (QA7-101) | `open -a dist/IDEIL.app /tmp/rok4/RokickiConstant/Defs.lean` | opens there, no freeze | one IDEIL process; `Defs.lean — rok4` with the file, `external ◦ L1 [v4.34.1]`, the clock kept ticking (no freeze) | `q5_r3_open_into_running` | **pass** |
| 3b | `open -a` a folder (Dock drop equivalent) | `open -a … tests/fixtures`, then `open -a … /tmp/rok4` | each becomes the workspace | `Workspace: fixtures (1 tab outside it is read-only; …)` with the fixtures tree; then back to `rok4` (Defs editable again, a new external worker started) | `q5_r3_folder_fixtures`, `q5_r3_folder_rok4` | **pass** |
| 3c | Cmd-Q after the opens | `key q cmd` | clean quit | no IDEIL / lean process after 3 s | `ps` | **pass** |
| 4a | Session restore across relaunch | Defs + Chi4 open, infoview on and dragged 40 → 52 cols (real drag), Cmd-Q; relaunch with `--args /tmp/rok4` | both tabs, infoview 52 | session `b71f2cb68597a62` (`root = /private/tmp/rok4`, both `tab =` lines, `infoWidth = 52`) written; relaunch on **`/tmp/rok4`**: Welcome only, a new empty session `5c52bdbb708bb648` (`root = /tmp/rok4`); View ▸ Reopen Session Tabs: `Every session tab is open` → **QA7-501** | `q5_r4_infoview_drag`, `q5_r4_tmp_spelling_not_restored` | **fail** (QA7-501) |
| 4b | Same, root spelled as the panel recorded it | relaunch with `--args /private/tmp/rok4` | both tabs | `Defs.lean`, `Chi4.lean` (active) back, infoview 52 cols, external ✓ | `q5_r4_private_restored` | **pass** |
| 4c | Open Recent across relaunches | `/tmp/v/projects`, File ▸ Open Recent… | `/tmp` dropped by design, non-tmp kept | `projects` holds only `/Users/eric/Github/IDEIL/tests/fixtures`; the pick lists `…/tests/fixtures  project`; `/private/tmp/rok4` dropped (design, G3). `recent` (files) does keep the two `/private/tmp/rok4/…` files on disk but the Welcome tab shows `No recent files` (filtered on display) | `q5_r4_open_recent` | **pass** (note) |
| 5a | Lean ▸ Restart Engine (menu bar) | `mac-drive.sh menu Lean "Restart Engine"` | new engine | external `lean` pids 80813/80820 → 80945/80946 | `ps` | **pass** |
| 5b | Git ▸ Refresh | menu | no error | no message, status unchanged | shots | **pass** |
| 5c | Terminal ▸ New Shell | menu | shell in the panel | panel `[Terminal]`, `eric@Mac rok4 %`, child `/bin/zsh` of the app | `q5_r5_new_shell` | **pass** |
| 5d | Blueprint ▸ Build + `[Cancel]` by real click | menu; Quartz click on `[Cancel]` | build stops | `lake exe vbp build --verbose` running, `[Cancel]` → `vbp build: exit 130 in 8.6 s`, `cancelled`; trace `build cancel: child 81111 descendants #[81144, 81196]`; no lake/vbp left | `q5_r5_build`, `q5_r5_build_cancelled` | **pass** |
| 5e | Blueprint ▸ Build and Serve | menu | `▤ blueprint :port` | `vbp serve: serving :8000`, `Preview URL: http://127.0.0.1:8000/`, status `▤ blueprint :8000`; `curl -sI` → `HTTP/1.0 200 OK` | `q5_r5_serve` | **pass** |
| 5f | Blueprint ▸ Open in Web View: window | menu; System Events | NSWindow `Blueprint` with `◀ ▶ ⟳ Lean` | windows `Blueprint, Chi4.lean — IDEIL`; buttons `◀, ▶, ⟳, Lean` + close/full screen/minimize, all enabled; AXWebArea title `Rokicki's constant is irrational`; frame 1708,256 840×832; trace `open / nav / done http://127.0.0.1:8000/` (487 ms) | trace | **pass** (picture deferred) |
| 5g | `Lean` button → jump | AX `click button "Lean"` on the front page; on `…/Rokickis-constant/#odd_prime` (opened by View ▸ Open URL) before and after Blueprint ▸ Open | jump to the declaration | front page: `jump http://127.0.0.1:8000/` → `Jump to Lean: … (no blueprint node or declaration matches)` (no node: right); `#odd_prime` before the reader was loaded: the same message; after Blueprint ▸ Open: **`Defs.lean` Ln 128 `noncomputable def oddPrime`**, the existing tab reused (`[1/3]`) | `q5_r5_lean_front_page`, `q5_r5_lean_no_reader`, `q5_r5_lean_jump_defs128` | **pass** (note: the jump needs the reader's site loaded) |
| 5h | `◀ ▶ ⟳` | AX clicks | back / forward / reload | `nav/done http://127.0.0.1:8000/`, then `…#odd_prime` twice | trace | **pass** |
| 5i | Cmd-W in the web window, editor refocus | AXRaise the web window, `key w cmd`; `type Q`; `key z cmd` | window closed, keys to the editor | trace `closed 1708 352 840 832`, window list `Defs.lean — IDEIL`; `Q` typed at Ln 128 Col 2 (`unexpected identifier` errors), Cmd-Z restored it (`⊗ 0`, title without `•`) | `q5_r5_cmdw_typed_Q`, `q5_r5_cmdz` | **pass** |
| 5j | Red close button | AX click on the AXCloseButton | closed | trace `closed 1708 352 840 832` | trace | **pass** |
| 5k | `webFrame` saved, reopened at the same frame on relaunch | `/tmp/v/config`; relaunch, View ▸ Open URL in Web View… `file:///tmp/rok4/_out/site/html-multi/index.html` | same frame | `webFrame = 1708 352 840 832` (AppKit bottom-left y: 1440 − 256 − 832 = 352); after relaunch `Web View` at **1708, 256, 840×832** | config, AX | **pass** |
| 5l | Cmd-Q with the web window key; WebKit XPC processes | web window raised, `key q cmd`; `ps` diff | app and its WebKit helpers gone | app, serve, lake gone in ≤ 4 s; the 3 WebKit processes started with IDEIL (81562–81564) gone; the 20 remaining all date from 2026-11-08 21:30–21:39 (other apps) | `ps` | **pass** |
| 6a | Ctrl-\ / Cmd-\ (QA7-104) | `key Backslash cmd`; `key Backslash ctrl` | split | Cmd-\ opened **1Password's** fill overlay (window of `1Password` at 1080,335 400×331), which then ate the next keys (Ctrl-\, Down) until Esc; with IDEIL holding the keys again Ctrl-\ split: `untitled-1.lean G2`, `engine: - (untitled)`, no `lake`/worker child (QA7-406 holds) | `q5_r6_ctrl_backslash_split` | **pass** (Cmd-\ = machine hotkey, as F-1) |
| 6b | Drag a tab into the other group | real drag Chi4 tab → G2 strip | tab moves | `Chi4.lean` in G2 (replaced the placeholder), `G2` in the status | `q5_r6_tab_drag_other_group` | **pass** |
| 6c | Split border drag, scrollbar thumb drag | drag split border 935 → 870; drag G2 thumb 388 → 520 | resize; scroll | G1 narrower (border col ~285 → ~233 of 900); G2 scrolled to line 30 | `q5_r6_border_and_thumb` | **pass** |
| 6d | Horizontal scroll | 5 line notches on axis 2 (`hwheel`), then a continuous pixel scroll the other way (`hpix`), then `wheel … 3 shift` | content follows the gesture direction | axis-2 notches (negative delta = "scroll right") → lines start with `«` (scrolled right); continuous pixel scroll back → column 1; Shift + wheel down → scrolled right | `q5_r6_hwheel_right`, `q5_r6_trackpad_left`, `q5_r6_shift_wheel` | **pass** (synthetic trackpad: no gesture phases) |
| 6e | Middle-click a tab | `mclick` on G1's `Defs.lean` tab (G2 focused), then on G2's `Chi4.lean` | closes the tab | unfocused group's tab: **nothing** (QA7-503); focused group's tab: closed, the split joined | `q5_r6_mclick_unfocused_group`, `q5_r6_mclick_focused_group` | **partial** (QA7-503) |
| 6f | Click a tab's `×` | Quartz click on `Chi4.lean ×` | closed | closed; `Defs.lean` alone | `q5_r6_tab_close_x` | **pass** |
| 6g | Tab reorder | drag `Chi4.lean` left of `Defs.lean` | reordered | `Moved Chi4.lean to position 1`, strip `Chi4.lean × Defs.lean ×` | `q5_r12_tab_reorder_menu` | **pass** |
| 6h | Hand pointer rows | R addendum: pointer moved by Quartz onto each target, `screencapture -C -R` of the area | pointing hand on clickable targets, arrow / I-beam elsewhere | see §Addendum (R) | `r_h_*.png`, `r_m1.png` | **pass (R addendum)** |
| 7a | Engine status item → Restart | click `external ✓` | restart | `Restarting engine`, `external ◦ L1`, `(updating…)` | `q5_r7_engine_click_restart` | **pass** |
| 7b | Branch item → menu | click `⑂ main` | Git menu | `Commit… / Stash / Diff with HEAD / Refresh` popup above the item | `q5_r7_branch_menu` | **pass** |
| 7c | `▤ blueprint` → reader | click | reader | `Blueprint` tab: `Rokicki's constant is irrational`, `9 chapters · 58 nodes · ✓ 58 ? 0 ○ 0`, chapters 1–7 | `q5_r7_blueprint_reader` | **pass** |
| 7d | `? N sorries` item | — | tracker | the item was not on the status bar in any rok4 state seen (Blueprint ▸ Sorry Tracker exists in the menu) | — | **not concluded** |
| 7e | Gutter git bar → hunk menu → Revert hunk | typed `-- qa v` on line 129, Cmd-S, click the bar, click `Revert hunk` | menu; hunk reverted | `Show diff / Revert hunk / Diff with HEAD`; `Hunk reverted (Cmd-S saves, Cmd-Z undoes)`, buffer back (disk restored with `git checkout` + File ▸ Revert File; `git status` clean) | `q5_r7_hunk_menu`, `q5_r7_revert_hunk` | **pass** |
| 7f | Completion popup: wheel, click (`Nat.ad`) | rok4: `#check Nat.ad`, Ctrl-Space; preflight (supervised): same | popup; wheel scrolls; click inserts | rok4: `Not available with the external engine` (design); supervised: popup `add, add_eq, add_div, …` with types; 2 wheel notches → list starts at `add_div`; click on `add_comm` → `#check Nat.add_comm`, `info: Nat.add_comm (n m : ℕ) : n + m = m + n` | `q5_r7_completion_external`, `q5_r7_completion_popup`, `q5_r7_completion_wheel`, `q5_r7_completion_click` | **pass** |
| 8a | Infoview `⌖` pin / `‖` pause by mouse | click `⌖`, Up ×2; click `⌖` again; click `‖`, Down | pinned / paused | pinned: header stays `Defs.lean:129:1` while the cursor is at Ln 127, `⌖` blue; unpinned: follows to `127:1`; paused: `‖` blue, header stays `127:1` with the cursor at 128 | `q5_r8_pinned`, `q5_r8_paused` | **pass** |
| 8b | View ▸ Pin / Unpin menu state | AX `AXMenuItemMarkChar` | — | `missing value` (no checkmark; the menu item is a toggle without a state mark) | AX | note |
| 8c | Goal-term hover by mouse | pointer at rest on a goal term | hover box | rok4 (external): no box (external engine, as completion); supervised preflight: on `n` in `∀ (n m : ℕ), …` → box `n : ℕ (local)` | `q5_r8_hover_external_none`, `q5_r8_goal_hover` | **pass** (supervised) |
| 9 | `IDEIL_ENGINE=embedded` scratch runaway | `--env IDEIL_ENGINE=embedded`, preflight `VStd.lean` (`embedded ✓`, `check: con-leche ✓ 2178`), Lean ▸ Scratchpad, `#eval (List.range 100000000000).length`, `ps -o rss=` every second | the 10 s row with `Ctrl-R restarts the engine`; Ctrl-R recovers | `evaluating…`; the **app** process grew 1.73 → 17.3 GB in 3 s; my guard killed pid 85625 at > 16 GB (machine 64 GB). The documented 10 s row would come at ≈ 50 GB; no cap applies to the embedded engine → **QA7-502** | `q5_r9_embedded_evaluating`, `/tmp/v/rss_embedded.txt` | **fail** (QA7-502); Ctrl-R not reached |
| 10 | Docs anchor for a `Std` declaration | preflight `VStd.lean` (`import Std`), click `insert` in `({} : HashMap Nat Nat).insert 1 2`, Go ▸ Open Documentation | Std page at the anchor | trace `open https://leanprover-community.github.io/mathlib4_docs/Std/Data/HashMap/Basic.html#Std.HashMap.insert` → `done` in 964 ms, window `Documentation`; `curl -sI` → `HTTP/2 200`, page has `id="Std.HashMap.insert"` once | trace | **pass** |
| 11a | QA6-120 Ctrl-Cmd-F | `key f cmd ctrl` in the editor | full screen (macOS) | the find bar (`Find:` row) opened; AXFullScreen `false`, 1120×832 | `q5_r11_ctrl_cmd_f_find` | **still open** (reproduces) |
| 11b | QA6-102 Documents prompt | no Documents path used | no prompt | no UserNotificationCenter window at any point | AX | **not hit** (status unchanged: open) |
| 12a | ≡ menu: submenu switching by hover | click `≡`, hover rows, click `Git`, hover `Lean` | items beside the row; hover switches once open | first hover only highlights (`Git`), a click opens `Commit… / Stash / Refresh / Diff with HEAD`, hover then switches to Lean's items (`Build Project Cmd-Shift-B … Scratchpad`) | `q5_r12_menu_click_git`, `q5_r12_menu_hover_lean` | **pass** |
| 12b | Real pointer on the macOS menu bar | Quartz click on `View` (209,15), then on `Toggle Sidebar` (item frame 180,36 293×24 by AX) | toggles | `sidebar = off` → `on` in `/tmp/v/config` (no-clock instance). Observation: while an NSMenu is open the app draws no frames (the clock stopped from the click until Esc / the pick), so a build log or goal pane does not update under an open menu | config | **pass** (note) |
| 12c | KaTeX math, d3 graph in the web window | R addendum: real clicks in the web content, `mac-drive.sh webshot` | typeset math; the graph drawn | KaTeX on `Rokickis-constant/`, d3 graph on `Dependency-Graph/`, see §Addendum (R) | `r_w1_index.png`, `r_w2_chapter.png`, `r_w3_graph.png` | **pass (R addendum)** |
| 12d | Drag-select auto-scroll, Markdown preview to the side, `N fixes` item | — | — | not run (time) | — | **not run** |

## Notes (no bug filed)

- A `.ideil-recover` file (`Defs.lean.ideil-recover`) appeared in `/tmp/rok4/RokickiConstant` after the first edit (I
  had not set `IDEIL_RECOVERY=off`) and stayed while the buffer was clean again (after Cmd-Z, after File ▸ Revert File)
  until Cmd-Q removed it. Matches the design (written on a kick, removed at clean close / quit); listed for R.
- With the external engine (rok4, 4.34.1) completion says `Not available with the external engine` and goal-term
  hover shows no box: the expected external-engine limits, not regressions.
- Window title (System Events) stays `<file> — IDEIL` while the in-window bar shows `<file> — rok4`.
- The status bar's file label switches between `…/Defs.lean` and `RokickiConstant/Defs.lean` as the engine text changes
  length, so the items to its right move by about 10 columns between frames (`q5_r7_status_layout_a` vs
  `q5_r7_engine_click_restart`); a click aimed from an older frame can land on the wrong item (QA7-505).

## Summary

| | count |
|---|---|
| rows | 46 (incl. sub-rows) |
| pass | 36 (several with notes) |
| note only | 1 (8b) |
| fail / partial | 3 (4a QA7-501, 9 QA7-502, 6e QA7-503) |
| still open (old row reproduces) | 1 (QA6-120) |
| not hit / not concluded / not run | 3 (11b QA6-102, 7d, 12d) |
| deferred (needs Screen Recording) | 2 (6h, 12c) → both **pass** in R's addendum below |

New bugs: **QA7-501..505** (0 × P1, 1 × P2, 4 × P3). Resolved deferred rows: QA7-101, QA7-102 (pass on real input),
QA7-104 (Ctrl-\ splits; Cmd-\ is 1Password's hotkey), QA6-120 (reproduces: stays open).

### Deferred (needs Screen Recording) — the 15-minute addendum after the VS Code restart

1. Hand pointer over links, buttons, thumbs, marks, `‹ ›`, `[+] [⟳]`, `≡`, status items (cursor shape).
2. Web window content: KaTeX math typeset on `Rokickis-constant/`, the d3 graph on `Dependency-Graph/` (network),
   one `webshot` of the strip `◀ ▶ ⟳ Lean`.
3. (Optional) a `mac-drive.sh shot` re-run of `mac-menu-check.sh` so its sidebar step is proven (QA7-504).

## Cleanup

Instances launched: 79979, 80653, 80809, 82357, 84633, 85625 (killed by my RSS guard at 17.3 GB), 85966, 86144, 86697;
all ended, none left (`ps`: no `IDEIL`, `ideil-engine`, `lean`, `lake`, `vbp`; no WebKit process newer than
2026-11-08). `/tmp/rok4`: `git status --short` empty (the hunk test was restored with `git checkout`). Preflight:
`VStd.lean` removed. `~/.config/ideil/` untouched (`config` 00:23, `scratch` 10:26, as before). `/tmp/v` kept
(config, sessions, clock shots).

## Addendum (R): Screen Recording granted

Who / when: R (Opus, solo, main checkout), 2026-11-09 14:50–14:55, on `274ecb4` + R's docs commits (no product
change). Screen Recording was granted to VS Code by the user's full quit and relaunch (≈ 13:40); probe
`screencapture -x /tmp/r/probe.png` → exit 0 (13:45, and again at 14:50 before this section). App: `dist/IDEIL.app` from
`mac-smoke.sh`'s `bundle-app --test` on the same tree, launched with `open -n --env IDEIL_CONFIG=/tmp/r/config/config
--env IDEIL_RECENT=off --env IDEIL_THEME=off --env IDEIL_SESSION=off --env IDEIL_SCRATCH_HISTORY=off --env
IDEIL_RECOVERY=off --env IDEIL_WEB_TRACE=1 dist/IDEIL.app --args /tmp/rok4/RokickiConstant/Defs.lean` (pid 52788,
`IDEIL_PID` pinned), real input only (`scripts/mac-drive.sh` `move` / `click` / `clickcell` / `menu` / `key`), pictures
with `screencapture` (cursor included with `-C`). Evidence `docs/qa/round5/shots/r_*.png` (git-ignored).

**1. Hand pointer (row 6h).** The pointer was moved onto each target and a 120×60 pt area around it captured with the
cursor (`screencapture -C -x -R`):

| Target (cell) | Pointer | Expected (`IdeilGui/Loop.lean` `shapeAt`) | Shot |
|---|---|---|---|
| `≡` in the command bar (6,0) | pointing hand | hand | `r_h_menu` |
| breadcrumbs `RokickiConstant` (36,1) | pointing hand | hand | `r_h_crumb` |
| tab label `Defs.lean` (30,1) and its `×` (39,1) | pointing hand | hand | `r_h_tab`, `r_h_tabx` |
| editor scrollbar thumb (139,4) | pointing hand | hand (M2) | `r_h_thumb` |
| panel scrollbar thumb (139,37) | pointing hand | hand (M2) | `r_h_pthumb` |
| status items `⑂ main` (10,39) and `external ✓` (70,39) | pointing hand | hand (`statusHit`) | `r_h_branch`, `r_h_engine` |
| reader tab button `[Open in Web View]` (53,6) and a chapter row (40,9) | pointing hand | hand (B2 `bpPointer?`) | `r_h_rbutton`, `r_h_chapter` |
| Build panel `[Cancel]` (32,29) | pointing hand | hand (B1 button row) | `r_h_cancel` |
| editor text (80,20) | I-beam | I-beam | `r_h_text` |
| file-tree row `Chi4.lean` (12,9) | arrow | default (only OUTLINE rows are hands in the sidebar, as VS Code) | `r_h_tree` |
| empty reader area (60,25) | arrow | default | `r_h_readerblank` |
| a link inside the web window (`Dependency Graph`) | pointing hand | WebKit's own | `r_h_weblink` |

Verdict: **pass** (every clickable target shows the hand, non-targets do not).

**2. Web window content (row 12c, and QA-2 / Q's "content deferred").**

- Blueprint ▸ Build and Serve by a real menu click → `http://127.0.0.1:8000/` answered 200 after **18 s**
  (cached `_out`), Build panel `[Build: vbp serve: serving :8000]` with `[Cancel]` and `Preview URL`, status
  `▤ blueprint :8000` (`r_a2_reader`).
- Blueprint ▸ Open → reader tab: `Built … · 9 chapters · 58 nodes · ✓ 58 ? 0 ○ 0`, chapter rows with counts,
  `[Rebuild] [Open in Web View] [Open in Browser]` (`r_a2_reader`).
- A real click on `[Open in Web View]` → the native `Blueprint` window (frame 1708,256 840×832, the saved
  `webFrame`) with the `◀ ▶ ⟳ Lean` strip and the site's index (title, compile info, Lean v4.34.1, contents)
  (`r_w1_index`).
- A real click on `2. Rokicki's constant` in the page → the chapter with **KaTeX-typeset math** (`q_k = p_{k+2}`,
  `k ≥ 0`, `q_0 = 3`, `k ↦ q_k`), Definition / Lemma boxes `✓ L∃∀N`, `uses` / `used by`, the Lean code blocks
  (`r_w2_chapter`).
- A real click on `Dependency Graph` → the **d3 graph** drawn (58 green nodes with edges; `Legend`,
  `View  Full Graph` correctly spaced (QA7-208), `Graph options`) (`r_w3_graph`).
- A real click on `◀` → back to the chapter page (`r_w4_back`).
- Known cosmetic, not IDEIL: at 840 pt the site's own header clips its title behind the search field
  (`Rokicki's` / `Search…`): the site's CSS at that width, not IDEIL's drawing.

Verdict: **pass**.

**3. `scripts/mac-menu-check.sh` sidebar step (QA7-504).** In R's regression (14:49, `dist/IDEIL.app`):
`sidebar: PASS (/tmp/ideil-menu-shots/sidebar-before.png -> /tmp/ideil-menu-shots/sidebar-after.png)`; both files are
real window captures with the title bar (`r_sidebar-before`, `r_sidebar-after`: the second has no sidebar). Verdict:
**pass** (the SKIP path of F-V is no longer taken).

**Cleanup.** View ▸ Close Web View, Blueprint ▸ Stop Server, Cmd-Q: no `IDEIL`, `vbp`, `http.server`, `lean`
process left (the two `ideil-engine` processes then running belonged to R's own engine test run), port 8000 closed,
`/tmp/rok4` `git status --short` empty. `~/.config/ideil/` untouched.

**Rows now:** 6h and 12c pass; nothing in V is deferred for want of a permission. Still not concluded / not run
(unchanged): 11b QA6-102 (by rule), 7d, 12d.

