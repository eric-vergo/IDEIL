# QA pass 1 of round 4 (QA7-1): opening, session, palette MRU, theme mouse, languages, Markdown, images

Build: `claude/ideil-research-scope-az6yia` at `37ed060`; `lake build --wfail` (326 jobs), `lake build ideil-gui
ideil-engine` green; `bash scripts/bundle-app.sh --install` tail: `== codesign (-)`, `356M …/dist/IDEIL.app`,
`== installed /Applications/IDEIL.app`, `bundle-app: OK …/dist/IDEIL.app`. macOS 26, Retina, Lean 4.35.0.
GUI: real input through `scripts/mac-drive.sh` (`IDEIL_PID` pinned per instance; every instance launched with
`open -n --env IDEIL_CONFIG=/tmp/qa1/config --env IDEIL_SESSION=/tmp/qa1/sessions --env IDEIL_THEME=/tmp/qa1/theme.conf
--env IDEIL_RECENT=/tmp/qa1/recent`), window captures read after each step. TUI: `tests/harness` (port 47931,
same four variables plus `IDEIL_CHROME=on IDEIL_GIT=on IDEIL_INFOVIEW_AUTO=on`, mouse as SGR sequences).
Project: `/tmp/rok4` (full copy, its `git status` = the three bump files + `.copy-*`); fixtures copied to
`/tmp/qa1/fx`. Solo, no product code changed. Wall clock 21:20–22:45. Evidence: `docs/qa/round5/shots/q1_*.png`
(git-ignored by `docs/qa/**/*.png`). No macOS permission prompt appeared during this pass.

