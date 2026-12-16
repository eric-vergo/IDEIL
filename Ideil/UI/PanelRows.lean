/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.UI.State.Layout
import Ideil.UI.State.Problems
import Ideil.UI.Panel
import Ideil.UI.Search

/-!
# The shown rows of the panel lists

In the GUI, the list tabs of the panel (`PxPanel`, `PxPanelList`) show a window of rows. On Search
and References, a file head is over its matches. On Problems, Sorries and Audit, there is one row
for each item.

The rows and the first row of the window are in this module, below the reducer, because the wheel
moves over them. With pixel chrome, a list scrolls by points over its rows, as the lists of VS Code
do. `PanelState.listView` holds the first shown row and the points of that row scrolled out above
the list. The first item of the cell list follows. The press and Enter keep their cell rules.

## Main definitions

* `PxPanel.header`, `PxPanel.bodyRect`: the header and the body of the panel card, in points.
* `DRow`, `drows`, `itemCount`, `isList`: the shown rows of the shown tab.
* `windowStart`, `problemStart`: the first shown row of a window of `n` rows.
* `State.panelWheelPt`: the wheel by points.
* `State.panelViewNorm`: the view of the wheel brought back inside the shown list
  (`State.prepareFrame`).
* `State.panelSelect`: a selection that keeps the view of the wheel when its row is drawn.
-/

namespace Ideil.UI.PxPanel

/-- The header's rectangle (35 points under the panel card's top border). -/
def header (p : PxLayout) : PxRect :=
    ⟨p.panel.x + 1, p.panel.y + 1, p.panel.w - min p.panel.w 2, VsM.paneTitleH⟩

/-- The body under the header (points). -/
def bodyRect (p : PxLayout) : PxRect :=
  let h := header p
  let y := h.y + h.h
  let bot := p.panel.y + p.panel.h - min (p.panel.y + p.panel.h) 1
  ⟨h.x, y, h.w, bot - min bot y⟩

end Ideil.UI.PxPanel

namespace Ideil.UI.PxPanelList

