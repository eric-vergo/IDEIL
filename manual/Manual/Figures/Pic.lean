/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import PILean
import PILean.Trust.Attr
import PILeanVersoManual.Themes
import Manual.Figures.Style

/-!
# The manual's figures as values

`Pic` is the type of every figure of the manual: a size and a drawing as a function of the
theme's `Palette`. The manual's build writes it as two SVG files, the light drawing and the
dark one (`PILeanVerso.SiteOutputs`), which the page shows by its theme; the contact sheet of the
figures draws the same shapes as pixels (`Pic.toImage`).

The helpers below are the vocabulary the figures share: boxes, labels, arrows, numbered callouts
and the drawing of a graph PILean laid out, all in the sizes and colours of
`Manual.Figures.Style`.
-/

namespace IdeilManual.Figures

open PILean PILean.Canvas PILean.Trust PILean.Graph PILean.Svg

/-- A figure of the manual: its size in SVG units and its drawing in a theme. -/
structure Pic where
  /-- The width. -/
  width : Float
  /-- The height. -/
  height : Float
  /-- The text alternative: what a reader who cannot see the picture needs to know from it. -/
  alt : String
  /-- The drawing in a theme's colours. -/
  draw : Palette → Shape

/-- The figure's SVG in a theme. -/
def Pic.svg (p : Pic) (pal : Palette) : String := (p.draw pal).toSvg p.width p.height fontFamily

/-- The figure's SVG output in a theme, with the file name suffix `name`. -/
def Pic.output (p : Pic) (name : String) (pal : Palette) : Output :=
  let svg := (p.svg pal).toUTF8
  { name, format := .svg, bytes := fun _ => .ok svg, spec := svg }

/-- A figure is written as its light SVG. -/
instance : ToOutputs Pic where
  outputs p := #[p.output "" light]

/-- On the manual's pages a figure has a light and a dark SVG. -/
instance : PILeanVerso.SiteOutputs Pic where
  siteOutputs p := #[p.output "" light, p.output "-dark" dark]

