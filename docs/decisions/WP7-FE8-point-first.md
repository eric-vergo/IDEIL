# WP7-FE8: point-first layout for the GUI, on a port of VS Code's split view

Spec: `docs/PLAN-7.md` §3.1 FE8, decision 3 ("Point-first layout for the GUI only, ported from VS Code's
splitview; the terminal keeps cells"). Research: `docs/research/round7/VSCODE-PARITY.md` §1.1–1.3, §2. Status:
`docs/status/WP7-FE8.md`. Module: `Ideil/UI/Layout/SplitView.lean`; tests: `LeanTests/SplitView.lean`.

## 1. The reversal: points first in the GUI

Round 5 chose **cells first** (`docs/decisions/WP5-V3-chrome.md`, "Layout model"): the reducer lays out a
uniform cell grid (`Layout.computeBase`), and the GUI composes its pixel chrome from it, with the pane widths in
points followed only while the cells equal the preference (`sidePt`, `infoPt`, `splitPt`) and `PxFrame.fitGrid`
searching for the grid that fits the window. The resize traces of FE4 (`docs/qa/round8/resize-scroll/README.md`,
"What still moves") show what that costs: the side bar card is hidden in one step at 750 points of window (196 →
0), moving the editor and its text 196 points at once, and with two groups the split yields at about 810 points
and the right group's text jumps onto the left group's place.

This decision reverses round 5's for the GUI: **the GUI's panes are laid out in points by `SplitView`, and the
cells are derived from them** (`cols = ⌊pane width / cell width⌋`, the remainder a padding inside the pane), so
a pane's left edge is a function of the panes to its left and nothing else. The terminal keeps cells as its
unit, and can run the same `SplitView` in cells (FE10). FE8 lands the pure core only; FE9 moves the GUI onto it,
FE10 the terminal and the sessions.

## 2. What was ported, and how

Code-OSS `splitview.ts` at `ba311972`: `layout` (not proportional: the change goes through `resize` at the last
sash with High views first and Low views last; proportional: each view's saved share, rounded and clamped),
`resize` (both sides of a sash, in priority order, each view clamped, the delta clamped to what both sides
allow; the snap of a sash drag), `distributeEmptySpace`, `relayout`, `resizeView`, `setViewVisible` with the
cached size of a hidden view, `distributeViewSizes`, `saveProportions`, the sash drag (`onSashStart`,
`onSashChange`, `findFirstSnapIndex`). The workbench part table: activity bar fixed (Normal), side bar Low 170
snap, editor High 220 × 70, infoview Low 170 (as VS Code's secondary side bar), panel Normal height 77, an
editor group 220 across.

Choices between real alternatives:

- **Lists and folds, natural-number sizes.** TR13 proves properties of this module, so it is written for proof:
  `List` with `foldl` and one structurally recursive scan (`firstSnapIndex`), no `partial`, no loop with an exit
  condition (Code-OSS's `emptyDelta !== 0` guard is a test inside the fold). Sizes are `Nat` and deltas `Int`;
  an unbounded maximum is `none` and the delta bounds that can be infinite are `Option Int`. Arrays would be
  faster, but a split view has at most five views, and FE9 lays out once a frame.
- **Exact proportions.** Code-OSS saves `size / contentSize` in floating point and lays out
  `Math.round(proportion × size / total)`. Here the saved proportion is the view's size itself, so the new size
  is the exact rational `w × size / Σ w`, rounded half up. The two agree except where floating point would round
  differently at an exact half, and the exact form makes "a proportional layout depends only on the proportions
  and the size" a plain equation (tested; a theorem for TR13).
- **`layoutFit` (IDEiL's addition).** Code-OSS's `layout` never hides a view: below the sum of the minimums the
  views overflow the container (VS Code's window cannot get narrower than 400 pixels; its side bar keeps its
  width until the editor is at 220, shrinks to 170, and then the workbench is clipped). IDEiL's window can be
  640 points wide with two groups (440) and the infoview (170) beside the side bar, which does not fit; FE9 would
  otherwise have to clip or keep a hide rule of its own. `layoutFit` hides snap views, lowest priority first,
  while the content overflows, remembers that it hid them (`Item.fitHidden`) and the size each had, and shows
  them again when there is room. A view the user hid stays hidden.
- **Where the tests run.** `ideil-gui-test` (FE9's layout tests go there), as FE5's wheel tests.

## 3. VS Code's behaviour for the two measured cases, as the core expresses it

1. **The side bar at 750 points.** On the root row (activity 48, side bar 196, editor), a window drag from 1500
   to 600 points in 10-point steps keeps the side bar at 196 and the editor's left edge at 244 in every step; the
   editor reaches 220 at 464, the side bar then gives way down to 170 at 438; below that `layout` overflows and
   `layoutFit` hides the side bar, which comes back at 438 with the width it had. With the infoview shown both
   Low views keep their widths while the editor is above 220; below it the side bar gives way first
   (Code-OSS's order).
2. **The right group at half the drag speed.** VS Code's editor-group grid is proportional (the grid's default),
   so in VS Code too the right group's left edge moves at half the drag for an even split: that observation is
   VS Code's behaviour, and the core keeps it (4 to 6 points a 10-point step). What differs in IDEiL today is the
   yield at about 810 points: in the core the groups' split view is nested in the row, its minimum (440) is the
   editor's, so the side bar gives way before a group goes under 220, and the right group never jumps. A ratio
   the user dragged (377 : 879) is kept across a resize and is exact again at the starting width.

## 4. Defaults taken, pending the owner's review

1. **Narrow windows**: the core offers both Code-OSS's overflow (`layout`) and IDEiL's hiding (`layoutFit`). The
   recommendation for FE9 is `layoutFit` on the root row, so a narrow window hides the side bar instead of
   clipping the editor; that is not VS Code's behaviour (its 400-pixel minimum window is narrower than the
   activity bar, side bar and editor minimums, 438, and the workbench is clipped there). Read from the code, not
   observed.
2. **The infoview does not snap** (the plan's table: Low, 170). With two groups and the infoview in a 640-point
   window, the row still overflows by a few points under `layoutFit`; FE9 decides whether the infoview snaps too.
3. **Half-speed movement of the right group is kept**, as in VS Code (§3.2); a non-proportional editor split
   (the right group fixed, the left one taking the drag) would be a departure from VS Code.

## 5. Checked against VS Code, and not verified

- FE3's measurement (`docs/qa/round8/parity/VSCODE.md`, M1: 1500 → 600 points with the lean4 infoview open as a
  second editor group) agrees with §3: editor text x moved 0 points; the side bar kept its 300 points until the
  left editor group reached 220 points (window 770–780: the editor part's minimum is its two groups'), then
  shrank to 170. That is the nested minimum of §3.2 and the priority order of §3.1.
- Not observed: the right group's movement during a drag, and VS Code below the side bar's 170 (clipping, §4.1),
  were read from the source at `ba311972`, not measured.
- Floating-point rounding at exact halves (Code-OSS) against exact rounding (here) was not compared on real
  numbers.
