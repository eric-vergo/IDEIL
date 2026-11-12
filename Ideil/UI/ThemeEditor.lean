/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunTheme

/-!
# The theme editor tab

"Preferences: Color Theme Editor" (`openThemeEditor`) opens a read-only tab of kind
`DocKind.themeEditor` labelled `Color Theme`. Its buffer holds one line per `ThemeSlot`
(`ThemeSlot.all`, the slot keys), so Up/Down, PgUp/PgDn, the cursor line and `Ln N` are the
selected slot; Esc closes the tab.

The text area (gutter included) splits at `w / 2` (at least 44 columns on the left):

* left: a button row (`[Save] [Reset] [Light+]` and the theme's name), the slots under dim
  group headers as `  key ■ #569CD6 ■ #264F78 BIUR` (fg swatch and hex, bg swatch and hex,
  the lit flags; the selected row in `popupSel`), a hint row;
* right: a live sample. `sampleText` (= `tests/fixtures/theme_sample.lean`) in a throwaway
  `EditorDoc`, lexed by `prepareFrame` and drawn by the real editor row (`View.drawEditorRow`,
  passed in as `drawRow`) with canned diagnostics (an error, a warning: markers, underlines,
  lenses), git hunks, a selection; a 6-row mini infoview (canned `UIGoals` with hover spans) and
  a 1-row status strip. Everything is drawn from `s.theme` every frame, so an edit shows at
  once, here and in every other tab (`State.setTheme` + `Cmd.redraw`).

Keys on the slot list: Enter opens the picker (`ColorPicker.lean`) on the foreground, `b` on
the background, `i` / `u` toggle italic / underline, `d` sets the foreground to the terminal
default, Ctrl-S (and `saveTheme` while this tab is active, and `[Save]`) writes the theme
file (`AppJob.saveThemeHome`: the theme file in use; with `IDEIL_THEME=off` nothing is written and
the status line says so).
`resetTheme` / `[Reset]` restore `State.darkPreset`, `[Light+]` applies Light+.
Mouse: a press on a slot row selects it (double-click, or a press on a swatch, opens the
picker), on a flag letter toggles it; in the picker a press on the hue strip / grid sets the
colour and a drag goes on setting it (`ThemeEditorState.dragging`), a press on a field focuses
it, on a flag toggles it; a press outside the box closes the picker (keeping the colour).

The wheel scrolls the slot list
(`ThemeEditorState.wheelTop?`) and, over the picker, adjusts the hue / grid / R G B
(`Picker.wheel`); the picker has `◂ ▸` nudges, `[OK] [Cancel] [Default]` and title `✓ ✗`; the
list's last row is the slot action row `[fg…] [fg=dflt] [bg…] [bg=dflt] [B][I][U][R]`
(`actionCells`; keyboard `D` = background → default); a press on the sample selects the slot
drawn there (`slotAtSample`, re-derived from the sample's layers), a double press opens its
foreground picker.

## References

* `docs/decisions/WP3-U10b-theme-editor.md`: the theme editor.
* `docs/decisions/WP4-W5-theme-mouse.md`: the theme editor by mouse.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace ThemeEditor

/-- The sample file (`tests/fixtures/theme_sample.lean`; a unit test keeps them equal). -/
def sampleText : String :=
"/-- Adding zero changes nothing. -/
@[simp] theorem add_zero' (n : Nat) : n + 0 = n := by
  rfl

-- a line comment
def greet (name : String) : String :=
  s!\"Hello, {name}!\"

def answer : Nat := 42
def letter : Char := 'x'

theorem comm (a b : Nat) : a + b = b + a := by
  sorry

def broken : Nat := oops
#eval greet \"world\"
"

/-- `sampleText`'s lines (without a trailing empty one). -/
def sampleLines : Array String :=
  let ls := (sampleText.splitOn "\n").toArray
  if ls.back? == some "" then ls.pop else ls

/-- The sample's canned diagnostics: a warning on `comm`, an error on `oops`. -/
def sampleDiags : Array Diag := #[
  { start := ⟨11, 8⟩, stop := ⟨11, 12⟩, severity := .warning,
    message := "declaration uses 'sorry'" },
  { start := ⟨14, 20⟩, stop := ⟨14, 24⟩, severity := .error,
    message := "unknown identifier 'oops'" }]

/-- The sample's canned goals (`n : Nat ⊢ n + 0 = n`, with spans). -/
def sampleGoals : UIGoals := { goals := #[{
  hyps :=
    #[{ names := #["n"], type := "Nat",
        typeSpans := #[#[{ start := 0, stop := 3, kind := "const", name? := some "Nat" }]] }],
  type := "n + 0 = n",
  typeSpans :=
    #[#[{ start := 0, stop := 1, kind := "local" }, { start := 4, stop := 5, kind := "literal" },
                   { start := 8, stop := 9, kind := "local" }]] }] }

/-- The sample document's path; `View` draws its gutter marks as the
editor's (blank cells with pixel chrome, the codicons from `PxThemeSample`). -/
def samplePath : System.FilePath := "theme_sample.lean"

/-- The throwaway sample document. -/
def sampleDoc : EditorDoc :=
  { buf := (Buffer.ofLines sampleLines).setCursor ⟨8, 10⟩, anchor := some ⟨8, 4⟩,
    doc := { path := samplePath, displayName := "theme_sample.lean" },
    readOnly := true, diagnostics := sampleDiags,
    gitHunks := some
      #[{ newStart := 9, newCount := 1, oldCount := 1 },
        { newStart := 10, newCount := 1, oldCount := 0 }] }

