# QA pass QA-FE2 of round 7: Feel 2 (point-first layout and sessions, scrolling by points, smooth scrolling, very large files, goals after a cursor move)

Build: `f5a895b5` (main), worktree `/Users/eric/Github/IDEIL-wt-qa` (detached; moved from `91db8396`, no modified tracked
files; `LEAN_NUM_THREADS=8 lake build --wfail` (889 jobs), then `ideil ideil-gui ideil-engine` (970 jobs) and
`ideil-gui-test ideil-test`). LeAnTeX present in all three package folders. Date: 2026-11-14. Display: hidden background
instances (`IDEIL_GUI_BACKGROUND=1`, Retina scale 2, the harness default), no real input, no GUI lock taken, no window on
screen; the terminal UI through the pty harness. Load average 6 to 41 during the pass (other agents' builds and suites);
every timing figure below carries its load and is "to re-measure on a quiet machine" above 8.

Method: scripted flows through `scripts/gui-drive.sh` with `probe` / `expect` / `shot` and the frame trace
(`IDEIL_GUI_TRACE=1`: `sp`, `lp`, `tx`, `side`, `info`, `gw`, the `fgo` goal lines, `lexahead` lines), analysed by the
small readers in `QA-FE2/scripts/` (`b2an.py` presses against the drawn frame, `easean.py` ease curves, `layan.py`
resize sweeps, `keyan.py` keystroke frames, `tui_layout.py` the terminal sizes and the resize storm); the feel runner and
`scripts/parity.sh` under the timing lock; `tests/gui/golden.sh` run directly (hidden: the owner's watch toggle is on for
the golden suite, which only `gui-regress.sh` honours); the smoke and regress flows of the area. Most runs used
`IDEIL_CHROME=on`, the GUI's own default (gui-drive sets it off). Projects: an APFS copy `/tmp/rok5-qafe2` (removed);
generated files: 500,001 lines of `def`s, a 500,001-line file with a block comment, a nested comment, a docstring with
math and a multi-line string far down, 5,001-line `big5k.lean`, 80-error and 200-file fixtures. Nothing was downloaded,
no product code changed, nothing committed.

Verdict: **pass with defects**. Nine findings: 6 x P2, 3 x P3 (QA10-QAFE2-01 ... 09). No crash, no hang in normal use, no
data loss. Everything the review RV-FE2 found and FX-FE2 fixed is closed in the app. The layout, sessions, smooth
scrolling and the terminal UI behave as the records say. The defects are in the press and drag paths of lists and scroll
bars, in the keystroke cost of very large files with the default chrome, in the find widget on very large files, in
goals while a file is checked, and one stub check that fails at this head.

## A. The review's findings and FX-FE2's fixes, re-checked in the app

| Finding | Result | What was run |
|---|---|---|
| A1 panel lists keep the wheel's view when the list shrinks or is replaced | **closed** | 80 problems, one notch over the list (view 2 rows + 6 pt), the diagnostics shrunk to 3: the first row drawn whole at the top (`a1-problems-after-shrink.png`); presses at 665, 676, 684 / 686, 697, 705 / 708, 720, 728 pt selected problems 1 / 2 / 3, each jumping to its line. Search: two notches, a new search with one hit drawn whole from the top (`a1-search-replaced.png`) |
| B1 a catch-up answer adopted by a reopened large file | **closed** | 500,001-line file of code: `/-` typed at the top, Cmd-Down, Close Tab, Discard, Go to File the same path, `xx` typed, Cmd-Down. Both catch-ups ran at generation 3 and both ended after the reopen (1.58 s and 2.83 s, `b1-catchups.txt`); the reopened tab kept code colours after 12 s (`b1-reopened-tab-own-colours.png`); the control run (no close) turned to comment colours (`b1-control-comment-colours.png`) |
| B2 a press during a smooth-scroll ease | **closed** | setting on, a notch then a click 10 to 90 ms later at four part-row heights, 24 presses: each caret on the line drawn under the point in the frame before the press (0 off; 9 of the 24 would have differed with the next frame's position) (`b2-presses-during-ease.txt`) |
| An ease that outlives its surface or tab | closed | Page Down, a notch, then a tab switch 25 ms later and back; a notch then a window resize; a notch then Close Tab: every position equal to the run with the setting off; one frame drawn in the 3 s idle after |
| The sub-row offset after a zoom out | closed | a notch (2 rows + 14 pt at 18 pt rows), zoom out four times (17, 15, 14, 12 pt rows): the offset stays below the row height at each step (at 14 pt the line moves on by one row, offset 0); a press after it lands on the drawn line |
| Save As during a catch-up | no stall | a 500,001-line untitled tab (pasted), `/-` at the top, Cmd-Down, Save As 30 ms later; the next catch-up after an edit and a far jump came 1.1 s later (not 30 s), colours right. The catch-up overlapped the path change only partly |
| The far-jump check presses the scroll bar | closed | the stub output reads "a press on the scroll bar dragged far down: 500,001 lines 1542 µs"; the M6 row "scroll-bar thumb to the end" 3.98 ms |

## B. Layout

- Resize sweeps 2560 → 640 → 2560 points in 10-point steps, three zoom levels (rows of 18, 15 and 21 pt), six
  combinations (side bar; + infoview; + panel; + split; split without side bar; side bar + split): **document column 0
  never moved while the side bar kept its width** (0 of 1,158 steps per combination). The side bar gives way only when
  the left group is at 220 pt (window 750 with the infoview, 970 with infoview and split, 690 with a split), then the
  infoview down to its minimum; growing back, both keep their smaller widths (FE9 default 1). Narrow windows clip the
  panes past the right edge (decision 76). `layout-sweeps.txt`.
- Sashes pressed 1 pt off their centre and moved 40 pt: side bar +40 / −40, groups +40, panel +40, infoview +40 (its
  tile shows whole columns). Side bar dragged under 85 pt snaps shut and reopens in the same drag; never under 170;
  the infoview stops at 170, no snap.
- Panel: first height a third of the first window (241 of 724 pt), kept through windows of 1200, 700 and 900 pt, through
  hide and show; Maximize (757 pt) and Restore (241 pt) with the header buttons (chrome on).
- Sessions (chrome on, engine off): a split with a hand-set panel (301 pt), side bar 236, infoview 280, groups 494:373,
  restored at the same window exactly, at 1100 × 700 (ratio kept, 294:224) and at 2000 × 1200; the old-form GUI file
  (fixture `old-gui.session`) restores side bar 223, infoview 300, panel 163. `gui-smoke --flow session` PASS.
- Terminal UI at 80 × 24, 100 × 30, 140 × 40, 300 × 80 with five combinations: panes as the recorded rules say (side bar
  hidden under 100 columns, the split refused under 80 editor columns, the infoview yielding to a split). A storm of 400
  random resizes (10–320 × 4–90, then 1 × 1 … 320 × 2): alive, RSS 75 MB, Ctrl-L repaints. `test_stress.py` (4 tests),
  `test_narrow_terminal_panes`, `test_resize_and_redraw`: OK.

## C. Scrolling by points

- Feel runner (timing lock, hidden, load 14.0 → 5.4 for the parity part, 10.5 → 4.1 for the panes): a notch is 50 pt on
  the editor, the tree, the quick pick, Problems, Search, the infoview, the Markdown preview, the completion list, the
  hover, the key reference, the Library page, the OUTLINE section; the recorded trackpad swipe travels 225.88 pt at
  120 Hz and at 60 Hz (tree, completion list); monotone. The build output and the scratchpad follow their tails.
- Presses on drawn rows after a notch: the Explorer lands on the drawn row at every boundary tried; the editor and
  Problems likewise; **the quick pick does not (QA10-QAFE2-03)**. A press on a panel list moves the list to whole rows
  (QA10-QAFE2-07). A press in the same frame as a wheel event takes the next frame's row (QA10-QAFE2-08).
- Scroll bars: a track press jumps (one frame, also with smooth scrolling on) and holds the thumb; the thumb reaches the
  track's bottom when the last line is at the view's bottom and the wheel goes on to the last line's top (VS Code's
  `scrollBeyondLastLine`). **A drag moves in whole track rows (QA10-QAFE2-02).**
- Content that changes while scrolled: a file shrunk from 5,001 to 100 lines on disk while the view was at line 3,981
  shows its last line at the top, no gap; grown to 3,000 lines the view stays. A search re-run, the infoview's goal
  updates (position and part of a row kept over two updates, `info` flow) behave as recorded. Tab switches keep each view.
- Light 2026 and Dark 2026: scrolled editor and Problems drawn without artefacts (`light-theme-scrolled.png`).

## D. Smooth scrolling

Off: no frame eases (the feel runner's `wheel-smooth-off`: 1 frame a notch). On (`smooth-ease-curves.txt`): a notch eases
over 13–17 frames (100–133 ms, the cubic ease-out); a second notch 60 ms in continues from the drawn position; a notch
and a reverse notch return without overshoot; Cmd-Down and Go to Line 2500 ease with the composed jump (0.01 of the way
for 33 ms, then 0.99 at 42 ms, then the rest to 125 ms), as VS Code's record; a scroll-bar track press is one frame;
the recorded trackpad swipe is not eased (no frame moved without an input event; the same 225.88 pt). After an ease the
process CPU is back to 0–4 % (one tick of `ps`) within 0.5 s; `idle-smooth` 0.60 % over 10 s. View: Toggle Smooth
Scrolling writes `smoothScrolling = on` to the config and a restart eases (13 frames a notch).

## E. Very large files

- M6 (`parity.sh --only big`, timing lock, load 16.2 → 16.0): open 68.3 ms; key work p95 5.73 ms (n 31); far jumps
  C-End 3.24, Go to Line 3.08, thumb to the end 3.98 ms. The runner runs with the chrome off.
- With the chrome on (the GUI's default), 500,001 lines of `def`s (timing lock, load 12–14.5): keys at the end 4.4 ms
  median, at the start 5.5, at line 250,000 **8.6 ms, 23 of 25 over 8 ms** (QA10-QAFE2-04); Enter / Backspace 10–12 ms.
- Paste of 10,000 lines at the end: a 44 ms frame; undo 12 ms, redo 11 ms; two later frames of 15–18 ms after each.
  A 500,001-line paste: one 1.3 s frame. PgDn held (10 × 30 ms): 2.2–2.6 ms a frame. Thumb dragged top to bottom: lands
  at the end, 3.6 ms.
- Find: **0.77–0.79 s a keystroke** once the query is selective (QA10-QAFE2-05). Replace All replaces 10,000 of 500,001
  (QA10-QAFE2-09).
- Colours, hunted for a wrong colour that stays: views inside a block comment 100,000 lines below its opener (guessed
  code colours, comment colours after the catch-up), after a nested comment, in a docstring with math, in a 300-line
  string, after the comment's opener deleted (code), after undo (comment), after an edit above the view by Replace in
  Files during a catch-up (code), after a `git checkout` of the other version while the file sat in a background tab
  (reloaded, comment colours): every final state right; none stayed wrong. The math preview draws the docstring's
  formulas right after the jump. Breadcrumbs name the declaration after the docstring.
- Recovery: copies on, typed at the end of the 500,001-line file, SIGKILL one second later: the copy held the text; the
  restart restored it with the message.
- Memory over ten minutes of mixed edits, jumps, wheels, undo and redo on the 500,001-line file (load 10–41): RSS 885 MB
  after opening, 1,134 at 20 s, 1,263 at 120 s, 1,285 at 300 s, 1,319 MB at 620 s: growth slowing, not flat (the undo
  history grows with the edits; not judged a leak). The process used about 1.8 cores throughout (catch-ups, outline
  tasks, recovery copies).

## F. Goals after a cursor move

M7 (`parity.sh --only m7`, timing lock, load 7.0 → 5.9): **39.6 ms median, p95 64.9 (n 10)**, VS Code 91: PASS. A held
Down through the proof of `exists_forall_abs_le` (8 keys 33 ms apart): the goals of line 68 were shown within 300 ms;
right after the last key the previous request's goals (line 61) were still up; six goal requests in the whole flow (one
in flight at a time). A line without goals: "No goals at cursor". The infoview keeps its scroll position across goal
updates. **While the file is checked, no goals are requested, also for lines already elaborated (QA10-QAFE2-06).** The
"removed" marks (the Beam route only) were not run.

## G. What the status files left unverified

Goldens: all twelve 0 px (`tests/gui/golden.sh`, hidden). Feel runner after FX-FE2: the smooth scenarios and the pane
scenarios pass their figures. The find widget in a narrow group: `gui-smoke --flow chrome_v3` PASS; flows `targets`,
`point_layout`, `split`, `v7_split`, `session`, `a4_resize`, `welcome`, `v5_popups`, `v6_infoview`, `outline_external`,
`gui-regress --flow infoview_click`, `dialog_shot`: PASS. FX13's quit key from a dialog: the Close Tab dialog gives way
to the Quit question. Stub selections: `IDEIL_FE17_ONLY` 567/0, `IDEIL_FE18_ONLY` 898/0, **`IDEIL_FXFE2_ONLY` 441/1
(QA10-QAFE2-01)**. Idle CPU (feel runner): 0.8 % inside an idle step, 0.7 % with no script.

## Defects

| Id | Sev. | Title | Package |
|---|---|---|---|
| QA10-QAFE2-01 | P3 | Stub check "limits: a glyph millions of points away is not drawn" fails at this head (LeAnTeX's 100 em limit removed the far glyph the check expects) | FX-FE2 × FX-TX2 |
| QA10-QAFE2-02 | P2 | Scroll bar thumb drag (and a track press) moves by whole track rows: 18 pt steps in the editor (118 lines of 5,001), 22 pt in the Explorer | FE13 / FX16b |
| QA10-QAFE2-03 | P2 | Quick pick scrolled by part of a row: a press in the lower part of a row opens the row above; at the top nothing | FE13 |
| QA10-QAFE2-04 | P2 | Keystroke cost in a very large file grows with the caret's line while the OUTLINE section shows (10.5 ms at line 400,000) | FE18 / FX2 |
| QA10-QAFE2-05 | P2 | Find widget in a 500,001-line file: every key blocks the window for about 0.8 s | find widget |
| QA10-QAFE2-06 | P2 | No goals while the file is being checked, also for lines already elaborated | FX3 |
| QA10-QAFE2-07 | P3 | A press on a Problems or Search row after the wheel moves the list to whole rows | FE13 |
| QA10-QAFE2-08 | P3 | A press in the same frame as a wheel event lands on the next frame's row, not the drawn one | FE12 / FE13 |
| QA10-QAFE2-09 | P3 | Replace All in the find widget replaces only the first 10,000 matches | find widget |

Steps, expected and actual for each are in the pass's structured result; evidence under `QA-FE2/`.

## Not covered

Real input of any kind (trackpad momentum, a physical wheel, AppKit live resize, a dragged window edge), Option-wheel and
Shift-wheel (the scripted and injected wheel carry no modifiers), the diff tab's scrolling, the References, Sorries and
Audit lists, the symbol picker, the theme designer's list (rows by its own record), the scratchpad press path, a long
hover's presses, the Beam route's removed marks, the error lens in a 500,001-line file (no engine run on it), double-click
on a divider (no VS Code record), an older installed IDEiL reading a new session file, the terminal's old session
fixture.

## Independent re-check (QA-FE2 re-verification, commit f5a895b5, QA worktree IDEIL-wt-qa)

Re-checker: a second agent, not the finder and not a builder of the code. Same build (`f5a895b5`, main, detached, no
modified tracked files): nothing rebuilt (`lake build --no-build ideil-gui ideil ideil-engine`: "All targets up-to-date
(970 jobs)"; `ideil-gui-test ideil-test`: up to date, 1224 jobs). Hidden instances only (`scripts/gui-drive.sh`,
`IDEIL_GUI_BACKGROUND=1`, Retina scale 2, 1440 × 900 points, `IDEIL_CHROME=on` throughout, the frame trace on), each
launch with its own scratch HOME (`gui-drive.sh` sources `home-isolate.sh`); no real input, no window on screen, the GUI
lock never needed. Fixtures made afresh under `/tmp/qafe2-rc` (`f001` … `f200.lean`, one comment line each; `#check
undefinedThing1` … `80`; 500,001 lines `def f<i> : Nat := <i> -- n`, i = 0 … 500,000; a loose `Slow.lean`), the
repository's `tests/fixtures/big5k.lean`, and an APFS copy `/tmp/rok5-qafe2` (toolchain v4.35.0, installed). Timing rows
under the machine-wide timing lock (owner `QA-FE2-recheck`), two short stretches, released after each; load 11.8 to 18.3
there (every figure to re-measure on a quiet machine), 5.8 to 17 elsewhere. Nothing was downloaded, no product code
changed, nothing committed; no process of the re-check left running; the owner's `~/.config/ideil` unchanged.
Evidence (text excerpts, small crops, every flow and reader used): `/tmp/ideil-qa/QA-FE2/recheck/`.

| id | reported | my verdict | my sev | times |
|---|---|---|---|---|
| QA10-QAFE2-02 | P2 | CONFIRMED | P2 | editor 3/3 (identical figures), a pure thumb drag 1/1, Explorer 3 pt 1/1 (identical) and 1 pt 3/3, track press 6/6 |
| QA10-QAFE2-03 | P2 | NOT REPRODUCED | — | 25/25 presses at absolute points land on the drawn row; the original method gives the reported results 4/4 |
| QA10-QAFE2-04 | P2 | CONFIRMED | P3 | 7 interleaved runs (lines 100,000 / 250,000 / 400,000, the end, chrome off twice, side bar hidden) |
| QA10-QAFE2-05 | P2 | CONFIRMED | P2 | 2/2 (one key per 2.5 s; the query typed in one frame) |
| QA10-QAFE2-06 | P2 | CONFIRMED | P2 | 3/3 busy windows (rok5 first check, rok5 recheck, a 25 s check of a loose file) |
| QA10-QAFE2-07 | P3 | CONFIRMED | P3 | Problems 2/2 presses, Search 1/1; the Explorer control keeps its position |
| QA10-QAFE2-08 | P3 | CONFIRMED | P3 | editor 4/4 presses, Problems 2/2; the next-frame controls as expected |
| QA10-QAFE2-09 | P3 | CONFIRMED | P3 | 1/1 |

- **02** observed (`thumb-drag-recheck.txt`): big5k.lean, track `1418 87 14 774`: a track press at the centre, then the
  original drags: thumb y 465 (+0 … +6), 482 (+9 … +24), 500 (+27 … +42), 518 (+45), first line 2480 / 2598 / 2716 /
  2834, the same in 3 of 3 runs. A pure thumb drag (grabbed 5 points above its centre, 1 point steps): the thumb stays
  at 465 while the pointer moves 13 points, then jumps 17 points at y 483, a track-row boundary (87 + 22 × 18).
  Explorer (track `235 68 8 732`, thumb 116 points): 68 / 90 / 112 in 22 point steps, as reported; in 1 point steps the
  thumb also moves back up once (90, 68, 90 at pointer −300, −299, −298 from the track's centre) in 3 of 3 runs. Track
  press at six heights: the drawn thumb's centre −7, −3, +1, +7, −2, +6 points off the press. Not measured: the step on
  the 500,001-line file (the reported 11,800 lines is arithmetic). Cause (read): `State.scrollbarMouse`
  (`Ideil/UI/RunMouse.lean:52-58`) maps the pointer's cell row `m.row` through `Scrollbar.topFor` over the track's rows;
  the grab `sbGrab?` (lines 63-64) is a row count and the track press (line 69, `Scrollbar.jump`,
  `Ideil/UI/Scrollbar.lean:76-81`) centres on a row, while the thumb is drawn at the exact share (`PxScroll.thumbY`,
  `Ideil/UI/PxScroll.lean:56-70`). The Explorer's back-step, suspected from the code, not traced: the tree track's rows
  are laid out from the drawn rows' header flags (`PxScroll.rowY` with `PxSide.headerFlags`, `PxSide.lean:406`), which
  change once the root header scrolls out, so one point maps to another track row after the tree moves. Fix: with pixel
  chrome take `m.pt`'s y against the slider's band and thumb (`PxScroll.sliders`), keep the grab in points and set the
  position in points (rows and the part of a row, the inverse of `thumbY`); a track press centres the thumb on the point.
  Test: a stub check dragging each slider (editor; tree from its top, across the header row; infoview; a panel list) in
  1 point steps through the shell's hit map: the drawn thumb's top follows the pointer within 1 point and never moves
  against it; a track press at several heights leaves the drawn thumb's centre within 1 point of the press.
- **03** not reproduced (`quickpick-recheck.txt`, `quickpick-after-notch.png`). The original clicks were
  `mouse click @pick.row:0 by 0 (y-79)`; 79 is the centre of `pick.row:0` before the notch (68-90), but the target is
  resolved at the click, after the notch, where it is 62-84 (centre 73): every click landed at y − 6, which is exactly
  the reported "6 points below" (re-run with that method: intended 70 → Welcome, 86 → f002, 304 → f012, 330 → f013, as
  reported). Clicks at absolute points through the fixed box target `@pick`, one fresh launch each: 66 and 67 nothing
  (the list starts at 68: input 38-64 plus 4), 68-83 f002, 84-85 f003, 303 f012, 304-325 f013, 326-331 f014 (the row
  shown in part), 333 nothing; two notches (row 0 = f004 at 56-78): 77 f004, 78-79 f005, 319 f015, 320-331 f016; a press
  after a hover frame: the same as the clicks. The shot agrees with the targets (f002's label cut at 68, f005's hover
  band 128-150, f014 cut at 332; the original's "visible from 64" is the input box's bottom border). Missing from the
  steps: press points that do not move with the list (`@pick`, `@pick.input` or absolute points).
- **04** observed (`large-file-keys-recheck.txt`; medians of 25 keys, ms; loads 14.3-18.3): chrome on, line 100,000
  6.9 (6.1-9.7, 3 over 8 ms), 250,000 8.8 (7.7-19.8, 22 over), 400,000 10.4 (10.0-13.6, 25 over); end of the last line
  4.1; side bar hidden at 250,000 4.8; chrome off 4.7 at 250,000 and 3.9 at 400,000. About 1.2 ms per 100,000
  declarations before the caret, flat without the OUTLINE section. One correction to the report: `scripts/parity.sh`'s
  M6 runs with `IDEIL_CHROME=on`; it misses this because its file is 500,000 comment lines with no symbol. Cause
  (read): `Chrome.currentSymbol?` (`Ideil/UI/Chrome.lean:176-180`) is `symbols.findIdx? (· == x)`, a linear scan with
  a structural `UISymbol` comparison up to the current symbol's index, called by the side bar painter
  (`PxSide.lean:287`, `:319`), `View/Panes.lean:110` and `RunChrome.lean:313`. Severity P3: only files with hundreds of
  thousands of declarations reach the budget, still well inside a 60 Hz frame (P2 if M6's 8 ms is meant to hold for
  files of declarations). Fix: keep the index beside the enclosing-symbols cache or find it by a binary search on the
  ranges. Test: a `LargeFileKeys` check: a keystroke at line 400,000 of 500,001 `def` lines with the OUTLINE section
  shown costs at most a small multiple of one at line 1; an M6 file with declarations. Not re-measured: Enter and
  Backspace in the middle, the background frames after edits.
- **05** observed (`find-widget-recheck.txt`, loads 11.8-14.0): f 12.8 ms, f4 80.3, f49 782.9, f499 775.1, f4999
  773.3, f49999 783.8; the query typed in one frame: one 3,222 ms frame. The cost follows the lines scanned (f4 reaches
  the 10,000 cap near line 48,889, f49 near line 498,889): about 1.6 µs a line. Cause (read): `FindState.recompute`
  (`Ideil/UI/Find.lean:336-344`) runs `Find.searchCut` synchronously in the reducer on every query change, and
  `searchLiteral` (`Find.lean:162-190`) turns every candidate line into a character array (`line.toList.toArray`, then
  `map norm`). Fix: search without a copy per line, and on large documents in a task or with a line budget per frame (as
  the lexer's catch-up), the count shown when done. Test: a timing check: a key typed into the find widget over the
  500,001-line file costs under a fixed bound of frame work (for example 50 ms), the count arriving later.
- **06** observed (`goals-while-checking-recheck.txt`; supervised engine, the default): rok5's first check: progress
  `line 256` at two polls, goals at 60:3 empty, the first request (`fgo k=req id=1`) only as progress turned idle;
  recheck after typing at 54:1: progress `line 257` at two polls, the infoview still showing 68:3's goals at 66:7, its
  request (`id=4`) only at idle. A loose file with a finished tactic proof on lines 1-4 and `#eval IO.sleep 25000` on
  line 6: 16 polls over 24 s with progress `line 6` and the goals at 3:5 empty; the request at idle, then
  `p q : Prop / hp : p / hq : q / ⊢ q`. The user guide says the infoview shows `(updating…)` while Lean works "there"
  (`manual/Manual/Guide/Infoview.lean:27`, `Guide/Lean.lean:58`). Cause (read): `EngineBridge.goalsStep`
  (`Ideil/UI/EngineBridge/Goals.lean:68` to show, `:81` to ask) needs `!busy`, and `busy` (`Goals.lean:100`,
  `Poll.lean:487`) includes the engine's own "elaborating" status, not only "the engine does not hold the current text"
  (an op in flight, an unsent edit, a switch). Fix: ask, and show the answer, once the engine holds the current text,
  also while it elaborates (Lean's server answers when the position's snapshot is ready, not checked here; the supervised
  worker's goal call needs the same wait), keeping the stale mark for positions not yet elaborated. Test: a flow or engine lane on a
  file whose last command keeps the check busy (`#eval IO.sleep 25000` after a finished proof): the goals in the proof
  are shown while progress still reads the last line.
- **07** observed (`list-press-recheck.txt`, `search-press-before.png`, `search-press-after.png`): Problems, a notch
  (rows moved up 6 points: icons 663 → 657 + 22k), then a press on the top part-row: the list moves 6 points down to
  whole rows (lp 5000 → 4400), problem 3 selected; a second notch and a press on a whole row: the same (9400 → 8800),
  problem 9 selected. Search: the match boxes 682 / 704 → 688 / 710 (6 points down), lp 5000 → 2200, the pressed hit
  right. Explorer: lp stays 5000. Cause (read): `PanelState.select` (`Ideil/UI/Panel.lean:236-248`) clears `listWheel`
  (line 241) on every selection change, so the list falls back to its whole-row scroll and drops `listView`'s part of a
  row. Fix: keep `listWheel` and `listView` when the new selection is inside the drawn view; drop them only when the
  window has to move to the selection. Test: after a notch over Problems and over Search, a press on the top part-row
  and on a whole row selects the row drawn and leaves the list's drawn position unchanged.
- **08** observed (`same-frame-recheck.txt`): the editor's text starts at y 87; the original flow presses at 0 points
  into the view (not 11): drawn first line 1, the press in the notch's frame took line 3 (the moved view's top line,
  then revealed whole: sp 3600); drawn sp 3600, 90 points in: line 10 (drawn: line 8). Clean cases: drawn sp 0, 11 points
  in: line 4 (drawn: line 1); drawn sp 5000, 90 points in: line 11 (drawn: line 8); a press one frame later gives the
  same lines, as it should. Problems: drawn lp 0, y 674 (problem 1's row) selected problem 3; drawn lp 4400, y 696
  (problem 4's row) selected problem 6. Cause (read): `App.applyEvents` (`Ideil/UI/App/Loop.lean:49-79`) applies a
  batch in order; the press's cell comes from the frame drawn last, but the reducer reads its line or list row from the
  state the batch's earlier wheel event has moved; only eases wait for the batch's end (`State.afterEvents`). Fix: apply
  a batch's pointer presses before its wheel events, or read them against the drawn state as FX-FE2 did for eases.
  Test: a stub check with a wheel event and a press in one batch over the editor and over Problems: the caret or the
  selection lands on the row drawn under the point in the frame before the batch.
- **09** observed (`replace-all-recheck.txt`): "Replaced 10000 occurrences, 1/10000+ left"; the saved file has 10,000
  lines with `: Int :=` (f0 … f9999) and 490,001 with `: Nat :=`. Cause (read): `RunPanel.replaceAllMatches`
  (`Ideil/UI/RunPanel.lean:185-204`) replaces `f.hits`, which `Find.searchCut` caps at `Find.cap` = 10,000
  (`Ideil/UI/Find.lean:159`). Fix: when the hits are capped, search again without the cap for Replace All (VS Code's
  `_largeReplaceAll`). Test: Replace All over a file with more than 10,000 matches replaces every one in one undo step,
  and one undo restores all.

Not verified here: any figure on a quiet machine; the Beam route for 06 (the supervised route only); 02 with smooth
scrolling on and on the 500,001-line file; the Explorer back-step's cause by a trace.

Owner's hand checks:

1. 02: drag the editor's scroll bar thumb slowly in a file of about 5,000 lines: does the thumb stay under the pointer,
   or move in steps of about 18 points? Then the Explorer of a folder of 200 files from its top: does the thumb ever
   move up while you drag down?
2. 08: in a long file, flick two fingers on the trackpad and click while the text still moves: does the caret land on
   the line you clicked, as drawn?
3. 06: open `RokickiConstant/PartialSums.lean` of the Rokicki project fresh and, while the status still shows
   progress further down, put the cursor inside the first proof: do the goals appear before the file is done? (VS Code's
   lean4 infoview is expected to show them as soon as the position is checked; not in the parity record, not checked here.)

## Independent re-check: QA10-QAFE2-01 (commit f5a895b5, QA worktree IDEIL-wt-qa)

Re-checker: another agent, neither the finder, nor a builder of the code, nor the re-checker of 02 to 09 above. Same build
(`f5a895b5`, detached, no modified tracked files, LeAnTeX present in the three package folders): nothing rebuilt (`lake
build --no-build ideil-gui-test`: "All targets up-to-date (1221 jobs)"). The stub executable only: no GUI instance, no real
input, no lock, no timing figure. Each run was a bash script doing exactly the steps, with its own scratch HOME
(`scripts/home-isolate.sh`; ELAN_HOME kept, the toolchain by full path, nothing downloaded; every HOME held only the suite
trust file afterwards). Two read-only probes laid the check's formulas out through the built modules (`lake env lean --run`
on files outside the worktree, which stayed clean). Load 5.2 to 10.6. Evidence:
`/tmp/ideil-qa/QA-FE2/recheck/01-stub-limits-recheck.txt`, the probes `01-probe-layout.lean` and
`01-probe-old-settings.lean` beside it.

| id | reported | my verdict | my sev | times |
|---|---|---|---|---|
| QA10-QAFE2-01 | P3 | CONFIRMED | P3 | 6 of 6: the steps as written 3/3 (83 passed, 1 failed), `IDEIL_FXFE2_ONLY=1` 1/1 (441/1), with unit times 1/1 (unit 121, 84 checks), in qa.sh's static shard `2/4` 1/1 |

- **01** observed: the same FAIL line and detail in every run: `1 formulas with a far glyph; #[a\kern 2957967em b: #[ui
  glyph 0 0 61 …, ui glyph 145968 0 62 …]]`. The probe, doing the check's own computation per formula:
  `a\kern 2957967em b` is laid out with the kern cut to 100 em, `b` at 145968 hundredths (1,459.68 pt), not far, drawn,
  and counted as bad because the check's bad test (`LeanTests/SubPoint.lean:296`) looks only for code point 62;
  `\raisebox{-2957967em}{b}` is refused (`IDEiL: formula too large to draw (2,957,967 em high; at most 1,000)`), so no
  far glyph; `a\kern -2957967em b` still lays `b` at −4,294,967,316 hundredths (2^32 + 20 to the left; a wrapped word
  would put it 0.2 pt left of the formula) and the back end gets only `a`. So far = 1 and bad = 1. Negative sizes are not
  cut because `maxSize` is an upper bound (KaTeX's `calculateSize` takes the minimum), and `overLimits?` sees that
  formula's width as 0. On the same build, with LeAnTeX's defaults (no `maxSize`, no extent limit: what
  `TexMath.layout` used before FX-TX2), the three formulas give far glyphs (`b` at x 4,294,968,852, at y 4,294,968,084,
  at x −4,294,967,316) and none reaches the back end: far = 3, bad empty, the check holds. The back-end guard
  (`ChromeOp.fitSub` in `IdeilGui.drawChrome`) works; the check went stale when FX-TX2 (merged in `f5a895b5`: LeAnTeX
  pin `c2a35fad` → `856cb93b`, `maxSize := some 100` at `Ideil/UI/TexMath.lean:231`, `overLimits?` at `:210-219`)
  changed what the layout hands it. FX-TX2's gate ran the MATH_COST, MATH_EDGES and TX6 selections, not FXFE2 or the
  whole stub suite (its status file). Main at `94a73b00` has not changed the check, the layout, the guard or the pin
  since (`git diff --stat`; not run there). The fixed row QA10-RVFE2-A5 names this check as its test; that row's own
  repro (`a\kern 2957967em b`) no longer reaches the guard.
- A correction to the suggested fix: "assert that the layout bounds the kern (far == 0)" fails at this head too (the
  negative kern still gives a far glyph). Fix: (1) keep the guard's check independent of the product's layout limits:
  lay the three formulas out with LeAnTeX's defaults (`LeAnTeX.layout tex {}`, `DisplayList.ofBox`, `{ dl } :
  TexMath.Laid`, `sizedAt 1452 200`, as `01-probe-old-settings.lean` does) and add direct far ops through `drawLog` (a
  glyph at x ±4,294,967,316 and one at y 4,294,968,084); count as bad only a drawn glyph whose op lay past `subBound`, not
  any drawn `b`; (2) give the limits their own check through `TexMath.layout`: the positive kern draws `b` at 145968, the
  negative raise is refused with the "em high" reason, and the negative kern's far `b` never reaches the back end. Test:
  that check, failing at `f5a895b5` and passing after; and the whole stub suite, not a selection, in the gate of any
  package that changes the layout's settings.

Side observation for the overseer (not 01; in no BUGS row or status file): the same shard fails four more checks, which
also fail alone (`IDEIL_TEST_UNITS=GuiFeatures.run,ThProv.runAll,ThCompose.runAll`: 149 passed, 4 failed): `theme: GUI
frame identical to Theme.gui's (U10a)` and `theme: GUI draw log identical to Theme.gui's (U10a)` (GuiFeatures.run), `TH14:
every preset's frame of every scene and front end is unchanged (300)` (120 differ, first dark2026 search gui;
ThProv.runAll) and `TH15: the window frame of every scene without the designer is the recorded one (guard)` (27 of 34
scenes; ThCompose.runAll). `IDEIL_TH_ONLY=1 IDEIL_TH_NO_TIMING=1` gives 227 passed, 2 failed here; QA-TH recorded 229/0
at `91db8396`, 48 commits earlier. The TH15 scenes still equal to their recording are exactly those without an editor
cursor line (diff, image, markdown, web, web-side, welcome). Suspected from the log and a short read, neither built nor
traced: FX16b's `01edeef7` (the cursor line's outline as four edges, the left one in the gutter cell's colour,
`Ideil/UI/View/Editor.lean:429-437`) changed every editor frame, and `7a18efd7` re-recorded only the R6B5a hit digests,
not `tests/th/frame-digests.txt` (`IDEIL_TH_DIGEST_UPDATE=1`) or `screen-digests.txt` (`IDEIL_TH15_DIGEST_UPDATE=1`).
U10a compares two frames drawn in one process, so a stale recording does not explain it; the new left edge takes the
gutter cell's colour or `th.editor.bg`, which may differ between `Theme.gui` and `Theme.ofSpec darkPlusGui`. FX16b's gate
lists the whole GUI suites as not run. The acceptance's gui stage fails on these as well, so fixing 01 alone will not
turn it green.

Not verified here: the parent commit itself (no build of `c838533c`); the side observation's cause.

Owner's hand checks for 01: none (a stub check; nothing on screen).
