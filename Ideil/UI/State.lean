import Ideil.Core.Buffer
import Ideil.Core.Undo
import Ideil.Core.Document
import Ideil.UI.BuildPanel
import Ideil.UI.AppMsg
import Ideil.Term.Input

/-!
# Editor state

Pure state of the editor UI. The engine fields (`engineLabel`, `kernelLabel`,
`checkLabel`, `diagnostics`, `goalsText`) are owned by the engine integration
(WP-03), which feeds them in via `State.applyEngineUpdate`.
-/

namespace Ideil.UI

open Ideil.Core

inductive Severity where
  | error | warning | info
deriving Repr, BEq, Inhabited

/-- A diagnostic over the half-open range `[start, stop)` (0-based line, codepoint col). -/
structure Diag where
  start : Pos
  stop : Pos
  severity : Severity
  message : String
deriving Repr, BEq, Inhabited

/-- Asynchronous shell jobs (`Cmd.io`); answers come back as `Event.app`.
Nothing produces them yet (WP-A defines the vocabulary; the shell ignores them). -/
inductive AppJob where
  | listDir (path : System.FilePath)
  | scanWorkspace (root : System.FilePath)
  | writeRecovery
  | removeRecovery
  | setFontSize (px : Nat)
  | rename (pos : Pos) (name : String)
deriving Repr, BEq, Inhabited

/-- What the reducer asks the IO shell to do. -/
inductive Cmd where
  | save
  | quit
  /-- Repaint the whole terminal (Ctrl-L, resize). -/
  | redraw
  /-- The buffer text changed; the engine should re-check it. -/
  | docChanged
  /-- Ctrl-R: restart the engine (WP-03). -/
  | restartEngine
  /-- Ctrl-B: run `lake build` in the workspace root (WP-05). -/
  | build
  /-- Put text on the platform clipboard (TUI: OSC 52). -/
  | setClipboard (text : String)
  /-- Ask the shell for the platform clipboard; it comes back as a `.paste` key. -/
  | requestPaste
  /-- Window / terminal title (TUI: OSC 2). -/
  | setTitle (title : String)
  /-- An asynchronous shell job. -/
  | io (job : AppJob)
deriving Repr, BEq, Inhabited

inductive Mode where
  | normal
  /-- Ctrl-Q pressed with unsaved changes; waiting for a second Ctrl-Q or Esc. -/
  | confirmQuit
  | help
deriving Repr, BEq, Inhabited

/-- Partial update from the engine; `none` fields are left unchanged. -/
structure EngineUpdate where
  engineLabel : Option String := none
  kernelLabel : Option String := none
  checkLabel : Option String := none
  diagnostics : Option (Array Diag) := none
  goalsText : Option (Array String) := none
  /-- Transient message for the message line (engine errors). -/
  message : Option String := none
  /-- Build output (WP-05); shows the build panel. -/
  build : Option BuildData := none
deriving Inhabited

structure State where
  buf : Buffer := {}
  undo : Undo := {}
  doc : Document := { path := "untitled.lean" }
  /-- Terminal size; the reducer needs it for paging and scrolling. -/
  cols : Nat := 80
  rows : Nat := 24
  /-- First buffer line / codepoint column shown in the editor area. -/
  scrollLine : Nat := 0
  scrollCol : Nat := 0
  mode : Mode := .normal
  /-- Transient message for the message line (overrides the diagnostic). -/
  message : String := ""
  showGoals : Bool := false
  goalsText : Array String := #[]
  diagnostics : Array Diag := #[]
  engineLabel : String := "engine: off"
  kernelLabel : String := "kernel: -"
  checkLabel : String := "check: -"
  /-- Bottom build pane (WP-05). -/
  build : BuildPanel := {}
  /-- The last Ctrl-S found the file changed on disk; the next Ctrl-S overwrites it. -/
  overwriteArmed : Bool := false
  /-- Shell clock (`Event.tick`), in ms. -/
  nowMs : Nat := 0
deriving Inhabited

namespace State

/-- Width of the line-number gutter (number + space). -/
def gutterWidth : Nat := 5
/-- Gutter plus the 1-column diagnostic marker. -/
def textLeft : Nat := gutterWidth + 1
/-- Width of the goals pane including its left border. -/
def goalsWidth : Nat := 40

/-- Rows for buffer text (minus message line, status bar and build panel). -/
def editorRows (s : State) : Nat := s.rows - 2 - s.build.height s.rows

/-- Columns of the editor area, including gutter. -/
def editorCols (s : State) : Nat :=
  if s.showGoals && s.cols > goalsWidth + textLeft + 10 then s.cols - goalsWidth else s.cols

/-- Whether the goals pane is actually drawn (needs enough width). -/
def goalsVisible (s : State) : Bool := s.editorCols < s.cols

def textCols (s : State) : Nat := s.editorCols - textLeft