/-! ### The slot list -/

/-- A row of the list: a group header or slot `i` of `ThemeSlot.all`. -/
inductive ListRow
  /-- The heading of group `g`. -/
  | header (g : String)
  /-- Slot `i` of `ThemeSlot.all`. -/
  | slot (i : Nat)
deriving BEq, Inhabited

/-- The list's rows: each group's header, then its slots, in `ThemeSlot.all` order. -/
def listRows : Array ListRow := Id.run do
  let mut out : Array ListRow := #[]
  let mut g := ""
  for i in [0:ThemeSlot.all.size] do
    let sl := ThemeSlot.all[i]!
    if sl.group != g then
      g := sl.group
      out := out.push (.header g)
    out := out.push (.slot i)
  return out

/-- The list row of slot `i`. -/
def rowOfSlot (i : Nat) : Nat := (listRows.findIdx? (· == .slot i)).getD 0

/-- The longest slot key (codepoints). -/
def keyW : Nat := ThemeSlot.all.foldl (fun m sl => max m sl.key.length) 0

/-- The editor's area: gutter and text, the text rows. -/
def area (l : Layout) : Rect := ⟨l.gutter.x, l.text.y, l.gutter.w + l.text.w, l.text.h⟩

/-- Width of a slot row with the whole key: `  key ■ #569CD6 ■ #264F78 BIUR`. -/
def listFullW : Nat := keyW + 28

/-- Columns the sample needs beside the list (its `│` included). -/
def sampleMinW : Nat := 22

/-- Where the list (button row, slots, hint row) and the sample go in the area
`a`. Side by side when the list keeps its whole keys and the sample `sampleMinW` columns (the
list takes half the area, at least `listFullW`); else, in an area of 24+ rows, the sample under
the list (at most its 16 lines, a rule and the status strip; half the rows); else only the
list. `side`: the sample is on the right (its first column is the `│`), else its first row is
a `─` rule. -/
structure Geo where
  /-- The slot list's cells. -/
  list : Rect
  /-- The sample's cells (empty: no room for it). -/
  sample : Rect := {}
  /-- Whether the sample is on the right (else under the list). -/
  side : Bool := true

/-- The split of the area `a`: the sample on the right when both fit side by side, else under the
list when the area is at least 24 rows high, else no sample. -/
def geo (a : Rect) : Geo :=
  if a.w ≥ listFullW + sampleMinW then
    let lw := min (max listFullW (a.w / 2)) (a.w - sampleMinW)
    { list := ⟨a.x, a.y, lw, a.h⟩, sample := ⟨a.x + lw, a.y, a.w - lw, a.h⟩ }
  else if a.h ≥ 24 then
    let sh := min (sampleLines.size + 2) (a.h / 2)
    { list := ⟨a.x, a.y, a.w, a.h - sh⟩, sample := ⟨a.x, a.y + a.h - sh, a.w, sh⟩, side := false }
  else { list := a }

/-- The list's rectangle of the area. -/
def listRect (a : Rect) : Rect := (geo a).list

/-- Width of the slot list. -/
def leftW (a : Rect) : Nat := (listRect a).w

/-- Rows of the list between the button row and the hint row. -/
def listH (a : Rect) : Nat := let la := listRect a; la.h - min la.h 2

/-- The selected slot's index in `ThemeSlot.all` (the cursor line). -/
def selected (s : State) : Nat := min s.buf.cur.line (ThemeSlot.all.size - 1)

/-- The first list row shown: from the buffer's scroll line (its header too), moved so the
selected slot's row is in view. -/
def listTop (s : State) (a : Rect) : Nat :=
  let h := max (listH a) 1
  match s.cur.themeEd.wheelTop? with
  | some t => min t (listRows.size - min listRows.size h)  -- the wheel's row
  | none =>
  let sel := rowOfSlot (selected s)
  let base := rowOfSlot (min s.scrollLine (ThemeSlot.all.size - 1))
  let base := if base > 0 && (listRows[base - 1]? matches some (.header _)) then base - 1 else base
  let top := if sel ≥ base + h then sel + 1 - h else if sel < base then sel - min sel 1 else base
  min top (listRows.size - min listRows.size h)

