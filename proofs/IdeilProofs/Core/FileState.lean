/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.FileState
import IdeilProofs.Core.Document

/-!
# The saved file and the live comparison

The premise of acknowledgment is a successful write of the frozen image for the correct file.
These laws concern the resulting state. They give no verdict about an engine or a disk operation.
-/

namespace IdeilProofs.Core.FileState

open Ideil.Core.Document

/-- The saved layout produces its own bytes. All comparison fields describe the live layout
against a fresh decode of those bytes in the live final newline convention. -/
def Valid (s : FileState) : Prop :=
  let r := decodeLayout s.saved.baseline.text s.current.finalNewline
  s.saved.layout.payload = .ok s.saved.baseline.text ∧
    s.reference = r.lines ∧
    s.sameEnds = (s.current.finalNewline == r.finalNewline &&
      s.current.separators.values == r.separators.values) ∧
    s.differences = FileState.count s.current.lines s.reference s.current.lines.size

/-- The cached clean result is equivalent to producing the exact acknowledged bytes safely. -/
def ComparisonLaw : Prop :=
  ∀ s : FileState, Valid s →
    (s.dirty = false ↔ s.current.payload = .ok s.saved.baseline.text)

/-- A load starts clean with the exact bytes read. -/
def LoadLaw : Prop :=
  ∀ (text : String) (hide : Bool), let s := FileState.load text hide
    Valid s ∧ s.saved.baseline.text = text ∧ s.dirty = false

/-- A single line replacement keeps the saved file and the comparison invariant. -/
def LineLaw : Prop :=
  ∀ (s : FileState) (i : Nat) (line : String), Valid s →
    let t := s.replaceLine i line
    Valid t ∧ t.saved = s.saved ∧ t.current.lines = s.current.lines.setIfInBounds i line

/-- A preference change keeps the comparison and the saved image. -/
def PreferenceLaw : Prop :=
  ∀ (s : FileState) (crlf : Bool), Valid s →
    Valid (s.prefer crlf) ∧ (s.prefer crlf).saved = s.saved ∧ (s.prefer crlf).dirty = s.dirty

/-- Rebuilding for any new layout keeps the saved file. -/
def RebuildLaw : Prop :=
  ∀ (s : FileState) (x : Layout), Valid s →
    Valid (s.rebuild x) ∧ (s.rebuild x).saved = s.saved ∧ (s.rebuild x).current = x

/-- Failure preserves the whole state. Acknowledgment of a prepared image records the
frozen layout and payload and keeps the current layout, including later changes. -/
def AcknowledgeLaw : Prop :=
  ∀ s : FileState, s.acknowledge none = s ∧
    ∀ (x : Layout) (image : FileImage), FileImage.prepare x = .ok image →
      let t := s.acknowledge (some image)
      Valid t ∧ t.saved.layout = x ∧ x.payload = .ok t.saved.baseline.text ∧
        t.current = s.current

end IdeilProofs.Core.FileState
