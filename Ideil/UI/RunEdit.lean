/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Reduce
import Ideil.Edit.Comment
import Ideil.Edit.Words
import Ideil.Edit.LineOps

/-!
# Editing command handlers

The command handler of the editing operations of `Ideil.Edit`, on the editor's `State`:
`RunEdit.handle` implements toggle comment, duplicate line (copy line down) and copy line up,
move line up/down, indent / outdent line, delete word left/right and the abbreviation toggle. It
sits before `RunCore.handle` in
`Command.handlers` (`Ideil/UI/Run.lean`), so its `deleteWordLeft/Right` take precedence.
Line operations keep the selection (mapped along with the text) and are one undo step each.
-/

namespace Ideil.UI.RunEdit

open Ideil.Core Ideil.Edit

/-- The lines a line operation works on: those the selection touches, or the cursor line. -/
def targetLines (s : State) : Nat × Nat :=
  match s.selection? with
  | some (a, c) => LineOps.selLines a c
  | none => (s.buf.cur.line, s.buf.cur.line)

/-- Apply a line operation as one undo step, mapping the selection anchor with the text. A
`none` result (moving the first line up) does nothing. -/
def lineEdit (s : State) (f : Buffer → Nat → Nat → Option (Buffer × (Pos → Pos))) :
    State × Array Cmd :=
  let (lo, hi) := targetLines s
  match f s.buf lo hi with
  | none => (s, #[])
  | some (b, mv) =>
    let anchor := s.anchor.map mv
    let (s', cs) := s.edit (fun _ => b) .other
    (if s'.buf.lines == b.lines then s'.setAnchor anchor else s', cs)

/-- Delete the selection, or apply the word deletion `f` (own undo step). -/
def deleteWord (s : State) (f : Buffer → Buffer) : State × Array Cmd :=
  match s.selection? with
  | some (a, c) => s.edit (·.deleteRange a c) .other
  | none => s.edit f .other

/-- The editing commands; `none` for the others. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .toggleComment =>  -- the file's own line comment
    match s.cur.lang.commentPrefix with
    | some pfx => some (lineEdit s fun b lo hi => some (Comment.toggleComment b lo hi pfx))
    | none => some (s.say s!"Toggle Line Comment: {s.cur.lang.name} files have no line comments")
  | .duplicateLine => some (lineEdit s fun b lo hi => some (LineOps.duplicateLines b lo hi))
  | .copyLineUp => some (lineEdit s fun b lo hi => some (LineOps.copyLinesUp b lo hi))
  | .indentLines => some (lineEdit s fun b lo hi => some (LineOps.indentLines b lo hi))
  | .outdentLines => some (lineEdit s fun b lo hi => some (LineOps.outdentLines b lo hi))
  | .moveLineUp => some (lineEdit s LineOps.moveLinesUp)
  | .moveLineDown => some (lineEdit s LineOps.moveLinesDown)
  | .deleteWordLeft => some (deleteWord s Words.deleteWordLeft)
  | .deleteWordRight => some (deleteWord s Words.deleteWordRight)
  | .toggleAbbrev =>
    let enabled := !s.abbrevEnabled
    let word := if enabled then "on" else "off"
    let s1 := s.setAbbrev none
    some ({ s1 with abbrevEnabled := enabled, message := "Unicode abbreviations " ++ word }, #[])
  | _ => none

end Ideil.UI.RunEdit
