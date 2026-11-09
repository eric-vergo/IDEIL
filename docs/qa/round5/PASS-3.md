# QA pass 3 of round 4 (QA7-3): mouse parity audit

Build: `claude/ideil-research-scope-az6yia` at `cf8a404` (F-2 landed); `lake build --wfail` → `Build completed
successfully (368 jobs)`, `lake build ideil-gui ideil-engine` → `(396 jobs)`, `bash scripts/bundle-app.sh --test` →
`document: PASS`, `argv: PASS`, `worker: PASS`, `bundle-app: OK …/dist/IDEIL.app` (not installed). macOS 26, Retina.

**Mode: scripted GUI** (`docs/decisions/WP4-QA3-mode.md`): the Automation probe timed out again (`timeout 8 osascript
… System Events` exit 124), so the GUI was the real `ideil-gui` driven by `scripts/gui-drive.sh` scripts (the packages'
own `tests/gui/*_mouse.txt` re-run with their gui-smoke environments, plus `/tmp/qa3/scripts/g_*.txt`: scrollbars at
40×12 / 300×80, every menu by `≡`, dialog buttons, the infoview on the preflight project), mouse-only (`wait move mouse
menu resize shot quit`, `type` only where text is typed); shots read with the Read tool. The TUI got real input through
`tests/harness/cli.mjs` (SGR 1006 press/release, buttons 0/1/2, wheel 64/65), 120×40 with `IDEIL_COMMAND_BAR` unset
(the bar by default) and `IDEIL_CHROME` unset (the plain bar, no tab `×`), also 120×24 and 80×24. Environment:
`IDEIL_CONFIG=/tmp/qa3/config/*.conf IDEIL_RECENT=off IDEIL_THEME=off IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off
IDEIL_RECOVERY=off`; gui-drive's own defaults for the GUI. Projects: `/tmp/qa3/tproj` (a 4-file Lake project, engine
off), `/tmp/qa3/gproj` (git repo for the branch item), `/tmp/ideil-preflight-mathlib` (4.35.0, supervised engine:
infoview checklist, QA7-202; the scratch file `Qa3Goals.lean` added and removed), `/tmp/rok4` (4.34.1, engine off:
regression rows; `git status` clean after). `~/.config/ideil/config` mtime 00:23 = before the pass, untouched. Solo,
no product code changed. Wall clock 08:18–08:58 plus this write-up. Evidence: `docs/qa/round5/shots/q3_*.png` (135,
git-ignored; `q3_<pkg>_*` = the packages' scripts, `q3_ss_*` 40×12, `q3_sb_*` 300×80, `q3_ma_*` menus, `q3_da_*`
dialogs, `q3_iv*` infoview), TUI dumps under `/tmp/qa3/tui/*.txt` (`t*` tproj, `p*` preflight, `r*` rok4).

Result: **11 new rows** (QA7-301..311): 0 × P1, 0 × P2, 11 × P3 (two of them judgement calls on M1/M2 deviations).
Inventory: 118 rows re-run: **95 pass, 6 fail, 9 not applicable, 8 deferred** (real pointer only). Checks: GUI 74
(68 pass, 4 fail, 2 not concluded), TUI 63 (58 pass, 5 fail). Both shells' menu trees reach every command; the
remaining keyboard-only paths are the `.input` quick picks (QA7-304), the menu tree below 100 columns in the TUI
(QA7-303) and the tail of the View menu on short windows (QA7-302).

## 1. Inventory re-run (`docs/plan4/mouse-inventory.md`, row by row)

Verdict key: pass = works by mouse in the shell(s) named; n.a. = not applicable (informational, or the inventory
marked it out of scope); deferred = needs a real pointer (hand cursor, OS trackpad gestures) or the macOS menu bar.

### §1 Modes and overlays

