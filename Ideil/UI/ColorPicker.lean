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
# Color picker

The picker of the theme editor tab (`DocKind.themeEditor`), pure. It edits the foreground or the
background color of one slot. It holds the color as HSL (`Float`s: `h` in degrees `[0, 360)`, `s`
and `l` in percent). Thus an RGB edit gives back exactly the same RGB, and a gray keeps its hue.
`color` is `hslToRgb hsl`.

The box is `boxW × boxH` cells, and `Hover.place` puts it in the slot list. Its rows are these:

* 0: the title (`token.keyword · fg`, cut to 30 cells) and the `[✓][✗]` buttons (OK and Cancel,
  also in the compact box).
* 1: a 24-cell hue strip (15° for each cell) and the new and old swatches.
* 2: the `▲` hue cursor.
* 3-10: a 16 × 8 saturation and lightness grid (2 cells for each step). `◆` is the selected cell.
  From left to right, `s = i·100/15`. From top (white) to bottom (black), `l` = 100 85 70 50 35 20
  10 0 %. The 50 % row gives the pure, fully saturated hue at its right end.
* 11: the fields `◂R 86 ▸ ◂G 156▸ ◂B 214▸ #569CD6`. The focused field is reversed. The `◂ ▸`
  glyphs change the value by ∓1 or ±1 (Shift ±16).
* 12: the flags `[B]old [I]talic [U]nderline [R]everse`.
* 13: the buttons `[OK]  [Cancel]  [Default]` and a hint.

The keys (`Picker.key`) are these:

* Tab: the next field.
* Left and Right: adjust the focused field by these steps:
  * hue: one cell, Shift 1°;
  * grid: one column, Shift 1 %;
  * R/G/B: ±1, Shift ±16;
  * flags: move.
* Up and Down: move in the grid (off its top or bottom to the next field), or change fields.
* Hex digits: type a color, applied at 6 digits. A pasted `#RRGGBB` applies. The picker refuses
  each other character, and a seventh digit, with `invalid hex` on the hint row and the field in
  the error color.
* Backspace.
* Space: toggles the focused flag.
* Enter: applies and closes.
* Esc: restores the color that the picker opened with.

The mouse uses `Picker.press` and `Picker.wheel`. `Picker.press` takes the relative cell in the
box (the nudges, the buttons, the title glyphs). `Picker.wheel` changes the hue by ±15° (Shift 1°),
the grid by one lightness row (Shift: one saturation column), and R/G/B by ±1 (Shift ±16). Wheel
up acts as Right on the hue strip and on an R/G/B field. On the grid it acts as Up (with Shift, as
Left).

## References

* `docs/design/theme-designer.md`: the theme editor and its picker.
* `docs/design/theme-designer.md`: the picker by mouse.
-/

namespace Ideil.UI

open Ideil.Term

/-- The color of the style of the slot that the picker edits. -/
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
  /-- The saturation and lightness grid. -/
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
/-- The part after `f` (Tab), with wraparound. -/
def next (f : PickFocus) : PickFocus := order.getD ((f.idx + 1) % order.size) .hueStrip
/-- The part before `f` (Shift-Tab), with wraparound. -/
def prev (f : PickFocus) : PickFocus := order.getD ((f.idx + order.size - 1) % order.size) .hueStrip
end PickFocus

namespace ColorPicker

/-! ### Arithmetic -/

private def fmod (a b : Float) : Float := a - b * (a / b).floor
private def fabs (a : Float) : Float := if a < 0 then -a else a
private def roundNat (x : Float) : Nat := if x ≤ 0 then 0 else (x + 0.5).floor.toUInt64.toNat
private def clamp255 (x : Float) : Nat := min 255 (roundNat x)

/-- RGB (0-255) to HSL (degrees, percent, percent). Grays have hue 0. -/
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

/-- HSL rounded to full degrees and percent (for tests and the display). -/
def hslNat (hsl : Float × Float × Float) : Nat × Nat × Nat :=
  let (h, s, l) := hsl
  (roundNat h % 360, roundNat s, roundNat l)

/-- `#RRGGBB`. -/
def hexOf (rgb : Nat × Nat × Nat) : String :=
  let (r, g, b) := rgb
  Ideil.Core.Hex.rgbHexUpper r g b

