# RV-FE2, reviewer A: Feel 2 (split views and sessions in points, sub-point drawing, pixel and smooth scrolling, the large-file edit path, far jumps, the goal poll)

Lens: behaviour and safety. Reviewed: the code of FE8, FE9, FE9b, FE10, FE11, FE12, FE13, FE13b, FE17, FE18,
FX2, FX3 and FX7 as it stands at main `62907642`. I changed nothing in any checkout. To run things I used the
built copy `/Users/eric/Github/IDEIL-wt-qa` at `1e100b1b`. That head is behind `62907642`, but the files this
track depends on are the same at both heads; the only differences are one line of `prepareInfoLay` in
`Ideil/UI/State/Frame.lean` and one test scene in `LeanTests/PixelHitPath.lean`, and neither affects the
results below. I used a scratch home from `scripts/home-isolate.sh`, sourced under bash. Scratch files are in
`/tmp/rev-rv-fe2-*`. Lean scratch files ran on the pinned toolchain called by full path, with `LEAN_PATH` set by
hand (no `lake`, no elan proxy). Nothing was downloaded, and every process I started has ended.

## Verdict: sound with changes

There is no data loss, crash, hang or crossed security boundary in this track. The edit path holds up:
- the version log, the per-line caches, the guessed windows and the catch-up task with its rebase all held
  under the fuzz target and under the sequences the fuzz generator does not produce, which I ran myself;
- nothing can show a line that is not the buffer's line;
- no edit can be lost or duplicated.

The split-view port matches Code-OSS in every case I compared. The one defect a user will meet is
**A1**: the panel's lists keep their sub-row offset when the list shrinks, so the first row is drawn cut off.
A2 to A7 are minor.

## Findings (most serious first)

### A1 (P2, FE13/FE13b): the panel lists keep the wheel's sub-row offset when the list shrinks, and draw the first row cut off

- **Where:** `Ideil/UI/PanelRows.lean:132` (`viewSub`), with `:111` (`windowStart`) and `:125`
  (`problemStart`). Drawn through `PxPanel.listRows` and `PxPanelList.ops`.
- **What:** `windowStart` and `problemStart` clamp the first row of the stored view (`PanelState.listView`) to
  the last window. `viewSub` returns the stored offset unchecked. When the list shrinks under a scrolled view
  (problems fixed, a new search, references re-answered), the clamped first row is still drawn moved up by the
  old offset.
- **Scenario (ran, `/tmp/rev-rv-fe2-lean/PanelShrink.lean`):**
  - Problems tab with 80 problems; the wheel moves it 5 rows and 7 points. Then the diagnostics shrink to 3.
  - The view stays `(5, 7)`, the start is clamped to 0, and the first row is drawn at y 597 against a body top
    of 604: cut by 7 points.
  - Search tab scrolled by 5 rows and 15 points, then 2 hits: the first row is cut by 15 of its 22 points.
- **Consequence:**
  - The first problem or hit is partly hidden under the panel header.
  - The bottom of the list shows up to a row of empty space.
  - With everything fitting there is no slider, so nothing explains the cut.
  - It lasts until the next wheel event.
  - Presses stay consistent with the drawing, since the hit test uses the same values.
  - The other surfaces guard this case: `Library.lean:234`, `Welcome.lean:167`, `Chrome.outlineSub`,
    `BuildPanel.subShown`, `Scratch`, and `Infoview.clampRows`. The panel lists are the outlier.
- **Direction:** clamp the stored `(row, sub)` to `RowScroll.maxOf` when the list changes, as
  `Infoview.clampRows` does. Or make `viewSub` return 0 unless the clamped start equals the stored row, as
  `Library` and `Welcome` do. Add a test that shrinks the list while it is scrolled by part of a row.

### A2 (P3, FE17): an eased wheel run keeps posting at the notch's point after its surface closed, and scrolls whatever is under it

- **Where:** `Ideil/UI/RunSmooth.lean:160` (`advanceEases` posts `easedEvent r.m d` through `core`), and
  `:128` (`finishEases`).
- **What:** the remaining frames of a run go through the reducer's routing, which picks the surface by
  position. A completion list, quick pick, hover or Explorer that closes mid-ease hands its next frame to the
  surface now under the point.
- **Scenario (ran, `/tmp/rev-rv-fe2-lean/EaseClosed5.lean`):**
  - Smooth scrolling on, completion list open over a 300-line editor.
  - One wheel notch over the list, one frame, then Escape.
  - The next frame scrolls the editor by 10 points. With the setting off, the editor stays at 0.
  - The run ends after that one frame, because the list's `scrollMark` is empty before and after.
- **Consequence:** the text jumps by a few points that the user did not ask for. This needs the
  non-default setting and a close within 125 ms.
- **Direction:** post a run's frame only while the surface the reducer routes the point to is still `r.sf`.
  Or end the runs whose surface is gone (an empty `scrollMark`) before posting.

