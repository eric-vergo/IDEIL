/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.Document

/-!
# Saved and live file layouts

A read or an acknowledged write supplies the saved layout. The current layout can change during
a write. The comparison uses the saved text in the current final newline convention. Equal bytes
must reload with exactly these lines and boundaries. A layout that cannot reload stays dirty.
-/

namespace Ideil.Core.Document

/-- A frozen file layout with its exact payload. A prepared payload still needs a successful
write before it can replace the saved file. -/
structure FileImage where
  private mk ::
  /-- The exact text of the read or proposed write. -/
  baseline : Baseline
  /-- The corresponding layout, including the insertion preference. -/
  layout : Layout

/-- Freeze the exact layout to write. Run this with the write in its task. -/
def FileImage.prepare (x : Layout) : Except Layout.Failure FileImage := do
  let text ← x.payload
  return ⟨⟨text⟩, x⟩

/-- File state for a tab. The saved file changes only on load or write acknowledgment. -/
structure FileState where
  private mk ::
  /-- The last successful read or acknowledged write. -/
  saved : FileImage
  /-- The live layout. Its lines also supply the editor buffer. -/
  current : Layout
  /-- The saved lines in the current final newline convention. -/
  reference : Array String
  /-- Whether the boundary values and final newline agree with the reference. -/
  sameEnds : Bool
  /-- Number of live lines that differ at the same index in the reference. -/
  differences : Nat

namespace FileState

/-- A successful read starts with a shared saved and live layout. -/
def load (text : String) (hideFinal : Bool) : FileState :=
  let x := decodeLayout text hideFinal
  ⟨⟨⟨text⟩, x⟩, x, x.lines, true, 0⟩

/-- True when the current layout cannot produce the acknowledged bytes safely.
The comparison reads only sizes and cached values. -/
def dirty (s : FileState) : Bool :=
  !s.sameEnds || s.reference.size != s.current.lines.size || s.differences != 0

/-- Change the preference for Enter without converting existing boundaries. -/
def prefer (s : FileState) (crlf : Bool) : FileState :=
  { s with current := { s.current with crlf } }

/-- One if the lines at the given index differ, zero otherwise. -/
def difference (a b : Array String) (i : Nat) : Nat :=
  if a[i]? = b[i]? then 0 else 1

/-- Count the different lines at live indices below `n`. -/
def count (a b : Array String) (n : Nat) : Nat :=
  n.fold (fun i _ total => total + difference a b i) 0

/-- Replace one line without changing any boundary. Only this line contributes to the
change in the comparison. An out-of-range index has no effect. -/
def replaceLine (s : FileState) (i : Nat) (line : String) : FileState :=
  let old := s.current.lines
  if i < old.size then
    let previous := difference old s.reference i
    let lines := old.setIfInBounds i line
    let differences := s.differences - previous + difference lines s.reference i
    { s with current := { s.current with lines }, differences }
  else s

/-- Compare a structural edit, undo, redo or recovery with the saved layout in a task.
A change of final newline convention can require a fresh decode of the saved bytes. -/
def rebuild (s : FileState) (x : Layout) : FileState :=
  let r := if x.finalNewline = s.saved.layout.finalNewline then s.saved.layout
    else decodeLayout s.saved.baseline.text x.finalNewline
  let sameEnds := x.finalNewline == r.finalNewline && x.separators.values == r.separators.values
  ⟨s.saved, x, r.lines, sameEnds, count x.lines r.lines x.lines.size⟩

/-- Pass the frozen image only after its write succeeds for this tab and file.
The caller must serialize disk publication and acknowledgment for each tab and file identity.
Check the write generation and discard acknowledgments that a newer write supersedes.
Rebuild against the latest live edits in a task. Failure leaves the state unchanged. -/
def acknowledge (s : FileState) (written : Option FileImage) : FileState :=
  match written with
  | none => s
  | some image => { s with saved := image }.rebuild s.current

end FileState
end Ideil.Core.Document
