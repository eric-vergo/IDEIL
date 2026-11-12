# WP7-FE4: the editor's scroll on a resize

Decision 25 of `docs/PLAN-7.md`: on a resize the editor follows VS Code's rule in both directions: the scroll
is kept and only clamped, horizontally and vertically, and the caret may leave the view.

## What was there

`State.resize` set `scrollCol` to 0 and called `ensureVisible`, so every resize step recomputed the smallest
horizontal scroll that showed the caret for the new width: with the caret past the text's width, document
column 0 slid by about a point per point of drag (the feel baseline: x = 60 → −829 points from 1490 to 600
points of window, `scrollCol` 33 → 137), and a shorter window scrolled the caret's row back into view. The
docstring's intent was that text that fits after the window grew is shown from its start.

## The rule now

- `State.resize` keeps `scrollLine` and `scrollCol` of the focused group and of the other group's visible tab,
  and clamps them (`State.clampScroll`): `scrollLine` to the last line (the vertical wheel's maximum,
  `Reduce.lean`), `scrollCol` to `State.maxScrollCol`. It no longer calls `ensureVisible`. Tabs that are not
  text (a diff, a preview, an image, the Welcome tab) keep their scroll as it is.
- `maxScrollCol` is VS Code's maximum `scrollLeft` in cells: the widest line on screen, plus
  `editor.scrollBeyondLastColumn` (4 columns) and, with pixel chrome, the editor's 14-point overlay scrollbar
  (VS Code adds `verticalScrollbarWidth` to the content width), less the text area's width; per line it is
  the first codepoint from which the rest of the line fits (wide glyphs counted as two cells, as
  `ensureVisible` counts them). VS Code re-measures its widest line from the lines it renders after a layout,
  so "the lines on screen" is its rule too, and it is cheap: one pass over the visible rows. The old intent is
  kept by the clamp: when the lines on screen fit after the window grew, the maximum is 0.
- Live frames (`IdeilGui/Loop.lean` `liveResize`) lay out through the same `closeMenu.resize`, so a live drag
  and the frame after it agree.

## Alternatives

- **Clamp to `hscrollBy`'s maximum** (the horizontal wheel: the widest line on screen less one column,
  independent of the width). Rejected: with it the old intent (fitting text shown from its start) is lost, and
  it is not VS Code's maximum. The consequence: a view the horizontal wheel scrolled further than
  `maxScrollCol` is pulled back at the first resize step. The wheel's maximum belongs to FE5 (the wheel arm of
  `Reduce.lean`), which can adopt `State.maxScrollCol`.
- **Keep revealing the caret vertically** (IDEiL's old rule, arguably friendlier): rejected by decision 25.
- **Clamp with the math preview's display widths**: the buffer's widths are used. Concealed formulas are
  narrower than their source, so the maximum can only be larger than the display's: the clamp is never
  tighter than VS Code's, i.e. it never moves text that should stay.

## The same family: re-centring without caret movement

- `RunNav.navTick` called `ensureVisible` after every navigation answer. The wheel's pointer rests over the
  text, `navTick` asks for the hover there, and the answer (with the caret untouched, often off screen)
  snapped the view back to the caret: QA10-FE101, reproduced with a labelled `ensureVisible` in three hidden
  wheel runs (4, 2 and 2 snaps in 60 steps; none from build data). Now an answer reveals only when it moved
  the caret, the tab or the group (a definition in the same file still scrolls to it).
- `State.applyEngineUpdate` called `ensureVisible` on every update that carried build output, so while a build
  streamed its output the view was pulled back to the caret on each poll. The panel opening is a resize of the
  editor: it clamps now, as `resize` does.
- Not changed (out of scope, noted for FE9): the sash drags (side bar, infoview, panel, split:
  `Reduce.lean`, `RunSplit.lean`, `RunTree.lean`, `RunChrome.lean`, `RunInfoview.lean`, `RunBounds.lean`)
  still call `ensureVisible`; they do not reset `scrollCol`, so they move the text only when the caret would
  leave the view.
