# WP7-FE13b: scrolling and layout details as VS Code

Spec: the task brief (no block in `docs/PLAN-7.md`), the owner's decisions 78 ("All as VS Code" for the
scrolling details FE12 and FE13 left different) and 85 ("Match VS Code in both" for the two layout details FE9
left different). Status: `docs/status/WP7-FE13b.md`. Models: `docs/decisions/WP7-FE12-pixel-scroll.md`,
`docs/decisions/WP7-FE13-pane-scroll.md`, `docs/decisions/WP7-FE9-point-layout.md`.

## 1. What VS Code does (observed)

The pinned copy (VS Code 1.145.3, lean4 0.0.241, `tests/parity/vscode/`), session `scrollobs`
(`tests/parity/vscode/metrics.mjs`), run three times on 2026-11-13 under the harness's fence and guard (each
`vscode-guard: clean`), window 1440 × 900 points, Default Dark Modern, at zoom 0 (CSS pixels are points). The
raw records are `docs/qa/round8/fe13b-vscode/scrollobs-run{1,2,3}.json`, the screenshots beside them. The CDP
wheel event the harness sends (a mouse wheel, `deltaY` 6 or 7) moves every list and editor by 50 pixels, VS
Code's notch: the distances below are 50 or a multiple of it, never a row.

| # | Case | Observed | Evidence |
|---|---|---|---|
| 1a | the editor at rest, at the top | the view is 777 px for 18 px lines: 43 whole lines and **3 px of line 44 drawn, cut by the view** | `editorRest`, `editor-rest.png` |
| 1b | the Explorer tree at rest | 710 px for 22 px rows: 32 whole rows and **6 px of the 33rd drawn** | `treeRest`, `tree-rest.png` |
| 1c | the Output panel at rest (a log longer than the view) | 103 px view, 18 px lines: **the 6th line drawn in part** | `outputRest` (run 3), `output-rest.png` |
| 1d | the suggestion list at rest | the widget is sized to whole rows (12 × 18 = 216 px): no part row at rest; scrolled, rows are cut at both ends | `suggestRest`, `suggestWheel7` |
| 2a | a press on the partly shown bottom line of the editor | the caret goes there (`Ln 46`) and the editor **scrolls it whole into view** (scroll top 50 → 51, the line's bottom from 778 to 777 = the view's bottom) | `editorPressBottom` (runs 1 to 3) |
| 2b | a press on the partly shown top line | the caret goes there (`Ln 6`) and the line **is scrolled whole into view** (its top −10 → 0) | `editorPressTop2` (runs 2, 3) |
| 2c | a press on the Explorer's partly shown bottom row | the row is selected and its file opens; **the tree does not scroll** (the row stays at 704 of 710 px) | `treePressBottom` |
| 2d | a press on the suggestion list's partly shown row | the item is accepted and the widget closes (no scroll to observe) | `suggestPressBottom` |
| 3a | the suggestion list, 50 px of wheel | **pixels**: the first row at −14 px (row 2 of 18 px rows), the list's rows container at `top: -50px` | `suggestWheel7`, `suggest-wheel.png` |
| 3b | the Output panel, 50 px of wheel | **pixels**: the first line at −14 px | `outputWheel7` (run 3) |
| 3c | the integrated terminal, wheel events | **whole lines**: each event moves the first row by whole rows (579 → 575 → 572 → 568 → 565, 14 px rows), no transform on the rows | `terminal`, `terminal.png` (DOM renderer for the reading: `terminal.integrated.gpuAcceleration` off) |
| 3d | a context menu (custom menu style; the macOS default is the native menu) | the editor's menu of 23 items is 510 px high and fits: no scroll bar, nothing to scroll | `contextMenu`, `context-menu.png` |
| 4a | the Welcome page in a 520 px window, 50 px of wheel | **the whole page scrolls, its top margin and the "Start" heading with it** (the scrolled element is the whole slide, `.gettingStartedSlideCategories`, scroll top 0 → 50) | `welcomeRest`, `welcomeWheel40`, `welcome-rest.png`, `welcome-wheel.png` |
| 4b | the infoview after a goals update | not measured: the lean4 infoview is a web page in a webview, whose scroll position is the page's `scrollTop` in pixels; an update that changes the content above keeps that pixel position (the browser's rule, no row snapping) | — |
| 5a | dragging the side bar's sash, pressed at its edge and 3 px into it, pointer moved 40 px | the side bar grows **by 40 px both times**: the drag is measured from the point pressed | `sideSash` |
| 5b | the same for the sash between two editor groups | **40 px both times** | `groupSash`, `sashes.png` |
| 5c | the same for the panel's sash, pointer moved 40 px up | the panel grows **by 40 px both times** | `panelSash` |
| 6 | the bottom panel's first height in a fresh profile | 292 px in the 900 px window. The workbench's code sets the default to **a third of the workbench's height** (`PANEL_SIZE.defaultValue = … ? r.height / 3 : r.width / 4`, `workbench.desktop.main.js` of the pinned copy); the layout was made at the window's first size, before the harness resized it | `panelFirst`, `panel-first.png` |

## 2. What this differs from in the brief, and why VS Code wins

1. **A press on a partly shown row of a list does not scroll** (2c). The brief expected VS Code to scroll the row
   into view in the lists too; it does so only in the editor (2a, 2b). IDEiL's lists keep their present rule (the
   press acts on the row, nothing scrolls); the editor gets VS Code's reveal.
2. **The suggestion list has no part row at rest** (1d): its widget is a whole number of rows high. IDEiL's
   completion list is sized the same way, so it shows part rows only while scrolled.