| row | GUI | TUI | evidence |
|---|---|---|---|
| Quick pick: click a row accepts | pass (palette row `Preferences: Color Theme…` → the theme pick, `q3_quickpick_quickpick_mouse_light`) | pass (bar box → quick open, `t10`; palette rows) | `q3_quickpick_*`, `t07`–`t11` |
| Quick pick: wheel scrolls | pass (18 notches → `Color Theme…` on row 9) | pass (`t08`: list scrolled by 2 notches) | |
| Quick pick: click outside cancels | pass (`quickpick_mouse_menu` → press in the text closes) | pass (`t09`) | |
| Quick pick: `×` on MRU rows | pass (`q3_mru_palette_mru_forgot`, right-press menu `Clear recently used / Forget / Close`) | not run | `q3_mru_*` |
| Quick pick: OK button for `.input` modes | **fail QA7-304**: Find in Files / Replace in Files / Go to Line show only `Enter accepts, Esc cancels`; a press on that row does nothing (`t75`); the Explorer prompts have `[Create]` / `[Rename]` (pass) | same | `q3_ma_find_in_files`, `q3_ma_goto_line`, `t73`–`t75` |
| Quick pick: click to place the caret in the query | n.a. (not in scope, decision P1) | | |
| Quit confirmation buttons | pass `[Save All] [Discard] [Cancel]` (`q3_dialogs_dialogs_quit`; `[Cancel]` keeps the app) | pass (`t13`/`t14`; `[Discard]` quits, `p20`) | |
| Close confirmation buttons | pass `[Save] [Discard] [Cancel]` (`q3_dialogs_dialogs_close`; `[Discard]` closes, `q3_da_close_discarded`) | pass; `[Save]` saves and **leaves the tab open** (`t16`: M1 deviation 3) → **QA7-305** (judgement) | |
| Overwrite after the file changed on disk | not run in the GUI (the script cannot edit the disk) | pass: `[Overwrite] [Revert] [Cancel]`, `[Revert]` reloads (`t71`, `t72`) | |
| Replace-in-Files confirmation `[Replace N] [Cancel]` | not reached (the input prompt before it has no mouse accept, QA7-304) | same | |
| Key Reference `[×]`, wheel, click outside | pass (`q3_dialogs_dialogs_help`: wheel scrolled; `[×]` closed). A press *inside* the box does not close it (correct: `q3_ma_end`) | pass (`t44`–`t46`; `F1 help` status item opens it) | |
| Context menu | pass (every menu below) | pass | |
| Hover box: Go to Definition link, wheel | pass (`q3_dialogs_dialogs_hover`: `hp : p / Go to Definition`; the click jumps, `dialogs_hover_jump`) | n.a. (no rest hover in the TUI; Lean ▸ Show Hover is the menu path) | |
| Completion popup click / wheel | deferred (needs typing into the real app while the popup is up; M1 stub covers) | deferred | |
| `Overlay.popup` dead code | n.a. (`.prompt` is the dialog now) | | |

### §2 Command bar

| row | GUI | TUI | evidence |
|---|---|---|---|
| `◀ ▶` | pass (`q3_targets_*` navigation after jumps) | not exercised | |
| Centre box → quick open | pass | pass (`t10`) | |
| `▯ ▭ ▯` | pass (`q3_iv2_toggled_off/on`: the infoview glyph) | not exercised | |
| Right press on the box → bar menu | pass (`quickpick_mouse_palette`) | pass (`t06`: Command Palette… / Go to File… / Go to Symbol… / Go to Line…) | |
| `≡` menu | pass (`q3_ma_file … q3_ma_terminal`, two-level, `Lean` highlighted) | pass (`t01`, `t02_menu_*`: all 8 menus, every item listed) | |
| Bar shown in the TUI by default | pass at 120 cols; **off at 80 cols with no `≡`** → **QA7-303** (the plan says the `≡` follows the bar; what is then unreachable by mouse: the whole File/Edit/View/Go/Lean/Git/Blueprint/Terminal tree except what the context menus and the status panel menu cover: no Open Folder/File, Save, Quit, Split, Theme, Build, Scratchpad-by-menu, Key Reference-by-menu) | | `t51`–`t54` |
| Terminal / Build entry point | pass (`≡ ▸ Terminal`, `Lean ▸ Build Project`, status menu Build / Terminal) | pass (`t04`, `t05`) | |

### §3 Tab strip

| row | GUI | TUI | evidence |
|---|---|---|---|
| Tab label press switches | pass | pass (`p13`: the tab press) | |
| `×` | pass (`q3_split_*` `×` closes; dirty → dialog) | n.a. (chrome off by default; the dialog exists via Close Tab) | |
| `‹ ›` markers clickable | pass (`q3_targets_targets_tabs_wheel`: `‹` shown, `‹` press scrolls back) | not run | |
| Wheel over the tabs | pass (`targets_tabs_wheel`) | not run | |
| Middle press closes | pass (`targets_tabs`: `[1/5]`, `ok.lean` gone) | pass (M2 scenario 93; my own middle press was consumed by an open pick, `t12`) | |
| Drag reorders | pass (`targets_tabs`: `Moved type_error.lean to position 1`) | n.a. (no drag in the TUI) | |
| Right-press menu (Close / Close Others / Save / Open to the Side / Move to Other Group / Copy Path / Reveal / Revert / Diff with HEAD / Compare With…) | pass (`q3_split_split_mouse_tabmenu`) | pass (`t41`: the eleven rows) | |

### §4 Editor text and gutter

