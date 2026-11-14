# WP7-FX-FE2b status: Feel 2 QA fixes, scroll bars and presses

Branch `wt-fx-fe2b` in `/Users/eric/Github/IDEIL-wt-fx-fe2b`, from main `5746ce81`. Model: Opus. Spec: the task
brief (no PLAN-7 block). Preconditions FE13, FE13b, FX16b, FX-FE2: merged (`/tmp/ideil-merged/`). Record:
`/tmp/ideil-qa/QA-FE2-result.json`, `/tmp/ideil-qa/PASS-QA-FE2.md`, `/tmp/ideil-qa/QA-FE2/` (with
`recheck/flows/`). Scratch and logs `/tmp/fx-fe2b-*`.

## Plan

1. QA10-QAFE2-02: scroll bar thumb drag and track press in points with pixel chrome (the inverse of how the
   thumb is drawn), for every scroll bar the app draws; the terminal UI keeps rows.
2. QA10-QAFE2-07: a press on a panel list row keeps the wheel's view when the row is drawn; the trace's `lp`
   after the view is dropped.
3. QA10-QAFE2-08: a press in the same batch as a wheel event resolves against what was drawn.
4. QA10-QAFE2-03: the quick pick press check with points from a target that does not move.
5. Light gate; main merged; Docs to write.

## Steps

- [x] 0. Worktree, symlinks, `.lake` clones; status file.
- [x] 1. `0b268d45`, `149b96a6`: QA10-QAFE2-02 reproduced in a stub check (`LeanTests/ScrollbarPoints.lean`:
      all ten drag and track checks failed on the unfixed code) and fixed: `PxScroll.position?`, `posAt`,
      `setPos`, `press`, `dragTo`, `State.scrollbarMousePt`, `State.sbGrabPt?`; each slider spans its pane's
      whole range (`State.treeDeepest`, `treeView`); the tree's track is its view. Editor, other group,
      Explorer, infoview, Problems, Search, Build output: 14 checks pass.
- [x] 2. `aa4cc612`: QA10-QAFE2-07 reproduced (Problems 5000 -> 4400, Search lp 2200) and fixed:
      `State.panelSelect`, `PanelState.setSel`; the trace's `lp` counts display rows (`PxScroll.listWindow`).
- [x] 3. `fc7b14b8`: QA10-QAFE2-08: `App.pointerFirst` in `applyEvents`; stub checks on five surfaces
      (planted fault: all five fail).
- [x] 4. `895b674d`: hidden flows `tests/gui/scrollbar_editor_mouse.txt`, `scrollbar_tree_mouse.txt`
      (gui-smoke `scrollbar_points`); `targets_mouse.txt` expects 23 and 146 (the drag and the track press
      in points over the whole range).
- [x] 5. `037292e8`: QA10-QAFE2-03 (not reproduced): `ScrollbarPoints.pickAfterNotch`, press points taken
      from the box (a target that does not move), one and two notches.
