/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeSpec
import Ideil.UI.ThemeImportReport
import Ideil.UI.ThemePreview.Cache
import Ideil.UI.ThemeCheck
import Ideil.Term.Input
import Ideil.UI.Layout.Cells
import Ideil.Core.Hex
import Ideil.Core.Text

/-!
# Colour picker

The picker of the theme editor tab (`DocKind.themeEditor`), pure: one slot's foreground or
background colour, held as HSL (`Float`s: `h` in degrees `[0, 360)`, `s` and `l` in percent), so an
RGB edit round-trips exactly and a grey keeps its hue. `color` is `hslToRgb hsl`.

The box (`boxW × boxH` cells, placed by `Hover.place` in the slot list) has, by row:

* 0 the title (`token.keyword · fg`, cut to 30 cells) and the `[✓][✗]` buttons (OK / Cancel, also
  in the compact box),
* 1 a 24-cell hue strip (15° a cell) and the new / old swatches, 2 the `▲` hue cursor,
* 3-10 a 16 × 8 saturation / lightness grid (2 cells a step; `◆` the selected cell): `s = i·100/15`
  left to right, `l` = 100 85 70 50 35 20 10 0 % top (white) to bottom (black); the
  50 % row gives the pure, fully saturated hue at its right end,
* 11 the fields `◂R 86 ▸ ◂G 156▸ ◂B 214▸ #569CD6` (the focused one reversed; the `◂ ▸`
  glyphs nudge the value by ∓1 / ±1, Shift ±16),
* 12 the flags `[B]old [I]talic [U]nderline [R]everse`, 13 the buttons `[OK]  [Cancel]  [Default]`
  and a hint.

Keys (`Picker.key`): Tab next field; Left/Right adjust the focused field (hue: one cell, Shift
1°; grid: one column, Shift 1 %; R/G/B: ±1, Shift ±16; flags: move); Up/Down move in the grid
(off its top / bottom to the next field) or switch fields; hex digits type a colour (applied at
6 digits; any other character, or a seventh digit, is refused with `invalid hex` on
the hint row and the field in the error colour; a pasted `#RRGGBB` applies); Backspace; Space
toggles the focused flag; Enter applies and closes; Esc restores the colour the picker opened with.
Mouse: `Picker.press` (relative cell in the box: the nudges, the buttons, the title glyphs) and
`Picker.wheel` (hue ±15° / Shift 1°, grid one lightness row / Shift one saturation column, R/G/B
±1 / Shift ±16; wheel down acts as Right / Down).

## References

* `docs/decisions/WP3-U10b-theme-editor.md`: the theme editor and its picker.
* `docs/decisions/WP4-W5-theme-mouse.md`: the picker by mouse.
-/

namespace Ideil.UI

open Ideil.Term

/-- Which colour of the slot's style the picker edits. -/
inductive PickField
  /-- The foreground. -/
  | fg
  /-- The background. -/
  | bg
deriving BEq, Repr, Inhabited

/-- The focused part of the picker. -/
inductive PickFocus
  /-- The hue strip. -/
  | hueStrip
  /-- The saturation / lightness grid. -/
  | slGrid
  /-- The red field. -/
  | r
  /-- The green field. -/
  | g
  /-- The blue field. -/
  | b
  /-- The `#RRGGBB` field. -/
  | hex
  /-- The font flags. -/
  | flags
deriving BEq, Repr, Inhabited

namespace PickFocus
/-- The Tab order of the parts. -/
def order : Array PickFocus := #[.hueStrip, .slGrid, .r, .g, .b, .hex, .flags]
/-- The position of `f` in `order`. -/
def idx (f : PickFocus) : Nat := (order.findIdx? (· == f)).getD 0
/-- The part after `f` (Tab), wrapping. -/
def next (f : PickFocus) : PickFocus := order.getD ((f.idx + 1) % order.size) .hueStrip
/-- The part before `f` (Shift-Tab), wrapping. -/
def prev (f : PickFocus) : PickFocus := order.getD ((f.idx + order.size - 1) % order.size) .hueStrip
end PickFocus

namespace ColorPicker

/-! ### Arithmetic -/

private def fmod (a b : Float) : Float := a - b * (a / b).floor
private def fabs (a : Float) : Float := if a < 0 then -a else a
private def roundNat (x : Float) : Nat := if x ≤ 0 then 0 else (x + 0.5).floor.toUInt64.toNat
private def clamp255 (x : Float) : Nat := min 255 (roundNat x)

/-- RGB (0-255) to HSL (degrees, percent, percent). Greys have hue 0. -/
def rgbToHsl (rgb : Nat × Nat × Nat) : Float × Float × Float :=
  let (r, g, b) := rgb
  let r := r.toFloat / 255
  let g := g.toFloat / 255
  let b := b.toFloat / 255
  let mx := max r (max g b)
  let mn := min r (min g b)
  let l := (mx + mn) / 2
  let d := mx - mn
  if d ≤ 0 then (0, 0, l * 100) else
  let s := d / (1 - fabs (2 * l - 1))
  let h := if mx == r then 60 * fmod ((g - b) / d) 6
    else if mx == g then 60 * ((b - r) / d + 2)
    else 60 * ((r - g) / d + 4)
  (fmod h 360, min 100 (s * 100), l * 100)

