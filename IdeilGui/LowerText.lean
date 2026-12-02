/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Prim
import IdeilGui.CacheState

/-!
# Glyphs as quads

Pure. The GUI draws text glyph by glyph from the atlas (`IdeilGui.Atlas`). This module makes the
quads of the glyphs from the glyph table of the caches' view (`IdeilGui.CacheState.View`): UI text,
a Codicon, the cells of the editor, with the device-pixel rules of each. It also gives the glyphs
that a text needs (`Req`), so that the caches can rasterize and place the glyphs that they do not
hold before the lowering reads the table.

The numbers are 32-bit floats, calculated in the order that each formula here gives. That order is
part of what puts a glyph on its pixels: the golden images (`tests/gui/golden/`) pin the result.
`trunc` is the conversion of a float to an integer and back, toward zero.

## Main definitions

* `textFold`: UI text as quads, and its width.
* `iconPrims`: a Codicon as a quad.
* `runPrims`, `runNeeds`: a run of editor cells as primitives, and the glyphs it needs.
-/

namespace IdeilGui.LowerText

open IdeilGui.CacheState

/-- An integer as a 32-bit float. -/
def fi (v : Int) : Float32 := Float32.ofInt v

/-- A natural number as a 32-bit float. -/
def fn (n : Nat) : Float32 := n.toFloat32

