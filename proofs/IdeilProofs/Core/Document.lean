/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.Document

/-!
# A document without changes holds the text of its file

These are properties of `Ideil.Core.Document`: the rule of the changes to save (`Document.unsaved`),
the record of a load (`Decoded.doc`) and of a save (`Document.saved`), and the decode of a recovery
copy into a tab (`Document.decodeInto`).

The text of a file is `Document.encode` of three parts: the lines of the buffer, the final newline
and the end-of-line sequence. A document records the final newline and the sequence of its file at
the load and at each save (`savedFinalNewline`, `savedCrlf`); the editor records the lines
(`EditorDoc.savedLines`). The double tick of a tab says that the text of the saved file was
checked, so it rests on this property: a document that has no change to save writes, and gives the
engine, the text that was loaded or saved.

* When the rule says that a document has no change to save, its lines are the saved lines (as the
  caller tells it), its final newline and its sequence are those of the file, and Lean reads the
  file as the text of the buffer.
* Then the text that a save writes is the text of the saved lines with the file's final newline and
  sequence, and the text that the engine gets (`encode` with `\n` line ends) is that text with `\n`
  line ends.
* A save records the final newline and the sequence that it wrote. A load records those of the file.
* The decode of a recovery copy keeps the final newline of the tab, except for a copy that does not
  end in a line end in a tab whose file ends in one.

The lines are compared by the caller (`State.dirtyAfter`, with `sameLines`, whose pointer test the
compiler replaces), so they enter here as a hypothesis. That `encode` of `decodeInto` gives back the
copy, and that a load and a save hold the lines of the file, needs facts about `String.splitOn` and
the byte scan of `Buffer.splitLines` that core Lean does not supply. `LeanTests/LineEndings.lean`
checks them for every short text and every short sequence of edits, saves and restored copies.

## Main statements

* `IdeilProofs.Core.Document.unsaved_eq_false_iff`: the rule of the changes to save, part by part.
* `IdeilProofs.Core.Document.encode_eq_of_unsaved_eq_false`: a document without changes to save
  writes the text that was loaded or saved.
* `IdeilProofs.Core.Document.engineText_eq_of_unsaved_eq_false`: and the engine gets that text with
  `\n` line ends.
* `IdeilProofs.Core.Document.saved_baseline`, `saved_unsaved`: a save records what it wrote, and the
  document has a change to save after it exactly when Lean reads the written text differently.
* `IdeilProofs.Core.Document.doc_baseline`, `doc_unsaved`: a load records the file's final newline
  and sequence, and has a change to save exactly when Lean reads the file differently.
* `IdeilProofs.Core.Document.decodeInto_false`, `decodeInto_true`: the final newline that a
  recovery copy gives a tab.
-/

namespace IdeilProofs.Core.Document

open Ideil.Core

/-- For either layout, reading a text gives a nonempty buffer with one line end per boundary.
Writing that buffer with the loaded document gives the original text. -/
def RoundTrip : Prop :=
  ∀ (text : String) (hideFinal : Bool),
    let x := Document.decodeLayout text hideFinal
    0 < x.buf.lines.size ∧
      x.separators.size = x.buf.lines.size - 1 + x.finalNewline.toNat ∧
      (x.doc "" "").fileText x.buf = some text

/-- The rule of the changes to save, part by part: a document has none exactly when its lines are
the saved lines (`linesDiffer` false), its final newline and its end-of-line sequence are those of
its file, and Lean reads its file as the text of the buffer (`leanDiffers` false). -/
theorem unsaved_eq_false_iff (d : Document) (linesDiffer : Bool) :
    d.unsaved linesDiffer = false ↔
      linesDiffer = false ∧ d.finalNewline = d.savedFinalNewline ∧ d.crlf = d.savedCrlf ∧
        d.leanDiffers = false := by
  simp [Document.unsaved, Bool.or_eq_false_iff, bne_eq_false_iff_eq, and_assoc]

