/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilArt.Brand
import PILean.Text.Lettering
import PILean.Raster.Stroke

/-!
# The disk-image background

The background of the mounted IDEiL disk-image window, the "Blueprint" design
(`docs/design/images-and-figures.md`): a drafting sheet in the app icon's colours. The paper
is the icon's diagonal gradient; on it a fine grid, a double border with zone marks (1 to 4 across,
A to C down), crop marks, registration targets, centre lines, corner brackets and part circles 1
and 2 around the two icon positions, a gold dimension-style arrow from the app to Applications
labelled DRAG TO INSTALL, teal plates where Finder draws the two labels, a NOTES block at the lower
left and a title block at the lower right with the version and the architecture the build ships.
The window is 640 × 400 points; `background` draws it at one or two pixels a point. The lettering
is PILean's single-stroke lettering (`PILean.Lettering`), so the art needs no font file.

The geometry is the contract with the disk-image layout writer (`scripts/dmg-layout.py`): icons of
128 points, labels of 14 points, IDEiL.app centred at (170, 168) and Applications at (470, 168) in
window points (top-left origin); the label plates are 132 × 24 points with their top at y = 235.
The plates take the luminance at which black and white text have the same contrast, so the label
colour Finder picks reads at about 4.6 to 1 either way.

Coordinates follow the drafting convention of the first drawing of this art: a line of odd width
at a whole coordinate covers the pixels on that coordinate (PILean's pixel `i` is the square from
`i` to `i + 1`, so such a line is drawn half a pixel further on).
-/

namespace IdeilArt.Dmg

open PILean PILean.Raster

/-- The window's content width in points. -/
def width : Nat := 640
/-- The window's content height in points. -/
def height : Nat := 400
/-- Finder's icon size in points. -/
def iconPt : Float := 128
/-- IDEiL.app's centre. -/
def appC : Float × Float := (170, 168)
/-- The Applications link's centre. -/
def appsC : Float × Float := (470, 168)
/-- The outer frame line's inset. -/
def frameOut : Float := 10
/-- The inner frame line's inset. -/
def frameIn : Float := 20
/-- Where Finder starts the label, in points from the top. -/
def labelTop : Float := appC.2 + iconPt / 2 + 3
/-- The label plate's width and height. -/
def plate : Float × Float := (132, 24)
/-- The title block `(x0, y0, x1, y1)`. -/
def titleBlock : Float × Float × Float × Float := (392, 318, 640 - 20, 400 - 20)
/-- The architecture `bundle-app.sh` ships. -/
def defaultArch : String := "arm64"

/-! ### The palette, from the icon's values -/

/-- The tile gradient's light end. -/
def light : Rgba := background.stops[0]!.2
/-- The tile gradient at 0.45. -/
def mid : Rgba := background.at 0.45
/-- The tile gradient's dark end. -/
def dark : Rgba := (background.stops.back?.map (·.2)).getD (rgb 0 0 0)
/-- The paper: the tile gradient, a little calmer. -/
def field : Gradient :=
  { angle := background.angle,
    stops := #[(0, lerp mid light 0.25), (0.55, lerp mid dark 0.35), (1, lerp dark mid 0.15)] }
/-- The drafting ink: a pale teal-white. -/
def line : Rgba := lerp light (rgb 255 255 255) 0.70
/-- The gold's light end. -/
def goldLight : Rgba := gold.stops[0]!.2
/-- The gold's deep end. -/
def goldDeep : Rgba := (gold.stops.back?.map (·.2)).getD (rgb 0 0 0)
/-- The gold in the middle: the lettering's. -/
def goldMid : Rgba := gold.at 0.5
/-- The label plates' fill: black and white text read the same on it. -/
def plateFill : Rgba := withLum (lerp light mid 0.2) balance

/-- The contrast of white and of black label text on the plates. -/
def plateContrast : Float × Float :=
  (contrast (rgb 255 255 255) plateFill, contrast (rgb 0 0 0) plateFill)

/-- The texts of the notes block. -/
def notes : Array String :=
  #["1. DRAG PART (1) ONTO PART (2).", "2. EJECT THE DISK WHEN DONE.",
    "3. OPEN IDEiL FROM APPLICATIONS."]

