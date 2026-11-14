/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.SmoothScroll

/-!
# What is drawn, what a press hits and what is kept stay one view

Checks, through the reducer and the GUI shell's point events as a user drives them, that a view
changed under the user (a list that shrinks or is replaced, an ease in progress, a zoom) is drawn
in its normal form and that a press lands on what is drawn:

* `panelShrink`: the panel's lists (Problems, Search, References) after a wheel notch, when the list
  shrinks or a new one replaces it: the first row is drawn whole at the body's top, and a press on
  each drawn row selects and jumps to that row's item.
-/

namespace ViewConsistency

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The first text op of a painter's output: its top and its text. -/
def firstText (ops : Array ChromeOp) : Option (Nat × String) :=
  ops.findSome? fun | .text _ y t .. => some (y, t) | _ => none

/-- `n` problems, problem `i` on line `7 i`. -/
def diagsOf (n : Nat) : Array Diag := (Array.range n).map fun i =>
  { start := ⟨i * 7, 0⟩, stop := ⟨i * 7, 3⟩, severity := .error, message := s!"problem {i}" }

/-- The panel's lists after a notch, when the list under the view changes. -/
def panelShrink (check : Check) : IO Unit := do
  let s0 := PaneScroll.panelScene .problems
  let some p := (layout s0).px | check "view consistency: panel geometry" false ""; return
  let b := PxPanel.bodyRect p
  let x := b.x + 120
  -- Problems: a notch over 80 problems (2 rows and 6 points), then the problems shrink to 3
  let s1 := PaneScroll.wheel s0 x (b.y + 30)
  check "view consistency problems: a notch leaves a view part of a row down"
    ((PxPanelList.view? s1).any fun (_, sub) => sub > 0) s!"{PxPanelList.view? s1}"
  let s2 := R6B5aHit.settle (s1.modifyDoc fun d => { d with diagnostics := diagsOf 3 })
  let ops := PxPanel.problemOps s2 p
  check "view consistency problems: shrunk to 3, the first row is drawn whole at the body's top"
    (PxPanelList.viewSub s2 == 0 && PxPanelList.problemStart s2 (b.h / VsM.rowH) == 0 &&
      (firstText ops).any (·.1 ≥ b.y))
    s!"view {PxPanelList.view? s2}, first text {firstText ops}, body top {b.y}"
  let mut bad : Array String := #[]
  for k in [0:3] do
    let s3 := PaneScroll.press s2 x (b.y + k * VsM.rowH + VsM.rowH / 2)
    if s3.panel.probSel != k || s3.buf.cursor.line != k * 7 then
      bad := bad.push s!"row {k}: problem {s3.panel.probSel}, line {s3.buf.cursor.line}"
  check "view consistency problems: a press on each drawn row selects it and jumps to its line"
    bad.isEmpty s!"{bad}"
  -- scrolled to the end, the list shrinks by ten: drawn at the deepest position, no empty strip
  let s4 := PaneScroll.wheels s0 x (b.y + 30) 40
  let s5 := R6B5aHit.settle (s4.modifyDoc fun d => { d with diagnostics := diagsOf 70 })
  let (mx, mxSub) := RowScroll.maxOf (fun _ => VsM.rowH) 70 b.h
  check "view consistency problems: at the end, 80 shrunk to 70: the last row at the bottom"
    (PxPanelList.view? s5 == some (mx, mxSub) && s5.panel.probScroll == mx)
    s!"{PxPanelList.view? s5} want {(mx, mxSub)}, cell scroll {s5.panel.probScroll}"
  -- Search: two notches, then a new search (one hit, then many): shown from its top, whole
  let t0 := PaneScroll.panelScene .search
  let t1 := PaneScroll.wheels t0 x (b.y + 30) 2
  for q in ["v299 ", "v1"] do
    let id := t1.search.nextId
    let (t2, _) := t1.startSearch q
    let t3 := R6B5aHit.settle (update t2 (.app (.searchDone id #[] false))).1
    let ds := PxPanelList.drows t3
    let ops := PxPanelList.ops t3
    check s!"view consistency search: a new search ({q}) is drawn from its first row, whole"
      (PxPanelList.viewSub t3 == 0 && PxPanelList.windowStart t3 (b.h / VsM.rowH) ds == 0 &&
        ds.size > 0 && (firstText ops).any (·.1 ≥ b.y))
      s!"{ds.size} rows, view {PxPanelList.view? t3}, first text {firstText ops}"
  -- References: a scrolled list answered again is shown from its top
  let refs := (Array.range 40).map fun i => ((System.FilePath.mk "/w/a.lean"), (⟨i, 0⟩ : Pos), "r")
  let r0 := R6B5aHit.settle { t0 with panel := t0.panel.setReferences refs }
  let r1 := PaneScroll.wheels r0 x (b.y + 30) 2
  let r2 := R6B5aHit.settle { r1 with panel := r1.panel.setReferences (refs.extract 0 30) }
  check "view consistency references: answered again, the list is shown from its top"
    ((PxPanelList.view? r1).isSome && PxPanelList.viewSub r2 == 0 &&
      PxPanelList.windowStart r2 (b.h / VsM.rowH) (PxPanelList.drows r2) == 0)
    s!"{PxPanelList.view? r1} then {PxPanelList.view? r2}"

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  panelShrink check

end ViewConsistency
