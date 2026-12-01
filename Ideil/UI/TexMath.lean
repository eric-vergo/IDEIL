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

Pure. LeAnTeX (TeX in pure Lean, the layout of KaTeX to the scaled point) lays out the formulas of
the math preview. This module turns them into the drawing ops of the GUI:

* glyphs of the twenty fonts of KaTeX, and rules, at sub-point positions;
* the SVG paths of the display list as masks. The GUI fills them (`Ideil.Core.PathFill`), and tints
  them with the ink when it draws them.

A formula is laid out one time for each source and display mode. Its ops are made one time for each
size and backing scale.

## Main definitions

* `Entry`, `layout`: a formula laid out, or the error message of KaTeX. A `Laid` has the display
  list, the characters whose fallback advance is still unknown, and the ops at a size. LeAnTeX
  rejects the formulas that KaTeX rejects, with its messages.
* `Advances`: the advances of characters that the faces of KaTeX do not have. They are measured in
  the font that draws them instead, as a browser lays them out with its fallback font.
* `Sized`, `Laid.at`: the display list as ops from the baseline origin, at an em of `em` hundredths
  of a point and a backing scale. Glyph items become `ChromeOp.glyph` in face `faceOf name`, rules
  become `ChromeOp.rule`, and paths become `ChromeOp.bitmap` with their `MaskSpec`. Lines are
  stacked, and mirrored material is reflected. Item colors are read as CSS colors. An item without a
  color, or with a color that a browser does not know, takes the ink (`Color.default`).
* `key`, `ofKey?`: the key of the formula in the tables of the reducer and the spans of the Markdown
  preview.
* `faces`: the glyph faces and file names of the twenty fonts (`Backend.glyphFace`).

## Implementation notes

A length `v` of the display list is in scaled points of the em of the formula (1/655360 em). At an
em of `E` hundredths of a point, it is `round (v · E / 655360)` hundredths.

A path is filled at device pixels. Its rectangle, cut by its clip and snapped to whole device pixels
as a browser snaps the box of an element, is the mask. The path keeps its exact sub-pixel place
inside it.

The origin of the formula is placed on a whole device pixel (`Ideil.UI.PxFrame`). Thus the pixels of
a mask fall on the pixels of the screen. Its key (a hash of all that changes its pixels) is the same
wherever the formula is drawn.

## References

* `docs/display-list.md` of LeAnTeX: the contract of the display list.
* `docs/design/pixel-chrome.md` section 3: items to ops.
* `docs/design/math-renderer.md`: this back end.
-/

namespace Ideil.UI

open Ideil.Term

namespace TexMath

/-- The twenty fonts of KaTeX as glyph faces. Face `ChromeOp.faceFile + i` is font `i` of
`LeAnTeX.Face.katexFaces`, the file `KaTeX_<name>.woff2` of the `fonts` directory of KaTeX. -/
def faces : Array (Nat × String) :=
  LeAnTeX.Face.katexFaces.toArray.mapIdx fun i n => (ChromeOp.faceFile + i, s!"KaTeX_{n}.woff2")

/-- The glyph face of the KaTeX font `name` (`Main-Regular` for a name that KaTeX does not have). -/
def faceOf (name : String) : Nat :=
  ChromeOp.faceFile + ((LeAnTeX.Face.katexFaces.idxOf? name).getD 8)

/-- The advances of characters that the faces of KaTeX do not have, by face name (`Main-Regular`)
and character. They are in hundred-thousandths of an em of the glyph size, as the font that draws
them instead of the face gives them (`IdeilGui.Backend.glyphAdvance`).

* `none` means measured, and no font has the character (the stand-in of KaTeX stays).
* A pair that is not here is not measured yet. -/
abbrev Advances := Std.HashMap (String × Char) (Option Nat)

