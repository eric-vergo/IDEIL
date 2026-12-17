/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.FileIcons
import PILean.Raster.Draw

/-!
# The drawn file icons

IDEiL's own file-type icons (`Ideil.UI.FileIcon`), each a Lean value: shapes on a grid of 16 units,
one unit a pixel at 16 pixels, drawn by PILean at any size (`render`). The set has one style:

* **Shape first.** A file is a single bold mark that names its kind (the turnstile ⊢ of a proof for
  Lean, `#` for Markdown, braces for JSON, a prompt for shell scripts, letters for the C family);
  straight parts are two units thick and lie on whole units, so they are crisp at 16 and 32 pixels.
  A folder is the outline of a folder over a translucent fill of its colour, like the Codicons'
  folders it sits beside; a special folder carries a small mark of what it holds.
* **Colour second.** Each icon has one hue (`Hue`) at two lightnesses, one for dark themes and one
  for light ones, each at least 4 to 1 against the side bar (OKLCH lightness 0.76 on dark, about
  0.52 on light, chosen with PILean's `Rgba.ofOkLch` and kept here as 8-bit values so the pictures
  do not depend on a library's trigonometry).
* **Nobody's logo.** The marks are generic signs (brackets, a prompt, letters, a chain, a padlock,
  waves) or IDEiL's own turnstile; none copies a project's trademark (no Lean, Python, Git,
  JavaScript, Markdown or TeX logo).

`all` lists the specs in the order of `Ideil.UI.FileIcon.all`; `bitmaps` draws them at the sizes the
GUI stores (16 and 32 pixels, light and dark) and `writeStore` writes them in the file the GUI reads
(`IdeilGui.FileIconStore`).
-/

namespace IdeilArt.FileIcons

open PILean PILean.Raster Ideil.UI

/-- A hue: its colour on dark themes and on light ones. -/
structure Hue where
  /-- On a dark theme. -/
  dark : Rgba
  /-- On a light theme. -/
  light : Rgba

/-- The colour `0xRRGGBB`, opaque. -/
def hex (v : Nat) : Rgba :=
  ⟨(v / 65536 % 256).toUInt8, (v / 256 % 256).toUInt8, (v % 256).toUInt8, 255⟩

/-- Lean's blue. -/
def blue : Hue := ⟨hex 0x6DB6FF, hex 0x1F6CB0⟩
/-- A lighter, greener blue. -/
def sky : Hue := ⟨hex 0x51BFEE, hex 0x0074A0⟩
/-- Indigo. -/
def indigo : Hue := ⟨hex 0x99AAFF, hex 0x5460B3⟩
/-- Teal: Lake's colour. -/
def teal : Hue := ⟨hex 0x57C5C5, hex 0x007A7B⟩
/-- A grey-blue. -/
def slate : Hue := ⟨hex 0x95B8C1, hex 0x4E6F77⟩
/-- Green. -/
def green : Hue := ⟨hex 0x79C77C, hex 0x2E7C35⟩
/-- Olive. -/
def olive : Hue := ⟨hex 0xAFB965, hex 0x737C24⟩
/-- Yellow. -/
def yellow : Hue := ⟨hex 0xCDAF33, hex 0x8D7200⟩
/-- Orange. -/
def orange : Hue := ⟨hex 0xF99549, hex 0xA74A00⟩
/-- Red. -/
def red : Hue := ⟨hex 0xFF8578, hex 0xB33832⟩
/-- Rose. -/
def rose : Hue := ⟨hex 0xF589B6, hex 0xA4406D⟩
/-- Purple. -/
def purple : Hue := ⟨hex 0xC699F8, hex 0x7C50A8⟩
/-- Violet. -/
def violet : Hue := ⟨hex 0xB0A0FF, hex 0x6A57B3⟩
/-- Brown. -/
def brown : Hue := ⟨hex 0xD3A784, hex 0x875F3E⟩
/-- Gold. -/
def gold : Hue := ⟨hex 0xDCA744, hex 0x9C6A00⟩
/-- A neutral grey. -/
def grey : Hue := ⟨hex 0xA9B3BA, hex 0x616A71⟩

