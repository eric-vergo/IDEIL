# WP7-TH13: the theme designer's sample scenes

Spec: the theme designer's architecture record (round 7, design run; to be copied to
`docs/research/round7/THEME-DESIGNER.md`), sections 4.1 (interfaces), 8.1 (the scenes), 11 ("TH13
Scene library") and 14 (what was measured before FE9). Status: `docs/status/WP7-TH13.md`. Modules:
`Ideil/UI/Scene/Id.lean`, `Ideil/UI/Scene/Build.lean`, `Ideil/UI/Scene/*.lean` (one per scene),
`Ideil/UI/Scene.lean`; tests: `LeanTests/ThScenes.lean`; architecture: the themes chapter, "Sample
Scenes".

## 1. Figures on FE9's point layout

Every figure below is measured on the main branch with FE9 merged, at the default cell metrics
(7.22 × 18 points, `Scene.defaultGeom`) and the UI metrics with codicons. The record's figures were
measured on the layout FE9 replaced; they are given for comparison only.

| Figure | Now (FE9) | Record (before FE9) |
|---|---|---|
| Preview rectangle in a 1440 × 900 window, side bar shown | 887 × 648 points at (544, 101) | about 900 × 686 |
| Host cell rectangle (cells the preview covers whole) | 122 × 36 | about 124 × 38 |
| Scene grid at the reference size (the scene laid out as its own window) | 114 × 33 (workbench, terminal), 114 × 34 (search, menu, hover, completion, dialog, diff, Markdown), 115 × 34 (split) | 116 × 35 |
| Terminal and `guiCells` reference size | 96 × 28 cells | 96 × 28 cells |
| Workbench minimum, GUI | 613 points wide (at 900 high), 183 high (at 1440 wide) | 780 × 540 |

The preview rectangle is derived, not hard-coded (`Scene.refPreview`): the theme editor tab's area
(`ThemeEditor.area`: its gutter and text columns, 1176 × 792 points at (255, 65) in that window, no
breadcrumbs on that tab) less a list column of 40 cells (the record's 39 and a divider) on the left,
two header rows above, and four tray rows, one hint row and one probe row below
(`Scene.DesignerFrame`). The row counts are the mock-up's (the record's section 3); no designer
layout exists yet in code, so TH5 must keep `DesignerFrame` in step with the layout it builds.

Minimum sizes, per axis (`Scene.minPt` at a height of 900 / a width of 1440; `Scene.minCells` at 36
rows / 136 columns):

| Scene | GUI width | GUI height | Terminal columns | Terminal rows | What sets it |
|---|---|---|---|---|---|
| workbench | 613 | 183 | 100 | 13 | the problems panel's right edge; the explorer needs 100 terminal columns |
| search | 444 | 184 | 12 | 13 | the panes at their minimum; the quick pick and the find widget inside |
| menu | 439 | 101 | 8 | 3 | the panes at their minimum |
| hover | 443 | 228 | 11 | 9 | the hover box inside the window |
| completion | 443 | 426 | 28 | 20 | the list under line 17 inside the window |
| dialog | 439 | 122 | 8 | 3 | the panes at their minimum |
| terminal | 444 | 183 | 8 | 13 | the panel |
| diff | 439 | 101 | 8 | 3 | the panes at their minimum |
| split | 660 | 117 | 108 | 4 | two groups of 220 points; in the terminal a split is refused between 100 and 107 columns (the side bar then takes 28) |
| markdown | 439 | 101 | 8 | 3 | the panes at their minimum |

`LeanTests/ThScenes.lean` checks each figure against its neighbour one point (cell) below.

## 2. Where the code differs from the record

1. **Nothing is hidden for lack of room in the GUI.** The record's acceptance asks that "just below
   its minPt width the sidebar rect is empty". On FE9's layout the side bar is never hidden (FE9's
   decision 76: panes are clipped, not hidden); one point under the workbench's minimum width the
   explorer is still 170 points wide and the problems panel runs past the window's right edge. The
   test checks that instead. In the terminal the old rule holds: the explorer needs 100 columns.
