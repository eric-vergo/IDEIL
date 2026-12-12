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
`current`. For a tab that is unsaved because Lean reads its file as a different text, that row also
says why (`currentDetail`). The action of a row is `Command.setEol crlf` (`withEol`):

* the tab's sequence becomes `crlf`, and the next save writes every line end with it;
* the tab has a change to save when its sequence is not the sequence of its file
  (`Document.savedCrlf`), and is clean again when the sequence of its file is chosen again and its
  lines are the saved lines, unless Lean reads its file as a different text
  (`State.dirtyAfter`, the one function for the mark);
* the lines of the buffer do not change: the buffer holds `\n` line ends whatever the sequence.

The change is not an undo step. A tab that is not a text tab, and a read-only tab, refuse it.
-/

namespace Ideil.UI

open Ideil.Core

namespace RunEol

/-- The name of a sequence as the status bar and the pick show it. -/
def name (crlf : Bool) : String := if crlf then "CRLF" else "LF"

/-- The detail of the row of the sequence that the active tab has: `current`, and for a tab that is
unsaved because Lean reads its file as a different text, why (`State.leanDiffersReason`). The
message line shows that reason only until the next message. Here it stays. -/
def currentDetail (s : State) : String :=
  match State.leanDiffersReason s.cur with
  | some why => s!"current · {why}"
  | none => "current"

/-- The rows of the pick: LF and CRLF, with the sequence of the active tab marked `current`
(`currentDetail`). -/
def items (s : State) : Array PickItem :=
  #[false, true].map fun c =>
    { label := name c, detail := if c == s.doc.crlf then currentDetail s else "",
      action := .command (.setEol c) }

/-- `s` with the pick of the sequences open, its selection on the sequence of the tab. -/
def openPick (s : State) : State :=
  let q := ({ mode := .symbols, symbols := items s, gui := s.isGui,
              titleOverride? := some "Select End of Line Sequence (Enter applies, Esc closes)" } :
              QuickPickState).refresh
  let q := { q with sel := (q.filtered.findIdx? fun (i, _) =>
    (q.items[i]?.map (·.label)) == some (name s.doc.crlf)).getD 0 }
  { s with overlay := some (.quickPick q) }

/-- `d` with the end-of-line sequence `crlf`. Its dirty mark and its saved lines are those that
`State.dirtyAfter` gives for its buffer with the sequence `crlf`, the function that an edit uses:
the mark is set when the sequence is not that of its file (`Document.savedCrlf`), its lines are not
the saved lines, or Lean reads its file as a different text (`Document.unsaved`), and cleared
otherwise. -/
def withEol (d : EditorDoc) (crlf : Bool) : EditorDoc :=
  let (dirty, savedLines) := State.dirtyAfter d d.buf none crlf
  { d with doc := { d.doc with crlf, dirty }, savedLines }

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