/-- The figure as pixels at `scale` pixels a unit on `bg`, text drawn by PILean's lettering. -/
def Pic.toImage (p : Pic) (pal : Palette) (scale : Float := 1) : Image :=
  let w := (p.width * scale).ceil.toUInt64.toNat
  let h := (p.height * scale).ceil.toUInt64.toNat
  (Shape.group #[p.draw pal] (Affine.scale scale scale)).toImage w h TextEngine.lettering pal.page

/-! ### Shapes -/

/-- A rounded box. -/
def box (x y w h : Float) (fill : Option Rgba) (line : Option Rgba) (r : Float := sizes.radius)
    (width : Float := sizes.stroke) (dash : Array Float := #[]) : Shape :=
  .path (Outline.roundedRect x y w h r) (fill.map .solid)
    (line.map fun c => { ink := c, width, dash })

/-- A line of text at its baseline point. -/
def label (s : String) (x y : Float) (ink : Rgba) (size : Float := sizes.text)
    (anchor : Anchor := .start) (weight : Float := 1) : Shape :=
  .text s ⟨x, y⟩ size ink anchor weight

/-- Text centred in a box of height `h` at `y` (its baseline a third of the size below the
middle). -/
def centred (s : String) (cx y h : Float) (ink : Rgba) (size : Float := sizes.text)
    (weight : Float := 1) : Shape :=
  label s cx (y + h / 2 + size * 0.34) ink size .middle weight

/-- A filled arrowhead at `tip`, pointing along the direction from `from_` to `tip`. -/
def arrowHead (from_ tip : Point) (ink : Rgba) (len : Float := 8) (half : Float := 4) : Shape :=
  let d := tip - from_
  let n := d.norm
  if n == 0 then .group #[] else
  let u : Point := ⟨d.x / n, d.y / n⟩
  let b : Point := ⟨tip.x - u.x * len, tip.y - u.y * len⟩
  let l : Point := ⟨b.x - u.y * half, b.y + u.x * half⟩
  let r : Point := ⟨b.x + u.y * half, b.y - u.x * half⟩
  .path (((Outline.empty.moveTo tip).lineTo l).lineTo r).close (some (.solid ink))

/-- A line through `ps` with an arrowhead at its end. -/
def arrow (ps : Array Point) (ink : Rgba) (width : Float := sizes.stroke)
    (dash : Array Float := #[]) : Shape :=
  if ps.size < 2 then .group #[] else
  let tip := ps[ps.size - 1]!
  let prev := ps[ps.size - 2]!
  let d := tip - prev
  let n := d.norm
  let stop : Point := if n == 0 then tip else ⟨tip.x - d.x / n * 6, tip.y - d.y / n * 6⟩
  .group #[
    .path (Outline.polyline (ps.pop.push stop)) none (some { ink, width, dash, join := "round" }),
    arrowHead prev tip ink]

/-- A numbered callout: a gold disc with the number, ringed in the page's colour so it stands out
on any picture. -/
def callout (n : Nat) (c : Point) (pal : Palette) : Shape :=
  let r := sizes.calloutRadius
  .group #[
    .path (circle c (r + 2)) (some (.solid pal.page)),
    .path (circle c r) (some (.solid pal.gold)),
    label (toString n) c.x (c.y + sizes.callout * 0.36) pal.onGold sizes.callout .middle 1.5]

/-- The status marks IDEiL draws as glyphs that PILean's lettering has no letter for (`✓`, `✗`,
`⊘`, `⟳`, `⚠`), drawn as shapes centred at `c` in a square of side `size`, so a figure can show
them in every output. -/
def glyphIcon (ch : Char) (c : Point) (size : Float) (ink : Rgba) : Option Shape :=
  let k := size / 2
  let p (x y : Float) : Point := ⟨c.x + x * k, c.y + y * k⟩
  let line : Line := { ink, width := max 1.4 (size / 8), cap := "round", join := "round" }
  let stroke (ps : Array Point) : Shape := .path (Outline.polyline ps) none (some line)
  match ch with
  | '✓' => some (stroke #[p (-0.62) 0.02, p (-0.18) 0.48, p 0.66 (-0.5)])
  | '✗' =>
    some (.group #[stroke #[p (-0.5) (-0.5), p 0.5 0.5], stroke #[p 0.5 (-0.5), p (-0.5) 0.5]])
  | '⊘' => some (.group #[.path (circle c (0.62 * k)) none (some line),
      stroke #[p (-0.44) 0.44, p 0.44 (-0.44)]])
  | '⟳' =>
    let arc := (List.range 13).toArray.map fun i =>
      let a := -1.2 + i.toFloat * 0.42
      p (0.6 * Float.cos a) (0.6 * Float.sin a)
    let tip := arc[arc.size - 1]!
    some (.group #[stroke arc, arrowHead arc[arc.size - 2]! tip ink (size / 3) (size / 5)])
  | '⚠' => some (.group #[
      .path ((((Outline.empty.moveTo (p 0 (-0.66))).lineTo (p 0.7 0.56)).lineTo
        (p (-0.7) 0.56)).close) none (some line),
      stroke #[p 0 (-0.2), p 0 0.18], .path (circle (p 0 0.38) (size / 14)) (some (.solid ink))])
  | _ => none

/-- A mark such as `K✗` or `⚠N`, centred on `cx` with its baseline at `y`: letters as text, the
glyphs of `glyphIcon` as shapes. -/
def markShape (mark : String) (cx y : Float) (ink : Rgba) (size : Float := sizes.text)
    (weight : Float := 1.4) : Shape := Id.run do
  let parts := mark.toList.toArray
  let widthOf (ch : Char) : Float :=
    if (glyphIcon ch ⟨0, 0⟩ size ink).isSome then size * 0.95 else textWidth ch.toString size
  let total := parts.foldl (fun w ch => w + widthOf ch) 0
  let mut x := cx - total / 2
  let mut out : Array Shape := #[]
  for ch in parts do
    let w := widthOf ch
    match glyphIcon ch ⟨x + w / 2, y - size * 0.36⟩ (size * 0.8) ink with
    | some icon => out := out.push icon
    | none => out := out.push (label ch.toString x y ink size .start weight)
    x := x + w
  return .group out

/-- The rectangle `(x, y, w, h)` with every hole of `holes` cut out (each hole drawn the other way
round, so the non-zero rule leaves it empty). -/
def veilPath (x y w h : Float) (holes : Array (Float × Float × Float × Float)) : Path :=
  let outer := ((((Outline.empty.moveTo ⟨x, y⟩).lineTo ⟨x + w, y⟩).lineTo ⟨x + w, y + h⟩).lineTo
    ⟨x, y + h⟩).close
  holes.foldl (init := outer) fun p (hx, hy, hw, hh) =>
    ((((p.moveTo ⟨hx, hy⟩).lineTo ⟨hx, hy + hh⟩).lineTo ⟨hx + hw, hy + hh⟩).lineTo
      ⟨hx + hw, hy⟩).close

/-! ### Graphs laid out by PILean -/

/-- How a node of a laid-out graph is drawn: its fill, outline, label colour and an optional
second line. -/
structure NodeLook where
  /-- The fill. -/
  fill : Rgba
  /-- The outline. -/
  line : Rgba
  /-- The label's colour. -/
  ink : Rgba
  /-- A second, smaller line under the label. -/
  note : String := ""
  /-- The label's weight. -/
  weight : Float := 1.2

/-- A graph's layout drawn in the manual's style, offset by `(dx, dy)`: edges first (their
routes and arrowheads in `edgeInk e`), then the nodes as rounded boxes with their labels. -/
def drawLayout (l : Layout) (look : Nat → NodeLook) (edgeInk : RoutedEdge → Rgba)
    (pal : Palette) (dx dy : Float := 0) : Shape :=
  let edges := l.edges.map fun e =>
    let ink := edgeInk e
    let head := match e.head with
      | some h => #[Shape.path h (some (.solid ink))]
      | none => #[]
    Shape.group (#[.path e.path none (some { ink, width := sizes.stroke })] ++ head)
  let nodes := l.nodes.map fun n =>
    let k := look n.index
    let b := n.box
    let two := !k.note.isEmpty
    let y0 := if two then b.y0 + b.height / 2 - 3 else b.y0 + b.height / 2 + sizes.text * 0.34
    Shape.group (#[box b.x0 b.y0 b.width b.height (some k.fill) (some k.line),
      label n.label (b.x0 + b.width / 2) y0 k.ink sizes.text .middle k.weight] ++
      (if two then #[label k.note (b.x0 + b.width / 2) (y0 + sizes.small + 2) pal.muted
        sizes.small .middle] else #[]))
  .group (edges ++ nodes) (Affine.translate dx dy)

end IdeilManual.Figures
