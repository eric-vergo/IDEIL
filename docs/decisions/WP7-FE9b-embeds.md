# WP7-FE9b: composed frames embedded in the composed frame

Spec: the theme designer's architecture record (to be copied to `docs/research/round7/THEME-DESIGNER.md`),
sections 4.4 (the interface), 7.1 (composition) and 11 (package FE9b); the owner's decisions 70 to 74 (the
designer, "Preview first", the app's own drawing code). Status: `docs/status/WP7-FE9b.md`. Code:
`Ideil/UI/PxFrame.lean` (`Embed`, `hostRect`, `cutTile`, `blitCells`, `moveOp`, `opRuns`, `clipRun`,
`embedTiles`, the `embeds` parameter of `screen`); tests: `LeanTests/PxEmbed.lean`.

## 1. What an embed does

`PxFrame.screen s scr l embeds` composes the host frame as before and places each embed in it:

1. its cells are written into the host grid from `(col, row)`, inside the host cell rectangle only;
2. the host's tiles are cut around the host cell rectangle, at most four pieces a tile (the rows above, the
   columns left and right, the rows below), each piece drawn where the tile drew those cells;
3. its ops before its own `.tiles` marker go just before the host's marker and the rest just after it, each run
   moved to the preview rectangle's origin and wrapped in its own `clip` / `unclip` to that rectangle; the host's
   pixel elements, decorations, borders, overlays and caret stay over it;
4. its tiles are appended after the host's, moved by `(x, y)` and re-based to `(col, row)`.

With `embeds := #[]` (the default, and every caller today) each step adds nothing and the frame is the same value
as before: the hit and frame digests of `R6B5aHit` are unchanged without re-baselining.

## 2. Choices between real alternatives

1. **How many host cells the preview covers.** `col row` names the corner; the extent is not given. It is
   computed from the preview's points and the host's cell size, rounded **up** (a cell partly under the
   preview counts) and cut at the grid's edge (`hostRect`). Rounding down would leave the host's last partly
   covered column or row in a cut piece, drawn over the preview's edge and over the embed's under-tile ops;
   rounding up leaves at most a sliver under a cell where the host card shows, outside the embed's clip anyway.
   The record's figures ("124 × 38 cells" for about 900 × 686 points) are approximate and pre-FE9.
2. **A grid larger than the rectangle.** The record says the embed's grid must fit. Rather than refuse or
   assert, cells and tile sources beyond the host cell rectangle are cut off, so a caller's rounding never
   writes into host cells outside the hole the tiles were cut for.
3. **An empty run.** A run with no ops gets no `clip` / `unclip` pair: the pair would only cost two ops of
   the replay's 4,096.
4. **An embed without tiles or without a marker.** A frame with no tiles is drawn by the GUI as its whole
   canvas at the origin, and one without a `.tiles` marker has every op over the cells
   (`c/ideil_gui_px.c`, `marker`); the embed follows the same rules, so a plain cell frame (the terminal
   rendition the designer shows before the compositor lands) embeds as one tile with its ops over it.
5. **Moving ops.** The record has FE11 add `ChromeOp.translate (dx dy : Int) : ChromeOp → Option ChromeOp`
   in `Ideil/Term/Screen.lean`, which this package may not edit. Until then a local `PxFrame.moveOp (dx dy :
   Nat)` moves ops. The record asks for a helper limited to the constructors the test uses; it covers every
   constructor instead (one line each, all whole-point offsets), because an op the helper left in place would
   be drawn at the wrong place without any failure. It drops nothing: the clip cuts what lies outside. The
   switch to `translate` is the compositor package's.
6. **What of the embed is taken.** Cells, tiles and chrome. A composed frame has its decorations as ops
   already; the record keeps images, maths bitmaps and web views out of scenes (section 7.1, point 3), and a
   preview has no text cursor of its own. The host's decorations, images and cursor are placed with the host's
   uncut tiles, as before.

## 3. Defaults taken, pending the owner's review

None: nothing in this package is visible until the designer uses it.
