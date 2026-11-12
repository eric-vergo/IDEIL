/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Screen
import Std.Data.HashMap
import Ideil.Core.Hex

/-!
# Rendered math: the GUI's bitmaps as the reducer sees them

Pure. The GUI renders a formula (KaTeX in an offscreen web view, `c/ideil_gui_math.m`) into a
bitmap kept by the backend under a **key**; the reducer keeps only what it needs for the layout:
per key whether the bitmap is on its way, its size in points, or KaTeX's error.

## Main definitions

* `MathImg.key`: a hash of everything that changes the pixels: the TeX, display or inline, the
  font size, the ink colour and the backing scale (so a theme change or a zoom asks for new
  bitmaps, and the old ones age out of the backend's LRU).
* `MathImg`: `pending` (asked at `since` ms), `ready w h` (points), `failed err` (`err = ""`: no
  renderer, the placeholder stays; otherwise the span shows its source with a squiggle).
* `MathReq`: one formula to render (`State.mathRequests` → `Backend.mathRender`).
* `MathResult`: one answer (`Backend.mathPoll` → `State.mathResults`); `lost`: the backend
  evicted it (it is asked for again).

## References

* `docs/decisions/WP6-M2-renderer.md`: the math renderer.
-/

namespace Ideil.UI

/-- What the reducer knows of one formula's bitmap. -/
inductive MathImg where
  /-- Asked for at `since` (ms, `State.nowMs`). -/
  | pending (since : Nat)
  /-- Drawn: `w × h` points. -/
  | ready (w h : Nat)
  /-- No bitmap: KaTeX's message (`""`: no renderer; the placeholder stays). -/
  | failed (err : String)
deriving Repr, BEq, Inhabited

/-- A formula to render. -/
structure MathReq where
  /-- The cache key (`MathImg.key`). -/
  key : String
  /-- The TeX source, without delimiters. -/
  tex : String
  /-- Display math (`true`) or inline. -/
  display : Bool
  /-- The font size in points (KaTeX's `1.21em` applies on top). -/
  sizePt : Nat
  /-- The ink colour (the backend resolves it to RGBA). -/
  color : Ideil.Term.Color
deriving Repr, BEq, Inhabited

/-- One answer of the renderer. -/
structure MathResult where
  /-- The cache key of the formula answered. -/
  key : String
  /-- Whether the bitmap was drawn. -/
  ok : Bool
  /-- The bitmap's width in points (rounded up). -/
  w : Nat := 0
  /-- The bitmap's height in points (rounded up). -/
  h : Nat := 0
  /-- KaTeX's message when not `ok` (`""`: no renderer). -/
  err : String := ""
  /-- The backend no longer has the bitmap: forget the key (asked again when shown). -/
  lost : Bool := false
deriving Repr, BEq, Inhabited

namespace MathImg

/-- 16 hex digits. -/
def hex16 (n : UInt64) : String :=
  Ideil.Core.Hex.hexLower n.toNat 16

/-- The cache key of a formula: a hash of the TeX, display or inline, the size, the colour and the
backing scale (percent). Stable across runs (`String.hash`). -/
def key (tex : String) (display : Bool) (sizePt : Nat) (color : Ideil.Term.Color) (scale : Nat) :
    String :=
  let h := hash s!"{tex}\u0000{display}\u0000{sizePt}\u0000{reprStr color}\u0000{scale}"
  s!"m{hex16 h}"

/-- A result line of the GUI backend (`key \t ok \t w \t h \t err`, `ok` 0 / 1 / 2 = lost). -/
def parseLine (l : String) : Option MathResult :=
  match l.splitOn "\t" with
  | key :: ok :: w :: h :: rest =>
    let err := "\t".intercalate rest
    some { key, ok := ok == "1", w := w.toNat?.getD 0, h := h.toNat?.getD 0, err,
           lost := ok == "2" }
  | _ => none

/-- Cells of `cellW` (points × 100) a bitmap `w` points wide takes (at least 1). -/
def cellsFor (w cellW : Nat) : Nat := max 1 ((w * 100 + cellW - 1) / max cellW 1)

/-- Rows of `cellH` (points × 100) a block `h` points high takes (at least 1). -/
def rowsFor (h cellH : Nat) : Nat := max 1 ((h * 100 + cellH - 1) / max cellH 1)

end MathImg

end Ideil.UI