/-- A drawn row: a file head (path, its matches) or an item (its index in the tab's list). -/
inductive DRow
  /-- A file head: its path, its number of matches `n` and the index `first` of its first match. -/
  | file (path : System.FilePath) (n first : Nat)
  /-- An item of the tab's list, by index `i`. -/
  | item (i : Nat)
  /-- The row after the hits of a truncated search. `n` is its index in the list. -/
  | more (n : Nat)
deriving Inhabited, BEq

/-- The items of the tab as shown rows (files grouped for Search and References). -/
def drows (s : State) : Array DRow := Id.run do
  let pn := s.panel
  let paths : Array System.FilePath := match pn.tab with
    | .search => pn.search.hits.map (·.path)
    | .references => pn.refs.map (·.path)
    | .sorries => pn.sorryRows.map fun _ => ""
    | .audit => pn.auditRows.map fun _ => ""
    | _ => #[]
  let grouped := pn.tab == .search || pn.tab == .references
  -- a collapsed file shows its row only (the selection's file stays open: VS Code
  -- reveals it)
  let selPath := (pn.listPos.map (·.1)).bind (paths[·]?)
  -- `runs[i]`: how many rows from `i` on share its path (one pass from the end: a 20,000-hit
  -- search is drawn every frame while it runs)
  let same (i j : Nat) := paths[i]! == paths[j]! &&
    (pn.tab != .search || pn.search.hits[i]!.tabs[0]? == pn.search.hits[j]!.tabs[0]?)
  let mut runs : Array Nat := Array.replicate paths.size 1
  for k in [0:paths.size] do
    let i := paths.size - 1 - k
    if i + 1 < paths.size && same (i + 1) i then runs := runs.set! i (runs[i + 1]! + 1)
  let mut out := #[]
  for i in [0:paths.size] do
    if grouped && (i == 0 || !same (i - 1) i) then
      out := out.push (.file paths[i]! runs[i]! i)
    if grouped && s.listCollapsed.contains paths[i]! && selPath != some paths[i]! then continue
    out := out.push (.item i)
  if pn.tab == .search then
    for i in [0:Search.noticeCount pn.search] do out := out.push (.more (paths.size + i))
  return out

/-- The number of items in the list of the current panel tab. A truncated search counts one more
item. A tab without a list gives 0. -/
def itemCount (s : State) : Nat := match s.panel.tab with
  | .search => s.panel.search.hits.size + Search.noticeCount s.panel.search
  | .references =>
    s.panel.refs.size | .sorries => s.panel.sorryRows.size | .audit => s.panel.auditRows.size
  | _ => 0

/-- True if the current panel tab is drawn as a list. These tabs are lists:

* Search, when it has a hit, also when it runs;
* References, Sorries and Audit. -/
def isList (s : State) : Bool :=
  [PanelTab.search, .references, .sorries, .audit].contains s.panel.tab &&
    !(s.panel.tab == .search && s.panel.search.running.isSome && s.panel.search.hits.isEmpty)

/-- The item that a shown row stands for. -/
def DRow.item? : DRow → Option Nat
  | .file _ _ f => some f | .item i => some i | .more n => some n

/-- The view that the wheel set on the shown tab (`PanelState.listView`): its first shown row, and
the points of that row scrolled out. The value is `none` after a change of the selection, or on
another tab. -/
def view? (s : State) : Option (Nat × Nat) :=
  if !s.panel.listWheel || s.pxGeom.isNone then none else
  match s.panel.listView with
  | some (t, st, sub) => if t == s.panel.tab then some (st, sub) else none
  | none => none

/-- The first shown row of a window of `n` rows over `ds`. This is the row of the wheel (`view?`).
Otherwise, it is the item of the cell scroll (its file row when it is the first item of the file).
The row moves on to hold the selection, unless the wheel moved the view last
(`PanelState.listWheel`). -/
def windowStart (s : State) (n : Nat) (ds : Array DRow) : Nat :=
  match view? s with
  | some (st, _) => min st (ds.size - min ds.size n)
  | none =>
  let (sel, sc) := s.panel.listPos.getD (0, 0)
  let at_ (i : Nat) : Nat := (ds.findIdx? (· == .item i)).getD ((ds.findIdx? (· == .more i)).getD 0)
  let st0 := at_ sc
  let st0 := if st0 > 0 && (ds[st0 - 1]? matches some (.file ..)) then st0 - 1 else st0
  let sd := at_ sel
  -- after the wheel the view is the wheel's, wherever the selection is
  if sd ≥ st0 + n && !s.panel.listWheel then sd + 1 - n else st0

/-- The first problem that a window of `n` rows shows. This is the problem of the wheel (`view?`),
otherwise the problem of the cell scroll. It moves on to hold the selection, unless the wheel moved
the view last. -/
def problemStart (s : State) (n : Nat) : Nat :=
  match view? s with
  | some (st, _) => min st (s.problems.size - min s.problems.size n)
  | none =>
  let (sel, sc) := s.panel.listPos.getD (0, 0)
  if s.panel.listWheel then sc else max sc (sel + 1 - min (sel + 1) n)

/-- The points of the first row of the window scrolled out above the list (from the wheel, `view?`).
The value is 0 at rest. -/
def viewSub (s : State) : Nat := ((view? s).map (·.2)).getD 0

end Ideil.UI.PxPanelList

namespace Ideil.UI.State

open PxPanelList in
/-- The wheel over a list tab with pixel chrome. The window of `n` rows of 22 points moves by `d`
points over the shown rows of the tab (`RowScroll.move`). It stays between the top and the first row
of the last window. With `view`, the height of the body in points, the last row is at its bottom.
The first item of the cell list follows (the item of the first shown row). The selection stays where
it is. -/
def panelWheelPt (s : State) (d : Int) (n : Nat) (view : Nat := 0) : PanelState :=
  let pn := s.panel
  let probs := pn.tab == .problems
  let ds := if probs then #[] else drows s
  let total := if probs then s.problems.size else ds.size
  let n := max n 1
  let (st, sub) := match view? s with
    | some v => v
    | none => (if probs then problemStart s n else windowStart s n ds, 0)
  -- the deepest position: the last row at the bottom of a body `view` points high (VS Code's
  -- lists), else the first row of the last window
  let (mx, mxSub) := if view > 0 then RowScroll.maxOf (fun _ => VsM.rowH) total view
    else (total - min total n, 0)
  let (st, sub) := RowScroll.move (fun _ => VsM.rowH) mx st sub d mxSub
  let sc := if probs then st else ((ds[st]?.bind DRow.item?).getD 0)
  let pn := { pn with listWheel := true, listView := some (pn.tab, st, sub) }
  pn.withListScroll sc

open PxPanelList in
/-- Moves the selection of the list tab to item `k` (of `n`, in a body of `body` cell rows).

Only the selection moves, and the list stays where it is drawn, when these two conditions are true:

* there is a view of the wheel (`view?`);
* the row of the item is drawn in it. With `part` (a press, which can also be on the row of the file
  of the item), any part of the row is sufficient. Otherwise (a key), the whole row must be drawn.

This is how the lists of VS Code keep their scroll position when a row in view is selected.
Otherwise, `PanelState.select` moves the window to hold the item, and removes the view. -/
def panelSelect (s : State) (k n body : Nat) (part : Bool := true) : PanelState :=
  match view? s, (layout s).px with
  | some (st, sub), some p =>
    let viewH : Int := (PxPanel.bodyRect p).h
    let k' := min k (n - 1)
    -- the item's rows: its own and, for a press, its file's row (a press there selects the file's
    -- first item)
    let ds := if s.panel.tab == .problems then #[] else drows s
    let rows : List Nat := if s.panel.tab == .problems then [k'] else
      (List.range ds.size).filter fun d => match ds[d]? with
        | some (.item i) | some (.more i) => i == k'
        | some (.file _ _ f) => part && f == k'
        | none => false
    let h : Int := VsM.rowH
    let drawn := rows.any fun d =>
      let top : Int := (Int.ofNat d - st) * h - sub
      if part then top + h > 0 && top < viewH else top ≥ 0 && top + h ≤ viewH
    if drawn then s.panel.setSel k n else s.panel.select k n body
  | _, _ => s.panel.select k n body

open PxPanelList in
/-- The view of the wheel on the shown list tab (`PxPanelList.view?`), in its normal form for the
current list:

* The view stays between the top and the deepest position of the body, with the last row at its
  bottom (`RowScroll.maxOf`).
* The cell scroll of the tab is at the item of its first row. Thus the drawn rows and the rows that
  a press selects (`PxPanel.cellAt?`, the cell list from the cell scroll) are the same.

A list that becomes shorter under a scrolled view (problems fixed, references answered again) is
shown from a whole row. A list that only grows keeps its view. The value is `s` itself when there is
no such view, or when nothing changes. This function runs before each frame (`State.prepareFrame`).
-/
def panelViewNorm (s : State) : State :=
  match view? s with
  | none => s
  | some (st, sub) =>
  match (layout s).px with
  | none => s
  | some p =>
  let view := (PxPanel.bodyRect p).h
  if view == 0 then s else
  let pn := s.panel
  let probs := pn.tab == .problems
  let ds := if probs then #[] else drows s
  let total := if probs then s.problems.size else ds.size
  let (mx, mxSub) := RowScroll.maxOf (fun _ => VsM.rowH) total view
  let (st', sub') := RowScroll.move (fun _ => VsM.rowH) mx st sub 0 mxSub
  let sc := if probs then st' else ((ds[st']?.bind DRow.item?).getD 0)
  if st' == st && sub' == sub && (pn.listPos.map (·.2)) == some sc then s else
  { s with panel := { pn with listView := some (pn.tab, st', sub') }.withListScroll sc }

end Ideil.UI.State
