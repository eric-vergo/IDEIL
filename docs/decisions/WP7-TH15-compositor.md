# WP7-TH15: the theme designer's preview composed into the window

Spec: the theme designer's architecture record (round 7, design run), sections 2, 4.4, 5.4, 5.5,
7, 10 and package "TH15"; the owner's decisions 70 to 74 ("Preview first", the app's own drawing
code), 78 (lists scroll and press as in VS Code) and 81 (no colour-blindness view this round); the
notes of FE9, FE9b, FE11, FE12, FE13, TH5 and TH6. Status: `docs/status/WP7-TH15.md`. Code:
`Ideil/UI/Draw/Frame.lean` (`Draw.frame`, the store sizes), `Ideil/UI/Draw/Embed.lean`
(`Draw.designerEmbed`), `ThemePreview.kick` and `previewSize`, `ThemeEditor/Preview.lean`
(`previewPt?`, `previewAt?`, `markAt?`), `PxThemeSample`, `IdeilGui/Loop.lean` (`screenOf`, the
live resize). Tests: `LeanTests/ThCompose.lean`, `LeanTests/ThPixel.lean`,
`tests/gui/theme_mouse.txt`, the golden `theme_designer`.

With this package the GUI's preview is the app itself: the visible scene composed by `render` and
`PxFrame.screen` at the preview's size in points, with the window's cell metrics and UI metrics,
resolved with the scene's palette and embedded in the window frame. The designer is releasable in
the GUI from here on.

## 1. Where the code differs from the record

1. **The cache keeps the frame and its resolved copy.** The record has `Cache.frame` become the
   resolved frame. The decode, the reach and the probe line read the frame as drawn
   (palette-relative colours, the `reverse` flag the probe line reports), and `Screen.resolve`
   clears `reverse`, so `Cache.frame` stays the frame as drawn and `Cache.shown` is the resolved
   copy the embed takes. The resolve runs once per refresh, never per drawn frame.
2. **No `Screen.blit`.** TH14 kept FE9b's `PxFrame.blitCells`; the embed writes the scene's cells
   with it. The terminal and the GUI drawn in cells still copy in `ThemeEditor.drawPreview` (it
   also underlines the reach); in the GUI that function now leaves the preview's cells empty.
3. **The scene's geometry** is the window's (cell size, scale, status height, title inset, font
   size) at the preview's points, always in focus: a scene is frozen, so an unfocused window does
   not grey the preview's title bar.
4. **The live resize composes, nothing else.** A live frame cannot run commands (no job can start
   from it) and must stay as cheap as a colour edit, so `kick`'s live step draws the scene at the
   new size and leaves the map empty with a stale value key; the reducer's next step decodes it,
   draws the reach and issues the owner job.
5. **The list's pointing hand reads the pointer's point** (`State.hoverPt`) in
   `ThemeEditor.clickable`, through the same `State.listRowAt` the press arm uses, instead of a
   designer arm in `VM.Hit.Map.nextRow`: the shell's pointer-shape code (`IdeilGui.shapeAt`) asks
   cells only, and this package's edits of `IdeilGui/Loop.lean` are limited to `screenOf` and the
   live resize.
6. **The GUI script's status point.** The record's `move @theme.preview:status`, `expect chrome ~
   chrome.titleBar`, click, `expect themeslot = chrome.titleBar` holds in the app (the target's
   centre falls between the status items with the real fonts). The stub suite measures text with
   its own UI metrics, which put the `Ln, Col` item under that centre, so `LeanTests/ThPixel.lean`
   presses the first point of the status band that no item covers and checks the script's slot
   there, and checks `b` on the item's point gives the band.
7. **No colour-blindness view** (decision 81): the record's "Pair and CVD views change the preview
   while the host palette stays" is proved as the mechanism: the embedded scene resolved with a
   second palette changes the preview's cells and ops and leaves every host cell, op and tile.

## 2. Choices between real alternatives

1. **`PxFrame.moveOp` is replaced by `ChromeOp.translate`** (FE11), which moves every constructor,
   the sub-point ones and `shift` included; the local helper left those where they were.
2. **The hover outline is the element's own box**: the op `SlotMap.at?` answers with, or the run
   of cells in its row that the same values paint, in scene points. A cell-only run (TH6's) would
   frame nothing over the pixel chrome (status items, tabs, cards), which is now most of the scene.
3. **Store sizes as Lean constants, checked against the C sources.** `Draw.opStore`,
   `Draw.textPool` and `Draw.tileStore` mirror `NOPS`, `NPOOL` and `NTILES`; the test reads the
   `#define`s, so a change of either side fails it. Pool bytes count text ops and image paths with
   their terminating zero, as `c/ideil_gui_px.c` stores them.
4. **The guard digests** (`tests/th/screen-digests.txt`) are `Scene.frameDigest` of
   `IdeilGui.screenOf` for every `R6B5aHit` state, written on the parent commit; the hit digests
   of `tests/b5/hit-digests.txt` compose with `PxFrame.screen` directly and do not see the shell's
   frame function.

5. **An outline paints only its line when pointed at.** `SlotMap.at?` took an op's box as the
   place it paints; a stroke's box is the whole rectangle it frames, and the cards' borders are
   drawn over the cells, so every point inside a card named its border. The map now records a
   stroke's thickness (`OpMark.edge`) and `OpMark.hits` asks for the line only; the decode, the
   pairs and the reach are unchanged (the frame digests and the provenance checks hold).

## 3. Defaults taken, pending the owner's review

1. Over an empty part of the preview the hover outline frames the scene's window shell (the
   element that paints there), so it can be the whole preview.
2. The timing's "Retina-size window" is 2560 × 1440 points (a 5K display at 2x), beside
   1440 × 900.