/-- True if `c` is a hex digit (either case). -/
def isHexDigit (c : Char) : Bool := Ideil.Core.Hex.isHexDigit c

/-- `RRGGBB` or `#RRGGBB` (either case). -/
def parseHex (t : String) : Option (Nat × Nat × Nat) :=
  let cs := (if t.startsWith "#" then (t.drop 1).toString else t).toList
  if cs.length != 6 then none else
  match cs.mapM Ideil.Core.Hex.hexVal? with
  | some [a, b, c, d, e, f] => some (a * 16 + b, c * 16 + d, e * 16 + f)
  | _ => none

/-- The RGB of a `Color` (`default` gives `dflt`). -/
def rgbOfColor (c : Color) (dflt : Nat × Nat × Nat) : Nat × Nat × Nat :=
  match c with
  | .default => dflt
  | .std n => Ansi.ansi16.getD (n % 8) dflt
  | .bright n => Ansi.ansi16.getD (8 + n % 8) dflt
  | .idx n => Ansi.idxRgb n
  | .rgb r g b => (r.toNat, g.toNat, b.toNat)

/-- The truecolor `Color` of `rgb`. -/
def colorOf (rgb : Nat × Nat × Nat) : Color :=
  let (r, g, b) := rgb
  .rgb r.toUInt8 g.toUInt8 b.toUInt8

/-! ### Geometry -/

/-- The width of the box (cells). -/
def boxW : Nat := 40
/-- The height of the box (rows), with the hint row. -/
def boxH : Nat := 14
/-- The width of the hue strip (cells, 15° each). -/
def hueCells : Nat := 24
/-- The saturation steps of the grid (columns of 2 cells). -/
def gridCols : Nat := 16
/-- The lightness rows of the grid. -/
def gridRows : Nat := 8
/-- The row of the hue strip. -/
def hueRow : Nat := 1
/-- The row of the first row of the grid. -/
def gridRow : Nat := 3
/-- The row of the R, G, B and hex fields. -/
def fieldRow : Nat := 11
/-- The row of the font flags. -/
def flagRow : Nat := 12

/-- The saturation (percent) of grid column `i`. -/
def gridS (i : Nat) : Float := i.toFloat * 100 / 15
/-- The lightness of the rows, with a 50 % row (pure hues at full saturation). -/
def gridLs : Array Float := #[100, 85, 70, 50, 35, 20, 10, 0]
/-- The lightness (percent) of grid row `j`. -/
def gridL (j : Nat) : Float := gridLs.getD j 0
/-- The row of the buttons. -/
def buttonRow : Nat := flagRow + 1
/-- The height of the compact box, when 14 rows do not fit. The box keeps the flags row (13 rows).
Only the buttons row goes, because Enter, Esc and the `✓ ✗` of the title do the same. -/
def compactH : Nat := flagRow + 1
/-- The hue (degrees) of hue strip cell `i`. -/
def hueOf (i : Nat) : Float := i.toFloat * 15

/-- The fields row: (focus, x, width). -/
def fieldCells : Array (PickFocus × Nat × Nat) :=
    #[(.r, 1, 7), (.g, 9, 7), (.b, 17, 7), (.hex, 25, 8)]

/-- The column of the `invalid` hint on the fields row. -/
def invalidCol : Nat := 33

/-- The buttons of the picker. -/
inductive PickButton
  /-- Applies and closes. -/
  | ok
  /-- Restores the color that the picker opened with, and closes. -/
  | cancel
  /-- Closes with the edited color set to the default color (`Color.default`). -/
  | dflt
deriving BEq, Repr, Inhabited

/-- The buttons row: (button, x, width, label). -/
def buttonCells : Array (PickButton × Nat × Nat × String) :=
  #[(.ok, 1, 4, "[OK]"), (.cancel, 7, 8, "[Cancel]"), (.dflt, 17, 9, "[Default]")]

/-- The glyph buttons `[✓][✗]` (OK, Cancel) of the title row: (button, x, width, label). -/
def titleCells : Array (PickButton × Nat × Nat × String) :=
  #[(.ok, 34, 3, "[✓]"), (.cancel, 37, 3, "[✗]")]

