/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Fill of SVG paths

This module is a pure anti-aliased rasterizer for SVG path data. The paths of the rendered formulas
become alpha masks at device pixels. Examples are the surd of a square root, stretchy delimiters,
accents and arrows, braces and the strokes of a cancel. The GUI stores the masks as bitmaps and
tints them with the ink color when it draws them.

## Main definitions

* `Cmd`, `parse`: path data as absolute moves, lines, cubic and quadratic Béziers and closes. The
  parser accepts each command of the path grammar of SVG 1.1, absolute and relative. Arcs become
  cubic Béziers.
* `Viewport`, `Viewport.transform`: the viewport rules of SVG. A `viewBox` is drawn into a rectangle
  with a `preserveAspectRatio` (`none`, or an alignment with `meet` or `slice`). It is reflected in
  the rectangle when `mirror` is set.
* `flatten`: the commands under a transform as line segments. Curves are cut so that no point is
  more than `tolerance` device pixels from the curve.
* `coverage`: the area of each pixel in the path under the non-zero rule. It is exact along each of
  the `subRows` sample lines in a row of pixels.
* `fill`: path data drawn into a `w × h` pixel mask (`mask`, one byte for each pixel), and `rgba`,
  the mask as white pixels with that alpha (the input of the image store of the GUI).

## Implementation notes

The function samples each row of pixels on `subRows` horizontal lines. On each line, it sorts the
crossings of the edges of the path. The spans where the winding number is not zero (the default
`nonzero` fill rule of SVG) add their exact length in each pixel. Thus, the coverage is exact along
a line, and the error across lines is at most half a sample line, 1/32 of a pixel.

Parts that overlap count one time. The surd of KaTeX draws its vinculum two times (the top of the
outline and a separate bar). An accumulation of signed areas counts it two times at its anti-aliased
edges. Spans are cut at the left and right edges of the mask. Thus, a path much wider than its mask
(a stretchy image clipped to its box) fills the mask in the same way as when it is drawn whole.

## References

* SVG 1.1, 8.3 "Path data" (the grammar, the arc parameterization of appendix F.6) and 7.8 "The
  `preserveAspectRatio` attribute".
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

/-- `c` is a separator of path data (white space or a comma). -/
private def isSep (c : Char) : Bool := c == ' ' || c == ',' || c == '\n' || c == '\t' || c == '\r'

/-- `n` as a float, times `10 ^ e`. -/
private def scaled (n : Nat) (e : Int) : Float :=
  if e ≥ 0 then n.toFloat * Float.pow 10 e.toNat.toFloat
  else n.toFloat / Float.pow 10 (-e).toNat.toFloat

/-- A number of path data at `i` (the separators before it are skipped). The number has an optional
sign, digits with at most one point, and an optional exponent. The result is the number and the
position after it. As the grammar of SVG reads them, `1.5.5` is two numbers, and so is `1-2`. -/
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

/-- The cubic Béziers of the elliptical arc of SVG from (x1, y1) to (x2, y2). The arc has the radii
`rx ry`, the ellipse turned by `phi` degrees, and the two flags (SVG 1.1 appendix F.6). There is one
Bézier for each quarter turn or less. The result is a line when a radius is zero. -/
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

/-- The commands of the path data `d` in absolute coordinates, or `none` when the data is not well
formed. (SVG then draws the path up to the error, but a back end that must not approximate draws
nothing.) `H`, `V`, `S`, `T` and `A` become lines and Béziers. A command letter can have more than
one set of arguments after it, and the further pairs of a move are lines. -/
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
  /-- Reflected in the rectangle (left and right swapped). -/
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

/-- The maximum distance, in device pixels, between the flattened segments and a curve. -/
def tolerance : Float := 0.02

/-- The number of segments that keep a curve in `tolerance` when its second differences go up to
`dd`. `dd` is the largest second difference of the control points, times the degree factor of the
curve. -/
private def pieces (dd : Float) : Nat :=
  let n := (dd / (8 * tolerance)).sqrt.ceil
  if n.isNaN || n < 1 then 1 else if n > 1000 then 1000 else n.toUInt64.toNat

/-- The commands under the map `(sx, sy, tx, ty)` as line segments `(x0, y0, x1, y1)`. Each subpath
is closed, as a fill closes it. -/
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

/-- Sub-rows a pixel row is sampled at. -/
def subRows : Nat := 16

