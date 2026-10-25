# QA round 3 findings (Q1, IDEIL round 2)

Build: `claude/ideil-research-scope-az6yia` at 749fafe (all sixteen PLAN-2 feature packages merged),
macOS 26 (Apple Silicon, Retina), Lean 4.35.0. Terminal driven with `tests/harness`
(`H` = `node tests/harness/cli.mjs`, xterm.js oracle + Chromium PNG), at 120x40 and 80x24, plus
40x12/60x20 and a resize storm. GUI driven unattended: `IdeilGui/Demo.lean` was temporarily
extended with an `IDEIL_QA_SCRIPT` file (`frame|payload` lines; the payload is terminal bytes
decoded with `Input.decodeStringEv`, or `@shot <png>`, `@zin`, `@zout`), `ideil-gui` rebuilt,
canvas PNGs read back as images; then the file was reverted (`git checkout -- IdeilGui/Demo.lean`)
and `ideil-gui` rebuilt. Real pointer input and the window title could not be observed (no Screen
Recording / input permission): GUI mouse rows inject the same `Event.mouse` values the GUI
decoder produces, so they test the reducer, not `c/ideil_gui_input.c`.

Evidence is in `shots/` (`s*.txt` text dumps committed; `*.png` git-ignored; `s*` = TUI,
`g*` = GUI canvas, 2240x1600 for 140x40 cells). Bugs are in `docs/qa/BUGS.md`, table
"Round 2: QA round 3 (QA5)". `$Q` below is any scratch dir holding copies of
`tests/fixtures/{nav,ok,wide}.lean`.

## 1. Scenarios