/-- How much of the hue a layer shows: all of it, or a translucent fill. -/
inductive Tone where
  /-- The hue, opaque. -/
  | full
  /-- The hue at alpha 0.35 (folder fills). -/
  | soft
  /-- The hue at alpha 0.7 (an open folder's front panel, over the back panel's outline). -/
  | mid
deriving BEq, Inhabited

/-- One layer: a filled shape (under a fill rule) or a stroked line (its width in units, round
caps and joins), in a tone. -/
inductive Layer where
  /-- A filled path. -/
  | fill (p : Path) (tone : Tone := .full) (rule : FillRule := .nonZero)
  /-- A stroked path. -/
  | stroke (p : Path) (width : Float) (tone : Tone := .full)

/-- An icon: its hue and its layers, drawn in order. -/
structure Spec where
  /-- The hue. -/
  hue : Hue
  /-- The layers. -/
  layers : Array Layer

/-! ### Shapes on the 16-unit grid -/

/-- The rectangle with top-left `(x, y)`, `w × h`, corners rounded by `r`. -/
def box (x y w h : Float) (r : Float := 0) : Path := Outline.roundedRect x y w h r

/-- The closed polygon through the points. -/
def poly (pts : Array (Float × Float)) : Path :=
  (Outline.polyline (pts.map fun (x, y) => ⟨x, y⟩)).close

/-- The open polyline through the points. -/
def path (pts : Array (Float × Float)) : Path := Outline.polyline (pts.map fun (x, y) => ⟨x, y⟩)

/-- The circle of radius `r` about `(cx, cy)`. -/
def circle (cx cy r : Float) : Path := Outline.ellipse ⟨cx, cy⟩ r r

/-- The arc of the circle of radius `r` about `(cx, cy)` from angle `a0` to `a1` (degrees,
clockwise from the positive x axis on screen). -/
def arc (cx cy r a0 a1 : Float) : Path :=
  Outline.polyline (Draw.arcPoints (cx - r) (cy - r) (cx + r) (cy + r) a0 a1 0.02)

/-- A sine wave from `x0` to `x1` about height `y`, of amplitude `a` and period `p`. -/
def wave (x0 x1 y a p : Float) : Path :=
  path ((Array.range 33).map fun i =>
    let x := x0 + (x1 - x0) * i.toFloat / 32
    (x, y - a * Float.sin ((x - x0) / p * 2 * 3.141592653589793)))

/-- A folder: its outline (one unit wide) over a translucent fill, closed or open. -/
def folderLayers (open_ : Bool) : Array Layer :=
  if open_ then
    -- the back panel with its tab, and the front panel tilted forward
    let back := poly #[(1.5, 13.5), (1.5, 3.5), (5.5, 3.5), (7, 5), (12.5, 5), (12.5, 7)]
    let front := poly #[(1.5, 13.5), (4, 7.5), (15, 7.5), (12.5, 13.5)]
    #[.fill back .soft, .stroke back 1, .fill front .mid, .stroke front 1]
  else
    let body := poly #[(1.5, 3.5), (5.5, 3.5), (7, 5), (14.5, 5), (14.5, 13.5), (1.5, 13.5)]
    #[.fill body .soft, .stroke body 1, .stroke (path #[(1.5, 6.5), (14.5, 6.5)]) 1]

/-- A folder with a mark on its lower right. -/
def folderWith (hue : Hue) (open_ : Bool) (mark : Array Layer) : Spec :=
  ⟨hue, folderLayers open_ ++ mark⟩

