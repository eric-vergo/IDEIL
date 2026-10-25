# WP-01: layout and key details not fixed by the brief

- Gutter: line number right-aligned in 4 columns + 1 space (5 columns), then a 1-column
  marker (`E`/`W`/`i`, coloured) for the most severe diagnostic on that line. Lines
  >= 10000 lose the space.
- Goals pane: 40 columns including a `|` border, header ` Goals`, then `goalsText` lines
  or `(no goals)`. Drawn only when the terminal has at least 57 columns. No wrapping.
- The status bar shows the path relative to the cwd when the file is inside it (absolute
  otherwise). It is truncated at the right edge on narrow terminals.
- The quit confirmation and "Saved ..." go on the message line (the row above the status
  bar). Otherwise that row shows `<severity>: <message>` for the cursor line's diagnostic.
- Extra keys: Ctrl-Home and Ctrl-End (`CSI 1;5H`, `CSI 1;5F`) jump to the start and end of
  the file. Modified arrows (`CSI 1;5A`) act as plain arrows. F2-F12 decode but are unbound.
- In help mode, keys other than Esc, F1, Ctrl-H and Ctrl-Q are ignored.
- Bright background colours are not in the allowed SGR subset, so they map to 40-47.
- Ansi output never emits ED (`CSI 2J`). A full redraw rewrites every row and uses EL.
  A full-width row is not followed by EL, because at the pending-wrap position EL would
  erase the last cell.
