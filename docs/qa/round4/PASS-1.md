# QA pass 1 (QA6-1): look, native menus, context menus, terminal, infoview

Build: `claude/ideil-research-scope-az6yia` at `2a48c1c`, `lake build --wfail` + `lake build ideil-gui` green,
`bash scripts/bundle-app.sh --install` (tail: `== installed /Applications/IDEIL.app`, `bundle-app: OK`), macOS 26
Retina (two displays), Lean 4.35.0. GUI driven with real input through `scripts/mac-drive.sh` (`IDEIL_PID` pinned to
each instance launched with `open -n --env IDEIL_RECOVERY=off -a /Applications/IDEIL.app <file>`; the user's pid 44708
was never touched), real `screencapture -l` window captures; wheel events through a 10-line JXA
`CGEventCreateScrollWheelEvent` helper (mac-drive has no `wheel`); window sizes through System Events
`set size of window 1`. TUI through `tests/harness` (`H` = `node tests/harness/cli.mjs`). Solo, no product code changed.
Time used: about 45 minutes of the 120 minute box.

Files: `/tmp/qa7/proj` = copies of `tests/fixtures/*.lean` + `multi.lean` (two-case and 4-goal/8-hypothesis
proofs, text in PASS-1 §5); `/tmp/qa7/lp` = copy of `tests/fixtures/lakeproj`; `/tmp/qa7/repo` = `git clone` of this
repo; `/tmp/qa7/rok` = APFS clone (`cp -cR`) of `~/Documents/GitHub/Rokicki-s-Constant` incl. `.lake`;
`/tmp/ideil-preflight-mathlib/Check/Basic.lean` (read only). The repo and Rokicki were **copied out of `~/Documents`**
after QA6-102 (the IDEIL terminal hangs on a macOS privacy prompt for `~/Documents`). Evidence:
`docs/qa/round4/shots/q1_*.png` (git-ignored; `*.small.png` scaled, `*.crop.png` crops).

Result: **GUI about 80 checks run, about 17 fail or partial; TUI 9 run, 2 fail (QA6-104, QA6-115).** 22 bugs filed in
`docs/qa/BUGS.md` "Round 3: QA pass 1 (QA6-1)": 1 × P1, 7 × P2, 14 × P3. QA6-A regressions: none (one related
P1, QA6-101, is on the Cmd-Q path that QA6-A14 changed).

## 1. Look (U1)

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| Window 1120x832 → 400x300 → 700x500 → 1600x1000 → 300x200 (System Events), corner drag 1120x832 → 803x621 (real drag), full screen (green button), exit | pane lines at every size, no residue | pass: lines are clean at every size, sidebar drops below ~45 cols as designed; at 300x200 the 3-row wrapped message line takes more rows than the editor (2 rows) | — | `q1_size_*`, `q1_drag_corner`, `q1_fullscreen2` |
| Ctrl-Cmd-F | macOS full screen | **fail-ish: opens Find** (View > Enter Full Screen is `fn-F` on macOS 26; Ctrl-Cmd-F is the classic chord) QA6-120 | — | `q1_fullscreen` |
| Cmd-= ×3, Cmd-- ×6, Cmd-0 | font 16→23→10→16 px, layout reflows | pass (geometry file `23 55 97 25` / `10 25 223 55` / `16 40 139 34`); at 23 px the active tab's outline wraps the `›` marker (QA6-119) | — | `q1_zoom_in3*`, `q1_zoom_out3*` |
| 11 tabs | active tab lifted + rounded + blue top line, `‹ ›` markers | pass | (QA-A) | `q1_tabs10.crop` |
| Find bar / panel / infoview edges | a line on each edge | pass | — | `q1_fullscreen`, `q1_m_problems` |
| Ctrl-B, F9, F10, Cmd-Shift-Enter, Cmd-Shift-M toggles | no stale line | pass | — | `q1_reg_ctrlb`, `q1_k_*` |
| Overlays (quick open, palette, Key Reference, Color Theme) | U1 look | **ASCII `+---+` boxes, tab lift and pane lines vanish while open** (QA6-111) | ASCII by design | `q1_gotofile`, `q1_m_keyref`, `q1_theme_pick` |
| `IDEIL_THEME=light` launch | every pane legible | text legible; **no visible line between editor/infoview/panel, title bar stays dark** (QA6-112); status bar blue | — | `q1_light`, `q1_theme_palette` |
| Color Theme quick pick: Dark+, Dark (16), Light+, back to Dark+ | live switch | pass (applied on Enter, no preview while moving; "Save Theme" is ranked above "Color Theme…" for `theme`) | — | `q1_theme_pick*`, `q1_theme_dark16`, `q1_theme_darkplus` |
| CJK / subscripts / `✝` | glyphs | pass (`wide.lean`, `h₁`, `inst✝`, Rokicki `pₖ₊₂`) | — | `q1_tabs10`, `q1_ml_inst.crop`, `q1_rok` |

