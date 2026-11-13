/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Paint.Decode
import Ideil.Core.Color
import Ideil.Term.ColorQuery

/-!
# Paint provenance: the pairs

The foreground/background pairs a scene really draws, from its decoded map (`SlotMap.pairs`):

- a shown cell with ink pairs its foreground with its background (the role `glyph`, or `line`
  for a mark slot's ink: `cellRole`);
- a text, icon, glyph, line or outline op pairs its colour with the surface the decode found under
  its centre: the topmost earlier rect of the same pass, else the cell's background there, else
  the under-tile rect;
- a decoration line of the GUI drawn in cells pairs with the cell's background at its start.

Pairs with the same paints and role are one pair, counted, with its first place in reading order.
A pair's contrast is computed from its provenance under the current spec (`Pair.ratio`), so an
edit of a colour that changes neither probe key re-scores every scene's pairs without drawing
anything.

## References

* `docs/decisions/WP7-TH14-provenance.md`: paint provenance.
-/

namespace Ideil.UI.Paint

open Ideil.Term
open Ideil.Core.Color (Rgb contrast)

/-- A colour's digest (the scenes' frame digest's). -/
private def colorKey (c : Color) : UInt64 := Scene.colorHash c

/-- A source's digest. -/
def Source.key : Source → UInt64
  | .slot k ch => mixHash 1 (mixHash (hash k.index) (hash ch))
  | .viaDefault k ch => mixHash 2 (mixHash (hash k.index) (hash ch))
  | .ansi n => mixHash 3 (hash n)
  | .termDefault => 4
  | .termAnsi n => mixHash 5 (hash n)
  | .derived s => mixHash 6 (hash s)
  | .fixed c => mixHash 7 (colorKey c)

/-- A paint's digest. -/
def Paint.key (p : Paint) : UInt64 := mixHash p.drawn.key (hash p.owner)

/-- The name of the most specific region containing a place (the last one, regions largest
first). -/
def regionName (names : Array (Box × String)) (b : Box) : String :=
  let (x, y) := b.centre
  ((names.reverse.find? fun (r, _) => r.contains x y).map (·.2)).getD ""

/-- The pairs the scene really draws, merged by paints and role, each with its count and its
first place in reading order, named from the scene's region table. -/
def SlotMap.pairs (m : SlotMap) (scene : Scene.Id) (names : Array (Box × String)) :
    Array Pair := Id.run do
  let mut idx : Std.HashMap UInt64 (Array Nat) := {}
  let mut out : Array Pair := #[]
  -- one candidate per element with ink: (fg element, bg element, role, place)
  let mut cands : Array (Nat × Nat × Role × Box) := #[]
  for j in [0:m.cols * m.rows] do
    if !m.shown.getD j false || !m.ink.getD j false then continue
    if let some b := m.cellBox? (j / m.cols) (j % m.cols) then
      cands := cands.push (2 * j + 1, 2 * j, cellRole (m.paints.getD (2 * j + 1) default), b)
  for o in m.ops do
    if o.role == .surface || o.box.isEmpty then continue
    cands := cands.push (o.elem, o.bgElem, o.role, o.box)
  for (fe, be, role, b) in cands do
    let fg := m.paints.getD fe default
    let bg := m.paints.getD be default
    -- ink drawn in the very colour of the surface under it (an outline a theme leaves unset,
    -- drawn in the surface's own colour) shows nothing: no pair
    if (match fg.drawn with | .slot .. => fg.drawn == bg.drawn | _ => false) then continue
    let k := mixHash (mixHash fg.key bg.key) (hash role)
    let hit := ((idx.getD k #[]).find? fun i =>
      let p := out[i]!
      p.fg == fg && p.bg == bg && p.role == role)
    match hit with
    | some i =>
      out := out.modify i fun p =>
        let first := b.y < p.place.y || (b.y == p.place.y && b.x < p.place.x)
        { p with count := p.count + 1, place := if first then b else p.place,
                 elems := if first then (fe, be) else p.elems }
    | none =>
      idx := idx.insert k ((idx.getD k #[]).push out.size)
      out := out.push
        { fg, bg, role, scene, place := b, where_ := "", count := 1, elems := (fe, be) }
  return out.map fun p => { p with where_ := regionName names p.place }

/-! ## Contrast from provenance -/

/-- Which side of a pair a paint is on (its default when a slot's value is `.default`). -/
inductive Side
  /-- The foreground. -/
  | fg
  /-- The background. -/
  | bg
deriving BEq, Repr, Inhabited

/-- Entry `i` of the terminal's reported colours (`#[fg, bg, ansi 0 … 15]`, palette words; an
entry the terminal did not answer is 0, alpha 0: `Ideil.Term.ColorQuery.Store`). -/
def termRgb? (term? : Option (Array UInt32)) (i : Nat) : Option Rgb :=
  term?.bind fun t => t[i]?.bind fun w =>
    if Ideil.Term.ColorQuery.isKnown w then some (ThemePalette.rgbOf w) else none

/-- The 8-bit colour of a theme colour under the GUI palette `pal` for a role whose default is
entry `dflt`; under a terminal (`pal` empty) only an explicit colour, or the terminal's reported
colours `term?` (`termRgb?`). -/
def colorRgb? (pal : Array UInt32) (term? : Option (Array UInt32)) (c : Color) (dflt : Nat) :
    Option Rgb :=
  if !pal.isEmpty then some (ThemePalette.rgbOf (ThemePalette.wordIn pal c dflt)) else
  match c with
  | .rgb r g b => some ⟨r, g, b⟩
  | .idx n =>
    if n ≥ 16 then
      let (r, g, b) := Ansi.idxRgb (n % 256)
      some ⟨r.toUInt8, g.toUInt8, b.toUInt8⟩
    else termRgb? term? (2 + n)
  | .std n => termRgb? term? (2 + n % 8)
  | .bright n => termRgb? term? (10 + n % 8)
  | .default => termRgb? term? (if dflt == ThemePalette.defaultFg then 0 else 1)

/-- The colour a paint has under the spec `sp` (its styles in `ThemeSlot.all` order, `sts`) and
the palette `pal` (empty in the terminal): a slot's current value; the palette's default or ANSI
entry; the terminal's colours from `term?`; a constant as it is; `none` for a computed colour. -/
def Source.rgb? (s : Source) (sts : Array Style) (pal : Array UInt32)
    (term? : Option (Array UInt32)) (side : Side) : Option Rgb :=
  let dflt := if side == .fg then ThemePalette.defaultFg else ThemePalette.defaultBg
  match s with
  | .slot k ch =>
    let st := sts.getD k.index {}
    colorRgb? pal term? (if ch == .fg then st.fg else st.bg) dflt
  | .viaDefault k _ =>
    colorRgb? pal term? .default (if k == .borderLine then ThemePalette.defaultLine else dflt)
  | .ansi n => colorRgb? pal term? (.idx n) dflt
  | .termDefault => colorRgb? #[] term? .default dflt
  | .termAnsi n => colorRgb? #[] term? (.idx n) dflt
  | .derived _ => none
  | .fixed c => colorRgb? pal term? c dflt

/-- The WCAG 2 ratio of a pair resolved from its provenance under the current spec: a `slot`
side takes the current value of its channel in `sp`, resolved through `pal` (the GUI palette of
`sp`; empty in the terminal); `viaDefault` and `ansi` take `pal`; `termDefault` and `termAnsi`
give `none` unless `term?` holds the terminal's reported colours; a computed colour gives `none`.
Valid while `valueKey` and `ownerKey` are unchanged (the substitution gate then guarantees that
the slot still paints the element). -/
def Pair.ratio (p : Pair) (sp : ThemeSpec) (pal : Array UInt32)
    (term? : Option (Array UInt32) := none) : Option Float :=
  let sts := stylesOf sp
  match p.fg.drawn.rgb? sts pal term? .fg, p.bg.drawn.rgb? sts pal term? .bg with
  | some a, some b => some (contrast a b)
  | _, _ => none

/-- Whether a pair can be measured (neither side computed nor the terminal's unknown colour). -/
def Pair.measurable (p : Pair) (sp : ThemeSpec) (pal : Array UInt32)
    (term? : Option (Array UInt32) := none) : Bool := (p.ratio sp pal term?).isSome

/-- Whether the pair is measured only thanks to the terminal's reported colours `term?`: it has a
ratio with them and none without. -/
def Pair.termMeasured (p : Pair) (sp : ThemeSpec) (pal : Array UInt32)
    (term? : Option (Array UInt32)) : Bool :=
  term?.isSome && (p.ratio sp pal none).isNone && (p.ratio sp pal term?).isSome

end Ideil.UI.Paint
