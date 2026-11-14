/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Id
import Ideil.UI.ThemeRecipe

/-!
# Paint provenance: the types

What paints each element of a frame, as the theme designer holds it: the value that is drawn
(`Source`), the slot whose edit takes it over (`Owner`), one `Mark` per cell and per drawn op, the
decoded scene (`SlotMap`) and the foreground/background pairs the app really draws (`Pair`).

The module imports no `State`, so the designer's state (`Ideil/UI/ColorPicker.lean`) can hold
these types; the decode is `Ideil/UI/Paint/Decode.lean`, the probe specs
`Ideil/UI/Paint/Probe.lean` and the pairs `Ideil/UI/Paint/Pairs.lean`.

## References

* `docs/decisions/WP7-TH14-provenance.md`: paint provenance.
-/

namespace Ideil.UI.Paint

open Ideil.Term

/-! ## Places -/

/-- A rectangle in scene points (GUI) or scene cells (terminal, the GUI drawn in cells). -/
structure Box where
  /-- The left edge. -/
  x : Nat
  /-- The top edge. -/
  y : Nat
  /-- The width. -/
  w : Nat
  /-- The height. -/
  h : Nat
deriving BEq, Repr, Inhabited, Hashable

/-- Whether the box has no area. -/
def Box.isEmpty (b : Box) : Bool := b.w == 0 || b.h == 0

/-- Whether the box lies inside a `w × h` area at the origin. -/
def Box.inside (b : Box) (w h : Nat) : Bool := b.x + b.w ≤ w && b.y + b.h ≤ h

/-- Whether the place `(x, y)` is inside the box. -/
def Box.contains (b : Box) (x y : Nat) : Bool :=
  b.x ≤ x && x < b.x + b.w && b.y ≤ y && y < b.y + b.h

/-- Whether `a` covers all of `b`. -/
def Box.covers (a b : Box) : Bool :=
  a.x ≤ b.x && a.y ≤ b.y && b.x + b.w ≤ a.x + a.w && b.y + b.h ≤ a.y + a.h

/-- The overlap of two boxes (empty when they do not meet). -/
def Box.inter (a b : Box) : Box :=
  let x := max a.x b.x
  let y := max a.y b.y
  let x1 := min (a.x + a.w) (b.x + b.w)
  let y1 := min (a.y + a.h) (b.y + b.h)
  ⟨x, y, x1 - min x1 x, y1 - min y1 y⟩

/-- The box's centre. -/
def Box.centre (b : Box) : Nat × Nat := (b.x + b.w / 2, b.y + b.h / 2)

/-! ## Provenance -/

/-- Slots hash by their position in `ThemeSlot.all`. -/
instance : Hashable ThemeSlot := ⟨fun k => hash k.index⟩

/-- The foreground or the background channel of a slot's style. -/
inductive Channel
  /-- The foreground. -/
  | fg
  /-- The background. -/
  | bg
deriving BEq, Hashable, Repr, Inhabited, DecidableEq

/-- The channel's name in keys (`editor.text.fg`). -/
def Channel.key : Channel → String
  | .fg => "fg"
  | .bg => "bg"

/-- The places where the drawing code computes a colour or draws one outside the theme, so that no
single slot owns what it draws. Each is named with its reason (`KnownSite.label`) and is never
offered for Fix. -/
inductive KnownSite
  /-- The tab hover pill (`PxTabs.hoverBg`): 6 % of the editor text mixed into the tab strip
  when both are explicit, else `tab.hoverBackground` or the strip. -/
  | hoverTint
  /-- The hover's status band (`PxHover.lighten20`): the hover background lightened by a fifth
  when it is explicit, else the background itself. -/
  | hoverLighten
  /-- The scroll slider (`PxIcons.sliderUnblend`): the slider colour with VS Code's alpha undone
  over the background when both are explicit, else the slider colour. -/
  | sliderUnblend
  /-- An op drawn with an alpha below 255: the backend blends it with what is under it. -/
  | alpha
  /-- A soft shadow. -/
  | shadow
  /-- A colour the program in the terminal wrote (SGR runs: the 16 colours, 256-colour and
  24-bit). -/
  | program
  /-- A constant colour of the drawing code, not part of the theme. -/
  | constant
  /-- A colour that a branch chose although it is a slot's value: the slot's own value did not
  reproduce the element (substitution failed). -/
  | branch
  /-- White or black, whichever reads on a control's fill, where the theme sets no text colour for
  the control (`ThemePalette.controlText`). -/
  | readable
  /-- A computed colour no other site explains. -/
  | unexplained
deriving BEq, Hashable, Repr, Inhabited, DecidableEq

/-- What the designer says about a known site. -/
def KnownSite.label : KnownSite → String
  | .hoverTint => "tab hover tint, from editor.foreground and the tab strip, or tab.hoverBackground"
  | .hoverLighten => "hover status band, the hover background lightened"
  | .sliderUnblend => "scroll slider, from the slider colour and the background"
  | .alpha => "translucent, blended with what is under it"
  | .shadow => "shadow"
  | .program => "colour from the program's output"
  | .constant => "fixed colour, not part of the theme"
  | .branch => "colour chosen by a branch of the drawing code"
  | .readable => "white or black, whichever reads on the control's fill"
  | .unexplained => "computed colour"