/-- The width of the title. The picker ellipsizes the title to leave space for `titleCells`. -/
def titleW : Nat := 30

/-- The R/G/B field and nudge direction at column `rx` of the fields row: `◂` (−1), `▸` (+1). -/
def nudgeAt (rx : Nat) : Option (PickFocus × Int) :=
  (fieldCells.find? fun (f, x, w) => f != .hex && (rx == x || rx == x + w - 1)).map fun (f, x, _) =>
    (f, if rx == x then -1 else 1)

/-- The flags row: (flag index, x, width, label). -/
def flagCells : Array (Nat × Nat × Nat × String) :=
  #[(0, 1, 6, "[B]old"), (1, 8, 8, "[I]talic"), (2, 17, 11, "[U]nderline"), (3, 29, 9, "[R]everse")]

/-- True if flag `i` of `st` is set (0 bold, 1 italic, 2 underline, 3 reverse). -/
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
/-- An open color picker. It holds these values:

* the slot, and which of its colors;
* the color as HSL;
* the hex typed until now;
* the focused part;
* the style that it opened with (Esc restores it);
* the style as edited (flags). -/
structure Picker where
  /-- The slot that the picker edits. -/
  slot : ThemeSlot
  /-- Which of its colors. -/
  field : PickField := .fg
  /-- The color as HSL: hue in degrees, saturation and lightness in percent. -/
  hsl : Float × Float × Float := (0, 0, 0)
  /-- The hex digits typed until now. -/
  hexInput : String := ""
  /-- The focused part. -/
  focus : PickFocus := .slGrid
  /-- The style that the picker opened with (Esc and Cancel restore it). -/
  orig : Style := {}
  /-- The style as edited (the color and the flags). -/
  style : Style := {}
  /-- The picker refused the last hex input (shown on the hint row). -/
  hexErr : String := ""
  /-- True if six digits were applied at the last step. Then the picker refuses a seventh. -/
  hexDone : Bool := false
  /-- The subject of the title when it is not the slot (a seed: `Keyword seed`). -/
  label : String := ""
deriving Inhabited

/-- A state of the theme in design, for undo and redo: the spec and its recipe. -/
structure ThemeSnap where
  /-- The spec. -/
  spec : ThemeSpec
  /-- The recipe, when the designer has one. -/
  recipe? : Option ThemeRecipe
deriving Inhabited

/-- The own state of the theme designer (`EditorDoc.themeEd`). It holds these values:

* the page, the selection and its card;
* the arrangement and the cache of the preview;
* the recipe in edit, with its undo history;
* the message of the hint row;
* the open color picker.

