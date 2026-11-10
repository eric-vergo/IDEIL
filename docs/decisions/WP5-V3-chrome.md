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

## Named targets (the test hook)

`Ideil/UI/PxTargets.lean` lists every clickable chrome item's rectangle in window points by name,
computed by the same placement functions the drawing uses (never a second copy of the geometry):
`card:<…>`, `tile:<…>`, `status:<what a click does>` (`gotoLine`, `problems`, `gitRefresh`, `lang`,
`blueprint`, `engine`, `kernel`, `check`, `fixes`, `help`, `file`, `sorries`), `tab:<name>`,
`tab.close:<name>`, `tabs.split`, `tabs.more` (the other group: `tab:2:<name>`, `tabs.split2`),
`activity:<explorer|search|scm|blueprint|settings>`, `side.title`, `side.action:<newFile|newFolder|refresh>`,
`tree:<label>`, `section:outline`, `outline:<symbol>`, `side.openFolder`, `crumb:<i>`,
`panel.tab:<label>`, `panel.action:<close|max|add|refresh>`, `panel.sash`, `sash:sidebar`,
`scroll:<pane>`, `scroll.track:<pane>`, `title.<menu|back|forward|sidebar|panel|infoview|centre>`,
`infoview.<strip|tab|pin|pause>`, `pick`, `pick.input`, `pick.row:<k>`, `pick.item:<label>`,
`menu`, `menu.item:<title>`, `menu.parent…`, `find`, `find.<input|toggle|replaceInput|prev|next|case|close|replace|replaceAll>`,
`dialog`, `dialog.button:<label>`, `toast` (spaces in labels become `_`).

- **Scripts**: `mouse <kind> @<name> [button] [count]` and `move @<name>` (`IdeilGui.Script`); the
  GUI shell (`IdeilGui.resolveTargets`) sends the event at the target's centre as a real point
  event, so the point → cell mapping is what is tested; a name the frame does not have makes the
  app exit with an error (gui-drive reports it). `resize <w> <h> pt` sizes the window in points.
- **Real input**: the app writes `$TMPDIR/ideil-gui-targets-<pid>.txt` next to the geometry file
  (`name x y w h` per target, `#tile col row cols rows x y` per tile, `#cell cw ch cols rows`);
  `scripts/mac-drive.sh target <name>` / `clicktarget <name> [n]` / `targets`, and `cell <col> <row>`
  now goes through the tile that shows the cell.
- **Unit tests**: `PxTargets.find? s name`.

The existing `*_mouse.txt` scripts keep their cell steps: a scripted cell is a grid cell (no point),
so the reducer's cell rules see it as before; the composed layout only changes which cells exist
(see "Behaviour changes" below), and the scripts' `resize <cols> <rows>` sizes the window for exactly
that grid.

## Behaviour changes in the GUI (and why)

- The tab strip is always shown (`LayoutPrefs.tabsAlways`, set in pixel mode): one row less for
  the text with one document, as in VS Code. The terminal keeps its rule (pty geometry unchanged;
  PLAN-5 asked for it only "if cheap": the pty scenarios pin the rows).
- The side bar's rows are cut to its 22 point rows (`Layout.pxSidebar`): fewer tree rows than
  before at the same window height, the OUTLINE section higher.
- The find bar and the message row have no band: the find widget is an overlay at the editor's
  top right, the message a toast; a diagnostic at the cursor is no longer repeated on a message
  line (the error lens and the Problems panel show it, as VS Code does).
