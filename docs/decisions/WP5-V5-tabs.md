# WP5-V5: the tab strip scrolls by points (VIS-024, VIS-045)

- VS Code: the tabs container scrolls horizontally (the wheel's y scrolls x, `scrollYToX`), a 3 px
  horizontal scrollbar (`workbench.editor.titleScrollbarSizing` default) shows over the strip's
  bottom while hovered, the active tab is revealed when it changes, the editor actions stay at the
  right with the tabs clipped under them; no chevrons.
- IDEIL (pixel chrome): `State.tabScrollPx? : Option (offset, active)` per group (`EditorGroup`
  too; `swapped` swaps it). `State.pxTabScroll` is the offset in force: the stored one while the
  active tab is the one it was set for, else the least change that shows the active tab whole.
  `State.syncTabScroll` (each frame, `Loop.present`) stores what was shown, so the next reveal starts
  from there. `tabBarItems` in pixel mode lists the tabs in view with their cells (a cell per point's
  worth of the part in view, rounded down, so every tab in view has cells; no `‹ ›` cells), and
  `PxTabs` maps a point on a tab's visible part to its cells proportionally; every cell rule
  (activate, drag, middle press, menu, close) is unchanged.
- The wheel: `Mouse.amount` (new, hundredths of a step from `GetMouseWheelMoveV`, bits 8–23 of the
  input word) gives the OS's deltas, momentum included: a trackpad's precise delta scrolls its points
  (`State.wheelPts`: GLFW's tenth of a point per step unit), a mouse wheel's step 40 points, an
  unknown step (scripts) 40.
- Drag-reorder: a dragged tab within 24 points of either end of the strip's room scrolls it by 12
  points per motion event (`State.tabDragAutoScroll`).
- Scripts: `@tab:<name>` / `@tab.close:<name>` (and `2:`) whose tab is not whole in view scrolls the
  strip to it first (`State.revealTabTarget`, in `Loop.readInput`), so every tab target stays usable.
- The terminal keeps its cell strip with `‹ ›` (TUI untouched); `IDEIL_PX_CHROME=off` likewise.
- Not done: dragging the 3 point scrollbar's thumb (VS Code allows it); the bar does not fade.
