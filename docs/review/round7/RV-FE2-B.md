# RV-FE2, reviewer B: Feel 2 (split views and sessions in points, sub-point drawing, pixel and smooth scrolling, the large-file edit path, far jumps, the goal poll)

Reviewed: the code of FE8, FE9, FE9b, FE10, FE11, FE12, FE13, FE13b, FE17, FE18, FX2, FX3, FX7 as it stands on main at
`62907642` (read from `git archive 62907642`). Lens: evidence and structure. Runs: in the built copy
`/Users/eric/Github/IDEIL-wt-qa` at `1e100b1b` (an ancestor of `62907642`; of the files the findings rest on, only
`Ideil/UI/State/Frame.lean` differs between the two, in one line of `prepareInfoLay`, not used here), under the
sanctioned scratch home (`scripts/crashpad-off.sh`, `scripts/home-isolate.sh`), windowless executables and
`lean` on scratch files (LEAN_PATH set by hand, so Lake was never invoked). Nothing was downloaded, nothing
was built, no checkout was changed.

## Verdict: sound with changes

The large-file edit path's caches are correct for one document: the version log, the per-edit diff, the
lexer splice bound and the guessed windows hold up under reading and under 166,000 fresh fuzz inputs. The
split-view port matches Code-OSS on the cases it simplified, and the proofs' zero-proportion edge cannot be
reached from the product. The C op store is bounded. Two defects need a change before this track is called
done. A catch-up answer is matched to a tab by (path, generation), and generations restart for every new
tab, so a reopened file can adopt another text's lexer states and math spans and mark them exact (B1). A
press during a smooth-scroll ease is applied after the tick that moves the view on, so it lands on the next
frame's row: the wrong line, or the wrong completion inserted. The module's docstring claims the opposite,
and no test covers it (B2). The rest are minor.

## Findings, most serious first

### B1 (P2, ran): a catch-up answer is adopted by another document with the same path and generation

- **Where:** `Ideil/UI/RunLexAhead.lean:65` (`waits` matches `d.doc.path == path && lexAhead?.1 == some a.gen`),
  `:54` (adopted when `d.hl.gen == a.gen`). The key is not unique: `EditorDoc.hl` starts at
  `HighlightCache := {}` (`Ideil/UI/State/Doc.lean:141`), so every new tab counts generations from 0 again.
  The same pairing is used for the big-file outline tasks: `RunChrome.outlineAnswer` (`Ideil/UI/RunChrome.lean:92`,
  path and `editGen`) and `outlineMergeAnswer` (`Ideil/UI/RunNav.lean:157`). `editGen` also restarts per tab.
- **Scenario:** file P (large) is edited once and jumped to its end; its frame asks for the catch-up at generation 2.
  The tab is closed with Don't Save (or File > New File reuses `untitled-1.lean`, `RunDisk.untitledName`). P is
  opened again, edited once (generation 2 again), its frame asks for its own catch-up. The first task (about
  1.2 s per 500,000 lines on a quiet machine, 3 to 4 s under load) answers. The new tab adopts the old text's
  lexer states and math cache. Its own answer is dropped later (`lexAhead?` was cleared).
- **Evidence:** `/tmp/rev-rv-fe2-work/h1.lean` and `h2.lean`, evaluated against the product's `RunLexAhead.kick`,
  `LexAhead.run`, `RunLexAhead.answer` and `prepareFrame`. Text A starts with `/-`, text B with `xx`, both at
  generation 2. After A's answer, B's `hl.valid` is 41 of 41 and line 1's start state differs from
  `Scan.Cache.build` of B. With the math preview on, A's lines are `-- $x^i$ and $y_i$` and B's are
  `def vi : Nat := i`. B's math cache then claims `#["x^20", "y_20"]` on its line 20 (`def v20 : Nat := 20`), where
  a fresh scan finds nothing, and still claims it after an edit at line 38 and another frame.
- **Consequence:** wrong colours for the rest of the file, and the discarded text's formulas rendered over
  unrelated lines. Both are marked exact, so nothing corrects them until an edit at or above the first wrong
  line. The trigger is rare: the first task must still be running. The outline variants show the closed
  tab's outline rows, which then go to wrong lines. Their window is about 100 ms.
- **Fuzz:** `edit-caches` cannot reach this: it runs one document per case.
- **Direction:** key the jobs by a per-document identity that is never reused (a process-wide counter given
  when an `EditorDoc` is made, or a nonce kept in `lexAhead?` and carried by the seed and the answer), or take
  `HighlightCache.gen` from a process-wide counter. Add a check with two documents of one path.
- **Package:** FX7 (the outline variants FX2, FX7).

### B2 (P2, ran): a press during a smooth-scroll ease lands on the row of the next frame, not the one drawn