/-- Add `v` times the length of `[a, b)` inside each pixel `[i, i + 1)` of row `base` (of `w`
pixels) to `cov`. -/
private def addSpan (cov : FloatArray) (base w : Nat) (a b v : Float) : FloatArray := Id.run do
  let wf := w.toFloat
  let a := if a < 0 then 0 else if a > wf then wf else a
  let b := if b < 0 then 0 else if b > wf then wf else b
  if b ≤ a then return cov
  let ia := a.floor.toUInt64.toNat
  let ib := b.ceil.toUInt64.toNat
  let mut cov := cov
  for i in [ia:min ib w] do
    let lo := max a i.toFloat
    let hi := min b (i.toFloat + 1)
    if hi > lo then cov := cov.set! (base + i) (cov.get! (base + i) + v * (hi - lo))
  return cov

/-- The coverage of each pixel of a `w × h` mask by the closed polygon of `segs`, under the non-zero
rule, row by row, in `[0, 1]`. The coordinates are device pixels, with the top-left of the mask at
(0, 0). -/
def coverage (segs : Array (Float × Float × Float × Float)) (w h : Nat) : FloatArray := Id.run do
  -- the segments crossing each pixel row
  let mut rows : Array (Array Nat) := Array.replicate h #[]
  for hs : i in [0:segs.size] do
    let (_, y0, _, y1) := segs[i]
    if y0 == y1 then continue
    let lo := min y0 y1
    let hi := max y0 y1
    if hi ≤ 0 || lo ≥ h.toFloat then continue
    let r0 := if lo < 0 then 0 else lo.floor.toUInt64.toNat
    let r1 := min h hi.ceil.toUInt64.toNat
    for r in [r0:r1] do rows := rows.modify r (·.push i)
  -- the coverage built unboxed (an `Array Float` would hold a pointer a pixel)
  let mut cov := FloatArray.emptyWithCapacity (w * h)
  for _ in [0:w * h] do cov := cov.push 0
  let v := 1 / subRows.toFloat
  for y in [0:h] do
    let idx := rows[y]!
    if idx.isEmpty then continue
    for s in [0:subRows] do
      let yc := y.toFloat + (s.toFloat + 0.5) * v
      -- where the row's sample line crosses the edges, with the edges' directions
      let mut xs : Array (Float × Int) := #[]
      for i in idx do
        let (x0, y0, x1, y1) := segs[i]!
        let (ya, yb, dir) := if y0 < y1 then (y0, y1, (1 : Int)) else (y1, y0, -1)
        if ya ≤ yc && yc < yb then
          xs := xs.push (x0 + (x1 - x0) * (yc - y0) / (y1 - y0), dir)
      if xs.isEmpty then continue
      xs := xs.qsort (fun p q => p.1 < q.1)
      -- the spans where the winding number is not zero
      let mut wind : Int := 0
      let mut start : Float := 0
      for (x, d) in xs do
        let before := wind
        wind := wind + d
        if before == 0 && wind != 0 then start := x
        else if before != 0 && wind == 0 then cov := addSpan cov (y * w) w start x v
  -- clamped in place (`FloatArray.data` would box every pixel)
  for i in [0:w * h] do
    if cov.get! i > 1 then cov := cov.set! i 1
  return cov

/-- A coverage as a byte (0 to 255, rounded). -/
private def byte (v : Float) : UInt8 :=
  let b := (v * 255 + 0.5).floor
  if b ≤ 0 then 0 else if b ≥ 255 then 255 else b.toUInt8

/-- The path data `d` in the viewport `v`, filled into a `w × h` mask. The mask has one byte of
coverage for each pixel, row by row from the top. The result is `none` when the path data is not
well formed. -/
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
  for i in [0:m.size] do
    out := ((out.push 255).push 255 |>.push 255).push (m.get! i)
  return out

/-- `mask` as RGBA pixels (`rgba`), written directly from the coverage. When it works, it uses 12
bytes for each pixel (the float of the coverage and the four bytes of the pixel), and nothing is
boxed. -/
def fill (d : String) (v : Viewport) (w h : Nat) : Option ByteArray := do
  let cmds ← parse d
  let cov := coverage (flatten cmds v.transform) w h
  let mut out := ByteArray.emptyWithCapacity (4 * w * h)
  for i in [0:w * h] do
    out := ((out.push 255).push 255 |>.push 255).push (byte (cov.get! i))
  return out

end Ideil.Core.PathFill