/-- The turnstile ⊢: a vertical bar `w` wide from `(x, y0)` to `y1` and a bar `w` high from it to
`x1`, centred at height `ym`. -/
def turnstile (x y0 y1 x1 ym w : Float) : Path :=
  (box x y0 w (y1 - y0)).append (box x (ym - w / 2) (x1 - x) w)

/-! ### The set -/

/-- Lean source: IDEiL's turnstile, the sign of a proved goal. -/
def lean : Spec := ⟨blue, #[.fill (turnstile 3 2 14 13 8 2)]⟩

/-- A Verso document: a page holding a small turnstile. -/
def verso : Spec :=
  let page := poly #[(3.5, 1.5), (9.5, 1.5), (12.5, 4.5), (12.5, 14.5), (3.5, 14.5)]
  ⟨sky, #[.fill page .soft, .stroke page 1,
    .stroke (path #[(9.5, 1.5), (9.5, 4.5), (12.5, 4.5)]) 1,
    .fill (turnstile 5 6 13 11 9.5 2)]⟩

/-- Lake's build file: waves on a lake. -/
def lakefile : Spec :=
  ⟨teal, #[.stroke (wave 2 14 5 1.4 6) 2, .stroke (wave 2 14 10.5 1.4 6) 2]⟩

/-- Lake's manifest: a padlock, the packages' pinned versions. -/
def manifest : Spec :=
  ⟨teal, #[.stroke (arc 8 6.5 3 180 360 |>.append (path #[(5, 6.5), (5, 8)]) |>.append
      (path #[(11, 6.5), (11, 8)])) 2, .fill (box 3 8 10 7 1.5)]⟩

/-- The toolchain pin: two links of a chain. -/
def toolchain : Spec :=
  let link := fun (cx cy : Float) =>
    (box (cx - 4.5) (cy - 2.5) 9 5 2.5).transform
      ((Affine.translate cx cy).comp
        ((Affine.rotate (-0.785398)).comp (Affine.translate (-cx) (-cy))))
  ⟨slate, #[.stroke (link 5.6 10.4) 1.75, .stroke (link 10.4 5.6) 1.75]⟩

/-- Markdown: the heading sign `#`. -/
def markdown : Spec :=
  ⟨sky, #[.fill (poly #[(5, 2), (7, 2), (6, 14), (4, 14)]),
    .fill (poly #[(10, 2), (12, 2), (11, 14), (9, 14)]),
    .fill (box 2 5 12 2), .fill (box 2 9 12 2)]⟩

/-- TeX: a control sequence, a backslash before a brace. -/
def tex : Spec :=
  ⟨green, #[.stroke (path #[(2.5, 2.5), (7.5, 13.5)]) 2,
    .stroke (path #[(13, 2.5), (11.5, 3), (11, 4.5), (11, 6.5), (9.5, 8), (11, 9.5), (11, 11.5),
      (11.5, 13), (13, 13.5)]) 1.75]⟩

/-- BibTeX: a closed book with a bookmark. -/
def bibtex : Spec :=
  ⟨olive, #[.fill (box 3 1.5 10 13 1.5) .soft, .stroke (box 3.5 2 9 12 1) 1,
    .fill (box 3 1.5 2.5 13 1), .fill (poly #[(8, 1.5), (11, 1.5), (11, 7.5), (9.5, 6), (8, 7.5)])]⟩

/-- JSON: braces. -/
def json : Spec :=
  let brace := fun (x s : Float) =>
    path #[(x + 2 * s, 2), (x + s, 2.4), (x + 0.6 * s, 3.5), (x + 0.6 * s, 6.3), (x - 0.4 * s, 8),
      (x + 0.6 * s, 9.7), (x + 0.6 * s, 12.5), (x + s, 13.6), (x + 2 * s, 14)]
  ⟨yellow, #[.stroke (brace 3 1) 1.75, .stroke (brace 13 (-1)) 1.75,
    .fill (circle 8 8 1.3)]⟩

