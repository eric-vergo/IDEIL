/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Id
import Ideil.UI.ThemeRecipe

/-!
# Paint provenance: the types

What paints each element of a frame, as the theme designer holds it:

* the value that is drawn (`Source`);
* the slot whose edit takes it over (`Owner`);
* one `Mark` for each cell and for each drawn op;
* the decoded scene (`SlotMap`);
* the foreground/background pairs that the app really draws (`Pair`).

The module imports no `State`, so the state of the designer (`Ideil/UI/ColorPicker.lean`) can hold
these types. The decode is in `Ideil/UI/Paint/Decode.lean`, the probe specs are in
`Ideil/UI/Paint/Probe.lean` and the pairs are in `Ideil/UI/Paint/Pairs.lean`.

## References

* `docs/design/theme-designer.md`: paint provenance.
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

/-- True if the box has no area. -/
def Box.isEmpty (b : Box) : Bool := b.w == 0 || b.h == 0

/-- True if the box is in a `w × h` area at the origin. -/
def Box.inside (b : Box) (w h : Nat) : Bool := b.x + b.w ≤ w && b.y + b.h ≤ h

/-- True if the place `(x, y)` is in the box. -/
def Box.contains (b : Box) (x y : Nat) : Bool :=
  b.x ≤ x && x < b.x + b.w && b.y ≤ y && y < b.y + b.h

/-- True if `a` covers all of `b`. -/
def Box.covers (a b : Box) : Bool :=
  a.x ≤ b.x && a.y ≤ b.y && b.x + b.w ≤ a.x + a.w && b.y + b.h ≤ a.y + a.h

/-- The overlap of two boxes (empty when they do not meet). -/
def Box.inter (a b : Box) : Box :=
  let x := max a.x b.x
  let y := max a.y b.y
  let x1 := min (a.x + a.w) (b.x + b.w)
  let y1 := min (a.y + a.h) (b.y + b.h)
  ⟨x, y, x1 - min x1 x, y1 - min y1 y⟩

/-- The center of the box. -/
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

/-- The places where the code that draws computes a color or draws a color outside the theme. Thus
no single slot owns what such a place draws. Each place is named with its reason
(`KnownSite.label`), and it is never offered for Fix. -/
inductive KnownSite
  /-- The tab hover pill (`PxTabs.hoverBg`): 6 % of the editor text mixed into the tab strip
  when both are explicit, else `tab.hoverBackground` or the strip. -/
  | hoverTint
  /-- The hover's status band (`PxHover.lighten20`): the hover background lightened by a fifth
  when it is explicit, else the background itself. -/
  | hoverLighten
  /-- The scroll slider (`PxIcons.sliderUnblend`). When the slider color and the background are
  explicit, this is the slider color with the alpha of VS Code undone over the background. Else it
  is the slider color. -/
  | sliderUnblend
  /-- An op drawn with an alpha below 255: the backend blends it with what is under it. -/
  | alpha
  /-- A soft shadow. -/
  | shadow
  /-- A color that the program in the terminal wrote (SGR runs: the 16 colors, 256-color and
  24-bit). -/
  | program
  /-- A constant color of the code that draws, which is not part of the theme. -/
  | constant
  /-- A color that a branch chose although it is the value of a slot. The value of the slot itself
  did not reproduce the element (substitution failed). -/
  | branch
  /-- White or black, the one that reads on the fill of a control, where the theme sets no text
  color for the control (`ThemePalette.controlText`). -/
  | readable
  /-- A computed color that no other site explains. -/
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

/-- What a drawn color is, as the value probe and substitution show it. -/
inductive Source
  /-- The verbatim value of a slot channel. Substitution confirmed it. -/
  | slot (k : ThemeSlot) (ch : Channel)
  /-- GUI: a `.default` that the backend palette draws as the default of the editor, when that slot
  is also `.default`. The default is the channel of `editor.text`, or `chrome.borderLine` for a
  decoration line.
  -/
  | viaDefault (k : ThemeSlot) (ch : Channel)
  /-- GUI: palette entry `n` (0–15), drawn through the `terminal.ansi*` slot `n`. -/
  | ansi (n : Nat)
  /-- Terminal: the default color of the terminal itself. IDEiL does not know it unless the terminal
  reports it. -/
  | termDefault
  /-- Terminal: entry `n` of the 16- or 256-color palette of the terminal itself. -/
  | termAnsi (n : Nat)
  /-- A color that the code that draws computed (blend, lighten, alpha), or chose by a branch that
  substitution rejected. `site` names the known site. It is never offered for Fix. -/
  | derived (site : KnownSite)
  /-- A constant outside the theme. -/
  | fixed (c : Color)
deriving BEq, Repr, Inhabited

/-- The slot whose edit takes an element over, as the owner probe establishes it. -/
inductive Owner
  /-- The owner job's column is not merged yet. -/
  | pending
  /-- The first slot channel that the code that draws examined. -/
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

