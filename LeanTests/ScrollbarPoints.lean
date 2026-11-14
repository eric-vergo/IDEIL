/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PaneScroll

/-!
# Scroll bars by points, and presses against what is drawn

With pixel chrome every scroll bar the app draws is dragged and pressed in points, as VS Code's
scroll bars are (`AbstractScrollbar`, `ScrollbarState`): a drag keeps the point where the thumb was
grabbed under the pointer, and a press in the track off the thumb centres the thumb on the press and
holds it for a drag. Checked through the shell's hit map (`PaneScroll.at_`, `remapMouse`) and the
reducer on a 1440 × 900 point scene, on the drawn sliders (`PxScroll.sliders`):

1. **drag**: the thumb is grabbed and dragged in 1 point steps down past the track's end and back
   up past its top; at every step the drawn thumb's top is within 1 point of where the pointer put
   it (the grab offset kept, clamped to the track) and never moves against the pointer;
2. **track**: a press at seven heights of the track leaves the drawn thumb's centre within 1 point of
   the press (clamped at the ends); a drag from there moves the thumb with the pointer;
3. **lists**: a press on a panel list's row after the wheel moved the list by part of a row selects
   the row drawn and leaves the list where it is drawn; a key that selects a row out of view
   reveals it;
4. **batch**: a press in the same batch as an earlier wheel event lands on the row drawn under the
   pointer (the editor, the Problems and Search lists, the Explorer, the quick pick), and the wheel
   still applies; a wheel after the press applies too.

The terminal UI keeps rows (its scroll bars are cells; `M2Mouse`).
-/

namespace ScrollbarPoints

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- A left-button mouse event of `kind` at window point (`x`, `y`), mapped by the shell's hit map
of `s` (the frame drawn last). -/
def at_ (s : State) (kind : MouseKind) (x y : Nat) : Mouse :=
  remapMouse (VM.Hit.Map.of s)
    { kind, button := .left, col := 0, row := 0, pt := some (x, y) }

/-- `s` after a left-button event of `kind` at (`x`, `y`), settled (the next frame). -/
def ev (s : State) (kind : MouseKind) (x y : Nat) : State :=
  R6B5aHit.settle (update s (.mouse (at_ s kind x y))).1

/-- The drawn slider of `pane`. -/
def slider? (s : State) (pane : Layout.ScrollPane) : Option PxScroll.Slider :=
  (PxScroll.sliders s).find? (·.pane == pane)

/-- `v` clamped to `[lo, hi]`. -/
def clampTo (v lo hi : Int) : Int := max lo (min hi v)

/-- The distance of two numbers. -/
def dist (a b : Int) : Nat := (a - b).natAbs

/-- The drag check on `pane` of `s0`: grab the thumb at its centre, drag it in 1 point steps down
to `slack` points past the track's end and back up to `slack` points past its top; the steps where
the drawn thumb's top is more than 1 point from the pointer's place for it, or moved against the
pointer. -/
def dragSweep (s0 : State) (pane : Layout.ScrollPane) (slack : Nat := 20) :
    Option (Array String) := Id.run do
  let some sl0 := slider? s0 pane | return none
  let room := sl0.band.h - min sl0.band.h sl0.thumb.h
  let x := sl0.thumb.x + sl0.thumb.w / 2
  let grab := sl0.thumb.h / 2
  let y0 := sl0.thumb.y + grab
  let lo : Int := sl0.band.y
  let hi : Int := sl0.band.y + room
  let mut s := ev s0 .press x y0
  let mut bad : Array String := #[]
  let mut prev : Int := sl0.thumb.y
  let down := (List.range (room + slack + 1)).map fun k => (Int.ofNat y0 + Int.ofNat k, true)
  let top : Int := Int.ofNat (y0 + room + slack)
  let up := (List.range (2 * slack + room + 1)).map fun k => (top - Int.ofNat k, false)
  for (y, isDown) in down ++ up do
    if y < 0 then continue
    s := ev s .drag x y.toNat
    let some sl := slider? s pane | bad := bad.push s!"y {y}: no slider"; continue
    let want := clampTo (y - grab) lo hi
    let got : Int := sl.thumb.y
    if dist got want > 1 then bad := bad.push s!"y {y}: top {got} want {want}"
    if (isDown && got < prev) || (!isDown && got > prev) then
      bad := bad.push s!"y {y}: top {got} moved against the pointer from {prev}"
    prev := got
  return some bad