/-- TOML: the brackets of a table header. -/
def toml : Spec :=
  ⟨orange, #[.fill (poly #[(2, 2), (6, 2), (6, 4), (4, 4), (4, 12), (6, 12), (6, 14), (2, 14)]),
    .fill (poly #[(14, 2), (10, 2), (10, 4), (12, 4), (12, 12), (10, 12), (10, 14), (14, 14)]),
    .fill (box 7 7 2 2)]⟩

/-- YAML: an indented list. -/
def yaml : Spec :=
  ⟨rose, #[.fill (box 1 3 3 2), .fill (box 6 3 9 2), .fill (box 3 7 3 2), .fill (box 8 7 7 2),
    .fill (box 3 11 3 2), .fill (box 8 11 5 2)]⟩

/-- Images: a framed landscape, a mountain under the sun. -/
def image : Spec :=
  ⟨purple, #[.stroke (box 1.5 2.5 13 11 1.5) 1.5,
    .fill (poly #[(3, 12), (7, 6.5), (10, 10), (11.5, 8.5), (13, 10.5), (13, 12)]),
    .fill (circle 10.5 5.5 1.5)]⟩

/-- Plain text: lines of text. -/
def text : Spec :=
  ⟨grey, #[.fill (box 2 3 12 2), .fill (box 2 7 12 2), .fill (box 2 11 8 2)]⟩

/-- Shell scripts: a prompt. -/
def shell : Spec :=
  ⟨green, #[.stroke (path #[(2.5, 4), (6.5, 8), (2.5, 12)]) 2, .fill (box 8 11 6 2)]⟩

/-- The letter shapes of the C family and the scripting languages, on the 16-unit grid. -/
def letterC (x : Float) : Path := arc (x + 3.5) 8 4.25 40 320