/-- HSL (degrees, percent, percent) to RGB (0-255). -/
def hslToRgb (hsl : Float × Float × Float) : Nat × Nat × Nat :=
  let (h, s, l) := hsl
  let h := fmod h 360
  let s := (max 0 (min 100 s)) / 100
  let l := (max 0 (min 100 l)) / 100
  let c := (1 - fabs (2 * l - 1)) * s
  let x := c * (1 - fabs (fmod (h / 60) 2 - 1))
  let m := l - c / 2
  let (r, g, b) :=
    if h < 60 then (c, x, 0) else if h < 120 then (x, c, 0) else if h < 180 then (0, c, x)
    else if h < 240 then (0, x, c) else if h < 300 then (x, 0, c) else (c, 0, x)
  (clamp255 ((r + m) * 255), clamp255 ((g + m) * 255), clamp255 ((b + m) * 255))

/-- HSL rounded to whole degrees / percent (tests, display). -/
def hslNat (hsl : Float × Float × Float) : Nat × Nat × Nat :=
  let (h, s, l) := hsl
  (roundNat h % 360, roundNat s, roundNat l)

/-- `#RRGGBB`. -/
def hexOf (rgb : Nat × Nat × Nat) : String :=
  let (r, g, b) := rgb
  Ideil.Core.Hex.rgbHexUpper r g b

/-- Whether `c` is a hex digit (either case). -/
def isHexDigit (c : Char) : Bool := Ideil.Core.Hex.isHexDigit c

/-- `RRGGBB` or `#RRGGBB` (either case). -/
def parseHex (t : String) : Option (Nat × Nat × Nat) :=
  let cs := (if t.startsWith "#" then (t.drop 1).toString else t).toList
  if cs.length != 6 then none else
  match cs.mapM Ideil.Core.Hex.hexVal? with
  | some [a, b, c, d, e, f] => some (a * 16 + b, c * 16 + d, e * 16 + f)
  | _ => none

/-- RGB of any `Color` (`default`: `dflt`). -/
def rgbOfColor (c : Color) (dflt : Nat × Nat × Nat) : Nat × Nat × Nat :=
  match c with
  | .default => dflt
  | .std n => Ansi.ansi16.getD (n % 8) dflt
  | .bright n => Ansi.ansi16.getD (8 + n % 8) dflt
  | .idx n => Ansi.idxRgb n
  | .rgb r g b => (r.toNat, g.toNat, b.toNat)

/-- The truecolour `Color` of `rgb`. -/
def colorOf (rgb : Nat × Nat × Nat) : Color :=
  let (r, g, b) := rgb
  .rgb r.toUInt8 g.toUInt8 b.toUInt8

/-! ### Geometry -/

/-- The box's width (cells). -/
def boxW : Nat := 40
/-- The box's height (rows), with the hint row. -/
def boxH : Nat := 14
/-- The hue strip's width (cells, 15° each). -/
def hueCells : Nat := 24
/-- The grid's saturation steps (columns of 2 cells). -/
def gridCols : Nat := 16
/-- The grid's lightness rows. -/
def gridRows : Nat := 8
/-- The row of the hue strip. -/
def hueRow : Nat := 1
/-- The row of the grid's first row. -/
def gridRow : Nat := 3
/-- The row of the R / G / B / hex fields. -/
def fieldRow : Nat := 11
/-- The row of the font flags. -/
def flagRow : Nat := 12

