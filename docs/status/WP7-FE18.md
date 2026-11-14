# WP7-FE18 status: the OUTLINE section, the key reference and the scratchpad scroll by points

Branch `wt-fe18` (worktree `/Users/eric/Github/IDEIL-wt-fe18`), cut from main `b6ed1fc7` (FE17, FE13b merged).
Model: Opus. Spec: the task brief (no block in `docs/PLAN-7.md`); decisions 48, 78, 83. Decision file:
`docs/decisions/WP7-FE18-outline-help-scratch.md`. Tests: `LeanTests/OutlineHelpScratch.lean`
(`IDEIL_FE18_ONLY=1 ideil-gui-test`). Feel figures: `docs/qa/round8/fe18-points/README.md`.

## Plan

1. Read the code of the three surfaces and the shared point-scroll helpers (`RowScroll`, `Wheel`, `RunSmooth`).
2. The OUTLINE section by points (state, wheel, painter, hit map, slider, trace, smooth).
3. The key reference by points (the page's geometry in its view model, wheel, keys, painter, slider).
4. The scratchpad by points (state, wheel, the window drawn moved over its tile, hit map).
5. Click tests at every part-row offset with planted faults; distance, Option, trackpad, smooth, terminal.
6. Feel runner M2 rows for the three and for the hover; the infoview's row checked; `parity.sh --only feel
   --gate`.
7. Goldens, light gate, main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | `255add34` | worktree, status file |
| 2-4 | `2319ab97` | the three surfaces by points |
| 5 | `8a87706a` | `LeanTests/OutlineHelpScratch.lean`, the `IDEIL_FE18_ONLY` selector, the lakefile row |
| 6 | `4033c4ce`, `35c07ed8`, `ad3e7783` | feel scenarios `pane-outline`, `pane-keyref`, `pane-scratch`, `pane-hover` (+ swipes at 120 / 60 Hz), decision file, BUGS QA10-FE1801 |
| 6 | `da3e04b9` | the hover rows found the hover never scrolled in the app (QA10-FE1802): `IdeilGui.pxSame` keeps the range |
| 6 | `e45e526b` | figures |

## Evidence

- `IDEIL_FE18_ONLY=1 ideil-gui-test`: see the gate section.
- Planted faults (each built and run through the selector, then restored; `/tmp/fe18/plant.py`), every one caught:
  the outline's press without `Mouse.nextRow` (1 check fails: the press at every offset); the outline's hit map
  mapping by the rows at rest (1); the outline's wheel by rows (7); the outline's slider without the part of a row
  (1); the scratchpad's hit map without the next row (1); the scratchpad's rows from the rest window (1); the key
  reference's hovered row without the offset (1); the key reference's wheel by rows (7); the scratchpad's input
  line not kept in place (1).
- The hover through the shell: `points hover: a notch over the hover through the GUI shell's loop step scrolls it 50
  points` failed before the fix (`some 0`) and passes after.
- Feel runner (hidden instances, GLFW-path injection, timing lock, load 8.3 → 2.9; hover rows after the fix,
  load 12.3 → 7.2): the outline, the key reference, the scratchpad and the hover each move 50 points a notch
  (200 for 4), the swipe 225.88 points at 120 and at 60 Hz (0 % off; the scratchpad 226 whole points), one way;
  the infoview's existing row re-run: 12,000 points for 240 notches.

- `scripts/parity.sh --only feel --gate` (before the merge, load 5.3 → 5.4): PASS (8 failing rows checked, 25
  reported); M1 text x 0 pt, M2 notch / burst 50 pt, precise 12.5 pt, posted, monotone, trace 0 % off.
- Goldens (`gui-regress.sh --no-idle --flow golden`, hidden, twice): all twelve PASS, eleven at 0 px; `pane_math`
  4 px (tile 256,128 pt, inside the tolerance) in both runs, and the same 4 px with main's own binary (6588a273)
  in this worktree's golden script, so not from this branch.

## Gate (before the merge)

- `LEAN_NUM_THREADS=8 lake build --wfail` and `ideil-test ideil-gui-test ideil-engine-test ideil-fuzz ideil-product
  ideil-gui-product ideil-gui`: built.
- `IDEIL_FE18_ONLY=1 ideil-gui-test`: 918 passed, 0 failed (OutlineHelpScratch 33 checks with Wheel, PaneScroll,
  SmoothScroll, FrameTrace, R6B5aHit digests, R6B5bVM, M1Dialogs, M2Mouse, B6Scratch, Books, O1Outline, T1Coverage,
  PxEmbed, V5Polish, V7Polish, F1Round4, W2Session, U3Menus, WebJumpTrust, HotExit).
- `ideil-test`: 1078 passed, 0 failed.
- pty (`tests/pty/run_par.py -k`): test_b6 (the scratchpad), 04_help_overlay, 44_outline, 94_tui_menus OK;
  95_outline_external errored once beside the others (3 jobs) and passed alone.
- Static: style-check, brand-check, purity-check (after the ledger row and `purity-doc.py chapter`), layer-check,
  local_headers: PASS.

## Gate on the merged head (main `6588a273` merged, `a1548206`; digest commit `f0fbd5df`)

- Merge clean (no conflicts). `proofs/.lake` APFS-cloned from the main checkout (it was missing; LeAnTeX at the
  pinned `370b7f8` in all three).
- `LEAN_NUM_THREADS=8 lake build --wfail` and `ideil-test ideil-gui-test ideil-engine-test ideil-fuzz ideil-product
  ideil-gui-product ideil-gui`: built.
- `IDEIL_FE18_ONLY=1 ideil-gui-test`: first 917 passed, 1 failed: `R6B5a hit and frame digest unchanged:
  key-reference` (digest `2ec4098b…`, file `ecb5c686…`). Cause: main's Go to Symbol in Workspace (FE16) added a key
  reference row after the digests were written; main's own key reference painter, put in this tree, gives the same
  `2ec4098b…` (so main itself fails that row). Re-baselined that one row in its own commit (`f0fbd5df`), the 32
  others unchanged; then 918 passed, 0 failed.
- `ideil-test`: 1078 passed, 0 failed. pty -k test_b6, 04_help, 44_outline, 95_outline: OK.
- Goldens (hidden): PASS, eleven at 0 px, `pane_math` 4 px as on main.
- Static: style, brand, purity, layer, local headers PASS; `proofs-check.sh` PASS (118 theorems, 0 faults).

## State

Done; handed back for landing.

## Docs to write

- Guide (the window / scrolling chapter, `manual/Manual/Guide/Window.lean` or wherever the wheel is described):
  with the app's pixel chrome the OUTLINE section, the key reference (Help > Key Reference) and the scratchpad
  scroll by points with the wheel and the trackpad, as the other lists (a notch 50 points, Option five times, the
  trackpad 1.25 points a point); their keys still move by rows (the key reference's arrows and pages, the
  scratchpad's Page Up / Page Down); the OUTLINE section shows a slider while the pointer is over it; with
  View: Toggle Smooth Scrolling on, a notch over them eases as elsewhere. The terminal UI is unchanged.
- Guide: a hover now scrolls with the wheel and the trackpad in the app (it did not before: QA10-FE1802).
- Architecture, "Pixel Scrolling in the Panes and Lists" (`manual/Manual/Architecture/UiChrome.lean`, tag
  `arch-ui-pane-scroll`): add the three surfaces. The OUTLINE section: `outlineScroll?` rows of 22 points and
  `State.outlineSub` (shown by `Chrome.outlineSub` / `PxSide.outlineSub`, only while the wheel's position is set),
  moved by `RowScroll.move`; `PxSide.sidebarOps` draws the symbol rows moved up, the row after them
  (`PxSide.outlineAfter?`) in part, clipped to `PxSide.outlineBody`; the hit map marks the row after with
  `Mouse.nextRow` (`PxSide.outlineRowAt?`, `PxSide.nextRow?`); a slider `PxSide.outlineThumb?` drawn by the side
  bar while hovered. The key reference: `helpScroll` rows of 22 points and `State.helpSub`, its end
  `VM.Help.pxMax` (geometry `VM.Help.pxBox`, `pxView`, `pxRowH`, `pxHeadH`, `pxWidth`, `pxPad`; `HelpVM.sub`);
  `PxHelp.offsets` and `PxHelp.rowAt?` (the hovered row); the slider at the exact share. The scratchpad:
  `ScratchState.scrollSub` (hundredths of a point up from `scroll`, `subShown`, `scrollByHund`); while scrolled by
  part of a row the cells are drawn one row taller (`scratchSub`, `View.renderCells`: the window one row longer over
  the body and the input line's row, the input line in the row under the panel) and `PxPanel.scratchOps` draws the
  window moved and the input line in place by `ChromeOp.tile` runs over the panel tile at rest;
  `PxPanel.scratchNextRow` feeds `VM.Hit.Map.nextRow`, `ScratchState.rowAt` takes `next`.
- Architecture, the GUI shell's point pass (`IdeilGui.Loop.pxEvents` / `pxSame`, in the GUI chapter): the shell
  keeps the pass's state when the hover's scroll range changed, not only when something drawn changed.
- Architecture, smooth scrolling (FE17's section): `RunSmooth.easedSurface` now includes the OUTLINE section, the
  key reference and the scratchpad (`scrollMark` for each).
- Architecture, the frame trace (`IdeilGui.FrameTrace`): `lp` covers the OUTLINE section, the key reference and the
  scratchpad (the scratchpad's counted down from its oldest row).
- The table of every scrolling surface (FE17's decision §4, and wherever the manual carries it): the OUTLINE section,
  the key reference and the scratchpad are now "points"; only the terminal, the menus, an image tab (zoom) and the
  theme designer's lists stay as they were.
- `docs/qa/round8/feel-baseline/run.sh`'s scenario list in any chapter or QA document that lists the feel runner's
  scenarios: `pane-outline`, `pane-keyref`, `pane-scratch`, `pane-hover` (each with `-trackpad`, `-trackpad-60`).
- FEATURES rows (each with its test in `LeanTests/OutlineHelpScratch.lean`): the OUTLINE section scrolls by points
  ("points outline: a notch is 50 points, by part of a row; the caret and the tree stay", "points outline: a press
  jumps to the drawn row's symbol at every offset"); the OUTLINE section's slider ("points outline: the slider is
  drawn and its thumb follows the part of a row"); the key reference scrolls by points ("points help: a notch is 50
  points, by part of a row; the reference stays open", "points help: at the end the last row ends at the bottom of
  the list's view"); the scratchpad scrolls by points ("points scratch: a notch up is 50 points, by part of a row",
  "points scratch: a press runs the drawn row's command again at every offset, the input line focuses"); smooth
  scrolling over the three ("smooth outline/help/scratch: a notch eases to 50 points"); the hover scrolls in the app
  ("points hover: a notch over the hover through the GUI shell's loop step scrolls it 50 points").
- API pages: new public declarations `State.outlineSub`, `State.helpSub` (fields), `Chrome.outlineSub`,
  `PxSide.outlineSub`, `PxSide.outlineAfter?`, `PxSide.outlineBody`, `PxSide.outlineRowAt?`,
  `PxSide.outlineThumb?`, `VM.Help.pxRowH`, `pxHeadH`, `pxWidth`, `pxPad`, `pxBox`, `pxView`, `pxMax`,
  `HelpVM.sub`, `PxHelp.offsets`, `PxHelp.rowAt?`, `ScratchState.scrollSub`, `ScratchState.subShown`,
  `ScratchState.scrollByHund`, `scratchSub` (in `Ideil.UI`, View), `PxPanel.scratchView?`, `PxPanel.scratchOps`,
  `PxPanel.scratchNextRow`; changed signature `ScratchState.rowAt` (`next`); module `LeanTests.OutlineHelpScratch`.
- Screenshots: none changed (the rest frames are unchanged; the goldens are at 0 px).
