/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
-/
import Ideil.UI.RunEdit
import Ideil.UI.RunDisk
import Ideil.UI.RunBackup

/-!
# Editor history with exact physical boundaries
-/

namespace LeanTests.PhysicalHistory

open Ideil.Core Ideil.UI

private def loaded (text : String) : State :=
  let x := Document.decode text
  let d : EditorDoc := { buf := x.buf, doc := x.doc "a.lean" "a.lean" }
  (State.ofDoc (d.readText text)).withUids

private def matchesText (s : State) (text : String) (dirty : Bool) : Bool :=
  let d := s.cur
  d.layout.payload.toOption == some text && d.layout.lines == d.buf.lines &&
    d.layout.finalNewline == d.doc.finalNewline && d.doc.dirty == dirty &&
    d.savedTab.any fun t => decide (t.key = d.fileKey) && t.byteDirty == dirty

private def paired (s : State) (original changed : String) : Bool :=
  matchesText s changed true && matchesText s.doUndo.1 original false &&
    matchesText s.doUndo.1.doRedo.1 changed true

private def moveAndSave : Bool := Id.run do
  let text := "a\ra\na\r\n"
  let moved := "a\na\ra\r\n"
  let s := loaded text
  let some (m, _) := RunEdit.handle .moveLineDown s | return false
  if !paired m text moved || m.buf.lines != s.buf.lines then return false
  let some tab := m.cur.savedTab | return false
  let .ok request := tab.freeze | return false
  let saved := (tab.step (.start request)).step (.finish tab.key request.serial true)
  let ack := m.modifyDoc (·.installTab saved)
  let undo := ack.doUndo.1
  let branch := (undo.plainKey (.char 'x')).1
  return matchesText undo text true && matchesText undo.doRedo.1 moved false &&
    branch.undo.future.isEmpty && branch.doc.dirty

/-- Check actual key, command, recovery, reload and history transitions. -/
def faults (_ : Unit) : Array String := Id.run do
  let mut bad := #[]
  let text := "a\rb\r\nc\n"
  let s := loaded text
  if !moveAndSave then bad := bad.push "move identical lines, save, undo, redo and branch"
  let typed := ((s.plainKey (.char 'x')).1.plainKey (.char 'y')).1
  if !paired typed text ("xy" ++ text) then bad := bad.push "grouped typing"
  let pasted := (s.plainKey (.paste "α\nβ\rγ\r\n")).1
  if !paired pasted text ("α\r\nβ\r\nγ\r\n" ++ text) then
    bad := bad.push "a paste takes the preferred line end, whatever breaks it has"
  let lf := (RunEol.setEol s false).1
  if (lf.plainKey (.paste "α\rβ\r\n")).1.cur.layout.separators.values.any (· != .lf) then
    bad := bad.push "a terminal's paste puts a carriage return into a tab with line feeds"
  let selected := (s.setBuf (s.buf.setCursor ⟨1, 0⟩)).setAnchor (some ⟨0, 1⟩)
  let replaced := (selected.plainKey (.paste "\n")).1
  if !paired replaced text "a\r\nb\r\nc\n" then
    bad := bad.push "boundary-only replacement"
  let joined := ((s.setBuf (s.buf.setCursor ⟨1, 0⟩)).plainKey .backspace).1
  if !paired joined text "ab\r\nc\n" then bad := bad.push "backspace"
  let split := ((s.setBuf (s.buf.setCursor ⟨0, 1⟩)).plainKey .enter).1
  if !paired split text "a\r\n\rb\r\nc\n" then bad := bad.push "preferred Enter"
  let converted := (RunEol.setEol s true).1
  if !paired converted text "a\r\nb\r\nc\r\n" then bad := bad.push "same preference conversion"
  let recovered := (s.restoreRecovery s.doc.path (some "a\nb\rc")).1
  if !paired recovered text "a\nb\rc" then bad := bad.push "recovery and final newline"
  let batch := s.editRanges #[⟨⟨0, 0⟩, ⟨0, 0⟩, "x\n"⟩, ⟨⟨2, 1⟩, ⟨2, 1⟩, "y\r\n"⟩] none
  if !paired batch.1 text "x\r\na\rb\r\ncy\r\n\n" then bad := bad.push "bottom-up ranges"
  let reload := (RunDisk.reloadDoc typed.cur s.doc s.buf).readText text
  if reload.incarnation == typed.cur.incarnation || !reload.undo.past.isEmpty ||
      (RunDisk.goneDoc reload).savedTab.isSome ||
      (RunDisk.failedDoc reload .absent "unreadable").savedTab.isSome then
    bad := bad.push "reload and failed reads"
  return bad

end LeanTests.PhysicalHistory
