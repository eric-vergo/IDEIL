/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Filling SVG paths

An anti-aliased rasteriser for SVG path data, pure: the rendered formulas' paths (the surd of a
square root, stretchy delimiters, accents and arrows, braces, the strokes of a cancel) become
alpha masks at device pixels, which the GUI stores as bitmaps and tints with the ink colour when it
draws them.

## Main definitions

* `Cmd`, `parse`: path data (every command of SVG 1.1's path grammar, absolute and relative) as
  absolute moves, lines, cubic and quadratic Béziers and closes; arcs become cubic Béziers.
* `Viewport`, `Viewport.transform`: SVG's viewport rules: a `viewBox` drawn into a rectangle with a
  `preserveAspectRatio` (`none`, or an alignment with `meet` or `slice`), reflected within the
  rectangle when `mirror` is set.
* `flatten`: the commands under a transform as line segments, curves cut so that no point is more
  than `tolerance` device pixels off the curve.
* `coverage`: the area of each pixel inside the path (non-zero rule), by accumulating each
  segment's signed area into the cells it crosses and summing along each row.
* `fill`: path data drawn into a `w × h` pixel mask (`mask`, one byte a pixel) and `rgba`, the mask
  as white pixels with that alpha (what the GUI's image store takes).

## Implementation notes

The fill is the signed-area accumulation of font rasterisers (as in `font-rs` and Pathfinder): a
segment adds, to each pixel of each row it crosses, the part of the row's height it spans times the
part of the pixel to its right, and the pixel's coverage is the absolute value of the running sum
along the row, capped at one. That is exact for the area of a path whose winding numbers are 0 and
±1 and saturates where same-direction parts overlap, which is the non-zero rule in both cases (the
paths of TeX's glyph pieces never overlap with opposite directions). Segments are cut at the
mask's left and right edges and the parts outside moved onto them, so a path much wider than its
mask (a stretchy image clipped to its box) adds the same winding to the row as when drawn whole.

## References

* SVG 1.1, 8.3 "Path data" (the grammar, the arc parameterisation of appendix F.6) and 7.8
  "The `preserveAspectRatio` attribute".
* R. Levien, `font-rs` (2016), the accumulation fill.
-/

namespace Ideil.Core.PathFill

/-- A path command in absolute coordinates. -/
inductive Cmd where
  /-- Start a subpath at (x, y). -/
  | move (x y : Float)
  /-- A line to (x, y). -/
  | line (x y : Float)
  /-- A cubic Bézier through the control points (x1, y1), (x2, y2) to (x, y). -/
  | cubic (x1 y1 x2 y2 x y : Float)
  /-- A quadratic Bézier through the control point (x1, y1) to (x, y). -/
  | quad (x1 y1 x y : Float)
  /-- Close the subpath (a line back to its start). -/
  | close
deriving Repr, Inhabited, BEq

/-! ### Parsing -/

/-- Whether `c` is a separator of path data (white space or a comma). -/
private def isSep (c : Char) : Bool := c == ' ' || c == ',' || c == '\n' || c == '\t' || c == '\r'

/-- `n` as a float, times `10 ^ e`. -/
private def scaled (n : Nat) (e : Int) : Float :=
  if e ≥ 0 then n.toFloat * Float.pow 10 e.toNat.toFloat
  else n.toFloat / Float.pow 10 (-e).toNat.toFloat

/-- A number of path data at `i` (separators before it skipped): an optional sign, digits with
at most one point, an optional exponent; the number and the position after it. `1.5.5` is two
numbers and `1-2` too, as SVG's grammar reads them. -/
private def number (cs : Array Char) (i0 : Nat) : Option (Float × Nat) := Id.run do
  let mut i := i0
  while h : i < cs.size do
    if isSep cs[i] then i := i + 1 else break
  let mut neg := false
  if h : i < cs.size then
    if cs[i] == '-' then neg := true; i := i + 1
    else if cs[i] == '+' then i := i + 1
  let mut mant := 0
  let mut exp : Int := 0
  let mut digits := 0
  let mut dot := false
  while h : i < cs.size do
    let c := cs[i]
    if c.isDigit then
      mant := mant * 10 + (c.toNat - '0'.toNat)
      if dot then exp := exp - 1
      digits := digits + 1
      i := i + 1
    else if c == '.' && !dot then dot := true; i := i + 1
    else break
  if digits == 0 then return none
  if h : i < cs.size then
    if cs[i] == 'e' || cs[i] == 'E' then
      let mut j := i + 1
      let mut eneg := false
      if h : j < cs.size then
        if cs[j] == '-' then eneg := true; j := j + 1
        else if cs[j] == '+' then j := j + 1
      let mut e := 0
      let mut ed := 0
      while h : j < cs.size do
        if cs[j].isDigit then e := e * 10 + (cs[j].toNat - '0'.toNat); ed := ed + 1; j := j + 1
        else break
      if ed > 0 then
        exp := exp + (if eneg then -(e : Int) else e)
        i := j
  let v := scaled mant exp
  return some (if neg then -v else v, i)

/-- An arc flag at `i` (`0` or `1`, separators before it skipped). -/
private def flag (cs : Array Char) (i0 : Nat) : Option (Bool × Nat) := Id.run do
  let mut i := i0
  while h : i < cs.size do
    if isSep cs[i] then i := i + 1 else break
  match cs[i]? with
  | some '0' => return some (false, i + 1)
  | some '1' => return some (true, i + 1)
  | _ => return none

/-- `n` numbers from `i`. -/
private def numbers (cs : Array Char) (i : Nat) (n : Nat) : Option (Array Float × Nat) := Id.run do
  let mut out : Array Float := #[]
  let mut j := i
  for _ in [0:n] do
    match number cs j with
    | some (v, k) => out := out.push v; j := k
    | none => return none
  return some (out, j)

/-- The cubic Béziers of SVG's elliptical arc from (x1, y1) to (x2, y2) with radii `rx ry`, the
ellipse turned by `phi` degrees, and the two flags (SVG 1.1 appendix F.6), one Bézier for each
quarter turn or less; a line when a radius is zero. -/
def arc (x1 y1 rx0 ry0 phi : Float) (large sweep : Bool) (x2 y2 : Float) : Array Cmd := Id.run do
  if x1 == x2 && y1 == y2 then return #[]
  let (rx, ry) := (rx0.abs, ry0.abs)
  if rx == 0 || ry == 0 then return #[.line x2 y2]
  let pi : Float := 3.14159265358979323846
  let t := phi * pi / 180
  let (c, s) := (Float.cos t, Float.sin t)
  let dx := (x1 - x2) / 2
  let dy := (y1 - y2) / 2
  let x1p := c * dx + s * dy
  let y1p := -s * dx + c * dy
  let lam := x1p * x1p / (rx * rx) + y1p * y1p / (ry * ry)
  let (rx, ry) := if lam > 1 then (rx * lam.sqrt, ry * lam.sqrt) else (rx, ry)
  let num := rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
  let den := rx * rx * y1p * y1p + ry * ry * x1p * x1p
  let k0 := if den == 0 || num ≤ 0 then 0 else (num / den).sqrt
  let k := if large == sweep then -k0 else k0
  let cxp := k * rx * y1p / ry
  let cyp := -k * ry * x1p / rx
  let cx := c * cxp - s * cyp + (x1 + x2) / 2
  let cy := s * cxp + c * cyp + (y1 + y2) / 2
  let ang (ux uy vx vy : Float) : Float :=
    let a := Float.atan2 (ux * vy - uy * vx) (ux * vx + uy * vy)
    a
  let th1 := ang 1 0 ((x1p - cxp) / rx) ((y1p - cyp) / ry)
  let dth0 := ang ((x1p - cxp) / rx) ((y1p - cyp) / ry) ((-x1p - cxp) / rx) ((-y1p - cyp) / ry)
  let dth := if !sweep && dth0 > 0 then dth0 - 2 * pi
    else if sweep && dth0 < 0 then dth0 + 2 * pi else dth0
  let n := max 1 (dth.abs / (pi / 2)).ceil.toUInt64.toNat
  let step := dth / n.toFloat
  let kk := 4 / 3 * Float.tan (step / 4)
  let pt (a : Float) : Float × Float :=
    let (ex, ey) := (rx * Float.cos a, ry * Float.sin a)
    (c * ex - s * ey + cx, s * ex + c * ey + cy)
  let dpt (a : Float) : Float × Float :=
    let (ex, ey) := (-rx * Float.sin a, ry * Float.cos a)
    (c * ex - s * ey, s * ex + c * ey)
  let mut out : Array Cmd := #[]
  for i in [0:n] do
    let a0 := th1 + step * i.toFloat
    let a1 := a0 + step
    let (p0x, p0y) := pt a0
    let (p1x, p1y) := pt a1
    let (d0x, d0y) := dpt a0
    let (d1x, d1y) := dpt a1
    let (ex, ey) := if i + 1 == n then (x2, y2) else (p1x, p1y)
    out := out.push (.cubic (p0x + kk * d0x) (p0y + kk * d0y) (p1x - kk * d1x) (p1y - kk * d1y)
      ex ey)
  return out

/-- The commands of path data `d` in absolute coordinates, or `none` when it is not well formed
(SVG then draws the path up to the error; a back end that must not approximate draws nothing).
`H`, `V`, `S`, `T` and `A` become lines and Béziers; a command letter may be followed by several
sets of arguments, and a move's further pairs are lines. -/
def parse (d : String) : Option (Array Cmd) := Id.run do
  let cs := d.toList.toArray
  let mut i := 0
  let mut out : Array Cmd := #[]
  let mut (cx, cy) := ((0 : Float), (0 : Float))  -- the current point
  let mut (sx, sy) := ((0 : Float), (0 : Float))  -- the subpath's start
  -- the last control point of a cubic (for `S`) or a quadratic (for `T`)
  let mut lastC : Option (Float × Float) := none
  let mut lastQ : Option (Float × Float) := none
  let mut cmd : Char := ' '
  while i < cs.size do
    let c := cs[i]!
    if isSep c then i := i + 1; continue
    if c.isAlpha then cmd := c; i := i + 1
    else if cmd == ' ' then return none
    let rel := cmd.isLower
    let ox := if rel then cx else 0
    let oy := if rel then cy else 0
    match cmd.toUpper with
    | 'Z' =>
      out := out.push .close
      (cx, cy) := (sx, sy)
      lastC := none; lastQ := none
      -- a close takes no arguments: a number after it is an error
      if c.isAlpha then continue else return none
    | 'M' =>
      let some (v, j) := numbers cs i 2 | return none
      i := j
      (cx, cy) := (ox + v[0]!, oy + v[1]!)
      (sx, sy) := (cx, cy)
      out := out.push (.move cx cy)
      lastC := none; lastQ := none
      cmd := if rel then 'l' else 'L'
    | 'L' =>
      let some (v, j) := numbers cs i 2 | return none
      i := j
      (cx, cy) := (ox + v[0]!, oy + v[1]!)
      out := out.push (.line cx cy)
      lastC := none; lastQ := none
    | 'H' =>
      let some (v, j) := numbers cs i 1 | return none
      i := j
      cx := ox + v[0]!
      out := out.push (.line cx cy)
      lastC := none; lastQ := none
    | 'V' =>
      let some (v, j) := numbers cs i 1 | return none
      i := j
      cy := oy + v[0]!
      out := out.push (.line cx cy)
      lastC := none; lastQ := none
    | 'C' =>
      let some (v, j) := numbers cs i 6 | return none
      i := j
      let (x1, y1, x2, y2) := (ox + v[0]!, oy + v[1]!, ox + v[2]!, oy + v[3]!)
      (cx, cy) := (ox + v[4]!, oy + v[5]!)
      out := out.push (.cubic x1 y1 x2 y2 cx cy)
      lastC := some (x2, y2); lastQ := none
    | 'S' =>
      let some (v, j) := numbers cs i 4 | return none
      i := j
      let (x1, y1) := match lastC with
        | some (px, py) => (2 * cx - px, 2 * cy - py)
        | none => (cx, cy)
      let (x2, y2) := (ox + v[0]!, oy + v[1]!)
      (cx, cy) := (ox + v[2]!, oy + v[3]!)
      out := out.push (.cubic x1 y1 x2 y2 cx cy)
      lastC := some (x2, y2); lastQ := none
    | 'Q' =>
      let some (v, j) := numbers cs i 4 | return none
      i := j
      let (x1, y1) := (ox + v[0]!, oy + v[1]!)
      (cx, cy) := (ox + v[2]!, oy + v[3]!)
      out := out.push (.quad x1 y1 cx cy)
      lastQ := some (x1, y1); lastC := none
    | 'T' =>
      let some (v, j) := numbers cs i 2 | return none
      i := j
      let (x1, y1) := match lastQ with
        | some (px, py) => (2 * cx - px, 2 * cy - py)
        | none => (cx, cy)
      (cx, cy) := (ox + v[0]!, oy + v[1]!)
      out := out.push (.quad x1 y1 cx cy)
      lastQ := some (x1, y1); lastC := none
    | 'A' =>
      let some (r, j) := numbers cs i 3 | return none
      let some (large, j) := flag cs j | return none
      let some (sweep, j) := flag cs j | return none
      let some (e, j) := numbers cs j 2 | return none
      i := j
      let (x2, y2) := (ox + e[0]!, oy + e[1]!)
      out := out ++ arc cx cy r[0]! r[1]! r[2]! large sweep x2 y2
      (cx, cy) := (x2, y2)
      lastC := none; lastQ := none
    | _ => return none
  return some out

/-! ### The viewport -/

/-- A `viewBox` drawn into a rectangle of device pixels. -/
structure Viewport where
  /-- The view box's left edge, in path units. -/
  minX : Float := 0
  /-- The view box's top edge, in path units. -/
  minY : Float := 0
  /-- The view box's width, in path units. -/
  vbW : Float := 1
  /-- The view box's height, in path units. -/
  vbH : Float := 1
  /-- The rectangle's left edge, in device pixels of the mask. -/
  x : Float := 0
  /-- The rectangle's top edge, in device pixels of the mask. -/
  y : Float := 0
  /-- The rectangle's width, in device pixels. -/
  w : Float := 1
  /-- The rectangle's height, in device pixels. -/
  h : Float := 1
  /-- `preserveAspectRatio`: `none`, or `xMinYMin` … `xMaxYMax` with `meet` (the default) or
  `slice`. -/
  aspect : String := "xMidYMid meet"
  /-- Reflected within the rectangle (left and right swapped). -/
  mirror : Bool := false
deriving Repr, Inhabited

/-- A float of a `viewBox` value. -/
private def num? (s : String) : Option Float :=
  (number s.toList.toArray 0).map (·.1)

/-- `viewBox="minX minY width height"` as its four numbers. -/
def parseViewBox (s : String) : Option (Float × Float × Float × Float) := do
  let cs := s.toList.toArray
  let (v, _) ← numbers cs 0 4
  return (v[0]!, v[1]!, v[2]!, v[3]!)

/-- The affine map from path units to device pixels as `(sx, sy, tx, ty)`: `x ↦ sx · x + tx`,
`y ↦ sy · y + ty`, by SVG's rules for `preserveAspectRatio`. -/
def Viewport.transform (v : Viewport) : Float × Float × Float × Float :=
  let vw := if v.vbW > 0 then v.vbW else 1
  let vh := if v.vbH > 0 then v.vbH else 1
  let ws := v.aspect.splitOn " " |>.filter (· != "")
  let align := ws.headD "xMidYMid"
  let (sx, sy, tx, ty) :=
    if align == "none" then
      let sx := v.w / vw
      let sy := v.h / vh
      (sx, sy, v.x - v.minX * sx, v.y - v.minY * sy)
    else
      let slice := ws.getD 1 "meet" == "slice"
      let s := if slice then max (v.w / vw) (v.h / vh) else min (v.w / vw) (v.h / vh)
      let fx : Float := if align.startsWith "xMin" then 0 else if align.startsWith "xMax" then 1
        else 0.5
      let fy : Float := if align.endsWith "YMin" then 0 else if align.endsWith "YMax" then 1
        else 0.5
      (s, s, v.x - v.minX * s + fx * (v.w - vw * s), v.y - v.minY * s + fy * (v.h - vh * s))
  -- reflected within the rectangle: x ↦ 2 · v.x + v.w - x
  if v.mirror then (-sx, sy, 2 * v.x + v.w - tx, ty) else (sx, sy, tx, ty)

/-! ### Flattening -/

/-- How far, in device pixels, the flattened segments may lie off a curve. -/
def tolerance : Float := 0.02

/-- The number of segments that keep a curve whose second differences reach `dd` within
`tolerance` (`dd` the largest second difference of the control points, times the curve's
degree factor). -/
private def pieces (dd : Float) : Nat :=
  let n := (dd / (8 * tolerance)).sqrt.ceil
  if n.isNaN || n < 1 then 1 else if n > 1000 then 1000 else n.toUInt64.toNat

/-- The commands under the map `(sx, sy, tx, ty)` as line segments `(x0, y0, x1, y1)`; every
subpath closed, as a fill closes it. -/
def flatten (cmds : Array Cmd) (m : Float × Float × Float × Float) :
    Array (Float × Float × Float × Float) := Id.run do
  let (sx, sy, tx, ty) := m
  let px (x : Float) := sx * x + tx
  let py (y : Float) := sy * y + ty
  let mut out : Array (Float × Float × Float × Float) := #[]
  let mut (cx, cy) := ((0 : Float), (0 : Float))
  let mut (ax, ay) := ((0 : Float), (0 : Float))
  for c in cmds do
    match c with
    | .move x y =>
      if cx != ax || cy != ay then out := out.push (cx, cy, ax, ay)
      (cx, cy) := (px x, py y); (ax, ay) := (cx, cy)
    | .line x y =>
      let (nx, ny) := (px x, py y)
      out := out.push (cx, cy, nx, ny); (cx, cy) := (nx, ny)
    | .close =>
      if cx != ax || cy != ay then out := out.push (cx, cy, ax, ay)
      (cx, cy) := (ax, ay)
    | .quad x1 y1 x y =>
      let (qx, qy, ex, ey) := (px x1, py y1, px x, py y)
      let ddx := cx - 2 * qx + ex
      let ddy := cy - 2 * qy + ey
      let n := pieces (2 * (ddx * ddx + ddy * ddy).sqrt)
      let mut (lx, ly) := (cx, cy)
      for i in [1:n + 1] do
        let t := i.toFloat / n.toFloat
        let u := 1 - t
        let nx := u * u * cx + 2 * u * t * qx + t * t * ex
        let ny := u * u * cy + 2 * u * t * qy + t * t * ey
        out := out.push (lx, ly, nx, ny); (lx, ly) := (nx, ny)
      (cx, cy) := (ex, ey)
    | .cubic x1 y1 x2 y2 x y =>
      let (ax1, ay1, ax2, ay2, ex, ey) := (px x1, py y1, px x2, py y2, px x, py y)
      let d1x := cx - 2 * ax1 + ax2
      let d1y := cy - 2 * ay1 + ay2
      let d2x := ax1 - 2 * ax2 + ex
      let d2y := ay1 - 2 * ay2 + ey
      let dd := max (d1x * d1x + d1y * d1y).sqrt (d2x * d2x + d2y * d2y).sqrt
      let n := pieces (6 * dd)
      let mut (lx, ly) := (cx, cy)
      for i in [1:n + 1] do
        let t := i.toFloat / n.toFloat
        let u := 1 - t
        let nx := u * u * u * cx + 3 * u * u * t * ax1 + 3 * u * t * t * ax2 + t * t * t * ex
        let ny := u * u * u * cy + 3 * u * u * t * ay1 + 3 * u * t * t * ay2 + t * t * t * ey
        out := out.push (lx, ly, nx, ny); (lx, ly) := (nx, ny)
      (cx, cy) := (ex, ey)
  if cx != ax || cy != ay then out := out.push (cx, cy, ax, ay)
  return out

/-! ### Coverage -/

/-- Segment (x0, y0) → (x1, y1) cut at the vertical lines `x = 0` and `x = w`, the parts outside
moved onto the line they are beyond: what each row of a mask `w` pixels wide sees of it. -/
private def clipX (w : Float) (s : Float × Float × Float × Float) :
    Array (Float × Float × Float × Float) := Id.run do
  let (x0, y0, x1, y1) := s
  -- the parameters where the segment crosses x = 0 and x = w, in order
  let mut ts : Array Float := #[0]
  if x0 != x1 then
    for b in [0, w] do
      let t := (b - x0) / (x1 - x0)
      if t > 0 && t < 1 then ts := ts.push t
  ts := (ts.push 1).qsort (· < ·)
  let clamp (x : Float) : Float := if x < 0 then 0 else if x > w then w else x
  let mut out : Array (Float × Float × Float × Float) := #[]
  for i in [0:ts.size - 1] do
    let (ta, tb) := (ts[i]!, ts[i + 1]!)
    let xa := x0 + (x1 - x0) * ta
    let xb := x0 + (x1 - x0) * tb
    let ya := y0 + (y1 - y0) * ta
    let yb := y0 + (y1 - y0) * tb
    out := out.push (clamp xa, ya, clamp xb, yb)
  return out

/-- Add segment (x0, y0) → (x1, y1), inside `0 ≤ x ≤ w`, to the accumulation buffer `acc` of a
mask `w × h` (rows of `w + 2` cells). -/
private def addLine (acc : FloatArray) (w h : Nat) (s : Float × Float × Float × Float) :
    FloatArray := Id.run do
  let (x0, y0, x1, y1) := s
  if y0 == y1 then return acc
  let (dir, ax, ay, bx, by_) := if y0 < y1 then ((1 : Float), x0, y0, x1, y1)
    else ((-1 : Float), x1, y1, x0, y0)
  let stride := w + 2
  let dxdy := (bx - ax) / (by_ - ay)
  let mut acc := acc
  let ystart := if ay < 0 then 0 else ay.floor.toUInt64.toNat
  let yend := if by_ ≤ 0 then 0 else min h by_.ceil.toUInt64.toNat
  let mut x := ax + max (ystart.toFloat - ay) 0 * dxdy
  for yi in [ystart:yend] do
    let yf := yi.toFloat
    let top := max yf ay
    let bot := min (yf + 1) by_
    if bot ≤ top then continue
    let dy := bot - top
    let xnext := x + dxdy * dy
    let d := dy * dir
    let (lo, hi) := if x < xnext then (x, xnext) else (xnext, x)
    let base := yi * stride
    let loF := lo.floor
    let loI := loF.toUInt64.toNat
    let hiC := hi.ceil
    let hiI := hiC.toUInt64.toNat
    let add (a : FloatArray) (i : Nat) (v : Float) : FloatArray :=
      if i < stride then a.set! (base + i) (a.get! (base + i) + v) else a
    if hiI ≤ loI + 1 then
      -- within one pixel: the part right of the segment's middle
      let xm := 0.5 * (x + xnext) - loF
      acc := add acc loI (d - d * xm)
      acc := add acc (loI + 1) (d * xm)
    else
      let s := 1 / (hi - lo)
      let x0f := lo - loF
      let a0 := 0.5 * s * (1 - x0f) * (1 - x0f)
      let x1f := hi - hiC + 1
      let am := 0.5 * s * x1f * x1f
      acc := add acc loI (d * a0)
      if hiI == loI + 2 then
        acc := add acc (loI + 1) (d * (1 - a0 - am))
      else
        let a1 := s * (1.5 - x0f)
        acc := add acc (loI + 1) (d * (a1 - a0))
        for xi in [loI + 2:hiI - 1] do
          acc := add acc xi (d * s)
        let a2 := a1 + (hiI - loI - 3).toFloat * s
        acc := add acc (hiI - 1) (d * (1 - a2 - am))
      acc := add acc hiI (d * am)
    x := xnext
  return acc

/-- The coverage of each pixel of a `w × h` mask by the closed polygon of `segs` (device pixels,
the mask's top-left at (0, 0)), row by row, in `[0, 1]`. -/
def coverage (segs : Array (Float × Float × Float × Float)) (w h : Nat) : FloatArray := Id.run do
  let stride := w + 2
  let mut acc := FloatArray.mk (Array.replicate (stride * h) 0)
  let wf := w.toFloat
  for s in segs do
    for p in clipX wf s do
      acc := addLine acc w h p
  let mut out := FloatArray.mk (Array.replicate (w * h) 0)
  for y in [0:h] do
    let mut a : Float := 0
    for x in [0:w] do
      a := a + acc.get! (y * stride + x)
      let v := a.abs
      out := out.set! (y * w + x) (if v > 1 then 1 else v)
  return out

/-- A coverage as a byte (0 to 255, rounded). -/
private def byte (v : Float) : UInt8 :=
  let b := (v * 255 + 0.5).floor
  if b ≤ 0 then 0 else if b ≥ 255 then 255 else b.toUInt8

/-- Path data `d` in the viewport `v` filled into a `w × h` mask, one byte of coverage a pixel,
row by row from the top; `none` when the path data is not well formed. -/
def mask (d : String) (v : Viewport) (w h : Nat) : Option ByteArray := do
  let cmds ← parse d
  let cov := coverage (flatten cmds v.transform) w h
  let mut out := ByteArray.emptyWithCapacity (w * h)
  for i in [0:w * h] do
    out := out.push (byte (cov.get! i))
  return out

/-- A mask as RGBA pixels: white, with the mask's byte as alpha (tinted when drawn). -/
def rgba (m : ByteArray) : ByteArray := Id.run do
  let mut out := ByteArray.emptyWithCapacity (4 * m.size)
  for a in m.data do
    out := ((out.push 255).push 255 |>.push 255).push a
  return out

/-- `mask` as RGBA pixels (`rgba`). -/
def fill (d : String) (v : Viewport) (w h : Nat) : Option ByteArray :=
  (mask d v w h).map rgba

end Ideil.Core.PathFill