/-- `f` toward zero to an integer, as a float (C's `(float)(int)f`). -/
def trunc (f : Float32) : Float32 := fi f.toInt32.toInt

/-- `f` toward zero to a natural number (0 when negative). -/
def toNat (f : Float32) : Nat := f.toInt32.toInt.toNat

/-- The quad of glyph `e` (mirrored when `mirror`), its bitmap's top-left at (`gx`, `gy`) device
pixels, `kp` device pixels per unit of the target, tinted `c`. -/
def glyphQuad (e : Atlas.Glyph) (mirror : Bool) (gx gy kp : Float32) (c : UInt32) : Prim :=
  let w := fn e.rect.w
  .quad e.tex (Box.ofFloats (fn e.rect.x) (fn e.rect.y) (if mirror then -w else w) (fn e.rect.h))
    (Box.ofFloats (gx / kp) (gy / kp) (w / kp) (fn e.rect.h / kp)) c

/-- The characters of `s` before its first zero (C's string). -/
def chars (s : String) : List Char := s.toList.takeWhile (· != '\x00')

/-- The font of UI text of `weight`: 1 (the editor font) from 1000, else 0 (the UI font). -/
def textFid (weight : Nat) : Nat := if weight ≥ 1000 then 1 else 0

/-- The size in device pixels of an em of `size` points at `kp` device pixels per point. -/
def textPx (size : Nat) (kp : Float32) : Nat := toNat (fn size * kp + 0.5)

/-- The glyph of `cp` in UI text of em `size` points and `weight`, at `kp`. -/
def textReq (cp : UInt32) (size weight : Nat) (kp : Float32) : Req :=
  let fid := textFid weight
  { cp, size := textPx size kp, k := if fid = 1 then 1 else kp, weight := weight % 1000, fid }

/-- The glyphs that UI text `s` needs at em `size` points, `weight` and `kp`: each character's, and
the `M` of the editor font when the text is in it. -/
def textNeeds (s : String) (size weight : Nat) (kp : Float32) : Array Req :=
  let rs := (chars s).toArray.map fun ch => textReq ch.toNat.toUInt32 size weight kp
  if textFid weight = 1 then rs.push (textReq 'M'.toNat.toUInt32 size weight kp) else rs

/-- UI text `s` from the view `v`: its quads after `out` when `draw`, and its width in points. The
line box's top-left is at (`x`, `y`) points, the em is `size` points, `kp` device pixels per point.
A weight of 1000 or more is the editor font (`weight - 1000`) on the fixed advance of its `M`, the
line box centered in a line of `round (1.5 * size)`; else the UI font. Each glyph's origin is on a
whole device pixel. A character that no font has advances by the `M` (by 0 in the UI font). Without
the text metrics of `size` and `weight` in the view, no glyph is drawn. -/
def textFold (v : View) (draw : Bool) (out : Array Prim) (x y : Float32) (s : String)
    (size weight : Nat) (c : UInt32) (kp : Float32) : Array Prim × Float32 :=
  let fid := textFid weight
  let met := v.metrics[metricKey size weight]?
  let base := match met with
    | some (box, asc) =>
      if fid = 1 then y + (fi (fn size * 1.5 + 0.5).toInt32.toInt - box) / 2 + asc else y + asc
    | none => 0
  let draw := draw && met.isSome
  let m : Float32 :=
    if fid = 1 then (v.glyph (textReq 'M'.toNat.toUInt32 size weight kp)).advF / kp else 0
  let (out, x1) := (chars s).foldl (init := (out, x)) fun (out, x) ch =>
    let e := v.glyph (textReq ch.toNat.toUInt32 size weight kp)
    let adv := e.advF
    if adv < 0 then (out, x + m)
    else
      let out :=
        if draw && e.tex != 0 then
          let gx := trunc ((x + (if fid = 1 then (m - adv / kp) / 2 else 0)) * kp + 0.5) + fi e.ox
          let gy := trunc (base * kp + 0.5) - fi e.oy
          out.push (glyphQuad e false gx gy kp c)
        else out
      (out, x + (if fid = 1 then m else adv))
  (out, x1 - x)

/-- The glyph of Codicon `cp` at `size` points and `kp`. -/
def iconReq (cp : UInt32) (size : Nat) (kp : Float32) : Req :=
  { cp, size := textPx size kp, k := kp, weight := 400, fid := 2 }

/-- Codicon `cp` from the view `v`, `size` points square with its em box's top-left at (`x`, `y`)
points, after `out`; nothing when the Codicons font is not loaded or does not have `cp`. -/
def iconPrims (v : View) (out : Array Prim) (cp : UInt32) (x y : Float32) (size : Nat)
    (c : UInt32) (kp : Float32) : Array Prim :=
  let e := v.glyph (iconReq cp size kp)
  if !v.icons || e.advF < 0 || e.tex == 0 then out
  else
    let gx := trunc (x * kp + 0.5) + fi e.ox
    let gy := trunc ((y + fn size) * kp + 0.5) - fi e.oy
    out.push (glyphQuad e false gx gy kp c)

/-! ### The cells of the editor -/

/-- The glyph of `cp` in the editor font at an em of `em` canvas pixels, bold or not. -/
def monoReq (cp : UInt32) (em : Nat) (bold : Bool) : Req :=
  { cp, size := em, k := 1, weight := if bold then 700 else 400, fid := 1 }

/-- The em at which a glyph of advance `adv` fits `cw` canvas pixels: at least 4. -/
def fitEm (em : Nat) (cw adv : Float32) : Nat := max 4 (toNat (fn em * cw / adv))

/-- The glyph of `cp` that fills `cells` cells of `cw` canvas pixels from the view `v`, and its
scale: the glyph at the editor's em, or at the em that fits when it is wider than its cells. The
result is `none` when no font has it or there is no editor font yet. -/
def monoGlyph (v : View) (cw : Nat) (cp : UInt32) (cells : Nat) (bold : Bool) :
    Option (Atlas.Glyph × Float32) :=
  let em := v.mono.em
  let cwf := fn (cw * cells)
  let e := v.glyph (monoReq cp em bold)
  if em = 0 ∨ e.advF < 0 then none
  else if e.advF > cwf + 0.5 then
    let em' := fitEm em cwf e.advF
    let e' := v.glyph (monoReq cp em' bold)
    if e'.advF < 0 then none else some (e', fn em' / fn em)
  else some (e, 1)

/-- The glyphs that the view `v` lacks for drawing `cp` in `cells` cells: the glyph at the editor's
em, then the glyph at the em that fits when it is wider, then the `?` when no font has it. The `?`
is looked up at most once: its own fallback is empty. -/
def monoNeeds (v : View) (cw : Nat) (cp : UInt32) (cells : Nat) (bold : Bool) :
    Array Req :=
  let em := v.mono.em
  let cwf := fn (cw * cells)
  let r := monoReq cp em bold
  if em = 0 then #[] else
  match v.glyphs[r.tableKey]? with
  | none => #[r]
  | some e =>
    let fallback := if _h : cp = '?'.toNat.toUInt32 then #[] else monoNeeds v cw '?'.toNat.toUInt32
      cells bold
    if e.advF < 0 then fallback
    else if e.advF > cwf + 0.5 then
      let r' := monoReq cp (fitEm em cwf e.advF) bold
      match v.glyphs[r'.tableKey]? with
      | none => #[r']
      | some e' => if e'.advF < 0 then fallback else #[]
    else #[]
termination_by if cp = '?'.toNat.toUInt32 then 0 else 1
decreasing_by simp_all

/-- The quad of `cp` in the cells from (`x`, `y`) canvas pixels after `out`: the glyph's origin on
a whole canvas pixel, centered in its cells, the line box centered in the cell (`ch` canvas pixels
high). The result is `none` when `cp` is not drawn (`monoGlyph`); a blank glyph draws nothing. -/
def monoPrims (v : View) (cw ch : Nat) (out : Array Prim) (cp : UInt32) (x y : Float32)
    (c : UInt32) (cells : Nat) (bold : Bool) : Option (Array Prim) := do
  let (e, sc) ← monoGlyph v cw cp cells bold
  if e.tex == 0 then return out
  let cwf := fn (cw * cells)
  let gx := trunc (x + (cwf - e.advF) / 2 + 0.5) + fi e.ox
  let base := y + (fn ch - v.mono.box) / 2 + v.mono.asc - (1 - sc) * v.mono.asc / 2
  let gy := trunc (base + 0.5) - fi e.oy
  return out.push (glyphQuad e false gx gy 1 c)

/-- The run of cells at (`col`, `row`) of the canvas (cells of `cw × ch` canvas pixels) as
primitives: the background `bg`, the glyphs of `text` in `fg` (bold with `flags` bit 0, a lone
character across two cells with bit 3, `?` for a character that no font has), and an underline
with bit 1. A space draws no glyph. -/
def runPrims (v : View) (cw ch col row : Nat) (text : String) (fg bg flags : UInt32) :
    Array Prim :=
  let cs := chars text
  let (x, y) := (col * cw, row * ch)
  let w := cs.length * cw
  let bold := flags &&& 1 != 0
  let cells := if flags &&& 8 != 0 then 2 else 1
  let out := #[Prim.rect (Box.ofFloats (fn x) (fn y) (fn w) (fn ch)) bg]
  let (out, _) := cs.foldl (init := (out, 0)) fun (out, i) ch' =>
    if ch' == ' ' then (out, i + 1)
    else
      let px := fn (x + i * cw)
      let out := match monoPrims v cw ch out ch'.toNat.toUInt32 px (fn y) fg cells bold with
        | some o => o
        | none => (monoPrims v cw ch out '?'.toNat.toUInt32 px (fn y) fg cells bold).getD out
      (out, i + 1)
  if flags &&& 2 != 0 then out.push (.rect (Box.ofFloats (fn x) (fn (y + ch - 2)) (fn w) 1) fg)
  else out

/-- The glyphs that the view `v` lacks for the run `text` (`runPrims`). -/
def runNeeds (v : View) (cw : Nat) (text : String) (flags : UInt32) : Array Req :=
  let bold := flags &&& 1 != 0
  let cells := if flags &&& 8 != 0 then 2 else 1
  (chars text).foldl (init := #[]) fun rs ch =>
    if ch == ' ' then rs else rs ++ monoNeeds v cw ch.toNat.toUInt32 cells bold

end IdeilGui.LowerText