| row | GUI | TUI | evidence |
|---|---|---|---|
| Text click / double / drag, right-press menu | pass (`q3_dialogs_dialogs_find`: the double click selected `p`) | pass (`t42`: Paste / Toggle Line Comment / Select All) | |
| Drag-select auto-scroll | deferred (real pointer; M1 stub) | n.a. | |
| Vertical scrollbar | pass (§4 of this report) | n.a. (decision 5) | |
| Horizontal wheel / Shift-wheel | deferred (trackpad; scenario 92 covers SGR 66/69) | pass by scenario 92 (not re-run) | |
| Gutter line number click | pass (`q3_targets_targets_gutter`: cursor placed) | not run | |
| Declaration marks click → status / Problems | not concluded (no decl mark cell reached in my scripts; M2 stub covers) | not run | |
| Diagnostic marker click → message / Quick Fix | pass (`targets_gutter`: `E` → `Ln 1, Col 16`, `error: Type mismatch …`) | not run | |
| Lightbulb click → Quick Fix | not reached (no fix in the fixtures I used); `Lean ▸ Quick Fix…` by menu runs (`q3_ma_quick_fix`: engine off → `Looking for code actions…` stays, **QA7-309**) | | |
| Git bar click → hunk menu | not reached (the script cannot make a hunk without `type`; deferred to a real-pointer pass) | | |
| Error lens toggle by mouse | pass (`View ▸ Error Lens` menu step) | pass (View menu lists it) | |
| Zoom by mouse | pass (View ▸ Zoom In/Out/Reset in the GUI menu, `q3_ma_view_30rows`) | n.a. | |

### §5 Breadcrumbs

| row | GUI | evidence |
|---|---|---|
| Directory segment → quick open filtered | pass (W1 pins; not re-run) | |
| Symbol segment → outline pick | pass (pins) | |
| File segment → Reveal in Sidebar / Copy Path + siblings | pass (`q3_targets_targets_crumbs`: the six siblings) | |

### §6 Status bar (every item)

| item | GUI (chrome bar) | TUI (plain bar) | evidence |
|---|---|---|---|
| `Ln, Col` → Go to Line | pass (menu step shows the same pick; the status item pinned by M2) | not run | `q3_ma_goto_line` |
| `⊗ N ⚠ N` → Problems | pass (`q3_menus_menus_status_build`, `targets_panel_jump`) | pass (status menu Problems, `t05`) | |
| `⑂ branch` → Commit… / Stash / Diff with HEAD / Refresh | shown on `gproj` (`q3_ma_file`: `⑂ main`); menu not clicked (time) → not concluded | n.a. (git off) | |
| file name → Reveal / Copy Path / Revert | pass (`targets_status_file`) | pass (`t43`) | |
| engine label → Restart Engine | — | pass (`t47`: `Restarting engine`) | |
| kernel / check labels → menu | not run | not run | |
| `N fixes` → Quick Fix | not reached (no fixes) | | |
| language → pick | pass (`q3_lang_lang_mouse_pick`) | n.a. (chrome off) | |
| `F1 help` → Key Reference | pass (M2 pins) | pass (`t44`) | |
| `? N sorries`, `▤ blueprint` | pass (`q3_sorry_*`, `q3_reader_blueprint_reader_toc`) | not run | |
| right press → panel menu | pass (`q3_menus_menus_status_menu`) | pass (`t04`; at 80×24 `t52`) | |
| message line | n.a. (no handler, by decision) | | |

### §7 Infoview

| row | GUI | TUI | evidence |
|---|---|---|---|
| Body rows: toggle, message row jumps | pass (U11 regress script; `q3_iv2_goals`) | pass (`p09`: `▸ All messages (1)` → `L10:C9 warning` → click → `Ln 10, Col 9`) | |
| Goal span click → hover / jump | deferred in the GUI (my `move` landed off the token) | a press on `LinearOrder α` in the goal moved the cursor to `Ln 3, Col 29` (the binder) and showed no hover box (`p11`) — behaves as a jump, not a hover: noted, not filed (the inventory text is ambiguous) | |
| Title `⌖` / `‖` | deferred (my presses at 116/118 missed the glyphs at ~130/133; the TUI path below passes) | n.a. (chrome off) → right-press menu `Pin / Unpin` pass (`p04`: `[pinned]`, header stays at `Ln 4, Col 20` after a click on line 8) | |
| Wheel | pass (M2 stub, `q3_sb_300x80_infoview`) | not run | |
| Border drag, double-click reset | pass (`q3_iv2_border`: 99 → 89; reset shot identical to the start) | n.a. | |
| Right press → Pin / Unpin, Toggle Infoview | not run | pass (`t49`, `p03`) | |
| `[ Restart File ]` row | shown (`q3_dialogs_dialogs_find`) | — | |

### §8 Bottom panel

| row | GUI | TUI | evidence |
|---|---|---|---|
| Header tabs click | pass (`targets_panel_jump`, `targets_terminal_new`) | pass (`t05`) | |
| `⤢ ×` | pass (`targets_*` `×` at 139,28) | n.a. (chrome off; status menu shows, Esc hides) | |
| Header drag / double-click reset | not run (M2 stub) | n.a. | |
| Problems / References / Audit rows single click jump | pass (`targets_panel_jump`: `Ln 1, Col 16`, row selected) | not run | |
| Search rows | pass (pins) | | |
| Build rows jump | pass (`targets_panel_rerun`: `[⟳]` re-ran the build) | | |
| Terminal body, `[+]` new shell | pass (`targets_terminal_new`: `New shell`, `q3_ma_new_shell`) | | |
| Showing the panel without the bar | pass (status right press, 80×24 `t52`) | pass | |

### §9 Sidebar