/-- Column offsets (from the area's x) of a slot row: key, fg swatch, bg swatch, flags. -/
def slotCols (a : Rect) : Nat × Nat × Nat × Nat :=
  let kw := min keyW (leftW a - min (leftW a) 28)  -- the whole key whenever `geo` gave the room
  let fgX := 2 + kw + 1
  (kw, fgX, fgX + 10, fgX + 20)

/-- The letters of the font flags: bold, italic, underline, reverse. -/
def flagLetters : Array Char := #['B', 'I', 'U', 'R']

/-- The buttons of the first row: (x offset, label, command). -/
def buttons : Array (Nat × String × Command) :=
  #[(1, "[Save]", .saveTheme), (8, "[Reset]", .resetTheme), (16, "[Light+]", .themeLight)]

/-- The controls of the slot action row (the list's last row) for the selected slot. -/
inductive SlotAction
  /-- `[fg…]`: the picker on the foreground. -/
  | pickFg
  /-- `[bg…]`: the picker on the background. -/
  | pickBg
  /-- `[fg=dflt]`: the foreground to the default colour. -/
  | dfltFg
  /-- `[bg=dflt]`: the background to the default colour. -/
  | dfltBg
  /-- `[B]` `[I]` `[U]` `[R]`: toggle flag `j`. -/
  | flag (j : Nat)
deriving BEq, Repr, Inhabited

/-- The control's label on the action row. -/
def SlotAction.label : SlotAction → String
  | .pickFg => "[fg…]" | .pickBg => "[bg…]" | .dfltFg => "[fg=dflt]" | .dfltBg => "[bg=dflt]"
  | .flag j => s!"[{flagLetters.getD j 'R'}]"

/-- The action row: (x offset from the area's x, width, action); 44 cells. -/
def actionCells : Array (Nat × Nat × SlotAction) :=
  #[(1, 5, .pickFg), (7, 9, .dfltFg), (17, 5, .pickBg), (23, 9, .dfltBg),
    (33, 3, .flag 0), (36, 3, .flag 1), (39, 3, .flag 2), (42, 3, .flag 3)]

/-- The action row's screen row. -/
def actionRow (a : Rect) : Nat := let la := listRect a; la.y + la.h - 1

/-- The controls that fit in the list's width (a narrow list cuts the row). -/
def actionCellsFit (a : Rect) : Array (Nat × Nat × SlotAction) :=
  actionCells.filter fun (x, w, _) => x + w ≤ leftW a

/-- The foreground controls of a background-only slot are dim and inert. -/
def actionDim (sl : ThemeSlot) (act : SlotAction) : Bool :=
  sl.bgOnly && (act == .pickFg || act == .dfltFg)

/-- The action control at screen cell (`col`, `row`) (dim ones included). -/
def actionAt? (a : Rect) (col row : Nat) : Option SlotAction :=
  if a.isEmpty || row != actionRow a || col < a.x || listH a == 0 then none else
  let dx := col - a.x
  (actionCellsFit a).find? (fun (x, w, _) => x ≤ dx && dx < x + w) |>.map (·.2.2)

/-- A colour as the list shows it: `#RRGGBB`, `default`, `brightN`, else the text format's form
(at most 7 characters). -/
def colorText (c : Color) : String :=
  match c with
  | .rgb r g b => ColorPicker.hexOf (r.toNat, g.toNat, b.toNat)
  | .default => "default"
  | .bright n => s!"bright{n}"
  | c => (ThemeSpec.colorStr c).take 7 |>.toString

/-- The default RGB a picker starts from when the colour is the terminal default. -/
def dfltRgb (s : State) (f : PickField) : Nat × Nat × Nat :=
  match f with
  | .fg => ColorPicker.rgbOfColor s.theme.editor.fg (212, 212, 212)
  | .bg => ColorPicker.rgbOfColor s.theme.editor.bg (30, 30, 30)

/-- Screen row of the selected slot. -/
def selY (s : State) (a : Rect) : Nat := a.y + 1 + rowOfSlot (selected s) - listTop s a

/-- A `boxW`-wide box hanging from row `ay` (column `ax`) of the area `a`: below
or above the row (`Hover.place`); the whole box when 14 rows are free there, else the compact
one (`compactH` rows: no flags, no hint); when not even that fits, inside the area over the row
(the title names the slot), cut to the area. -/
def placeBox (a : Rect) (ax ay : Nat) : Rect :=
  if a.isEmpty || ay < a.y || ay ≥ a.y + a.h then {} else
  let below := a.y + a.h - (ay + 1)
  let above := ay - a.y
  let free := max below above
  let h := if free ≥ ColorPicker.boxH then ColorPicker.boxH else ColorPicker.compactH
  if free ≥ h then Hover.place a ax ay ColorPicker.boxW h else
  let w := min ColorPicker.boxW a.w
  let x := min (max ax a.x) (a.x + a.w - w)
  let h := min h a.h
  let y := if above ≥ below then a.y else a.y + a.h - h
  ⟨x, y, w, h⟩

/-- The open picker's box (over the whole area, sample included). -/
def pickerRect (s : State) (l : Layout) : Option Rect :=
  if s.cur.kind != .themeEditor then none else
  s.cur.themeEd.picker.map fun _ =>
    let a := area l
    let (_, fgX, _, _) := slotCols a
    placeBox a (a.x + fgX) (selY s a)

/-! ### Drawing -/

/-- A state showing the sample in rect `(x, y, w, h)` (for `drawRow`). -/
def sampleState (s : State) : State :=
  ({ s with docs := #[sampleDoc], active := 0, find? := none, overlay := none, focus := .editor,
            mode := .normal, errorLens := true } : State).prepareFrame

/-- Where the sample's parts are (factored out of `draw`; `slotAtSample` and `clickable`
use it): the sample's cells (`rx ry rw rh`), its lines (`sh` rows, gutter `gw`), the mini
infoview (`ivH` rows from its `─` row `ivY`; 0: none), the `│` / `─` rule, the status strip. -/
structure SampleGeo where
  /-- The sample's first column. -/
  rx : Nat
  /-- The sample's first row. -/
  ry : Nat
  /-- The sample's width (cells). -/
  rw : Nat
  /-- The sample's height (rows). -/
  rh : Nat
  /-- The rows of sample lines shown. -/
  sh : Nat
  /-- The sample's gutter width (cells). -/
  gw : Nat := 5
  /-- The mini infoview's rows (0: none). -/
  ivH : Nat
  /-- The row of the mini infoview's `─` rule. -/
  ivY : Nat
  /-- Whether the sample is on the right of the list. -/
  side : Bool
  /-- The `│` / `─` rule between the list and the sample. -/
  rule : Rect
  /-- The status strip. -/
  status : Rect

/-- The sample's parts in area `a`; `none` when `geo` leaves no room for the sample. -/
def sampleGeo (a : Rect) : Option SampleGeo :=
  let g := geo a
  if g.sample.isEmpty then none else
  let sr := g.sample
  let (rx, ry, rw, rh) :=
    if g.side then (sr.x + 1, sr.y, sr.w - 1, sr.h) else (sr.x, sr.y + 1, sr.w, sr.h - 1)
  -- the sample's lines first; the mini infoview only when all of them fit with it
  let ivH := if rh ≥ sampleLines.size + 8 then 6 else 0
  let sh := rh - min rh (ivH + 1)
  some { rx, ry, rw, rh, sh, ivH, ivY := ry + min sh (sampleLines.size + 1), side := g.side,
         rule := if g.side then ⟨sr.x, sr.y, 1, sr.h⟩ else ⟨sr.x, sr.y, sr.w, 1⟩,
         status := if rh > 0 then ⟨rx, ry + rh - 1, rw, 1⟩ else {} }

/-- The layout the sample's rows are drawn in: its gutter and text inside the
window layout `l` (`draw`; `PxThemeSample` draws the gutter's marks on it). -/
def sampleLayout (l : Layout) (g : SampleGeo) : Layout :=
  { l with gutter := ⟨g.rx, g.ry, g.gw, g.sh⟩,
           text := ⟨g.rx + g.gw, g.ry, g.rw - min g.rw g.gw, g.sh⟩ }

/-- The mini infoview's state. -/
def sampleIv : Infoview.InfoviewState :=
  { goals := sampleGoals, pos := ⟨1, 0⟩, messagesAt := #[sampleDiags[0]!] }

/-- The sample's status strip text. -/
def sampleStatus : String := " Ln 9, Col 11   Lean 4   engine: ready   kernel: ✓"

private def diagCovers (d : Diag) (line col : Nat) : Bool :=
  let stop := if d.stop == d.start then { d.start with col := d.start.col + 1 } else d.stop
  let p : Pos := ⟨line, col⟩
  decide (d.start ≤ p) && decide (p < stop)

private def sevSlot : Severity → ThemeSlot
  | .error => .diagError | .warning => .diagWarning | .info => .diagInfo

private def lensSlot : Severity → ThemeSlot
  | .error => .lensError | .warning => .lensWarning | .info => .lensInfo

/-- The slot of mini-infoview row `r`, cell `x` (`Infoview.render` of `sampleIv`): `⊢` →
`infoTurnstile`, the text after it → `infoGoal`, a `case` / `goal` header → `infoCase`, a
hypothesis' names → `infoHyp` (its type → `infoGoal`), a message row → `msgWarning`, a section
title → `header`. -/
def infoSlotAt (th : Theme) (rw r x : Nat) : Option ThemeSlot :=
  let rows := Infoview.render sampleIv th rw
  match rows[r]? with
  | none => none
  | some row =>
    let cs := (row.map (·.ch)).toList
    let txt := (String.ofList cs).trimAscii.toString
    -- the fold glyph of a header row
    let txt := if txt.startsWith "▾ " || txt.startsWith "▸ " then (txt.drop 2).toString else txt
    if txt.isEmpty || x ≥ cs.length then none else
    if (cs.take (x + 1)).all (· == ' ') then none else  -- the indent
    if cs[x]! == '⊢' then some .infoTurnstile else
    match cs.idxOf? '⊢' with
    | some _ => some .infoGoal
    | none =>
    if txt.startsWith "case" || txt.startsWith "goal" then some .infoCase else
    if (txt.splitOn "sorry").length > 1 then some .msgWarning else
    match (String.ofList cs).splitOn " : " with
    | pre :: _ :: _ =>
      if pre.trimAscii.toString.isEmpty then none else
      some (if x < pre.length then .infoHyp else .infoGoal)
    | _ => some .header

/-- The slot drawn at screen cell (`col`, `row`) of the sample: **re-derived** from the sample
state's layers (the same inputs `View.drawEditorRow` paints from), top layer first. Gutter:
a diagnostic marker → `diag*`, else a git mark → `git*`, the line number → `gutterCurrent` on the
cursor line else `gutter`. Text: a diagnostic span → `diag*`, the error lens → `lens*`, the
selection → `selection`, the bracket pair → `bracketMatchBg`, trailing whitespace →
`trailingWsBg`, a lexer / semantic span → `ThemeSlot.ofToken`, else the cursor line →
`currentLineBg`, else `editor`. The mini infoview (`infoSlotAt`), the rules → `dim`, the status
strip → `status`. -/
def slotAtSample (s : State) (l : Layout) (col row : Nat) : Option ThemeSlot :=
  let a := area l
  match sampleGeo a with
  | none => none
  | some g =>
  if g.rule.contains col row then some .dim else
  if g.status.contains col row then some .status else
  if col < g.rx || col ≥ g.rx + g.rw || row < g.ry || row ≥ g.ry + g.rh then none else
  if g.ivH > 0 && row == g.ivY then some .dim else
  if g.ivH > 0 && row > g.ivY && row < g.ivY + g.ivH then
    infoSlotAt s.theme g.rw (row - g.ivY - 1) (col - g.rx) else
  let line := row - g.ry
  if line ≥ min g.sh sampleLines.size then none else
  let ss := sampleState s
  let x := col - g.rx
  let cur := ss.buf.cur
  let diags := ss.diagsOnLine line
  let numW := g.gw - min g.gw 2
  if x < g.gw then
    if x == numW + 1 then
      match diags[0]? with
      | some d => some (sevSlot d.severity)
      | none =>
        match ss.cur.gitHunks.bind (Git.gutterMark · line ss.buf.lineCount) with
        | some .added => some .gitAdded
        | some .modified => some .gitModified
        | some .deleted => some .gitDeleted
        | none => some .gutter
    else some (if line == cur.line then .gutterCurrent else .gutter)
  else
  let lineText := ss.buf.getLine line
  let chars := lineText.toList
  let c := Ideil.Term.listColAtWidth chars (x - g.gw)
  let len := chars.length
  let onCur := line == cur.line
  match diags.find? (diagCovers · line c) with
  | some d => some (sevSlot d.severity)
  | none =>
  let lensD := diags.find? (·.start.line == line)
  let lensLen :=
    (lensD.map fun d => ((d.message.splitOn "\n").headD "").trimAscii.toString.length).getD 0
  match lensD with
  | some d =>
    if lensLen > 0 && c ≥ len + 2 && c < len + 2 + lensLen then some (lensSlot d.severity)
    else slotOfText ss line c len onCur
  | none => slotOfText ss line c len onCur
where
  slotOfText (ss : State) (line c len : Nat) (onCur : Bool) : Option ThemeSlot :=
    let lineBg : ThemeSlot := if onCur then .currentLineBg else .editor
    let inSel := match ss.selection? with
      | some (a, b) =>
        if line < a.line || line > b.line then false else
        let from_ := if line == a.line then a.col else 0
        let to_ := if line == b.line then b.col else len + 1
        from_ ≤ c && c < to_
      | none => false
    if inSel then some .selection else
    if c ≥ len then some lineBg else
    let br := match ss.cur.hl.bracket? with
      | some (a, b) => (a.line == line && a.col == c) || (b.line == line && b.col == c)
      | none => false
    if br then some .bracketMatchBg else
    let lineText := ss.buf.getLine line
    let trail := if onCur then len + 1
      else len - (lineText.toList.reverse.takeWhile fun ch => ch == ' ' || ch == '\t').length
    if c ≥ trail then some .trailingWsBg else
    let spans : Array Ideil.Lang.Lex.Span := (ss.cur.hl.spansFor? line).getD #[]
    match spans.find? fun sp => sp.start ≤ c && c < sp.stop with
    | some sp => some (ThemeSlot.ofToken sp.kind)
    | none => some lineBg

/-- Draw the theme editor tab into the editor's area. `drawRow` is `View.drawEditorRow`. -/
def draw (scr : Screen) (s : State) (l : Layout)
    (drawRow : Screen → State → Layout → Nat → Screen) :
    Screen := Id.run do
  let th := s.theme
  let a := area l
  if a.w == 0 || a.h == 0 then return scr
  let mut scr := scr
  for r in [0:a.h] do scr := scr.fill (a.y + r) a.x a.w { ch := ' ', style := th.editor }
  let lw := leftW a
  -- button row
  for (bx, label, _) in buttons do
    scr := scr.putStr a.y (a.x + bx) label { th.accent with bg := th.editor.bg, bold := true }
      (lw - min lw bx)
  scr := scr.putStr a.y (a.x + 26) s!"Theme: {s.themeSpec.name}" { th.dim with bg := th.editor.bg }
    (lw - min lw 26)
  -- the slot rows
  let top := listTop s a
  let sel := selected s
  let (kw, fgX, bgX, flX) := slotCols a
  for r in [0:listH a] do
    let y := a.y + 1 + r
    match listRows[top + r]? with
    | none => pure ()
    | some (.header g) => scr := scr.putStr y (a.x + 1) g { th.header with bg := th.editor.bg } lw
    | some (.slot i) =>
      let sl := ThemeSlot.all[i]!
      let st := s.themeSpec.get sl
      let rowSt : Style := if i == sel then th.popupSel else th.editor
      scr := scr.fill y a.x lw { ch := ' ', style := rowSt }
      scr := scr.putStr y (a.x + 2) (ellipsize sl.key kw) rowSt kw
      let swatch (x : Nat) (c : Color) : Screen → Screen := fun scr =>
        let scr := if c == .default then scr.set y (a.x + x) { ch := '·', style := rowSt }
          else scr.set y (a.x + x) { ch := '■', style := { fg := c, bg := c } }
        scr.putStr y (a.x + x + 2) (colorText c) rowSt (lw - min lw (x + 2))
      scr := swatch fgX st.fg scr
      scr := swatch bgX st.bg scr
      for j in [0:4] do
        let on := ColorPicker.flagOf st j
        let fs : Style := if on then { rowSt with bold := true } else
          if i == sel then rowSt else { th.dim with bg := rowSt.bg }
        if flX + j < lw then
          scr :=
            scr.set y (a.x + flX + j) { ch := if on then flagLetters[j]! else '·', style := fs }
  -- the slot action row (the list's last row) for the selected slot
  if listH a > 0 then
    let selSl := ThemeSlot.all[sel]!
    let selSt := s.themeSpec.get selSl
    for (bx, bw, act) in actionCellsFit a do
      let st : Style := match act with
        | .flag j =>
          if ColorPicker.flagOf selSt j then { th.accent with bg := th.editor.bg, bold := true }
            else { th.dim with bg := th.editor.bg }
        | _ => if actionDim selSl act then { th.dim with bg := th.editor.bg } else th.editor
      scr := scr.putStr (actionRow a) (a.x + bx) act.label st bw
  -- the sample: on the right, or under the list
  if let some g := sampleGeo a then
    let (rx, ry, rw, rh, sh, ivH) := (g.rx, g.ry, g.rw, g.rh, g.sh, g.ivH)
    let dimSt : Style := { th.dim with bg := th.editor.bg }
    if g.side then
      for r in [0:g.rule.h] do scr := scr.set (g.rule.y + r) g.rule.x { ch := '│', style := dimSt }
    else scr := scr.fill g.rule.y g.rule.x g.rule.w { ch := '─', style := dimSt }
    let ss := sampleState s
    let sl := sampleLayout l g
    for r in [0:min sh sampleLines.size] do scr := drawRow scr ss sl r
    -- mini infoview
    if ivH > 0 then
      -- the GUI's styles (`InfoviewState.gui`, as the pane's), so the sample is the
      -- pane
      let rows := Infoview.render { sampleIv with gui := s.pxGeom.isSome } th rw
      let y0 := g.ivY
      scr := scr.fill y0 rx rw { ch := '─', style := dimSt }
      for r in [0:ivH - 1] do
        if let some row := rows[r]? then
          for (c, x) in row.zipIdx do
            if x < rw then scr := scr.set (y0 + 1 + r) (rx + x) c
    -- status strip
    if rh > 0 then
      scr := scr.fill (ry + rh - 1) rx rw { ch := ' ', style := th.status }
      scr := scr.putStr (ry + rh - 1) rx sampleStatus th.status rw
  -- the picker box
  if let (some p, some r) := (s.cur.themeEd.picker, pickerRect s l) then
    scr := p.draw s.cur.themeEd.flagsCol scr th r.x r.y r.w r.h
  return scr

/-- GUI: the picker's rounded outline. -/
def decos (s : State) (l : Layout) : Array Deco :=
  match pickerRect s l with
  | some r =>
    if r.isEmpty then #[] else #[.box r.x r.y r.w r.h s.theme.borderLine s.theme.radiusPx .all]
  | none => #[]

/-- Whether the cell is a click target of the tab (the GUI's pointing hand): the picker's
strip / grid / fields / flags / nudges / buttons, a slot row (the whole row), the
buttons, the action row's live controls and the sample's cells with a slot. -/
def clickable (s : State) (col row : Nat) : Bool :=
  if s.cur.kind != .themeEditor || s.overlay.isSome then false else
  let l := layout s
  let a := area l
  match pickerRect s l with
  | some r =>
    r.contains col row && Picker.clickable (col - r.x) (row - r.y)
  | none =>
    if !a.contains col row then false else
    let dx := col - a.x
    if row == a.y then buttons.any fun (bx, label, _) => bx ≤ dx && dx < bx + label.length else
    if dx ≥ leftW a then (slotAtSample s l col row).isSome else
    match actionAt? a col row with
    | some act => !actionDim (ThemeSlot.all[selected s]!) act
    | none =>
    let isSlot := row > a.y && (listRows[listTop s a + (row - a.y - 1)]? matches some (.slot _))
    isSlot && row - a.y - 1 < listH a

end ThemeEditor

namespace State

open ThemeEditor

/-- `s` with the active tab's theme editor state `te`. -/
def setThemeEd (s : State) (te : ThemeEditorState) : State := s.modifyDoc fun d =>
    { d with themeEd := te }

/-- The name of an edited theme: `<name> (edited)` (once). -/
def editedName (n : String) : String := if n.endsWith " (edited)" then n else n ++ " (edited)"

/-- Give slot `sl` style `st`, live (every tab repaints). The theme is renamed
`<preset> (edited)`, so a saved file and the Color Theme list tell it from the
preset. -/
def setSlotStyle (s : State) (sl : ThemeSlot) (st : Style) : State × Array Cmd :=
  if s.themeSpec.get sl == st then (s, #[]) else
  let sp := s.themeSpec.set sl st
  (s.setTheme { sp with name := editedName sp.name }, #[.redraw])

/-- The selected slot. -/
def selectedSlot (s : State) : ThemeSlot := ThemeSlot.all[ThemeEditor.selected s]!

/-- Forget the wheel's list row; `scroll`: the buffer's scroll line goes to the slot at
(or after) it, so the list stays about where the wheel left it. -/
def clearWheel (s : State) (scroll : Bool := true) : State :=
  match s.cur.themeEd.wheelTop? with
  | none => s
  | some t =>
    let s := s.setThemeEd { s.cur.themeEd with wheelTop? := none }
    if !scroll then s else
    let i :=
      ((listRows.extract t listRows.size).findSome? fun | .slot i => some i | _ => none).getD 0
    s.setScrollLine i

/-- The selected slot's row is in the list's view. -/
def selInView (s : State) : Bool :=
  let a := area (layout s)
  let top := listTop s a
  let r := rowOfSlot (selected s)
  top ≤ r && r < top + listH a

/-- Open the picker on the selected slot's `field`. -/
def openPicker (s : State) (f : PickField) : State × Array Cmd :=
  -- the picker hangs from the selected row: a wheel view without it is dropped
  let s := if s.selInView then s else (s.clearWheel (scroll := false)).setScrollLine (selected s)
  let sl := s.selectedSlot
  -- a background-only slot has no foreground to pick
  let f := if sl.bgOnly then .bg else f
  let p := Picker.ofColor sl f (s.themeSpec.get sl) (ThemeEditor.dfltRgb s f)
  ({ s.setThemeEd { s.cur.themeEd with picker := some p, specAtOpen? := some s.themeSpec } with
     message := s!"{sl.key}: pick a colour (Tab next field, Enter applies, Esc restores)" }, #[])

/-- Apply one picker step. -/
def pickerStep (s : State) (st : Picker.Step) (dragging : Bool := false) : State × Array Cmd :=
  let sl := (s.cur.themeEd.picker.map (·.slot)).getD s.selectedSlot
  let s :=
    s.setThemeEd { s.cur.themeEd with picker := st.picker?, flagsCol := st.flagsCol, dragging }
  let (s, c) := match st.style? with
    | some style => s.setSlotStyle sl style
    | none => (s, #[])
  -- the picker closed with the styles as they were: the name (and message) too
  if st.picker?.isSome then (s, c) else
  match s.cur.themeEd.specAtOpen? with
  | none => (s, c)
  | some sp0 =>
    let s := s.setThemeEd { s.cur.themeEd with specAtOpen? := none }
    if { s.themeSpec with name := sp0.name } == sp0 && s.themeSpec.name != sp0.name then
      ({ s.setTheme sp0 with message := s!"{sl.key}: unchanged" }, c.push .redraw)
    else if s.message.endsWith "Esc restores)" then (s.clearMessage, c) else (s, c)

/-- Toggle flag `j` (the indices of `ColorPicker.flagOf`) of the selected slot, live. -/
def toggleSlotFlag (s : State) (j : Nat) : State × Array Cmd :=
  let sl := s.selectedSlot
  s.setSlotStyle sl (ColorPicker.toggleFlag (s.themeSpec.get sl) j)

/-- A control of the slot action row on the selected slot. -/
def slotAction (s : State) (act : SlotAction) : State × Array Cmd :=
  let sl := s.selectedSlot
  let st := s.themeSpec.get sl
  if actionDim sl act then s.say s!"{sl.key} has no foreground (a background-only slot)" else
  match act with
  | .pickFg => s.openPicker .fg
  | .pickBg => s.openPicker .bg
  | .dfltFg => s.setSlotStyle sl { st with fg := .default }
  | .dfltBg => s.setSlotStyle sl { st with bg := .default }
  | .flag j => s.toggleSlotFlag j

/-- Select slot `sl` (the buffer's cursor line). -/
def selectSlotOf (s : State) (sl : ThemeSlot) : State :=
  let i := (ThemeSlot.all.findIdx? (· == sl)).getD 0
  (s.setBuf (s.buf.setCursor ⟨i, 0⟩)).setAnchor none

/-- Save from the editor (`AppJob.saveThemeHome`). -/
def saveThemeEd (s : State) : State × Array Cmd :=
  (s.withMessage "Saving theme…", #[.io (.saveThemeHome s.themeSpec)])

/-- Open the theme editor tab (or switch to it). -/
def openThemeEditor (s : State) : State × Array Cmd :=
  let (s, c0) := s.toGroupWith (·.kind == .themeEditor)  -- in the group that has it
  match s.docs.findIdx? (·.kind == .themeEditor) with
  | some i => let (s, c) := s.switchTab i; ({ s.clearWheel with focus := .editor }, c0 ++ c)
  | none =>
    let doc : EditorDoc :=
      { buf := Buffer.ofLines (ThemeSlot.all.map (·.key)),
        doc := { path := "<Color Theme>", displayName := "Color Theme" },
        readOnly := true, kind := .themeEditor, gitHunks := some #[] }
    let s := s.modifyDoc fun x => { x with undo := x.undo.breakGroup }
    ({ s with docs := s.docs.push doc, active := s.docs.size, focus := .editor,
              message := "Color Theme: Enter picks a colour, Esc closes" }, #[.docSwitched])

/-- Keys of the theme editor tab (before the key map: Tab, Shift-arrows, Ctrl-S, Enter, …).
`none`: not a theme tab, or a key it leaves to the usual handling (movement, Ctrl chords). -/
def themeEditorKey (s : State) (k : Key) (m : Mods) : Option (State × Array Cmd) :=
  if s.focus != .editor || s.cur.kind != .themeEditor || s.overlay.isSome || s.mode != .normal then
    none else
  let te := s.cur.themeEd
  match te.picker with
  | some p =>
    if k == .ctrl 's' then some s.saveThemeEd else
    (p.key te.flagsCol k m).map s.pickerStep
  | none =>
    let plain := !m.ctrl && !m.alt
    match k with
    | .esc => some (s.closeTabNow s.active)
    | .enter => some (s.openPicker .fg)
    | .ctrl 's' => some s.saveThemeEd
    | .char 'b' => if plain then some (s.openPicker .bg) else none
    | .char 'i' => if plain then some (s.toggleSlotFlag 1) else none
    | .char 'u' => if plain then some (s.toggleSlotFlag 2) else none
    | .char 'd' =>
      if plain then
        let sl := s.selectedSlot
        some (s.setSlotStyle sl { s.themeSpec.get sl with fg := .default })
      else none
    | .char 'D' => if plain then some (s.slotAction .dfltBg) else none  -- background → default
    -- a movement key leaves the wheel's view (the list follows the selection again)
    | .up | .down | .pageUp | .pageDown | .home | .endKey =>
      if te.wheelTop?.isSome && !m.ctrl && !m.alt && !m.shift then
        some (s.clearWheel.normalKey k) else none
    | _ => none

/-- The mouse on the theme editor tab; `none` elsewhere. -/
def themeEditorMouse (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  if s.cur.kind != .themeEditor || s.overlay.isSome || s.mode != .normal then none else
  let l := layout s
  let a := area l
  let te := s.cur.themeEd
  match m.kind with
  | .wheelUp | .wheelDown =>
    -- over the picker it adjusts the colour; over the list it scrolls it; the sample is fixed
    if !a.contains m.col m.row then none else
    match te.picker, pickerRect s l with
    | some _, some r =>
      if r.contains m.col m.row then
        -- a spinner: one step per notch's worth of travel (`Wheel.notchCp`), Option unscaled
        let (d, s) := s.wheelRows .picker m Wheel.notchCp (fast := false)
        let one (acc : State × Array Cmd) (_ : Nat) : State × Array Cmd :=
          let (s, c) := acc
          match s.cur.themeEd.picker with
          | some p =>
            match p.wheel s.cur.themeEd.flagsCol (m.col - r.x) (m.row - r.y) (d < 0)
                m.mods.shift with
            | some st => let (s, c') := s.pickerStep st; (s, c ++ c')
            | none => (s, c)
          | none => (s, c)
        some ((List.range d.natAbs).foldl one (s, #[]))
      else some (s, #[])  -- the picker hangs from the selected row: the list stays
    | _, _ =>
      if m.col - a.x ≥ leftW a || m.row ≤ a.y || m.row ≥ actionRow a then some (s, #[]) else
      let h := max (listH a) 1
      let top := listTop s a
      let maxTop := listRows.size - min listRows.size h
      let (d, s) := s.wheelRows .themeList m (s.wheelUnit (some Wheel.themeRowPt))
      some (s.setThemeEd { te with wheelTop? := some (wheelTo top d maxTop) }, #[])
  | .release => if te.dragging then some (s.setThemeEd { te with dragging := false }, #[]) else none
  | .wheelLeft | .wheelRight => if a.contains m.col m.row then some (s, #[]) else none
  | .drag =>
    if !te.dragging then none else
    match te.picker, pickerRect s l with
    | some p, some r =>
      -- clamp to the box so a drag past the edge pins the extreme
      let rx := min (max m.col (r.x + 1)) (r.x + 2 * ColorPicker.gridCols) - r.x
      let ry := min (max m.row r.y) (r.y + r.h - 1) - r.y
      let ry := if p.focus == .hueStrip then ColorPicker.hueRow else
        min (max ry ColorPicker.gridRow) (ColorPicker.gridRow + ColorPicker.gridRows - 1)
      let rx := if p.focus == .hueStrip then min rx ColorPicker.hueCells else rx
      some (match p.press te.flagsCol rx ry (drag := true) with
        | some st => s.pickerStep st (dragging := true)
        | none => (s, #[]))
    | _, _ => some (s, #[])
  | .press =>
    if m.button != .left || !a.contains m.col m.row then none else
    let s := { s with focus := .editor }
    -- the picker first: a press inside it acts there, outside it closes it (keeping the colour)
    let (s, pre, done) : State × Array Cmd × Option (State × Array Cmd) :=
      match te.picker, pickerRect s l with
      | some p, some r =>
        if r.contains m.col m.row then
          match p.press te.flagsCol (m.col - r.x) (m.row - r.y) (shift := m.mods.shift) with
          | some st =>
            let drag := st.picker?.any fun q => q.focus == .hueStrip || q.focus == .slGrid
            (s, #[], some (s.pickerStep st (dragging := drag)))
          | none => (s, #[], some (s, #[]))
        else
          let (s', c) :=
            s.pickerStep { picker? := none, flagsCol := te.flagsCol, style? := some p.current }
          (s', c, none)
      | _, _ => (s, #[], none)
    match done with
    | some r => some r
    | none =>
    let dx := m.col - a.x
    let lw := leftW a
    -- a press on the sample selects the slot drawn there; a double press opens its picker
    if dx ≥ lw then
      match slotAtSample s l m.col m.row with
      | some sl =>
        let s :=
          { (s.clearWheel (scroll := false)).selectSlotOf sl with message :=
                                                                    s!"{sl.key} — from the sample" }
        let (s, c2) := if m.clicks ≥ 2 then s.openPicker .fg else (s, #[])
        some (s, pre ++ c2)
      | none => some (s, pre)
    else
    -- the slot action row
    if m.row == actionRow a && listH a > 0 then
      match actionAt? a m.col m.row with
      | some act => let (s, c2) := s.slotAction act; some (s, pre ++ c2)
      | none => some (s, pre)
    else
    if m.row == a.y then
      match buttons.find? fun (bx, label, _) => bx ≤ dx && dx < bx + label.length with
      | some (_, _, c) => some (match c with
          | .saveTheme => let (s, c2) := s.saveThemeEd; (s, pre ++ c2)
          | .resetTheme => let (s, c2) := s.applyTheme s.darkPreset; (s, pre ++ c2)
          | _ => let (s, c2) := s.applyTheme .light; (s, pre ++ c2))
      | none => some (s, pre)
    else
    let r := m.row - a.y - 1
    if r ≥ listH a then some (s, pre) else
    match listRows[listTop s a + r]? with
    | some (.slot i) =>
      let s := (s.setBuf (s.buf.setCursor ⟨i, 0⟩)).setAnchor none
      let (_, fgX, bgX, flX) := slotCols a
      let (s, c2) :=
        if fgX ≤ dx && dx < fgX + 9 then s.openPicker .fg
        else if bgX ≤ dx && dx < bgX + 9 then s.openPicker .bg
        else if flX ≤ dx && dx < flX + 4 then s.toggleSlotFlag (dx - flX)
        else if m.clicks ≥ 2 then s.openPicker .fg
        else (s, #[])
      some (s, pre ++ c2)
    | _ => some (s, pre)

end State

namespace ThemeEditor

/-- The theme editor's commands; `saveTheme` only while the theme tab is active. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .openThemeEditor => some s.openThemeEditor
  | .resetTheme => some (s.applyTheme s.darkPreset)
  | .saveTheme => if s.cur.kind == .themeEditor then some s.saveThemeEd else none
  | _ => none

end ThemeEditor

end Ideil.UI
