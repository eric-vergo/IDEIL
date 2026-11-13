# WP7-FE10: the terminal on the split view, sessions in points

Spec: `docs/PLAN-7.md` §3.1 FE10; the owner's decisions 3 (points first in the GUI; the terminal keeps cells
as its unit) and 76 (narrow windows behave as VS Code: panes overflow and are clipped, nothing is hidden
automatically). It builds on `docs/decisions/WP7-FE8-point-first.md` (the split-view core) and
`docs/decisions/WP7-FE9-point-layout.md` (the GUI on it). Status: `docs/status/WP7-FE10.md`. Code:
`Ideil/UI/Layout/Cells.lean` (`cellRow`, `cellGroups`, `cellColumn`, `computeBase`),
`Ideil/UI/Layout/SplitView.lean`, `Ideil/UI/SessionText.lean`, `Ideil/UI/Session.lean`. Tests:
`LeanTests/CellLayout.lean`, `LeanTests/SessionPoints.lean`, `tests/pty/test_editor.py`
(`test_narrow_terminal_panes`), fixtures `tests/fixtures/session/old-*.session`.

## 1. The terminal on the split view

`Layout.computeBase` (the terminal's layout) now sizes its panes with the GUI's `SplitView`, in cells:

| Split view | Views | Rule |
|---|---|---|
| the row (`cellRow`) | side bar (fixed at its width), editor (High, at least 30 columns; with the side bar shown the `gutterCols + 20` its fit leaves), infoview (Low, at least 20) | the infoview gives way before the editor goes under its minimum |
| the editor groups (`cellGroups`) | left, right (each at least 30), proportional | the preference `(ew - want, want)`, or half |
| the column (`cellColumn`) | editor (High, at least the tab bar and 3 rows), panel (Normal, at least 2) | the panel is cut to the room over the editor's minimum |

The shared pieces moved into `SplitView.lean`: `laidOut` (a split view that already fits is used as it
stands), `fixedItem`, `item` and `proportionalOf`; `Layout.Points` uses them as before.

**What the terminal does when it is too narrow.** A terminal cannot let a pane run past its edge the way
the GUI's window clips the cards: a cell past the last column does not exist, and a pane cut there loses its
right border, its scroll bar and its text's ends with nothing on screen saying so. So the terminal first
chooses which panes it shows, by its own rules, unchanged: the side bar not under 100 columns nor where it
would narrow the editor or the infoview (`sidebarFits`), the infoview not under `infoWidth + 17` columns
(`infoFits`), the split not under 80 editor columns, the panel not under 12 rows; then it lays out only those.
Where even the minimums of the shown panes do not fit (an infoview of 20 columns in a 45-column terminal), the
editor has what is left (25 columns). Every shown pane is whole. The pty test `test_narrow_terminal_panes`
drives this on the real binary: a side bar of 28 and an infoview of 40 at 120 columns; at 99 the side bar is
gone and the infoview keeps 40; at 60 the infoview has 30 and the editor 30; at 57 the infoview 27; at 56 the
infoview is hidden; a 20-column infoview at 45 columns leaves the editor 25.

**`layoutFit` removed.** FE8 added `SplitView.layoutFit` (hide snap views, lowest priority first, while the
content overflows; `Item.fitHidden`, `fitOrder`) for FE9, which used `layout` instead (decision 76). The
terminal does not need it either: its rules hide a pane at thresholds of the preferences (100 columns,
`infoWidth + 17`, 80 editor columns, 12 rows), not "while the row overflows", and in its row only the side bar
would be a snap view, which `sidebarFits` already hides before anything overflows. Using `layoutFit` in the
terminal would hide the side bar at other widths than today and change the pty scenarios that pin them. So
the three declarations and their three checks are gone (`LeanTests/SplitView.lean` 28 checks, was 31; the
manual's split-view example without the fitted line; the THIRD-PARTY note).

**The same layout, compared.** Before the change the old `computeBase` was kept in a scratch file and both
were run over 3,711,360 inputs (every width 0 to 329 with every combination of side bar and infoview on or
off, six side bar and six infoview widths, six split preferences, two line counts; and every height 0 to 69
with eight panel heights, the panel shown or not, one or two documents, the find bar at 0, 1 or 2 rows,
breadcrumbs, tabs, the command bar and the banner): **no layout differs**. One case differed in the first
draft (the editor's minimum beside a side bar taken from the line count's gutter instead of the fixed
`gutterCols` that `sidebarFits` uses, at 109 columns) and was fixed before anything was committed.
`LeanTests/CellLayout.lean` keeps the rules as checks over every width (the infoview `max 20 (min w
(cols - 30))`, the right group within `[30, ew - 30]` or half, the panel cut to the room) and checks that no
rectangle of any layout from 0 to 260 columns lies past the grid. A planted fault (the editor keeping its
minimum when the row overflows) fails it.

## 2. Sessions in points

`Session` holds the pane sizes in points (`sidebarPt`, `infoPt`, `panelPt`; no panel height is the panel's own
rule) and the editor groups' widths when saved (`splitRatio`, of which the ratio counts; `splitPt` is a right
group's width while no proportions are known). The file writes `sidebarWidthPt`, `infoWidthPt`,
`panelHeightPt`, `splitRatio = <left> <right>`, `splitWidthPt`; it writes no cell key. Cells are derived when a
session is applied (`State.applySessionPrefs`): with pixel chrome at the window's cell, and the cell they were
derived at is noted (`paneCell`), so if the first layout runs at another cell size (a zoomed font) the points
stay and the cells follow (`State.syncPanePts`'s zoom rule); in the terminal at the default editor font's cell
(Menlo 12, 722 × 1800 hundredths of a point, `Session.cellW`, `cellH`), with the pairs of conversions the GUI
itself uses, so the terminal's own cells survive a save and a restore exactly. `Session.ofState` writes the
GUI's points (`State.sessionPanes`) and, in the terminal, its cells at the default cell; a terminal split is
written as the ratio it draws.

The reader takes the old form (`Session.ofOld`): a point key wins, a cell key alone is turned into points at
the default cell (clamped as the UI config's are), `panelRows = auto` is the automatic height whatever
`panelHeightPt` says beside it, and a split written by `splitWidth` keeps its right group's points
(`splitWidthPt`, or the cells') until the first layout gives it proportions (`splitWidth = 0` is half). The
two fixtures were written by the previous code (a scratch copy of the parent commit, `Session.ofState` of a
terminal state and of a GUI state with pixel geometry): `old-terminal.session` (cells only) and
`old-gui.session` (cells and points, the GUI's split as 49 cells and 355 points). Both load; the terminal gets
back the cells it wrote; written again they are in the new form and read the same. The fuzz target "Session:
ofText (toText s) = some s" now draws the old keys and `splitRatio` too (three seeds of 20,000 inputs: ok).

Reader and writer stay pure (`Session.ofText`, `Session.toText`, `Session.ofOld`); the file I/O is
`Ideil/Project/Session.lean`, unchanged.

### Choices between real alternatives

1. **The file's version stays 1.** A `version = 2` would mark the new form, but every IDEiL before this one
   moves a file of another version aside as `<file>.bad` and opens the folder without its tabs, so running an
   older build once (the installed app) would lose the session. The new form only drops optional keys and adds
   one an older reader skips; the old form is recognised by its keys. An older IDEiL reading a new file gets
   the tabs, the panes shown and the panel's tab; its GUI reads the point keys, but its own rules then let
   the UI config's cell widths win, and its terminal finds no cell keys: both open the panes at their config's
   sizes.
2. **No cells written.** Writing the cells beside the points (as before) would let an older terminal read the
   widths, but the spec stores points with cells derived, and two copies of one size can disagree (the old GUI
   file's split said 49 cells beside 355 points, which are 50 of the GUI's cells).
3. **The split as two widths, not a fraction.** `splitRatio = 377 803` keeps the exact proportions the split
   view saves (`SplitView.saveProportions` keeps sizes, not fractions; FE8 §2), reads back to the same
   numbers, and needs no decimal format in a file of integers.

## 3. What changed for a user, and the evidence

| Where | Before | After | Why |
|---|---|---|---|
| A GUI split restored into a narrower window (377 : 803 points saved at 1440, restored at 1200) | 220 : 720 (the right group kept its points, the left one was squeezed to its minimum) | 300 : 640 (the ratio) | the session saved only the right group's width; now the proportions (bug row QA10-FE1001). Measured with the same scenario on the parent commit's code (a scratch copy) and on the branch |
| A session file's text | cells and points | points and `splitRatio` | the spec |
| The terminal reading a session the old GUI wrote | the cells of the file (`splitWidth = 49`) | the cells of the points (the split's 50 at 355 points; side bar 31, infoview 42, panel 8 rows as before) | the point key wins; 50 is what the GUI had on screen |
| The terminal's layout | — | the same in all 3,711,360 compared layouts | §1 |

**The pty suite, screen by screen.** The whole suite (`tests/pty/run_par.py`) was run on the parent commit's
binaries (a scratch copy of the parent's sources) and on the branch: 254 tests OK (4 skipped) and 255 OK (the
new `test_narrow_terminal_panes`). Every test writes its last screen (`tests/pty/shots/`); of the 227 screens
both runs wrote, 157 differ byte for byte, all in the random names of the scratch folders, which are in the
status bar, the title and the tree. With those names, process ids, durations, spinners and the engine's
progress and check marks normalised, 15 still differ, and each is the timing of a run, not the layout: a file
still elaborating in one run and checked in the other (the progress bar and the `✓` marks in the gutter,
`L1` and `con-leche ✓` in the status bar), a build log's lines, a git commit's hash, and the monkey test's
random stop. No difference is in a pane's place or size: every border, gutter and pane edge is at the same
column and row in both runs.

## 4. The parity rows (handed over by FE2 and FE9)

`tests/parity/ideil/parity.py` `MODES`: **"M1 text x" is a failing row** (0 points in FE2's five runs and FE9's
three). **The side bar row counts "never changed" as met** (in `resize-c5` and `resize-c200` the editor part is
still 348 points wide at 600 points of window, so the side bar never has to give way; the target, that it
changes only once the editor is at 220, holds); it stays report-only, since it has a figure in three runs
only. The rate and one-refresh rows stay report-only (they follow the machine's load). The self-test plants a
moving text x and a missing scenario (both must fail the gate) and checks the side bar rows pass.

## 5. Defaults taken, pending the owner's review

1. **The terminal restores a split at its right group's width**, the right side of the saved proportions in
   the terminal's columns, as its own split preference is a right-group width (`splitWidth`). Alternative: the
   ratio applied to the terminal's editor width, which would change how a terminal split behaves on a resize.
2. **The file keeps `version = 1`** (§2, 1). Alternative: version 2, which older IDEiLs set aside.
3. **M1's side bar row: "never changed" is met**, report-only (§4). Alternative: read `resize-split` against
   the groups' 442-point minimum.

FE9's two defaults (the start of a sash drag; the panel's automatic height) are unchanged.

## 6. Not verified

- An older IDEiL (the installed app) opening a session file of the new form: read from its code, not run.
- The GUI restoring a session in a visible window by hand: the stub tests and the hidden-instance flows only.
