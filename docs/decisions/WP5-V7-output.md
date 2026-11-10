# WP5-V7: Build output as VS Code's Output view (VIS-085), the web tab's find bar (VIS-086)

Build output:
- Links: a build entry's `file:line:col` (Lake's label, `BuildEntry.label`) under the pointer is drawn
  in `editorLink.activeForeground` and underlined (VS Code's output links); the press already jumps
  (the Build rows' cell rule). The text stays the cells in the editor font (the Output view's font).
- ANSI: Lake runs with `--no-ansi` and the output is stripped of escapes (`Ideil.Project.Build`):
  there are no colours to render.
- Padding: V6's 12 points (VS Code's `lineDecorationsWidth` area). Word wrap: VS Code's Output wraps
  (`[Log]`'s `editor.wordWrap: on`); IDEIL's Build rows stay one row per output line: the rows are
  the reducer's (Ctrl-E / F8 select an entry by its output line; a press on a row jumps to the line
  it shows), and a long line is cut at the panel's edge as before. Not done (listed).
- Lock scroll / clear: the Build panel has neither feature (its output is replaced by each run); not
  invented. The scratchpad's Clear is V6's header action.

Web tab find bar (`c/ideil_gui_webfind.m`, a script in the page): restyled as the editor's find widget
(`PxFind`): radius 8, `0 0 12px` black at 14 %, 34 high, `editorWidget.background`, `widget.border`;
the input 24 high, radius 2, `input.background`, the focus border, the page's caret in the input's
colour; the count "1 of 3" at 12 points ("No results", in `errorForeground` when nothing matched);
previous / next / close as 20 point icon buttons (the arrow-up / arrow-down / close shapes as inline
SVG: the page has no codicon font), radius 4, `toolbar.hoverBackground` on hover; matches in
`editor.findMatchHighlightBackground`, the current in `editor.findMatchBackground`. Dark 2026 /
Light 2026 values by the page's `prefers-color-scheme` (the window's appearance follows the theme).
Before, the bar was Dark+ grey in every theme with no buttons. 77 lines.
