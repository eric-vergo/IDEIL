/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Cmd
import Ideil.UI.State.Record

/-!
# State accessors

The `State` accessors the rest of the UI is written against: the active document (`cur`, `buf`,
`doc`, scroll, anchor, diagnostics, goals text, read-only) and its setters, `ofDoc`, the dialog
overlay (`openDialog`, `dialog?`), the status-line message (`withMessage`, `say`, `addMessage`,
`clearMessage`), the selection, the gutter widths and the infoview preference.
-/

namespace Ideil.UI

open Ideil.Core

namespace State

/-- The math preview's default when the UI config does not say (on since QA-1:
`docs/decisions/WP6-F1-math-default.md`; `IDEIL_MATH_PREVIEW=off` turns it off for a run). -/
def mathPreviewDefault : Bool := true

/-- Round 4 M1: show a dialog (`Overlay.prompt`). -/
def openDialog (s : State) (d : Dialog) : State := { s with overlay := some (.prompt d) }

/-- Round 4 M1: the open dialog, if any. -/
def dialog? (s : State) : Option Dialog := match s.overlay with | some (.prompt d) => some d | _ => none

/-! ## Documents (WP2-C) -/

/-- The active document. -/
def cur (s : State) : EditorDoc := s.docs.getD s.active default
def modifyDoc (s : State) (f : EditorDoc → EditorDoc) : State :=
  { s with docs := s.docs.modify s.active f }
def buf (s : State) : Buffer := s.cur.buf
def undo (s : State) : Undo := s.cur.undo
def doc (s : State) : Document := s.cur.doc
def scrollLine (s : State) : Nat := s.cur.scrollLine
def scrollCol (s : State) : Nat := s.cur.scrollCol
def anchor (s : State) : Option Pos := s.cur.anchor
def diagnostics (s : State) : Array Diag := s.cur.diagnostics
def goalsText (s : State) : Array String := s.cur.goalsText
def overwriteArmed (s : State) : Bool := s.cur.overwriteArmed
def readOnly (s : State) : Bool := s.cur.readOnly
def setBuf (s : State) (b : Buffer) : State := s.modifyDoc fun d => { d with buf := b }
def setDoc (s : State) (doc : Document) : State := s.modifyDoc fun d => { d with doc }
def setScroll (s : State) (line col : Nat) : State :=
  s.modifyDoc fun d => { d with scrollLine := line, scrollCol := col }
def setScrollLine (s : State) (line : Nat) : State := s.modifyDoc fun d => { d with scrollLine := line }
def setAnchor (s : State) (a : Option Pos) : State := s.modifyDoc fun d => { d with anchor := a }
def setDiagnostics (s : State) (ds : Array Diag) : State :=
  s.modifyDoc fun d => { d with diagnostics := ds }
def setGoalsText (s : State) (g : Array String) : State := s.modifyDoc fun d => { d with goalsText := g }
def setOverwriteArmed (s : State) (b : Bool) : State :=
  s.modifyDoc fun d => { d with overwriteArmed := b }

/-- A state showing one document (tests and the shells). -/
def ofDoc (d : EditorDoc) (cols : Nat := 80) (rows : Nat := 24) : State :=
  { docs := #[d], cols, rows }

-- B2 begin: the status-line message (round 6 B2, B1 §1.8)
/-- `s` with the status-line message `m`. -/
def withMessage (s : State) (m : String) : State := { s with message := m }

/-- A reducer step that only sets the message (no commands). -/
def say (s : State) (m : String) : State × Array Cmd := (s.withMessage m, #[])

/-- `s` with the status-line message cleared. -/
def clearMessage (s : State) : State := { s with message := "" }

/-- Append `m` to the message line (`; ` between; an empty `m` changes nothing). -/
def addMessage (s : State) (m : String) : State :=
  if m.isEmpty then s else s.withMessage (if s.message.isEmpty then m else s!"{s.message}; {m}")
-- B2 end

/-- The selection as an ordered half-open range, when it is not empty. -/
def selection? (s : State) : Option (Pos × Pos) :=
  match s.anchor with
  | some a =>
    let (x, y) := s.buf.ordered a s.buf.cur
    if x == y then none else some (x, y)
  | none => none

/-- Width of the line-number gutter (number + space) under 1000 lines (`Layout.gutterWidthFor`). -/
def gutterWidth : Nat := Layout.gutterWidth
/-- Gutter plus the 1-column diagnostic marker. -/
def textLeft : Nat := Layout.gutterCols

/-- Open documents (one until multi-document support, WP-C). The tab bar shows from 2. -/
def docCount (s : State) : Nat := s.docs.size

/-- The goals pane / infoview is requested (a projection of `prefs.infoview`). -/
def showGoals (s : State) : Bool := s.prefs.infoview
def setShowGoals (s : State) (b : Bool) : State := { s with prefs := { s.prefs with infoview := b } }

end State

end Ideil.UI