/-- A document without changes to save writes the text that was loaded or saved: take its buffer
`b`, the saved lines `sv`, and a flag `linesDiffer` that is false only when the lines of `b` are
those of `sv` (as `State.dirtyAfter` computes it). When `Document.unsaved` is false, the text of a
save of `b` (`Document.encode` with the document's final newline and sequence) is the text of `sv`
with the final newline and the sequence of the file. The statement does not say how the caller
compares the lines. -/
theorem encode_eq_of_unsaved_eq_false (d : Document) (b sv : Buffer) (linesDiffer : Bool)
    (hl : linesDiffer = false → b.lines = sv.lines) (h : d.unsaved linesDiffer = false) :
    Document.encode b d.finalNewline d.crlf =
      Document.encode sv d.savedFinalNewline d.savedCrlf := by
  obtain ⟨h₁, h₂, h₃, -⟩ := (unsaved_eq_false_iff d linesDiffer).mp h
  simp [Document.encode, hl h₁, h₂, h₃]

/-- The text that the engine gets of a document without changes to save (`Document.encode` with
`\n` line ends, `EngineBridge.textOf`) is the text of the saved lines with the final newline of the
file and `\n` line ends, under the hypotheses of `encode_eq_of_unsaved_eq_false`. The statement does
not say how Lean reads a CRLF file; `doc_unsaved` and `saved_unsaved` give the mark of a file that
Lean reads differently. -/
theorem engineText_eq_of_unsaved_eq_false (d : Document) (b sv : Buffer) (linesDiffer : Bool)
    (hl : linesDiffer = false → b.lines = sv.lines) (h : d.unsaved linesDiffer = false) :
    Document.encode b d.finalNewline false = Document.encode sv d.savedFinalNewline false := by
  obtain ⟨h₁, h₂, -, -⟩ := (unsaved_eq_false_iff d linesDiffer).mp h
  simp [Document.encode, hl h₁, h₂]

/-- A save records what it wrote: after `Document.saved`, the final newline and the sequence of the
file are those of the document, so the text of the saved lines with them is the text written
(`Document.encode b d.finalNewline d.crlf`). -/
theorem saved_baseline (d : Document) (b : Buffer) :
    (d.saved b).savedFinalNewline = d.finalNewline ∧ (d.saved b).savedCrlf = d.crlf ∧
      (d.saved b).finalNewline = d.finalNewline ∧ (d.saved b).crlf = d.crlf := by
  simp [Document.saved]

/-- After a save, with its lines as written, a document has a change to save exactly when Lean
reads the written text as a different text than the engine gets (`Document.encodeDiffers`). -/
theorem saved_unsaved (d : Document) (b : Buffer) :
    (d.saved b).unsaved false = Document.encodeDiffers b d.finalNewline d.crlf := by
  simp [Document.saved, Document.unsaved]

/-- A load records the final newline and the sequence of the file, which are those of the
document. -/
theorem doc_baseline (x : Document.Decoded) (p : System.FilePath) (n : String) :
    (x.doc p n).savedFinalNewline = x.finalNewline ∧ (x.doc p n).finalNewline = x.finalNewline ∧
      (x.doc p n).savedCrlf = x.crlf ∧ (x.doc p n).crlf = x.crlf := by
  simp [Document.Decoded.doc]

/-- With the lines as loaded, a loaded document has a change to save exactly when Lean reads the
file as a different text than the buffer (`Decoded.leanDiffers`), and its dirty mark says so. -/
theorem doc_unsaved (x : Document.Decoded) (p : System.FilePath) (n : String) :
    (x.doc p n).unsaved false = x.leanDiffers ∧ (x.doc p n).dirty = x.leanDiffers := by
  simp [Document.Decoded.doc, Document.unsaved]

/-- A recovery copy restored into a tab without a final newline leaves it without one: every line
end of the copy is in the lines, which an edit changes and Undo gives back. -/
theorem decodeInto_false (t : String) : (Document.decodeInto t false).2 = false := by
  simp [Document.decodeInto]

/-- A recovery copy restored into a tab with a final newline keeps it when the copy, as the buffer
reads it (`toLf`), ends in a line end; only a copy without one takes it away. -/
theorem decodeInto_true (t : String) :
    (Document.decodeInto t true).2 = (Document.toLf t).endsWith "\n" := by
  simp only [Document.decodeInto, ite_true, Document.parse]
  split <;> simp_all

/-- The hypotheses of the main statements can be met: a document of a file without a final newline,
loaded and not changed, has no change to save. -/
example :
    ({ path := "a.lean", finalNewline := false, savedFinalNewline := false } : Document).unsaved
      false = false := by
  decide

end IdeilProofs.Core.Document
