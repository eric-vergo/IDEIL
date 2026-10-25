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
  "Enter / Tab          new line / two spaces",
  "Backspace/Delete     delete",
  "Ctrl-S               save",
  "Ctrl-Q               quit",
  "Ctrl-Z / Ctrl-Y      undo / redo",
  "Ctrl-G               toggle goals pane",
  "Ctrl-L / Ctrl-R      redraw / restart the engine",
  "Ctrl-B               lake build (project root)",
  "Ctrl-E / F8          next build error",
  "F1 / Ctrl-H          toggle this help",
  "",
  "E / W / I            error / warning / info on the line",
  "engine ✓ / ⟳ / ✗     idle / checking / failed",
  "kernel / check       who type-checks; re-check on save",
  "",
  "Esc closes this help"]

/-- Help for windows too small for `helpLines` (QA1-17): no blank lines, two
keys per row, and the way out in the title. -/
def helpLinesCompact : Array String := #[
  "IDEIL keys (Esc closes)",
  "Arrows Home End PgUp PgDn",
  "Ctrl-Home/End  file start/end",
  "Ctrl-S save    Ctrl-Q quit",
  "Ctrl-Z undo    Ctrl-Y redo",
  "Ctrl-L redraw  Ctrl-G goals",
  "Ctrl-R restart the engine",
  "Ctrl-B build   Ctrl-E next err",
  "F1 / Ctrl-H    toggle help"]

private def padLeft (s : String) (n : Nat) : String :=
  String.ofList (List.replicate (n - s.length) ' ') ++ s

private def oneLine (s : String) : String := s.map fun c => if c == '\n' then ' ' else c

/-- Keep the last `w` codepoints of a path, marking the cut with `…` and
preferring to cut at a `/` (`…/Analysis/Normed.lean`). -/
def shortenPath (p : String) (w : Nat) : String :=
  if p.length ≤ w then p else
  let keep := (p.toList.drop (p.length - (w - 1)))
  -- cut at the first `/` of the kept tail, unless that leaves too little
  let atSlash := keep.dropWhile (· != '/')
  let tail := if atSlash.length ≥ 8 || atSlash.length * 2 ≥ keep.length then atSlash else keep
  "…" ++ String.ofList tail

/-- The check label without its details: `check: declined: use of sorryAx` becomes
`check: declined`, `check: con-leche ✓ 1279 (452 ms)` becomes `check: con-leche ✓` (QA2-01). -/
def compactCheck (l : String) : String :=
  match l.splitOn ": " with
  | k :: v :: _ :: _ => s!"{k}: {v}"
  | _ => match l.splitOn " (" with
    | a :: _ :: _ => (a.splitOn " ").take 3 |> " ".intercalate
    | _ => l

/-- Status bar. The path is shortened (from the left) so the cursor position and
the engine, kernel and check labels always fit (QA1-08); `F1 help` is appended
when there is room. -/
def statusText (s : State) : String :=
  let p := s.buf.cur
  let dirty := if s.dirty then "*" else ""
  let mid := s!"  Ln {p.line + 1}, Col {p.col + 1}  "
  let right := s!"| {s.engineLabel} | {s.kernelLabel} | {s.checkLabel}"
  -- a long check verdict (`check: declined: <reason>`) is cut to its verdict when the bar
  -- would overflow; the full text goes to the message line when it arrives (QA2-01)
  let right := if ("IDEIL  ".length + dirty.length + mid.length + right.length + 16 ≤ s.cols) then right
    else s!"| {s.engineLabel} | {s.kernelLabel} | {compactCheck s.checkLabel}"
  let fixed := "IDEIL  ".length + dirty.length + mid.length + right.length
  -- keep up to 15 characters of the file name; a too-narrow window cuts the labels instead
  let base := (System.FilePath.mk s.doc.displayName).fileName.getD s.doc.displayName
  let name := shortenPath s.doc.displayName (max (s.cols - fixed) (min (base.length + 1) 16))
  let base := s!"IDEIL  {name}{dirty}{mid}{right}"
  let help := " | F1 help"
  if base.length + help.length ≤ s.cols then base ++ help else base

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
  -- keep the status bar visible
  let rows := rows - 1
  let width (ls : Array String) := ls.foldl (fun m l => max m l.length) 0 + 4
  let helpLines := if helpLines.size + 2 ≤ rows && width helpLines ≤ cols then helpLines
    else helpLinesCompact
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

/-- Rows the message may take (the bottom one is the message line). -/
def maxMessageRows : Nat := 3

/-- Message-line text colour: a brighter red than the underline, for contrast
on dark backgrounds (usability item 9). -/
def messageFg : Severity → Color
  | .error => .bright 1
  | sev => (severityStyle sev).fg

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
  -- message line: a transient message, else the diagnostic at the cursor
  let msgRow := rows - 2
  let msg? : Option (String × Style) :=
    if !s.message.isEmpty then
      some (oneLine s.message,
        if s.mode == .confirmQuit then { fg := Color.yellow, bold := true } else {})
    else
      let cur := s.buf.cur
      let ds := s.diagsOnLine cur.line
      -- prefer the diagnostic under (or just before) the cursor, else the most
      -- severe one on the line
      let under (d : Diag) := d.covers cur.line cur.col || (cur.col > 0 && d.covers cur.line (cur.col - 1))
      (ds.find? under <|> ds[0]?).map fun (d : Diag) =>
        (s!"{severityName d.severity}: {oneLine d.message}", ({ fg := messageFg d.severity } : Style))
  -- nothing to say and no room for `| F1 help` in the status bar: a dim hint on the right of
  -- the message line, so help is discoverable at 80 columns (QA2-03)
  if msg?.isNone && s.mode == .normal && !(statusText s).endsWith "F1 help" && cols ≥ 20 then
    scr := scr.putStr msgRow (cols - 8) "F1 help" { fg := Color.gray }
  if let some (text, st) := msg? then
    -- a long message wraps onto up to 3 rows, growing upwards over the editor
    -- but never over the cursor's row (QA1-09)
    let pieces := wrapLine cols text
    let curRow := s.buf.cur.line - s.scrollLine
    let n := max 1 (min (min pieces.size maxMessageRows) (s.editorRows - curRow))
    for i in [0:n] do
      let row := msgRow + 1 + i - n
      scr := scr.fill row 0 cols Cell.blank
      scr := scr.putStr row 0 (pieces.getD i "") st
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
