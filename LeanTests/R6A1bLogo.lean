/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import LeanTests.V3Chrome
import IdeilGui.Loop
import LeanTests.Support

/-!
# Welcome page logo mark

Checks of the logo mark on the Welcome page (`docs/decisions/WP6-A1b-logo-applied.md`), run from
`LeanTests/Gui.lean`'s `main`: with a logo the page has exactly one image op, the bundled
path, `PxWelcome.logoPt` square, left of the title, which moves right while every row keeps its
place; without one (or on a narrow page) no image and the title where it was; the op reaches the
backend (`IdeilGui.drawChrome`) and the shell's metrics carry the backend's `logoPath`.
-/

namespace R6A1bLogo

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

private def images (ops : Array ChromeOp) : Array ChromeOp := ops.filter (· matches .image ..)

private def titleX? (ops : Array ChromeOp) : Option Nat :=
  ops.findSome? fun | .text x _ "IDEiL" 26 _ _ _ => some x | _ => none

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let logo := "/b/IDEiL.app/Contents/Resources/logo.png"
  let welcome (w : Nat) (m : UiMetrics) : State :=
    (V3Chrome.guiDocs w 900 #[] (m := m)).openWelcome.1
  let s0 := welcome 1440 { icons := true }
  let s1 := welcome 1440 { icons := true, logo }
  let o0 := PxWelcome.ops s0
  let o1 := PxWelcome.ops s1
  check "A1b welcome: no logo → no image op, the title alone"
      ((images o0).isEmpty && (titleX? o0).isSome) s!"{o0.size}"
  match (PxWelcome.area? s1).map (PxWelcome.placed s1), images o1, titleX? o0, titleX? o1 with
  | some pls, #[.image p x y w h], some t0, some t1 =>
    let b := (pls.find? (·.row == .title)).map (·.box)
    check "A1b welcome: one image op, the bundled path, 64 points square, left of the title"
      (p == logo && w == PxWelcome.logoPt && h == PxWelcome.logoPt &&
          b.any (fun b => x + PxWelcome.logoPad == b.x && y + 5 == b.y)
        && x + w ≤ t1) s!"{p} {x} {y} {w} {h} title {t1}"
    check "A1b welcome: the title moves right by logoShift, the subtitle with it"
      (t1 == t0 + PxWelcome.logoShift &&
          o1.any (· matches .text _ _ "an IDE for Lean, in Lean" 15 _ _ _)
        && o1.any fun | .text x _ "an IDE for Lean, in Lean" 15 _ _ _ => x == t1 | _ => false)
        s!"{t0} {t1}"
    let p0 := ((PxWelcome.area? s0).map (PxWelcome.placed s0)).getD #[]
    check "A1b welcome: the rows keep their boxes (the cell rule under every row is unchanged)"
      (p0.map (·.box) == pls.map (·.box) && p0.size == pls.size) s!"{p0.size} {pls.size}"
    let cells := pls.filter (Welcome.selectable ·.row) |>.map fun pl =>
        PxWelcome.cellAt? s1 (pl.box.x + 10) (pl.box.y + 5)
    let cells0 := p0.filter (Welcome.selectable ·.row) |>.map fun pl =>
        PxWelcome.cellAt? s0 (pl.box.x + 10) (pl.box.y + 5)
    check "A1b welcome: a point on each row → the same cell with and without the logo"
        (cells == cells0 && !cells.isEmpty) s!"{cells}"
    let bg := o1.findIdx? (· matches .rect ..)
    let im := o1.findIdx? (· matches .image ..)
    check "A1b welcome: the image is drawn after the page's background"
        (bg.any fun i => im.any (i < ·)) s!"{bg} {im}"
  | _, ims, _, _ => check "A1b welcome: one image op and a title" false s!"{ims.size}"
  -- a narrow page keeps the title alone
  let sn := welcome 300 { icons := true, logo }
  let on := PxWelcome.ops sn
  check "A1b welcome: a page narrower than logoMinW shows no logo"
    ((PxWelcome.area? sn).isNone || ((images on).isEmpty && (titleX? on).isSome)) s!"{on.size}"
  -- the TUI page keeps its text (no chrome there, the product line in the cells)
  check "A1b welcome: the TUI's product line is text"
      (Welcome.productLine == "IDEiL — an IDE for Lean, in Lean") ""
  -- the op reaches the backend
  let r ← Stub.new 100 30
  IdeilGui.drawChrome (Stub.backend r) (.image logo 10 20 64 64)
  let log ← r.log.get
  check "A1b render: ChromeOp.image → the backend's drawImagePx"
      (log.contains s!"ui image 10 20 64 64 {logo}") s!"{log}"
  -- the shell's metrics carry the backend's logo path (empty: none)
  let m ← IdeilGui.uiMetricsOf { Stub.backend r with logoPath := pure logo }
  let m0 ← IdeilGui.uiMetricsOf (Stub.backend r)
  check "A1b shell: UiMetrics.logo = the backend's logoPath (default none)"
      (m.logo == logo && m0.logo == "") s!"{m.logo}"

end R6A1bLogo
