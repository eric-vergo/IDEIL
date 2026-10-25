import Ideil.UI.State
import Ideil.Term.Screen

/-!
# View

`render` draws the state into a fresh `Screen`:

```
| gutter(5) | marker(1) | text ...                    | goals pane (40, Ctrl-G) |
| message line (diagnostic on cursor line, or transient message)               |
| status bar                                                                    |
```
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

def severityStyle : Severity → Style
  | .error => { fg := Color.red, underline := true }
  | .warning => { fg := Color.yellow, underline := true }
  | .info => { fg := Color.blue, underline := true }

def severityName : Severity → String
  | .error => "error" | .warning => "warning" | .info => "info"

def severityMarker : Severity → Char
  | .error => 'E' | .warning => 'W' | .info => 'I'

/-- Whether diagnostic `d` covers the cell at (line, col). Empty ranges cover one cell. -/
def Diag.covers (d : Diag) (line col : Nat) : Bool :=
  let stop := if d.stop == d.start then { d.start with col := d.start.col + 1 } else d.stop
  let p : Pos := ⟨line, col⟩
  decide (d.start ≤ p) && decide (p < stop)

def helpLines : Array String := #[
  "IDEIL keys",
  "",
  "Arrows, Home/End     move",
  "PgUp/PgDn            page",
  "Ctrl-Home/Ctrl-End   start/end of file",
  "Enter, Tab           newline, two spaces",
  "Backspace/Delete     delete",
  "Ctrl-S               save",
  "Ctrl-Q               quit",
  "Ctrl-Z / Ctrl-Y      undo / redo",
  "Ctrl-L               redraw",
  "Ctrl-G               toggle goals pane",
  "Ctrl-R               restart the engine",
  "Ctrl-B               lake build (project root)",
  "Ctrl-E / F8          next build error",
  "F1 / Ctrl-H          toggle this help",
  "",
  "Esc closes this help"]

private def padLeft (s : String) (n : Nat) : String :=
  String.ofList (List.replicate (n - s.length) ' ') ++ s

private def oneLine (s : String) : String := s.map fun c => if c == '\n' then ' ' else c

def statusText (s : State) : String :=
  let p := s.buf.cur
  s!"IDEIL  {s.doc.displayName}{if s.dirty then "*" else ""}  Ln {p.line + 1}, Col {p.col + 1}  " ++
    s!"| {s.engineLabel} | {s.kernelLabel} | {s.checkLabel}"

private def drawEditorRow (scr : Screen) (s : State) (r : Nat) : Screen := Id.run do
  let line := s.scrollLine + r
  if line ≥ s.buf.lineCount then return scr
  let mut scr := scr
  let cur := s.buf.cur
  let numStyle : Style := if line == cur.line then { bold := true } else { fg := Color.gray }
  scr := scr.putStr r 0 (padLeft (toString (line + 1)) (State.gutterWidth - 1)) numStyle
    (State.gutterWidth - 1)
  let diags := s.diagsOnLine line
  if h : 0 < diags.size then
    let d := diags[0]
    scr := scr.set r State.gutterWidth
      { ch := severityMarker d.severity, style := { fg := (severityStyle d.severity).fg, bold := true } }
  let w := s.textCols
  let chars := ((s.buf.getLine line).toList.drop s.scrollCol).take w
  let mut col := s.scrollCol
  let mut x := State.textLeft
  for ch in chars do
    let mut style : Style := {}
    -- most severe first, so the first covering diagnostic wins
    for d in diags do
      if d.covers line col then
        style := severityStyle d.severity
        break
    let ch := if ch.toNat < 0x20 || ch.toNat == 0x7f then ' ' else ch
    scr := scr.set r x { ch, style }
    col := col + 1
    x := x + 1
  return scr