## 2. Native menus (U3)

`mac-drive.sh menus` → `Apple IDEIL File Edit View Go Window`. Key equivalents read from AX (`AXMenuItemCmdChar`/
`Modifiers`): Open… Cmd-P, Save Cmd-S, Close Tab Cmd-W, Undo Cmd-Z / Redo Cmd-Shift-Z, Find Cmd-F, Replace Cmd-Alt-F,
Find Next F3, Toggle Sidebar Cmd-B, Toggle Infoview Cmd-Shift-Enter, Problems Cmd-Shift-M, Build Cmd-Shift-B,
Palette Cmd-Shift-P, Zoom Cmd-= / Cmd-- / Cmd-0, Go to Definition F12, Back/Forward Alt-Left/Right, Go to Line Cmd-G,
Symbol Cmd-Shift-O, Next/Prev Problem F8/Shift-F8, Next/Prev Tab Cmd-PgDn/PgUp. Every `menu` click takes about 5 s to
return through System Events (Finder's menu query takes 3.6 s too: the machine's AX latency, not filed).

| step | expected | GUI | evidence |
|---|---|---|---|
| File > Save after typing ` -- m1` | written | pass (`tail` shows it) | — |
| Edit > Undo, File > Save | text gone on disk | pass | `q1_menu_undo` |
| View > Toggle Sidebar / Toggle Infoview / Problems / Key Reference | effect | pass; **Key Reference lists `Ctrl-S`, `Ctrl-Q`, `Ctrl-Z`… in the GUI** (QA6-109) | `q1_m_infoview`, `q1_m_problems`, `q1_m_keyref` |
| Keys shown = keys acting: Cmd-Shift-Enter, Cmd-Shift-M, Cmd-PgDn, Alt-Left, Cmd-=, Cmd-Alt-F | same effect | pass | `q1_k_*`, `q1_replace` |
| Go > Go to File… | quick open | pass (recent list includes `/tmp/ideil-app.Ftl2eE/ok.lean` from a bundle test and other projects' files, QA6-117) | `q1_gotofile` |
| View > Exit Full Screen | leaves full screen | pass | — |
| IDEIL > About IDEIL | panel | pass (icon, `0.0.1 (0.0.1)`); **Cmd-W with the About panel in front closes the editor's active tab, About stays** (QA6-106) | `q1_about`, `q1_after_about_cmdw` |
| Window > Minimize, restore (AXMinimized false); Cmd-M | minimises, restores intact | pass (0.4 % CPU while minimised) | `q1_restored` |
| Cmd-H hides; unhide | hidden | pass | — |
| IDEIL > Quit with a dirty tab | asks | pass: `Unsaved changes in unsolved.lean. Cmd-Q again discards, Cmd-S saves all, Esc cancels` | `q1_quit_dirty` |
| … then Cmd-Q again (or IDEIL > Quit again) | quits, discarding | **fail: prompt re-shows forever; only Ctrl-Q or the red button (twice) quit** (QA6-101, P1) | `q1_quit2`, `q1_quit3`, `q1_quit_menu2` |
| Document launch (`open -n -a … file.lean`) | menu bar present | pass (every instance in this pass) | — |
| Second `open` while running | known: second copy | not run (would target the user's instance 44708) | — |

## 3. Context menus (U2)

| region | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| identifier `double` | Paste, Go to Def, Hover, Refs, Rename, Comment, Select All | pass; Down + Enter on Go to Definition jumps to line 2; Alt-Left back | pass (`constructor`) | `q1_cm_ident`, `q1_cm_gotodef`, `q1_cm_back` |
| keyword / tactic (`def` via the gutter, `constructor`) | no symbol items | **offers Go to Definition and Rename Symbol** (QA6-115) | same | `q1_cm_gutter`, TUI text in §6 |
| comment | no symbol items | pass (Paste, Toggle Line Comment, Select All) | — | `q1_cm_comment` |
| tab (active / other) | Close, Close Others, Save | pass | — | `q1_cm_tab`, `q1_co_menu` |
| Close Others with 2 dirty tabs | dirty kept | pass: `2 tabs with unsaved changes kept open` | — | `q1_co_after` |
| tree file row / root row / below last row | Open, Reveal, Copy Path, Refresh / Refresh | pass ("Reveal in Sidebar" on a sidebar row and on the root is redundant) | — | `q1_cm_tree_*` |
| Copy Path → `pbpaste` → terminal Cmd-V | path | pass (`/private/tmp/qa7/proj/lex_sample.lean`: the realpath) | — | `q1_after_copypath`, `q1_t_ctrld` |
| infoview | Pin / Unpin, Toggle Infoview | pass (labels `Cmd-K Cmd-P`, which does not work: QA6-105) | — | `q1_cm_infoview` |
| terminal body | Kill Shell, Hide Panel | pass; **no Copy/Paste** (QA6-107) | — | `q1_t_cm` |
| status bar, borders | nothing | pass | — | `q1_cm_status` |
| read-only tab (core `Init/Data/Function.lean`) | no edit items | pass (no Paste/Cut/Rename) but **Go to Definition/Hover/Refs offered and answer `No engine for this file (read-only)`; the tab menu offers Save** (QA6-113) | — | `q1_ro_cm`, `q1_ro_gotodef`, `q1_ro_tabcm` |
| Go to Definition from the menu into library code (Mathlib project, `Injective`) | opens the definition | pass: `Init/Data/Function.lean:53`, `[read-only]`, infoview `(read-only file; no engine)` | — | `q1_ml_def` |
| keyboard in the menu: Down, Enter, Esc; a key while open; click outside; Shift-F10 in editor and tree | as designed | pass (`Z` closes and types; click outside closes and moves the cursor) | Shift-F10 pass | `q1_cm_key`, `q1_cm_outside`, `q1_cm_sf10*` |

## 4. Terminal (T3)

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| Ctrl-` opens zsh in the project dir | prompt | pass | Alt-` pass | `q1_term_ls` |
| `cd ~/Documents/GitHub/IDEIL && ls -G` | listing | **hangs: `ls` blocks in `open()` on a macOS "IDEIL would like to access files in your Documents folder" prompt that appeared on the other display** (QA6-102). Not answered (user's decision); prompt still on screen. Ctrl-C freed the shell | — | `q1_term_ls2`, `q1_term_echo2`, `q1_tcc_prompt` |
| `ls -G` (in `/tmp/qa7/repo`) | colours | pass | pass | `q1_t_ls.crop` |
| `git log` (pager), Space, q | pager works | pass | — | `q1_t_gitlog*` |
| `less docs/PLAN-3.md`, PgDn, `/Infoview`, q | search highlight | pass | — | `q1_t_less.crop` |
| `vim`, `i`, text, Esc, `:wq` | file written | pass (`hello vim`) | — | `q1_t_vim.crop` |
| `seq 1 100000`, `yes \| head -50000` | fast | correct output but **slow: `seq` 10.9 s, `yes \| head -200000` 9.7 s (~50 KB/s)** (QA6-108) | — | `q1_t_seq.crop`, `q1_t_storm` |
| resize storm (7 sizes) while `yes` streams | no crash | pass (app alive, prompt back) | — | `q1_t_storm` |
| shrink then grow the window with output on screen | lines kept | **lines below the new bottom are dropped, the prompt lands on old text (`doneui`)** (QA6-104) | same (harness repro) | §6 TUI text |
| wheel scrollback, `[-N]` marker | scrolls | pass (`[-15]` after 5 notches) | — | `q1_t_wheel.crop` |
| Ctrl-C on `sleep 30`; Ctrl-Z, `jobs`, `fg`, Ctrl-C; Up Up history | job control | pass | — | `q1_t_signals.crop` |
| Ctrl-D → `[process exited 0] press Enter to restart` → Enter | restart | pass (old zsh reaped) | — | `q1_t_ctrld`, `q1_t_restart` |
| Kill Shell from the palette (Cmd-Shift-P) and the context menu | `[process exited 1]`, `Shell killed` | pass | — | `q1_t_killed` |
| Cmd-V in the terminal | paste | pass | — | `q1_t_ctrld` |
| select output + Cmd-C | copied | **fail: drag selects nothing, clipboard unchanged** (QA6-107) | — | `q1_t_drag` |
| Shift-Tab, arrows | to the shell | pass | — | — |
| Alt-` hide/show while `sleep 20` runs | panel toggles | toggles, but **each Alt-` leaves a `` ` `` in the shell input** (Option-` dead key; QA6-103) | pass (no stray char) | `q1_t_shown_running`, `q1_t_f6_back`, `q1_altgrave.crop` |
| F6 away (typing goes to the editor), Shift-F6 back (typing goes to the shell) | right target | pass | — | `q1_t_f6_away`, `q1_t_f6_back` |
| `lake build` in the terminal + F7 at once (lakeproj) | both finish | pass (no Lake lock clash seen on a 3-module project) | — | `q1_lake_both`, `q1_lake_term` |
| red close button with `sleep 300` running | no orphan | pass (`ps`: no zsh, sleep or engine left) | — | `ps` |
| Cmd-Q with a running shell | no orphan | pass, but quits without asking although a command runs (QA6-121) | — | `ps` |
| TUI 40x12 with the panel open | usable | — | panel shows 3 rows, readable | §6 TUI text |
| Shell environment | clean | inherits IDEIL's open fds 8, 9, 11, 12 (Metal shader cache files) (QA6-118) | — | `lsof -p <zsh>` |

## 5. Infoview checklist (PLAN-3 "Infoview coverage")

Files: `ok.lean`, `unsolved.lean`, `multi.lean`, Mathlib `Check/Basic.lean`, Rokicki `RokickiConstant/Defs.lean`.
`multi.lean` = `theorem m (p q r : Prop) (hp : p) (hq : q) (hr : r) : (p ∧ q) ∧ (r ∧ p) := by constructor; · constructor; · exact hp; · skip; · constructor; · skip; · exact hp`
(one tactic per line) + an `example` with 8 variables, 7 hypotheses `h1..h7`, goal `a = h ∧ b = h ∧ c = h ∧ d = h`,
`refine ⟨?_, ?_, ?_, ?_⟩; all_goals skip; all_goals sorry`.

| item | GUI | TUI | evidence |
|---|---|---|---|
| F9 toggle; Cmd-Shift-Enter (GUI) / Ctrl-Shift-Enter | pass | F9 pass | `q1_k_cmdshiftenter` |
| auto-show on the first goals | pass (first click on line 3 opens it) | — | `q1_iv_auto` |
| `IDEIL_INFOVIEW_AUTO=off` | pass (no pane on goals; F9 opens it) | — | `q1_auto_off` |
| click `▾ case left.left` | pass: collapses to `▸ case left.left` + `⊢ p` | — | `q1_iv_c_case.crop` |
| click `▾ Tactic state`, `▸ All messages` | pass (collapse / expand) | — | `q1_iv_c_tactic.crop`, `q1_iv_allmsg_open.crop` |
| collapsed state kept while goal count is unchanged, reset when it changes | pass (collapse of `left.left` carried to `right.left` at the same index; reset at 1 goal) | — | `q1_iv_jump`, `q1_iv_f6x2` |
| click an `All messages` row (`L7:C5`) | pass: cursor to 7:5, pane kept | — | `q1_iv_jump` |
| F6 into the pane | editor → sidebar → infoview (two F6 from the editor); `sel` lands on the row index it had before, mid-pane | — | `q1_iv_f6x2` |
| Up/Down/Home/End/Left/Right on rows; Enter on a message row | pass: Down moves `sel`, Enter on `L5:C5` jumps and returns focus to the editor (so PgUp/PgDn then act on the editor) | — | `q1_iv_down3`, `q1_iv_enter_jump`, `q1_iv_pg` |
| wheel in a 13-row window with ~40 body rows, then keyboard | pass: wheel scrolls (header stays), F6 + Down shows `sel` | — | `q1_iv_small`, `q1_iv_wheel`, `q1_iv_wheel_kbd` |
| Ctrl-K Ctrl-P pin, edit elsewhere, goals stay, unpin | pass (`[pinned]`, `Infoview pinned at Ln 10, Col 17 (Ctrl-K Ctrl-P unpins)`) | — | `q1_iv_ctrlk_p`, `q1_iv_pin_edit` |
| Cmd-K Cmd-P (the label in the context menu and palette) | **fail: opens Go to File** (QA6-105) | — | `q1_iv_cmdk`, `q1_iv_cmdk_p` |
| width via Ctrl-Alt-Left/Right | **fail: no such binding** (QA6-110) | — | `q1_iv_wider` |
| width by dragging the border | pass | — | `q1_iv_drag2` |
| read-only tab `(read-only file; no engine)` | pass, but the header keeps `Ln 53, Col 5` while the cursor is on 56:9 (QA6-113) | — | `q1_ro_cm` |
| stale marker while busy | pass (`(updating…)` while re-elaborating; status `supervised ◦ L1` while Mathlib loads) | — | `q1_t_f6_away`, `q1_ml_busy` |
| Mathlib file: `inst✝`, subscripts | pass (`inst✝ : PartialOrder α` dimmed) | — | `q1_ml_inst.crop` |
| Rokicki file: `external ✓ [v4.34.1]`, goals | pass (`Project toolchain v4.34.1 differs…: using the external engine`) | — | `q1_rok`, `q1_rok_goal` |
| long goal wraps | wraps, but continuation lines start left of `⊢` (QA6-116) | — | `q1_rok_long.crop` |
| 40x12 window | infoview does not fit; F9 gives no message | panel fits | `q1_iv_40x12` |
| huge window (195x44, the screen's max; 300x80 not reachable on this display) | pass | — | `q1_iv_huge` |
| `Goals accomplished ✓`, coloured goal spans, `– ⊢` diff marker | spans coloured; a red `–` marks a changed goal (not in the checklist text; looks intentional) | — | `q1_iv_jump` |

## 6. Regression spot checks (QA6-A)

| check | result | evidence |
|---|---|---|
| 64-char burst via `mac-drive.sh type` (A04) | pass: all 64 saved | `tail -1` |
| F12 / Shift-F12 write no PNG (A08) | pass (`ls`: no `screenshot*`) | — |
| Rokicki `external ✓ [v4.34.1]` (A11) | pass | `q1_rok` |
| CJK / subscripts render (A01) | pass | `q1_tabs10`, `q1_rok` |
| Ctrl-B leaves no line (A12) | pass | `q1_reg_ctrlb` |
| F5 refreshes (A09) | pass (`new.lean` listed, `Sidebar refreshed`) | `q1_reg_f5` |
| con-leche badge resets on tab switch (A06) | pass (`check: -` on `type_error.lean`); but on the same file the badge is a green `✓ 26` while the buffer has an error (QA6-114) | `q1_reg_badge*` |
| 2 MB TUI paste (A10) | not rerun (argv limit of `H keys`; F-A has `test_fa.py` 0.36 s) | — |

TUI text for QA6-104 (`H start --cols 120 --rows 40 --no-browser -- ./.lake/build/bin/ideil /tmp/qa7/proj/multi.lean`, `A-Grave`,
`for i in 1 2 3 4 5 6 7 8; do echo line$i; done`, `H resize 120 16`): the panel shows `line1 line2 line3` and the prompt
(line4–line8 gone, not in scrollback after growing back); with `sleep 5; echo done` across 40x12 → 120x40 the row reads `doneui`.

## 7. What felt wrong as a Lean user

- I typed `ls` in the terminal of my own repo and nothing happened, ever. The reason (a macOS privacy prompt for
  `~/Documents`, shown on my other monitor) is invisible from the IDE, and the ad-hoc signed bundle asks again after
  every reinstall (QA6-102). Most Lean projects live under `~/Documents` or `~/Desktop`.
- Cmd-Q with a dirty buffer is a dead end: the message says "Cmd-Q again discards" and Cmd-Q again just repeats it
  (QA6-101). I had to find Ctrl-Q.
- Option-` leaves a backtick at my shell prompt every time I toggle the terminal; the next command fails with
  `zsh: unmatched` style surprises (QA6-103).
- I cannot copy terminal output (an error from `lake build`, a path) — no selection, no Copy in the menu (QA6-107).
- The terminal is slow: 100 000 lines of `lake build`-sized output takes ten seconds (QA6-108).
- Following a definition into Mathlib/core opens a read-only tab where I cannot follow the next definition or hover:
  the menu offers it, then says "No engine for this file" (QA6-113). In VS Code this is the main way to read Mathlib.
- The menus and context menus say Cmd-K Cmd-P but only Ctrl-K Ctrl-P pins; the Key Reference lists Ctrl keys for
  everything (QA6-105, QA6-109).
- Cmd-W in the About box closed my file's tab (QA6-106).
- The look is polished until any overlay opens: quick open, the palette and the theme picker are ASCII boxes and the
  rounded tabs disappear underneath (QA6-111). In Light+ the panes have no visible borders (QA6-112).
- A green `✓` kernel badge next to an erroring buffer reads as "this file is checked" (QA6-114).
- Small: the infoview's wrapped goals dedent under `⊢` (QA6-116); right-click on `constructor` offers Rename Symbol
  (QA6-115); quick open's "recent" mixes other projects and test temp dirs (QA6-117).

## 8. Prioritised bug list

1. QA6-101 P1 — Cmd-Q / IDEIL > Quit with dirty tabs never quits; the prompt's "Cmd-Q again discards" is false.
2. QA6-102 P2 — Terminal hangs on `~/Documents` behind an invisible macOS privacy prompt (re-asked after every install).
3. QA6-103 P2 — Alt-` (toggle terminal) types a stray backtick into the shell.
4. QA6-104 P2 — Terminal drops the bottom lines when its height shrinks; later output overwrites old text.
5. QA6-105 P2 — Cmd-K Cmd-P (shown in menus) opens Go to File; chord message says Ctrl-K.
6. QA6-106 P2 — Cmd-W with the About panel in front closes the editor's active tab.
7. QA6-107 P2 — Terminal output cannot be selected or copied.
8. QA6-108 P2 — Terminal throughput ~50 KB/s.
9. QA6-109 P3 — Key Reference lists Ctrl keys in the GUI.
10. QA6-110 P3 — No Ctrl-Alt-Left/Right infoview width keys.
11. QA6-111 P3 — Overlays are ASCII boxes and hide the U1 decorations.
12. QA6-112 P3 — Light+: no visible pane borders; dark title bar.
13. QA6-113 P3 — Read-only tab: engine items offered and fail; Save offered; infoview header stale.
14. QA6-114 P3 — con-leche badge shows `✓` on a buffer with an error.
15. QA6-115 P3 — Keywords/tactics get Go to Definition / Rename Symbol in the context menu.
16. QA6-116 P3 — Infoview wrapped goal lines dedent left of `⊢`.
17. QA6-117 P3 — Quick open "recent" lists other projects' and test temp files.
18. QA6-118 P3 — Shell inherits IDEIL's file descriptors.
19. QA6-119 P3 — Active tab outline encloses the `›` marker at large zoom.
20. QA6-120 P3 — Ctrl-Cmd-F opens Find instead of full screen.
21. QA6-121 P3 — Cmd-Q quits without asking while a terminal command runs.
22. QA6-122 P3 — At a 300x200 window the message line wraps to 3 rows and covers more than the editor.

Note for the orchestrator: the macOS prompt "IDEIL would like to access files in your Documents folder" (from this
pass's terminal `ls`) may still be on the left display; it was left unanswered on purpose.
