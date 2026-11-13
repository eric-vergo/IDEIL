# WP7-FE12: pixel scrolling in the editor

Spec: `docs/PLAN-7.md` §3.1 FE12 ("`scrollTopPt` per document (integer points, VS Code's future-position rule),
first row = `scrollTopPt / lineH`, the sub-row offset drawn by shifting the editor tile with a clip and one extra
row; hit map, cursor and selection follow the offset; the terminal still scrolls by lines"),
`docs/research/round7/VSCODE-PARITY.md` 2c, and the owner's word: "Let's duplicate vscode behavior". Status:
`docs/status/WP7-FE12.md`. Tests: `LeanTests/PixelScroll.lean`.

## 1. What VS Code does, and what IDEiL now does

VS Code's editor keeps one integer scroll position in CSS pixels per editor (`ScrollState` with
`forceIntegerValues`); a wheel or trackpad event moves it by its distance (FE5's path: 50 a notch, 1.25 a
trackpad pixel, × 5 with Alt), the first line drawn is the one under the position, and the lines are drawn moved up
by the rest. Smooth scrolling is off by default (FE13 adds it as a setting).

IDEiL, a text tab in the GUI with pixel chrome:

- **Position.** `EditorDoc.scrollLine` (the first row) and `EditorDoc.scrollSub` (the rest, in hundredths of a
  point, below the cell height); `State.scrollPos` is `scrollLine × cell height + scrollSub`. The wheel moves it by
  whole points (`State.scrollByPt`, fed by `WheelState.take` with rows of one point, so FE5's remainder is under a
  point), between the top and the last line's top (the wheel's maximum before). A move by lines (keys, Page Up,
  find, a jump, a session, the scrollbar) puts a row at the top: `setScrollLine` keeps `scrollSub` only when the
  line stays.
- **Reveal.** A key that leaves the caret on the first row, moved up under the top, shows that row whole
  (`ensureVisible`), as VS Code reveals the caret's line; a caret on a whole row keeps the offset; on the row after
  the text the old rule scrolls it in (by lines, so the offset goes).
- **Drawing.** The editor tile (`PxTile`) carries the offset (`dy`); its cells, and everything placed by them, are
  drawn that far up. At offset 0 the frame is exactly as before. With an offset, the editor tile leaves
  `Screen.tiles` and is drawn by ops before the `.tiles` marker: `clip` (the text area), `tile` (its rows at the
  exact sub-point origin), `tile` (the row after the text), `unclip`.
- **The row after the text.** It is drawn by the same painter (`drawEditorAfter`) into the canvas row under the
  text area, which the pixel window never shows from the grid (the find widget, the message, the panel header or the
  status row: each is drawn in points), as `Screen.extra`: cells written into the canvas after the grid's own every
  frame, and painted back from the grid when they go. The grid, `Screen.diff`, the terminal and the probe never see
  them. Its formula images, its decorations, its gutter marks and the caret on it are drawn with it.
- **What follows the offset.** The caret (the backend's cursor, moved up; on a row shown only in part a 2 point bar
  in the cursor colour clipped to the text area), the selection and the find matches (cells), the decorations and
  the gutter marks (clipped to the text area), the formula images (moved; their clip stays the text area), the hover
  and the completion popup (anchored at a cell's point), the hit map (`PxLayout.cellAt?`: the row drawn under the
  point). The sliders do not move: their track is the text area.
- **Presses.** The hit map gives the drawn row's cell; on the part of the row after the text it gives the last row
  (so the region stays the text), and the reducer takes the drawn row from the point (`State.textRowOf`): a press,
  a drag, Ctrl-click, the hover at rest and the context menu land on the line drawn there.
- **The terminal UI** scrolls by lines, as before (`scrollSub` stays 0; the pty suite is unchanged).

## 2. Choices between real alternatives

