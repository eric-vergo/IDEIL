# WP5-V7: the infoview's rows and the search results (item 4, VIS-083)

Search / References (VS Code's search view, `.search-view .linematch`):
- File rows collapse with their twistie (a press on the 22 points from the row's left edge;
  `PxPanelList.twistieEvents`, in the GUI shell, never reaching the reducer); a press elsewhere on the
  row keeps jumping to its first match (behaviour unchanged). `State.listCollapsed` (pixel chrome
  only); the selection's file always shows its rows (VS Code reveals the selected match). A press on a
  match row the cell body does not hold (collapsed files above it) scrolls the cell list there first.
- Match rows have no line number (VS Code shows none); the hovered and the selected row show it at the
  right (it was relied on: the V6 checks and `panel.row:<n>` targets are unchanged).
- The count badge was V6's.

Infoview (vscode-lean4 0.0.240, `lean4-infoview/index.css` and the React tree, read-only): the
`<summary>` heads are `mv2` (8 px above and below), the goal count `db mb2`, each goal a `font-code
tl pre-wrap bl bw1 pl1 b--transparent mb3` div (16 px under it), a hypothesis `<div><strong
class="goal-hyp">names</strong>: type</div>` wrapped as `pre-wrap` (no hanging indent). Not changed:
IDEIL's body rows are the reducer's uniform cell rows (`Infoview.render`, shared with the terminal);
margins would need a tile per row moved down by the margins above it, and with a body taller than
the pane those rows would leave the last rows unreachable by the scroll the reducer computes. The
wrapping with the hanging indent is the renderer's (the terminal's too). Left as V6 decided; listed in
the status' remaining differences.