/-- What a drawn colour is, as the value probe and substitution establish it. -/
inductive Source
  /-- The verbatim value of a slot channel; substitution confirmed it. -/
  | slot (k : ThemeSlot) (ch : Channel)
  /-- GUI: a `.default` the backend palette draws as the editor's default (`editor.text`'s
  channel, or `chrome.borderLine` for a decoration line) while that slot is `.default` too. -/
  | viaDefault (k : ThemeSlot) (ch : Channel)
  /-- GUI: palette entry `n` (0–15), drawn through the `terminal.ansi*` slot `n`. -/
  | ansi (n : Nat)
  /-- Terminal: the terminal's own default colour; unknown to IDEiL unless the terminal reports
  it. -/
  | termDefault
  /-- Terminal: entry `n` of the terminal's own 16- or 256-colour palette. -/
  | termAnsi (n : Nat)
  /-- A colour the drawing code computed (blend, lighten, alpha) or chose by a branch
  substitution rejected; `site` names the known site. Never offered for Fix. -/
  | derived (site : KnownSite)
  /-- A constant outside the theme. -/
  | fixed (c : Color)
deriving BEq, Repr, Inhabited

/-- The slot whose edit takes an element over, as the owner probe establishes it. -/
inductive Owner
  /-- The owner job's column is not merged yet. -/
  | pending
  /-- The first slot channel the drawing code consulted. -/
  | slot (k : ThemeSlot) (ch : Channel)
  /-- A known site: no single slot owns it. -/
  | site (s : KnownSite)
  /-- No slot reaches it. -/
  | none
deriving BEq, Hashable, Repr, Inhabited

/-- The owner's slot channel, if a slot owns the element. -/
def Owner.slot? : Owner → Option (ThemeSlot × Channel)
  | .slot k ch => some (k, ch)
  | _ => Option.none

/-- One channel of a drawn element: what is drawn, and the slot whose edit changes it. -/
structure Paint where
  /-- What is drawn. -/
  drawn : Source
  /-- Who owns it (`pending` until the owner column is merged). -/
  owner : Owner := .pending
deriving BEq, Repr, Inhabited

/-- The owner's slot channel; `none` for constants, blends, elements no slot reaches and while
the owner column is not merged. -/
def Paint.owner? (p : Paint) : Option (ThemeSlot × Channel) := p.owner.slot?

/-- The known site that paints the element, if one does (from the value or the owner probe). -/
def Paint.site? (p : Paint) : Option KnownSite :=
  match p.drawn, p.owner with
  | .derived s, _ => some s
  | _, .site s => some s
  | .fixed _, _ => some .constant
  | _, _ => Option.none

/-- What a drawn element is for; it sets the WCAG target. -/
inductive Role
  /-- Editor cell text: 4.5. -/
  | glyph
  /-- UI text of `pt` points: 4.5, or 3.0 when at least 18 points or at least 14 points bold. -/
  | text (pt : Nat) (bold : Bool)
  /-- An icon (WCAG 1.4.11, non-text): 3.0. -/
  | icon
  /-- A line or an outline (non-text): 3.0. -/
  | line
  /-- A fill: surface on surface feeds the ladder, not the Check page. -/
  | surface
deriving BEq, Hashable, Repr, Inhabited

/-- The WCAG 2 contrast a role needs: 4.5 for text, 3.0 for large text, icons and lines, 1 for a
surface; with `high` (the designer's Contrast control at High) 7 for text and 4.5 for large text,
icons and lines. -/
def Role.target (r : Role) (high : Bool := false) : Float :=
  match r with
  | .glyph => if high then 7 else 4.5
  | .text pt bold =>
    if pt ≥ 18 || (bold && pt ≥ 14) then (if high then 4.5 else 3.0) else (if high then 7 else 4.5)
  | .icon | .line => if high then 4.5 else 3.0
  | .surface => 1.0

/-- What paints one element. -/
structure Mark where
  /-- The foreground, for an element with ink (a glyph, text, an icon, a line). -/
  fg? : Option Paint
  /-- The background (a cell's, a fill's own colour, or the surface under the ink). -/
  bg : Paint
  /-- What the element is for. -/
  role : Role
deriving BEq, Repr, Inhabited

/-- A drawn op or decoration: its box, its role, whether it is drawn over the cells, the element
of its colour and the element of the surface under it (its own element for a fill). Elements are
positions in the frame's element order (`SlotMap.paints`). -/
structure OpMark where
  /-- Where it paints (clipped), in the map's units. -/
  box : Box
  /-- What it is for. -/
  role : Role
  /-- Drawn after the cells (over the tiles). -/
  over : Bool
  /-- Its colour's element. -/
  elem : Nat
  /-- The element of the surface under it: the topmost earlier rect of the same pass under its
  centre, else the cell's background there, else the under-tile rect (its own for a fill). -/
  bgElem : Nat
  /-- For an outline (a stroke), its line's thickness: it paints only that far inside its box's
  edges; 0 for everything else, which paints its whole box. -/
  edge : Nat := 0
deriving BEq, Repr, Inhabited

/-- Whether the op paints the place (`x`, `y`): inside its box, and for an outline within its
line's thickness of the box's edges. -/
def OpMark.hits (o : OpMark) (x y : Nat) : Bool :=
  o.box.contains x y &&
    (o.edge == 0 || x < o.box.x + o.edge || y < o.box.y + o.edge ||
      x + o.edge ≥ o.box.x + o.box.w || y + o.edge ≥ o.box.y + o.box.h)

/-- The owner of each element of a frame in the decode's element order (per cell, row by row, its
shown background then its shown foreground; then the ops that carry a colour; then, in the GUI
drawn in cells, the decorations), as the owner job returns it. -/
abbrev OwnerColumn := Array Owner