/-- The ops of a formula at one size: from its baseline origin, in hundredths of a point. -/
structure Sized where
  /-- The em, in hundredths of a point (the size of the text around it × 1.21). -/
  em : Nat
  /-- The backing scale, in percent. -/
  dpi : Nat
  /-- The advance width. -/
  width : Nat
  /-- The extent above the baseline (of the first line). -/
  ascent : Nat
  /-- The extent below the baseline (of the last line, the lines stacked). -/
  descent : Nat
  /-- The drawing ops. `Color.default` is the ink. -/
  ops : Array ChromeOp
  /-- The masks of the `bitmap` ops. -/
  masks : Array MaskSpec
  /-- Where a formula of one line can break: the left end of each of its parts after the first.
  These are the `katex-base` spans of KaTeX, between which a browser breaks. They increase, and are
  inside `(0, width)`. There are none for a formula of more than one line. -/
  breaks : Array Nat := #[]
  /-- The characters that its faces do not have, and whose advance is not measured yet
  (`Laid.missing`). -/
  missing : Array (String × Char) := #[]
deriving Inhabited

/-- A formula laid out. -/
structure Laid where
  /-- The display list. -/
  dl : LeAnTeX.DisplayList
  /-- The (face name, character) of the glyphs that its faces do not have. Their advance was not in
  the `Advances` with which it was laid out. The stand-in of KaTeX was used. Each pair occurs one
  time. -/
  missing : Array (String × Char) := #[]
  /-- The ops at the size they were last made for. -/
  sized : Option Sized := none
deriving Inhabited

/-- A formula as the renderer left it: laid out, or the error message of KaTeX. -/
inductive Entry where
  /-- Laid out. -/
  | ok (l : Laid)
  /-- Rejected, with the message of KaTeX (`KaTeX parse error: …`). -/
  | error (msg : String)
deriving Inhabited

/-- The own TeX macros of a project as the reducer holds them (`State.texMacros`, filled by
`AppJob.readTexMacros`). These are the definitions with which each formula is laid out, the root for
which they are read, and the progress of the job. -/
structure ProjectMacros where
  /-- The workspace root for which the macros are read. `""` means none: no root, or a root in
  restricted mode, whose files IDEiL does not read. -/
  root : String := ""
  /-- The definitions: name (`\R`) and body (`\mathbb{R}`), the user macros of LeAnTeX. -/
  defs : Array (String × String) := #[]
  /-- The stamp of the files from which they were read (`0`: none read yet). -/
  stamp : UInt64 := 0
  /-- True if a read runs. -/
  pending : Bool := false
  /-- True if another read was asked for when one ran. It starts when the running read answers. -/
  again : Bool := false
  deriving Inhabited

/-- The key of formula `tex` (`display` means display mode): `tD` or `tI` followed by the TeX. Thus
the spans of the Markdown preview carry the formula itself. -/
def key (tex : String) (display : Bool) : String := (if display then "tD" else "tI") ++ tex

/-- The formula a `key` names. -/
def ofKey? (k : String) : Option (String × Bool) :=
  if k.startsWith "tD" then some ((k.drop 2).toString, true)
  else if k.startsWith "tI" then some ((k.drop 2).toString, false)
  else none

/-!
### What a formula can cost

A formula comes from any file that the user opens, and from the docstrings of dependencies shown in
hovers and the infoview. Thus the cost to look at one is bounded:

* IDEiL does not lay out a source longer than `maxSourceChars`.
* Macros expand to at most `maxTokens` tokens. This is the own limit of LeAnTeX: the `maxExpand` of
  KaTeX counts expansions, not what they make.
* Arguments nested in each other are read as at most `argumentTokens` tokens.
* Groups, arguments and environments nest at most `maxNesting` deep (also own limits of LeAnTeX).
* Each size that a formula writes is cut to `maxSizeEm` (the own `maxSize` setting of KaTeX).
* A formula larger than `maxExtentEm`, or with more than `maxItems` items, shows its source as
  rejected (`tooLarge`).
* A mask is cut to what is on the screen (`fitShown`), and is never filled past `maskMaxPx`.

Then the layout of one formula costs time linear in at most `maxSourceChars + maxTokens` tokens, one
time (`State.texCache`).
-/

/-- The longest formula source that IDEiL lays out, in characters. A longer source shows as
rejected. -/
def maxSourceChars : Nat := 10000

/-- The largest number of tokens to which the macros of a formula can expand (the `maxTokens` of
LeAnTeX). After that, the formula is rejected. -/
def maxTokens : Nat := 20000