- **Where:** `Ideil/UI/App/Loop.lean:50` applies `Event.tick now` before the frame's events. With
  `smoothScrolling` on, that tick advances every ease (`RunSmooth.smoothStep`, `advanceEases`,
  `Ideil/UI/RunSmooth.lean:137`, `:220`). The GUI shell maps the press with the hit map of the state last drawn
  (`IdeilGui/Loop.lean:368`, `readInput`). The reducer then reads the row against the moved state:
  `State.textRowOf` and the scroll position for the editor, or `c.scroll + (m.row - r.y) + m.nextRow` for the
  completion list (`Ideil/UI/RunNav.lean:512`). The module docstring promises the opposite
  (`Ideil/UI/RunSmooth.lean:27`: "A press during an ease hits what is drawn"), as does FE17's decision table.
- **Evidence, editor:** `/tmp/rev-rv-fe2-work/h3.lean`. A notch over the editor; the frame drawn 8 ms later
  is 8 points into the ease. A press at 18 heights of a row is mapped with that frame's hit map, then
  applied as the loop does (the next tick first). With the next tick 8 ms later, 8 of the 18 land one line
  lower than the line drawn under the point. With 17 ms (60 Hz), 16 of the 18 do.
- **Evidence, completion:** `h5.lean`, PaneScroll's 60-item completion scene. The list is drawn at row 0 + 8 pt
  and is at row 1 + 6 pt when the press is applied 17 ms later. All 180 press heights insert the item below
  the one drawn (`w00` clicked, `w01` inserted).
- **Tests:** `LeanTests/SmoothScroll.lean` has no press during an ease. The press-at-every-offset checks
  (`PixelScroll`, `PaneScroll`) press on the very state that is drawn, with no tick in between.
- **Consequence:** with the setting on (off by default), a click shortly after a notch (inside the 125 ms ease)
  puts the caret on the wrong line or inserts the wrong completion. The quick pick and the other eased lists
  behave alike.
- **Direction:** apply a frame's pointer events to the state that was drawn. Keep the tick first for the
  clock, but advance the eases after the batch's input events (or end them at the drawn position when the
  batch holds a press). Add a check that replays the shell's order: a tick, then a press mapped with the
  previous frame's hit map.
- **Package:** FE17.

### B3 (P3, ran): after a zoom out, the editor's sub-row offset can exceed the new row height

- **Where:** `Ideil/UI/State/Layout.lean:527` (`clampScroll`, called by `resize` at `:539`) restores the normal
  form only at the last line. A zoom changes `pxGeom.cellH` (`IdeilGui/Loop.lean:209` `pxSync`, `:664`
  `zoomEvents`), and nothing brings `scrollSub` under the new `rowHund`.
- **Evidence:** `/tmp/rev-rv-fe2-work/h1.lean`: `(scrollLine, scrollSub, rowHund)` = `(11, 1700, 1800)`, then
  `(11, 1700, 1400)` after the cell height went to 1400 and the resize.
- **Consequence:** small. The view looks like a valid position (line 12, 3 points cut) and hits agree with
  drawing. But the first row, `scrollLine`, lies wholly above the text area: a caret there is hidden while
  `ensureVisible` counts it as visible, and `Find.visible` counts that line. The infoview, the build output and
  the completion list keep sub-row offsets in cell heights too. No test zooms while scrolled.
- **Direction:** keep the position in points across a change of `rowHund` (re-split `scrollPos`) in
  `clampScroll` and in the list surfaces' clamps. Add a zoom check.
- **Package:** FE12 (the lists FE13, FE17).

### B4 (P3, ran): a background tab reloaded from disk is compared line by line on every tick

- **Where:** `Ideil/UI/State/Frame.lean:175`. `refreshInvisible` computes `known := sameLines d.hl.snap d.buf.lines`
  for every text tab in each `prepareFrame`, which the shared loop runs on every tick, drawn or idle
  (`Ideil/UI/App/Loop.lean`, `tickOnce`). Only the shown tabs' `hl.snap` follows their text.
  `RunDisk.reloadDoc` replaces a background tab's buffer and leaves `hl` alone.
- **Evidence:** `/tmp/rev-rv-fe2-work/h6.lean`. The background tab is reloaded with the same 2,001 lines (new
  strings, the last line changed). After five frames `sameLines hl.snap buf.lines` is still false and
  `invisible.tag` is `none`. Each frame therefore compares the two texts by content up to the first difference,
  here the whole file.
- **Consequence:** linear in that file's size on every tick (60 a second while input is recent), until the user
  shows the tab. It matters for very large files changed on disk with the same line count; nothing is wrong
  on screen.