/-- Python: the letters `py`. -/
def python : Spec :=
  ⟨indigo, #[.stroke (path #[(2.5, 5), (2.5, 15)]) 2, .stroke (circle 4.9 8.6 2.6) 1.9,
    .stroke (path #[(9, 5), (11.75, 11)]) 2, .stroke (path #[(14.5, 5), (11, 13), (9.5, 15)]) 2]⟩

/-- C sources: the letter `C`. -/
def c : Spec := ⟨blue, #[.stroke (letterC 4) 2.25]⟩

/-- C and C++ headers: the letter `h`. -/
def header : Spec :=
  ⟨violet, #[.stroke (path #[(4, 1.5), (4, 14)]) 2.25,
    .stroke (path #[(4, 9)] |>.append (arc 8 9 4 180 360) |>.append (path #[(12, 9), (12, 14)]))
      2.25]⟩

/-- Objective-C sources: the letter `m`. -/
def objc : Spec :=
  let hump := fun (x : Float) => arc (x + 2.5) 7.5 2.5 180 360
  ⟨orange, #[.stroke (path #[(2, 5), (2, 14)]) 2,
    .stroke ((hump 2).append (path #[(7, 7.5), (7, 14)])) 2,
    .stroke ((hump 7).append (path #[(12, 7.5), (12, 14)])) 2]⟩

/-- HTML: a tag's angle brackets and slash. -/
def html : Spec :=
  ⟨red, #[.stroke (path #[(5, 3.5), (1.5, 8), (5, 12.5)]) 2,
    .stroke (path #[(11, 3.5), (14.5, 8), (11, 12.5)]) 2,
    .stroke (path #[(9.25, 2.5), (6.75, 13.5)]) 1.75]⟩

/-- CSS: a drop of paint. -/
def css : Spec :=
  let drop := (Outline.empty.moveTo ⟨8, 1.5⟩).cubicTo ⟨8, 1.5⟩ ⟨12.5, 6.5⟩ ⟨12.5, 9.5⟩
    |>.cubicTo ⟨12.5, 12⟩ ⟨10.5, 14.5⟩ ⟨8, 14.5⟩ |>.cubicTo ⟨5.5, 14.5⟩ ⟨3.5, 12⟩ ⟨3.5, 9.5⟩
    |>.cubicTo ⟨3.5, 6.5⟩ ⟨8, 1.5⟩ ⟨8, 1.5⟩ |>.close
  ⟨sky, #[.fill drop .soft, .stroke drop 1.5, .stroke (arc 8 9.5 2.6 90 170) 1.5]⟩

/-- JavaScript and TypeScript: the letters `js`. -/
def js : Spec :=
  ⟨yellow, #[.stroke (path #[(5, 5), (5, 12)] |>.append (arc 3 12 2 0 135)) 2,
    .fill (circle 5 2.5 1.1),
    .stroke ((Outline.empty.moveTo ⟨14, 6⟩).cubicTo ⟨13, 4.8⟩ ⟨9, 4.6⟩ ⟨9, 7⟩
      |>.cubicTo ⟨9, 9.3⟩ ⟨14, 8.7⟩ ⟨14, 11.2⟩ |>.cubicTo ⟨14, 13.6⟩ ⟨9.8, 13.6⟩ ⟨8.8, 12.2⟩) 2]⟩

/-- PDF: a printed page, filled, its corner folded. -/
def pdf : Spec :=
  let page := poly #[(3, 1), (10, 1), (13, 4), (13, 15), (3, 15)]
  ⟨red, #[.fill page, .fill (poly #[(10, 1), (13, 4), (10, 4)]) .soft]⟩

/-- Archives: a zipper with its pull. -/
def archive : Spec :=
  let teeth := (Array.range 4).map fun i =>
    Layer.fill (box (if i % 2 == 0 then 6 else 8) (1 + 2 * i.toFloat) 2 2)
  ⟨brown, teeth ++ #[.fill (box 5 9 6 6 1.5) .soft, .stroke (box 5.5 9.5 5 5 1.25) 1,
    .fill (box 7 11 2 2)]⟩

/-- Git's files: a branch leaving a line and joining it. -/
def git : Spec :=
  ⟨red, #[.stroke (path #[(5, 3), (5, 13)]) 1.75,
    .stroke ((Outline.empty.moveTo ⟨11, 5⟩).cubicTo ⟨11, 9⟩ ⟨5, 7.5⟩ ⟨5, 11⟩) 1.75,
    .fill (circle 5 3 2), .fill (circle 5 13 2), .fill (circle 11 5 2)]⟩

/-- Licence and notice files: a seal with ribbons. -/
def license : Spec :=
  ⟨gold, #[.fill (poly #[(5, 9), (3.5, 15), (6, 13.5), (7.5, 15), (8, 10)]),
    .fill (poly #[(11, 9), (12.5, 15), (10, 13.5), (8.5, 15), (8, 10)]),
    .fill (circle 8 6.5 4.5) .soft, .stroke (circle 8 6.5 4.25) 1.5, .fill (circle 8 6.5 1.75)]⟩

/-- A folder's mark: Lake's waves. -/
def lakeMark : Array Layer := #[.stroke (wave 8 14 11 0.9 3) 1.5]

/-- A folder's mark: a branch. -/
def gitMark : Array Layer :=
  #[.stroke (path #[(10, 8.5), (10, 12.5)]) 1.25,
    .stroke ((Outline.empty.moveTo ⟨13, 9⟩).cubicTo ⟨13, 11⟩ ⟨10, 10.5⟩ ⟨10, 12⟩) 1.25,
    .fill (circle 10 8.5 1.1), .fill (circle 10 12.5 1.1), .fill (circle 13 9 1.1)]

/-- A folder's mark: a drafting grid. -/
def blueprintMark : Array Layer :=
  #[.stroke (path #[(9, 8.5), (14, 8.5)] |>.append (path #[(9, 11), (14, 11)]) |>.append
      (path #[(10.5, 7.5), (10.5, 12.5)]) |>.append (path #[(12.75, 7.5), (12.75, 12.5)])) 1]

/-- A folder's mark: a check. -/
def testsMark : Array Layer := #[.stroke (path #[(9, 10.5), (10.75, 12.25), (14, 8.5)]) 1.75]

/-- The spec of each icon. -/
def spec : FileIcon → Spec
  | .lean => lean | .verso => verso | .lakefile => lakefile | .manifest => manifest
  | .toolchain => toolchain | .markdown => markdown | .tex => tex | .bibtex => bibtex
  | .json => json | .toml => toml | .yaml => yaml | .image => image | .text => text
  | .shell => shell | .python => python | .c => c | .header => header | .objc => objc
  | .html => html | .css => css | .js => js | .pdf => pdf | .archive => archive | .git => git
  | .license => license
  | .folder => folderWith slate false #[] | .folderOpen => folderWith slate true #[]
  | .folderLake => folderWith teal false lakeMark
  | .folderLakeOpen => folderWith teal true lakeMark
  | .folderGit => folderWith red false gitMark | .folderGitOpen => folderWith red true gitMark
  | .folderBlueprint => folderWith blue false blueprintMark
  | .folderBlueprintOpen => folderWith blue true blueprintMark
  | .folderTests => folderWith green false testsMark
  | .folderTestsOpen => folderWith green true testsMark

/-! ### Drawing -/

/-- Icon `i` at `n × n` pixels for a light (`light`) or dark theme, on a transparent ground,
mixed in the sRGB encoding as the GUI composites it. -/
def render (i : FileIcon) (n : Nat) (light : Bool) : Image := Id.run do
  let sp := spec i
  let k := n.toFloat / 16
  let m := Affine.scale k k
  let col := if light then sp.hue.light else sp.hue.dark
  let paintOf := fun (t : Tone) => Paint.solid (match t with
    | .soft => { col with a := 89 } | .mid => { col with a := 179 } | .full => col)
  let mut d := Draw.new n n ⟨0, 0, 0, 0⟩ .srgb
  for l in sp.layers do
    match l with
    | .fill p t rule => d := d.fill (p.transform m) (paintOf t) rule (tol := 0.02)
    | .stroke p w t =>
      let st : Stroke := { width := w * k, cap := .round, join := .round, tolerance := 0.02 }
      d := d.stroke (p.transform m) st (paintOf t)
  return d.toImage

/-- The pixel sizes the GUI stores, one for each backing scale of `FileIcon.scales`. -/
def sizes : Array Nat := FileIcon.scales.map (FileIcon.pt * · / 100)

/-- Every bitmap the GUI stores: its key (`FileIcon.key`) and its picture. -/
def bitmaps : Array (String × Image) := Id.run do
  let mut out := #[]
  for i in FileIcon.all do
    for light in [false, true] do
      for d in FileIcon.scales do
        out := out.push (FileIcon.key i light d, render i (FileIcon.pt * d / 100) light)
  return out

/-- The two bytes of `v` (below 65536), most significant first. -/
def be16 (v : Nat) : ByteArray := ⟨#[(v / 256 % 256).toUInt8, (v % 256).toUInt8]⟩

/-- The store file the GUI reads (`IdeilGui.FileIconStore.parse`): the eight bytes `IDEILFI1`,
the number of entries in two bytes, then per entry its key's length (two bytes) and UTF-8 bytes,
its width and height (two bytes each) and its pixels, row by row, four bytes each (straight-alpha
RGBA). Numbers are big-endian. -/
def store (bms : Array (String × Image)) : ByteArray := Id.run do
  let mut out := "IDEILFI1".toUTF8 ++ be16 bms.size
  for (key, im) in bms do
    out := out ++ be16 key.utf8ByteSize ++ key.toUTF8 ++ be16 im.width ++ be16 im.height ++ im.data
  return out

end IdeilArt.FileIcons