The selected slot is also the cursor line of the buffer. -/
structure ThemeEditorState where
  /-- The open picker, if there is one. -/
  picker : Option Picker := none
  /-- The focused flag of the flags row (an index of `ColorPicker.flagCells`). -/
  flagsCol : Nat := 0
  /-- True if a grid drag (the mouse drag of the GUI) is in progress. -/
  dragging : Bool := false
  /-- The first list row that the wheel set (`ThemeEditor.listTop` obeys it). A key that moves the
  selection clears it, and so does the open of the picker. A press on a drawn row keeps it
  (`State.holdListView`). -/
  wheelTop? : Option Nat := none
  /-- With pixel chrome, the points of the first list row of the wheel that are scrolled out above
  the list. The value is less than the height of a row. It is read only while `wheelTop?` holds a
  row. -/
  wheelSub : Nat := 0
  /-- The theme when the picker opened. If the picker closes with the styles unchanged (Cancel, Esc,
  OK on the same color), the theme gets its name back (no `(edited)`). -/
  specAtOpen? : Option ThemeSpec := none
  /-- The page shown (`ThemeSlot.Tab`). -/
  page : ThemeSlot.Tab := .palette
  /-- The filter of the header (`/`). Each page lists only the rows that contain it, with case
  ignored, in the slot name, the group or the VS Code key. For a seed, the filter looks in the
  name or the group. For a failure, it looks in the ink, the surface or the place. When the filter
  is empty, each row shows. -/
  filter : String := ""
  /-- True if the filter takes the typed text (`/` or a press on it). Enter, an arrow or Esc ends
  it. -/
  filtering : Bool := false
  /-- What is selected. -/
  sel : ThemePreview.Selection := .seed .background
  /-- True if the card of the selection is open in the list column. -/
  cardOpen : Bool := false
  /-- True if the list column is hidden (wide), or if the preview is shown instead of the list
  (narrow). The key `v` changes it. -/
  swapped : Bool := false
  /-- The step mode of `t`: the index of the current region in the `steps` of the visible map. -/
  step? : Option Nat := none
  /-- The element that the probe line describes (under the pointer, reached by a step, or clicked),
  in scene cells. -/
  probe? : Option (Nat × Nat) := none
  /-- True if the probe line describes the background of the element (`b`), false if it describes
  the foreground. -/
  probeBg : Bool := false
  /-- The scene shown (`s`, `S`). -/
  scene : Scene.Id := .workbench
  /-- The recipe in edit, for the theme in use (`recipeFor`). It is the recipe of the theme file,
  the own recipe of a preset, or the theme fitted to seeds, which a job prepares (`recipeWant?`). -/
  recipe? : Option ThemeRecipe := none
  /-- The derive environment of `recipe?` in its mode, for the edits that derive again only the
  slots that they reach. -/
  env? : Option ThemeRecipe.Env := none
  /-- The digest (`ThemePreview.specHash`) of the theme that `recipe?` derives. A theme set from
  outside the designer (for example a preset picked in the meantime) makes the recipe stale. -/
  recipeFor : UInt64 := 0
  /-- The theme when the designer opened (Cancel restores it). -/
  atOpen? : Option ThemeSnap := none
  /-- The undo history, newest last. -/
  undo : Array ThemeSnap := #[]
  /-- The redo history, newest last. -/
  redo : Array ThemeSnap := #[]
  /-- The slots (by `ThemeSlot.index`) whose style the last edit changed (the `●` of the pills). -/
  lastChanged : Array Nat := #[]
  /-- The message of the hint row (the designer shows no toast). When it is empty, the row shows the
  keys of the page. -/
  hint : String := ""
  /-- The cache of the preview (`ThemePreview.kick` fills it). -/
  preview : Option ThemePreview.Cache := none
  /-- The visible scene, built one time for each scene and size. -/
  port : Option ThemePreview.Port := none
  /-- The scenes shown before at the visible size, most recent first. Each has its port and its
  cache (frame, map, owners, reach). Thus when IDEiL shows one again (`s`, a move on the Check
  page), it does not build or probe it again while its keys hold. -/
  parked : Array (ThemePreview.Port × ThemePreview.Cache) := #[]
  /-- The reach job that IDEiL sent and that has no answer yet (`AppJob.themeReach`): what it was
  made for. -/
  reachWant? : Option ThemePreview.ReachKey := none
  /-- The map job that IDEiL sent and that has no answer yet (`AppJob.themeMap`): the digest of what
  it decodes (`ThemePreview.mapDigest`). -/
  mapWant? : Option UInt64 := none
  /-- A press on the preview while its map was in decode (scene cell, background side). It is the
  selection that the press asks for, which IDEiL makes when the map arrives. -/
  pickWant? : Option (Nat × Nat × Bool) := none
  /-- The owner job that IDEiL sent and that has no answer yet: its owner key, scene and shape. -/
  ownerWant? : Option (UInt64 × Scene.Id × UInt64) := none
  /-- The pair job that IDEiL sent and that has no answer yet: its keys. -/
  pairsWant? : Option (UInt64 × UInt64) := none
  /-- The recipe job that IDEiL sent and that has no answer yet (`AppJob.themeRecipe`): the digest
  of the theme that it prepares the recipe for. -/
  recipeWant? : Option UInt64 := none
  /-- The edits made before the recipe arrived, oldest first. IDEiL applies them in order when the
  recipe arrives. -/
  pending : Array ThemeRecipe.Edit := #[]
  /-- True if a Save was asked for before the recipe arrived. IDEiL does the Save, with the recipe,
  when the recipe arrives. -/
  saveWanted : Bool := false
  /-- The edit that the recipe job prepares, and the digest that it was asked with. The edit is
  one of these (`AppJob.themeWork`): a mode switch, the other mode generated, the macOS
  appearance followed, a contrast level. Edits made in the meantime wait in `pending`. -/
  work? : Option (UInt64 × ThemeRecipe.Edit) := none
  /-- The failing pairs that the counts and the header show (`ThemeEditor.failuresNow?`). They have
