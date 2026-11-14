/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeAnTeX
import Ideil.Core.CssColor
import Ideil.Core.Hex
import Ideil.Term.Screen

/-!
# Rendered math laid out in Lean

Pure. The math preview's formulas laid out by LeAnTeX (TeX in pure Lean, KaTeX's layout to the
scaled point) and turned into the GUI's drawing ops: glyphs of KaTeX's twenty fonts and rules at
sub-point positions, and the display list's SVG paths as masks the GUI fills
(`Ideil.Core.PathFill`) and tints with the ink when it draws them. A formula is laid out once per
source and display mode; its ops are made once per size and backing scale.

## Main definitions

* `MathEngine`: who draws formulas: LeAnTeX (`lean`), KaTeX in a web view (`katex`), or LeAnTeX
  when it lays the formula out with KaTeX's own metrics for every glyph and KaTeX otherwise
  (`auto`, the default; `IDEIL_MATH_ENGINE`).
* `Entry`, `layout`: a formula laid out (`Laid`: the display list, whether every glyph has
  KaTeX's metrics, the characters whose fallback advance is still unknown, the ops at a size), or
  KaTeX's error message.
* `Advances`: the advances of characters KaTeX's faces do not have, measured in the font that
  draws them in their place (as a browser lays them out with its fallback font).
* `Sized`, `Laid.at`: the display list as ops from the baseline origin at an em of `em`
  hundredths of a point and a backing scale: glyph items as `ChromeOp.glyph` in face
  `faceOf name`, rules as `ChromeOp.rule`, paths as `ChromeOp.bitmap` with their `MaskSpec`;
  lines stacked; mirrored material reflected; item colours read as CSS colours (an item without
  one, or with one a browser does not know, takes the ink: `Color.default`).
* `key`, `ofKey?`: the formula's key in the reducer's tables and the Markdown preview's spans.
* `faces`: the twenty fonts' glyph faces and file names (`Backend.glyphFace`).

## Implementation notes

A length `v` of the display list (scaled points of the formula's em, 1/655360 em) at an em of
`E` hundredths of a point is `round (v · E / 655360)` hundredths. A path is filled at device
pixels: its rectangle, cut by its clip and snapped to whole device pixels as a browser snaps an
element's box, is the mask; the path keeps its exact sub-pixel place inside it. The formula's
origin is placed on a whole device pixel (`Ideil.UI.PxFrame`), so a mask's pixels fall on the
screen's and its key (a hash of everything that changes its pixels) is the same wherever the
formula is drawn.

## References

* LeAnTeX's `docs/display-list.md`: the display list's contract.
* `docs/decisions/WP7-FE11-sub-point.md` section 3: items to ops.
* `docs/decisions/WP7-TX4-lean-math.md`: this back end.
-/

namespace Ideil.UI

open Ideil.Term

/-- Who draws the math preview's formulas in the GUI. -/
inductive MathEngine where
  /-- LeAnTeX, for every formula (its errors are KaTeX's messages). -/
  | lean
  /-- KaTeX in the offscreen web view (bitmaps, asynchronously). -/
  | katex
  /-- LeAnTeX when it lays the formula out with KaTeX's metrics for every glyph, else KaTeX. -/
  | auto
deriving Repr, BEq, Inhabited

namespace MathEngine

/-- The engine `IDEIL_MATH_ENGINE` names (`lean`, `katex`, `auto`); `auto` otherwise. -/
def ofEnv : Option String → MathEngine
  | some "lean" => .lean
  | some "katex" => .katex
  | _ => .auto

end MathEngine

namespace TexMath

/-- KaTeX's twenty fonts as glyph faces: face `ChromeOp.faceFile + i` is font `i` of
`LeAnTeX.Face.katexFaces`, the file `KaTeX_<name>.woff2` of KaTeX's `fonts` directory. -/
def faces : Array (Nat × String) :=
  LeAnTeX.Face.katexFaces.toArray.mapIdx fun i n => (ChromeOp.faceFile + i, s!"KaTeX_{n}.woff2")

/-- The glyph face of KaTeX's font `name` (`Main-Regular` for a name it does not have). -/
def faceOf (name : String) : Nat :=
  ChromeOp.faceFile + ((LeAnTeX.Face.katexFaces.idxOf? name).getD 8)

/-- The advances of characters KaTeX's faces do not have, by face name (`Main-Regular`) and
character, in hundred-thousandths of an em of the glyph's size, as the font that draws them in the
face's place gives them (`IdeilGui.Backend.glyphAdvance`); `none`: measured, and no font has the
character (KaTeX's stand-in stays). A pair not here is not measured yet. -/
abbrev Advances := Std.HashMap (String × Char) (Option Nat)

/-- A formula's ops at one size: from its baseline origin, in hundredths of a point. -/
structure Sized where
  /-- The em, in hundredths of a point (the surrounding text's size × 1.21). -/
  em : Nat
  /-- The backing scale, percent. -/
  dpi : Nat
  /-- The advance width. -/
  width : Nat
  /-- The extent above the baseline (of the first line). -/
  ascent : Nat
  /-- The extent below the baseline (of the last line, the lines stacked). -/
  descent : Nat
  /-- The drawing ops; `Color.default` is the ink. -/
  ops : Array ChromeOp
  /-- The masks of the `bitmap` ops. -/
  masks : Array MaskSpec
  /-- Where a formula of one line may break: the left end of each of its parts after the first
  (KaTeX's `katex-base` spans, which a browser breaks between), increasing, inside
  `(0, width)`; none for a formula of several lines. -/
  breaks : Array Nat := #[]
  /-- The characters its faces do not have whose advance is not measured yet (`Laid.missing`). -/
  missing : Array (String × Char) := #[]
deriving Inhabited

/-- A formula laid out. -/
structure Laid where
  /-- The display list. -/
  dl : LeAnTeX.DisplayList
  /-- Every glyph has KaTeX's own metrics in its font (none falls back to another font). -/
  exact : Bool
  /-- The (face name, character) of the glyphs its faces do not have whose advance was not in the
  `Advances` it was laid out with (KaTeX's stand-in was used); once each. -/
  missing : Array (String × Char) := #[]
  /-- The ops at the size they were last made for. -/
  sized : Option Sized := none
deriving Inhabited

/-- A formula as the renderer left it: laid out, or KaTeX's error message. -/
inductive Entry where
  /-- Laid out. -/
  | ok (l : Laid)
  /-- Rejected, with KaTeX's message (`KaTeX parse error: …`). -/
  | error (msg : String)
deriving Inhabited

/-- The key of formula `tex` (`display`: display mode): `tD` or `tI` followed by the TeX, so the
Markdown preview's spans carry the formula itself. -/
def key (tex : String) (display : Bool) : String := (if display then "tD" else "tI") ++ tex

/-- The formula a `key` names. -/
def ofKey? (k : String) : Option (String × Bool) :=
  if k.startsWith "tD" then some ((k.drop 2).toString, true)
  else if k.startsWith "tI" then some ((k.drop 2).toString, false)
  else none

/-- Lay out `tex` as KaTeX does (its default settings: errors raised, `strict` warnings, no
macros, not trusted), a character KaTeX's faces do not have at its advance in `adv` (the font that
draws it), as a browser lays it out. -/
def layout (tex : String) (display : Bool) (adv : Advances := {}) : Entry :=
  match (LeAnTeX.layout tex { displayMode := display }).result with
  | .ok b =>
    let fallbackAdvance (face : String) (c : Char) : Option LeAnTeX.Em :=
      (adv[(face, c)]?).bind (·.map fun n => LeAnTeX.Em.ofRatio n 100000)
    let dl := LeAnTeX.DisplayList.ofBox b { fallbackAdvance }
    let exact := dl.items.all fun | .glyph _ _ _ _ _ e .. => e | _ => true
    let missing := if exact then #[] else
      dl.items.foldl (init := #[]) fun acc it => match it with
        | .glyph f c _ _ _ false .. =>
          if adv.contains (f.name, c) || acc.contains (f.name, c) then acc else acc.push (f.name, c)
        | _ => acc
    .ok { dl, exact, missing }
  | .error (.katex e) => .error e.message
  | .error (.unsupported w) => .error s!"KaTeX parse error: {w} is not supported"

/-- `v` scaled points of the em as hundredths of a point at an em of `em` hundredths. -/
def scale (em : Nat) (v : LeAnTeX.Em) : Int := LeAnTeX.Em.roundDiv (v.raw * em) LeAnTeX.Em.unit

/-- An item's colour as an op's colour and alpha: `none` (the surrounding text), a colour a
browser does not know and `currentcolor` are the ink, `Color.default`. -/
def colorOf (c : Option String) : Color × Nat :=
  match c.bind Ideil.Core.CssColor.parse with
  | some (.rgba r g b a) => (.rgb r.toUInt8 g.toUInt8 b.toUInt8, a)
  | _ => (.default, 255)

/-- 16 hex digits of a hash. -/
private def hex16 (n : UInt64) : String := Ideil.Core.Hex.hexLower n.toNat 16

/-- Whether item `i` is in one of the `mirrored` ranges. -/
private def inRanges (rs : Array (Nat × Nat)) (i : Nat) : Bool :=
  rs.any fun (a, b) => a ≤ i && i < b

/-- `v` rounded to the nearest whole number (halves up). -/
private def roundF (v : Float) : Int :=
  let r := (v + 0.5).floor
  if r < 0 then -((-r).toUInt64.toNat : Int) else (r.toUInt64.toNat : Int)

/-- A path item as a mask and the op drawing it, the item's rectangle (`x y w h`, scaled points of
the em) `dy` scaled points lower, at `k` device pixels an em; `none` when nothing of it is left
inside its clip. -/
def pathOp (data vb aspect : String) (x y w h : LeAnTeX.Em)
    (clip : Option (LeAnTeX.Em × LeAnTeX.Em × LeAnTeX.Em × LeAnTeX.Em)) (dy : LeAnTeX.Em)
    (color : Color × Nat) (mirror : Bool) (k : Float) (dpi : Nat) :
    Option (ChromeOp × MaskSpec) := do
  let px (v : LeAnTeX.Em) : Float := v.toFloat * k
  let (rx, ry, rw, rh) := (px x, px (y + dy), px w, px h)
  -- the rectangle snapped to device pixels, cut by the clip (snapped the same way)
  let (x0, y0, x1, y1) := (roundF rx, roundF ry, roundF (rx + rw), roundF (ry + rh))
  let (x0, y0, x1, y1) := match clip with
    | some (cx, cy, cw, ch) =>
      let (cx, cy) := (px cx, px (cy + dy))
      (max x0 (roundF cx), max y0 (roundF cy), min x1 (roundF (cx + px cw)),
        min y1 (roundF (cy + px ch)))
    | none => (x0, y0, x1, y1)
  if x1 ≤ x0 || y1 ≤ y0 then none
  let (mw, mh) := ((x1 - x0).toNat, (y1 - y0).toNat)
  let (sx0, sy0) := (roundF rx, roundF ry)
  let (vx, vy) := (Float.ofInt (sx0 - x0), Float.ofInt (sy0 - y0))
  let (rw, rh) := (Float.ofInt (roundF (rx + rw) - sx0), Float.ofInt (roundF (ry + rh) - sy0))
  let id := s!"{data}\u0000{vb}\u0000{aspect}\u0000{mw} {mh} {vx} {vy} {rw} {rh} {mirror} {dpi}"
  let key := s!"p{hex16 (hash id)}"
  let m : MaskSpec :=
    { key, data, viewBox := vb, aspect, w := mw, h := mh, vx, vy, vw := rw, vh := rh, mirror,
      dpi }
  let pt (d : Int) : Int := d * 10000 / dpi
  let (c, a) := color
  return (.bitmap key (pt x0) (pt y0) (pt (mw : Int)).toNat (pt (mh : Int)).toNat c a, m)

/-- The display list as ops from its baseline origin at an em of `em` hundredths of a point and
a backing scale of `dpi` percent. Lines after the first are stacked below it, each baseline at
least 1.2 em below the one above (KaTeX's line height) and the lines' boxes not overlapping. -/
def Laid.at (l : Laid) (em dpi : Nat) : Sized := Id.run do
  let dl := l.dl
  let k := em.toFloat * dpi.toFloat / 10000
  let whole : LeAnTeX.Line :=
    { start := 0, stop := dl.items.size, width := dl.width, height := dl.height, depth := dl.depth }
  let lines := if dl.lines.isEmpty then #[whole] else dl.lines
  let gap : LeAnTeX.Em := LeAnTeX.Em.ofRatio 6 5
  let mut ops : Array ChromeOp := #[]
  let mut masks : Array MaskSpec := #[]
  let mut dy : LeAnTeX.Em := 0
  let mut lastDepth := dl.depth
  for h : li in [0:lines.size] do
    let ln := lines[li]
    if li > 0 then
      let prev := lines[li - 1]!
      let step := prev.depth + ln.height
      dy := dy + (if step.raw > gap.raw then step else gap)
    lastDepth := ln.depth
    for i in [ln.start:ln.stop] do
      let some it := dl.items[i]? | continue
      let mir := inRanges dl.mirrored i
      match it with
      | .glyph face ch x y size _ _ col _ =>
        let (c, a) := colorOf col
        if a == 0 then continue
        ops := ops.push (.glyph (scale em x) (scale em (y + dy)) ch (faceOf face.name)
          (scale em size).toNat c mir a)
      | .rule x y w h col _ =>
        let (c, a) := colorOf col
        if a == 0 then continue
        ops := ops.push (.rule (scale em x) (scale em (y + dy)) (scale em w).toNat
          (scale em h).toNat c a)
      | .path data vb par x y w h clip col _ =>
        let c := colorOf col
        if c.2 == 0 then continue
        if let some (op, m) := pathOp data vb par x y w h clip dy c mir k dpi then
          ops := ops.push op
          if !masks.any (·.key == m.key) then masks := masks.push m
  let width := (scale em dl.width).toNat
  let ascent := (scale em (lines[0]!.height)).toNat
  let descent := (scale em (dy + lastDepth)).toNat
  let breaks := if lines.size > 1 then #[] else
    (dl.parts.filterMap fun p =>
      let x := (scale em p.x).toNat
      if p.line == 0 && !p.tag && 0 < x && x < width then some x else none)
  return { em, dpi, width, ascent, descent, ops, masks, breaks, missing := l.missing }

/-- The part of a formula's ops (`z`) from `x0` to `x1` hundredths of a point (two of its
`breaks`, or its ends): the ops placed in that stretch (a glyph or a mask by its left end, a rule by
its middle), moved left by `x0`. -/
def Sized.piece (z : Sized) (x0 x1 : Nat) : Array ChromeOp :=
  let x0 : Int := x0
  let x1 : Int := x1
  let inside (x : Int) : Bool := x0 ≤ x && x < x1
  z.ops.filterMap fun
    | .glyph x y ch f size c m a =>
      if inside x then some (.glyph (x - x0) y ch f size c m a) else none
    | .rule x y w h c a =>
      if inside (x + (w : Int) / 2) then some (.rule (x - x0) y w h c a) else none
    | .bitmap k x y w h c a => if inside x then some (.bitmap k (x - x0) y w h c a) else none
    | _ => none

/-- `l` with its ops made for an em of `em` hundredths of a point at `dpi` (kept when they are). -/
def Laid.ensure (l : Laid) (em dpi : Nat) : Laid :=
  match l.sized with
  | some z => if z.em == em && z.dpi == dpi then l else { l with sized := some (l.at em dpi) }
  | none => { l with sized := some (l.at em dpi) }

/-- The ops of `l` at an em of `em` and `dpi`: the made ones when they are for that size. -/
def Laid.sizedAt (l : Laid) (em dpi : Nat) : Sized :=
  match l.sized with
  | some z => if z.em == em && z.dpi == dpi then z else l.at em dpi
  | none => l.at em dpi

/-- The extent of `l` (height plus depth, the lines stacked) at an em of `em`, in hundredths of
a point, without making ops. -/
def Laid.extent (l : Laid) (em : Nat) : Nat :=
  match l.sized with
  | some z => if z.em == em then z.ascent + z.descent else (l.at em 100).ascent +
      (l.at em 100).descent
  | none =>
    if l.dl.lines.size ≤ 1 then (scale em (l.dl.height + l.dl.depth)).toNat
    else let z := l.at em 100; z.ascent + z.descent

/-- The width of `l` at an em of `em`, in hundredths of a point. -/
def Laid.widthAt (l : Laid) (em : Nat) : Nat := (scale em l.dl.width).toNat

/-- `op` in the ink `ink` when it is drawn in `Color.default` (a formula's material without a
colour of its own). -/
def inked (ink : Color) : ChromeOp → ChromeOp
  | .glyph x y ch f size .default m a => .glyph x y ch f size ink m a
  | .rule x y w h .default a => .rule x y w h ink a
  | .bitmap k x y w h .default a => .bitmap k x y w h ink a
  | op => op

/-- `v` hundredths of a point on the nearest device pixel at `dpi` percent. -/
def snapPt (dpi : Nat) (v : Int) : Int :=
  let d : Int := max 1 dpi
  -- round (v · dpi / 10000) device pixels, back in hundredths of a point
  let px := (2 * v * d + 10000) / 20000
  px * 10000 / d

end TexMath

end Ideil.UI
