# WP2-D: cell widths (supersedes WP-01-cell-width.md)

Fixes QA1-13. A codepoint now occupies `charWidth c` cells (`Ideil/Term/Width.lean`):

- **0**: combining marks and zero-width characters (0300-036F, 0483-0489, 0591-05BD,
  1AB0-1AFF, 1DC0-1DFF, 200B-200D, 20D0-20FF, FE00-FE0F, FE20-FE2F, FEFF). They are dropped
  from the screen; the buffer keeps them.
- **2**: East Asian Wide/Fullwidth and emoji (1100-115F, 2E80-303E, 3041-33FF, 3400-4DBF,
  4E00-9FFF, A000-A4CF, AC00-D7A3, F900-FAFF, FE30-FE4F, FF00-FF60, FFE0-FFE6, 1F300-1F64F,
  1F680-1F6FF, 1F900-1F9FF, 1FA70-1FAFF, 20000-3FFFD).
- **1**: everything else, including the ambiguous-width symbols Lean uses (`∀ ⊢ ℕ ⟨⟩ α`), as
  Terminal.app and `wcwidth` (pyte) do. Control characters stay one space.

The table is a sorted `Array` of inclusive ranges searched by bisection, with a fast path for
codepoints below U+0300. Compared to the planned table (core.md §7) it adds 1AB0-1AFF and
1DC0-1DFF (combining) and 1F680-1F6FF, 1FA70-1FAFF (emoji), all of which `wcwidth` also treats
that way; it is still an approximation of Unicode's tables (no Unicode-version tracking,
no grapheme clusters, ZWJ emoji sequences show as their parts).

## Screen model

- `Cell.cont` marks the right half of a wide glyph. `Screen.putStr` advances by `charWidth`,
  writes the glyph and a `cont` cell (same style), drops width-0 characters and writes a space
  when a wide glyph would cross the screen edge or the `maxCols` limit (now a cell count).
- `Screen.set` keeps the grid consistent: overwriting either half of a wide glyph with
  something else blanks the other half (keeping its style). `modifyStyle` is unaffected.
- `Screen.diff` widens each changed run so it never starts on a `cont` cell nor ends between
  a glyph and its `cont` cell; renderers always redraw the whole glyph.
- `Ansi.renderUpdates` emits nothing for `cont` cells (the terminal already advanced 2).
- `IdeilGui.Render.splitRun` gives each wide glyph its own ops: first the blank continuation
  run at `col + 1`, then the 1-codepoint glyph run at `col`, so the C side's background
  rectangle for `col + 1` is painted before the glyph that overhangs it. No C change.
- `rowText` skips `cont` cells (a row reads as its text; pyte's row join does the same).

## Editor

Buffer columns (`Pos.col`, `scrollCol`, `Ln/Col` in the status bar) stay codepoint indices.
Only the mapping to screen cells changes:

- `drawEditorRow` advances x by `charWidth`; a wide glyph's `cont` cell takes its style, so a
  diagnostic underline covers both cells; a wide glyph at the right edge shows as a space.
- Cursor x = `text.x + width(line[scrollCol..cur.col))` (columns past the end of the line
  count one cell).
- `ensureVisible` advances `scrollCol` until `width(line[scrollCol..cur.col)) < textCols`,
  which equals the old formula for narrow text.
- A mouse click maps cell → codepoint with `listColAtWidth` (either half of a wide glyph
  selects it).

## Not covered

- Labels sized with `String.length` (status bar fitting, tab bar label advance, help and
  prompt boxes) still count codepoints. They draw correctly via `putStr`, but a file name or
  prompt input with wide characters makes their fitting arithmetic off by the extra cells.
  WP-C owns `drawTabBar`/the status bar this round; switching those sums to `displayWidth`
  is a one-word change each.
- The prompt input and goals pane wrap by codepoints (`wrapLine`).