the digest of what they were judged from (`ThemeEditor.failuresKey`). IDEiL calculates them one
time for each step, and each frame reads them. -/
  failsMemo : Option (UInt64 × Array ThemeCheck.Failure) := none
  /-- The report of the Check page (`ThemeCheck.Report`), built while the page is shown. -/
  check? : Option ThemeCheck.Report := none
  /-- The selected failure of the Check list (its index). -/
  checkSel : Nat := 0
  /-- `q`: the color depth that the preview and the Check page show (`none`: 24 bits). -/
  depthCaps? : Option Ansi.Caps := none
  /-- The answer of the depth job: its key and the pairs of each scene at that depth. -/
  depth? : Option (UInt64 × Array ThemeCheck.DepthPair) := none
  /-- The depth job that IDEiL sent and that has no answer yet: its key. -/
  depthWant? : Option UInt64 := none
  /-- The visible scene at the depth shown, with what it was drawn for. -/
  depthFrame? : Option (UInt64 × Screen) := none
  /-- The terminal rendition of the visible scene for the depth view, built one time for each scene
and size. -/
  depthPort? : Option ThemeCheck.DepthPort := none
  /-- True if `F` asked for the recipe to be fitted to the theme again (not read from the theme
  file). -/
  fitAsked : Bool := false
  /-- The level of the Contrast control when the user pressed `F`. The fitted recipe keeps it. -/
  fitContrast? : Option ThemeRules.Contrast := none
  /-- True if the Pair view (`P`) is on. It shows the scene in both modes side by side. -/
  pairView : Bool := false
  /-- The theme of the other mode for the Pair view. It holds the recipe that it was derived from
  (as `ThemePreview.otherInputs` reduces it), the spec and its derive environment. -/
  otherFor? : Option (ThemeRecipe × ThemeSpec × ThemeRecipe.Env) := none
  /-- The second preview of the Pair view (`ThemePreview.kick` fills it). -/
  other? : Option ThemePreview.OtherView := none
  /-- An imported VS Code color theme. The preview (and the window) shows it until the user accepts
  it (`Enter`) or cancels it (`Esc`). In the meantime, IDEiL keeps the recipe of the theme that it
  replaced. -/
  importing? : Option ThemeImportView := none
deriving Inhabited

namespace Picker

open ColorPicker

/-- The picked color as RGB. -/
def rgb (p : Picker) : Nat × Nat × Nat := hslToRgb p.hsl
/-- The picked color. -/
def color (p : Picker) : Color := colorOf p.rgb

/-- The style of the slot with the picked color. -/
def current (p : Picker) : Style :=
  match p.field with
  | .fg => { p.style with fg := p.color }
  | .bg => { p.style with bg := p.color }

/-- A picker for the `field` of `slot` in style `st`. A default color starts from `dflt`. -/
def ofColor (slot : ThemeSlot) (field : PickField) (st : Style) (dflt : Nat × Nat × Nat) : Picker :=
  let c := match field with | .fg => st.fg | .bg => st.bg
  { slot, field, hsl := rgbToHsl (rgbOfColor c dflt), orig := st, style := st }

/-- Sets the color from RGB (a gray keeps the hue). -/
def setRgb (p : Picker) (rgb : Nat × Nat × Nat) : Picker :=
  let (h, s, l) := rgbToHsl rgb
  { p with hsl := (if s ≤ 0 then p.hsl.1 else h, s, l) }

/-- Sets the hue (degrees, wrapped into `[0, 360)`). -/
def setHue (p : Picker) (h : Float) : Picker :=
  let (_, s, l) := p.hsl
  { p with hsl := (fmodPos h, s, l) }
where fmodPos (h : Float) : Float := if h < 0 then h + 360 else if h ≥ 360 then h - 360 else h

/-- Sets saturation and lightness (percent, clamped to 0 … 100). -/
def setSL (p : Picker) (s l : Float) : Picker :=
  let (h, _, _) := p.hsl
  { p with hsl := (h, max 0 (min 100 s), max 0 (min 100 l)) }