/-- Every fixed text of the art (the lettering must have a glyph for each character). -/
def fixedText : Array String :=
  #["1234", "ABC", "DRAG TO INSTALL", "(1) → (2)", "NOTES"] ++ notes ++
    #["TITLE", "IDEiL", "A LEAN 4 IDE", "DRAWING", "INSTALL", "VERSION", "ARCH", "SHEET", "1 / 1"]

/-! ### Drawing -/

/-- The drafting ink at alpha `a`. -/
def ink (a : UInt8) : Rgba := rgba line a

/-- A lettering style: the stroke weight (in PILean's units: 1 is 78/1000 of the size) and the
thinnest stroke in pixels. -/
structure Style where
  /-- The weight. -/
  weight : Float
  /-- The thinnest stroke, in pixels. -/
  minStroke : Float

/-- Regular lettering. -/
def regular : Style := ⟨1.077, 1.0⟩
/-- Bold lettering. -/
def bold : Style := ⟨1.80, 1.3⟩
/-- The title's lettering. -/
def titleStyle : Style := ⟨1.03, 1.0⟩

/-- A drawing at `s` pixels a point. -/
structure Sheet where
  /-- The drawing. -/
  d : Draw
  /-- Pixels a point. -/
  s : Float

namespace Sheet

/-- Points to whole pixels. -/
def px (sh : Sheet) (v : Float) : Float := (v * sh.s + 0.5).floor

/-- The thin line's width in pixels. -/
def hair (sh : Sheet) : Float := if sh.s > 1 then max 1 (sh.s / 2).floor else 1

/-- A straight line from `(x0, y0)` to `(x1, y1)` points, `w` pixels wide, in `c`. -/
def ln (sh : Sheet) (x0 y0 x1 y1 : Float) (c : Rgba) (w : Float) : Sheet :=
  let o := if (w + 0.5).floor.toUInt64 % 2 == 1 then 0.5 else 0
  let (ax, ay, bx, by_) := (sh.px x0 + o, sh.px y0 + o, sh.px x1 + o, sh.px y1 + o)
  -- a line along one axis covers its end pixels, as the first drawing's lines do
  let (ax, bx) := if ay == by_ && ax != bx then (min ax bx - o, max ax bx + o) else (ax, bx)
  let (ay, by_) := if ax == bx && ay != by_ then (min ay by_ - o, max ay by_ + o) else (ay, by_)
  { sh with d := sh.d.line #[⟨ax, ay⟩, ⟨bx, by_⟩] (.solid c) w }

/-- The outline of the rectangle with corners `(x0, y0)` and `(x1, y1)` points, `w` pixels wide
inside it, the corner pixels included. -/
def box (sh : Sheet) (x0 y0 x1 y1 : Float) (c : Rgba) (w : Float) (fill : Option Rgba := none) :
    Sheet :=
  let d := sh.d.rectangle (sh.px x0) (sh.px y0) (sh.px x1 + 1) (sh.px y1 + 1) (fill.map .solid)
    (some (.solid c)) w
  { sh with d }

/-- A circle of radius `r` points about `(cx, cy)`, outlined `w` pixels wide inside it. -/
def circle (sh : Sheet) (cx cy r : Float) (c : Rgba) (w : Float) : Sheet :=
  let d := sh.d.ellipse (sh.px (cx - r)) (sh.px (cy - r)) (sh.px (cx + r) + 1)
    (sh.px (cy + r) + 1) none (some (.solid c)) w
  { sh with d }

/-- The sector of the circle of radius `r` about `(cx, cy)` from angle `a0` to `a1` (degrees,
clockwise from the positive x axis), filled. -/
def sector (sh : Sheet) (cx cy r a0 a1 : Float) (c : Rgba) : Sheet :=
  let (x0, y0, x1, y1) := (sh.px (cx - r), sh.px (cy - r), sh.px (cx + r) + 1, sh.px (cy + r) + 1)
  let pts := #[(⟨(x0 + x1) / 2, (y0 + y1) / 2⟩ : Point)] ++ Draw.arcPoints x0 y0 x1 y1 a0 a1
  { sh with d := sh.d.polygon pts (some (.solid c)) }

/-- Text `t` at point `(x, y)` with an anchor (`h`: `l`, `m` or `r`; `v`: `a` the ascender, `t`
the cap top, `m` the middle of the capitals, `s` the baseline), an em of `size` points (cap height
0.73 em), in a style and a paint. -/
def text (sh : Sheet) (x y : Float) (t : String) (size : Float) (paint : Paint)
    (h v : Char) (st : Style := regular) : Sheet :=
  let cap := 0.73 * size * sh.s
  let pxSize := cap / Lettering.capHeight
  let (path, w0) := Lettering.shape t pxSize st.weight
  let w := max w0 st.minStroke
  let adv := Lettering.measure t pxSize
  let ox := x * sh.s - (match h with | 'm' => adv / 2 | 'r' => adv | _ => 0)
  let base := y * sh.s + (match v with
    | 'a' => 0.93 * size * sh.s | 't' => cap | 'm' => cap / 2 | _ => 0)
  let p := path.transform (Affine.translate ox.round base.round)
  let st : Stroke := { width := w, cap := .round, join := .round }
  { sh with d := sh.d.stroke p st paint }

end Sheet

/-- A solid paint. -/
def solid (c : Rgba) : Paint := .solid c

/-- The art at `s` pixels a point (`640 s × 400 s`), for a version and an architecture. -/
def background (s : Nat) (version : String) (arch : String := defaultArch) : Image := Id.run do
  let (w, h) := (width * s, height * s)
  let sf := s.toFloat
  let mut sh : Sheet :=
    { d := (Draw.new w h ⟨0, 0, 0, 0⟩ .srgb).fill (Outline.rect 0 0 w.toFloat h.toFloat)
        (field.paint 0 0 w.toFloat h.toFloat), s := sf }
  let hair := sh.hair
  let (W, H) := (width.toFloat, height.toFloat)
  -- the grid inside the inner frame: a line every 10 points, every 50 stronger
  let (x0, y0, x1, y1) := (frameIn, frameIn, W - frameIn, H - frameIn)
  for i in [0:61] do
    let x := x0 + 10 * i.toFloat
    if x ≤ x1 then
      sh := sh.ln x y0 x y1 (ink (if i % 5 == 0 then 46 else 18)) hair
  for j in [0:37] do
    let y := y0 + 10 * j.toFloat
    if y ≤ y1 then
      sh := sh.ln x0 y x1 y (ink (if j % 5 == 0 then 46 else 18)) hair
  -- the double frame
  sh := sh.box frameOut frameOut (W - frameOut) (H - frameOut) (ink 150) hair
  sh := sh.box frameIn frameIn (W - frameIn) (H - frameIn) (ink 210) (sh.px 1.5)
  -- zones: 1 to 4 across, A to C down, in the band between the frame lines
  let band := (frameOut + frameIn) / 2
  let mut zones : Array (Float × Float × String) := #[]
  for i in [0:4] do
    let cx := frameIn + (W - 2 * frameIn) * (i.toFloat + 0.5) / 4
    zones := zones.push (cx, band, toString (i + 1)) |>.push (cx, H - band, toString (i + 1))
    if i > 0 then
      let bx := frameIn + (W - 2 * frameIn) * i.toFloat / 4
      sh := sh.ln bx frameOut bx frameIn (ink 150) hair
      sh := sh.ln bx (H - frameIn) bx (H - frameOut) (ink 150) hair
  for j in [0:3] do
    let cy := frameIn + (H - 2 * frameIn) * (j.toFloat + 0.5) / 3
    let z := ["A", "B", "C"][j]!
    zones := zones.push (band, cy, z) |>.push (W - band, cy, z)
    if j > 0 then
      let by_ := frameIn + (H - 2 * frameIn) * j.toFloat / 3
      sh := sh.ln frameOut by_ frameIn by_ (ink 150) hair
      sh := sh.ln (W - frameIn) by_ (W - frameOut) by_ (ink 150) hair
  -- crop marks at the four outer corners
  for (cx, sx) in [(frameOut, -1.0), (W - frameOut, 1.0)] do
    for (cy, sy) in [(frameOut, -1.0), (H - frameOut, 1.0)] do
      sh := sh.ln (cx + sx * 2) cy (cx + sx * 9) cy (ink 200) hair
      sh := sh.ln cx (cy + sy * 2) cx (cy + sy * 9) (ink 200) hair
  -- registration targets on the icons' centre line, inside the left and right frame
  for (cx, cy) in [(frameIn + 14, appC.2), (W - frameIn - 14, appsC.2)] do
    let r := 4.0
    sh := sh.circle cx cy r (ink 210) hair
    sh := sh.ln (cx - r - 3) cy (cx + r + 3) cy (ink 210) hair
    sh := sh.ln cx (cy - r - 3) cx (cy + r + 3) (ink 210) hair
    sh := sh.sector cx cy r 0 90 (ink 210)
    sh := sh.sector cx cy r 180 270 (ink 210)
  -- centre lines (long dash, short dash) through each part; brackets at the envelope's corners
  let r := iconPt / 2
  let dashdot := fun (sh : Sheet) (xa ya xb yb : Float) => Id.run do
    let len := Float.sqrt ((xb - xa) ^ 2 + (yb - ya) ^ 2)
    let (ux, uy) := ((xb - xa) / len, (yb - ya) / len)
    let pat : Array (Float × Bool) := #[(12, true), (3, false), (2, true), (3, false)]
    let mut (t, i, out) := (0.0, 0, sh)
    for _ in [0:200] do
      if t ≥ len then break
      let (n, on) := pat[i % 4]!
      let e := min len (t + n)
      if on then
        out := out.ln (xa + ux * t) (ya + uy * t) (xa + ux * e) (ya + uy * e) (ink 120) hair
      t := e
      i := i + 1
    return out
  for (cx, cy) in [appC, appsC] do
    sh := dashdot sh (cx - r - 12) cy (cx + r + 12) cy
    sh := dashdot sh cx (cy - r - 14) cx (cy + r + 2)
    for sx in [-1.0, 1.0] do
      for sy in [-1.0, 1.0] do
        let (X, Y) := (cx + sx * (r + 4), cy + sy * (r + 4))
        sh := sh.ln X Y (X - sx * 8) Y (ink 170) hair
        sh := sh.ln X Y X (Y - sy * 8) (ink 170) hair
  -- part circles with leaders to the envelope's upper-left corner
  let mut balloons : Array (Float × Float × String) := #[]
  for (n, (cx, cy)) in [(1, appC), (2, appsC)] do
    let (bx, by_) := (cx - r - 20, cy - r - 22)
    sh := sh.ln (bx + 5) (by_ + 5) (cx - r - 4) (cy - r - 4) (ink 170) hair
    sh := sh.circle bx by_ 8 (ink 220) (sh.px 1)
    balloons := balloons.push (bx, by_, toString n)
  -- the dimension-style arrow between the parts, deep gold at the app, light at Applications
  let (ax0, ax1, ay) := (appC.1 + r + 22, appsC.1 - r - 22, appC.2)
  let shaft := Outline.rect (sh.px ax0) (sh.px ay - sh.px 1)
    (sh.px (ax1 - 10) - sh.px ax0) (sh.px 2)
  let d := sh.d.fill shaft
    (.linear ⟨sh.px ax0, 0⟩ ⟨sh.px (ax1 - 10), 0⟩ #[⟨0, goldDeep⟩, ⟨1, goldLight⟩])
  let d := d.polygon #[⟨sh.px ax1 + 0.5, sh.px ay + 0.5⟩,
    ⟨sh.px (ax1 - 14) + 0.5, sh.px (ay - 5) + 0.5⟩,
    ⟨sh.px (ax1 - 14) + 0.5, sh.px (ay + 5) + 0.5⟩]
    (some (solid goldLight))
  sh := { sh with d }
  for (xx, gc) in [(ax0, goldDeep), (ax1, goldLight)] do
    sh := sh.ln xx (ay - 12) xx (ay + 12) (rgba gc 230) (sh.px 1)
  sh := sh.circle ax0 ay 3 goldDeep (sh.px 1)
  -- the label plates
  let (pw, ph) := plate
  for (cx, _) in [appC, appsC] do
    let (px0, py0, px1, py1) := (sh.px (cx - pw / 2), sh.px labelTop, sh.px (cx + pw / 2) + 1,
      sh.px (labelTop + ph) + 1)
    let d := sh.d.roundedRectangle px0 py0 px1 py1 (sh.px 4) (some (solid plateFill))
      (some (solid (ink 120))) hair
    sh := { sh with d }
  -- the title block
  let (tx0, ty0, tx1, ty1) := titleBlock
  sh := sh.box tx0 ty0 tx1 ty1 (ink 220) (sh.px 1) (fill := some (rgba dark 150))
  let split := ty0 + 34
  sh := sh.ln tx0 split tx1 split (ink 200) hair
  let cells := #[("DRAWING", "INSTALL"), ("VERSION", version), ("ARCH", arch), ("SHEET", "1 / 1")]
  let widths := #[66.0, 66, 52, (tx1 - tx0) - 184]
  let mut x := tx0
  for cw in widths.pop do
    x := x + cw
    sh := sh.ln x split x ty1 (ink 200) hair
  -- the lettering, last, over every line
  for (zx, zy, t) in zones do
    sh := sh.text zx zy t 6.5 (solid (ink 170)) 'm' 'm'
  for (bx, by_, t) in balloons do
    sh := sh.text bx by_ t 9 (solid (ink 240)) 'm' 'm' bold
  let mx := (ax0 + ax1) / 2
  sh := sh.text mx (ay - 11) "DRAG TO INSTALL" 10 (solid goldMid) 'm' 's' bold
  sh := sh.text mx (ay + 10) "(1) → (2)" 8.5 (solid (ink 200)) 'm' 't'
  let (nx, ny) := (frameIn + 10, ty0 + 8)
  sh := sh.text nx ny "NOTES" 7.5 (solid (ink 220)) 'l' 'a' bold
  for i in [0:notes.size] do
    sh := sh.text nx (ny + 13 + i.toFloat * 11) notes[i]! 7.5 (solid (ink 190)) 'l' 'a'
  sh := sh.text (tx0 + 5) (ty0 + 4) "TITLE" 6 (solid (ink 170)) 'l' 'a'
  -- the title in the turnstile's gold, across its own box
  let tsize := 19.0
  let tcap := 0.73 * tsize * sf
  let tadv := Lettering.measure "IDEiL" (tcap / Lettering.capHeight)
  let (gx0, gy1) := ((tx0 + 40) * sf, (ty0 + 26) * sf)
  sh := sh.text (tx0 + 40) (ty0 + 26) "IDEiL" tsize (gold.paint gx0 (gy1 - tcap) (gx0 + tadv) gy1)
    'l' 's' titleStyle
  sh := sh.text (tx1 - 7) (ty0 + 26) "A LEAN 4 IDE" 8.5 (solid (ink 230)) 'r' 's'
  x := tx0
  for i in [0:cells.size] do
    let (k, v) := cells[i]!
    sh := sh.text (x + 5) (split + 4) k 6 (solid (ink 170)) 'l' 'a'
    sh := sh.text (x + 5) (ty1 - 7) v 9 (solid (ink 240)) 'l' 's' bold
    x := x + widths[i]!
  return sh.d.toImage .rgb

/-- The characters of `t` the lettering has no glyph for. -/
def missing (t : String) : List Char := Lettering.missing t

/-- Whether the 1× art shows the plate colour in the middle of both label rows. -/
def platesAtRows (b1 : Image) : Bool :=
  let y := (labelTop + plate.2 / 2).toUInt64.toNat
  [appC.1, appsC.1].all fun cx =>
    let c := b1.getpixel cx.toUInt64.toNat y
    c.r == plateFill.r && c.g == plateFill.g && c.b == plateFill.b

end IdeilArt.Dmg
