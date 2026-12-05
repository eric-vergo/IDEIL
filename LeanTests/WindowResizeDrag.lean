/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import LeanTests.PixelChrome
import LeanTests.Support.Events
import LeanTests.Support.Check
import LeanTests.Support.Timing

/-!
# Window resizing: the title row's drag area and the frame's cell writes

Run from `LeanTests/Gui.lean`'s `main` (`docs/design/live-resize.md`). Where a press resizes
the window is AppKit's decision (its resize margin, which the title row's monitor now leaves to
it: `c/ideil_gui_titlebar.m`, checked with real AppKit by `tests/gui/live_resize_check.sh`); the
Lean
side's part is the rectangles of the title row's controls (`PxTitle.noDrag`), everywhere else on
the row a press moves the window. Checked here:

1. at 1440 × 900, 1000 × 700 and the minimum 640 × 420 points the no-drag rectangles lie inside
   the title row and the window, and leave a stretch of the row free to grab the window by;
2. `Screen.set` writes in place: a row filled cell by cell equals that row of the cell, the other
   rows are untouched, a wide glyph's halves are still kept together, and filling an 800 × 300
   grid cell by cell costs linear time (a shared row was copied on every write: quadratic; 400 ×
   150 took 40 ms of CPU that way, under 10 ms now).
-/

namespace WindowResizeDrag

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The widest stretch of `[from, to)` that no `(x, w)` span covers. -/
def widestGap (spans : Array (Nat × Nat)) (from_ to : Nat) : Nat := Id.run do
  let s := spans.qsort (·.1 < ·.1)
  let mut at_ := from_
  let mut best := 0
  for (x, w) in s do
    if x > at_ then best := max best (min x to - at_)
    at_ := max at_ (x + w)
  return max best (to - min to at_)

/-- The no-drag rectangles of a window `w × h` points with the traffic lights' inset, as
`(x, y, w, h)`. -/
def noDragAt (w h : Nat) : Array (Nat × Nat × Nat × Nat) := Id.run do
  let s := PixelChrome.guiDocs w h #["/w/a.lean", "/w/b.lean"]
  let g := s.pxGeom.get!
  let s := { s with pxGeom := some { g with titleInset := 80 } }
  let a := PxTitle.noDrag s
  let mut out := #[]
  for i in [0:a.size / 4] do
    out := out.push (a[4 * i]!, a[4 * i + 1]!, a[4 * i + 2]!, a[4 * i + 3]!)
  return out

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- 1. the title row's controls
  for (w, h) in [(1440, 900), (1000, 700), (640, 420)] do
    let rs := noDragAt w h
    check s!"title: the no-drag rectangles lie in the title row and the window ({w} × {h})"
      (!rs.isEmpty && rs.all fun (x, y, rw, rh) => y + rh ≤ 32 && x + rw ≤ w) s!"{rs}"
    let gap := widestGap (rs.map fun (x, _, rw, _) => (x, rw)) 80 w
    check s!"title: a stretch of the row is free to move the window by ({w} × {h}: {gap} pt)"
      (gap ≥ 48) s!"{rs}"
  -- 2. Screen.set in place
  let cell : Cell := { ch := 'x', style := { bold := true } }
  let s0 := Screen.blank 20 3
  let s1 := (List.range 20).foldl (fun s c => s.set 1 c cell) s0
  check "Screen.set: a row filled cell by cell is that row of the cell, the others untouched"
    (s1.cells[1]! == Array.replicate 20 cell && s1.cells[0]! == s0.cells[0]! &&
      s1.cells[2]! == s0.cells[2]! && s0.cells[1]! == Array.replicate 20 Cell.blank) ""
  let wide := (Screen.blank 6 1).set 0 2 { ch := '世' } |>.set 0 3 { ch := ' ', cont := true }
  let over := wide.set 0 2 { ch := 'a' }
  check "Screen.set: overwriting a wide glyph's first half still blanks its continuation"
    (over.get 0 2 == { ch := 'a' } && !(over.get 0 3).cont) s!"{repr (over.get 0 3)}"

/-- Filling an 800 × 300 grid cell by cell costs linear time (CPU time): a timing unit, the timing
stage of `scripts/qa.sh` runs it. -/
def fillTiming (check : Check) : IO Unit := do
  let cell : Cell := { ch := 'x', style := { bold := true } }
  let (big, cpu, _) ← LeanTests.Support.timed do
    let mut s := Screen.blank 800 300
    for r in [0:300] do s := s.fill r 0 800 cell
    return s
  LeanTests.Support.boundCheck check
      "Screen.fill: an 800 × 300 grid filled cell by cell in linear time" cpu (.ofMs 60)
    "CPU time" (strict := true)
  check "Screen.fill: the last cell of the 800 × 300 grid is filled" (big.get 299 799 == cell) ""

end WindowResizeDrag
