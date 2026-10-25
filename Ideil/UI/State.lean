import Ideil.Core.Buffer
import Ideil.Core.Undo
import Ideil.Core.Document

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

/-- What the reducer asks the IO shell to do. -/
inductive Cmd where
  | save
  | quit
  /-- Repaint the whole terminal (Ctrl-L, resize). -/
  | redraw
  /-- The buffer text changed; the engine should re-check it. -/
  | docChanged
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
deriving Inhabited

namespace State

/-- Width of the line-number gutter (number + space). -/
def gutterWidth : Nat := 5
/-- Gutter plus the 1-column diagnostic marker. -/
def textLeft : Nat := gutterWidth + 1
/-- Width of the goals pane including its left border. -/
def goalsWidth : Nat := 40

/-- Rows for buffer text (minus message line and status bar). -/
def editorRows (s : State) : Nat := s.rows - 2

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

def resize (s : State) (cols rows : Nat) : State :=
  ensureVisible { s with cols, rows }

/-- Merge an engine update into the state. -/
def applyEngineUpdate (s : State) (u : EngineUpdate) : State :=
  { s with
    engineLabel := u.engineLabel.getD s.engineLabel
    kernelLabel := u.kernelLabel.getD s.kernelLabel
    checkLabel := u.checkLabel.getD s.checkLabel
    diagnostics := u.diagnostics.getD s.diagnostics
    goalsText := u.goalsText.getD s.goalsText }

/-- Diagnostics touching buffer line `l`, most severe first. -/
def diagsOnLine (s : State) (l : Nat) : Array Diag :=
  let ds := s.diagnostics.filter fun d => d.start.line ≤ l && l ≤ d.stop.line
  let rank : Severity → Nat := fun | .error => 0 | .warning => 1 | .info => 2
  ds.qsort fun a b => rank a.severity < rank b.severity

end State

end Ideil.UI