def dirty (s : State) : Bool := s.doc.dirty

/-- Scroll so the cursor is visible. -/
def ensureVisible (s : State) : State :=
  let p := s.buf.cur
  let h := max s.editorRows 1
  let w := max s.textCols 1
  let sl := if p.line < s.scrollLine then p.line
    else if p.line ≥ s.scrollLine + h then p.line + 1 - h else s.scrollLine
  let sc := if p.col < s.scrollCol then p.col
    else if p.col ≥ s.scrollCol + w then p.col + 1 - w else s.scrollCol
  { s with scrollLine := sl, scrollCol := sc }

/-- Narrowest terminal that shows the goals pane. -/
def goalsMinCols : Nat := goalsWidth + textLeft + 11

/-- A resize recomputes the horizontal scroll from column 0, so text that fits
after the window grew is shown from its start (QA1-11). -/
def resize (s : State) (cols rows : Nat) : State :=
  ensureVisible { s with cols, rows, scrollCol := 0 }

/-- Merge an engine update into the state. -/
def applyEngineUpdate (s : State) (u : EngineUpdate) : State :=
  -- a new negative verdict after a save replaces "Saved …" with its full text: the status
  -- bar may only have room for `check: declined` (QA2-01). Not otherwise: the message row
  -- also shows the diagnostic under the cursor, which a late verdict must not hide.
  let verdict := match u.checkLabel with
    | some l => if l != s.checkLabel && u.message.isNone && s.message.startsWith "Saved " &&
        ["check: declined", "check: rejected", "check: invalid"].any (fun (p : String) => l.startsWith p) then some l else none
    | none => none
  let s := match verdict with | some l => { s with message := l } | none => s
  { s with
    engineLabel := u.engineLabel.getD s.engineLabel
    kernelLabel := u.kernelLabel.getD s.kernelLabel
    checkLabel := u.checkLabel.getD s.checkLabel
    diagnostics := u.diagnostics.getD s.diagnostics
    goalsText := u.goalsText.getD s.goalsText
    message := u.message.getD s.message
    build := match u.build with
      | some d =>
        -- a new run (fewer lines than before) clears the jump selection
        let sel := if d.lines.size < s.build.data.lines.size then none else s.build.sel
        { data := d, visible := true, sel }
      | none => s.build }
  |> fun s' => if u.build.isSome then s'.ensureVisible else s'

/-- Last line a diagnostic visibly touches: a range ending at column 0 of a
later line does not cover that line. -/
def _root_.Ideil.UI.Diag.lastLine (d : Diag) : Nat :=
  if d.stop.col == 0 && d.stop.line > d.start.line then d.stop.line - 1 else d.stop.line

/-- Diagnostics touching buffer line `l`, most severe first. -/
def diagsOnLine (s : State) (l : Nat) : Array Diag :=
  let ds := s.diagnostics.filter fun d => d.start.line ≤ l && l ≤ d.lastLine
  let rank : Severity → Nat := fun | .error => 0 | .warning => 1 | .info => 2
  ds.qsort fun a b => rank a.severity < rank b.severity

/--
Keep stale diagnostics aligned while the engine catches up. An edit moved the
cursor from `o` to `n`, changed the line count by `delta` (at most one line is
removed per edit: Backspace/Delete join two lines), and, when `delta = 0`,
changed the length of line `o.line` by `lenDelta`. Positions after the edit
point move with their text.
-/
def mapPos (o n : Pos) (delta lenDelta : Int) (p : Pos) : Pos :=
  let add (x : Nat) (d : Int) : Nat := (Int.ofNat x + d).toNat
  if delta > 0 then
    -- text inserted at `o`; the rest of `o`'s line now ends up on `n.line`
    if p.line == o.line && p.col ≥ o.col then ⟨n.line, p.col - o.col + n.col⟩
    else if p.line > o.line then { p with line := add p.line delta }
    else p
  else if delta < 0 then
    -- line `j` was joined onto the end of line `n.line` (at column `n.col`)
    let j := if n.line < o.line then o.line else o.line + 1
    if p.line == j then ⟨n.line, n.col + p.col - (if j == o.line then o.col else 0)⟩
    else if p.line > j then { p with line := add p.line delta }
    else p
  else if p.line != o.line || lenDelta == 0 then p
  else if lenDelta > 0 then
    if p.col ≥ o.col then { p with col := add p.col lenDelta } else p
  else
    if p.col ≥ n.col + lenDelta.natAbs then { p with col := add p.col lenDelta } else p

def shiftDiags (ds : Array Diag) (o n : Pos) (delta lenDelta : Int) : Array Diag :=
  if delta == 0 && lenDelta == 0 then ds else
  let mv := mapPos o n delta lenDelta
  ds.map fun d => { d with start := mv d.start, stop := mv d.stop }

end State

end Ideil.UI