- The tab strip scrolls by whole tabs (`State.tabFirst?`, the cell strip's rule), not by points:
  each pixel tab is its cell tab's cells, which keeps every tab rule (drag, menu, middle press)
  exact. A tab's width is rounded up to whole cells (≤ 7 points of extra padding at the right).
- The panel's tabs are title case on pills and the status bar is on the shell colour: that is what
  VS Code 1.145.2 draws (the classic uppercase 11 point panel titles with an underline and the
  coloured status bar are the pre-2026 look PLAN-5 described).

## The elements (modules and metrics)

| Element | Module | Metrics (points) and source |
|---|---|---|
| Status bar | `PxChrome` | `.packed`: left group (up to the file name) from 12 + 3, right group (from `Ln`) ending 15 from the edge; label margin 3, padding 5, text 12, codicons 16, 22 high in the 28 area; `statusBarItem.hoverBackground` on hover; no `|` separators (CSS `.statusbar-item-label`, floating `padding: spacing.size20 spacing.size120`) |
| Tab strips | `PxTabs` | 32 (`EDITOR_TAB_HEIGHT.modernUI`); connected tabs: strip `editorGroupHeader.connectedTabsBackground` (#202122; V2 has no slot: `editorWidget.background`, the same value), the active tab on the editor background with 1 point sides and no bottom border; padding 8, icon 16 + 6, label 13, actions 28 (close 16 in a 20 box); dividers 1 × 16; group actions 26 apart (capture) |
| Activity bar | `PxSide` | card x 4, 44 wide; items 44; icons 24 at x 12; active: `activityBar.activeBackground` square 32 r4 (modern UI's active item); badge 16 high r8, 9 point bold (CSS `.badge-content`) |
| Side bar | `PxSide` | title 35 (`TITLE_HEIGHT`), `EXPLORER` 11; rows 22 (`ITEM_HEIGHT`); indent 8 per level; twistie 16; icon 16 + 6 (`.monaco-icon-label:before`); label 13; section headers 11 bold uppercase; git letter 12 at the right |
| Breadcrumbs | `PxCrumbs` | 22 (`BreadcrumbsControl.HEIGHT`); from 20 in; icon 16 + 3; text 13; `chevron-right` 16 |
| Panel header | `PxPanel` | 35 (`HEADER_HEIGHT`); pills 24 r4 (`list.inactiveSelectionBackground`), padding 8, 4 apart, 13 title case (capture: 1.145.2 draws `Problems Output Terminal …` so); badges 11 bold; icon actions 22 boxes 26 apart |
| Scrollbars | `PxScroll` | editor 14 (`editor.scrollbar.verticalScrollbarSize`), lists 10; slider colours `scrollbarSlider.{background,hoverBackground,activeBackground}` |
| Sashes | `PxScroll`, `PxPanel` | the 4 point card gaps (`--vscode-sash-size` 4 = the floating card margin); `sash.hoverBorder` while hovered / dragged |
| Quick pick | `PxPick` | 600 (`MAX_WIDTH`), radius 12 (`cornerRadius.xLarge`), shadow; header padding 6 6 4; input 26 r6 with `focusBorder`; rows 22 r3, entry padding 4 (modern UI); key caps 11, border 1, r3, padding 5 (`.monaco-keybinding-key`); matches bold `list.highlightForeground` |
| Context menus | `PxMenu` | container r8 (`cornerRadius.large`), padding 4; items 24 with 4 margins, selection r6 (`cornerRadius.medium`); title 13 from 20; keys 12 dim (the `.monaco-menu` styles in the bundle) |
| Find widget | `PxFind` | 419 × 33 (66 with replace), 14 from the editor's right; input 240 × 24; buttons 20 (VS Code's find widget); radius 4 |
| Title bar | `PxTitle` | 32; command center 22 r6, ≤ 38 % of the window and 600, 12 point text with the search icon (CSS `.command-center`); icon buttons 22 |
| Dialogs | `PxDialog` | 480 r8; icon 32; title bold 13; buttons 26, ≥ 80, 8 apart, the selected primary with the focus border |
| Toasts | `PxDialog` | 450 wide, 7 from the right, above the status bar; r8; icon 16; text 13 wrapped to 3 lines (CSS `.notification-toast`) |
| Infoview header | `PxInfo` | the 32 tab strip with one active tab `Lean InfoView` (the infoview is an editor group in VS Code) |

## Icons

VS Code's file icons are Seti's coloured glyphs; IDEIL draws Codicons in Seti's colours
(`Ideil/UI/PxIcons.lean`): `.lean` `file-code` blue, `.md` `markdown` blue, `.json` `json` yellow,
`.toml` / `.yaml` / config `gear` grey, images `file-media` purple, `.html` orange, scripts
`terminal`, folders `folder` / `folder-opened`, web tabs `globe`, diffs `diff`, the Markdown preview
`open-preview`, the Welcome tab `home`, the theme editor `symbol-color`; outline / breadcrumb symbols
`symbol-method`, `symbol-namespace`, `symbol-structure`.

## Deviations and what was deliberately not replicated

- **Native title bar.** Eric's decision (the macOS menu bar stays). A transparent full-size title bar
  would put the traffic lights over IDEIL's title row but swallows its clicks (the native title bar
  view handles them); the title row sits under the native bar instead.
- **The shell colour** is `titleBar.activeBackground` (#191A1B): the reference was an inactive window
  (`titleBar.inactiveBackground` #121314); IDEIL does not switch with the window's focus.
- **No minimap** (Eric's decision), no editor actions (run, debug) or account icon (no such
  features), no title bar window title (the native bar shows it), no remote indicator in the status
  bar, no notification centre (one toast, the message line's), no toast close button (the message
  is cleared as before, by the next action).
- **Tab sizing**: whole cells (above); no italic preview tabs; overflow by whole tabs with `‹ ›`
  icons instead of VS Code's 3 point scrollbar.
- **No 300 ms sash hover delay, no fades** (scrollbar fade-out, menu fade-in): IDEIL draws a frame
  only when something changes (idle CPU 0 %), so no animation timers.
- **Hover states** follow the pointer through `State.hoverPt`, set by the GUI shell; a frame is drawn
  only when the chrome's ops change (`Loop.readInput` compares them).
- **Fonts**: SF Pro regular and Helvetica Neue Bold for bold (V1: stb reads only SF's default
  instance), so bold labels (section headers, matched characters) are Helvetica's.
- **The terminal** keeps its cell chrome and tab strip (`*` for dirty: the pty scenarios pin it).

## Reference state (T1 part 2)

`bash scripts/v3-shots.sh` runs `tests/gui/v3_reference_mouse.txt` on a fresh copy of
`tests/fixtures/v3review` (a folder with a Lean namespace file, five more Lean files, a README, a
package.json, a PNG): the window 1440 × 900 points, Dark 2026 (`IDEIL_THEME=off`), the engine off,
no git, no recent / session / config files. Its shots (`v3_1_project` … `v3_6_find`) are the states
the golden comparison should pin: the project with the tree and the outline, the split with an
overflowing strip and a dirty tab, the Problems panel, the palette, a tab's context menu, the find
widget.
