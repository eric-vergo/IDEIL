import Ideil.UI.ThemeSpec
import Ideil.Term.Input

/-!
# Colour picker (WP3-U10b), pure

The picker of the theme editor tab (`DocKind.themeEditor`): one slot's foreground or background
colour, held as HSL (`Float`s: `h` in degrees `[0, 360)`, `s` and `l` in percent), so an RGB
edit round-trips exactly and a grey keeps its hue. `color` is `hslToRgb hsl`.

The box (`boxW × boxH` cells, placed by `Hover.place` in the slot list) has, by row:

* 0 the title (`token.keyword · fg`),
* 1 a 24-cell hue strip (15° a cell) and the new / old swatches, 2 the `▲` hue cursor,
* 3-10 a 16 × 8 saturation / lightness grid (2 cells a step; `◆` the selected cell): `s = i·100/15`
  left to right, `l` = 100 85 70 50 35 20 10 0 % top (white) to bottom (black); F-4 (QA6-409): the
  50 % row gives the pure, fully saturated hue at its right end,
* 11 the fields `R 86  G 156  B 214  #569CD6` (the focused one reversed),
* 12 the flags `[B]old [I]talic [U]nderline [R]everse`, 13 a hint.

Keys (`Picker.key`): Tab next field; Left/Right adjust the focused field (hue: one cell, Shift
1°; grid: one column, Shift 1 %; R/G/B: ±1, Shift ±16; flags: move); Up/Down move in the grid
(off its top / bottom to the next field) or switch fields; hex digits type a colour (applied at
6 digits; F-4 (QA6-411): any other character, or a seventh digit, is refused with `invalid hex` on
the hint row and the field in the error colour; a pasted `#RRGGBB` applies); Backspace; Space toggles the focused flag; Enter applies and closes; Esc restores
the colour the picker opened with. Mouse: `Picker.press` (relative cell in the box).

See docs/decisions/WP3-U10b-theme-editor.md.
-/

namespace Ideil.UI

open Ideil.Term

/-- Which colour of the slot's style the picker edits. -/
inductive PickField | fg | bg
deriving BEq, Repr, Inhabited

/-- The focused part of the picker. -/
inductive PickFocus | hueStrip | slGrid | r | g | b | hex | flags
deriving BEq, Repr, Inhabited

namespace PickFocus
def order : Array PickFocus := #[.hueStrip, .slGrid, .r, .g, .b, .hex, .flags]
def idx (f : PickFocus) : Nat := (order.findIdx? (· == f)).getD 0
def next (f : PickFocus) : PickFocus := order.getD ((f.idx + 1) % order.size) .hueStrip
def prev (f : PickFocus) : PickFocus := order.getD ((f.idx + order.size - 1) % order.size) .hueStrip
end PickFocus

namespace ColorPicker

/-! ## Arithmetic -/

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

private def hexDigit (n : Nat) : Char := "0123456789ABCDEF".toList.getD n '0'

/-- `#RRGGBB`. -/
def hexOf (rgb : Nat × Nat × Nat) : String :=
  let (r, g, b) := rgb
  let two (v : Nat) := String.ofList [hexDigit (v / 16 % 16), hexDigit (v % 16)]
  "#" ++ two r ++ two g ++ two b

private def hexVal (c : Char) : Option Nat :=
  if '0' ≤ c && c ≤ '9' then some (c.toNat - '0'.toNat)
  else if 'a' ≤ c && c ≤ 'f' then some (c.toNat - 'a'.toNat + 10)
  else if 'A' ≤ c && c ≤ 'F' then some (c.toNat - 'A'.toNat + 10)
  else none

def isHexDigit (c : Char) : Bool := (hexVal c).isSome

/-- `RRGGBB` or `#RRGGBB` (either case). -/
def parseHex (t : String) : Option (Nat × Nat × Nat) :=
  let cs := (if t.startsWith "#" then (t.drop 1).toString else t).toList
  if cs.length != 6 then none else
  match cs.mapM hexVal with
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