/-- The grid cell nearest to the color. -/
def gridCell (p : Picker) : Nat × Nat :=
  let (_, s, l) := p.hsl
  let i := min 15 ((s * 15 / 100 + 0.5).floor.toUInt64.toNat)
  let dist (j : Nat) : Float := let d := gridL j - l; if d < 0 then -d else d
  let j := (List.range gridRows).foldl (fun b j => if dist j < dist b then j else b) 0
  (i, j)

/-- The hue strip cell nearest to the hue of the color. -/
def hueCell (p : Picker) : Nat := ((p.hsl.1 / 15 + 0.5).floor.toUInt64.toNat) % hueCells

private def bump (v : Nat) (d : Int) : Nat := (max 0 (min 255 (Int.ofNat v + d))).toNat

/-- Adjusts the focused RGB component by `d`. -/
def bumpComp (p : Picker) (f : PickFocus) (d : Int) : Picker :=
  let (r, g, b) := p.rgb
  match f with
  | .r => p.setRgb (bump r d, g, b)
  | .g => p.setRgb (r, bump g d, b)
  | .b => p.setRgb (r, g, bump b d)
  | _ => p

/-- One step of the picker. `none` means that the picker closed. The style is what the slot gets
now (`none`: unchanged). -/
structure Step where
  /-- The picker after the step (`none`: it closed). -/
  picker? : Option Picker
  /-- The focused flag after the step. -/
  flagsCol : Nat
  /-- The style that the slot gets now (`none`: unchanged). -/
  style? : Option Style := none

/-- What a button does:

* OK applies and closes (Enter);
* Cancel restores the color that the picker opened with (Esc);
* Default closes with the edited color set to the terminal default. -/
def buttonStep (p : Picker) (fc : Nat) : PickButton → Step
  | .ok => { picker? := none, flagsCol := fc, style? := some p.current }
  | .cancel => { picker? := none, flagsCol := fc, style? := some p.orig }
  | .dflt => { picker? := none, flagsCol := fc, style? := some (match p.field with
      | .fg => { p.style with fg := .default }
      | .bg => { p.style with bg := .default }) }

/-- A key. It gives `none` when the picker does not take the key (Ctrl chords, function keys). -/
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

/-- A press (or a drag, `drag := true`) at cell (`rx`, `ry`) of the box. It gives `none` outside
the targets of the box. A drag moves only on the grid and the hue strip. -/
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

/-- The wheel at cell (`rx`, `ry`) of the box (`up`: wheel up). It changes one of these, and gives
`none` elsewhere:

* the hue strip by ±15° (Shift ±1°);
* the grid by one lightness row (Shift: one saturation column);
* an R/G/B field by ±1 (Shift ±16).

A value goes up with the wheel, as in a spinner: wheel up raises R/G/B and the hue. On the grid,
the wheel moves the cell in the direction that the list scrolls (up: the row above). -/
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

/-- True if the box cell at `rx`, `ry` is a click target (the pointing hand of the GUI). -/
def clickable (rx ry : Nat) : Bool :=
  ((ry == hueRow || ry == hueRow + 1) && 1 ≤ rx && rx < 1 + hueCells) ||
  (gridRow ≤ ry && ry < gridRow + gridRows && 1 ≤ rx && rx < 1 + 2 * gridCols) ||
  (ry == fieldRow && fieldCells.any fun (_, x, w) => x ≤ rx && rx < x + w) ||
  (ry == flagRow && flagCells.any fun (_, x, w, _) => x ≤ rx && rx < x + w) ||
  (ry == 0 && titleCells.any fun (_, x, w, _) => x ≤ rx && rx < x + w) ||
  (ry == buttonRow && buttonCells.any fun (_, x, w, _) => x ≤ rx && rx < x + w)

/-- Black or white, the one that is easier to read on `rgb`. -/
def contrast (rgb : Nat × Nat × Nat) : Color :=
  let (r, g, b) := rgb
  if r * 299 + g * 587 + b * 114 > 128000 then .rgb 0 0 0 else .rgb 255 255 255

/-- Draws the box at `(x, y)` in theme `th`, cut to `cw × ch` cells. The content never goes past
the frame. `ch = compactH` removes the buttons row. -/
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