- **Direction:** when `known` is false, compare `inv.snap` with the buffer, which is pointer-equal after the
  first update, instead of `hl.snap`. Or bring `hl` along on a reload (`invalidateFrom` with the reload's text).
- **Package:** FX2.

### B5 (P3, ran): an editor ease is dropped part-way when its tab is left by a press

- **Where:** `Ideil/UI/RunSmooth.lean:143`. The editor's ease is keyed by `(activeGroup, active)`
  (`edKey`, `:88`). When the shown tab changes it is dropped at the position it had reached. Keys and commands
  first move the editor to the ease's target (`keyEase`); a press on another tab, a middle-click that closes a
  tab before the active one, or a tab drag do not go through `keyEase`.
- **Evidence:** `/tmp/rev-rv-fe2-work/h4.lean`. Page Down eases tab a towards 1800 (the setting-off position
  is also 1800). A press on tab b 30 ms in leaves tab a at 1000, and tab a is still at 1000 when shown again,
  its caret line cut at the bottom.
- **Consequence:** the left tab shows a sub-row position nobody chose. Presumably VS Code keeps the editor's
  scroll target when it saves the view state (not observed in this review).
- **Direction:** on a tab change, end the ease at its target. Key the ease by the document rather than by the
  tab index.
- **Package:** FE17.

### B6 (P3, read): the panel lists' wheel view is not clamped when a list shrinks under it

- **Where:** `Ideil/UI/PanelRows.lean:109` (`windowStart`) and `:123` (`problemStart`) clamp the first row to
  `size - n`. `viewSub` (`:132`) keeps the wheel's sub-row offset as it was.
- **Scenario:** the list is scrolled to its end at row 36 + 8 pt; a search refresh or new diagnostics shrink
  it from 50 to 40 rows. It is then drawn at row 27 + 8 pt, past the deepest position (row 26 + 8 pt), with an
  empty strip of up to 42 points under the last row. Hits agree with the drawing, so only the look is wrong,
  until the next notch normalizes the position.
- **Direction:** clamp the stored view with `RowScroll.maxOf` when the list changes (as
  `InfoviewState.clampRows` does for the infoview).
- **Package:** FE13.

### B7 (P3, read): the shell keeps `pxEvents`' state only for fields listed by hand, and the tests bypass that filter

- **Where:** `IdeilGui/Loop.lean:302` (`pxSame`). `readInput` keeps the state `pxEvents` returns only when one
  of the listed fields changed. The stub helper `LeanTests/PaneScroll.lean:51` (`wheel`) keeps `pxEvents`'
  state unconditionally, so a field missing from the list cannot fail any stub check.
- **History:** this is how the hover's scroll never worked in the app (QA10-FE1802) while FE13's checks passed.
  FE18 added the field and one shell-step check for the hover only.
- **Direction:** have each `pxEvents` step return whether it changed something, and let the tests go through
  the same filter, for example by sharing a pure step between the shell and the tests.
- **Package:** FE18 (FE13's helper).

### B8 (P3, read): the far-jump check named "a scroll-bar click" never presses the scroll bar

- **Where:** `LeanTests/FarJump.lean:59`. `Jump.thumb` is `s.setScrollLine (n * 9 / 10)`. The check at `:170`
  ("the frame after C-End, Go to Line and a scroll-bar click …") therefore cannot fail for work done in the
  scroll bar's press path (`Scrollbar.setScrollTop` and `lineAtRow`).
- **Today:** that path is cheap (read), and the parity runner measured the real thumb drag. The stub check is
  not a guard for it.
- **Direction:** drive the jump with a press on the editor's slider band through `update`.
- **Package:** FX7.

### B9 (P3, suspect): huge sub-point coordinates wrap at 2^32 and can land inside the window

- **Where:** `IdeilGui/Backend.lean:335` (`subWord`) passes `v mod 2^32`, and C reads it as `int32_t`.
  `ChromeOp.outside` (`Ideil/Term/Screen.lean:273`) drops only ops that end left of or above the window. An op
  at more than 2^31 hundredths of a point (about 21 million points) to the right or below is therefore kept,
  and its wrapped coordinate can fall inside the window. The `w`, `h` and `size` fields wrap through
  `Nat.toUInt32`.
- **What would settle it:** whether LeAnTeX bounds a formula's dimensions (no `\maxdimen`-like bound was found
  in IDEiL). An evaluation of a formula with a huge kern through `TexMath.layout` and `PxFrame.screen` would
  settle it.
- **Direction:** clamp sub-point coordinates to a window-sized range (drop the op when it lies past the window's
  far edges) before packing.
- **Package:** FE11.

## The status files' claims

### Confirmed by running (copy `IDEIL-wt-qa` at `1e100b1b`)

- **Fuzz `edit-caches` (FX2, FX7):** the stored case replays. It passed 6,000 inputs at seed 4242, and 80 rounds
  of 2,000 inputs with fresh seeds (`--long 90 --scale 10`), so caches, windows and catch-ups equal a scan from
  nothing for single-document sequences.
- **Stub suite:** `IDEIL_FE17_ONLY=1 ideil-gui-test` 562 passed, 0 failed; `IDEIL_FE18_ONLY=1` 921 passed,
  0 failed; the whole `ideil-gui-test` 4,971 passed, 0 failed.
- **FE17:** "Page Down eases to the position it scrolls to with the setting off" (1800 and 1800, `h4.lean`).
- **FE17, eases end:** an ease ends (`smooth.active` false after the target) and the editor's ease ends when
  its tab changes (`h4.lean`).

### Confirmed by reading

- **FE8 port:** proportional `layout` and `saveProportions` agree with Code-OSS `splitview.ts`, including
  `total = 0` (the views keep their sizes). The proofs (`layout_inLimits`, `layout_contentSize`,
  `layout_layout_proportional`) state what their prose says. Their hypotheses are met by the `#guard` examples,
  and no definition is degenerate.
- **TR13's zero-proportion edge cannot be reached:** `Points.proportionsOf` turns `.ratio 0 0` into `(1, 1)`;
  `.right` gives both parts at least 1; the terminal's `cellGroups` gives both at least 1; the session reader
  drops a `splitRatio` with a 0; `saveProportions` needs content above 0 and records visible proportional
  views only.
- **The product never re-lays out a proportional split view:** it rebuilds `proportionalOf` from the saved
  proportions each frame and calls `laidOut`. `layout_layout_proportional` is therefore stronger than the
  product needs, and `laidOut`'s shortcut is not proved; its docstring's argument holds.
- **FE10 sessions as input:** point keys are clamped to [20, 4000]. `splitRatio` needs both parts above 0 (huge
  values lay out sanely). Another `version` is ignored with a reason, and old cell keys are converted. Restored
  scroll lines are clamped to the last line.
- **FX2 lexer cache:** the splice bound (`spliced`) is right for both insertions and deletions, worked
  through `Chars.insertAfter` and `deleteAt`. `LineLog.since` and `LineDiff.andThen` compose correctly. Followers
  fall back to their own comparison when the log is short or after a `reset`. `State.edit` hands its diff to
  the lexer cache only when `hl.snap` is the edited text.
- **FX7 guessed windows:** a window is cut at every change above its lines, so it never holds an earlier text's
  states. The math window is keyed on the highlight generation and the lexer guesses.
- **FX3 goal poll:** one request in flight (`goalsBusy`); the 50 ms rest rule (`GoalsPace`); an answer for
  another key is dropped and the current key asked for when due; `pollGoals` sets `needFrame` only when it shows
  goals.
- **FE11 C store:** every write goes through `room`, bounded by `MAXOPS` and `MAXPOOL`. Pool offsets come only
  from `named` (kinds 3, 9, 14). The replay's kind-13 lookahead is bounded. Tiles are capped at `NTILES`, and the
  glyph face index is guarded.
- **FE17 idle:** the shell draws while `smooth.active` and stops when the last ease is over.
- **The 361 s CPU in FX7's first gate** was not load: it is QA10-FX1101, the paste-pause bug, found and fixed
  by FX11 and recorded in BUGS.

### Not confirmed

- **Timings and parity figures:** every timing and parity figure (M6, M7, far jumps, keystroke medians, the
  open, the catch-up's time, the feel runner's rows). No GUI or timing run was allowed here.
- **"Fails on the parent":** the "each check fails on the parent" statements and the planted faults of FX2,
  FX7, FE12, FE13, FE18 were not re-run.
- **FE10:** "0 of 3,711,360 inputs differ" (the old code is gone); the pty comparison.
- **GUI suites:** goldens, smoke flows and VS Code observations (FE9, FE13b, FE17).

## Not covered

- **FE9b:** the embeds in `PxFrame.screen`.
- **FE11:** the sub-point golden and the Lean-side `SubPoint` tests in detail.
- **FE13b:** the paint decoder (`Ideil/UI/Paint/Decode.lean`).
- **FE9:** the scripted-grid resizing in `IdeilGui/Raylib.lean` (`setGrid`); `Points.cells`' derived cells beyond
  a read.
- **FE18:** the key reference and scratchpad painters beyond a read; the frame trace (`IdeilGui/FrameTrace.lean`)
  and `scripts/trace-stats.py`.
- **Parity tooling:** the parity and feel tooling (`scripts/parity.sh`, `tests/parity/`).
- **FX2 recovery chain:** the recovery-copy chain, which TR15 has reworked since.
- **FX3:** the engine guard's line count.
- **FX2, FX7 timing:** the timing checks of `LeanTests/LargeFileKeys.lean` and `FarJump.lean` (read, not timed).

## Third parties

Nothing to report.