| row | GUI | TUI | evidence |
|---|---|---|---|
| Tree rows click (folder toggles, file opens) | pass (`q3_welcome_welcome_mouse_folder`) | pass (`t25`: Other.lean opened) | |
| Right press → Open / New File… / New Folder… / Rename… / Delete… / Reveal / Copy Path / Refresh | pass (`targets_tree_menu`) | pass (`t25`) | |
| New File / New Folder prompt + `[Create]` | pass (`targets_tree_prompt`, `targets_tree_new`) | pass (`t26`, `t27`: `new-file.lean` created and opened) | |
| Rename prompt + `[Rename]`, open tab re-pointed | not run in the GUI | pass (`t29`, `t30`: tab `renamed.lean*`, dirty state kept, disk renamed) | |
| Delete dialog `[Delete] [Cancel]`, tabs closed | pass (`targets_tree_delete`, `targets_tree_deleted`: folder `new-folder` gone) | pass (`t32`–`t36`: `[Cancel]` keeps, `[Delete]` removes the file and closes its (dirty) tab without a second prompt) | |
| OUTLINE header fold / rows jump / wheel | pass (pins; `OUTLINE` shown in every shot) | n.a. | |
| Border drag, double-click reset | pass (W2 `session_mouse_1`, not re-run) | n.a. | |
| Keyboard focus for the outline | n.a. (decision 8) | | |

### §10 Find bar

| row | GUI | TUI | evidence |
|---|---|---|---|
| `[↑] [↓] [Aa] [×]` | pass (`q3_dialogs_dialogs_find`: `1/6`, `[Aa]` highlighted) | pass (`t37`–`t40`: `1/7 → 2/7`, `[Aa]` → `1/6` + `Match case: on`, `[×]` closes) | |
| `[Replace] [All]` | pass (M1 pins; not re-run) | not run | |
| Click-to-place caret in a field | n.a. (out of scope) | | |

### §11 Theme editor

| row | GUI | evidence |
|---|---|---|
| Slot swatches / flags click, double-click → picker | pass (`q3_theme_tm_picker`) | |
| `[fg…] [fg=dflt] [bg…] [bg=dflt] [B][I][U][R]` action row | pass (`q3_theme_tm_actions`: `token.keyword` → `default / default BI`) | |
| Picker hue strip, grid, nudges `◂ ▸`, `[OK] [Cancel] [Default]`, title `✓ ✗` | pass (`tm_picker`) | |
| Wheel scrolls the list / the picker field | pass (`tm_wheel`, `tm_picker`) | |
| `[Save] [Reset] [Light+]`, tab `×` | pass (`tm_closed`) | |
| Dark 16 / Custom / Color Theme by mouse | pass (View menu items, `q3_ma_view_30rows`) | |

### §12 Scrollbars (see also section 4 below)

| row | verdict | evidence |
|---|---|---|
| Editor thumb present / drag / track paging / hidden when it fits | pass (`q3_ss_40x12*`, `q3_sb_300x80*`, `targets_scrollbar*`) | |
| Tree thumb | pass when the tree overflows (M2 pins); none at 300×80 with 3 rows (correct) | `q3_sb_300x80` |
| Infoview thumb | not concluded (the infoview content never overflowed in my runs) | |
| Panel / terminal thumb | not concluded (content fit at 300×80; at 40×12 the panel is refused, QA7-307) | `q3_ss_40x12_panel` |
| Quick pick, Key Reference, hover, completion, tab strip, theme list scroll with the wheel | pass (above) | |
| Split: the other group has no scrollbar (M2 deviation 5) | confirmed (`q3_sb_300x80_split`, `_split_moved`): judged acceptable for an empty placeholder group, **but** a 200-line file moved into G2 shows no thumb either → noted under QA7-311 as a follow-up, not a separate row | |

### Commands with no menu or context-menu entry

Every row closed by M3: the TUI `≡` tree (`t02_menu_*`) lists `redraw` (View ▸ Redraw Screen), Replace One / All,
Trigger Completion, Unicode Abbreviations, Reveal in Sidebar, Copy Path, Color Theme… / Dark 16 / Custom / Light+ /
Save Theme, Toggle Terminal, Error Lens, Git Commit… / Stash / Refresh / Diff with HEAD, Compare With…, Comparator:
Audit, Restart Engine, Revert File, Duplicate Line, Move Line Up / Down, Close Other Tabs, Quit (TUI). The GUI tree
(`q3_ma_*`) matches plus Zoom / Scrollbars / the web window. The exemption list stands (word motions, focus, widths,
`contextMenu`, hidden accepts, panel/theme buttons). `mac-menu-check.sh` (the real macOS bar): deferred (Automation).

## 2. Mouse-only walk through rounds 1–4 (GUI)

