# RV-FE2 verdicts (verifier)

Reviewed code: main `62907642` (read with `git show 62907642:<path>`; the files named below are unchanged
between `62907642` and the main checkout's head). Runs: the built copy `/Users/eric/Github/IDEIL-wt-qa` at
`1e100b1b` (an ancestor of `62907642`). Of the files these findings rest on, none differ between the two
heads: PanelRows, PxPanel, PxPanelList, Panel, RunPanel, RunSearch, RunLexAhead, LexAhead, Highlight,
State/Doc, RunSmooth, App/Loop, RunNav, RunChrome. `IdeilGui/Loop.lean` differs only in the math renderer's
removal, not in `readInput` or the step order. Runner: `/tmp/rev-rv-fe2-verify/run.sh`. It sources
`scripts/crashpad-off.sh` and `scripts/home-isolate.sh` from that copy and checks that `lean` is the pinned
v4.35.0 toolchain's own binary. It sets `LEAN_PATH` by hand, so neither lake nor elan is called, interprets
one scratch file with `lean --run`, and then removes its scratch home. Nothing was built or downloaded. No
checkout was changed. Every process started has ended.

Verdicts: A1 CONFIRMED (P2), B1 CONFIRMED (P3), B2 CONFIRMED (P3). All three were confirmed by running.

## A1: CONFIRMED, P2, fix small (worse than reported)

- **Read.** The code at `62907642` does what the finding says:
  - `PanelRows.lean:111` (`windowStart`) and `:125` (`problemStart`) clamp the stored first row.
  - `:132` (`viewSub`) returns the stored offset unchecked.
  - Nothing brings `PanelState.listView` back within a changed list:
    - `listWheel` is cleared only by `PanelState.select` (`Panel.lean:222`).
    - `setReferences` and `setList` (`Panel.lean:154-168`) leave `listWheel` and `listView` alone.
    - `startSearch` (`RunSearch.lean:79`) resets only `searchSel` and `searchScroll`.
    - `s.problems` is derived from the diagnostics (`State/Problems.lean:42`).
- **Ran `/tmp/rev-rv-fe2-verify/A1.lean`: the drawing.**
  - Problems scene (PaneScroll's 80 problems): one notch through `pxEvents` and `update` gives view (2, 6).
  - The diagnostics then shrink to 3. The view stays (2, 6): start 0, sub 6. `problemOps` draws the text
    "problem 0" at y 601 under a clip at 604. It is unchanged two frames later.
  - Search (70 display rows) scrolled by two notches gives (4, 12). A new search with one hit
    (`startSearch`, then `searchDone` through `update`) gives start 0, sub 12; the file row's text is at
    y 595 under the clip at 604.
  - A new search with 111 hits keeps the pixel list at row 4 + 12 pt, although `startSearch` reset the cell
    scroll to 0.
- **Ran `/tmp/rev-rv-fe2-verify/A1b.lean`: presses, where it is worse than reported.** The report says
  presses stay consistent with the drawing. On Problems they do not.
  - After the notch and the shrink, `probScroll` stays 2 while the drawn window starts at 0.
  - `PxPanel.cellAt?` (`PxPanel.lean:365`) maps drawn row i to cell row `start + i - sc`, which truncates
    to 0. The reducer (`RunPanel.lean:566`) then takes item `sc + 0`.
  - Result: presses on the drawn problems 0 and 1 both select problem 2 and jump to its line (line 14
    instead of 0 or 7).
  - Baseline without the wheel: presses on rows 0, 1 and 2 select problems 0, 1 and 2.
  - Search presses stay consistent: `twistieEvents` moves the cell scroll to the pressed item first.
- **Records.** No decision or BUGS row makes this intended. FE13's record clamps only the infoview.
- **Fix.** When the list under a stored wheel view changes, bring it back in one place:
  - normalise (row, sub) against the current list, the way the wheel does (`RowScroll.move` with `d = 0`
    and the body's `maxOf`);
  - set the tab's cell scroll (`probScroll`, `searchScroll`, ...) to the normalised first row;
  - or clear `listWheel` and `listView` when a tab's list is replaced (`startSearch`, `setReferences`,
    `setList`), and clamp when Problems shrinks.

  Making `viewSub` alone return 0 would leave the press defect.
- **Test.** Wheel a notch over 80 problems, then shrink to 3. The first row must be drawn whole at the
  body's top, and a press on each drawn row must select that row's problem and jump to it. A scrolled
  Search list followed by a new search must draw its first row whole at the top.

## B1: CONFIRMED, P3, fix medium

- **Read.**
  - `RunLexAhead.lean:65` matches an answer by path and generation, and `:54` adopts it on an equal
    generation.
  - `HighlightCache.adopt` (`Highlight.lean:275`) takes the answer's `lex`, `valid` and `dirtyEnd` without
    checking which text they describe.
  - Every tab counts generations from 0: `EditorDoc.hl := {}` (`State/Doc.lean:141`), and the shell's open
    (`App/Commands.lean:127`) makes a fresh `EditorDoc`.
  - `drainJobs` (`App/Loop.lean:163`) delivers a finished task's answer whatever tabs are open.
  - `untitledName` (`RunDisk.lean:78`) reuses untitled-1.
- **Ran `/tmp/rev-rv-fe2-verify/B1.lean`.** A 3,000-line file at one path, with the default far settings:
  - Tab A is opened as `.openFile` does. `/-` is inserted at its top, C-End goes through `update`, then the
    frame and `RunLexAhead.kick`: a job at generation 2.
  - Ctrl-W opens the dialog, and Ctrl-W as a key (the dialog's Discard) closes the tab.
  - The same path is opened again, `xx` is inserted, and C-End gives its own job at generation 2.
  - A's answer arrives through `update (.app (.lexAhead ...))`, and tab B adopts it:
    - `hl.valid` 3000 of 3000 and `wants` false;
    - the first wrong start state is at line 1;
    - all 27 visible lines' spans differ from a scan from nothing.
  - B's own answer is then dropped (`lexAhead?` none). B is still wrong after a scroll to line 1500, and
    no new job is asked for.
  - With the math preview on, B shows formulas on lines 1505, 1515 and 1525 (strings in B's code); a fresh
    scan finds none.
- **Outline variants (read).** `RunChrome.lean:92` and `RunNav.lean:157` pair answers by (path, `editGen`)
  in the same way.
- **Severity P3.** Rarely reached:
  - a second tab of the same path (closed and reopened, or untitled-1 reused) must ask for its catch-up at
    exactly the same generation while the first task still runs;
  - FX7's status measures that task at about 1.2 s for 500,001 lines, and 3 to 4 s under load;
  - so only very large files reach it, with a quick close, reopen, equal edit count and far jump.

  When reached, the effect is serious: wrong colours and formulas, marked exact, until an edit at or above
  the first wrong line.
- **Fix.** Give each catch-up and outline job an identity that is never reused, and match answers on it
  instead of (path, generation). For example, a State-wide counter kept in `lexAhead?`, `symbolsSynJob` and
  `outlineMerge?` and carried by the job and its answer.
- **Test.** A reducer check with two documents of one path: tab A asks at generation g and is closed; tab B
  of the same path asks at generation g. When A's answer is delivered, B's caches must be unchanged (`wants`
  still true). B's own answer must then be adopted. The same shape is needed for `leanOutline` and
  `outlineMerge`.

## B2: CONFIRMED, P3, fix small

- **Read.**
  - The GUI step (`IdeilGui/Loop.lean:735-741`) maps presses in `readInput` with `VM.Hit.Map.of sh.st`
    (`:368`), the state drawn last. `tickOnce` then runs `applyEvents` with `#[Event.tick now] ++ evs`
    (`App/Loop.lean:50`).
  - With the setting on, `smoothStep`'s `.tick` advances the eases (`RunSmooth.lean:229-233`;
    `advanceEases`, `:137`) before the press. The press goes to `core` unchanged (`:234-237`).
  - The editor then reads the row from the point against the moved layout (`State/Layout.lean:452`,
    `textRowOf`). The completion list uses `c.scroll + (m.row - r.y) + m.nextRow` (`RunNav.lean:512`).
  - The module docstring (`RunSmooth.lean:27`, "A press during an ease hits what is drawn") states the
    opposite contract.
  - No BUGS row covers it, and FE17's status records nothing about presses during an ease.
- **Ran `/tmp/rev-rv-fe2-verify/B2.lean` and `B2sweep.lean`** on SmoothScroll's scene: a notch at 1000 ms,
  the frame drawn at tDraw, and a press mapped with that frame's hit map, applied after the next tick.

  | Surface and case | Presses off by a row |
  |---|---|
  | Editor, setting on, frame at 8 ms, next tick at 17 ms | 27 of 54 heights |
  | Editor, setting on, frame at 8 ms, next tick at 25 ms (60 Hz) | 48 of 54 heights |
  | Editor, a whole ease at 120 Hz | 42 of 288, most in the first 50 ms |
  | Editor, a whole ease at 60 Hz | 34 of 144, most in the first 50 ms |
  | Editor, setting off | 0 of 54 |
  | Completion list, the tick crosses a row (8 pt to 24 pt) | 54 of 54: w01 drawn, w02 inserted |
  | Completion list, the tick stays within a row | 0 |

  In the editor the caret lands one line below the line drawn under the point. The same press applied to
  the drawn state lands on the drawn line every time.
- **Severity P3.**
  - The setting is off by default (owner decision 83).
  - Only presses within the 125 ms ease are affected, mostly in its first 50 ms.
  - The caret or the inserted item is one row off, which the user sees and can undo.
- **Fix.** Apply a batch's pointer events to the state that was drawn. Keep the tick first for the clock,
  but advance the eases after the batch's mouse events (or handle a press before `advanceEases`).
- **Test.** Replay the shell's order: a notch, a frame (tick and `prepareFrame`), then a press mapped with
  that frame's hit map, applied as `[tick next] ++ [press]`. At every height of a row, at 120 Hz and at
  60 Hz, the caret must land on the drawn line, and the completion list must insert the drawn item.

Third parties: nothing to report.
