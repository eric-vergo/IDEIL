# WP5-V6: the panel's lists and buttons, the scratchpad, the image tab, the diff tab (VIS-062…070)

The pattern is V4's / V5's: the reducer's cells stay the truth (selection, scroll, keys, a press on
a cell); the pixel layer draws over them and every drawn control stands for a cell (`cellAt?`).

- Search and References (`PxPanelList`): VS Code's search view as the model (IDEIL keeps them as
  panel tabs, not a side bar view): file rows (chevron-down, the file's icon, its name, the folder
  dim, the count as a badge), then the match rows (the line's text from the line's start or 30
  characters before the match, the match on `editor.findMatchHighlightBackground`, the line number dim
  at the right: VS Code shows it only on hover; IDEIL has no hover rows, so it is always there).
  A reference's match is the identifier at its position. Rows 22 points; the window starts at the
  cell scroll's item (its file row when it is the file's first) and moves to hold the selection; a
  file row stands for its first match (a press jumps there; VS Code collapses the file: the cell
  list has no collapse). Files are not collapsible.
- Sorries / Audit: flat rows, the glyph as a codicon, the place dim; the audit's verdict bold.
- Body buttons (`PxPanel.bodyButtons`): a tab's button row (`[Refresh]`, `[Run] [Clear] [History]`,
  `[Cancel]`) is drawn in the header, left of the actions: icons for Refresh / Run / Clear / History
  (VS Code keeps a view's actions in its title bar), Cancel a secondary text button (the brief asked
  for a real button). Body row 0 stays blank (its cells hold the buttons for the terminal and the
  cell rules); the lists start at the body's top.
- Panel padding: the body tile 12 points in from the card's edge (VS Code pads the terminal and
  output views); in the GUI the terminal's columns leave the cells the padding takes
  (`Terminal.bodyRect`), the other tabs' last column has the slack.
- Scratchpad: VS Code's Debug Console as the model (hint in the UI font, the marks as codicons, the
  input under a 1 point rule with a `chevron-right` in place of `λ>`); the text stays the editor font.
- Image tab (`PxImage`): VS Code's image preview has no toolbar (its zoom is a status item); IDEIL's
  controls become toolbar actions on their row. No checkerboard: VS Code draws one behind transparent
  pixels only; drawing it in chrome ops needs the image's alpha (the texture is C's) — left out.
- Diff tab (`PxDiff`): a 1 point split line, `add` / `remove` / `diff-modified` indicators in the
  gutter, an overview ruler of the changed runs at the card's right edge; the line backgrounds stay
  cells. No header row was added (VS Code's diff editor has none; the tab label says what is compared).
- Declaration marks (`PxGutter`): codicons in the number column's leading cell.
- Find in Files' and the tree's input prompts are V3's quick input; their accept row now reads as
  VS Code's input message. The tree's new-file / rename input stays the quick input (VS Code edits
  inline in the tree): an inline editor in the tree would be a new input mode of the reducer.
