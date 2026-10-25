import Ideil.UI.State
import Ideil.Term.Input

/-!
# Reducer

`update` is pure: it maps an event to a new state plus commands for the IO
shell (`Ideil.UI.App`). It can be tested without a terminal. `updateKey` is the
key-only core (and what the older tests drive).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

def quitPrompt : String := "Unsaved changes. Ctrl-Q again to quit, Esc to cancel"

namespace State

/-- Apply an edit, recording an undo snapshot and marking the document dirty.
An edit that leaves the text unchanged (e.g. Delete at end of file) only moves the
cursor. The comparison is cheap: unchanged lines share pointers. -/
def edit (s : State) (f : Buffer → Buffer) : State × Array Cmd :=
  let b := f s.buf
  if b.lines == s.buf.lines then ({ s with buf := b }, #[]) else
  let o := s.buf.cur
  let delta : Int := Int.ofNat b.lineCount - Int.ofNat s.buf.lineCount
  let lenDelta : Int := Int.ofNat (b.getLine o.line).length - Int.ofNat (s.buf.getLine o.line).length
  let diagnostics := shiftDiags s.diagnostics o b.cur delta lenDelta
  ({ s with buf := b, undo := s.undo.record s.buf b.cur, doc := { s.doc with dirty := true },
            diagnostics },
   #[.docChanged])

def move (s : State) (f : Buffer → Buffer) : State × Array Cmd :=
  ({ s with buf := f s.buf }, #[])

/-- Normalise pasted line endings to `\n`. -/
def normalizePaste (t : String) : String :=
  (t.replace "\r\n" "\n").replace "\r" "\n"

def doUndo (s : State) : State × Array Cmd :=
  match s.undo.undo s.buf with
  | some (u, b) => ({ s with buf := b, undo := u, doc := { s.doc with dirty := true } }, #[.docChanged])
  | none => ({ s with message := "Nothing to undo" }, #[])

def doRedo (s : State) : State × Array Cmd :=
  match s.undo.redo s.buf with
  | some (u, b) => ({ s with buf := b, undo := u, doc := { s.doc with dirty := true } }, #[.docChanged])
  | none => ({ s with message := "Nothing to redo" }, #[])

/-- Ctrl-E / F8: select the next build error; move there when it is in the open
file, otherwise name its `file:line:col` (WP-05). -/
def nextBuildError (s : State) : State × Array Cmd :=
  let b := { s.build with visible := true }
  match b.nextEntry with
  | none =>
    let msg := if b.data.lines.isEmpty then "No build output (Ctrl-B builds)" else "No build errors"
    ({ s with build := b, message := msg }, #[])
  | some i =>
    let e := b.data.entries[i]!
    let b := { b with sel := some i }
    let n := b.data.entries.size
    if e.inOpenFile then
      ({ s with build := b, buf := s.buf.setCursor ⟨e.line - 1, e.col⟩,
                message := s!"build {i + 1}/{n}: {e.label}" }, #[])
    else
      ({ s with build := b, message := s!"build {i + 1}/{n}: {e.label} (not the open file)" }, #[])

/-- Keys in normal mode. -/
def normalKey (s : State) (k : Key) : State × Array Cmd :=
  let page := max s.editorRows 1
  match k with
  | .char c => s.edit (·.insertChar c)
  | .enter => s.edit (·.insertNewline)
  | .tab => s.edit (·.insertInline "  ")
  | .backspace => s.edit (·.backspace)
  | .delete => s.edit (·.delete)
  | .paste t => s.edit (·.insertText (normalizePaste t))
  | .left => s.move (·.moveLeft)
  | .right => s.move (·.moveRight)
  | .up => s.move (·.moveUp)
  | .down => s.move (·.moveDown)
  | .home => s.move (·.moveHome)
  | .endKey => s.move (·.moveEnd)
  | .pageUp => s.move (·.pageUp page)
  | .pageDown => s.move (·.pageDown page)
  | .ctrlHome => s.move (·.moveDocStart)
  | .ctrlEnd => s.move (·.moveDocEnd)
  | .ctrl 's' => (s, #[.save])
  | .ctrl 'q' =>
    if s.dirty then ({ s with mode := .confirmQuit, message := quitPrompt }, #[])
    else (s, #[.quit])
  | .ctrl 'z' => s.doUndo
  | .ctrl 'y' => s.doRedo
  | .ctrl 'l' => (s, #[.redraw])
  | .ctrl 'r' => ({ s with message := "Restarting engine" }, #[.restartEngine])
  | .ctrl 'g' =>
    let s' := { s with showGoals := !s.showGoals }
    let message := if s'.showGoals && !s'.goalsVisible then
      s!"Goals pane needs a window at least {State.goalsMinCols} columns wide (now {s.cols})"
      else ""
    ({ s' with message }, #[.redraw])
  | .ctrl 'h' | .fn 1 => ({ s with mode := .help }, #[])
  | .ctrl 'b' => ({ s with message := "Building (lake build)" }, #[.build])
  | .ctrl 'e' | .fn 8 => s.nextBuildError
  | .esc =>
    if s.build.visible then ({ s with message := "", build := { s.build with visible := false } }, #[])
    else ({ s with message := "" }, #[])
  | _ => (s, #[])

/-- The key reducer. Clears the transient message on every key, then dispatches on mode. -/
def updateKey (s : State) (k : Key) : State × Array Cmd :=
  -- a pending "overwrite?" only survives an immediate second Ctrl-S
  let s := if k == .ctrl 's' then s else { s with overwriteArmed := false }
  let (s', cmds) := match s.mode with
    | .confirmQuit =>
      match k with
      | .ctrl 'q' => (s, #[Cmd.quit])
      | .esc => ({ s with mode := .normal, message := "" }, #[])
      | _ => normalKey { s with mode := .normal, message := "" } k
    | .help =>
      match k with
      | .esc | .fn 1 | .ctrl 'h' => ({ s with mode := .normal }, #[])
      | .ctrl 'q' => normalKey { s with mode := .normal } k
      | _ => (s, #[])
    | .normal => normalKey { s with message := "" } k
  (s'.ensureVisible, cmds)

/-- The reducer on events. Keys go through `updateKey` (modifiers that no binding uses
yet are dropped, so the terminal behaves as before: Alt+key is Esc then the key,
Shift-Tab does nothing); `.closeRequest` is Ctrl-Q (confirm when dirty); `.resize`
is `State.resize`; `.tick` only records the clock. Mouse, focus and app messages
have no handler yet. -/
def update (s : State) (e : Event) : State × Array Cmd :=
  match e with
  | .key .tab m => if m.shift then (s, #[]) else s.updateKey .tab
  | .key k m =>
    let k' := (Event.key k m).toKey?.getD k
    if m.alt && (match k with | .char _ => true | _ => false) then
      let (s1, c1) := s.updateKey .esc
      let (s2, c2) := s1.updateKey k'
      (s2, c1 ++ c2)
    else s.updateKey k'
  | .closeRequest => s.updateKey (.ctrl 'q')
  | .resize cols rows => (s.resize cols rows, #[.redraw])
  | .tick now => ({ s with nowMs := now }, #[])
  | .mouse _ | .focus _ | .app _ => (s, #[])

/-- Called by the shell after a successful save. -/
def markSaved (s : State) (doc : Document) : State :=
  let n := s.buf.lineCount
  { s with doc, overwriteArmed := false,
           message := s!"Saved {doc.displayName} ({n} line{if n == 1 then "" else "s"})" }

def changedOnDiskMessage : String :=
  "File changed on disk since it was opened. Ctrl-S again overwrites it; Ctrl-Q, then reopen, reloads"

end State

export State (update updateKey)

end Ideil.UI