def colorOf (rgb : Nat × Nat × Nat) : Color :=
  let (r, g, b) := rgb
  .rgb r.toUInt8 g.toUInt8 b.toUInt8

/-! ## Geometry -/

def boxW : Nat := 40
def boxH : Nat := 14
def hueCells : Nat := 24
def gridCols : Nat := 16
def gridRows : Nat := 8
/-- Row of the hue strip, of the grid's first row, of the fields, of the flags. -/
def hueRow : Nat := 1
def gridRow : Nat := 3
def fieldRow : Nat := 11
def flagRow : Nat := 12

def gridS (i : Nat) : Float := i.toFloat * 100 / 15
/-- F-4 (QA6-409): the rows' lightness, with a 50 % row (pure hues at full saturation). -/
def gridLs : Array Float := #[100, 85, 70, 50, 35, 20, 10, 0]
def gridL (j : Nat) : Float := gridLs.getD j 0
/-- F-4 (QA6-402): the box without the flags and hint rows, when 14 rows do not fit. -/
def compactH : Nat := fieldRow + 1
def hueOf (i : Nat) : Float := i.toFloat * 15

/-- The fields row: (focus, x, width). -/
def fieldCells : Array (PickFocus × Nat × Nat) := #[(.r, 1, 5), (.g, 8, 5), (.b, 15, 5), (.hex, 22, 8)]

/-- The flags row: (flag index, x, width, label). -/
def flagCells : Array (Nat × Nat × Nat × String) :=
  #[(0, 1, 6, "[B]old"), (1, 8, 8, "[I]talic"), (2, 17, 11, "[U]nderline"), (3, 29, 9, "[R]everse")]

def flagOf (st : Style) : Nat → Bool
  | 0 => st.bold | 1 => st.italic | 2 => st.underline | _ => st.reverse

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
  slot : ThemeSlot
  field : PickField := .fg
  hsl : Float × Float × Float := (0, 0, 0)
  hexInput : String := ""
  focus : PickFocus := .slGrid
  orig : Style := {}
  style : Style := {}
  /-- F-4 (QA6-411): the last hex input was refused (shown on the hint row). -/
  hexErr : String := ""
  /-- F-4 (QA6-411): six digits were just applied; a seventh is refused. -/
  hexDone : Bool := false
deriving Inhabited

