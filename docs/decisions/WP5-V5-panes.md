# WP5-V5: pane sizes in points (VIS-046)

- VS Code's zoom scales the whole window; IDEIL's Cmd-= / Cmd-- zoom the editor font. Before V5 the
  side bar, the panel and the infoview were sized in cells, so a zoom changed them (V3's `zoomPanes`
  rescaled the cell counts, with up to half a cell of jitter and the automatic panel height following
  the rows).
- Now (pixel chrome) `LayoutPrefs.sidebarPt / infoPt / panelPt / splitPt` are the truth and the cell
  sizes follow (`State.syncPanePts`, each frame): after a zoom (the cell size changed since the last
  sync) the cells are recomputed from the points; otherwise any change of the cells (keys, double
  clicks, the config, the session, the terminal's file) sets the points, and points not known yet
  come from the cells. The sash drags of the side bar and the panel set the points directly from the
  pointer (point precise). `zoomPanes` stays for the cell GUI (`IDEIL_PX_CHROME=off`).
- Exact cards: the side bar card is `sidebarPt` wide and the panel card `panelPt` high whenever the
  cells shown are the preference's (`Layout.sidePt / panelPt`, used by `compose`; `fitGrid` gives the
  editor the columns of the rest). The automatic panel height is in points too (a third of the window
  in 18 point rows, at most 10: 199 points at 900). The infoview width and the split ratio are cells
  derived from their points (round to the nearest cell: at most half a cell of difference).
- Files: `UIConfig` and the session gain `sidebarWidthPt`, `infoWidthPt`, `panelHeightPt`,
  `splitWidthPt` (written when known). The cell keys stay and are written as the cells at the
  default editor font (Menlo 12), so a terminal or an older build reads the same sizes whatever the
  zoom; an old file (no point keys) keeps working (the points come from its cells at the first
  frame). If a terminal changed the cells, the cell value no longer matches the points and wins.