/-- Split `line` into pieces of at most `w` codepoints, preferring to break at
spaces. Continuation pieces are indented by 4 spaces (as Lean indents long
hypotheses). -/
partial def wrapLine (w : Nat) (line : String) : Array String :=
  let w := max w 8
  let rec go (acc : Array String) (cs : List Char) (first : Bool) : Array String :=
    let ind := if first then [] else List.replicate 4 ' '
    let room := w - ind.length
    if cs.length ≤ room then acc.push (String.ofList (ind ++ cs)) else
    let head := cs.take room
    -- last space in the head, but not at its very start
    let cut := match (head.zipIdx.filter fun (c, i) => c == ' ' && i > 0).getLast? with
      | some (_, i) => i
      | none => room
    let piece := String.ofList (ind ++ cs.take cut)
    let rest := (cs.drop cut).dropWhile (· == ' ')
    if rest.isEmpty then acc.push piece else go (acc.push piece) rest false
  go #[] line.toList true

private def drawGoals (scr : Screen) (s : State) : Screen := Id.run do
  let left := s.editorCols
  let w := State.goalsWidth - 1
  let mut scr := scr
  for r in [0:s.editorRows] do
    scr := scr.set r left { ch := '|', style := { fg := Color.gray } }
  scr := scr.putStr 0 (left + 1) " Goals" { bold := true } w
  if s.goalsText.isEmpty then
    scr := scr.putStr 1 (left + 1) " (no goals)" { fg := Color.gray } w
  else
    let rows := s.goalsText.foldl (fun acc l => acc ++ wrapLine (w - 1) l) #[]
    for i in [0:min rows.size (s.editorRows - 1)] do
      scr := scr.putStr (i + 1) (left + 2) rows[i]! {} (w - 1)
  return scr

private def drawHelp (scr : Screen) (cols rows : Nat) : Screen := Id.run do
  let inner := helpLines.foldl (fun m l => max m l.length) 0 + 2
  let w := min (inner + 2) cols
  let h := min (helpLines.size + 2) rows
  let top := (rows - h) / 2
  let left := (cols - w) / 2
  let border : Style := { bold := true }
  let mut scr := scr
  for r in [0:h] do
    scr := scr.fill (top + r) left w Cell.blank
  let horiz := "+" ++ String.ofList (List.replicate (w - 2) '-') ++ "+"
  scr := scr.putStr top left horiz border
  scr := scr.putStr (top + h - 1) left horiz border
  for i in [0:h - 2] do
    scr := scr.set (top + 1 + i) left { ch := '|', style := border }
    scr := scr.set (top + 1 + i) (left + w - 1) { ch := '|', style := border }
    let st : Style := if i == 0 then { bold := true } else {}
    scr := scr.putStr (top + 1 + i) (left + 2) (helpLines.getD i "") st (w - 4)
  return scr

/-- Draw the whole UI for a terminal of `cols × rows`. -/
def render (s : State) (cols rows : Nat) : Screen := Id.run do
  let s := { s with cols, rows }
  let mut scr := Screen.blank cols rows
  if rows < 3 || cols < State.textLeft + 2 then
    return scr.putStr 0 0 "IDEIL: window too small"
  for r in [0:s.editorRows] do
    scr := drawEditorRow scr s r
  if s.goalsVisible then
    scr := drawGoals scr s
  scr := s.build.draw scr s.editorRows (s.build.height rows) cols
  -- message line
  let msgRow := rows - 2
  if !s.message.isEmpty then
    let st : Style := if s.mode == .confirmQuit then { fg := Color.yellow, bold := true } else {}
    scr := scr.putStr msgRow 0 (oneLine s.message) st
  else
    let cur := s.buf.cur
    let ds := s.diagsOnLine cur.line
    -- prefer the diagnostic under (or just before) the cursor, else the most
    -- severe one on the line
    let under (d : Diag) := d.covers cur.line cur.col || (cur.col > 0 && d.covers cur.line (cur.col - 1))
    let d? := ds.find? under <|> ds[0]?
    if let some d := d? then
      scr := scr.putStr msgRow 0 s!"{severityName d.severity}: {oneLine d.message}"
        { fg := (severityStyle d.severity).fg }
  -- status bar
  let bar : Style := { reverse := true }
  scr := scr.fill (rows - 1) 0 cols { ch := ' ', style := bar }
  scr := scr.putStr (rows - 1) 0 (statusText s) bar
  if s.mode == .help then
    scr := drawHelp scr cols rows
    return { scr with cursor := none }
  let p := s.buf.cur
  let cursor := (p.line - s.scrollLine, State.textLeft + p.col - s.scrollCol)
  return { scr with cursor := some cursor }

end Ideil.UI
