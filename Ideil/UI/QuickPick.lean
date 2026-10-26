import Ideil.Core.Buffer
import Ideil.Term.Screen
import Ideil.Term.Width
import Ideil.UI.Theme
import Ideil.UI.Fuzzy
import Ideil.UI.KeyMap

/-!
# QuickPick (WP2-P1)

One widget for the command palette (F1), quick open (Ctrl-P, with the `>` commands, `@`
symbols and `:` line prefixes), the outline (Ctrl-T), go to line (Ctrl-G) and one-line input
prompts (rename, later). This file holds the state, the filtering and the drawing; the keys
are handled in `Ideil/UI/Update.lean` (Enter runs a `Command`, which needs `Command.run`).

The box is centred, `min 70 (cols - 4)` wide, with a title row, the input row and up to 12
item rows (fewer when the window is small).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-- What a quick-pick list shows. `input prompt onAccept`: a one-line prompt; Enter runs the
command `onAccept` gives for the text (rename, later). -/
inductive QuickPick.Mode where
  | commands | files | symbols | line
  | input (prompt : String) (onAccept : String → Option Command)
deriving Inhabited

namespace QuickPick.Mode

def tag : Mode → Nat
  | .commands => 0 | .files => 1 | .symbols => 2 | .line => 3 | .input _ _ => 4

instance : BEq Mode where
  beq a b := match a, b with
    | .input p _, .input q _ => p == q
    | a, b => a.tag == b.tag

instance : Repr Mode where
  reprPrec m _ := match m with
    | .commands => "commands" | .files => "files" | .symbols => "symbols" | .line => "line"
    | .input p _ => s!"input {repr p}"

end QuickPick.Mode

/-- What Enter on an item does. -/
inductive PickAction where
  | command (c : Command)
  /-- Switch to open tab `i` (quick open). -/
  | tab (i : Nat)
  | jump (p : Pos)
  /-- Open a file in a tab, or focus its tab (quick open, P6). -/
  | openPath (p : System.FilePath)
  /-- P7: a definition target in a file (`readOnly`: outside the workspace). -/
  | openAt (p : System.FilePath) (pos : Pos) (readOnly : Bool)
  /-- E3: apply code action `i` of the cursor line (`EditorDoc.codeActions`). -/
  | codeAction (i : Nat)
  | none
deriving Repr, BEq, Inhabited

structure PickItem where
  label : String
  /-- Right-aligned, dimmed (the keys of a command, the path of a file). -/
  detail : String := ""
  action : PickAction := .none
deriving Repr, BEq, Inhabited

