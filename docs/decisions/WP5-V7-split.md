# WP5-V7: the split's border at a point (VIS-081)

- `LayoutPrefs.splitPt` (the right group with its border column, points; V5) is now the truth for the
  border's place, as V6 made `infoPt` for the infoview: `compose` puts the border at
  `groupsRight − splitPt` (`groupsRight`: the infoview's tile, else the card's inner edge); with no
  preference (`splitWidth = 0`, the even split) at half the groups' room. `PxLayout.splitCol /
  splitX` move the right group's columns there (`colX`, `bandCell`): the border column is the
  1 point border and the group's first cell starts right after it (it used to start a cell later).
- Each group gets the cells that fit in its points (`fitGrid`'s last pass; the even split's right
  group is `ew / 2` cells, so `ew = min (2a) (2b + 1)`); after a zoom the right group's cells are
  `Layout.splitCellsOf splitPt` (floor), a cell change sets the points with `splitPtOf` (round trip
  exact). The left group's strip and breadcrumbs reach the border (`PxLayout.spanW`); its last
  partial cell is padding, as the infoview's slack.
- The sash drag sets the points from the pointer (as the side bar's and the panel's sashes); the
  double click already evened the groups (VS Code's `workbench.action.evenEditorWidths` on the
  sash's double click) and now does so in points.
- A clamped split (a group at its 30-column minimum) and `IDEIL_PX_CHROME=off` stay by cells.
- Three-way splits: IDEIL has two editor groups (`State.other?`); nothing to do.
