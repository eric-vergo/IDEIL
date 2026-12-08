/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Reduce

/-!
# Change End of Line Sequence

A document has one end-of-line sequence, LF or CRLF (`Ideil.Core.Document.crlf`), as in VS Code.
The status bar shows it (`LF`, `CRLF`). `Command.changeEol` (the palette, a click on that item of
the status bar) opens a quick pick of the two sequences, with the sequence of the tab marked
`current`. The action of a row is `Command.setEol crlf` (`withEol`):

* the tab's sequence becomes `crlf`, and the next save writes every line end with it;
* the tab has a change to save when its sequence is not the sequence of its file
  (`Document.savedCrlf`), and is clean again when the sequence of its file is chosen again and its
  lines are the saved lines;
* the lines of the buffer do not change: the buffer holds `\n` line ends whatever the sequence.

The change is not an undo step. A tab that is not a text tab, and a read-only tab, refuse it.
-/

namespace Ideil.UI

open Ideil.Core

namespace RunEol

/-- The name of a sequence as the status bar and the pick show it. -/
def name (crlf : Bool) : String := if crlf then "CRLF" else "LF"

/-- The rows of the pick: LF and CRLF, with the sequence of the active tab marked `current`. -/
def items (s : State) : Array PickItem :=
  #[false, true].map fun c =>
    { label := name c, detail := if c == s.doc.crlf then "current" else "",
      action := .command (.setEol c) }

/-- `s` with the pick of the sequences open, its selection on the sequence of the tab. -/
def openPick (s : State) : State :=
  let q := ({ mode := .symbols, symbols := items s, gui := s.isGui,
              titleOverride? := some "Select End of Line Sequence (Enter applies, Esc closes)" } :
              QuickPickState).refresh
  let q := { q with sel := (q.filtered.findIdx? fun (i, _) =>
    (q.items[i]?.map (·.detail)) == some "current").getD 0 }
  { s with overlay := some (.quickPick q) }

/-- `d` with the end-of-line sequence `crlf`. Its dirty mark is set when the sequence is not that of
its file (`Document.savedCrlf`), its lines are not the saved lines, or Lean reads its file as a
different text (`Document.unsaved`), and cleared otherwise. The
saved lines are recorded first when the document was clean (as `State.dirtyAfter` does), so a later
edit compares with them. -/
def withEol (d : EditorDoc) (crlf : Bool) : EditorDoc :=
  let saved := if d.doc.dirty then d.savedLines else some d.buf.lines
  let linesChanged := match saved with
    | some sv => !sameLines sv d.buf.lines
    | none => true
  let doc := { d.doc with crlf }
  { d with doc := { doc with dirty := doc.unsaved linesChanged }, savedLines := saved }

/-- Sets the end-of-line sequence of the active tab (`withEol`). It refuses a tab that is not a text
tab and a read-only tab. The message names the sequence. -/
def setEol (s : State) (crlf : Bool) : State × Array Cmd :=
  if !(s.cur.kind matches .text) then s.say "Not a text tab" else
  if s.readOnly then s.say State.readOnlyMessage else
  if s.doc.crlf == crlf then s.say s!"End of line: {name crlf}" else
  (s.modifyDoc (withEol · crlf) |>.withMessage s!"End of line: {name crlf}", #[.docChanged])

/-- Change End of Line Sequence and the `setEol` rows of its pick. The value is `none` for the other
commands. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .changeEol =>
    if !(s.cur.kind matches .text) then some (s.say "Not a text tab") else some (openPick s, #[])
  | .setEol crlf => some (setEol s crlf)
  | _ => none

end RunEol

end Ideil.UI