/-- The decoded scene: what paints every element, the cells' and ops' places, and the
cell-to-point placement. -/
structure SlotMap where
  /-- The grid's width in cells. -/
  cols : Nat
  /-- The grid's height in cells. -/
  rows : Nat
  /-- What paints each element, in element order. -/
  paints : Array Paint
  /-- Per cell, row by row: whether it shows ink (a glyph or an underline). -/
  ink : Array Bool
  /-- Per cell, row by row: whether it is shown (inside a tile, or every cell without tiles). -/
  shown : Array Bool
  /-- The drawn ops and decorations, in drawing order (the last is topmost). -/
  ops : Array OpMark
  /-- The tiles that place cells at points (`Screen.tiles`; empty: cells are the units). -/
  tiles : Array Nat
  /-- A cell's width in hundredths of a point (0 when cells are the units). -/
  cellW : Nat := 0
  /-- A cell's height in hundredths of a point. -/
  cellH : Nat := 0
  /-- A coarse index over `ops`: per 16-unit band of `y`, the positions of the ops that meet it. -/
  index : Array (Array Nat) := #[]
  /-- Whether the owner column is merged. -/
  owned : Bool := false
deriving Inhabited, BEq, Repr

/-- What a cell's ink is for, from the slot whose colour it is (its owner, else the slot whose
value is drawn): a mark slot's foreground (a border, a guide, a box-drawing line) is a line, judged
at 3:1 as WCAG 1.4.11 asks; everything else in a cell is a glyph of text. -/
def cellRole (fg : Paint) : Role :=
  let slot? : Option (ThemeSlot × Channel) := fg.owner?.orElse fun _ =>
    match fg.drawn with
    | .slot k ch | .viaDefault k ch => some (k, ch)
    | _ => Option.none
  match slot? with
  | some (k, .fg) => if k.paints.usesFg && !k.paints.isText then .line else .glyph
  | _ => .glyph

/-- The mark of cell `i` (row by row). -/
def SlotMap.cellMark (m : SlotMap) (i : Nat) : Mark :=
  let fg? := if m.ink.getD i false then some (m.paints.getD (2 * i + 1) default) else none
  { fg?, bg := m.paints.getD (2 * i) default, role := (fg?.map cellRole).getD .glyph }

/-- The mark of a drawn op. -/
def SlotMap.opMark (m : SlotMap) (o : OpMark) : Mark :=
  if o.role == .surface then { fg? := none, bg := m.paints.getD o.elem default, role := o.role }
  else
    { fg? := some (m.paints.getD o.elem default), bg := m.paints.getD o.bgElem default,
      role := o.role }

/-- A foreground drawn on a background, with its role, how many elements show it and one sample
place. -/
structure Pair where
  /-- The foreground. -/
  fg : Paint
  /-- The background. -/
  bg : Paint
  /-- What the foreground is for. -/
  role : Role
  /-- The scene it is drawn in. -/
  scene : Scene.Id
  /-- One place it is drawn at (the first in reading order). -/
  place : Box
  /-- A human name of the place from the scene's region table ("editor, line 9"). -/
  where_ : String
  /-- How many elements show it. -/
  count : Nat
  /-- The foreground's and the background's element at `place` (the frame's element order). -/
  elems : Nat × Nat := (0, 0)
deriving BEq, Repr, Inhabited

/-! ## The presets -/

/-- The theme presets every provenance test and acceptance row runs: `ThemeSpec.presets` (Dark
2026, Dark Modern, Dark+ GUI, dark16, Light+, Light 2026, IDEiL Dark, IDEiL Light) followed by the
terminal defaults `darkPlus` and `dark2026Term`. -/
def presetMatrix : Array ThemeSpec := ThemeSpec.presets ++ #[.darkPlus, .dark2026Term]

/-- The presets' keys in `presetMatrix` order (several presets share a display name). -/
def presetKeys : Array String :=
  #["dark2026", "darkModern", "darkPlusGui", "dark16", "light", "light2026", "ideilDark",
    "ideilLight", "darkPlus", "dark2026Term"]

end Ideil.UI.Paint