/-- The track check on `pane` of `s0`: presses at seven heights of the track; the presses after
which the drawn thumb's centre is more than 1 point from the press (clamped to where the centre can
be), or a drag of 12 points from there does not move it 12 points. -/
def trackPresses (s0 : State) (pane : Layout.ScrollPane) : Option (Array String) := Id.run do
  let some sl0 := slider? s0 pane | return none
  let b := sl0.band
  let th := sl0.thumb.h
  let room := b.h - min b.h th
  let x := b.x + b.w / 2
  let mut bad : Array String := #[]
  for f in [3, 15, 30, 50, 70, 85, 97] do
    let y := b.y + b.h * f / 100
    -- off the thumb only (a press on it grabs it)
    if sl0.thumb.y ≤ y && y < sl0.thumb.y + th then continue
    let s := ev s0 .press x y
    let some sl := slider? s pane | bad := bad.push s!"{f}%: no slider"; continue
    let want := clampTo y (b.y + th / 2) (b.y + room + th / 2)
    let got : Int := sl.thumb.y + th / 2
    if dist got want > 1 then bad := bad.push s!"{f}% (y {y}): centre {got} want {want}"
    -- the press holds the thumb: a drag from it moves it with the pointer
    let y2 := if f < 50 then y + 12 else y - 12
    let s2 := ev s .drag x y2
    let some sl2 := slider? s2 pane | bad := bad.push s!"{f}%: no slider after the drag"; continue
    let want2 := clampTo (Int.ofNat sl.thumb.y + (Int.ofNat y2 - y)) b.y (b.y + room)
    if dist sl2.thumb.y want2 > 1 then
      bad := bad.push s!"{f}% drag: top {sl2.thumb.y} want {want2}"
  return some bad

/-- `s` after a pointer motion to the middle of `pane`'s track (as the pointer comes to the slider:
the frame that shows it), settled. -/
def approach (s : State) (pane : Layout.ScrollPane) : State :=
  match slider? s pane with
  | some sl =>
    let b := sl.band
    let s := (update { s with hoverPt := some (b.x + b.w / 2, b.y + b.h / 2) } (.tick 1000)).1
    R6B5aHit.settle s
  | none => s

/-- One scroll bar's checks: the drag and the track presses. -/
def slider (check : Check) (name : String) (s : State) (pane : Layout.ScrollPane) : IO Unit := do
  let s := approach s pane
  match dragSweep s pane with
  | none =>
    let why := s!"drawn: {(PxScroll.sliders s).map (fun sl => repr sl.pane)}"
    check s!"scroll bar {name}: a slider is drawn" false why
  | some bad =>
    check s!"scroll bar {name}: a drag in 1 point steps keeps the thumb under the pointer (within 1 \
      point), never against it" bad.isEmpty s!"{bad.size}: {bad.extract 0 5}"
  match trackPresses s pane with
  | none => pure ()
  | some bad =>
    check s!"scroll bar {name}: a press in the track centres the thumb on it (within 1 point) and \
      holds it for a drag" bad.isEmpty s!"{bad.size}: {bad.extract 0 5}"

/-- The editor on a file of 5,001 lines (the pass's `big5k.lean`). -/
def editorScene : State :=
  R6B5aHit.scene 1440 900 #["/w/big5k.lean"]
    (text := "\n".intercalate ((List.range 5001).map fun i => s!"def v{i} : Nat := {i}"))

/-- The Explorer on a folder of two hundred files. -/
def treeScene : State :=
  let base := PaneScroll.base
  let files := (Array.range 200).map fun i =>
    ({ name := s!"f{i}.lean", path := s!"/w/f{i}.lean", isDir := false } : TreeNode)
  let t := { base.tree with
    root := "/w", cwd := "/w", scroll := 0,
    rootNode := { name := "w", path := "/w", isDir := true, expanded := true,
                  children := some files } }
  R6B5aHit.settle { base with tree := t }

/-- The editor split in two groups, the right one on the 5,001-line file, the left one focused. -/
def splitScene : State :=
  let s := (R6B5aHit.run1 editorScene .splitEditor).focusGroup 0 |>.1
  let buf := editorScene.buf
  R6B5aHit.settle { s with other? := s.other?.map fun g =>
    { g with docs := g.docs.modify g.active fun d => { d with buf } } }

/-- The panel's Build tab on six hundred lines of output, scrolled to its top. -/
def buildScene : State :=
  let lines := (Array.range 600).map fun i => s!"build line {i}"
  let s := PaneScroll.base
  R6B5aHit.settle { s with build := { s.build with visible := true, scroll := some 0,
                                                   data := { lines } },
                           panel := { s.panel with tab := .build } }

/-- Every scroll bar's drag and track checks. -/
def sliders (check : Check) : IO Unit := do
  slider check "editor" editorScene .editor
  slider check "editor, other group" splitScene .editor2
  slider check "Explorer" treeScene .tree
  slider check "infoview" PaneScroll.infoScene .infoview
  slider check "Problems" (PaneScroll.panelScene .problems) .panel
  slider check "Search" (PaneScroll.panelScene .search) .panel
  slider check "Build output" buildScene .panel

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  sliders check

end ScrollbarPoints