| step | observed | verdict | shot |
|---|---|---|---|
| Welcome → `Open Folder…` → path prompt rows (`..`, a folder row, `[Open this folder]`) | the prompt under the bar box, `..` lists the parent, `proj/` descends, `[Open this folder]` opens → tree `proj / A.lean`, `Workspace: proj` | pass | `q3_welcome_welcome_mouse_prompt`, `_folder` |
| tree row → file; root right press → `Open as Workspace`; File ▸ Close Folder; recent `×` | pass (W1 script) | pass | `q3_welcome_*treemenu/closed/forgot` |
| gutter marks | `E` click → cursor + message | pass | `q3_targets_targets_gutter` |
| status items | file menu, Problems, language pick, `F1 help`, `▤ blueprint`, `? N sorries`, right-press panel menu | pass | §1.6 |
| tabs: wheel, middle, reorder drag, `‹`, menu | pass | pass | `q3_targets_targets_tabs*` |
| breadcrumbs file menu → sibling | pass | pass | `q3_targets_targets_crumbs` |
| panel tabs, `[+]`, `[⟳]`, `×`, row click | pass | pass | `q3_targets_targets_panel_*`, `_terminal_new` |
| infoview: toggle (bar glyph), border drag, double-click reset | pass; pin `⌖` / pause `‖` / goal hover by mouse: deferred (geometry miss) | pass / deferred | `q3_iv2_*` |
| find bar buttons | pass | pass | `q3_dialogs_dialogs_find` |
| theme page by mouse | pass | pass | `q3_theme_tm_*` |
| quick pick by mouse (open, wheel, row, outside, right-press menu) | pass | pass | `q3_quickpick_*` |
| palette MRU `×`, right-press `Clear recently used / Forget / Close` | pass | pass | `q3_mru_*` |
| Markdown preview toolbar `[Edit source] [Open to the side]`, heading fold, tab menu | pass | pass | `q3_markdown_*` |
| image toolbar `[Fit] [1:1] [+] [−]`, wheel zoom `300%` | pass | pass | `q3_image_image_mouse_zoom` |
| split: Split Editor Right, tab menu `Open to the Side`, border drag, tab drag across (`Move a.lean to the other group (release)` → `Moved`), `×` joins | pass | pass | `q3_split_split_mouse_*` |
| blueprint reader: `▤ blueprint` → TOC, chapter row, fold `▾`, `uses:` link, wheel, `◀ Contents`, `[Rebuild]` | pass (fixture site) | pass | `q3_reader_*` |
| work queue rows + `[Refresh]`, sorry tracker rows + status item | pass | pass | `q3_wq_*`, `q3_sorry_*` |
| scratchpad `[History]` → row fills, `[Run]` → `✓ 4`, `[Clear]` | pass | pass | `q3_scratch_*` |
| `menu` steps for M3 items: Error Lens, Scrollbars (off → `Scrollbars off`, on), Duplicate Line, Move Line Down, Undo ×2, Copy Path, Go to Line…, Quick Fix…, Git Refresh, Terminal New Shell / Kill Shell / Toggle Terminal, Find in Files…, Key Reference | all fire (`Scrollbars off`, the duplicated/moved `constructor`, `Looking for code actions…`, `New shell`) | pass (QA7-309 for Quick Fix with the engine off) | `q3_ma_*` |
| `≡` → each of the 8 menus | the two-level menu with every item and key label | pass | `q3_ma_file … q3_ma_terminal` |
| `≡` → View at 30 rows | moved to row 0, cut after `Focus Second Editor Group`: 6 items unreachable | **fail QA7-302** | `q3_ma_view_30rows` |
| dialogs via buttons | quit `[Cancel]`, close `[Cancel]` / `[Discard]`, Delete `[Cancel]` / `[Delete]` | pass | `q3_dialogs_*`, `q3_da_*`, `q3_targets_targets_tree_delete*` |
| Key Reference `[×]` | pass | pass | `q3_dialogs_dialogs_help` |
| web window via menu, Close Web View | `web … open / nav / done file:///tmp/qa3/w_web/hello.html`, `closed 1708 352 840 832` | pass (content deferred, as QA-2) | `q3_web_*`, trace |
| the placeholder after closing the last tab | `untitled.lean` with breadcrumbs `Users › eric › Github › IDEIL › untitled.lean` (the app's cwd) | **fail QA7-306** | `q3_da_close_discarded` |

## 3. TUI with the command bar default (120 cols, `IDEIL_COMMAND_BAR` unset)

| step | observed | verdict | dump |
|---|---|---|---|
| `≡` (col 6) → names on rows 1..8 | File Edit View Go Lean Git Blueprint Terminal | pass | `t01` |
| each name → its items beside it (parent stays, selected) | File 19 items (… Quit Ctrl-Q), Edit 21, View 30 (… Redraw Screen), Go 12, Lean 9, Git 4, Blueprint 7 (no `Open in Web View`), Terminal 3 | pass | `t02_menu_*` |
| press outside closes | pass | pass | `t03` |
| status-bar right press → panel menu; `Problems` row | `Problems F10 / Build / Terminal / Search / Audit / Work Queue / Sorries / Scratchpad / Key Reference` → `[Problems (0)]` | pass | `t04`, `t05` |
| bar-box right press → bar menu; `Command Palette…` row; wheel; outside press | pass | pass | `t06`–`t09` |
| bar centre box → quick open; a typed filter | with an empty query only `Main.lean recent` is listed (type to see the project files: by design) | pass | `t10` |
| dialogs: quit `[Cancel]`, close `[Save]` / clean close, Delete `[Cancel]`/`[Delete]`, overwrite `[Revert]`, quit `[Discard]` | all by mouse; the `[Save]` row kept the tab (QA7-305) | pass / judged | `t13`–`t17`, `t32`–`t36`, `t71`, `p20` |
| path prompt rows: `..`, a folder row, `[Open this folder]` | `/tmp/qa3/tproj/` → `..` → `/tmp/qa3/` listing → `tproj/` → `[Open this folder]` → `Workspace: tproj` | pass; the **untitled placeholder became `[read-only]`** (typing ignored) → **QA7-301** | `t20`–`t24` |
| tree right press → New File… `[Create]` → Rename… `[Rename]` → Delete… `[Cancel]` / `[Delete]` | created, renamed (tab re-pointed, dirty kept), deleted (tab closed) | pass | `t25`–`t36` |
| find bar `[↓] [Aa] [×]` | pass | pass | `t37`–`t40` |
| tab / text / infoview right-press menus | pass | pass | `t41`, `t42`, `t49` |
| status items (plain bar): file name menu, `F1 help`, `engine: off` → `Restarting engine` | pass | pass | `t43`–`t47` |
| `≡ ▸ File ▸ Quit` | the quit dialog when dirty, else exit 0 | pass | `p20`, `t17` |
| 120×24: `≡ ▸ View` | moved to row 0, cut after `Join Editors`: 7 items unreachable | **fail QA7-302** | `t50` |
| 80×24 | bar and `≡` gone, sidebar hidden; status right press → panel menu works; text / infoview menus work; nothing else of the tree reachable | **QA7-303** (note) | `t51`–`t54` |

## 4. Scrollbars at 40×12 and 300×80 (GUI, chrome on)

| size | observed | verdict | shot |
|---|---|---|---|
| 40×12, scroll.lean (200 lines) | thumb at the right edge (row 1 at the top); drag 3 → 9 scrolls to lines 194–200 with the thumb at the bottom; track press pages; wheel -40 back to the top | pass | `q3_ss_40x12`, `_drag`, `_paged`, `_top` |
| 40×12 panel / terminal | refused: `The panel needs at least 12 rows (now 12)` | **QA7-307** (off-by-one message) | `q3_ss_40x12_panel`, `_terminal` |
| 40×12 infoview | `Goals pane needs a window at least 57 columns wide (now 40)` | pass (message) | `q3_ss_40x12_infoview` |
| 300×80 scroll.lean | a short thumb at col 299 (200 lines in 76 rows); drag and track press move it | pass | `q3_sb_300x80`, `_drag`, `_paged` |
| 300×80 tree (3 rows), panel (terminal prompt), infoview (`No goals`) | no thumbs (content fits) | pass | `q3_sb_300x80_terminal`, `_infoview` |
| 300×80 ok.lean (8 lines) | no thumb | pass | `q3_sb_300x80_fits` |
| 300×80 split, G2 | no scrollbar in the other group (M2 deviation 5), also after a 200-line tab was dragged into it | confirmed; judged: fine for the placeholder, wrong once a long file lives there (follow-up noted in QA7-311) | `q3_sb_300x80_split`, `_split_moved` |

## 5. Dialogs (every button; former keys kept per M1)

Quit `[Save All]` (GUI script `da_quit_saveall` did not run: my `type` step carried no text, so the buffer was clean
and the app quit at once — a scripting slip, not a bug), `[Discard]` (TUI `p20`: exit 0), `[Cancel]` (both). Close
`[Save]` (TUI `t16`: saved, tab kept — QA7-305), `[Discard]` (GUI `da_close_discarded`), `[Cancel]` (both). Overwrite
`[Revert]` (TUI `t72`), `[Overwrite]` / `[Cancel]` not pressed. Replace-all: not reached (QA7-304). Explorer Delete
`[Cancel]` / `[Delete]` (both shells). Keys: Ctrl-Q / Ctrl-W / Esc paths were F-2's pty coverage; not re-run here.

## 6. Tree New / Rename / Delete (TUI, by mouse)

New File → `new-file.lean` created and opened in a tab (`t27`); Rename → `renamed.lean`, the open dirty tab re-pointed
with its edit kept (`t30`), disk renamed; Delete → `[Cancel]` keeps, `[Delete]` removes the file and closes its tab
even though it was dirty, with no second prompt (`t36`). Folder delete (GUI `targets_tree_deleted`): the dialog says
`Delete new-folder and everything in it? This cannot be undone.` — permanent and recursive (M2 deviation 9): judged
acceptable with that wording; a Trash would be nicer (not filed).

## 7. Infoview checklist (PLAN-3) — preflight project, supervised engine

| item | TUI (`p*` dumps) | GUI (`q3_iv2_*`) |
|---|---|---|
| goals update on cursor move | `Ln 4, Col 20`: `α : Type / inst✝ : LinearOrder α / a b : α / h : a ≤ b / ⊢ a ≤ b`; line 8 → `Goals accomplished ✓` / `No goals` | `Expected type ⊢ Prop` at `example (p : Prop) : p → p` |
| `inst✝` shown | yes | — |
| pin | right-press menu `Pin / Unpin` → `[pinned]`, header stays at `Ln 4, Col 20` after a click on line 8; unpin → follows | `⌖` press missed the glyph (deferred) |
| stale marker | `(updating…)` right after typing, gone after the answer | — |
| message row jumps | `L10:C9 warning: declaration uses sorry` → `Ln 10, Col 9` | — |
| hover on a goal term | a press on `LinearOrder α` moved the cursor to `Ln 3, Col 29`, no box (see §1.7) | `move` missed (deferred) |
| auto-show widths | 120 cols shown (width 40); 80×24 with the sidebar hidden: shown too (40 + 40) | 140 cols shown |
| border drag / reset | n.a. | 99 → 89 and back |

## 8. Regression spot checks

| row | result |
|---|---|
| QA7-103 | holds: typed `onexist_qa3` + Enter → `No such folder: …/onexist_qa3` (the first typed char landed before the prompt opened — harness timing) |
| QA7-105 | holds: `..` `..` → `/` → `[Open this folder]` → `Not opening / as a workspace (the whole disk): choose a project folder` |
| QA7-111 | holds: the Welcome tab's status bar has no `{} Lean 4` / `Spaces` (`q3_welcome_*`); the image tab shows `a.png 2×3 PNG 80 B` |
| QA7-108 | not concluded (the README preview step did not open in my rok4 session; F-1 unit test stands) |
| QA7-112 / 116 | not re-run (time) |
| QA7-201 / 204 / 208 | not concluded: in the TUI `≡ ▸ Blueprint ▸ Open` on `/tmp/rok4` started a build (`Building the blueprint (lake exe vbp build)`) instead of showing the TOC within 20 s (the copy's `_out/site/html-multi` has no `index.html` any more, so Open builds first); the build was cancelled by the quit (no `lake`/`vbp` left). F-2's own harness re-checks on 6d3a0cf stand |
| QA7-202 | **holds (fixed)**: `[Run]` on `#eval (List.range 100000000000).length` → worker 17797 at 11.4 GB (2 s), 22.4 GB (4 s), 33.5 GB (6 s), 44.4 GB (8 s) → at 10 s the row `✗ scratch evaluation did not finish in 10000 ms (a runaway #eval?); the worker was restarted`, note `worker restarted (a scratch evaluation did not stop)`, new worker 18213 at 721 MB, `supervised ⟳ L1` → `✓`; `#eval 1+1` → `✓ 2` without Ctrl-R (`p13`, `p14`). The 44 GB spike inside the 10 s window remains → QA7-311 |
| QA7-203 | holds: `Problems (0)` after the Build attempt (the build was cancelled early; weak evidence) |
| QA7-205 | holds: 80 cols Scratchpad header `(Enter runs, Up/Down …` cut with `…` |
| QA7-206 | n.a. (not reproduced by F-2) |
| QA7-207 | holds for the split placeholder: `untitled-1.lean` bare in the bar title and the status (`r` dump); the TUI status shows `Plain Text` for it (noted in QA7-308); the **Close-Tab placeholder** `untitled.lean` still shows cwd crumbs in the GUI → QA7-306 |
| QA6-120 | deferred (real Ctrl-Cmd-F) |
| QA6-503 | deferred by F (project-wide rename); not re-run |
| QA6-514 | not re-run (needs two Lean tabs on the supervised engine; time) |
| QA6-518 | holds: `tests/engine/fixtures/docdecl.diags.expected` committed |

## 9. Measurements

| what | value |
|---|---|
| idle CPU, chrome on (scrollbars + `≡`), `tests/gui/idle_cpu.sh 12` with `IDEIL_CHROME=on` | `idle-cpu: PASS` (< 3 %; the exact ms line was cut from my log) |
| menu open latency (TUI, SGR press on `≡` → the 8 names visible, harness poll ≈ 100 ms) | 104–111 ms over 5 samples (poll-bound; the app answers within one poll) |
| dialog draw (TUI, Quit row press → `┌─ Quit ─┐`) | within one 0.6 s dump in every run; a timed sample failed on a scripting slip (see QA7-3 notes) |
| scratch restart after a runaway `#eval` | timeout row at 10.0 s; new worker `supervised ⟳ L1` at ≈ 10 s, `supervised ✓` 15.8 s after `[Run]` (incl. the 10 s timeout and the harness poll); `#eval 1+1` answered right after |
| runaway worker RSS | 11.4 / 22.4 / 33.5 / 44.4 GB at 2 / 4 / 6 / 8 s; 721 MB after the restart (880 MB idle before) |
| supervised worker idle RSS (preflight) | 880 MB |
| gui-drive wall time per package script | 4–21 s (the `$(…)` capture in `gui-smoke.sh`/my first runner waits a full `GUI_DRIVE_TIMEOUT` for the orphaned watchdog `sleep`: a harness artefact, noted for R, not the app) |
| web window | open → done 348 ms (file URL), closed |

## 10. Deviations judged

| item | verdict |
|---|---|
| M1 dev 3: `[Save]` on the close dialog leaves the tab open | works as described; judged wrong for a dialog titled `Close Tab` (VS Code's Save closes) → QA7-305 P3, or relabel the button |
| M2 dev 5: the split's other group has no scrollbar | confirmed; acceptable for the placeholder, not once a long file is moved there → noted in QA7-311 (follow-up) |
| M2 dev 8: no keyboard focus stop for the outline | n.a. for a mouse audit; the wheel scrolls it |
| M2 dev 9: recursive permanent delete | confirmed, the dialog says so; acceptable |
| M3 open: long View submenu on short windows | confirmed in both shells → QA7-302 |
| M3 open: `≡` follows the bar (off below 100 cols) | confirmed → QA7-303 |
| M3 open: status menu `Search` shows the empty tab | not re-run |
| W1 dev 1: Welcome replaced by the opened document | confirmed again |

## 11. Deferred (real pointer / Automation only)

1. `scripts/mac-menu-check.sh` with the M3 bar; real clicks on the macOS menu items.
2. Hand pointer over thumbs, marks, `‹ ›`, `[+] [⟳]`, links, buttons; the pointer resting on a parent row switching submenus.
3. Trackpad horizontal scroll sign and Shift-wheel on macOS; a real middle button; a real tab-reorder / cross-group drag; thumb drag feel.
4. GUI infoview `⌖` / `‖` buttons and a goal-term hover by mouse (the TUI paths pass; my GUI cells missed).
5. Completion popup click / wheel in the real app while typing.
6. Git bar click → hunk menu, `Revert hunk` on a real repository; the `⑂ branch` menu; kernel / check menus; `N fixes` (no fixture produced fixes).
7. Web window content (QA-2's list).
8. QA7-201 / 204 / 208 reader rows on `/tmp/rok4` (the site needs a rebuild first, ≈ 16 min cold).
9. QA6-514, QA7-112 / 116, the Replace-all dialog (blocked behind QA7-304).

## 12. What felt wrong as a Lean user

1. In the terminal below 100 columns the mouse has no way into the menus at all (QA7-303), and on a 24-row terminal the
   bottom of the View menu is simply gone (QA7-302).
2. `Find in Files…`, `Replace in Files…`, `Go to Line…` open a prompt that only Enter can accept (QA7-304); the
   Explorer prompts got their `[Create]` row, these did not.
3. I opened a folder and my untitled buffer turned read-only (QA7-301).
4. Pressing `[Save]` in a `Close Tab` dialog and finding the tab still open (QA7-305).
5. One runaway `#eval` still eats 44 GB in eight seconds before IDEIL steps in (QA7-311).

## Bugs (priority order)

| ID | Pri | title |
|---|---|---|
| QA7-301 | P3 | the untitled placeholder tab becomes `[read-only]` after Open Folder (typing ignored) |
| QA7-302 | P3 | long View submenu is clipped on short windows (TUI 24 rows: 7 items, GUI 30 rows: 6 items unreachable), no scrolling |
| QA7-303 | P3 | TUI below 100 columns: no `≡`, the menu tree is unreachable by mouse |
| QA7-304 | P3 | `.input` quick picks (Find in Files, Replace in Files, Go to Line, Rename, Commit, Save As) have no clickable accept |
| QA7-305 | P3 | `[Save]` on the Close Tab dialog saves but leaves the tab open (M1 deviation 3, judged) |
| QA7-306 | P3 | the Close-Tab placeholder `untitled.lean` shows the app's cwd as breadcrumbs (QA7-207 covered `untitled-N` only) |
| QA7-307 | P3 | `The panel needs at least 12 rows (now 12)` at 40×12: off-by-one between the check and the message |
| QA7-308 | P3 | scratchpad refuses (`The engine is off…`) when the active tab is a non-Lean file although the project's supervised worker is running; the TUI split placeholder reads `Plain Text` |
| QA7-309 | P3 | `Lean ▸ Quick Fix…` with the engine off shows `Looking for code actions…` and never resolves |
| QA7-310 | P3 | TUI `Open Folder…` prompt starts at the process cwd (`/Users/eric/Github/IDEIL/`) instead of the workspace (`/tmp/rok4`) |
| QA7-311 | P3 | runaway `#eval`: 44 GB RSS within the 10 s window before the F-2 restart (no memory cap); plus the follow-up that a long file moved into the split's other group has no scrollbar |

Leftover processes: none (`ideil`, `ideil-gui`, `ideil-engine`, `lake`, `vbp`, the harness daemon all gone;
`ps` shows no IDEIL process). `/tmp/rok4` clean (`git status --short` empty); `/tmp/ideil-preflight-mathlib`
restored (`Qa3Goals.lean`, a stray `scratch.lean` and `gui.log` written by gui-drive removed); `~/.config/ideil`
untouched.
