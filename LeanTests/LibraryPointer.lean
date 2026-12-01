/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Loop
import LeanTests.Library
import LeanTests.PixelChrome

/-!
# The pointer over the Library page

The pointing hand over the Library page's buttons, as over the Welcome page's links, in the cells
and with pixel chrome (the drawn button's point maps to the button's cells); the arrow beside them.
-/

namespace LeanTests.LibraryPointer

open LeanTests.Support (Check)
open Ideil.UI

/-- The checks (see the module docstring). -/
def run (check : Check) : IO Unit := do
  let (items, _) ← LeanTests.Library.shipped
  let mil := (items.find? (·.id == "mil")).getD default
  let milIdx := (items.findIdx? (·.id == "mil")).getD 0
  let (s, _) := LeanTests.Library.page items
  let l := layout s
  let a := Library.area l
  let hit := (List.range a.h).findSome? fun r =>
    match Library.rowAt s l (a.y + r) with
    | some (.item j) =>
      if j == milIdx then
        (Library.buttonCells s.library mil a)[0]?.map fun (_, x, _) => (x + 1, a.y + r)
      else none
    | _ => none
  match hit with
  | some (x, y) =>
    check "library pointer: a hand over Get, the arrow on the item's title"
      (IdeilGui.shapeAt s x y == .pointingHand && IdeilGui.shapeAt s (a.x + 2) y == .default)
      s!"{repr (IdeilGui.shapeAt s x y)}"
  | none => check "library pointer: Get is on screen" false ""
  -- with pixel chrome: the button's drawn rectangle (its named target) maps to its cells
  let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  let (gp, _) := LeanTests.Library.page items
  let g : State := { g with docs := gp.docs, active := gp.active, library := gp.library }
  let tgt := (PxTargets.targets g).find? (·.1 == "library:mil:Get")
  match tgt with
  | some (_, r) =>
    let cell := (VM.Hit.Map.of g).cellAt? (r.x + r.w / 2) (r.y + r.h / 2) true
    check "library pointer: with pixel chrome, a hand over the drawn Get button"
      (cell.any fun (c, rw) => IdeilGui.shapeAt g c rw == .pointingHand) s!"{cell}"
  | none =>
    let names := ((PxTargets.targets g).map (·.1)).filter (·.startsWith "library")
    check "library pointer: the pixel page names its Get button" false s!"{names}"

end LeanTests.LibraryPointer