### A3 (P3, FE17): a press that switches the tab or group mid-ease leaves the old tab at an intermediate scroll position

- **Where:** `Ideil/UI/RunSmooth.lean:143`.
- **What:** `keyEase` handles a key at the ease's target, so a key that switches tabs leaves the old tab at the
  target. A press goes to `core` at the drawn position, and the next tick drops the ease where it is.
- **Scenario (ran, `/tmp/rev-rv-fe2-lean/EaseTabSwitch.lean`):** Page Down eases from 0 to 18 points.
  At 40 ms, while 12 points are drawn, a press on the other tab. The first tab stays at 12 points.
- **Consequence:** the old tab shows a position nobody chose. VS Code finishes each editor's animation on its
  own scrollable.
- **Direction:** when the ease's tab is no longer the focused one, put that tab at the ease's target,
  as `keyEase` does.

### A4 (P3, FE12): a zoom out leaves the editor's `scrollSub` at or above the new row height

- **Where:** `Ideil/UI/State/Layout.lean:527` (`clampScroll`, from `resize`), which does not renormalise the
  offset. The contract that breaks is the docstring of `EditorDoc.scrollSub` (`Ideil/UI/State/Doc.lean:127`):
  "less than the cell height".
- **Scenario (ran, `/tmp/rev-rv-fe2-lean/ZoomSub.lean`):**
  - At 18 point rows, scrolled to line 10 plus 17 points.
  - The cell becomes 15 points, the shell's zoom path, then `.resize`.
  - Result: `scrollSub` 1700 with `rowHund` 1500; the editor tile has `dy` 1700 and two rows after it.
- **Consequence:**
  - Line 10, which the reducer takes as the first line shown, is entirely above the text area.
  - Rules that read `scrollLine` as the first visible line are one line off: find's visible matches, the
    session's saved scroll, the reveal of the caret's line.
  - Hits stay consistent. It lasts until the next scroll or key.
- **Direction:** on a change of the cell height, keep the line and clamp the offset below the new height.
  Or re-split the position in points at the new height. I did not check the infoview's and the build
  output's offsets under a zoom.

### A5 (P3, FE11): sub-point coordinates outside the signed 32-bit range wrap back onto the screen

- **Where:** `IdeilGui/Backend.lean:335` (`subWord`: `v % 2^32`), and `Ideil/Term/Screen.lean:273` and `:311`
  (`outside` and `translateSub` drop only ops left of or above the window).
- **Scenario (ran, `/tmp/rev-rv-fe2-lean/BigKern2.lean`):**
  - LeAnTeX accepts unbounded dimensions. `a\kern 2957967em b` places `b` at x = 4,294,968,852 hundredths of a
    point.
  - `subWord` hands C the value 1,556, so `b` is drawn 15.6 points right of the formula's origin, on screen,
    instead of 43 million points away.
  - `\raisebox{-2957967em}{b}` likewise lands 7.9 points below the baseline.
- **Consequence:** text from an untrusted file draws glyphs and rules at positions its source does not say,
  inside the editor's clip. This is bounded, because moderate offsets already let a formula ink outside its
  row. That part belongs to TX4, not this package.
- **Direction:** saturate in `subWord`, or drop sub-point ops whose bounds start beyond the window's right or
  bottom edge. TX4 or LeAnTeX could also bound dimensions, as TeX's `\maxdimen` does.

### A6 (P3, FX2): `refreshInvisible` compares whole texts every frame for a tab whose buffer changed outside an edit until that tab is shown

- **Where:** `Ideil/UI/State/Frame.lean:175` (`known := sameLines d.hl.snap d.buf.lines`, for every text tab
  every frame), and `Ideil/Core/Invisible.lean:195-197` (`update` keeps its old `snap` when no line changed).
- **What:** an inactive tab reloaded from disk gets a new line array whose strings are new objects. Its
  highlight cache is brought up to the new text only when the tab is shown. Until then every frame compares
  the two texts from the first line to the first difference: all of the text for a same-content reload, or the
  prefix for a change near the end.
- **Evidence (ran, interpreted, `/tmp/rev-rv-fe2-lean/SameLines.lean`):** with 200,000 lines,
  `refreshInvisible` takes 54 ms on the first frame and 54 ms on the second. The compiled cost is far smaller;
  I did not measure it.
- **How this compares with the code before FX2:**
  - For a reload that changed the text, the scan replaced its `snap` on the first frame, so later frames were
    pointer comparisons. After FX2, every frame pays the `known` comparison.
  - For a same-content reload, the old `update` already compared everything on every frame (it keeps its
    `snap` on "no change").
- **Consequence:** keystroke frames slow down by a pass over each large reloaded background tab, for example
  after a `git checkout` touches big files.
- **Direction:** make `known` a pointer test (`samePtr`), and let `Invisible.update` adopt `lines` as its
  `snap` also when nothing changed.

