# Round 3 end-of-round verification V: PLAN-3 Verification items 2 and 3

Who / when: V (QA, solo; no product code changed), 2026-10-26 18:55–19:20, on `claude/ideil-research-scope-az6yia`
at `4806b39`. Real input only: `scripts/mac-drive.sh` (Quartz keys and clicks, System Events keystrokes and menu
clicks, plus a small press / hold / release JXA helper for the mid-drag shots) for the GUI; System Events
`keystroke` / `key code` into a Terminal.app window that V created, for the TUI. Every result below was read from a
real `screencapture -l <window id>` capture (`docs/qa/round4/shots/v3_*.png`, git-ignored).

Project under test: `/tmp/rok3`, a full copy of the Rokicki project including its own `.lake` (9.2 GB; the
orchestrator's `.copy-symlinks` list was empty, so nothing points into `~/Documents`). **The macOS Documents
privacy prompt never appeared** in either item: nothing opened or touched a path under `~/Documents` except the
TUI binary itself, which was run from the repo path.

## Build identity

| Item | Value |
|---|---|
| `/Applications/IDEIL.app` | `CFBundleShortVersionString` / `CFBundleVersion` 0.0.1, installed 18:45 |
| `Contents/MacOS/IDEIL` | 190 142 192 bytes, `shasum` `11ef474aa98c67ba052afd837dc31d058726d30d`, **identical** to `dist/IDEIL.app` |
| `Contents/MacOS/ideil-engine` | 180 767 888 bytes, `shasum` `7e834d0c77095530abdbf2908c181aad89d86c5f`, **identical** to `dist/IDEIL.app` |
| reinstall needed | no (`bundle-app.sh --install` not run) |
| `lake build --wfail` (repo) | `Build completed successfully (276 jobs).` in 2.8 s (no-op) |
| `.lake/build/bin/ideil` (TUI) | 190 040 912 bytes, `shasum` `d3898e1dfc2253fa6f16c01ca4b1ad64fcbd289d`, built 18:06 |
| Rokicki copy `lake build` (`/tmp/rok3`, v4.35.0) | `real 5.19` s; tail: `warning: Comparator/Solution.lean: imports `Mathlib` from package `mathlib`, which is designed for use with the module system; consider adding `module` to the start of this file` / `Build completed successfully (9056 jobs).` |

## Measurements

| What | Value |
|---|---|
| GUI open-to-idle, `Chi4.lean` (`open -n` at 18:56:36) | **10–19 s**: at +10 s the status still read `supervised ⟳ L1` with orange bars; at +19 s the worker was at 0 % CPU and the marks were in; at +37 s `check: con-leche ✓ 20014 (6368 ms)` |
| GUI worker RSS at idle on `Chi4.lean` (`ps -o rss=` of `ideil-engine --serve`) | **3055 MB** (3 128 048 KB, first worker); 2963 MB for a later worker on the same file |
| GUI process RSS | 210 MB at first idle (215 200 KB); 200 MB at the end of the pass |
| GUI open-to-idle, `VTmp.lean` (`import Mathlib`) | about 5 s (worker 95 % CPU at +1 s, 0 % at +6 s), worker 5557 MB |
| Header edit (`import Mathlib.Tactic.Ring` added) | new worker, re-import + re-elaboration to 0 % CPU in under 4 s |
| Comparator audit on the real pair (from `Challenge.lean`) | verdict within 15 s (still `collecting the declarations…` at +5 s) |
| TUI 120x40 `Chi4.lean` | `supervised ✓` and `check: con-leche ✓ 20014 (6529 ms)` on the first capture at +20 s; parent 72 MB, worker 3047 MB |

## Item 2: `/Applications/IDEIL.app` on the Rokicki copy (real input)

Launch: `open -n -a /Applications/IDEIL.app --env IDEIL_CONFIG=off --env IDEIL_RECENT=off --env IDEIL_THEME=off
--env IDEIL_RECOVERY=off --args /tmp/rok3/RokickiConstant/Chi4.lean`, `IDEIL_PID=76886` pinned for every
`mac-drive.sh` call. Window 1120 x 832 pt, geometry `16 40 140 40 200 2240 1600`.

| # | Check | Action | Result | Shot |
|---|---|---|---|---|
| 1 | Menu bar IDEIL with File / Edit / View / Go / Window | `mac-drive.sh menus` | **PASS**: `Apple, IDEIL, File, Edit, View, Go, Window` | (text) |
| 2 | Pane borders are lines, tabs rounded | looked at the first frame, then the tab bar once two tabs were open | **PASS**: 1 pt lines between tree / editor / infoview; active tab with rounded top corners and the blue accent line | `v3_open_idle`, `v3_tabs_borders_crop` |
| 3 | Drag the sidebar border with the resize pointer | press at the border (388, 500), drag to 450, shot with the button held (`screencapture -C`), release | **PASS**: `↔` pointer, the border a thick blue line during the drag; tree 28 → about 32 columns after | `v3_sidebar_dragging`, `v3_sidebar_after` |
| 4 | Drag the infoview border | same, 964 → 900 | **PASS**: `↔` pointer and accent line while held; infoview wider after | `v3_infoview_dragging`, `v3_infoview_after` |
| 5 | Command bar centre box opens quick open | click the `Chi4.lean — rok3` box, type `Comp`, Down, Enter | **PASS**: `Go to file (> commands, @ symbols, : line)` with `Comparator/Solution.lean`, `Comparator/Challenge.lean`; Enter on the second opened `Challenge.lean` in a new tab | `v3_quickopen`, `v3_quickopen_challenge` |
| 6 | ✓ marks on proven theorems once idle; open-to-idle | status bar and gutter after idle | **PASS**: `✓` on `chi4`, `✓✓` (accomplished + kernel-checked) on `chi4_natCast`, `chi4_ne_one`, `chi4_oddPrime`, `chi4_oddPrime_sq`, `norm_chi4_oddPrime`, `chi4_two`; open-to-idle 10–19 s (above) | `v3_open_5s`, `v3_outline_jump` |
| 7 | Orange progress while elaborating | header edit (`import Mathlib.Tactic.Ring` on line 10), shots at +0 / +1 / +3 s, then Cmd-Z | **PASS**: orange bars on every line below the header, `supervised ⟳ L11`, infoview `(updating…)`; the undo restored the file and the title lost its `•` | `v3_header_progress`, `v3_header_progress2`, `v3_header_progress3` |
| 8 | Inline error lens | typed `x` after `ring` (line 65), then Cmd-Z | **PASS**: `ringx  unknown tactic`, `rw [...]  unsolved goals` inline in red, `E` gutter marks, `✗` on the theorem, `⊗ 2` in the status bar, the error under the editor; Cmd-Z restored `✓` | `v3_error_lens`, `v3_undo_error` |
| 9 | Coloured goal spans, `n goals` | cursor in `chi4_oddPrime` at `push_cast` (64:5) | **PASS**: `▾ Tactic state  1 goal`, hypotheses and goal coloured by kind (consts yellow, locals blue, `ℕ` dim) | `v3_goals` |
| 10 | Hover on a goal term, mouse at rest | moved the pointer onto `rokickiDigit` in the goal, waited 2.5 s | **PASS**: box `Real.rokickiDigit : ℕ → ℕ (const) defined in Defs.lean:58 (RokickiConstant.Defs)` with the docstring; the docstring shows markdown escapes `\(indexed …\)` (QA6-523) | `v3_goal_hover_mouse` |
| 11 | Hover on a goal term with F4 | click the span, F4 | **PASS**: same box, the span highlighted | `v3_goal_hover_f4` |
| 12 | `Goals accomplished` on a finished theorem | cursor at the end of `ring` (65:7) | **PASS**: `Goals accomplished ✓` in green | `v3_goals_accomplished` |
| 13 | Click `▾ Tactic state` collapses, second click expands | two clicks on the header row | **PASS**: `▸ Tactic state  1 goal` with the body hidden, then the full goal back | `v3_tactic_collapsed`, `v3_tactic_expanded` |
| 14 | Click on an `All messages` row jumps | with the two errors in, cursor moved to line 57, expanded `▸ All messages (2)`, clicked `L65:C4 error: unknown tactic` | **PASS**: cursor to `Ln 65, Col 4` | `v3_allmsgs_before`, `v3_allmsgs_open`, `v3_allmsgs_jump` |
| 15 | Right-click on an identifier: Go to Definition / Rename / Copy | right-click on `ringHomComp_apply` (line 54); again after a double-click selection | **PASS with a note**: `Paste, Go to Definition F12, Show Hover, Find All References, Rename Symbol F2, Toggle Line Comment, Select All`; `Cut` / `Copy` appear only when there is a selection (VS Code always lists them) | `v3_ctxmenu`, `v3_ctxmenu_selection` |
| 16 | Go to Definition into Mathlib (read-only tab), Alt-Left back | menu item Go to Definition; then Alt-Left | **PASS**: `.lake/packages/mathlib/Mathlib/NumberTheory/MulChar/Basic.lean:454` (`@[simps] def ringHomComp`), `[read-only]`, `(read-only file; no engine)`; Alt-Left back to `Chi4.lean:54:23` | `v3_gotodef_mathlib`, `v3_altleft_back` |
| 17 | Alt-Enter on a `sorry` theorem offers `exact?`'s suggestion; applying inserts `Nat.add_comm` | `VTmp.lean` (`import Mathlib`, `theorem v_tmp (a b : Nat) : a + b = b + a := by sorry`), cursor on `sorry`, Alt-Enter | **FAIL as worded**: on `sorry` the Quick Fix list has only `Make implicit: {a b : Nat}` (QA6-522). With `sorry` replaced by `exact?`: `info: Try this: [apply] exact Nat.add_comm a b`, Alt-Enter lists `Try this: exact Nat.add_comm a b  quickfix`, Enter applies it (`Applied: Try this: exact Nat.add_comm a b`, `Goals accomplished ✓`). On the way the watchdog replaced the worker once: `worker restarted at 7630 MB (baseline 5557 MB)` (QA6-520) | `v3_altenter`, `v3_exact_watchdog`, `v3_altenter_exact`, `v3_exact_applied` |
| 18 | Cmd-Shift-F finds `rokickiDigit` across the project; click a row jumps | Cmd-Shift-F, `rokickiDigit`, Enter; click `RokickiConstant/Chi4.lean:62:62` | **PASS**: `Search (42)` (= `grep -rIo --exclude-dir=.lake rokickiDigit \| wc -l` = 42), hits in Solution, README, Chi4, Defs highlighted; the click opened `Chi4.lean` at `Ln 62, Col 62` | `v3_search`, `v3_search_jump` |
| 19 | Edit + save: tree `M`, gutter change bar | `-- v3 edit` on line 60, Cmd-S | **PASS**: `Saved /tmp/rok3/RokickiConstant/Chi4.lean (147 lines)`, tree `Chi4.lean M` (dot on the folder), change bar at 60; `git diff -U0` = `@@ -60 +60 @@` | `v3_git_marks` |
| 20 | "Git: Diff with HEAD" opens the side-by-side view | command palette, `Git: Diff with HEAD` | **PASS**: tab `Chi4.lean ⇄ HEAD`, `1 row differ (Esc closes)`, `[read-only]`, `1 change` | `v3_diff_head` |
| 21 | "Comparator: Audit": verdict + per-declaration rows | from the `Challenge.lean` tab (the path that gave a false ✓ in QA-3) | **PASS**: `✓ Solution matches: 2 declarations, 0 sorry, axioms of rho_irrational: Classical.choice, Quot.sound, propext`, rows `rho definition 28 ✓`, `rho_irrational theorem 32 ✓`, diff tab `Challenge.lean ⇄ Solution.lean` | `v3_audit_collecting`, `v3_audit_pass` |
| 22 | Break the Solution, save, audit again; restore | (a) `sorry` as a new line 34 (proof then has errors), save, audit; (b) undo, `split_ifs <;> simp` → `split_ifs <;> sorry`, save, audit; restore and save | **PASS**: (a) `✗ Audit incomplete: Solution.lean has errors: 2`; (b) `✗ Solution differs: 1 sorry (rho_irrational)`, row `rho_irrational theorem 32 ✗ uses sorry`; restored, `git diff Comparator/` empty | `v3_audit_broken`, `v3_audit_sorry` |
| 23 | Ctrl-` opens a zsh; `lake build` runs there | Ctrl-`, `echo $0 $SHELL; lake build 2>&1 \| tail -4`, Enter | **PASS**: `/bin/zsh /bin/zsh`, the build output and `Build completed successfully (9056 jobs).`, prompt back | `v3_terminal_lake` |
| 24 | Theme editor: change `token.keyword`, sample and editor recolour live; `[Reset]` | View > Color Theme Editor (menu bar), Enter on `token.keyword`, red hue + a shade in the picker, Enter; switched to `Chi4.lean`; back, `[Reset]` | **PASS**: `#F60909`, `Theme: Dark+ (edited)`, the sample's `theorem` / `def` red while the picker was open; `Chi4.lean`'s `theorem`, `noncomputable def`, `namespace`, `open`, `set_option`, `by` red; `[Reset]` → `Color theme: Dark+`, `#569CD6`. Persistence not tested (`IDEIL_THEME=off` by instruction) | `v3_theme_open`, `v3_theme_live_picker`, `v3_theme_live`, `v3_theme_editor_recolour`, `v3_theme_reset` |
| 25 | Cmd-Q with a dirty tab prompts; discard | `VTmp.lean` dirty; Cmd-Q, Cmd-Q | **PASS**: `Unsaved changes in VTmp.lean. Cmd-Q again discards, Cmd-S saves all, Esc cancels`; the second Cmd-Q quit; no IDEIL or worker process left; `VTmp.lean` on disk unchanged | `v3_cmdq_prompt` |
| 26 | Worker RSS at idle on `Chi4.lean` | `ps -o rss=` | 3055 MB (see Measurements) | — |

Side observations (not in the plan's list): quick open does not list a file created after the app started, even
after F5 refreshed the tree (QA6-521; `v3_quickopen_newfile_missing`, `v3_quickopen_newfile_later`, where it only
appears as an open tab); Cmd-Up did not move to the top of the file (Ctrl-Home did); every return to an edited tab
re-elaborates (QA6-514, known).

## Item 3: terminal `ideil` at 120x40 in a real Terminal.app window

Window created by V with `do script` (Terminal window id 22877, `120×40` in its title; the orchestrator's window
14135 was never targeted: every keystroke went through a wrapper that raised window 22877, then checked that it was
the front window and Terminal the frontmost process, else aborted). Command: `cd /tmp/rok3 && IDEIL_CONFIG=off
IDEIL_RECENT=off IDEIL_THEME=off IDEIL_CHROME=on /Users/eric/Documents/GitHub/IDEIL/.lake/build/bin/ideil
RokickiConstant/Chi4.lean`. Keystrokes reached the app on the first attempt; the pty fallback was not needed.

| # | Check | Action | Result | Shot |
|---|---|---|---|---|
| 1 | Chrome row with `IDEIL_CHROME=on` | first capture at +20 s | **PASS**: command bar `◀ ▶  Chi4.lean — rok3  ▯ ▭ ▯`, breadcrumbs `RokickiConstant › Chi4.lean › RokickiConstant › chi4_oddPrime`, status items `IDEIL ⑂ main ⊗ 0 ⚠ 0 …/Chi4.lean Ln 1, Col 1 │ supervised ✓ │ kernel: cpp │ check: con-leche ✓ 20014 (6529 ms)` | `v3_tui_open` |
| 2 | ✓ marks and coloured goals in the infoview | Ctrl-P `:64` Enter | **PASS**: `✓` / `✓✓` gutter marks as in the GUI; `▾ Tactic state  1 goal`, `▾ goal 1`, coloured `k : ℕ ⊢ ↑(1 - 2 * ↑(rokickiDigit k)) = 1 - 2 * ↑(rokickiDigit k)` | `v3_tui_goals` |
| 3 | `│` borders and `┴` joints | Ctrl-B (the sidebar is hidden by default in the TUI), then the panel | **PASS**: `│` between tree / editor / infoview; `┴` where the sidebar border meets the panel header | `v3_tui_sidebar`, `v3_tui_terminal_ls`, `v3_tui_joint_crop` |
| 4 | Alt-` opens the terminal panel; `ls` runs | `key code 50 using option down`, `ls`, Return | **PASS**: panel `Build Problems References [Terminal] (F6 leaves, Alt-` hides)`, zsh prompt in `rok3`, `ls` listing (the first line is the user's own `.zshrc` complaining about `~/.local/bin/env`, not IDEIL) | `v3_tui_terminal_ls` |
| 5 | Shift-F10 opens the context menu | Alt-` (hide panel), `key code 109 using shift down` | **FAIL**: nothing happens. Terminal.app (default profile, `Clear Dark`) sends `ESC [32~` for Shift-F10 (checked with `cat -v` in a second window V created and closed: `^[[32~` for Shift-F10, `^[[21~` for F10); IDEIL only accepts xterm's `ESC [21;2~` (QA6-519) | `v3_tui_shift_f10` |
| 6 | F9 toggles the infoview | F9, F9 | **PASS**: infoview gone (editor full width), back on the second F9 | `v3_tui_f9`, `v3_tui_f9_back` |
| 7 | Ctrl-Q quits (confirm) | typed `x` (dirty), Ctrl-Q, Ctrl-Q | **PASS**: `Unsaved changes in Chi4.lean. Ctrl-Q again discards, Ctrl-S saves all, Esc cancels`; the second Ctrl-Q exited and the shell screen came back; no `ideil` / worker process left | `v3_tui_ctrlq_prompt`, `v3_tui_quit` |

## Differences from the plan's wording

1. Item 2, "Alt-Enter on a `sorry` theorem offers `exact?`'s suggestion": there is no code action on `sorry`; the
   suggestion appears only after the user writes `exact?` (QA6-522). The `exact?` path itself works.
2. Item 2, "right-click gives Go to Definition / Rename / Copy": `Copy` (and `Cut`) only appear with a selection.
3. Item 2, "the theme editor recolours the sample live and persists": live recolouring and `[Reset]` checked;
   persistence was not exercised (`IDEIL_THEME=off`, and `~/.config/ideil` must not be written).
4. Item 3, "Shift-F10 menus": does not work in Terminal.app with its default key map (QA6-519); it works in xterm
   style terminals and in the pty suite, which sends `ESC [21;2~`.
5. Item 3, "the same features": the TUI starts with the sidebar hidden (Ctrl-B shows it), unlike the GUI.
6. Open-to-idle for `Chi4.lean` in the GUI was 10–19 s, slower than QA-2's "< 10 s" on the external engine.

## Housekeeping

- No product code changed. Processes started by V (GUI pid 76886 and its workers / shell, TUI pid 85920 and its
  worker, the `cat -v` probe) all exited; both Terminal windows V created are closed.
- `/tmp/rok3` restored to the orchestrator's state (`git checkout -- RokickiConstant/Chi4.lean`, `VTmp.lean`
  removed, `Comparator/Solution.lean` identical to HEAD); left in place.
- `~/.config/ideil/` **already existed** when V started (`config` 18:49, `recent` 18:48, recent entries from the real
  `~/Documents/GitHub/Rokicki-s-Constant`, so written by an earlier run, not by V; V's GUI and TUI ran with
  `IDEIL_CONFIG=off IDEIL_RECENT=off IDEIL_THEME=off` and did not change it). To meet "must not exist when you
  finish", V moved both files to the session scratchpad
  (`/private/tmp/claude-501/-Users-eric-Documents-GitHub-IDEIL/c4ceb754-9274-4339-864f-087aedfae501/scratchpad/config-ideil-preexisting/`)
  and removed the empty directory.

## Addendum F-V: items 2 and 3 after the fix pass (2026-10-26 20:00–20:12)

Who: F-V (fix pass), on its worktree branch after `d24f72b` (QA6-519..523 fixed). Same method as above: a
Terminal.app window F-V created (`do script`, 120×40, every keystroke through a wrapper that raised that window and
checked it was front) for the TUI; `scripts/mac-drive.sh` with `IDEIL_PID` pinned for the GUI. Shots `v3_fv_*`
(git-ignored), each read back.

Key measurement first (QA6-519): `cat -v` in a Terminal.app window (default profile), `key code … using shift down`:
Shift-F1..F4 send nothing; Shift-F5..F12 send `^[[25~ ^[[26~ ^[[28~ ^[[29~ ^[[31~ ^[[32~ ^[[33~ ^[[34~`; F10
`^[[21~`. The window was closed afterwards.

| # | Check | Action | Result | Shot |
|---|---|---|---|---|
| 3.5 | Shift-F10 opens the context menu in Terminal.app | `cd /tmp/rok3 && IDEIL_CONFIG=off IDEIL_RECENT=off IDEIL_THEME=off IDEIL_CHROME=on <worktree>/.lake/build/bin/ideil RokickiConstant/Chi4.lean` at 120×40; at idle (`supervised ✓`, `check: con-leche ✓ 20014 (7088 ms)`) `key code 109 using shift down` | **PASS**: the menu `Paste Ctrl-V / Toggle Line Comment Ctrl-/ / Select All Ctrl-A` at the cursor; Esc, Ctrl-Q quit, window closed | `v3_fv_tui_open`, `v3_fv_tui_shift_f10` |
| 2.17 | Alt-Enter on a `sorry` offers `exact?`'s suggestion; applying inserts `Nat.add_comm` | `open -n dist/IDEIL.app` (built by `bundle-app.sh --test` from the worktree; `--env IDEIL_CONFIG=off --env IDEIL_RECENT=off --env IDEIL_THEME=off --env IDEIL_RECOVERY=off`), `/tmp/rok3/RokickiConstant/VTmp.lean` (`import Mathlib` + `theorem v_tmp (a b : Nat) : a + b = b + a := by sorry`), pid 22532; at idle Down, End, Left, Alt-Enter | **PASS**: Quick Fix lists `Make implicit: {a b : Nat}` and `Try exact? here  quickfix`; Down, Enter (20:09:53): within about 4 s the pick reopens with `Try this: exact Nat.add_comm a b  quickfix` first; Enter: `theorem v_tmp … := by exact Nat.add_comm a b`, `Applied: Try this: exact Nat.add_comm a b`, `✓` in the gutter, `⊗ 0 ⚠ 0` | `v3_fv_open`, `v3_fv_altenter_sorry`, `v3_fv_exact_running`, `v3_fv_exact_offered`, `v3_fv_exact_applied` |
| 2.17b | The watchdog does not replace the worker during or after that `exact?` (QA6-520) | `pgrep -f 'ideil-engine --serve'` before, every 3 s for 45 s, and after applying | **PASS**: one worker, pid 22663, throughout; RSS 5559 MB (5 692 672 KB) at idle before, 7631 MB (7 813 824 KB) from 4 s after the choice on, CPU 0 % from then on; no `worker restarted` in the status bar | (text) |

Cmd-Q, Cmd-Q quit the app (no IDEIL or worker process left); `VTmp.lean` removed; `/tmp/rok3` otherwise unchanged.
`~/.config/ideil/` not touched. With these, PLAN-3 Verification items 2 and 3 hold in full (the notes in
"Differences from the plan's wording" 2, 3, 5 and 6 stand).
