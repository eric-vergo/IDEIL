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
