/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.OutlineSash

/-!
# Pane edges move monotonically while the window is resized

While the user drags the window's bottom edge, every pane edge either stays or follows the edge by
points: the OUTLINE section's header in the side bar (at its automatic height and at a height its
sash set), the tree's view above it, the panel's top, the status bar, the side bar's and the editor
card's bottoms. Rows that no longer fit are clipped, never snapped: an edge that jumps back by a row
while the window grows is the sawtooth these checks catch. They lay the window out at every point of
height from 560 to 1300 and require each edge's y never to go back.
-/

namespace LeanTests.ResizeMonotonic

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The edges of `s`'s layout that a vertical resize may move, by name, in points from the window's
top. -/
def edges (s : State) : Array (String × Nat) := Id.run do
  let l := layout s
  let some p := l.px | return #[]
  let hdr := PxSide.headerFlags s l
  let mut out : Array (String × Nat) := #[
    ("side bar bottom", p.sidebar.y + p.sidebar.h), ("editor bottom", p.editor.y + p.editor.h),
    ("status bar top", p.status.y)]
  if !p.panel.isEmpty then out := out.push ("panel top", p.panel.y)
  if let some r := PxSide.outlineSash? s l p hdr then out := out.push ("outline header", r.y + 2)
  let tv := PxSide.treeRect p hdr (PxSide.treeRows s l) (PxSide.treeTail s l p hdr)
  return out.push ("tree view bottom", tv.y + tv.h)

/-- The first place where an edge of the sweep went back while the window grew one point at a
time: `(edge, height, y before, y after)`; `none` when every edge only stayed or moved down. -/
def firstBack (mk : Nat → State) (h0 h1 : Nat) : Option (String × Nat × Nat × Nat) := Id.run do
  let mut prev := edges (mk h0)
  for h in [h0 + 1:h1 + 1] do
    let cur := edges (mk h)
    for (n, y) in cur do
      if let some (_, y0) := prev.find? (·.1 == n) then
        if y < y0 then return some (n, h, y0, y)
    prev := cur
  return none

/-- The panel open on a state (the build output's panel, as Toggle Panel shows it). -/
def withPanel (s : State) : State := { s with build := { s.build with visible := true } }

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let cases : List (String × (Nat → State)) := [
    ("the OUTLINE section at its automatic height, many symbols", fun h => OutlineSash.state h 40),
    ("the OUTLINE section at its automatic height, three symbols", fun h => OutlineSash.state h 3),
    ("the OUTLINE section's height set by its sash",
      fun h =>
        let s := OutlineSash.state h 40
        { s with prefs := { s.prefs with outlinePt := 157 } }),
    ("the panel open", fun h => withPanel (OutlineSash.state h 40))]
  for (name, mk) in cases do
    let r := firstBack mk 560 1300
    check s!"resize monotonic: {name}: every edge stays or follows the window's bottom"
      r.isNone (match r with
        | some (n, h, a, b) => s!"{n} at {h} pt: {a} -> {b}"
        | none => "")
  -- the sweep sees the edges it is about
  let names := (edges (OutlineSash.state 800 40)).map (·.1)
  check "resize monotonic: the sweep follows the OUTLINE header and the tree's view"
    (names.contains "outline header" && names.contains "tree view bottom") s!"{names}"
  check "resize monotonic: the sweep follows the panel's top"
    ((edges (withPanel (OutlineSash.state 800 40))).any (·.1 == "panel top")) ""

end LeanTests.ResizeMonotonic
