# WP5-V3: the chrome rebuilt on the pixel layer (VS Code 1.145.2, Dark 2026)

Package V3 of `docs/PLAN-5.md`. Status: `docs/status/WP5-V3.md`. Builds on V1's primitives
(`docs/decisions/WP5-V1-pixel-chrome.md`) and V2's slots (`docs/decisions/WP5-V2-dark-2026.md`).

## What the reference shows (and why it differs from PLAN-5's numbers)

The VS Code installed on this Mac (1.145.2) runs the **floating panels** ("modern UI") workbench:
the window background is a shell colour (`modernUI.shellBackground`, which defaults to
`titleBar.activeBackground`, `#191A1B` in Dark 2026; the capture was of an inactive window, which shows
`titleBar.inactiveBackground` `#121314`), and every part is a card with a 1 point border
(`#2A2B2C`) and `cornerRadius.large` 8, 4 points apart (`--modern-ui-floating-card-margin` =
`spacing.size40`). PLAN-5's metrics (tab 35, activity bar 48) are the classic workbench; the values
below are measured on one window capture of the running VS Code (2× Retina, measured in pixels and
halved) and cross-checked against the workbench bundle
(`Contents/Resources/app/out/vs/workbench/workbench.desktop.main.{css,js}`).

| Metric | Value (points) | Source |
|---|---|---|
| Title bar | 32 | capture (window top to the cards' top edge); JS `DEFAULT_HEIGHT=32` |
| Card gap / outer margin | 4 | CSS `--modern-ui-floating-card-margin: var(--vscode-spacing-size40)`; capture |
| Card border, radius | 1, 8 | capture (`#2A2B2C`); JS `cornerRadius.large` = 8 |
| Activity bar card | x 4, width 44; items 44 apart, 24 point icons | capture; JS `FLOATING_ACTIVITYBAR_WIDTH=36` + `--modern-ui-activitybar-lane` 8 |
| Editor tab strip | 32 (its bottom border included) | JS `EDITOR_TAB_HEIGHT.modernUI = 32`; capture 31 + 1 |
| Breadcrumbs | 22 | JS `BreadcrumbsControl.HEIGHT`; capture |
| Side bar title, panel header | 35 | JS `TITLE_HEIGHT=35`, `HEADER_HEIGHT=35`; capture (the panel's active tab pill is centred 17 under the card's top) |
| List / tree row, section header | 22 | JS `ITEM_HEIGHT=22` |
| Status area | 28: 2 padding, 22 items, 4 | CSS `.part.statusbar` 22 + floating `padding-top: spacing.size20`, JS `FLOATING_BOTTOM_PADDING`; capture (text centre 14 above the window bottom) |
| Editor font | Menlo 12 / 18 | V1 |
| Text cursor | 2 points wide, `editorCursor.foreground` | VS Code `editor.cursorWidth` 2 (CSS px = points) |

## Layout model (`Ideil.UI.Layout.compose`, `Ideil.UI.PxFrame`)

The reducer keeps its uniform cell grid (`Layout`, every cell rule, the terminal, the cell tests).
In the GUI with pixel chrome the grid is drawn into the canvas as before, and the **window is
composed**:

```
 title bar (the command bar row)                                  32
 ┌act┐┌side bar───┐ ┌editor card──────────────────────────────┐
 │   ││           │ │ tab strip (row tabBar)                 32│
 │44 ││ sideW     │ │ breadcrumbs (row breadcrumbs)          22│
 │   ││ cells     │ │ gutter+text tile | split | infoview tile │
 │   ││           │ └──────────────────────────────────────────┘ 4
 │   ││           │ ┌panel card: header 35, body tile──────────┐
 └───┘└───────────┘ └──────────────────────────────────────────┘ 4
 status area                                                      28
```

- `PxLayout` holds the cards (`title activity sidebar editor panel status`), the x of every grid
  column (`colX`: the side bar's columns from x 48, the editor area's from the editor card's inner
  edge), the band `(y, h)` of every grid row in the editor column (`rowY`: the tab row 32, the
  breadcrumbs 22, text rows 18, the panel header 35, its body rows; the find and message rows have no
  band: they are overlays), and the **tiles**: blocks of grid cells drawn at a window point
  (`c/ideil_gui_tiles.c` blits the canvas tile by tile). Chrome rows not yet drawn in pixels are
  tiles centred in their bands; overlays still drawn in cells (quick pick, menus, dialog, key
  reference, find bar, message row) are tiles of their own on top (`PxFrame.overlayTiles`).
- **The grid fits the window** (`PxFrame.fitGrid`): the columns are `(W − 58) / cell` (the activity
  bar, the gaps and the borders take 58 points with or without the side bar), the rows the most for
  which every tile stays inside its card (`PxLayout.fits`). The GUI shell computes it each frame
  instead of the backend's `size`; the scripted `resize <cols> <rows>` sizes the window for that grid
  (`Backend.setGridExtra`, `ideil_gui_set_window`).
- **Points → cells** (`PxFrame.toCell`): the GUI shell rewrites every real mouse event's cell from
  its point (the tile under it, else the nearest band; a press in a gap between the cards lands
  outside the grid), so the reducer's cell rules see the cell the user pointed at. Scripted `mouse`
  steps in cells bypass this (they name grid cells).
- **Cells → points** (`PxFrame.rectPt`, `cellPt`): the decorations become chrome ops, the image tabs
  get point rectangles (`ImageDraw.pt`), the web views their tile's rectangle, the cursor its point
  (`Screen.cursorPt`).
- **Draw order**: the shell and the cards' backgrounds (chrome ops before `ChromeOp.tiles`), the
  tiles, the decorations and images, the cards' borders and the pixel chrome, the cursor.

The window keeps the native macOS title bar (Eric's decision: the native menu bar stays; a
transparent full-size title bar would swallow the command bar's clicks), so IDEIL's title bar row
sits under it.