Result: **16 new bugs** (QA7-101..116): 1 × P1, 3 × P2, 12 × P3. The P1 is a GUI instance that, after receiving
`open -a IDEIL.app <folder>` / `<file>` while running (the Dock-drop path), opened nothing and later stopped reacting to
all input including Cmd-Q (deadlock between the Lean thread and the main thread's idle block, `sample` below). That
instance (pid 30568, launched by this pass with the `/tmp/qa1` env) **could not be terminated by me** (the session's
permission policy refused a kill); it is still running and needs `kill 30568` by the user.
Checks (rows below, approximate): GUI ≈ 90 (≈ 72 pass, 13 fail, the rest not concluded or not done), TUI ≈ 24 (21 pass, 3 fail).

## 1. Opening experience (W1)

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| launch with nothing (`open -n -a`) | Welcome, no alert | pass: Welcome tab, no alert, cwd `/` → no tree | pass (`ideil` in `/tmp`: Welcome, tree of `/tmp`) | `q1_welcome_noargs`, `q1_welcome2` |
| Welcome `Open Folder…` | native panel | pass: NSOpenPanel "Open a folder as the IDEIL workspace" | path prompt (pass) | `q1_openpanel` |
| panel → `/tmp/rok4` → Open | tree, `— rok4`, git marks, engine | pass: tree, bar `… — rok4`, `M`/`?` marks, Chi4 → `supervised ✓`, one `ideil-engine` child | pass (git marks in TUI tree) | `q1_openfolder_rok`, `q1_chi4_open` |
| keys after the panel closes | editor gets keys | **fail QA7-102**: window not key (AX `focused` false), Down ignored; `activate` does not help, a click does | — | `q1_after_panel_keys`, `q1_focus2..4` |
| `File > Open File…` | panel, any type | pass (README.md opened; panel lists all types) | prompt (pass) | `q1_openfile_panel`, `q1_openfile_readme` |
| `File > Open Recent…` rows, `×` | list, forget | pass: rows, `×` removed the row and the `recent` line | — | `q1_openrecent`, `q1_recent_x` |
| `File > Close Folder` | Welcome | pass: `Closed folder RokickiConstant`, sidebar empty, open tabs kept | — | `q1_closefolder`, `q1_closefolder2` |
| Welcome project row click | switch root | pass | — | `q1_welcome_project_row` |
| tree folder right press → `Open as Workspace`, and back | re-root; read-only rule | pass: `Workspace: RokickiConstant (8 tabs outside it are read-only; 1 modified one stays editable until saved)`, dirty README keeps `*` and stays editable | — | `q1_tree_ctx2`, `q1_ws_switch` |
| `open -n -a IDEIL.app /tmp/rok4` | folder = root, session restored | pass | — | `q1_restore_folderarg` |
| `open -n -a IDEIL.app …/Defs.lean` | root from file | pass (root `rok4`, Defs active) | — | `q1_filearg` |
| `open -a IDEIL.app /tmp/qa1/fx` / `ok.lean` to the running app (Dock drop; the drag itself was not scriptable) | folder/file opened in the running window | **fail QA7-101 (P1)**: nothing opened; that instance later ignored all input and Cmd-Q | — | `q1_open_a_running`, `q1_open_a_file`, `q1_30568b` |
| path prompt: rows, click descends, `..`, `[Open this folder]`, Tab | as W1 | rows and typing pass; click results captured, not re-checked (`q1_pp_*`) | pass: click on `c3-real/` descends, `..` goes up, `/tmp/rok` Tab → `/tmp/rok4/` with listing, Enter opens | `q1_pathprompt_gui`, `q1_tui_pathprompt` |
| prompt with a typed non-existent folder | refused | — | **fail QA7-103**: `Workspace: tmprok`, empty tree, recorded in projects | `q1_tui_nonexist_ws` |
| `IDEIL_GUI_NO_DIALOGS=1` | prompt in the GUI | pass | n/a | `q1_pathprompt_gui` |
| Open File from the prompt with no folder (W2 dev. 9) | root from file? | — | confirmed: file opens, no root, no tree (QA7-113) | text dump |
| Open Folder ending on `/` | refuse or warn | **fail QA7-105**: `Workspace: /`, tree of the system root, `/` recorded in Recent projects | — | `q1_after_panel` |

## 2. Session restore (W2)

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| 2 tabs + infoview width drag (40→55) + sidebar off + Problems panel → Cmd-Q → folder arg | same tabs, cursors, layout | pass (session file and window: tabs, `Ln 15`, `infoWidth = 55`, `sidebar = off`, `panelTab = problems`) | — | `q1_layout2`, `q1_restore_folderarg` |
| scroll restored | first line as left | pass vertically; **fail QA7-107**: CharacterSums restored at Ln 82 Col 27 horizontally scrolled (every line starts with `«`) | — | `q1_restore_hscroll` |
| deleted file | `Session: 1 file no longer exists, skipped` | pass | — | `q1_sess_missing` |
| dirty untitled not restored | not in session | pass (2 tabs saved, quit prompt, relaunch without it) | — | `q1_quit_dirty` |
| close a tab → `View > Reopen Session Tabs` | tab back | session file dropped the tab after 2 s; reopen captured, not re-checked | — | `q1_reopen_session` |
| switching roots saves the old one / two projects | separate files | pass (`fx` session holds `lex_sample.lean`; 3 session files) | pass (TUI switch wrote its own) | `ls /tmp/qa1/sessions` |
| `IDEIL_SESSION=off` | nothing written | pass (dir mtimes unchanged) | — | `q1_session_off` |
| corrupt file: garbage / `version = 7` / text in tab numbers | ignored safely, user told | no crash; garbage and version 7 → Welcome, **silently** discarded and overwritten (QA7-106); bad numbers → the README tab opens at 1:1 | — | `q1_sess_garbage`, `q1_sess_version`, `q1_sess_nums` |
| split not restored | C4 deviation | noted, not retested | — | — |

## 3. Palette MRU (W3) and quick-pick mouse (P1)

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| commands from palette and menu bar recorded | MRU first, `recently used ×` | pass (`commands` holds toggleSidebar, problems, … from menu clicks) | pass (80 cols: `File: Save Ctrl-S recently used ×`) | `q1_palette_mru` |
| `×` forgets, pick stays open | yes | pass | — | `q1_mru_x` |
| right press → `Clear recently used / Forget "…" / Close` | menu | pass (Forget removed the row's key) | — | `q1_mru_rmenu`, `q1_mru_forget` |
| `sa` with save in MRU | File: Save first | pass (Enter on row 1 recorded `save`) | — | `q1_mru_sa` |
| keys never record, `palette` never | yes | pass (Cmd-Z/Cmd-S not recorded; menu `Undo` recorded; `View > Command Palette…` not) | — | `commands` file |
| `Palette: Clear Recently Used` | empties | pass (file empty) | — | `q1_mru_cleared` |
| persistence across relaunch | MRU shown | pass | pass | text dump |
| 80-column long key hint | label visible | — | **fail QA7-112** (W3 open issue): `Search: Find in Files…  ×` without `recently used` | text dump |
| wheel in the palette | scroll | pass | — | `q1_p_wheel` |
| press outside | close + cursor placed | pass (`Ln 23, Col 45`) | — | `q1_p_outside` |
| bar box right press | 4-entry menu | pass | pass (`Command Palette… / Go to File… / Go to Symbol… / Go to Line…`) | `q1_p_barmenu` |
| Color Theme pick, rename / Find in Files / Git: Commit prompts by mouse only | work | not done (time) | — | — |

## 4. Theme page (W5)

| step | expected | GUI 140×40 / 100×24 | TUI | evidence |
|---|---|---|---|---|
| list wheel | rows scroll, selection kept | pass (3 rows/notch) | `IDEIL_COLORS=16`: renders, click selects (inverse row) | `q1_theme_wheel2`, `q1_tui_theme16` |
| double click → picker | opens | pass | — | `q1_picker2` |
| hue / grid wheel | ±15°, one row | pass (G 156→92; grid down = darker `#232890`) | — | `q1_w_hue`, `q1_w_grid` |
| `◂ ▸` nudges | ±1 | pass (B 144→146) | — | `q1_w_nudge` |
| field wheel direction | feels right | **QA7-110**: wheel up on R lowers it (35→32); reads inverted for a number | — | `q1_w_rup` |
| `[Cancel]` | restores | value restored `#569CD6`, but **QA7-109**: header still `Theme: Dark+ (edited)`, message still the picker hint | — | `q1_w_cancel` |
| `[Default]` | slot → default | pass (findCurrentBg bg = default) | — | `q1_w_default` |
| title `[✓] [✗]` | close | pass (both sizes) | — | `q1_w_x`, `q1_w_compact_ok` |
| action row, normal slot and bg-only slot | works / refuses | pass: `editor.currentLineBg has no foreground (a background-only slot)`, `[fg…]` dim | — | `q1_w_bgonly2` |
| sample click → slot; does the list jump | selects, list follows | pass: `token.keyword — from the sample`; status strip → `chrome.dim`, list re-scrolled to put it on the last row (W5 open issue seen; reads fine) | — | `q1_w_sample1`, `q1_w_sample2` |
| `[Save] [Reset] [Light+]` | work | pass (`Theme saved to /tmp/qa1/theme.conf`, `Color theme: Dark+`, Light+ legible incl. `◂ ▸`, `[OK]`) | — | `q1_w_save`, `q1_w_reset`, `q1_w_light` |
| compact box 100×24 | flags kept, `[✓][✗]` | pass (13 rows, flags row, no button row) | — | `q1_w_compact` |

## 5. Languages (C1)

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| README/lakefile.toml/lake-manifest.json/blueprint.yml/ci-pages.sh/rho.py/lean-toolchain/LICENSE | highlight, `{} <Lang>`, `engine: -`, no new worker | pass: no new `ideil-engine` child (`pgrep -P`); TOML outline `leanOptions/require/lean_lib`, `{} TOML`, `{} Markdown` | — | `q1_lang_*`, `q1_r_cmdbs` |
| abbreviations only in Lean/Markdown | `\alpha ` literal in .py | pass | — | `q1_r_abbrev_py` |
| language pick by status click and menu; wrong language and back | works | pass; TOML→Lean spawns a worker, back to TOML leaves it running (QA7-116) | — | `q1_lang_pick`, `q1_lang_lean`, `q1_lang_back` |
| project-config notice once on saving lakefile.toml | once | captured on the copy (`q1_toml_save1/2`), not concluded; `sample.toml` (not a project config) says only `Saved` | — | — |
| C1 incident: 20 status-item clicks over two instances | no exit | pass (both alive) | — | `q1_lang_stress_p3` |
| brackets / word at cursor in non-Lean files | — | not tested | — | — |

## 6. Markdown preview (C2)

| step | expected | GUI | evidence |
|---|---|---|---|
| README preview, wheel, heading fold | render | pass (tables wrap in the cell column, headings fold) | `q1_md_preview`, `q1_md_fold`, `q1_md_scroll` |
| autolink `<http://localhost:8000>` | link | **fail QA7-108**: dropped (`and open  .`) | `q1_md_scroll2` |
| relative link `blueprint/README.md`, live update | open / re-render | captured (`q1_md_rellink`, `q1_md_live`), not concluded | — |
| `Open Preview to the Side` | split | pass (G2, `Moved Preview: README.md to the other group`) | `q1_md_side`, `q1_gui_storm_end` |
| hover docstring rendered | Markdown | pass: `Real.rokickiDigit` docstring with coloured code spans; `Finset.sum_sub_distrib` signature + import | `q1_iv_hover`, `q1_hover_mathlib` |
| Cmd-Q with a preview tab ×10 | quits | pass 10/10 | loop log |

## 7. Images (C3)

| step | expected | GUI | evidence |
|---|---|---|---|
| tree shows png/gif/bmp/jpg/svg, `.icns` hidden | yes | pass | `q1_img_tree` |
| big PNG (2240×1600), wheel, `[Fit] [1:1] [+] [-]` | zoom | pass on the toolbar row (first clicks one row too high hit nothing) | `q1_img_big`, `q1_img_fit`, `q1_img_11`, `q1_img_plus` |
| GIF + Cmd-= | 100 % | pass (`a.gif 2×3 GIF 58 B`) | `q1_img_gif_key` |
| status bar on an image tab | image facts | **QA7-111**: `Spaces: 2 … {} Lean 4` (also Welcome, Color Theme) | `q1_img_gif_key` |

## 8. Split (C4) smoke

| step | GUI | evidence |
|---|---|---|
| `mac-drive key Backslash cmd` | **fail QA7-104**: nothing (C4 open issue confirmed) | `q1_r_cmdbs` |
| `mac-drive key Backslash ctrl` | **fail QA7-104**: nothing on this instance either (C4 reported it working) | `q1_r_ctrlbs` |
| `View > Split Editor Right` / `Join Editors` | pass (blank `untitled-1.lean` in G2); a click into the left group moved its cursor but status/title stayed on `untitled-1.lean G2` (QA7-115, seen once) | `q1_r_menusplit`, `q1_r_ctrlbs2`, `q1_r_join` |

## 9. Infoview checklist (PLAN-3)

| item | GUI | TUI |
|---|---|---|
| F9 | pass (`unsolved.lean`, Chi4) | pass |
| auto-show on first goals | **not shown** at 140 cols: with the saved `infoWidth = 55` + sidebar, `infoAutoFits` needs 143 cols, so it silently never auto-shows (usability note, QA7-114) | pass at 120 cols (default width) |
| click `▾ case left/right`, `Messages`, `All messages` | pass (glyph and label rows); a press on a hypothesis row selects it | pass (SGR click on `▸ case left`, `All messages`) |
| click `All messages` row jumps | — | pass (`Ln 1, Col 53`) |
| F6, Down, Enter | moves, selection visible | — |
| typing changes goals | — | pass (`Unknown identifier xby` replaces the goals) |
| hover on a goal term | pass (Chi4: `Real.rokickiDigit` docstring) | — |
| `[ Restart File ]`, `⌖ ‖` | shown | shown |
| 40×12, 300×80 | 40×11 window: no crash, message wraps over the bar | pass both |
| pin, width keys, stale marker, `IDEIL_INFOVIEW_AUTO=off`, Mathlib `inst✝` file | not done (time) | — |

## 10. Regression spot checks

| check | result | evidence |
|---|---|---|
| terminal | pass (`echo qa1-42`) | `q1_reg_term` |
| git marks, diff with HEAD | pass (`lakefile.toml ⇄ HEAD: 3 rows differ`) | `q1_reg_diff` |
| Find in Files | pass (6 hits over 4 files) | `q1_reg_fif` |
| context menu (text), tree menu | pass | `q1_reg_ctx`, `q1_tree_ctx2` |
| Mathlib file open-to-idle and RSS (CharacterSums.lean) | `check: con-leche ✓ 57135 (28381 ms)`; worker RSS 4.1 GB at 10 s, 5.1 GB idle | `q1_charsums` |
| QA6-120 | still holds (Ctrl-Cmd-F opens Find) | `q1_r120` |
| QA6-102 | not hit (full copy, no prompt) | — |
| audit, code actions, QA6-514, QA2-09, QA3-01/02 | not retried (time) | — |

## 11. Boundaries

GUI: storm of 8 window sizes (320×240 to 1700×1050 pt) with a split and a preview: no crash, layout sane at the end;
40×11 cells shows only the preview and the wrapped message; 1728×1080 pt = 195×44 cells pass. TUI: 40×12, 80×24,
300×80 pass.

## Deviations / open issues verified

| decision item | verdict |
|---|---|
| P1 open: wheel outside the box swallowed | not checked |
| P1 open: `open - WxH` | moot: TUI no-arg launch shows Welcome |
| W1 dev 1: Welcome replaced by the opened document | confirmed (Open File from the Welcome tab) |
| W1 dev 3: prompt rows only while no name typed | confirmed (TUI) |
| W1 open: Open File with no folder keeps the root empty | confirmed in the TUI prompt (QA7-113); the native panel sets it (W2) |
| W1 open: empty sidebar has no Open Folder button | confirmed (`q1_closefolder2`) |
| W2 dev 3: active tab on runtime load | confirmed (Open as Workspace kept Chi4 active) |
| W2 dev 9: prompt does not set a root | confirmed; matters little in the GUI (native panel), but the TUI has only the prompt → QA7-113 |
| W2 dev 10 / C4: preview and split not restored | noted |
| W3 open/deviation: 80-col label hidden | confirmed (QA7-112) |
| W3 dev 1: palette/quit not recorded | confirmed |
| W5 open: list re-scrolls after a sample press | confirmed, reads fine |
| W5 open: wheel direction | confirmed as a usability bug (QA7-110) |
| W5 open: tiny window cuts the box | compact box at 100×24 fine; not pushed lower |
| C1 open: first-instance vanished | not reproduced (20 clicks, 2 instances); a different instance froze after `open -a` (QA7-101) |
| C1 open: brackets/word in non-Lean | not tested |
| C2: theme change not re-rendered | not tested |
| C2: Cmd-Q survival | not reproduced (10/10) |
| C3: JPEG not decoded | tab and status shown (`b.jpg`), picture empty, as documented |
| C4 open: Cmd-\ | confirmed, and Ctrl-\ also failed here (QA7-104) |

## What felt wrong as a Lean user

1. A second `open` (Dock drop, Finder double click) into a running IDEIL does nothing, and the window can then
   freeze for good (QA7-101). This is the first thing a Mac user tries.
2. After choosing a folder in the native panel I typed and nothing happened (QA7-102); the window looks focused.
3. The path prompt happily opens folders that do not exist, and typing `/tmp/…` after the prefilled `/private/tmp/`
   gives `/private/tmp//tmp/…` (QA7-103); `/` itself becomes a workspace with a tree of the whole disk (QA7-105).
4. Wheel up lowers a colour value (QA7-110); the theme header keeps saying `(edited)` after Cancel (QA7-109).
5. After a relaunch the restored file was scrolled sideways (QA7-107), and the goals pane no longer auto-shows at the
   default window size once I had widened it (QA7-114): silent behaviour changes from my own earlier choices.

## Bugs (priority order)

| ID | Pri | title |
|---|---|---|
| QA7-101 | P1 | `open -a` into a running instance opens nothing; the instance later freezes (no input, no Cmd-Q) |
| QA7-102 | P2 | keyboard focus not returned to the window after the native open panel |
| QA7-103 | P2 | path prompt accepts a non-existent folder as workspace and records it |
| QA7-104 | P2 | Cmd-\ and Ctrl-\ do not split with real key events (menu works) |
| QA7-105 | P3 | `/` accepted as workspace and recent project |
| QA7-106 | P3 | corrupt / other-version session silently discarded and overwritten |
| QA7-107 | P3 | restored tab horizontally scrolled although the cursor fits |
| QA7-108 | P3 | Markdown preview drops `<http://…>` autolinks |
| QA7-109 | P3 | theme header stays `(edited)` after picker Cancel |
| QA7-110 | P3 | picker wheel direction inverted for values |
| QA7-111 | P3 | special tabs (image, Welcome, theme) show `{} Lean 4` / `Spaces: 2` |
| QA7-112 | P3 | 80-col TUI palette hides `recently used` behind long key hints |
| QA7-113 | P3 | TUI Open File with no folder sets no root; `/private/tmp` recorded while its children are filtered |
| QA7-114 | P3 | infoview auto-show silently off at 140 cols after widening the infoview |
| QA7-115 | P3 | click into the unfocused split group: status/title keep the other group (seen once) |
| QA7-116 | P3 | worker kept after changing a tab's language from Lean back to TOML |
| QA6-120 | P3 | (still open) Ctrl-Cmd-F opens Find |