| # | What | TUI | GUI | Evidence |
|---|---|---|---|---|
| 1 | Highlighting (keywords, comments, numbers, `sorry`, binders, docstrings) on `nav.lean`, `Ideil/UI/View.lean`, `Init/Prelude.lean` opened mid-file | pass | pass | `s01_nav_open`, `s19_repo_view`, `g01_t300`, `g02_def_init` |
| 2 | Tabs: 5 files on the command line, Alt-N (`M-5`), Ctrl-PgDn, Ctrl-W | pass at 80; **fail** at 60 cols: active tab not shown (QA4-02) | **fail**: active 5th tab off the bar (QA4-02) | `s08_tabs_80`, `s09_tab_overflow_60`, `g03_tabs` |
| 3 | Selection (mouse drag, Shift-Right), Ctrl-C / Ctrl-V | pass (internal fallback pastes; OSC 52 not readable) | pass: `pbpaste` = `double` after Ctrl-C | `s10_mouse_paste_80`, `g03_select`, `g03_paste_abbrev` |
| 4 | Undo grouping: a typed run is one step, Enter its own, an abbreviation its own; rename one step | pass (QA5-07: undo to saved keeps `*`) | pass | `s05_rename`, `g03_undo` |
| 5 | Mouse: SGR click places cursor (`Ln 1, Col 6`), drag selects, wheel scrolls, click in tree expands, Ctrl-click = definition | pass | pass (injected events) | `s10_mouse_paste_80`, `g03_click`, `g03_wheel` |
| 6 | Abbreviations `\le \forall \and \alpha \to \< \> \N \Z \l \_1 \^2`; Esc keeps `\t` | pass | pass | `s11_abbrev_indent`, `s12_abbrev_to` |
| 7 | Auto-indent after `:= by`, Enter keeps indent | pass | pass | `s11_abbrev_indent` |
| 8 | Comment toggle (Ctrl-/ on a line and on a Shift-Up selection), Ctrl-D duplicate, Alt-Up move | pass | pass | `s12_abbrev_to`, `g03_lineops` |
| 9 | Find (smart-case, count, Enter next), replace all (Alt-Enter) as one undo step | pass (count shown twice, QA5-13) | pass | `s13_find_replace`, `g02_find` |
| 10 | Problems panel F10; F8 / Shift-F8 | F8 pass; panel **fail** (absolute paths, QA5-03) | **fail** (same) | `s14_problems`, `g03_problems` |
| 11 | Command palette F1, filter, run | pass (zoom entries say "Not available yet", QA5-10) | pass (shows terminal keys, QA5-10) | `s15_palette_80`, `g02_palette` |
| 12 | Go to line Ctrl-G | pass (target on the last row, QA5-08) | pass | `s03_def_init` |
| 13 | Quick open Ctrl-P (fuzzy `nmd` → `docs/deep/er/n.md`) | pass | pass | `s18_quickopen`, `g02_quickopen` |
| 14 | File tree on a `tests/fixtures/lakeproj` copy (dirs first, `.lake`/`.git` hidden, ▸/▾, ● dirty, F6 focus) and on the IDEIL repo | pass (`*.ideil-recover` listed, names cut without `…`, QA5-12) | pass (stray pixel left of ●, QA5-14) | `s16_sidebar_lakeproj`, `s19_repo_view`, `g01_t300` |
| 15 | Sidebar at 80x24: "Sidebar needs at least 100 columns (now 80)" | pass | n/a | (run of `s15`) |
| 16 | Infoview on `ok.lean` / `nav.lean`: sections, `⊢`, messages, auto-show | pass (auto-show at 80 cols leaves 34 text columns, QA5-09) | pass | `s02_hover_f4`, `s10_mouse_paste_80` |
| 17 | Infoview on Mathlib `Check/Basic.lean` (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`): ready in 4 s; structured goal with `inst✝`, `h₁`, `- ⊢ a = b` | pass | pass (strict-implicit binders in Mathlib render as `?`, QA5-04) | `s20_mathlib_infoview`, `g04_mathlib_goal` |
| 18 | Hover F4 (in-file docstring; Mathlib `le_antisymm`, raw markdown `*import …*`) | pass | pass | `s02_hover_f4`, `s22_mathlib_hover`, `g02_hover` |
| 19 | Go to definition: in-file (F12, Ctrl-click), Alt-Left back; into `Init` (`Nat.succ` → `Prelude.lean:1371` read-only; `Injective` → `Init/Data/Function.lean:53`); into Mathlib (`le_antisymm` → `Mathlib/Order/Defs/PartialOrder.lean:187`) | in-file / Init pass; Mathlib **fail**: target opens writable and elaborated (QA5-02) | same (a typed `x` went into the Mathlib file; a recovery copy appeared under `.lake/packages`) | `s03_def_init`, `s21_def_mathlib`, `g02_def_init`, `g04_after_edit` |
| 20 | References Shift-F12 into the References tab, Enter jumps | pass (0-based columns, QA5-11) | pass | `s04_refs`, `g03_refs` |
| 21 | Rename F2 (`double`, 5 occurrences, one undo step) | pass with a defect: pre-filled name not selected, typing appends (QA5-06) | same reducer, not run separately | `s05_rename` |
| 22 | Outline Ctrl-T / `@` | pass | pass | `s06_outline`, `g02_outline` |
| 23 | Completion: auto after `Nat.su`, Ctrl-Space, Down + Tab accepts `succ` | pass | pass | `s07_completion`, `g02_completion` |
| 24 | Zoom Ctrl-= / Ctrl-- (GUI) | n/a | pass; side panes keep their column counts, so the editor shrinks to ~30 columns (QA5-15) | `g02_zoom`, `g02_end` |
| 25 | HiDPI: canvas 2240x1600 for 140x40 (16x40 px cells at 2x), glyph edges sharp | n/a | pass (some math glyphs clipped or missing, QA5-04) | `g01_t300`, `g03_lineops` |
| 26 | Window title | OSC 2 not observable in xterm.js | not observable (no screen capture); stub test `demo: title shows dirty` covers it | n/a |
| 27 | Recovery file: written ~2 s after an edit, removed on save and on quit, survives `SIGKILL` (QA2-07 now fixed); reopen says "Recovery copy from a crash: k.lean.ideil-recover (compare, then delete it)" | pass | pass (written, removed on quit) | `s26_reopen_after_kill` |
| 28 | External engine (`IDEIL_ENGINE=external`): F12, F4, Shift-F12, Ctrl-T, Ctrl-Space say "Not available with the external engine" | pass, except F2 asks for the new name first and the Ctrl-T box says "No symbols" (QA5-10) | n/a (same reducer) | `s23_external` |
| 29 | `#eval` guard `warn` message: "#eval runs inside the editor; a runaway #eval cannot be stopped by Ctrl-R (IDEIL_EVAL_GUARD=external for the old behaviour)" | pass | n/a | `s08_tabs_80` |
| 30 | Wide characters (`wide.lean`): CJK in comment and string, End → `Col 10`, cursor after the last glyph | pass | pass | `s24_wide` |
| 31 | Resize storm (25 resizes, 40-160 x 8-48, sidebar + infoview on), 40x12, back to 120x40 | pass (at 40 cols the status bar drops the engine label) | n/a | `s25_40x12` |
| 32 | Binary file from the tree / quick open (QA4-01) | **fail** (confirmed) | **fail** (confirmed) | `s17_binary_open`, `g03_tabs` |
| 33 | Clipped-line marker (QA4-03) | **fail** (confirmed: `View.lean` line 8 ends mid-word at the pane edge) | **fail** (confirmed: Prelude doc lines) | `s19_repo_view`, `g02_def_init` |
| 34 | GUI mouse hover after resting (P7 → P8 contract) | reducer works: injecting `\e[<35;40;5M` (motion, no button) opens the `double` hover after 600 ms | **fail, static**: `c/ideil_gui_input.c` reports motion as kind 5, `IdeilGui/Mouse.kindOf 5 = none`, so `decode` drops it and no `.drag/.none` event reaches `RunNav` (QA5-01) | §3 |
| 35 | 20-minute monkey soak (Lake project file, embedded engine) | see §2 | n/a | §2 |

Totals: 35 scenarios. TUI: 32 run (3 n/a), 26 pass, 6 fail (#2 at 60 cols, #10, #19 Mathlib, #32,
#33, and none crashed); several passes carry P3 defects. GUI: 27 run, 21 pass, 6 fail (#2, #10, #19,
#32, #33, #34).

## 2. Soak

`node tests/harness/monkey.mjs --seconds 1200 --seed 7 --file <copy of tests/fixtures/lakeproj>/Lakeproj/B.lean --rss-log rss.log`
(120x40 start, embedded engine, Lake project; the file grew to 5012 lines of random text).

| keystrokes | resizes | checks | exits | failures | RSS first | RSS peak (= last) |
|---|---|---|---|---|---|---|
| 71 534 | 347 | 602 | none | none | 57 MB | **2 983 MB** (3 055 056 kB) |

No crash, no blank screen, no failed check. RSS every 2 minutes: 57 → 1373 (120 s) → 1387 → 1799
(360 s) → 1744 → 1754 → 2157 (720 s) → 2160 → 2164 → 2979 (1080 s) → 2983 MB (1200 s). It grows
in steps of 0.4–0.8 GB every 4–6 minutes and never comes back down; the last third goes
2.21 → 3.06 GB. Round 2's soak (same monkey, `big5k.lean` outside a project) peaked at 199 MB, so
the growth is the embedded engine's (elaboration snapshots of a 5k-line file full of errors, plus
the new requests: semantic tokens every 1 s while busy, goals, hover). Filed as QA5-17; a longer
run would reach QA1-02 territory (OOM kill, now with a recovery copy). Final screen:
`soak_monkey_seed7.png`.

## 3. Notes per finding

- **QA4-01** (binary): TUI and GUI both open `docs/pic.jpg` as a tab `pic.jpg` with the message
  `…/pic.jpg: not valid UTF-8 text. Empty buffer; saving is disabled` and status
  `engine: - (unreadable)`. Quick open lists binaries too.
- **QA4-02** (tab bar): no truncation and no scrolling. Five tabs at 60 columns: the bar ends
  `a_rather_long_file_name_for_tab_ov` and the active `d.lean` is invisible. GUI at 140 columns
  with sidebar + infoview: the bar ends `wid` while `new1.lean` (5/5) is active. `[5/5]` in the
  status bar is the only hint.
- **QA4-03** (clipped lines): confirmed in both shells; sidebar names (`a_rather_long_file_nam`)
  are cut without `…` as well.
- **QA5-01** (GUI hover): the TUI injection shows `RunNav` works when it gets motion; the GUI
  never delivers it. Mapping kind 5 to `.drag` / `.none` in `IdeilGui/Mouse.decode` should close
  it; the TUI could enable mode 1003 to get the same feature.
- **Infoview inside `sorry`** (not filed, needs a check against `lean --server`): on `  sorry`
  (`Check/Basic.lean:11`) the goal shows at Col 3 (before the token) but "No goals" at Col 4 and 5
  (inside it). VS Code, as far as I know, shows the goal inside the token too.
- WP2 open issues cross-checked: P5 pins not shifted by edits, infoview row click does not toggle,
  P6 no file watching / no `.gitignore`, P7 raw markdown in hover, `isIncomplete` ignored,
  in-file-only rename/refs, F12 in read-only tabs, P4 no regex/whole-word: **accepted** (documented
  scope). P1 "palette shows terminal keys in the GUI": filed as QA5-10. P6 "glyphs depend on the
  GUI font": filed as QA5-04/QA5-14. P8 "physical close button not verified": still unverified here
  (no input permission); the scripted close + confirm path exits 0. P7 "GUI hover needs P8's motion
  events": filed as QA5-01. WP2-C "keys.mjs not synced": partly still true, QA5-16.

## 4. Usability (as a Lean user)

- Jumps (F12, Ctrl-G, F8) put the target on the last visible row: after "go to definition" on
  `Nat.succ` only the docstring above it is visible, nothing below.
- Library sources are a trap: F12 into Mathlib opens a writable, elaborated tab (RSS 3 GB), and
  nothing says "library file"; Init targets are correctly read-only.
- The Problems panel should be where cross-file errors are read, but it shows `/private/tmp/…`
  and never reaches the line number or message within 140 columns.
- At 80x24 the infoview auto-opens on the first cursor move and leaves 34 text columns, and the
  status bar loses the check label as soon as there is a tab counter.
- Small surprises: undo back to the saved text keeps `*`; the rename box needs the old name
  deleted by hand; the terminal palette offers zoom; a crash recovery copy must be compared by
  hand (no "restore" command); in the GUI `⟳` and `⦃ ⦄` show as `?`.

## 5. Prioritised bugs

No P0/P1: no crash and no data loss in 35 scenarios or the soak. P2, in order: QA5-17 (engine RSS climbs to 3 GB in a 20-minute soak), QA5-02 (dependency
source opened writable and elaborated), QA5-04 (GUI glyphs missing/clipped), QA5-03 (Problems
paths), QA5-01 (GUI hover dead), with the user's QA4-02 and QA4-01. P3: QA5-05 … QA5-16, QA4-03.
