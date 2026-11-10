# WP5-V6: toasts, tooltips, the hover's placement, the tab strip's scrollbar (VIS-072…075)

- Hover: VS Code's `editor.hover.above` (default `true`): above the line when it fits, else below
  when below has the more room (`PxHover.place … (preferAbove := true)`). The reducer's cell box and
  its rules are unchanged; the suggest widget stays below-first.
- Toasts: a close button (`codicon-close` in a 22 point action) on each. The reducer has one
  message line; the shell keeps the replaced ones as older toasts (`State.toastStack`,
  `PxDialog.noteMessage`): only a message that was shown ≥ 2 s (the steps of a flow replace each
  other quickly), at most 2, each for 10 s (VS Code purges toasts after a while); the reducer
  clearing its message clears them all (the old behaviour); the current toast's × clears the
  message. An expired toast takes one frame (checked per idle tick).
- Tooltips: VS Code's managed hovers on icon-only actions after `workbench.hover.delay` (1500 ms on
  macOS): the activity bar (to the right), the title row's toggles, the tab strip's and the panel's
  actions, the infoview's pin / pause, the side bar title's actions, the toasts' close, the image
  controls (under them). A key or a press hides it until the pointer moves. One frame when the delay
  passes; no other frames (idle 0 %).
- Tab strip scrollbar: the 3 point thumb is draggable (the bottom 4 points of the strip over it;
  `PxTabs.thumbEvents` in the GUI shell: the events never reach the reducer) and fades out in 800 ms
  after the pointer leaves the strip, like the other sliders.
- Infoview width: point-exact (`Layout.infoPt`, `PxFrame.fitGrid` gives the editor the columns of
  the rest); the split ratio is still derived in cells (≤ half a cell), the second group's strip and
  breadcrumbs use the cell columns and would all need the point x.