/-- The largest number of tokens as which arguments nested in each other can be read. LeAnTeX reads
an argument to its end before it parses it, so an argument inside `k` others is read `k` times.
LeAnTeX permits 50 times its `maxTokens` (`LeAnTeX.argumentReadFactor`). After that, the formula is
rejected. -/
def argumentTokens : Nat := LeAnTeX.argumentReadFactor * maxTokens

/-- The deepest nesting of groups, arguments and environments that a formula can have (the
`maxNesting` of LeAnTeX, at its default). After that, the formula is rejected. -/
def maxNesting : Nat := LeAnTeX.defaultMaxNesting

/-- The largest size that a formula can write (`\rule`, `\hspace`, `\kern`, a row gap), in em. This
is the `maxSize` setting of KaTeX, which cuts a larger size to it. -/
def maxSizeEm : Nat := 100

/-- The largest width, and height plus depth, of a formula that is drawn, in em. A larger formula
shows its source, marked as rejected. -/
def maxExtentEm : Nat := 1000

/-- The largest number of display-list items (glyphs, rules, paths) of a formula that is drawn. A
formula with more shows its source, marked as rejected. -/
def maxItems : Nat := 10000

/-- The largest number of device pixels of one mask that is filled (16 MiB of RGBA, `MASKMAX` in
`c/ideil_gui_imgmem.c`). A larger mask is not filled, and draws nothing. -/
def maskMaxPx : Nat := 4194304

/-- The longest side of a mask that is filled, in device pixels (inside the texture limit of each
GPU). -/
def maskMaxSide : Nat := 8192

/-- A mask of more device pixels than this, which is not fully inside what is shown of it, is cut to
what is shown (`fitShown`). Smaller masks stay whole, so that a scroll does not fill them again. -/
def maskClipPx : Nat := 262144

/-- The grid, in device pixels, to which the edges of a cut mask move out (from the top-left of the
mask itself). Thus a small scroll keeps its key. -/
def maskClipGrid : Nat := 256

/-- The message of a formula that is too large to draw (`.error`). It starts with `IDEiL: `, which
the editor and the hover show as it is. The messages of KaTeX show after `KaTeX: `. -/
def tooLarge (what : String) : String := s!"IDEiL: formula too large to draw ({what})"

/-- `n` with its thousands separated by commas. -/
private def commas (n : Nat) : String :=
  let s := toString n
  let cs := s.toList.reverse
  String.ofList (cs.zipIdx.foldl (init := []) fun acc (c, i) =>
    if i > 0 && i % 3 == 0 then c :: ',' :: acc else c :: acc)

/-- The baseline of each line below the baseline of the first line, as `Laid.at` places them, with
the lines of the display list. This is the stack of TeX: at least 1.2 em apart, and the boxes of the
lines do not overlap. When the list has no lines, the whole list is one line. -/
def lineStack (dl : LeAnTeX.DisplayList) : Array LeAnTeX.Line × Array LeAnTeX.Em := Id.run do
  let whole : LeAnTeX.Line :=
    { start := 0, stop := dl.items.size, width := dl.width, height := dl.height, depth := dl.depth }
  let lines := if dl.lines.isEmpty then #[whole] else dl.lines
  let gap : LeAnTeX.Em := LeAnTeX.Em.ofRatio 6 5
  let mut dys : Array LeAnTeX.Em := #[]
  let mut dy : LeAnTeX.Em := 0
  for h : li in [0:lines.size] do
    if li > 0 then
      let step := lines[li - 1]!.depth + lines[li].height
      dy := dy + (if step.raw > gap.raw then step else gap)
    dys := dys.push dy
  return (lines, dys)

/-- The extent above the baseline of the first line and below the baseline of the last line, in
scaled points of the em. The lines are stacked as `lineStack` stacks them. -/
def stackExtent (dl : LeAnTeX.DisplayList) : LeAnTeX.Em × LeAnTeX.Em :=
  let (lines, dys) := lineStack dl
  match lines[0]?, lines.back?, dys.back? with
  | some f, some l, some dy => (f.height, dy + l.depth)
  | _, _, _ => (dl.height, dl.depth)