### A7 (P3, FX7/FX2): Save As of an untitled tab (or a path change) while its catch-up runs blocks the next catch-up for 30 s

- **Where:** `Ideil/UI/RunDisk.lean:127` resets `hl` but keeps `lexAhead?`. The answer is matched by path in
  `RunLexAhead.lean:65` and dropped; `kickDoc` (`:32`) then refuses for `lostMs`, 30 s.
- **Scenario (read):** a far jump in a large untitled buffer, then Save As within the catch-up's second. For
  30 s the reset cache has no exact states far down: the frames there show guessed colours and the math
  window only. The same holds for `symbolsSynJob`, for 5 s.
- **Consequence:** colours there are a guess, almost always right, for up to 30 s. It is rare.
- **Direction:** clear `lexAhead?`, `symbolsSynJob` and `outlineMerge?` wherever the tab's path changes or
  its cache is reset.

## Status-file claims

**Confirmed by running** (in `IDEIL-wt-qa` at `1e100b1b`):
- **Stub suites:**
  - `IDEIL_FE17_ONLY=1 ideil-gui-test`: 562 passed, 0 failed. This covers the wheel, the point layout, the
    editor's and the panes' pixel scrolling, the Library, the frame pace, smooth scrolling, the hit and frame
    digests, sessions, and `PxEmbed`.
  - `IDEIL_FE18_ONLY=1 ideil-gui-test`: 921 passed, 0 failed.
- **Fuzz target `edit-caches`:**
  - 2,000 inputs at seed 11 pass.
  - `--long 90`: 148 rounds and 296,000 inputs at scale 4 pass.
- **Unit modules, through a scratch main:**
  - `SplitViewTests`: 28 passed. FE8's "31" became 28 when FE10 removed `layoutFit` and its checks.
  - `CellLayoutTests`: 8. `SessionPoints`: 12. `GoalTiming`: 15. `SubPoint`: 78.
  - None failed.
- **Catch-up sequences the fuzz generator does not reach:**
  - Two editor groups whose answers are delivered out of order after an edit.
  - An undo and the catch-up's answer in the same tick, before any frame.
  - In both, the lexer states and the visible spans equal a scan from nothing. Files:
    `/tmp/rev-rv-fe2-lean/SplitCatchup.lean`, `/tmp/rev-rv-fe2-lean/UndoDeliver.lean`.

**Confirmed by reading:**
- **FE8:** `resizeCore` and `resizeSnap` match Code-OSS `resize`. This includes the view maximum in the
  drag's bounds, the bounds recomputed after a snap, and `distributeEmptySpace`'s order. `layout` matches in
  both modes, and so do `dragStart` and `ViewItem.setVisible`.
- **FE9:** `laidOut` returns `layout`'s answer when it short-cuts.
- **TR13's edge (all-zero proportions):** no user can reach it.
  - `Points.proportionsOf` maps `ratio 0 0` to (1, 1) and gives `right` at least 1 on each side.
  - `Cells.cellGroups` uses `max 1` on both sides.
  - The session reader drops a `splitRatio` with a zero part.
  - `syncPanePts` and `sashDragTo` always save a positive right size.
- **FE10:** session sizes are clamped to [20, 4000]. A negative or `nan` value is ignored. A huge
  `splitRatio` is safe (it pins the left group at its minimum). A file of another `version` is ignored.
- **FX2:**
  - The `dirtyAfter` short cut equals `saved != b.lines`.
  - The diff is used for the lexer cache only when the cache describes the old buffer.
  - Recovery-copy writes are ordered, and removals and Restore wait for them.
- **FX7:** a window is cut at every change at or above its lines, so it never holds a state of an earlier
  text, and adoption keeps the cache's `snap`, so an undo before the next frame is still caught.
- **FX3:** one goals request is in flight at a time. An answer for a key that moved is dropped. The 50 ms rest
  rule is pure and sound.
- **FE17:** every ease ends by `t0 + 125` ms, and the shell stops drawing once no ease runs.

**Not confirmed:**
- The timing figures: M6, M7, the far-jump frames, key latency, the open, the catch-up's duration.
- The goldens, live resize, and on-screen device-pixel placement.
- FE11's font-file glyph faces on screen.
- The pty suite for FE10.

## Not covered

- FE9b's embed path: `PxFrame.screen`, `rebase`, `cutTile`.
- FE13b's change to `Ideil/UI/Paint/Decode.lean`.
- The frame trace (`IdeilGui/FrameTrace.lean`), `scripts/trace-stats.py`, and the parity and feel scripts
  (beyond checking that the feel runner uses hidden instances).
- FE18's key-reference and scratchpad hit paths beyond the stub suite.
- The C backend on screen.
- FX3's engine side (a slow, restarting or dead worker), beyond reading `startGoals`.
- Whether the infoview's and the build output's sub-row offsets break under a zoom, as the editor's does (A4).
