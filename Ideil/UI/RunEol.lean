/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.UI.Reduce

/-!
# End-of-line conversion

The marked row shows the current preference for Enter. Selecting a row converts all physical
boundaries, including mixed boundaries when the chosen preference already matches the tab.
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

/-- Convert every physical boundary and set the preference for Enter in one undo step. -/
def withEol (d : EditorDoc) (crlf : Bool) : EditorDoc :=
  let x := d.layout
  let tags := Separators.uniform (if crlf then .crlf else .lf) x.separators.size
  State.changeEnds d ⟨0, x.separators.size, tags, x.finalNewline, crlf⟩

/-- Sets the end-of-line sequence of the active tab (`withEol`). It refuses a tab that is not a text
tab and a read-only tab. The message names the sequence. -/
def setEol (s : State) (crlf : Bool) : State × Array Cmd :=
  if !(s.cur.kind matches .text) then s.say "Not a text tab" else
  if s.readOnly then s.say State.readOnlyMessage else
  let d := withEol s.cur crlf
  if d.editGen == s.cur.editGen then s.say s!"End of line: {name crlf}" else
  (s.modifyDoc (fun _ => d) |>.withMessage s!"End of line: {name crlf}", #[.docChanged])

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