1. **`scrollLine` plus `scrollSub`, not one `scrollTopPt`.** Sixty-odd places read or set `scrollLine` (keys, find,
   jumps, sessions, the math rows, the terminal UI, the highlight's visible range); replacing it by a point
   position would rewrite all of them and give the terminal a unit it has no use for. The pair keeps every line rule
   as it was and adds the part of a row where only the GUI uses it. The cost: the position is "integer points" for
   the wheel's moves; a position a key reaches is a row's top, which is a whole point when the cell height is (at 1x,
   and at 2x with an even number of device pixels; at 17.5 point rows every other row starts at a half point).
2. **Where the extra row's cells live.** (a) A spare canvas row beyond the grid would need a taller canvas (C, and the
   live-resize size probe reads the canvas height) and a taller `Screen` (a full repaint whenever the offset leaves
   or reaches 0); (b) a text area one row taller in the cell layout would overlap the find, message or panel row and
   change the grid every point layout derives; (c) **the canvas row under the text area**, which the pixel window
   never shows from the grid, written after the grid's cells as `Screen.extra`. (c) needs no C and no new canvas
   size, keeps the grid and every digest as they are, and costs one row of draw calls a frame while scrolled.
3. **The editor tile as ops only while scrolled.** FE11 planned the editor tile as `clip`, `tile`, `unclip` ops in
   every frame. At offset 0 the two draw the same pixels, but moving it always would change every frame's chrome and
   tiles (the `R6B5aHit` digests) and the embed checks' editor tile. With the ops only at a non-zero offset, the
   frame at offset 0 is the old one byte for byte and nothing is re-pinned.
4. **The partly shown bottom row in the hit map.** The cell grid has `text.h` rows; the window shows `text.h + 1`
   while scrolled. The hit map cannot name the extra row by a cell (that row is the find or message row's in the
   grid), so it gives the last text row there and the reducer reads the drawn row from the event's point. The
   alternative, a flag on `Mouse`, would add a field every decoder and script fills for one case.
5. **The viewport is the text area's whole rows** (`text.h` rows), as before; the few points under the last whole
   row (less than a row) stay the card's background, also while scrolled. VS Code shows a partial line there;
   showing it would change every golden at offset 0.

## 3. Defaults taken, pending the owner's review

1. **A key reveals a caret on the row moved up under the top** (VS Code reveals the caret's line on a cursor move;
   IDEiL's `ensureVisible` runs after every key, so a key that does not move the caret reveals it too).
2. **A press on a partly shown row** puts the caret there; the next key scrolls that row whole (the reveal above);
   the press itself does not scroll (a press at the bottom of an 18 point row text area scrolled by 7 points puts
   the caret on the partly shown line and leaves the position at 3 rows and 7 points).
3. **The space under the last whole row stays empty** (§2, 5).
4. **Diff tabs, Markdown previews and the other tab kinds scroll by rows** as before; FE13 takes the panes and lists.

## 4. How it is checked, and what is not

- `LeanTests/PixelScroll.lean` (stub): the distances (a notch 50 points, five in a frame 250, a hundred 0.1-step
  deltas 125, Option 250, a 240-notch stream monotone and always rows plus a part of a row, a recorded trackpad
  swipe replayed one event a frame and two a frame travelling the same distance, within a point of the exact one);
  the frame at offset 0 (a canvas tile, no tile ops, no extra row) and at each of the 17 other whole-point offsets of
  an 18 point row (the four ops before the marker, the editor out of `Screen.tiles`, the next line's text in
  `Screen.extra`); a press at three heights of the visible part of every drawn row at every offset of one row
  height, through the shell's hit map (`remapMouse`) and the reducer, landing on the line drawn there; the hit map's
  cell; the caret (moved cursor, clipped bars on the partly shown rows), a text cell's point, the reveal, the sliders,
  the formula images and their clip, the terminal UI by lines; `Screen.extra` in the draw plan. Planted fault: the
  reducer's drawn-row reading removed → the press check fails on the bottom row.
- Unchanged at offset 0: `R6B5aHit`'s hit and frame digests (no re-pin), `PxEmbed`'s 13 checks, `FE5`'s wheel
  checks (the editor's travel now read in points), the goldens.
- Not verified here: the feel by hand (trackpad, momentum, a fast mouse spin) on the owner's display; the frame rate
  while scrolling on a quiet machine (the parity runner's report-only row).