structure QuickPickState where
  mode : QuickPick.Mode := .commands
  /-- Opened as quick open (Ctrl-P): the first character of the query picks the mode. -/
  quickOpen : Bool := false
  query : String := ""
  items : Array PickItem := #[]
  /-- (item index, score), best first. -/
  filtered : Array (Nat × Nat) := #[]
  sel : Nat := 0
  scroll : Nat := 0
  /-- Cursor before a go-to-line preview; Esc restores it. -/
  previewOrigin? : Option Pos := none
  /-- Files quick open lists: the open tabs and the workspace scan (P6). -/
  files : Array PickItem := #[]
  /-- P6: shown instead of `files` while the query is empty (recent files). -/
  recent : Array PickItem := #[]
  /-- P6: the workspace scan is running. -/
  scanning : Bool := false
  /-- Symbols of the active document (P7 fills it). -/
  symbols : Array PickItem := #[]
  /-- P7: the outline was asked for and has not arrived yet. -/
  symbolsLoading : Bool := false
  /-- Line count and cursor line of the active document (go-to-line hints). -/
  lineCount : Nat := 1
  curLine : Nat := 0
  /-- F1b (QA5-06): the whole query is selected (a pre-filled input such as rename's old
  name): typing replaces it, Backspace clears it, Left/Right/Home/End keep it. -/
  selectAll : Bool := false
  /-- F1b (QA5-10): opened in the GUI: the palette shows the GUI's keys and its own commands. -/
  gui : Bool := false
  /-- WP3-U10a: a title in place of the mode's (the Color Theme list). -/
  titleOverride? : Option String := none
  /-- F-3 (QA6-304): a Lean abbreviation is pending in the query: the codepoint index of its
  `\` (the editor's `Ideil.Edit.Abbrev` rules; the query cursor is always at the end). -/
  abbrevAt? : Option Nat := none
deriving Repr, BEq, Inhabited

namespace QuickPick

/-- Most item rows shown. -/
def maxRows : Nat := 12

def commandsTitle : String := "IDEIL commands (type to filter, Esc closes)"

/-- Palette items: every command with its keys. F1b (QA5-10): the terminal's keys and no
GUI-only command (zoom) in the TUI; the GUI's keys (`Cmd-…`) in the GUI. -/
def commandItems (gui : Bool := false) : Array PickItem :=
  (Command.all.filter fun c => gui || !c.guiOnly).map fun c =>
    { label := c.title, detail := ", ".intercalate (KeyMap.shellKeysFor gui c).toList, action := .command c }

/-- Parse `N` or `N:C` (1-based) for go to line. -/
def parseLine (t : String) : Option (Nat × Option Nat) :=
  match (t.trimAscii.toString.splitOn ":").map String.toNat? with
  | [some n] => some (n, none)
  | [some n, some c] => some (n, some c)
  | [some n, none] => some (n, none)
  | _ => none

end QuickPick

namespace QuickPickState

open QuickPick

/-- The mode actually shown: quick open switches on the query's first character. -/
def effMode (q : QuickPickState) : QuickPick.Mode :=
  if !q.quickOpen then q.mode else
  match q.query.toList with
  | '>' :: _ => .commands
  | '@' :: _ => .symbols
  | ':' :: _ => .line
  | _ => .files

/-- The text the list is filtered with (the query without its mode prefix). -/
def filterText (q : QuickPickState) : String :=
  if q.quickOpen && (match q.query.toList with | c :: _ => c == '>' || c == '@' || c == ':' | [] => false)
  then String.ofList (q.query.toList.drop 1) else q.query

def title (q : QuickPickState) : String :=
  if let some t := q.titleOverride? then t else
  match q.effMode with
  | .commands => commandsTitle
  | .files => "Go to file (> commands, @ symbols, : line)"
  | .symbols => "Go to symbol in file"
  | .line => "Go to line (Enter jumps, Esc returns)"
  | .input p _ => p

/-- Shown in place of the items when there are none. -/
def emptyText (q : QuickPickState) : String :=
  match q.effMode with
  | .commands => "No matching commands"
  | .files => if q.scanning then "Scanning the workspace… (F5 rescans)" else "No matching files"
  | .symbols =>
    if !q.symbols.isEmpty then "No matching symbols"
    else if q.symbolsLoading then "Loading symbols…" else "No symbols"
  | .line => ""
  | .input _ _ => "Enter accepts, Esc cancels"

/-- The go-to-line target for the current query, clamped to the document. -/
def lineTarget? (q : QuickPickState) : Option Pos :=
  match parseLine q.filterText with
  | some (n, c) =>
    let l := (max n 1) - 1
    some ⟨min l (q.lineCount - 1), (c.getD 1) - 1⟩
  | none => none

/-- Recompute the items and the filtered list after the query changed. -/
def refresh (q : QuickPickState) : QuickPickState :=
  let items : Array PickItem := match q.effMode with
    | .commands => commandItems q.gui
    | .files => if q.filterText.isEmpty && !q.recent.isEmpty then q.recent else q.files
    | .symbols => q.symbols
    | .line =>
      match q.lineTarget? with
      | some p => #[{ label := s!"Go to line {p.line + 1}" ++
          (if p.col > 0 then s!", column {p.col + 1}" else ""), action := .jump p }]
      | none => #[{ label := s!"Current line: {q.curLine + 1}. Type a line number between 1 and {q.lineCount}" }]
    | .input _ _ => #[]
  let filtered := match q.effMode with
    | .line | .input _ _ => items.zipIdx.map fun (_, i) => (i, 0)
    | m => Fuzzy.rank q.filterText (items.map (·.label)) (path := m == .files)
  { q with items, filtered, sel := 0, scroll := 0 }

/-- The selected item, if any. -/
def selected? (q : QuickPickState) : Option PickItem :=
  q.filtered[q.sel]?.bind fun (i, _) => q.items[i]?

/-- Item rows the box shows in a window with `rows` rows (at least 1 for the empty text). -/
def itemRows (q : QuickPickState) (rows : Nat) : Nat :=
  let room := (rows - 1) - min (rows - 1) 4
  max 1 (min (min maxRows (max q.filtered.size 1)) room)

/-- Move the selection by `d` (clamped) and keep it in the window of `rows` item rows. -/
def moveSel (q : QuickPickState) (d : Int) (rows : Nat) : QuickPickState :=
  let n := q.filtered.size
  if n == 0 then q else
  let sel := min (n - 1) (Int.toNat (Int.ofNat q.sel + d))
  let rows := max rows 1
  let scroll := if sel < q.scroll then sel else if sel ≥ q.scroll + rows then sel + 1 - rows else q.scroll
  { q with sel, scroll }

/-- The box rectangle (x, y, w, h) for a `cols × rows` window. -/
def rect (q : QuickPickState) (cols rows : Nat) : Nat × Nat × Nat × Nat :=
  let w := min 70 (cols - min cols 4)
  let h := min (q.itemRows rows + 4) (rows - min rows 1)
  ((cols - w) / 2, (rows - 1 - min (rows - 1) h) / 2, w, h)

/-- Greedy word wrap of `t` into lines of at most `w` columns (a longer word is cut). -/
def wrapWords (w : Nat) (t : String) : Array String := Id.run do
  let w := max w 1
  let mut out : Array String := #[]
  let mut cur := ""
  for word in t.splitOn " " do
    let cw := Ideil.Term.listWidth cur.toList
    let ww := Ideil.Term.listWidth word.toList
    if cur.isEmpty then cur := word
    else if cw + 1 + ww ≤ w then cur := cur ++ " " ++ word
    else
      out := out.push cur
      cur := word
  out := out.push cur
  return out

/-- F (QA6-504): in the command bar the title goes on the bar row (dim, on the right) when it
fits next to the query; otherwise (the input prompts: Replace / Find in Files, the commit
message, the replace confirmation with its match count) it is drawn on its own rows under the
input, wrapped to the box (at most 3 rows). These are those rows (empty when it fits). -/
def anchoredTitleRows (q : QuickPickState) (w : Nat) : Array String :=
  let inner := w - min w 4
  let tw := Ideil.Term.listWidth q.title.toList
  if q.title.isEmpty || q.query.length + tw + 6 ≤ inner then #[]
  else (wrapWords inner q.title).extract 0 3

/-- WP3-U9: the box hung under the command bar's centre box `(x, y, w)`: the input row on the
bar's row, then the title rows (F, QA6-504) and the item rows (x, y, w, h). -/
def anchoredRect (q : QuickPickState) (anchor : Nat × Nat × Nat) (rows : Nat) : Nat × Nat × Nat × Nat :=
  let (x, y, w) := anchor
  (x, y, w, min (q.itemRows rows + 1 + (q.anchoredTitleRows w).size) (rows - min rows (y + 2)))

/-- WP3-U9: the quick pick in the command bar: `> query` inside the bar's centre box (the title
dim on its right when it fits), the items under it at the same width, in popup colours. -/
def drawAnchored (scr : Screen) (q : QuickPickState) (th : Theme) (rows : Nat)
    (anchor : Nat × Nat × Nat) : Screen × Option (Nat × Nat) := Id.run do
  let (x, y, w, h) := q.anchoredRect anchor rows
  if w < 8 || h < 2 then return (scr, none)
  let inner := w - 4
  let bar : Style := th.commandBar
  let mut scr := scr.fill y x w { ch := ' ', style := bar }
  let qs := q.query.toList
  let tw := Ideil.Term.listWidth q.title.toList
  let room := if qs.length + tw + 6 ≤ inner then inner - tw - 2 else inner
  if room < inner then scr := scr.putStr y (x + 2 + inner - tw) q.title { bar with fg := th.dim.fg } tw
  let off := if qs.length + 3 > room then qs.length + 3 - room else 0
  scr := scr.putStr y (x + 2) "> " bar room
  let qst : Style := if q.selectAll then { bg := th.selection.bg, reverse := th.selection.reverse } else bar
  scr := scr.putStr y (x + 4) (String.ofList (qs.drop off)) qst (room - min room 2)
  for r in [0:h - 1] do
    scr := scr.fill (y + 1 + r) x w { ch := ' ', style := th.popup }
  -- F (QA6-504): a title that does not fit on the bar row gets its own rows
  let trows := q.anchoredTitleRows w
  let tn := min trows.size (h - 1)
  for r in [0:tn] do
    scr := scr.putStr (y + 1 + r) (x + 2) trows[r]! { th.popup with bold := true } inner
  let y0 := y
  let y := y + tn
  let nRows := h - 1 - tn
  if q.filtered.isEmpty && nRows > 0 then
    scr := scr.putStr (y + 1) (x + 2) q.emptyText { th.popup with fg := th.dim.fg } inner
  for r in [0:nRows] do
    let k := q.scroll + r
    if let some (i, _) := q.filtered[k]? then
      let it := q.items.getD i default
      let isSel := k == q.sel
      let st := if isSel then th.popupSel else th.popup
      if isSel then scr := scr.fill (y + 1 + r) x w { ch := ' ', style := st }
      scr := scr.putStr (y + 1 + r) (x + 2) it.label st inner
      let dw := Ideil.Term.listWidth it.detail.toList
      let lw := Ideil.Term.listWidth it.label.toList
      if !it.detail.isEmpty && lw + 2 + dw ≤ inner then
        let dst := if isSel then st else { th.popup with fg := th.dim.fg }
        scr := scr.putStr (y + 1 + r) (x + 2 + inner - dw) it.detail dst dw
  return (scr, some (y0, x + 4 + qs.length - off))

/-- Draw the box; also returns the input cursor (row, col). WP3-U9: with `anchor` (the command
bar's centre box) it is `drawAnchored`; in the GUI the `+--+` border cells are blank (the view
draws a rounded outline there). -/
def drawCursor (scr : Screen) (q : QuickPickState) (th : Theme) (cols rows : Nat)
    (anchor : Option (Nat × Nat × Nat) := none) : Screen × Option (Nat × Nat) := Id.run do
  if let some a := anchor then return q.drawAnchored scr th rows a
  let (x, y, w, h) := q.rect cols rows
  if w < 8 || h < 4 then return (scr, none)
  let mut scr := scr
  for r in [0:h] do
    scr := scr.fill (y + r) x w Cell.blank
  let horiz := if q.gui then String.ofList (List.replicate w ' ') else
    "+" ++ String.ofList (List.replicate (w - 2) '-') ++ "+"
  let vert := if q.gui then ' ' else '|'
  scr := scr.putStr y x horiz th.promptBorder
  scr := scr.putStr (y + h - 1) x horiz th.promptBorder
  for i in [1:h - 1] do
    scr := scr.set (y + i) x { ch := vert, style := th.promptBorder }
    scr := scr.set (y + i) (x + w - 1) { ch := vert, style := th.promptBorder }
  let inner := w - 4
  scr := scr.putStr (y + 1) (x + 2) q.title { bold := true } inner
  -- the input, scrolled so its end stays inside the box
  let qs := q.query.toList
  let off := if qs.length + 3 > inner then qs.length + 3 - inner else 0
  scr := scr.putStr (y + 2) (x + 2) "> " {} inner
  -- F1b (QA5-06): a selected query shows in the selection colours
  let qst : Style := if q.selectAll then { bg := th.selection.bg, reverse := th.selection.reverse } else {}
  scr := scr.putStr (y + 2) (x + 4) (String.ofList (qs.drop off)) qst (inner - min inner 2)

  let nRows := h - 4
  if q.filtered.isEmpty then
    scr := scr.putStr (y + 3) (x + 2) q.emptyText th.dim inner
  for r in [0:nRows] do
    let k := q.scroll + r
    if let some (i, _) := q.filtered[k]? then
      let it := q.items.getD i default
      let isSel := k == q.sel
      let st := if isSel then th.popupSel else {}
      if isSel then scr := scr.fill (y + 3 + r) (x + 1) (w - 2) { ch := ' ', style := st }
      scr := scr.putStr (y + 3 + r) (x + 2) it.label st inner
      let dw := Ideil.Term.listWidth it.detail.toList
      let lw := Ideil.Term.listWidth it.label.toList
      if !it.detail.isEmpty && lw + 2 + dw ≤ inner then
        let dst := if isSel then st else th.dim
        scr := scr.putStr (y + 3 + r) (x + 2 + inner - dw) it.detail dst dw
  return (scr, some (y + 2, x + 4 + qs.length - off))

end QuickPickState

/-- Draw a quick pick into `scr` (the overlay hook of `View.render`). -/
def QuickPick.draw (scr : Screen) (q : QuickPickState) (th : Theme) (cols rows : Nat) : Screen :=
  (q.drawCursor scr th cols rows).1

end Ideil.UI