- [x] 6. `9aa5c8be`: the sliders drawn over the OUTLINE section, the key reference, the hover and the
      completion list dragged and pressed in points (`PxScroll.overlayEvents`, the shell's point pass);
      the selector `IDEIL_FXFE2B_ONLY=1` (`LeanTests/Gui.lean`).
- [x] 7. `a9190814`, `f2de3af9`: lines within 100 columns; a press on the theme designer's list kept its
      wheel view (`State.holdListView`; the list jumped to its follow rule before: reproduced, 4 of 4
      presses); the Library page already kept it (check added). Surfaces without a drawn scroll bar
      (checked in a stub probe): the quick pick and the pickers, the Library page, the theme designer's
      list. Decision file `docs/decisions/WP7-FX-FE2b-scrollbars-presses.md`; BUGS rows (block FX-FE2b).
- [x] 8. Light gate on the branch: `lake build --wfail` with ideil-test, ideil-gui-test, ideil-engine-test,
      ideil-fuzz, ideil-product, ideil-gui-product; `IDEIL_FXFE2B_ONLY=1` 460/0; `IDEIL_TH_ONLY=1
      IDEIL_TH_NO_TIMING=1` 229/0 (TH14, TH15 digests); `IDEIL_TEST_UNITS=W5ThemeMouse.run,ThCheck.runAll`
      59/0; pty scenarios 86, 78, 92, 62 and `test_f3r4.py` OK; style, brand, purity, layer,
      local_headers, walk-check, gui-flow-check PASS.
- [x] 9. `1be722e1`: main merged (conflicts in `LeanTests/Gui.lean` and `docs/qa/BUGS.md`, both sides
      kept). On the merged head: `lake build --wfail` and the six executables; `IDEIL_FXFE2B_ONLY=1`
      460/0; `IDEIL_TH_ONLY=1 IDEIL_TH_NO_TIMING=1` 229/0 (TH14, TH15 digests unchanged; the hit
      digests run in `R6B5aHit.run`, in the selector); `IDEIL_FXFE1B_ONLY=1` 1582/0 (`SmartCase` drives
      `applyEvents`); pty scenarios 86, 78, 92, 62 and `test_f3r4.py` OK; gui-smoke `scrollbar_points`
      and `targets` PASS (hidden); the seven static checks PASS. `W5ThemeMouse.run` fails 4 checks on
      the merged head, all presses on the designer's preview (main's failure, as FX-FE1b recorded; it
      passed 59/0 on this branch before the merge, with this package's change).

## For the report (not fixed; no VS Code record decides them)

- Page Down from the top moves the caret a page and the view one row (stub, 5,001 lines, 43 rows: caret
  line 43, first line 1; a second Page Down: caret 86, first line 44). The view only follows the caret's
  reveal; VS Code's record moved the view 69 px on the first press.
- A maximised panel keeps its height when the window grows: Maximize stores a row count (`toggleMaxPanel`:
  all but 5 rows of the window at the time), so a taller window adds the rows to the editor, not the
  panel. VS Code keeps a maximised panel maximised.
- The infoview's width changes by a few points across zoom levels: its width is kept in whole columns of
  the cell grid, so a zoom changes the points by the rounding (QA-FE2's sweeps).

## Notes

- The terminal UI keeps rows (cell events: `Scrollbar.topFor`, `Scrollbar.jump`).
- A wheel over the hover and a press on the hover's slider in one batch both go through the shell's point
  pass before the reducer, in their own order; `App.pointerFirst` orders only the reducer's events.

## Docs to write

- Guide, Scrolling / scroll bars: with the chrome on, every scroll bar (editor, other group, Explorer,
  infoview, Problems, Search, References, build output, Markdown preview, OUTLINE section, key reference,
  hover, completion list) follows the pointer exactly while its thumb is dragged; a press in the track
  centres the thumb on the press and holds it for a drag (VS Code's default). The terminal UI moves by
  rows.
- Guide, lists: a press on a row of a list scrolled by the wheel (Problems, Search, References, the theme
  designer's list, the Library page) selects it without moving the list; a key that selects a row out of
  view brings it into view.
- Architecture, Pixel chrome / scroll bars (`manual/Manual/Architecture/`): `PxScroll.position?` (a pane's
  position and deepest in hundredths of a point), `thumbY` and its inverse `posAt`, `setPos`, `press`,
  `dragTo`, the overlay sliders (`Overlay`, `overlaySliders`, `setOverlay`, `overlayEvents`) and
  `State.scrollbarMousePt`, `State.sbGrabPt?`, `State.overlayDrag?`; the cell rules stay for cell events.
- Architecture, Shell loop: `App.applyEvents` takes a batch through `App.pointerFirst` (pointer button
  events before the wheel events held since the last other event).
- Architecture, Panel lists: `State.panelSelect` / `PanelState.setSel` keep the wheel's view while the
  selected row is drawn; `PanelState.select` drops it. Frame trace: `lp` counts display rows
  (`PxScroll.listWindow`).
- Architecture, Theme designer: `State.holdListView` (a press keeps `wheelTop?`/`wheelSub`).
- FEATURES rows: "scroll bar thumb drag and track press in points" (`ScrollbarPoints.sliders`,
  `ScrollbarPoints.overlays`, gui-smoke `scrollbar_points`); "a press on a scrolled list keeps the
  view" (`ScrollbarPoints.listPress`, `designerPress`, `libraryPress`); "a press in a batch with a wheel
  event acts on the row drawn" (`ScrollbarPoints.batches`).
- Manual text to check: wherever the scroll bar chapter says a drag or a track press moves by rows
  (`grep -rn "track" manual/Manual/Guide`), and the docstring-quoted `PanelState.select` contract.
