/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# The split view: VS Code's layout of a row or a column of panes

A `SplitView` is a row (or a column) of views, each with a minimum, an optional maximum, a layout
`Priority`, a snap flag and a size. It answers the questions a workbench layout asks: how a new
container size is shared out (`layout`), how a pane is resized from code (`resizeView`) or by a
dragged sash (`dragStart`, `dragTo`, `dragEnd`), how a pane is hidden and shown again at the
size it had (`setViewVisible`, the cached size), and how sizes are made equal
(`distributeViewSizes`). The unit is whatever the caller uses: points in the GUI, cells in the
terminal.

**Not proportional** (VS Code's workbench grid: the root row and the editor column): a new
container size goes to the views in priority order, `High` first and `Low` last, each clamped to
its limits. So on a window resize the editor (High) takes the whole change, the side bar and the
infoview (Low) keep their widths until the editor is at its minimum, and the editor's left edge
does not move.

**Proportional** (VS Code's editor-group grid): each view keeps the share of the container it had
when the proportions were last saved (after a sash drag, a `resizeView`, a show or hide), rounded
to a whole unit and clamped; what rounding and clamping leave over goes out by priority. So a
split's ratio survives any window size.

**Snap** applies to sash drags, as in Code-OSS: dragging a snap view more than half its minimum
below that minimum hides it (remembering its size), dragging back shows it. `layout` never hides a
view; when the container is smaller than the sum of the minimums the views overflow it (the GUI
clips them at the window's edge; the terminal, which cannot, decides what to show before it lays
the row out: `Layout.computeBase`).

Every function is total and pure, written with folds over lists and structural recursion (no
`partial`, no loops with exit conditions), so the properties the tests check
(`LeanTests/SplitView.lean`) can be stated and proved about these definitions: the sizes sum to
the container when its size is between the sums of the minimums and maximums; every visible view
is within its limits; a resize changes only the High view while that view is within its limits;
a layout to `s'` and back to `s` returns the first sizes when nothing was clamped; a proportional
layout depends only on the saved proportions and the size.

## Main definitions

* `SplitView.Priority`, `SplitView.View`, `SplitView.Item`: a view's description and its state.
* `SplitView`: the views and the container size; `contentSize`, `minimumSize`, `maximumSize`
  (what a split view nested in another one reports as its own limits), `sizes`, `offsets`.
* `SplitView.layout`, `SplitView.laidOut`, `SplitView.distributeEmptySpace`,
  `SplitView.relayout`, `SplitView.resizeView`, `SplitView.setViewVisible`,
  `SplitView.distributeViewSizes`, `SplitView.ofViews`, `SplitView.proportionalOf`.
* `SplitView.fixedItem`, `SplitView.item`: a fixed view, a view shown or hidden at a size.
* `SplitView.Drag`, `SplitView.dragStart`, `SplitView.dragTo`, `SplitView.dragEnd`: a sash drag.
* `SplitView.Part`: the workbench part table (activity bar fixed; side bar Low, 170, snap;
  editor High, 220 × 70; infoview Low, 170; panel Normal, height 77; editor group 220).

## Implementation notes

Sizes are natural numbers, deltas integers; an absent maximum is unbounded (Code-OSS's
`Number.POSITIVE_INFINITY`), and the delta bounds that can be infinite are `Option Int`. Code-OSS
keeps proportions as fractions of the content size in floating point; here the saved proportion
of a view is its size at the time of saving, so a view's new size is the exact
`round (w × size / Σ w)` (half up, as `Math.round`). Not ported: the Alt-drag that resizes both
sides of a sash, sash enablement and the DOM (`layoutViews` here only computes `offsets`).

## References

The algorithms are ported (logic, not text) from Code-OSS,
`src/vs/base/browser/ui/splitview/splitview.ts` (`SplitView.layout`, `resize`,
`distributeEmptySpace`, `relayout`, `resizeView`, `setViewVisible`, `distributeViewSizes`,
`saveProportions`, `onSashStart`, `onSashChange`, `findFirstSnapIndex`, `ViewItem.setVisible`)
and `src/vs/base/common/arrays.ts` (`pushToStart`, `pushToEnd`); the part table from
`src/vs/workbench/browser/layout.ts` and the parts under `src/vs/workbench/browser/parts/`
(`sidebarPart.ts`, `editorPart.ts`, `editor.ts`'s `DEFAULT_EDITOR_MIN_DIMENSIONS`, `panelPart.ts`,
`auxiliaryBarPart.ts`), commit `ba311972`; Copyright (c) 2015 - present Microsoft Corporation,
MIT licence (`docs/THIRD-PARTY.md`, "VS Code layout and scrolling logic (ported)"). The research:
`docs/research/round7/VSCODE-PARITY.md` §1.1–1.3. The decision:
`docs/decisions/WP7-FE8-point-first.md`.
-/

namespace Ideil.UI

namespace SplitView

/-- A view's layout priority (Code-OSS `LayoutPriority`): when the container changes size,
`high` views change first and `low` views last. -/
inductive Priority where
  /-- The default. -/
  | normal
  /-- Changed last (the side bar, the infoview). -/
  | low
  /-- Changed first (the editor). -/
  | high
deriving Repr, BEq, DecidableEq, Inhabited

/-- What a view asks of its split view (Code-OSS `IView`'s layout fields). -/
structure View where
  /-- The smallest size the view accepts while it is shown. -/
  minimumSize : Nat := 0
  /-- The largest size; `none` is unbounded. -/
  maximumSize : Option Nat := none
  /-- Who changes first when the container changes size (not proportional split views). -/
  priority : Priority := .normal
  /-- A sash drag far enough below the minimum hides the view. -/
  snap : Bool := false
  /-- The view keeps its share in a proportional split view (Code-OSS's default, true). -/
  proportional : Bool := true
deriving Repr, BEq, DecidableEq, Inhabited

/-- A view in a split view and its state (Code-OSS `ViewItem`). -/
structure Item where
  /-- The view's limits and flags. -/
  view : View := {}
  /-- The current size; 0 while hidden. -/
  size : Nat := 0
  /-- Whether the view is shown. -/
  visible : Bool := true
  /-- While hidden: the size the view comes back at (Code-OSS `_cachedVisibleSize`). -/
  cachedSize : Option Nat := none
deriving Repr, BEq, DecidableEq, Inhabited

/-- The effective minimum: the view's while shown, 0 while hidden. -/
def Item.minimum (it : Item) : Nat := if it.visible then it.view.minimumSize else 0

/-- The effective maximum: the view's while shown, 0 while hidden (`none`: unbounded). -/
def Item.maximum (it : Item) : Option Nat := if it.visible then it.view.maximumSize else some 0

/-- Code-OSS's `clamp (value, lo, hi)` = `min (max value lo) hi` (so `hi` wins when `lo > hi`);
`none` is no upper bound. -/
def clampSize (value : Int) (lo : Nat) (hi : Option Nat) : Nat :=
  let v := max value (lo : Int)
  match hi with
  | none => v.toNat
  | some h => (min v (h : Int)).toNat

/-- Show or hide (Code-OSS `ViewItem.setVisible`): shown again at the cached size clamped to the
view's limits; hidden with its size (or `size?`) cached. No change when already so. -/
def Item.setVisible (it : Item) (visible : Bool) (size? : Option Nat := none) : Item :=
  if visible == it.visible then it
  else if visible then
    { it with visible := true, cachedSize := none,
              size := clampSize (it.cachedSize.getD 0) it.view.minimumSize it.view.maximumSize }
  else { it with visible := false, cachedSize := some (size?.getD it.size), size := 0 }

/-- Move `v` to the front of `l` if it is there (Code-OSS `pushToStart`). -/
def pushToStart (l : List Nat) (v : Nat) : List Nat := if l.contains v then v :: l.erase v else l

/-- Move `v` to the back of `l` if it is there (Code-OSS `pushToEnd`). -/
def pushToEnd (l : List Nat) (v : Nat) : List Nat := if l.contains v then l.erase v ++ [v] else l

/-- The order in which `resize` visits `l`: each of `highs` moved to the front, then each of
`lows` to the back, in the given order. -/
def priorityOrder (l lows highs : List Nat) : List Nat :=
  lows.foldl pushToEnd (highs.foldl pushToStart l)

/-- The sum of optional terms; `none` (an infinite term) absorbs. -/
def sumOpt (l : List (Option Int)) : Option Int :=
  l.foldl (fun acc x => do return (← acc) + (← x)) (some 0)

/-- The smallest of the present bounds (`none` is +∞). -/
def minOpt (l : List (Option Int)) : Option Int :=
  l.foldl (fun acc x => match acc, x with
    | none, x => x
    | a, none => a
    | some a, some b => some (min a b)) none

/-- The largest of `lo` and the present bounds (`none` is −∞). -/
def maxOpt (lo : Int) (l : List (Option Int)) : Int :=
  l.foldl (fun acc x => match x with | none => acc | some b => max acc b) lo

/-- `d` clamped to `[lo, hi]` (Code-OSS `clamp`; `none` is +∞). -/
def clampDelta (d lo : Int) (hi : Option Int) : Int :=
  match hi with
  | none => max d lo
  | some h => min (max d lo) h

/-- The item at `i` (the default item past the end). -/
def itemAt (items : List Item) (i : Nat) : Item := items.getD i default

/-- `items` with the size at `i` replaced. -/
def setSize (items : List Item) (i s : Nat) : List Item :=
  items.set i { itemAt items i with size := s }

/-- The snap state of a sash drag (Code-OSS `ISashDragSnapState`): the view that may snap, the
delta at which it changes visibility (`none`: +∞), its size at the drag's start. -/
structure Snap where
  /-- The view's index. -/
  index : Nat
  /-- The delta at which the view is shown or hidden; `none` is +∞. -/
  limitDelta : Option Int
  /-- The view's size at the start of the drag (cached when it snaps). -/
  size : Nat
deriving Repr, BEq, Inhabited

/-- Code-OSS `SplitView.resize` without its snap part: move the sash after view `index` by `delta`
starting from `sizes`. The views at and before `index` ("up") grow by the delta and those after it
("down") shrink by it, each list visited in `priorityOrder`, every view clamped to its limits; the
delta is first clamped to what both sides (and `overMin`, `overMax`) allow. Returns the items and
the delta applied. -/
def resizeCore (items : List Item) (index : Nat) (delta : Int) (sizes : List Nat)
    (lows highs : List Nat) (overMin overMax : Option Int) : List Item × Int :=
  let n := items.length
  if n ≤ index then (items, 0) else
  let up := priorityOrder (List.range (index + 1)).reverse lows highs
  let down := priorityOrder (List.range' (index + 1) (n - (index + 1))) lows highs
  let it := itemAt items
  let sz (i : Nat) : Int := sizes.getD i 0
  let minDeltaUp : Int := (up.map fun i => ((it i).minimum : Int) - sz i).sum
  let maxDeltaUp := sumOpt (up.map fun i => (it i).maximum.map fun m => (m : Int) - sz i)
  let maxDeltaDown : Option Int :=
    if down.isEmpty then none else some (down.map fun i => sz i - ((it i).minimum : Int)).sum
  -- `none` is −∞ here: no view after the sash, or one without a maximum
  let minDeltaDown : Option Int :=
    if down.isEmpty then none else sumOpt (down.map fun i => (it i).maximum.map fun m => sz i - m)
  let minDelta := maxOpt minDeltaUp [minDeltaDown, overMin]
  let maxDelta := minOpt [maxDeltaDown, maxDeltaUp, overMax]
  let d := clampDelta delta minDelta maxDelta
  let (items, _) := up.foldl (init := (items, d)) fun (acc, du) i =>
    let s := clampSize (sz i + du) (it i).minimum (it i).maximum
    (setSize acc i s, du - ((s : Int) - sz i))
  let (items, _) := down.foldl (init := (items, d)) fun (acc, dd) i =>
    let s := clampSize (sz i - dd) (it i).minimum (it i).maximum
    (setSize acc i s, dd + ((s : Int) - sz i))
  (items, d)

/-- Code-OSS `SplitView.resize`: `resizeCore` after the drag's snap views are shown or hidden
(the view before the sash is shown while `delta ≥` its limit, the view after it while
`delta <` its limit; only the first that changes is applied). -/
def resizeSnap (items : List Item) (index : Nat) (delta : Int) (sizes : List Nat)
    (lows highs : List Nat) (overMin overMax : Option Int) (snapBefore snapAfter : Option Snap) :
    List Item × Int :=
  let (items, snapped) := match snapBefore with
    | none => (items, false)
    | some sb =>
      let visible := match sb.limitDelta with | none => false | some l => decide (l ≤ delta)
      let it := itemAt items sb.index
      (items.set sb.index (it.setVisible visible sb.size), visible != it.visible)
  let items := if snapped then items else match snapAfter with
    | none => items
    | some sa =>
      let visible := match sa.limitDelta with | none => true | some l => decide (delta < l)
      items.set sa.index ((itemAt items sa.index).setVisible visible sa.size)
  resizeCore items index delta sizes lows highs overMin overMax

end SplitView

/-- A row or a column of views and the size of its container (Code-OSS `SplitView`). -/
structure SplitView where
  /-- The views, in order (left to right, or top to bottom). -/
  items : List SplitView.Item := []
  /-- The container's size. -/
  size : Nat := 0
  /-- A proportional split view (Code-OSS's `proportionalLayout` option): saves proportions. -/
  proportionalLayout : Bool := false
  /-- The saved proportions: per view its size when they were saved (`none`: the view keeps its
  size); `none` until saved, and always in a split view that is not proportional. -/
  proportions : Option (List (Option Nat)) := none
deriving Repr, BEq, Inhabited

namespace SplitView

/-- The views' sizes. -/
def sizes (sv : SplitView) : List Nat := sv.items.map (·.size)

/-- The sum of the views' sizes (Code-OSS `contentSize`); above `size` when the views overflow. -/
def contentSize (sv : SplitView) : Nat := sv.sizes.sum

/-- The sum of the effective minimums: a nested split view's own minimum. -/
def minimumSize (sv : SplitView) : Nat := (sv.items.map (·.minimum)).sum

/-- The sum of the effective maximums (`none`: unbounded): a nested split view's own maximum. -/
def maximumSize (sv : SplitView) : Option Nat :=
  sv.items.foldl (fun acc it => do return (← acc) + (← it.maximum)) (some 0)

/-- Each view's start: the sum of the sizes before it (Code-OSS `layoutViews`). -/
def offsets (sv : SplitView) : List Nat :=
  (sv.sizes.foldl (fun (acc, o) s => (acc ++ [o], o + s)) ([], 0)).1

/-- The indexes of the views of priority `p`, in `order`. -/
def indexesOf (sv : SplitView) (p : Priority) (order : List Nat) : List Nat :=
  order.filter fun i => (itemAt sv.items i).view.priority == p

/-- Code-OSS `distributeEmptySpace`: hand the difference between the container and the content
to the views, High first, then the others from the last, Low last (and `lowPriorityIndex` after
them all), each clamped to its limits, until nothing is left. -/
def distributeEmptySpace (sv : SplitView) (lowPriorityIndex : Option Nat := none) : SplitView :=
  let n := sv.items.length
  let desc := (List.range n).reverse
  let order := priorityOrder desc (sv.indexesOf .low desc) (sv.indexesOf .high desc)
  let order := match lowPriorityIndex with | none => order | some i => pushToEnd order i
  let empty : Int := (sv.size : Int) - sv.contentSize
  let (items, _) := order.foldl (init := (sv.items, empty)) fun (acc, e) i =>
    if e == 0 then (acc, e) else
    let it := itemAt acc i
    let s := clampSize ((it.size : Int) + e) it.minimum it.maximum
    (setSize acc i s, e - ((s : Int) - it.size))
  { sv with items }

/-- Code-OSS `saveProportions`: in a proportional split view with content, record each shown
proportional view's share (its size). -/
def saveProportions (sv : SplitView) : SplitView :=
  if sv.proportionalLayout && 0 < sv.contentSize then
    let ps := sv.items.map fun it => if it.view.proportional && it.visible then some it.size
      else none
    { sv with proportions := some ps }
  else sv

/-- `round (w × rest / total)`, half up (`Math.round`); 0 when `rest ≤ 0` (the clamp that follows
gives the minimum either way). -/
def share (w : Nat) (rest : Int) (total : Nat) : Int :=
  if rest ≤ 0 then 0 else ((2 * w * rest.toNat + total) / (2 * total) : Nat)

/-- Code-OSS `SplitView.layout`: lay the views out in a container of `size`. Not proportional (or
no proportions saved yet): the change from the previous size (or the content, when it overflowed)
goes through `resizeCore` at the last sash, High views first and Low views last. Proportional:
each view with a saved proportion gets its share of what the others leave, clamped. Then
`distributeEmptySpace`. -/
def layout (sv : SplitView) (size : Nat) : SplitView :=
  let previous := max sv.size sv.contentSize
  let n := sv.items.length
  let asc := List.range n
  let sv' : SplitView := match sv.proportions with
    | none =>
      let (items, _) := resizeCore sv.items (n - 1) ((size : Int) - previous) sv.sizes
        (sv.indexesOf .low asc) (sv.indexesOf .high asc) none none
      { sv with items, size }
    | some ps =>
      let p (i : Nat) : Option Nat := ps.getD i none
      let fixed := (asc.filter fun i => (p i).isNone).map fun i => (itemAt sv.items i).size
      let rest : Int := (size : Int) - fixed.sum
      let total := (asc.filterMap p).sum
      let items := asc.zip sv.items |>.map fun (i, it) =>
        match p i with
        | some w =>
          if 0 < total then { it with size := clampSize (share w rest total) it.minimum it.maximum }
          else it
        | none => it
      { sv with items, size }
  sv'.distributeEmptySpace

/-- Code-OSS `relayout`: fit the content to the container through `resizeCore` at the last sash
(with the given priority lists), `distributeEmptySpace`, then save the proportions. -/
def relayout (sv : SplitView) (lows highs : List Nat) : SplitView :=
  let n := sv.items.length
  let (items, _) := resizeCore sv.items (n - 1) ((sv.size : Int) - sv.contentSize) sv.sizes lows
    highs none none
  ({ sv with items }.distributeEmptySpace).saveProportions

/-- The Low and High indexes of the views, ascending (the priority lists of a whole relayout). -/
def priorityLists (sv : SplitView) : List Nat × List Nat :=
  let asc := List.range sv.items.length
  (sv.indexesOf .low asc, sv.indexesOf .high asc)

/-- A split view of `views` (each with its initial size, shown) in a container of `size`, laid
out once (`relayout` with the views' priorities); proportional when `proportional`. -/
def ofViews (views : List (View × Nat)) (size : Nat) (proportional : Bool := false) : SplitView :=
  let sv : SplitView := { items := views.map fun (v, s) => { view := v, size := s }, size,
                          proportionalLayout := proportional }
  let (lows, highs) := sv.priorityLists
  sv.relayout lows highs

/-- A proportional split view of `views` (each with its size) whose saved proportions are those
sizes, before it is laid out: laid out in any container, the views keep their ratio (each clamped to
its limits). Sizes that are all 0 give no ratio (`layout` would leave the sizes wherever the last
layout put them, so the result would depend on the path): they are saved as equal proportions, as
an even split. -/
def proportionalOf (views : List (View × Nat)) : SplitView :=
  let items := views.map fun (v, s) => ({ view := v, size := s } : Item)
  let even := items.all (·.size == 0)
  { items, size := (items.map (·.size)).sum, proportionalLayout := true,
    proportions := some (items.map fun it => some (if even then 1 else it.size)) }

/-- `sv` laid out in a container of `size` (Code-OSS `layout`: no view is hidden; below the
minimums the views overflow). When `sv` is that size already, its views add up to it, each shown
view is within its limits and the saved proportions are the sizes, `layout` has nothing to hand out
and clamps nothing, so `sv` is the answer as it stands. That is every layout in which no pane has
to give way, and a layout is run many times a frame. -/
def laidOut (sv : SplitView) (size : Nat) : SplitView :=
  let within (it : Item) : Bool :=
    !it.visible || (it.view.minimumSize ≤ it.size && it.view.maximumSize.all (it.size ≤ ·))
  let saved := match sv.proportions with
    | none => true
    | some ps => ps == sv.items.map fun it => some it.size
  if sv.size == size && sv.contentSize == size && saved && sv.items.all within then sv
  else sv.layout size

/-- Code-OSS `resizeView`: set view `index` to `size` (clamped to its limits and the container),
then `relayout` with that view changed last. -/
def resizeView (sv : SplitView) (index size : Nat) : SplitView :=
  if sv.items.length ≤ index then sv else
  let others := (List.range sv.items.length).filter (· != index)
  let lows := sv.indexesOf .low others ++ [index]
  let highs := sv.indexesOf .high others
  let it := itemAt sv.items index
  let hi := match it.maximum with | none => sv.size | some m => min m sv.size
  let s := clampSize size it.minimum (some hi)
  { sv with items := setSize sv.items index s }.relayout lows highs

/-- Code-OSS `setViewVisible`: show (at the cached size) or hide view `index`, hand the difference
to the others (that view last), save the proportions. -/
def setViewVisible (sv : SplitView) (index : Nat) (visible : Bool) : SplitView :=
  if sv.items.length ≤ index then sv else
  let it := (itemAt sv.items index).setVisible visible
  ({ sv with items := sv.items.set index it }.distributeEmptySpace (some index)).saveProportions

/-- Code-OSS `distributeViewSizes`: every view that can change size gets the same size (their
total divided equally, clamped), then `relayout`. -/
def distributeViewSizes (sv : SplitView) : SplitView :=
  let flexible (it : Item) : Bool := match it.maximum with
    | none => true
    | some m => it.minimum < m
  let flex := sv.items.filter flexible
  let (lows, highs) := sv.priorityLists
  if flex.isEmpty then sv.relayout lows highs else
  let each := (flex.map (·.size)).sum / flex.length
  let items := sv.items.map fun it =>
    if flexible it then { it with size := clampSize each it.minimum it.maximum } else it
  { sv with items }.relayout lows highs

/-- Code-OSS `findFirstSnapIndex`: among `indexes`, the first shown snap view; else, scanning on,
the first hidden snap view before any shown view that can change size. -/
def firstSnapIndex (items : List Item) : List Nat → Bool → Option Nat
  | [], _ => none
  | i :: rest, true =>
    let it := itemAt items i
    if it.visible && it.view.snap then some i else firstSnapIndex items rest true
  | i :: rest, false =>
    let it := itemAt items i
    let flexible := match it.maximum with | none => true | some m => it.minimum < m
    if it.visible && flexible then none
    else if !it.visible && it.view.snap then some i
    else firstSnapIndex items rest false

/-- The first snap view of `indexes` for a sash drag: shown ones first, then hidden ones. -/
def findFirstSnapIndex (items : List Item) (indexes : List Nat) : Option Nat :=
  (firstSnapIndex items indexes true).orElse fun _ => firstSnapIndex items indexes false

/-- A sash drag in progress (Code-OSS `ISashDragState`): the sash after view `index`, the sizes at
the drag's start, the bounds of the delta, the snap views on either side. -/
structure Drag where
  /-- The sash is after this view. -/
  index : Nat
  /-- The sizes when the drag started. -/
  sizes : List Nat
  /-- The smallest delta. -/
  minDelta : Int
  /-- The largest delta (`none`: unbounded). -/
  maxDelta : Option Int
  /-- The snap view before the sash. -/
  snapBefore : Option Snap
  /-- The snap view after the sash. -/
  snapAfter : Option Snap
deriving Repr, BEq, Inhabited

/-- Code-OSS `onSashStart` (without Alt): the drag of the sash after view `index`. -/
def dragStart (sv : SplitView) (index : Nat) : Drag :=
  let n := sv.items.length
  let it := itemAt sv.items
  let sz (i : Nat) : Int := (it i).size
  let up := (List.range (index + 1)).reverse
  let down := List.range' (index + 1) (n - (index + 1))
  let minDeltaUp : Int := (up.map fun i => ((it i).minimum : Int) - sz i).sum
  let maxDeltaUp := sumOpt (up.map fun i => (it i).view.maximumSize.map fun m => (m : Int) - sz i)
  let maxDeltaDown : Option Int :=
    if down.isEmpty then none else some (down.map fun i => sz i - ((it i).minimum : Int)).sum
  let minDeltaDown : Option Int :=
    if down.isEmpty then none
    else sumOpt (down.map fun i => (it i).view.maximumSize.map fun m => sz i - m)
  let minDelta := maxOpt minDeltaUp [minDeltaDown]
  let maxDelta := minOpt [maxDeltaDown, maxDeltaUp]
  let half (i : Nat) : Int := ((it i).view.minimumSize / 2 : Nat)
  let snapBefore := (findFirstSnapIndex sv.items up).map fun i =>
    { index := i, size := (it i).size,
      limitDelta := some (if (it i).visible then minDelta - half i else minDelta + half i) }
  let snapAfter := (findFirstSnapIndex sv.items down).map fun i =>
    { index := i, size := (it i).size,
      limitDelta := maxDelta.map fun m => if (it i).visible then m + half i else m - half i }
  { index, sizes := sv.sizes, minDelta, maxDelta, snapBefore, snapAfter }

/-- Code-OSS `onSashChange`: the sash moved `delta` from where the drag started. -/
def dragTo (sv : SplitView) (d : Drag) (delta : Int) : SplitView :=
  let (items, _) := resizeSnap sv.items d.index delta d.sizes [] [] (some d.minDelta) d.maxDelta
    d.snapBefore d.snapAfter
  { sv with items }.distributeEmptySpace

/-- Code-OSS `onSashEnd`: the drag is over; save the proportions. -/
def dragEnd (sv : SplitView) : SplitView := sv.saveProportions

/-! The workbench part table (Code-OSS `layout.ts` and the parts; VSCODE-PARITY §1.3). -/
namespace Part

/-- The side bar's minimum width (`sidebarPart.ts`). -/
def sideBarMin : Nat := 170

/-- The editor's minimum width and height (`DEFAULT_EDITOR_MIN_DIMENSIONS`, 220 × 70). -/
def editorMinW : Nat := 220

/-- The editor's minimum height (`DEFAULT_EDITOR_MIN_DIMENSIONS`). -/
def editorMinH : Nat := 70

/-- The infoview's minimum width (as VS Code's secondary side bar, `auxiliaryBarPart.ts`). -/
def infoviewMin : Nat := 170

/-- The panel's minimum height (`panelPart.ts`). -/
def panelMinH : Nat := 77

/-- The activity bar: fixed at `w`, priority Normal. -/
def activityBar (w : Nat) : View := { minimumSize := w, maximumSize := some w }

/-- The side bar: Low, at least 170, snaps. -/
def sideBar : View := { minimumSize := sideBarMin, priority := .low, snap := true }

/-- The editor part across: High, at least 220 (or `groupsMin`, the minimum of its groups' split
view, when larger: a nested split view's minimum is the sum of its views'). -/
def editorW (groupsMin : Nat := 0) : View :=
  { minimumSize := max editorMinW groupsMin, priority := .high }

/-- The infoview: Low, at least 170. -/
def infoview : View := { minimumSize := infoviewMin, priority := .low }

/-- The editor part in the editor column: High, at least 70 high. -/
def editorH : View := { minimumSize := editorMinH, priority := .high }

/-- The panel: Normal, at least 77 high. -/
def panel : View := { minimumSize := panelMinH }

/-- An editor group across, in the proportional split of the editor part: at least 220. -/
def editorGroup : View := { minimumSize := editorMinW }

end Part

/-- A fixed view of `w`, shown or not (an activity bar, a gap; a terminal side bar). -/
def fixedItem (w : Nat) (shown : Bool := true) : Item :=
  if shown then { view := Part.activityBar w, size := w }
  else { view := Part.activityBar w, visible := false, cachedSize := some w }

/-- A view of `size`, or hidden with `size` as the size it comes back at. -/
def item (v : View) (size : Nat) (shown : Bool) : Item :=
  if shown then { view := v, size } else { view := v, visible := false, cachedSize := some size }

end SplitView

end Ideil.UI
