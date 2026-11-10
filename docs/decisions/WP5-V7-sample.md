# WP5-V7: the theme editor's live sample on the pixel layer (VIS-084)

- The sample's text rows were already the editor's own row drawing (`ThemeEditor.draw` →
  `View.drawRow` on a throwaway document). The mini infoview now is the pane's: its cells come from
  `Infoview.render` with the GUI's styles (`InfoviewState.gui`: the extension's name / turnstile / case
  colours), and its prose and control rows from `PxInfoBody.rowOps` (factored out of `PxInfoBody.ops`:
  one function draws the pane and the sample), over the sample's rows (`PxThemeSample`).
- The `│` / `─` rules are 1 point lines in the border colour (the cards' borders); the
  status strip has the status bar's look (its colours, the UI font at 12, the items spaced).
- Not done: the sample's gutter keeps its cell letters for the diagnostics (the editor's gutter has the
  same cells: `PxGutter` draws only the declaration marks, which the sample has none of).