/-- The slot channel of the owner. The value is `none` for constants, blends, elements that no slot
reaches, and when the owner column is not merged. -/
def Paint.owner? (p : Paint) : Option (ThemeSlot × Channel) := p.owner.slot?

/-- The known site that paints the element, if one does (from the value or the owner probe). -/
def Paint.site? (p : Paint) : Option KnownSite :=
  match p.drawn, p.owner with
  | .derived s, _ => some s
  | _, .site s => some s
  | .fixed _, _ => some .constant
  | _, _ => Option.none

/-- What a drawn element is for. It sets the WCAG target. -/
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

/-- The WCAG 2 contrast that a role must have:

* 4.5 for text;
* 3.0 for large text, icons and lines;
* 1 for a surface.

With `high` (the Contrast control of the designer at High), it is 7 for text and 4.5 for large text,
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
  /-- The background (that of a cell, the color of a fill itself, or the surface under the ink). -/
  bg : Paint
  /-- What the element is for. -/
  role : Role
deriving BEq, Repr, Inhabited

/-- A drawn op or decoration. It has its box, its role, and if it is drawn over the cells. It also
has the element of its color, and the element of the surface under it (its own element for a fill).
Elements are positions in the element order of the frame (`SlotMap.paints`). -/
structure OpMark where
  /-- Where it paints (clipped), in the map's units. -/
  box : Box
  /-- What it is for. -/
  role : Role
  /-- Drawn after the cells (over the tiles). -/
  over : Bool
  /-- The element of its color. -/
  elem : Nat
  /-- The element of the surface under it (its own element for a fill). This is the topmost earlier
  rect of the same pass under its center. Else it is the background of the cell there, else the
  under-tile rect. -/
  bgElem : Nat
  /-- For an outline (a stroke), the thickness of its line. It paints only that far in from the
  edges of its box. The value is 0 for all other ops, which paint their full box. -/
  edge : Nat := 0
deriving BEq, Repr, Inhabited

/-- True if the op paints the place (`x`, `y`). The place is in its box and, for an outline, in the
thickness of its line from the edges of the box. -/
def OpMark.hits (o : OpMark) (x y : Nat) : Bool :=
  o.box.contains x y &&
    (o.edge == 0 || x < o.box.x + o.edge || y < o.box.y + o.edge ||
      x + o.edge ≥ o.box.x + o.box.w || y + o.edge ≥ o.box.y + o.box.h)

/-- The owner of each element of a frame, in the element order of the decode, as the owner job
returns it. The order is this:

* for each cell, row by row, its shown background, then its shown foreground;
* the ops that carry a color;
* in the GUI drawn in cells, the decorations. -/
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
  /-- For each cell, row by row: the cell shows ink (a glyph or an underline). -/
  ink : Array Bool
  /-- For each cell, row by row: the cell is shown (in a tile, or each cell without tiles). -/
  shown : Array Bool
  /-- The drawn ops and decorations, in the order that they are drawn (the last is topmost). -/
  ops : Array OpMark
  /-- The tiles that put cells at points (`Screen.tiles`). When it is empty, cells are the units. -/
  tiles : Array Nat
  /-- A cell's width in hundredths of a point (0 when cells are the units). -/
  cellW : Nat := 0
  /-- A cell's height in hundredths of a point. -/
  cellH : Nat := 0
  /-- A coarse index over `ops`: per 16-unit band of `y`, the positions of the ops that meet it. -/
  index : Array (Array Nat) := #[]
  /-- True if the owner column is merged. -/
  owned : Bool := false
deriving Inhabited, BEq, Repr

/-- What the ink of a cell is for, from the slot whose color it is (its owner, else the slot whose
value is drawn). The foreground of a mark slot (a border, a guide, a box-drawing line) is a line,
judged at 3:1 as WCAG 1.4.11 asks. All other ink in a cell is a glyph of text. -/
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
  /-- One place that it is drawn at (the first in the order of reading). -/
  place : Box
  /-- A human name of the place from the scene's region table ("editor, line 9"). -/
  where_ : String
  /-- How many elements show it. -/
  count : Nat
  /-- The foreground's and the background's element at `place` (the frame's element order). -/
  elems : Nat × Nat := (0, 0)
deriving BEq, Repr, Inhabited

/-! ## The presets -/

/-- The theme presets that each provenance test and acceptance row runs. These are
`ThemeSpec.presets` (Dark 2026, Dark Modern, Dark+ GUI, dark16, Light+, Light 2026, IDEiL Dark,
IDEiL Light), then the terminal defaults `darkPlus` and `dark2026Term`. -/
def presetMatrix : Array ThemeSpec := ThemeSpec.presets ++ #[.darkPlus, .dark2026Term]

/-- The keys of the presets, in the order of `presetMatrix` (some presets share a name that is
shown). -/
def presetKeys : Array String :=
  #["dark2026", "darkModern", "darkPlusGui", "dark16", "light", "light2026", "ideilDark",
    "ideilLight", "darkPlus", "dark2026Term"]

end Ideil.UI.Paint