/-- The saturation (percent) of grid column `i`. -/
def gridS (i : Nat) : Float := i.toFloat * 100 / 15
/-- The rows' lightness, with a 50 % row (pure hues at full saturation). -/
def gridLs : Array Float := #[100, 85, 70, 50, 35, 20, 10, 0]
/-- The lightness (percent) of grid row `j`. -/
def gridL (j : Nat) : Float := gridLs.getD j 0
/-- The row of the buttons. -/
def buttonRow : Nat := flagRow + 1
/-- The compact box's height, when 14 rows do not fit: the flags row is kept (13 rows); only the
buttons row goes (Enter / Esc and the title's `✓ ✗` cover it). -/
def compactH : Nat := flagRow + 1
/-- The hue (degrees) of hue strip cell `i`. -/
def hueOf (i : Nat) : Float := i.toFloat * 15

/-- The fields row: (focus, x, width). -/
def fieldCells : Array (PickFocus × Nat × Nat) :=
    #[(.r, 1, 7), (.g, 9, 7), (.b, 17, 7), (.hex, 25, 8)]

/-- Column of the `invalid` hint on the fields row. -/
def invalidCol : Nat := 33

/-- The picker's buttons. -/
inductive PickButton
  /-- Apply and close. -/
  | ok
  /-- Restore the colour the picker opened with and close. -/
  | cancel
  /-- Close with the edited colour set to the default colour (`Color.default`). -/
  | dflt
deriving BEq, Repr, Inhabited

/-- The buttons row: (button, x, width, label). -/
def buttonCells : Array (PickButton × Nat × Nat × String) :=
  #[(.ok, 1, 4, "[OK]"), (.cancel, 7, 8, "[Cancel]"), (.dflt, 17, 9, "[Default]")]

/-- The title row's glyph buttons `[✓][✗]` (OK, Cancel): (button, x, width, label). -/
def titleCells : Array (PickButton × Nat × Nat × String) :=
  #[(.ok, 34, 3, "[✓]"), (.cancel, 37, 3, "[✗]")]

/-- The title's width (it is ellipsized to leave room for `titleCells`). -/
def titleW : Nat := 30

/-- The R/G/B field and nudge direction at column `rx` of the fields row: `◂` (−1), `▸` (+1). -/
def nudgeAt (rx : Nat) : Option (PickFocus × Int) :=
  (fieldCells.find? fun (f, x, w) => f != .hex && (rx == x || rx == x + w - 1)).map fun (f, x, _) =>
    (f, if rx == x then -1 else 1)

/-- The flags row: (flag index, x, width, label). -/
def flagCells : Array (Nat × Nat × Nat × String) :=
  #[(0, 1, 6, "[B]old"), (1, 8, 8, "[I]talic"), (2, 17, 11, "[U]nderline"), (3, 29, 9, "[R]everse")]

/-- Flag `i` of `st` (0 bold, 1 italic, 2 underline, 3 reverse). -/
def flagOf (st : Style) : Nat → Bool
  | 0 => st.bold | 1 => st.italic | 2 => st.underline | _ => st.reverse

/-- `st` with flag `i` toggled (the indices of `flagOf`). -/
def toggleFlag (st : Style) : Nat → Style
  | 0 => { st with bold := !st.bold }
  | 1 => { st with italic := !st.italic }
  | 2 => { st with underline := !st.underline }
  | _ => { st with reverse := !st.reverse }

end ColorPicker

open ColorPicker in
/-- An open colour picker: the slot, which of its colours, the colour as HSL, the hex typed so
far, the focused part, the style it opened with (Esc restores it) and the style as edited
(flags). -/
structure Picker where
  /-- The slot being edited. -/
  slot : ThemeSlot
  /-- Which of its colours. -/
  field : PickField := .fg
  /-- The colour as HSL: hue in degrees, saturation and lightness in percent. -/
  hsl : Float × Float × Float := (0, 0, 0)
  /-- The hex digits typed so far. -/
  hexInput : String := ""
  /-- The focused part. -/
  focus : PickFocus := .slGrid
  /-- The style the picker opened with (Esc and Cancel restore it). -/
  orig : Style := {}
  /-- The style as edited (the colour and the flags). -/
  style : Style := {}
  /-- The last hex input was refused (shown on the hint row). -/
  hexErr : String := ""
  /-- Six digits were just applied; a seventh is refused. -/
  hexDone : Bool := false
  /-- The title's subject when it is not the slot (a seed: `Keyword seed`). -/
  label : String := ""
deriving Inhabited

/-- A state of the theme being designed, for undo and redo: the spec and its recipe. -/
structure ThemeSnap where
  /-- The spec. -/
  spec : ThemeSpec
  /-- The recipe, once the designer has one. -/
  recipe? : Option ThemeRecipe
deriving Inhabited

/-- The theme designer's own state (`EditorDoc.themeEd`): the page, the selection and its card,
the preview's arrangement and cache, the recipe being edited with its undo history, the hint row's
message, and the open colour picker. The selected slot is also the buffer's cursor line. -/
structure ThemeEditorState where
  /-- The open picker, if any. -/
  picker : Option Picker := none
  /-- The focused flag of the flags row (an index of `ColorPicker.flagCells`). -/
  flagsCol : Nat := 0
  /-- A grid drag is in progress (the GUI's mouse drag). -/
  dragging : Bool := false
  /-- The first list row set by the wheel (`ThemeEditor.listTop` honours it); a key that moves
  the selection, and opening the picker, clear it; a press on a drawn row keeps it
  (`State.holdListView`). -/
  wheelTop? : Option Nat := none
  /-- With pixel chrome, the points of the wheel's first list row scrolled out above the list
  (below a row's height; read only while `wheelTop?` holds a row). -/
  wheelSub : Nat := 0
  /-- The theme when the picker opened: closing it with the styles unchanged
  (Cancel, Esc, OK on the same colour) gives the theme its name back (no `(edited)`). -/
  specAtOpen? : Option ThemeSpec := none
  /-- The page shown (`ThemeSlot.Tab`). -/
  page : ThemeSlot.Tab := .palette
  /-- The header's filter (`/`): every page lists only the rows whose slot name, group or VS Code
  key (a seed's name or group; a failure's ink, surface or place) contains it, ignoring case;
  empty: every row. -/
  filter : String := ""
  /-- The filter takes the typed text (`/` or a press on it; Enter, an arrow or Esc ends it). -/
  filtering : Bool := false
  /-- What is selected. -/
  sel : ThemePreview.Selection := .seed .background
  /-- The selection's card is open in the list column. -/
  cardOpen : Bool := false
  /-- `v`: the list column hidden (wide) or the preview shown instead of the list (narrow). -/
  swapped : Bool := false
  /-- `t` stepping: the index of the stepped region in the visible map's `steps`. -/
  step? : Option Nat := none
  /-- The element the probe line describes (pointed at, stepped to or clicked), in scene cells. -/
  probe? : Option (Nat × Nat) := none
  /-- The probe line describes the element's background (`b`), else its foreground. -/
  probeBg : Bool := false
  /-- The scene shown (`s`, `S`). -/
  scene : Scene.Id := .workbench
  /-- The recipe being edited, for the theme in use (`recipeFor`): the theme file's, a preset's own,
  or the theme fitted to seeds, prepared by a job (`recipeWant?`). -/
  recipe? : Option ThemeRecipe := none
  /-- The derive environment of `recipe?` in its mode, for the edits that re-derive only the
  slots they reach. -/
  env? : Option ThemeRecipe.Env := none
  /-- The digest (`ThemePreview.specHash`) of the theme `recipe?` derives: a theme set from outside
  the designer (a preset picked meanwhile) makes the recipe stale. -/
  recipeFor : UInt64 := 0
  /-- The theme when the designer opened (Cancel restores it). -/
  atOpen? : Option ThemeSnap := none
  /-- Undo history, newest last. -/
  undo : Array ThemeSnap := #[]
  /-- Redo history, newest last. -/
  redo : Array ThemeSnap := #[]
  /-- The slots (by `ThemeSlot.index`) whose style the last edit changed (the pills' `●`). -/
  lastChanged : Array Nat := #[]
  /-- The hint row's message (the designer raises no toast); empty: the page's keys. -/
  hint : String := ""
  /-- The preview's cache (`ThemePreview.kick` fills it). -/
  preview : Option ThemePreview.Cache := none
  /-- The visible scene, built once per scene and size. -/
  port : Option ThemePreview.Port := none
  /-- The scenes shown before at the visible size, most recent first, each with its port and its
  cache (frame, map, owners, reach), so that showing one again (`s`, a Check page move) neither
  builds nor probes it again while its keys hold. -/
  parked : Array (ThemePreview.Port × ThemePreview.Cache) := #[]
  /-- The reach job issued and not answered (`AppJob.themeReach`): what it was made for. -/
  reachWant? : Option ThemePreview.ReachKey := none
  /-- The map job issued and not answered (`AppJob.themeMap`): the digest of what it decodes
  (`ThemePreview.mapDigest`). -/
  mapWant? : Option UInt64 := none
  /-- A press on the preview while its map was being decoded (scene cell, background side): the
  selection it asks for, made when the map arrives. -/
  pickWant? : Option (Nat × Nat × Bool) := none
  /-- The owner job issued and not answered: its owner key, scene and shape. -/
  ownerWant? : Option (UInt64 × Scene.Id × UInt64) := none
  /-- The pair job issued and not answered: its keys. -/
  pairsWant? : Option (UInt64 × UInt64) := none
  /-- The recipe job issued and not answered (`AppJob.themeRecipe`): the digest of the theme it
  prepares the recipe for. -/
  recipeWant? : Option UInt64 := none
  /-- The edits made before the recipe arrived, oldest first; applied, in order, when it does. -/
  pending : Array ThemeRecipe.Edit := #[]
  /-- A Save asked for before the recipe arrived: made, with the recipe, when it does. -/
  saveWanted : Bool := false
  /-- The edit the recipe job is preparing (`AppJob.themeWork`: a mode switch, the other mode
  generated, following the macOS appearance, a contrast level) and the digest it was asked
  with; edits made meanwhile wait in `pending`. -/
  work? : Option (UInt64 × ThemeRecipe.Edit) := none
  /-- The failing pairs the counts and the header show (`ThemeEditor.failuresNow?`), with the
digest of what they were judged from (`ThemeEditor.failuresKey`): worked out once per step, read
by every frame. -/
  failsMemo : Option (UInt64 × Array ThemeCheck.Failure) := none
  /-- The Check page's report (`ThemeCheck.Report`), built while the page is shown. -/
  check? : Option ThemeCheck.Report := none
  /-- The selected failure of the Check list (its index). -/
  checkSel : Nat := 0
  /-- `q`: the colour depth the preview and the Check page show (`none`: 24 bits). -/
  depthCaps? : Option Ansi.Caps := none
  /-- The depth job's answer: its key and every scene's pairs at that depth. -/
  depth? : Option (UInt64 × Array ThemeCheck.DepthPair) := none
  /-- The depth job issued and not answered: its key. -/
  depthWant? : Option UInt64 := none
  /-- The visible scene at the depth shown, with what it was drawn for. -/
  depthFrame? : Option (UInt64 × Screen) := none
  /-- The visible scene's terminal rendition for the depth view, built once per scene and size. -/
  depthPort? : Option ThemeCheck.DepthPort := none
  /-- `F` asked for the recipe to be fitted to the theme again (not read from the theme file). -/
  fitAsked : Bool := false
  /-- The Contrast control's level when `F` was pressed: the fitted recipe keeps it. -/
  fitContrast? : Option ThemeRules.Contrast := none
  /-- `P`: the Pair view, the scene in both modes side by side. -/
  pairView : Bool := false
  /-- The other mode's theme for the Pair view: the recipe it was derived from (as
  `ThemePreview.otherInputs` reduces it), the spec and its derive environment. -/
  otherFor? : Option (ThemeRecipe × ThemeSpec × ThemeRecipe.Env) := none
  /-- The Pair view's second preview (`ThemePreview.kick` fills it). -/
  other? : Option ThemePreview.OtherView := none
  /-- An imported VS Code colour theme shown in the preview (and the window) until it is accepted
  (`Enter`) or cancelled (`Esc`); the recipe of the theme it replaced is kept meanwhile. -/
  importing? : Option ThemeImportView := none
deriving Inhabited

namespace Picker

open ColorPicker

/-- The picked colour as RGB. -/
def rgb (p : Picker) : Nat × Nat × Nat := hslToRgb p.hsl
/-- The picked colour. -/
def color (p : Picker) : Color := colorOf p.rgb

/-- The slot's style with the picked colour. -/
def current (p : Picker) : Style :=
  match p.field with
  | .fg => { p.style with fg := p.color }
  | .bg => { p.style with bg := p.color }

/-- A picker for `slot`'s `field` in style `st`; a default colour starts from `dflt`. -/
def ofColor (slot : ThemeSlot) (field : PickField) (st : Style) (dflt : Nat × Nat × Nat) : Picker :=
  let c := match field with | .fg => st.fg | .bg => st.bg
  { slot, field, hsl := rgbToHsl (rgbOfColor c dflt), orig := st, style := st }

/-- Set the colour from RGB (a grey keeps the hue). -/
def setRgb (p : Picker) (rgb : Nat × Nat × Nat) : Picker :=
  let (h, s, l) := rgbToHsl rgb
  { p with hsl := (if s ≤ 0 then p.hsl.1 else h, s, l) }

/-- Set the hue (degrees, wrapped into `[0, 360)`). -/
def setHue (p : Picker) (h : Float) : Picker :=
  let (_, s, l) := p.hsl
  { p with hsl := (fmodPos h, s, l) }
where fmodPos (h : Float) : Float := if h < 0 then h + 360 else if h ≥ 360 then h - 360 else h

/-- Set saturation and lightness (percent, clamped to 0 … 100). -/
def setSL (p : Picker) (s l : Float) : Picker :=
  let (h, _, _) := p.hsl
  { p with hsl := (h, max 0 (min 100 s), max 0 (min 100 l)) }

/-- The grid cell nearest to the colour. -/
def gridCell (p : Picker) : Nat × Nat :=
  let (_, s, l) := p.hsl
  let i := min 15 ((s * 15 / 100 + 0.5).floor.toUInt64.toNat)
  let dist (j : Nat) : Float := let d := gridL j - l; if d < 0 then -d else d
  let j := (List.range gridRows).foldl (fun b j => if dist j < dist b then j else b) 0
  (i, j)

/-- The hue strip cell nearest to the colour's hue. -/
def hueCell (p : Picker) : Nat := ((p.hsl.1 / 15 + 0.5).floor.toUInt64.toNat) % hueCells

private def bump (v : Nat) (d : Int) : Nat := (max 0 (min 255 (Int.ofNat v + d))).toNat

/-- Adjust the focused RGB component by `d`. -/
def bumpComp (p : Picker) (f : PickFocus) (d : Int) : Picker :=
  let (r, g, b) := p.rgb
  match f with
  | .r => p.setRgb (bump r d, g, b)
  | .g => p.setRgb (r, bump g d, b)
  | .b => p.setRgb (r, g, bump b d)
  | _ => p

/-- One step of the picker. `none`: the picker closed; the style is what the slot gets now
(`none`: unchanged). -/
structure Step where
  /-- The picker after the step; `none`: it closed. -/
  picker? : Option Picker
  /-- The focused flag after the step. -/
  flagsCol : Nat
  /-- The style the slot gets now; `none`: unchanged. -/
  style? : Option Style := none

/-- What a button does: OK applies and closes (Enter), Cancel restores the colour the picker
opened with (Esc), Default closes with the edited colour set to the terminal default. -/
def buttonStep (p : Picker) (fc : Nat) : PickButton → Step
  | .ok => { picker? := none, flagsCol := fc, style? := some p.current }
  | .cancel => { picker? := none, flagsCol := fc, style? := some p.orig }
  | .dflt => { picker? := none, flagsCol := fc, style? := some (match p.field with
      | .fg => { p.style with fg := .default }
      | .bg => { p.style with bg := .default }) }

/-- A key; `none` when the picker does not take it (Ctrl chords, function keys). -/
def key (p : Picker) (fc : Nat) (k : Key) (m : Mods) : Option Step :=
  let keep (q : Picker) (fc := fc) : Option Step := some { picker? := some q, flagsCol := fc }
  let live (q : Picker) (fc := fc) : Option Step :=
    some { picker? := some q, flagsCol := fc, style? := some q.current }
  let (gi, gj) := p.gridCell
  let (_, s, l) := p.hsl
  let bad (why : String) : Option Step :=
    keep { p with hexInput := "", hexErr := why, hexDone := false, focus := .hex }
  let p := match k with
    | .char _ | .backspace => p
    | _ => { p with hexErr := "", hexDone := false }
  match k with
  | .esc => some { picker? := none, flagsCol := fc, style? := some p.orig }
  | .enter => some { picker? := none, flagsCol := fc, style? := some p.current }
  | .tab => keep { p with focus := p.focus.next, hexInput := "" }
  | .backspace =>
    keep
      { p with hexInput := String.ofList p.hexInput.toList.dropLast, focus := .hex, hexErr := "",
               hexDone := false }
  | .paste t =>
    match parseHex t.trimAscii.toString with
    | some rgb =>
      live { p.setRgb rgb with hexInput := "", focus := .hex, hexErr := "", hexDone := true }
    | none => bad "invalid hex (paste #RRGGBB)"
  | .char ' ' =>
    if p.focus == .flags then live { p with style := toggleFlag p.style fc } else keep p
  | .char c =>
    if m.ctrl || m.alt then none else
    if c == '#' && p.hexInput.isEmpty then
      keep { p with focus := .hex, hexErr := "", hexDone := false } else
    if !isHexDigit c then bad s!"invalid hex: {c}" else
    if p.hexDone then bad "invalid hex: more than 6 digits" else
    let t := p.hexInput.push c.toUpper
    if t.length < 6 then keep { p with hexInput := t, focus := .hex, hexErr := "" } else
    match parseHex t with
    | some rgb =>
      live { p.setRgb rgb with hexInput := "", focus := .hex, hexErr := "", hexDone := true }
    | none => bad "invalid hex"
  | .left | .right =>
    let dir : Int := if k == .left then -1 else 1
    match p.focus with
    | .hueStrip => live (p.setHue (p.hsl.1 + (if m.shift then 1 else 15) * Float.ofInt dir))
    | .slGrid =>
      if m.shift then live (p.setSL (s + Float.ofInt dir) l)
      else live (p.setSL (gridS (min 15 (Int.toNat (max 0 (Int.ofNat gi + dir))))) l)
    | .r | .g | .b => live (p.bumpComp p.focus (dir * if m.shift then 16 else 1))
    | .flags => keep p (fc := if k == .left then fc - min fc 1 else min 3 (fc + 1))
    | .hex => keep p
  | .up | .down =>
    let down := k == .down
    if p.focus == .slGrid then
      if m.shift then live (p.setSL s (l + if down then -1 else 1))
      else if down && gj + 1 < gridRows then live (p.setSL s (gridL (gj + 1)))
      else if !down && gj > 0 then live (p.setSL s (gridL (gj - 1)))
      else keep { p with focus := if down then p.focus.next else p.focus.prev }
    else keep { p with focus := if down then p.focus.next else p.focus.prev, hexInput := "" }
  | .ctrl _ | .fn _ => none
  | _ => keep p

/-- A press (or a drag, `drag := true`) at cell (`rx`, `ry`) of the box. `none`: outside the
box's targets (a drag only moves on the grid / hue strip). -/
def press (p : Picker) (fc : Nat) (rx ry : Nat) (drag : Bool := false) (shift : Bool := false) :
    Option Step :=
  let live (q : Picker) (fc := fc) : Option Step :=
    some { picker? := some q, flagsCol := fc, style? := some q.current }
  let button (b : PickButton) : Option Step := some (p.buttonStep fc b)
  if ry == 0 then
    if drag then none else
    (titleCells.find? fun (_, x, w, _) => x ≤ rx && rx < x + w).bind fun (b, _, _, _) => button b
  else if ry == hueRow || ry == hueRow + 1 then
    if 1 ≤ rx && rx < 1 + hueCells then
      live { p.setHue (hueOf (rx - 1)) with focus := .hueStrip } else none
  else if gridRow ≤ ry && ry < gridRow + gridRows then
    if 1 ≤ rx && rx < 1 + 2 * gridCols then
      live { p.setSL (gridS ((rx - 1) / 2)) (gridL (ry - gridRow)) with focus := .slGrid }
    else none
  else if drag then none
  else if ry == fieldRow then
    match nudgeAt rx with
    | some (f, d) =>
      live
        ({ p with focus := f, hexInput := "", hexErr := "", hexDone := false }.bumpComp f
          (d * if shift then 16 else 1))
    | none =>
    (fieldCells.find? fun (_, x, w) => x ≤ rx && rx < x + w).map fun (f, _, _) =>
      { picker? := some { p with focus := f, hexInput := "" }, flagsCol := fc }
  else if ry == flagRow then
    (flagCells.find? fun (_, x, w, _) => x ≤ rx && rx < x + w).bind fun (i, _, _, _) =>
      live { p with style := toggleFlag p.style i, focus := .flags } (fc := i)
  else if ry == buttonRow then
    (buttonCells.find? fun (_, x, w, _) => x ≤ rx && rx < x + w).bind fun (b, _, _, _) => button b
  else none

/-- The wheel at cell (`rx`, `ry`) of the box (`up`: wheel up): the hue strip ±15° (Shift
±1°), the grid one lightness row (Shift: one saturation column), an R/G/B field ±1 (Shift ±16);
`none` elsewhere. A value goes up with the wheel (a spinner: wheel up raises R/G/B
and the hue); on the grid the wheel moves the cell the way the list scrolls (up: the row above). -/
def wheel (p : Picker) (fc : Nat) (rx ry : Nat) (up shift : Bool) : Option Step :=
  let live (q : Picker) : Option Step :=
    some { picker? := some q, flagsCol := fc, style? := some q.current }
  let dir : Int := if up then -1 else 1
  let p := { p with hexErr := "", hexDone := false, hexInput := "" }
  if (ry == hueRow || ry == hueRow + 1) && 1 ≤ rx && rx < 1 + hueCells then
    live
      { p.setHue (p.hsl.1 - (if shift then 1 else 15) * Float.ofInt dir) with focus := .hueStrip }
  else if gridRow ≤ ry && ry < gridRow + gridRows && 1 ≤ rx && rx < 1 + 2 * gridCols then
    let (gi, gj) := p.gridCell
    let (_, s, l) := p.hsl
    let step (i : Nat) (n : Nat) : Nat := min (n - 1) (Int.toNat (max 0 (Int.ofNat i + dir)))
    if shift then live { p.setSL (gridS (step gi gridCols)) l with focus := .slGrid }
    else live { p.setSL s (gridL (step gj gridRows)) with focus := .slGrid }
  else if ry == fieldRow then
    (fieldCells.find? fun (f, x, w) => f != .hex && x ≤ rx && rx < x + w).bind fun (f, _, _) =>
      live ({ p with focus := f }.bumpComp f (-dir * if shift then 16 else 1))
  else none

/-- Whether a box cell is a click target (the GUI's pointing hand). -/
def clickable (rx ry : Nat) : Bool :=
  ((ry == hueRow || ry == hueRow + 1) && 1 ≤ rx && rx < 1 + hueCells) ||
  (gridRow ≤ ry && ry < gridRow + gridRows && 1 ≤ rx && rx < 1 + 2 * gridCols) ||
  (ry == fieldRow && fieldCells.any fun (_, x, w) => x ≤ rx && rx < x + w) ||
  (ry == flagRow && flagCells.any fun (_, x, w, _) => x ≤ rx && rx < x + w) ||
  (ry == 0 && titleCells.any fun (_, x, w, _) => x ≤ rx && rx < x + w) ||
  (ry == buttonRow && buttonCells.any fun (_, x, w, _) => x ≤ rx && rx < x + w)

/-- Black or white, whichever reads on `rgb`. -/
def contrast (rgb : Nat × Nat × Nat) : Color :=
  let (r, g, b) := rgb
  if r * 299 + g * 587 + b * 114 > 128000 then .rgb 0 0 0 else .rgb 255 255 255

/-- Draw the box at `(x, y)` in theme `th`, cut to `cw × ch` cells (the content
never runs past the frame; `ch = compactH` drops the buttons row). -/
def draw (p : Picker) (fc : Nat) (dst : Screen) (th : Theme) (x0 y0 : Nat) (cw : Nat := boxW)
    (ch : Nat := boxH) : Screen := Id.run do
  let base := th.popup
  let x := 0
  let y := 0
  let mut scr := Screen.blank boxW boxH
  for r in [0:boxH] do scr := scr.fill (y + r) x boxW { ch := ' ', style := base }
  let fieldName := match p.field with | .fg => "foreground" | .bg => "background"
  let subject := if p.label.isEmpty then s!"{p.slot.key} · {fieldName}" else p.label
  scr := scr.putStr y (x + 1) (ellipsize subject titleW)
    { base with bold := true } titleW
  let btnSt : Style := { th.accent with bg := base.bg, bold := true }
  for (_, bx, bw, label) in titleCells do scr := scr.putStr y (x + bx) label btnSt bw
  -- hue strip, cursor, swatches
  for i in [0:hueCells] do
    scr := scr.set (y + hueRow) (x + 1 + i)
      { ch := ' ', style := { bg := colorOf (hslToRgb (hueOf i, 100, 50)) } }
  let foc (f : PickFocus) (st : Style) : Style := if p.focus == f then
    { st with reverse := !st.reverse } else st
  scr := scr.set (y + hueRow + 1) (x + 1 + p.hueCell)
    { ch := '▲', style := foc .hueStrip { base with bold := true } }
  let old := match p.field with | .fg => p.orig.fg | .bg => p.orig.bg
  scr := scr.fill (y + hueRow) (x + 27) 5 { ch := ' ', style := { bg := p.color } }
  scr := scr.fill (y + hueRow) (x + 33) 5
    { ch := if old ==
        .default then
        '·' else ' ', style := { base with bg := if old == .default then base.bg else old } }
  scr := scr.putStr (y + hueRow + 1) (x + 28) "new" th.dim
  scr := scr.putStr (y + hueRow + 1) (x + 34) "old" th.dim
  -- grid
  let (h, _, _) := p.hsl
  let (gi, gj) := p.gridCell
  for j in [0:gridRows] do
    for i in [0:gridCols] do
      let rgb := hslToRgb (h, gridS i, gridL j)
      let sel := i == gi && j == gj
      let st : Style := { fg := contrast rgb, bg := colorOf rgb, bold := true }
      scr :=
        scr.set (y + gridRow + j) (x + 1 + 2 * i) { ch := if sel then '◆' else ' ', style := st }
      scr := scr.set (y + gridRow + j) (x + 2 + 2 * i) { ch := ' ', style := st }
  if p.focus == .slGrid then
    scr := scr.set (y + gridRow + gj) (x + 2 + 2 * gi)
      { ch := '◂',
        style :=
        { fg := contrast (hslToRgb (h, gridS gi, gridL gj)),
          bg := colorOf (hslToRgb (h, gridS gi, gridL gj)), bold := true } }
  -- fields
  let (r, g, b) := p.rgb
  let hex := if p.hexInput.isEmpty then hexOf (r, g, b) else "#" ++ p.hexInput ++ "_"
  let errSt : Style := { base with fg := th.messageFg .error, bold := true }
  let nudgeSt : Style := { th.dim with bg := base.bg }
  for (f, fx, fw) in fieldCells do
    let st := if f == .hex && !p.hexErr.isEmpty then { errSt with reverse := true } else foc f base
    let pad := Ideil.Core.Text.padRight
    match f with
    | .hex => scr := scr.putStr (y + fieldRow) (x + fx) (pad hex fw) st fw
    | _ =>
      let t := match f with | .r => s!"R {r}" | .g => s!"G {g}" | _ => s!"B {b}"
      scr := scr.set (y + fieldRow) (x + fx) { ch := '◂', style := nudgeSt }
      scr := scr.putStr (y + fieldRow) (x + fx + 1) (pad t (fw - 2)) st (fw - 2)
      scr := scr.set (y + fieldRow) (x + fx + fw - 1) { ch := '▸', style := nudgeSt }
  -- flags
  for (i, fx, fw, label) in flagCells do
    let on := flagOf p.style i
    let st : Style := if on then
      { th.accent with bg := base.bg, bold := true } else { th.dim with bg := base.bg }
    let st := if p.focus == .flags && fc == i then { st with reverse := true } else st
    scr := scr.putStr (y + flagRow) (x + fx) label st fw
  -- the buttons, then the hint (or the hex error) in columns 28..39
  for (_, bx, bw, label) in buttonCells do scr := scr.putStr (y + buttonRow) (x + bx) label btnSt bw
  if p.hexErr.isEmpty then
    scr := scr.putStr (y + buttonRow) (x + 29) "Tab ←→" { th.dim with bg := base.bg } (boxW - 30)
  else
    scr := scr.putStr (y + buttonRow) (x + 28) p.hexErr errSt (boxW - 28)
  -- the error also shows next to the fields, so the compact box (no buttons row) shows it too
  if !p.hexErr.isEmpty then
    scr := scr.putStr (y + fieldRow) (x + invalidCol) "invalid" errSt (boxW - invalidCol)
  -- copy the `cw × ch` corner onto the screen
  let mut dst := dst
  for r in [0:min ch boxH] do
    for c in [0:min cw boxW] do
      dst := dst.set (y0 + r) (x0 + c) (scr.get r c)
  return dst

end Picker

end Ideil.UI