/-- The reason that a laid-out display list is too large to draw (the detail of `tooLarge`), if it
is. That is, more than `maxItems` items, or wider or higher (height plus depth, the lines stacked)
than `maxExtentEm`. -/
def overLimits? (dl : LeAnTeX.DisplayList) : Option String :=
  let (up, down) := stackExtent dl
  let em (v : LeAnTeX.Em) : Nat := (v.raw / LeAnTeX.Em.unit).toNat
  if dl.items.size > maxItems then
    some s!"{commas dl.items.size} parts; at most {commas maxItems}"
  else if em dl.width > maxExtentEm then
    some s!"{commas (em dl.width)} em wide; at most {commas maxExtentEm}"
  else if em (up + down) > maxExtentEm then
    some s!"{commas (em (up + down))} em high; at most {commas maxExtentEm}"
  else none

/-- Lays out `tex` as KaTeX does, as a browser lays it out:

* with the default settings of KaTeX: errors raised, `strict` warnings, not trusted, and each size
  that it writes cut to `maxSizeEm`;
* with the user macros `macros` (name and body, the `macros` setting of KaTeX: the own macros of the
  project, `Ideil.Project.TexMacros`);
* with a character that the faces of KaTeX do not have at its advance in `adv` (the font that draws
  it).

These are rejected with the message of `tooLarge`, because these limits are the limits of LeAnTeX
and IDEiL, not of KaTeX:

* a source longer than `maxSourceChars`;
* macros that expand past `maxTokens`;
* arguments read past `argumentTokens`;
* a formula nested past `maxNesting`;
* a formula over the limits (`overLimits?`). -/
def layout (tex : String) (display : Bool) (adv : Advances := {})
    (macros : Array (String × String) := #[]) : Entry :=
  if tex.length > maxSourceChars then
    .error (tooLarge s!"{commas tex.length} characters; at most {commas maxSourceChars}")
  else
  let settings : LeAnTeX.Settings :=
    { displayMode := display, maxSize := some maxSizeEm.toFloat, maxTokens := some maxTokens,
      maxNesting := some maxNesting, macros }
  match (LeAnTeX.layout tex settings).result with
  | .ok b =>
    let fallbackAdvance (face : String) (c : Char) : Option LeAnTeX.Em :=
      (adv[(face, c)]?).bind (·.map fun n => LeAnTeX.Em.ofRatio n 100000)
    let dl := LeAnTeX.DisplayList.ofBox b { fallbackAdvance }
    match overLimits? dl with
    | some why => .error (tooLarge why)
    | none =>
      -- each pair once, in order of first use (a set of the pairs seen keeps it linear)
      let (missing, _) := dl.items.foldl (init := (#[], ({} : Std.HashSet (String × Char))))
        fun (acc, seen) it => match it with
          | .glyph f c _ _ _ false .. =>
            let k := (f.name, c)
            if adv.contains k || seen.contains k then (acc, seen) else (acc.push k, seen.insert k)
          | _ => (acc, seen)
      .ok { dl, missing }
  | .error (.katex e) =>
    -- LeAnTeX's own limits (KaTeX has none of them): IDEiL's reason, not KaTeX's message
    let has (t : String) := (e.message.splitOn t).length > 1
    if has "Too many tokens: arguments nested" then
      .error (tooLarge s!"its arguments nested in each other read past \
        {commas argumentTokens} tokens")
    else if has "Too many tokens" then
      .error (tooLarge s!"its macros expand past {commas maxTokens} tokens")
    else if has "Too deeply nested" then
      .error (tooLarge s!"nested more than {commas maxNesting} levels deep")
    else .error e.message
  | .error (.unsupported w) => .error s!"KaTeX parse error: {w} is not supported"

/-- `v` scaled points of the em, as hundredths of a point at an em of `em` hundredths. -/
def scale (em : Nat) (v : LeAnTeX.Em) : Int := LeAnTeX.Em.roundDiv (v.raw * em) LeAnTeX.Em.unit

/-- The color of an item as the color and alpha of an op. `none` (the text around it), a color that
a browser does not know, and `currentcolor` are the ink, `Color.default`. -/
def colorOf (c : Option String) : Color × Nat :=
  match c.bind Ideil.Core.CssColor.parse with
  | some (.rgba r g b a) => (.rgb r.toUInt8 g.toUInt8 b.toUInt8, a)
  | _ => (.default, 255)

/-- 16 hex digits of a hash. -/
private def hex16 (n : UInt64) : String := Ideil.Core.Hex.hexLower n.toNat 16

/-- Item `i` is in one of the `mirrored` ranges. -/
private def inRanges (rs : Array (Nat × Nat)) (i : Nat) : Bool :=
  rs.any fun (a, b) => a ≤ i && i < b

/-- `v` rounded to the nearest whole number (halves up). -/
private def roundF (v : Float) : Int :=
  let r := (v + 0.5).floor
  if r < 0 then -((-r).toUInt64.toNat : Int) else (r.toUInt64.toNat : Int)

/-- A path item as a mask, and the op that draws it. The rectangle of the item (`x y w h`, scaled
points of the em) is `dy` scaled points lower, at `k` device pixels for each em. The value is `none`
when nothing of it is left inside its clip. -/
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

/-- The display list as ops from its baseline origin, at an em of `em` hundredths of a point and a
backing scale of `dpi` percent. Lines after the first are stacked below it. Each baseline is at
least 1.2 em below the baseline above (the line height of KaTeX), and the boxes of the lines do not
overlap. -/
def Laid.at (l : Laid) (em dpi : Nat) : Sized := Id.run do
  let dl := l.dl
  let k := em.toFloat * dpi.toFloat / 10000
  let (lines, dys) := lineStack dl
  let mut ops : Array ChromeOp := #[]
  let mut masks : Array MaskSpec := #[]
  let mut seen : Std.HashSet String := {}
  for h : li in [0:lines.size] do
    let ln := lines[li]
    let dy := dys[li]!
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
          if !seen.contains m.key then
            masks := masks.push m
            seen := seen.insert m.key
      | .image .. => continue
  let width := (scale em dl.width).toNat
  let (up, down) := stackExtent dl
  let ascent := (scale em up).toNat
  let descent := (scale em down).toNat
  let breaks := if lines.size > 1 then #[] else
    (dl.parts.filterMap fun p =>
      let x := (scale em p.x).toNat
      if p.line == 0 && !p.tag && 0 < x && x < width then some x else none)
  return { em, dpi, width, ascent, descent, ops, masks, breaks, missing := l.missing }

/-- The part of the ops of a formula (`z`) from `x0` to `x1` hundredths of a point (two of its
`breaks`, or its ends). These are the ops placed in that stretch, moved left by `x0`. A glyph or a
mask is placed by its left end, and a rule by its middle. -/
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

/-- `l` with its ops made for an em of `em` hundredths of a point at `dpi` (kept when they are
already). -/
def Laid.ensure (l : Laid) (em dpi : Nat) : Laid :=
  match l.sized with
  | some z => if z.em == em && z.dpi == dpi then l else { l with sized := some (l.at em dpi) }
  | none => { l with sized := some (l.at em dpi) }

/-- The ops of `l` at an em of `em` and `dpi`: the made ones when they are for that size. -/
def Laid.sizedAt (l : Laid) (em dpi : Nat) : Sized :=
  match l.sized with
  | some z => if z.em == em && z.dpi == dpi then z else l.at em dpi
  | none => l.at em dpi

/-- The extent of `l` (height plus depth, the lines stacked) at an em of `em`, in hundredths of a
point. This is the `ascent` plus `descent` that `Laid.at` gives. It makes no ops. It calculates some
numbers for each line, for any size for which its ops were made. -/
def Laid.extent (l : Laid) (em : Nat) : Nat :=
  match l.sized with
  | some z => if z.em == em then z.ascent + z.descent else extentAt l.dl em
  | none => extentAt l.dl em
where
  /-- The extent of `dl` at `em` (`stackExtent`, each part scaled as `Laid.at` scales it). -/
  extentAt (dl : LeAnTeX.DisplayList) (em : Nat) : Nat :=
    let (up, down) := stackExtent dl
    (scale em up).toNat + (scale em down).toNat

/-- The width of `l` at an em of `em`, in hundredths of a point. -/
def Laid.widthAt (l : Laid) (em : Nat) : Nat := (scale em l.dl.width).toNat

/-- `v` hundredths of a point as the nearest device pixel at `dpi` percent. -/
private def devOf (dpi : Nat) (v : Int) : Int := (2 * v * (dpi : Int) + 10000) / 20000

/-- The formula ops `ops`, cut to what is shown of them.

* `ops` are placed in the window (hundredths of a point, at a backing scale of `dpi` percent).
  `masks` are their masks (`Sized.masks`). `vis` is the shown rectangle in window device pixels
  (`x0 y0 x1 y1`).
* An op whose `ChromeOp.bounds` are fully outside `vis` is left out. A `bitmap` op whose mask is
  fully outside `vis` is also left out.
* An op whose mask has more than `maskClipPx` pixels, and is not fully inside `vis`, draws that mask
  cut to `vis`. Its edges move out to `maskClipGrid` from the top-left of the mask (a new key, with
  the path at its place inside it).

The returned masks are exactly the masks that the returned ops draw, each one time. Thus the pixels
of a mask are bounded by what is shown (and the grid), for any size of its path. The ops of a
formula are bounded by what of it is on the screen. -/
def fitShown (ops : Array ChromeOp) (masks : Array MaskSpec) (dpi : Nat)
    (vis : Int × Int × Int × Int) : Array ChromeOp × Array MaskSpec := Id.run do
  let specs : Std.HashMap String MaskSpec := masks.foldl (fun m s => m.insert s.key s) {}
  let (vx0, vy0, vx1, vy1) := vis
  let g : Int := maskClipGrid
  let pt (d : Int) : Int := d * 10000 / (max 1 dpi : Nat)
  let mut out : Array ChromeOp := #[]
  let mut used : Array MaskSpec := #[]
  let mut seen : Std.HashSet String := {}
  for op in ops do
    match op with
    | .bitmap key x y _ _ c a =>
      let some m := specs[key]? | out := out.push op; continue
      let (bx, by_) := (devOf dpi x, devOf dpi y)
      let (bw, bh) : Int × Int := (m.w, m.h)
      -- the shown part, in the mask's own pixels
      let (lx0, ly0) := (max 0 (vx0 - bx), max 0 (vy0 - by_))
      let (lx1, ly1) := (min bw (vx1 - bx), min bh (vy1 - by_))
      if lx1 ≤ lx0 || ly1 ≤ ly0 then continue
      let whole := lx0 == 0 && ly0 == 0 && lx1 == bw && ly1 == bh
      if whole || m.w * m.h ≤ maskClipPx then
        out := out.push op
        if !seen.contains m.key then used := used.push m; seen := seen.insert m.key
        continue
      -- the edges moved out to the grid (from the mask's top-left)
      let (lx0, ly0) := (lx0 / g * g, ly0 / g * g)
      let (lx1, ly1) := (min bw ((lx1 + g - 1) / g * g), min bh ((ly1 + g - 1) / g * g))
      let (cw, ch) := ((lx1 - lx0).toNat, (ly1 - ly0).toNat)
      let id := s!"{m.key} {lx0} {ly0} {cw} {ch}"
      let cut : MaskSpec :=
        { m with key := s!"p{hex16 (hash id)}", w := cw, h := ch,
                 vx := m.vx - Float.ofInt lx0, vy := m.vy - Float.ofInt ly0 }
      out := out.push (.bitmap cut.key (pt (bx + lx0)) (pt (by_ + ly0)) (pt cw).toNat
        (pt ch).toNat c a)
      if !seen.contains cut.key then used := used.push cut; seen := seen.insert cut.key
    | _ =>
      match op.bounds with
      | some (x0, y0, x1, y1) =>
        if devOf dpi x1 ≤ vx0 || devOf dpi y1 ≤ vy0 || devOf dpi x0 ≥ vx1 || devOf dpi y0 ≥ vy1
        then continue
        out := out.push op
      | none => out := out.push op
  return (out, used)

/-- True if mask `m` is filled at all: at most `maskMaxPx` pixels and `maskMaxSide` on a side (a
larger mask draws nothing). -/
def fillable (m : MaskSpec) : Bool :=
  m.w * m.h ≤ maskMaxPx && m.w ≤ maskMaxSide && m.h ≤ maskMaxSide

/-- `op` in the ink `ink` when it is drawn in `Color.default` (the material of a formula without its
own color). -/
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