2. **There is no preview tab.** IDEiL has no preview (italic) tabs; the workbench has an active
   tab, a dirty tab and a plain one.
3. **No toast beside a dialog.** `PxDialog.toasts` draws no toast while a dialog is open, so the
   dialog scene cannot show "a dialog and a toast". The notification is in the split scene (its
   "Moved Basic.lean to the other group" message, a toast in the GUI, the message line in the
   terminal), which is on the same designer page (Workbench).
4. **The terminal reference size hides the workbench's explorer.** 96 columns is under the
   terminal's 100-column side bar rule, so at the terminal reference size the workbench shows the
   editor, infoview, problems panel and status bar but not the explorer. TH5 decides whether the
   terminal preview is laid out wider; the counts measure what that size shows.
5. **The caret does not blink** in IDEiL, so "freezing the caret" is keeping its position; the
   frozen fields are `nowMs`, `hoverPt`, `hoverSince`, `sliderFades`, `tabBarFade?`,
   `tabThumbDrag?`, `tooltipShown` and `sash?`.

## 3. Choices between real alternatives

1. **The reducer's commands, not its top step.** The record's `ThemePreview.kick` runs at the end of
   `update` and imports `Scene`; if `Scene` imported `Ideil.UI.Update`, that would be a cycle. The
   builders use `Command.run` and the reducer's resize arm (`closeMenu`, `resize`), and set panel
   contents through the same functions the reducer's message arms use (`startSearch`, `searchMsg`,
   `findOpen`, `moveTabToOther`, `applyEngineUpdate`). The copies of the stub tests' `settle` and
   `scene` therefore take the resize arm where the test copies take the whole `update`; the test
   copies stay as they are.
2. **`Box` is declared as `Ideil.UI.Paint.Box` inside `Scene/Id.lean`**, so TH14 moves the
   declaration into `Paint/Types.lean` without renaming a use.
3. **What "fits" means.** A scene fits a size when every region it exists for (`Scene.needs`) is
   present, not empty and inside the window. Two stricter rules were tried and dropped: requiring an
   overlay to keep the size it has in a large window, and the size it has at the reference size.
   Both made the minimum depend on how an overlay is placed rather than whether it is shown: the
   terminal's quick pick is narrower at 100 columns and more (anchored under the command bar) than
   at 96, so neither rule held monotonically. Per axis, the minimum is the size from which the scene
   fits at every larger size up to the reference window (so a size where it fits again below a gap,
   as the terminal split under 100 columns, does not count).
4. **One builder per front end flag.** `Size.cells` builds the terminal's state (no pixel geometry,
   `isGui` off); `Size.px` the GUI's. The GUI drawn in cells (`guiCells`) is a GUI state without
   pixel geometry; nothing in this package builds it, and TH5 and TH14 decide whether a third case
   is needed.
5. **The search scene's quick pick is the command palette** with a query, not quick open: quick
   open lists files from a workspace scan, which is IO.
6. **Region names** are plain words ("explorer", "problems", "status bar", "editor, line 3",
   "context menu", "notification"), largest first, so the last region containing a point is the
   most specific (`Scene.regionAt?`). Overlays are named in both front ends (the terminal's from the
   cell views' own rectangles); the terminal's notification is the message line while it shows a
   message.

## 4. Defaults taken, pending the owner's review

1. The scenes' content: the theme editor's sample text and diagnostics for the editor, file names
   `Sample.lean`, `Basic.lean`, `README.md` under `/sample`, the git marks `M`, `?`, `D`, `!`, the
   engine labels "engine: embedded ✓" and "kernel: lean4lean ✓", the palette query "theme".
2. The notification in the split scene (section 2, 3).
3. The list column of 40 cells with its divider, and the row counts of the mock-up (section 1).

## 5. Not verified

- `guiCells` scenes (section 3, 4).
- A panic in `render` at 80 × 24 would print and not fail the check; the check verifies the frame's
  size.
- The minimum sizes are measured at the default cell metrics; another font size gives other figures.
- Between the coarse steps of the measurement a size where a scene does not fit could hide; the test
  checks each minimum and its neighbour, and the reference sizes.