/-- The theme editor tab's own state (`EditorDoc.themeEd`): the open picker, the focused flag
of its flags row, a grid drag in progress (the GUI's mouse drag). The selected slot is the
buffer's cursor line. -/
structure ThemeEditorState where
  picker : Option Picker := none
  flagsCol : Nat := 0
  dragging : Bool := false
deriving Inhabited

namespace Picker

open ColorPicker

def rgb (p : Picker) : Nat × Nat × Nat := hslToRgb p.hsl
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

def setHue (p : Picker) (h : Float) : Picker :=
  let (_, s, l) := p.hsl
  { p with hsl := (fmodPos h, s, l) }
where fmodPos (h : Float) : Float := if h < 0 then h + 360 else if h ≥ 360 then h - 360 else h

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
  picker? : Option Picker
  flagsCol : Nat
  style? : Option Style := none

/-- A key; `none` when the picker does not take it (Ctrl chords, function keys). -/
def key (p : Picker) (fc : Nat) (k : Key) (m : Mods) : Option Step :=
  let keep (q : Picker) (fc := fc) : Option Step := some { picker? := some q, flagsCol := fc }
  let live (q : Picker) (fc := fc) : Option Step := some { picker? := some q, flagsCol := fc, style? := some q.current }
  let (gi, gj) := p.gridCell
  let (_, s, l) := p.hsl
  let bad (why : String) : Option Step := keep { p with hexInput := "", hexErr := why, hexDone := false, focus := .hex }
  let p := match k with
    | .char _ | .backspace => p
    | _ => { p with hexErr := "", hexDone := false }
  match k with
  | .esc => some { picker? := none, flagsCol := fc, style? := some p.orig }
  | .enter => some { picker? := none, flagsCol := fc, style? := some p.current }
  | .tab => keep { p with focus := p.focus.next, hexInput := "" }
  | .backspace => keep { p with hexInput := String.ofList p.hexInput.toList.dropLast, focus := .hex, hexErr := "", hexDone := false }
  | .paste t =>
    match parseHex t.trimAscii.toString with
    | some rgb => live { p.setRgb rgb with hexInput := "", focus := .hex, hexErr := "", hexDone := true }
    | none => bad "invalid hex (paste #RRGGBB)"
  | .char ' ' =>
    if p.focus == .flags then live { p with style := toggleFlag p.style fc } else keep p
  | .char c =>
    if m.ctrl || m.alt then none else
    if c == '#' && p.hexInput.isEmpty then keep { p with focus := .hex, hexErr := "", hexDone := false } else
    if !isHexDigit c then bad s!"invalid hex: {c}" else
    if p.hexDone then bad "invalid hex: more than 6 digits" else
    let t := p.hexInput.push c.toUpper
    if t.length < 6 then keep { p with hexInput := t, focus := .hex, hexErr := "" } else
    match parseHex t with
    | some rgb => live { p.setRgb rgb with hexInput := "", focus := .hex, hexErr := "", hexDone := true }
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
def press (p : Picker) (fc : Nat) (rx ry : Nat) (drag : Bool := false) : Option Step :=
  let live (q : Picker) (fc := fc) : Option Step := some { picker? := some q, flagsCol := fc, style? := some q.current }
  if ry == hueRow || ry == hueRow + 1 then
    if 1 ≤ rx && rx < 1 + hueCells then live { p.setHue (hueOf (rx - 1)) with focus := .hueStrip } else none
  else if gridRow ≤ ry && ry < gridRow + gridRows then
    if 1 ≤ rx && rx < 1 + 2 * gridCols then
      live { p.setSL (gridS ((rx - 1) / 2)) (gridL (ry - gridRow)) with focus := .slGrid }
    else none
  else if drag then none
  else if ry == fieldRow then
    (fieldCells.find? fun (_, x, w) => x ≤ rx && rx < x + w).map fun (f, _, _) =>
      { picker? := some { p with focus := f, hexInput := "" }, flagsCol := fc }
  else if ry == flagRow then
    (flagCells.find? fun (_, x, w, _) => x ≤ rx && rx < x + w).bind fun (i, _, _, _) =>
      live { p with style := toggleFlag p.style i, focus := .flags } (fc := i)
  else none

/-- Whether a box cell is a click target (the GUI's pointing hand). -/
def clickable (rx ry : Nat) : Bool :=
  ((ry == hueRow || ry == hueRow + 1) && 1 ≤ rx && rx < 1 + hueCells) ||
  (gridRow ≤ ry && ry < gridRow + gridRows && 1 ≤ rx && rx < 1 + 2 * gridCols) ||
  (ry == fieldRow && fieldCells.any fun (_, x, w) => x ≤ rx && rx < x + w) ||
  (ry == flagRow && flagCells.any fun (_, x, w, _) => x ≤ rx && rx < x + w)

/-- Black or white, whichever reads on `rgb`. -/
def contrast (rgb : Nat × Nat × Nat) : Color :=
  let (r, g, b) := rgb
  if r * 299 + g * 587 + b * 114 > 128000 then .rgb 0 0 0 else .rgb 255 255 255

/-- Draw the box at `(x, y)` in theme `th`, cut to `cw × ch` cells (F-4, QA6-402: the content
never runs past the frame; `ch = compactH` drops the flags and hint rows). -/
def draw (p : Picker) (fc : Nat) (dst : Screen) (th : Theme) (x0 y0 : Nat) (cw : Nat := boxW)
    (ch : Nat := boxH) : Screen := Id.run do
  let base := th.popup
  let x := 0
  let y := 0
  let mut scr := Screen.blank boxW boxH
  for r in [0:boxH] do scr := scr.fill (y + r) x boxW { ch := ' ', style := base }
  let fieldName := match p.field with | .fg => "foreground" | .bg => "background"
  scr := scr.putStr y (x + 1) s!"{p.slot.key} · {fieldName}" { base with bold := true } (boxW - 2)
  -- hue strip, cursor, swatches
  for i in [0:hueCells] do
    scr := scr.set (y + hueRow) (x + 1 + i) { ch := ' ', style := { bg := colorOf (hslToRgb (hueOf i, 100, 50)) } }
  let foc (f : PickFocus) (st : Style) : Style := if p.focus == f then { st with reverse := !st.reverse } else st
  scr := scr.set (y + hueRow + 1) (x + 1 + p.hueCell) { ch := '▲', style := foc .hueStrip { base with bold := true } }
  let old := match p.field with | .fg => p.orig.fg | .bg => p.orig.bg
  scr := scr.fill (y + hueRow) (x + 27) 5 { ch := ' ', style := { bg := p.color } }
  scr := scr.fill (y + hueRow) (x + 33) 5
    { ch := if old == .default then '·' else ' ', style := { base with bg := if old == .default then base.bg else old } }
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
      scr := scr.set (y + gridRow + j) (x + 1 + 2 * i) { ch := if sel then '◆' else ' ', style := st }
      scr := scr.set (y + gridRow + j) (x + 2 + 2 * i) { ch := ' ', style := st }
  if p.focus == .slGrid then
    scr := scr.set (y + gridRow + gj) (x + 2 + 2 * gi) { ch := '◂', style := { fg := contrast (hslToRgb (h, gridS gi, gridL gj)), bg := colorOf (hslToRgb (h, gridS gi, gridL gj)), bold := true } }
  -- fields
  let (r, g, b) := p.rgb
  let hex := if p.hexInput.isEmpty then hexOf (r, g, b) else "#" ++ p.hexInput ++ "_"
  let errSt : Style := { base with fg := th.messageFg .error, bold := true }
  for (f, fx, fw) in fieldCells do
    let t := match f with
      | .r => s!"R {r}" | .g => s!"G {g}" | .b => s!"B {b}" | _ => hex
    let st := if f == .hex && !p.hexErr.isEmpty then { errSt with reverse := true } else foc f base
    scr := scr.putStr (y + fieldRow) (x + fx) (t ++ "".pushn ' ' (fw - min fw t.length)) st fw
  -- flags
  for (i, fx, fw, label) in flagCells do
    let on := flagOf p.style i
    let st : Style := if on then { th.accent with bg := base.bg, bold := true } else { th.dim with bg := base.bg }
    let st := if p.focus == .flags && fc == i then { st with reverse := true } else st
    scr := scr.putStr (y + flagRow) (x + fx) label st fw
  if p.hexErr.isEmpty then
    scr := scr.putStr (y + flagRow + 1) (x + 1) "Tab field ←→ adjust Enter ok Esc undo" { th.dim with bg := base.bg } (boxW - 2)
  else
    scr := scr.putStr (y + flagRow + 1) (x + 1) p.hexErr errSt (boxW - 2)
  -- the error also shows next to the fields, so the compact box (no hint row) shows it too
  if !p.hexErr.isEmpty then scr := scr.putStr (y + fieldRow) (x + 31) "invalid" errSt (boxW - 32)
  -- copy the `cw × ch` corner onto the screen
  let mut dst := dst
  for r in [0:min ch boxH] do
    for c in [0:min cw boxW] do
      dst := dst.set (y0 + r) (x0 + c) (scr.get r c)
  return dst

end Picker

end Ideil.UI
