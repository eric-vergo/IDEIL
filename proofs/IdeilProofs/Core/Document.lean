/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.Document
import IdeilProofs.Core.Separators

/-!
# Exact layouts and uniform document projections

The exact layout has one physical end per boundary. Its baseline comes from a separate
acknowledgment. The uniform document API compares lines and two flags. Its equalities compare
uniform projections, which can differ from a mixed file. Neither set of statements covers
editor transitions, IO success or the freshness of a checker result.

## Main statements

* `IdeilProofs.Core.Document.roundTrip` gives the original text and the exact boundary count for
  either choice of the final newline layout.
* `IdeilProofs.Core.Document.reload` gives every line and boundary after an accepted save.
* `IdeilProofs.Core.Document.edit` restores each layout given the corresponding text arrays.
* `IdeilProofs.Core.Document.repair` specifies each boundary of an accepted explicit repair.
* `IdeilProofs.Core.Document.write` gives the baseline after success or failure.
* `IdeilProofs.Core.Document.clean` gives exact payload equality. The normalized checker
  equality requires a separate input comparison.

* `IdeilProofs.Core.Document.unsaved_eq_false_iff`: the rule of the changes to save, part by part.
* `IdeilProofs.Core.Document.encode_eq_of_unsaved_eq_false`: a document without changes to save
  has the same uniform projection as its saved lines.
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

/-- Given the original lines from text undo, reversing a layout edit recovers each physical
boundary and both flags. Replaying with the edited lines restores the edited layout. -/
def EditLaw : Prop :=
  ∀ (x y : Document.Layout) (lines : Array String) (cs back : List EndChange),
    x.editEnds lines cs = some (y, back) →
      y.lines = lines ∧ y.aligned = true ∧
        ∃ z redo, y.editEnds x.lines back = some (z, redo) ∧
          z.lines = x.lines ∧ Separators.Same z.endings x.endings ∧
          ∃ w undo, z.editEnds lines redo = some (w, undo) ∧
            w.lines = lines ∧ Separators.Same w.endings y.endings

/-- Either layout gives the original text and the exact boundary count. -/
def RoundTrip : Prop :=
  ∀ (text : String) (hideFinal : Bool),
    let x := Document.decodeLayout text hideFinal
    0 < x.lines.size ∧
      x.separators.size = x.lines.size - 1 + x.finalNewline.toNat ∧
      x.payload = .ok text

/-- Every accepted payload preserves visible lines, EOF and physical boundaries on reload. -/
def ReloadLaw : Prop :=
  ∀ (x : Document.Layout) (text : String), x.payload = .ok text →
    let y := Document.decodeLayout text x.finalNewline
    y.lines = x.lines ∧ y.finalNewline = x.finalNewline ∧
      y.separators.values = x.separators.values

/-- An accepted repair preserves visible lines and changes only the LF in each collision. -/
def RepairLaw : Prop :=
  ∀ (x : Document.Layout) (text : String), x.repair.payload = .ok text →
    let y := Document.decodeLayout text x.finalNewline
    let es := x.separators.values
    y.lines = x.lines ∧ y.finalNewline = x.finalNewline ∧
      ∀ i : Nat, y.separators.values[i]? = es[i]?.map fun e =>
        if i > 0 ∧ e = .lf ∧ es[i - 1]? = some .cr ∧ x.lines[i]? = some "" then .crlf else e

/-- Clean implies exact acknowledged bytes. Checker agreement is a separate hypothesis. -/
def CleanLaw : Prop :=
  ∀ (b : Document.Baseline) (x : Document.Layout), b.dirty x = false →
    x.payload = .ok b.text ∧
      (b.inputAgrees x = true → x.engineText = b.text.crlfToLf)

/-- A failed write keeps the baseline. A successful one records the supplied payload. -/
def WriteLaw : Prop :=
  ∀ (b : Document.Baseline) (text : String),
    b.afterWrite none = b ∧ (b.afterWrite (some text)).text = text

/-- The rule of the changes to save, part by part: a document has none exactly when its lines are
the saved lines (`linesDiffer` false), its final newline and its end-of-line sequence are those of
its file, and Lean reads its file as the text of the buffer (`leanDiffers` false). -/
theorem unsaved_eq_false_iff (d : Document) (linesDiffer : Bool) :
    d.unsaved linesDiffer = false ↔
      linesDiffer = false ∧ d.finalNewline = d.savedFinalNewline ∧ d.crlf = d.savedCrlf ∧
        d.leanDiffers = false := by
  simp [Document.unsaved, Bool.or_eq_false_iff, bne_eq_false_iff_eq, and_assoc]

/-- A clean uniform projection equals the projection of the saved lines. Take the buffer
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

open IdeilProofs.Core.Separators

/-- Appending a final line to complete pairs adds its text after the rendered pairs. -/
private theorem render_more (ls : List String) (es : List Separator)
    (h : ls.length = es.length) (a t : String) (rest : List Separator) :
    Separators.render a (ls ++ [t]) (es ++ rest) =
      Separators.render a ls es ++ Separators.render "" [t] rest := by
  induction ls generalizing es a with
  | nil =>
    cases es <;> cases rest <;> simp_all [Separators.render, String.append_assoc]
  | cons l ls ih =>
    cases es with
    | nil => simp at h
    | cons e es =>
      simp only [List.cons_append, Separators.render]
      exact ih es (by simpa using h) _

/-- The completed pairs and the uncommitted suffix describe the scanned prefix. -/
private def Holds (s : LineScan) (text : String) : Prop :=
  s.lines.size = s.ends.size ∧
    Separators.render "" s.lines.toList s.ends.values.toList ++ s.tail ++
      (if s.pending then "\r" else "") = text

/-- Completing a line preserves the scanned prefix and consumes the given separator. -/
private theorem finish_holds (s : LineScan) (h : s.lines.size = s.ends.size) (e : Separator) :
    Holds (s.finish e)
      (Separators.render "" s.lines.toList s.ends.values.toList ++ s.tail ++ e.text) := by
  have eq : s.lines.toList.length = s.ends.values.toList.length := by
    rw [length_values, Array.length_toList, h]
  constructor
  · simp only [LineScan.finish, Array.size_push]
    rw [← length_values, append_values, List.length_append, length_values, h]
    rfl
  · simp only [LineScan.finish, Array.toList_push, append_values]
    rw [render_more _ _ eq]
    simp [Separators.values, Separators.render, String.append_assoc]

/-- One character preserves the scanner invariant, including a pending CR. -/
private theorem step_holds (s : LineScan) (text : String) (h : Holds s text) (c : Char) :
    Holds (s.step c) (text.push c) := by
  obtain ⟨hs, rfl⟩ := h
  unfold LineScan.step
  split
  · subst c
    cases hp : s.pending
    · simpa [String.push_eq_append, -String.append_singleton, Separator.text] using
        finish_holds s hs .lf
    · simpa [Separator.text, String.append_assoc, String.push_eq_append] using
        finish_holds s hs .crlf
  cases hp : s.pending
  · by_cases hc : c = '\r' <;>
      simp_all [Holds, -String.append_singleton, String.push_eq_append, String.append_assoc]
  · have hf := finish_holds s hs .cr
    by_cases hc : c = '\r' <;>
      simp_all [Holds, -String.append_singleton, String.push_eq_append,
        String.append_assoc, Separator.text,
        LineScan.finish]

/-- Folding a suffix onto a valid scan gives the concatenation. -/
private theorem fold_holds (xs : List Char) (s : LineScan) (text : String) (h : Holds s text) :
    Holds (xs.foldl LineScan.step s) (text ++ String.ofList xs) := by
  induction xs generalizing s text with
  | nil => simpa using h
  | cons c xs ih =>
    simpa [-String.append_singleton, String.push_eq_append, String.append_assoc] using
      ih _ _ (step_holds s text h c)

/-- The scan has no pending CR and its components reproduce the input. -/
private theorem read_holds (text : String) :
    Holds (LineScan.read text) text ∧ (LineScan.read text).pending = false := by
  unfold LineScan.read
  rw [String.foldl_eq_foldl_toList]
  have h : Holds (text.toList.foldl LineScan.step {}) text := by
    simpa using fold_holds text.toList {} "" (by constructor <;> rfl)
  generalize text.toList.foldl LineScan.step {} = s at h ⊢
  dsimp only
  split
  · rename_i hp
    obtain ⟨hs, rfl⟩ := h
    rw [hp]
    exact ⟨finish_holds s hs .cr, rfl⟩
  · exact ⟨h, by simp_all⟩

/-- A true comparison implies equality of every line. -/
private theorem sameLines_eq (a b : Array String) (h : sameLines a b = true) : a = b := by
  simp only [sameLines, withPtrEq, Bool.and_eq_true, beq_iff_eq, Nat.all_eq_finRange_all,
    List.all_eq_true] at h
  apply Array.ext h.1
  intro i hi hj
  have z := h.2 ⟨i, hi⟩ (List.mem_finRange _)
  simpa [getElem!_pos, hi, hj] using z

/-- Every accepted payload gives back the same visible lines, EOF and boundaries. -/
theorem reload : ReloadLaw := by
  intro x text h
  unfold Document.Layout.payload at h
  split at h
  · contradiction
  dsimp only at h
  split at h
  · rename_i he
    injection h with ht
    rw [ht] at he
    simp only [Document.Layout.agrees, Bool.and_eq_true, beq_iff_eq] at he
    exact ⟨(sameLines_eq _ _ he.1.1).symm, he.1.2.symm, he.2.symm⟩
  · split at h <;> contradiction

/-- Accepted repairs preserve all lines and change just the LF of each CR and LF collision. -/
theorem repair : RepairLaw := by
  intro x text h
  obtain ⟨hl, hf, he⟩ := reload x.repair text h
  refine ⟨hl, hf, fun i => ?_⟩
  change (Document.decodeLayout text x.repair.finalNewline).separators.values[i]? = _
  rw [he]
  simp [Document.Layout.repair, Separators.values, Document.Layout.collision, and_assoc]

/-- A clean comparison gives the acknowledged text. Input agreement gives normalized equality. -/
theorem clean : CleanLaw := by
  intro b x h
  unfold Document.Baseline.dirty at h
  split at h
  · rename_i text he
    simp at h
    exact ⟨h ▸ he, fun hi => eq_of_beq hi⟩
  · contradiction

/-- Only a successful write changes the acknowledged text. -/
theorem write : WriteLaw := by
  intro b text
  exact ⟨rfl, rfl⟩

/-- Choosing the EOF convention of a decoded text gives the same layout. -/
private theorem layout_idem (text : String) (hide : Bool) :
    Document.decodeLayout text (Document.decodeLayout text hide).finalNewline =
      Document.decodeLayout text hide := by
  unfold Document.decodeLayout
  dsimp only
  cases hide <;> cases (LineScan.read text).lines.isEmpty <;>
    cases (LineScan.read text).tail.isEmpty <;> rfl

/-- A scan has exactly the required boundaries, and its interleaving gives the original text. -/
private theorem scan_text (text : String) (hideFinal : Bool) :
    let x := Document.decodeLayout text hideFinal
    0 < x.lines.size ∧ x.separators.size = x.lines.size - 1 + x.finalNewline.toNat ∧
      Separators.render "" x.lines.toList x.separators.values.toList = text := by
  obtain ⟨⟨hs, ht⟩, hp⟩ := read_holds text
  simp only [Document.decodeLayout]
  generalize LineScan.read text = s at *
  simp only [hp, Bool.false_eq_true, ite_false, String.append_empty] at ht
  have eq : s.lines.toList.length = s.ends.values.toList.length := by
    rw [Array.length_toList, length_values, hs]
  cases hx : (hideFinal && !s.lines.isEmpty && s.tail.isEmpty) with
  | true =>
    have h := hx
    obtain ⟨⟨_, hn⟩, he⟩ := Bool.and_eq_true_iff.mp h |>.imp_left Bool.and_eq_true_iff.mp
    simp [Array.isEmpty] at hn
    have hpos : 0 < s.lines.size := Nat.pos_of_ne_zero (by simpa using hn)
    simp at he
    rw [he, String.append_empty] at ht
    have hc : s.ends.size = s.lines.size - 1 + true.toNat := by
      simp only [Bool.toNat_true]
      omega
    simp [ht, hc]
    omega
  | false =>
    have hr := render_more _ _ eq "" s.tail []
    simp [Separators.render] at hr
    simp [← hs, hr, ht]

/-- Both EOF conventions give a nonempty buffer, exact boundary count and original file text. -/
theorem roundTrip : RoundTrip := by
  intro text hide
  obtain ⟨hp, hc, ht⟩ := scan_text text hide
  refine ⟨hp, hc, ?_⟩
  have ha : (Document.decodeLayout text hide).aligned = true := by
    simp [Document.Layout.aligned, Array.isEmpty, hc]
    intro h
    rw [h] at hp
    contradiction
  simp [Document.Layout.payload, ha, ht, layout_idem, Document.Layout.agrees,
    sameLines, withPtrEq, Nat.all_eq_finRange_all]

/-- Removing the middle character can bring a lone CR and LF together. -/
private def collision : Document.Layout :=
  { lines := #["a", "", "c"], finalNewline := false, crlf := false,
    separators := .explicit #[.cr, .lf] }

/-- The colliding LF becomes CRLF. The CR stays in place. -/
example : collision.repair.separators.values = #[.cr, .crlf] := by decide

/-- A loaded file always satisfies the clean hypothesis for its own acknowledged text. -/
example (text : String) (hide : Bool) :
    (Document.Baseline.mk text).dirty (Document.decodeLayout text hide) = false := by
  simp [Document.Baseline.dirty, (roundTrip text hide).2.2]

private def withEnds (lines : Array String) (e : Endings) : Document.Layout :=
  ⟨lines, e.finalNewline, e.crlf, e.tags⟩

private theorem applied (x : Document.Layout) (lines : Array String) (cs back : List EndChange)
    (e : Endings) (hx : x.aligned = true) (he : x.endings.run cs = some (e, back)) :
    x.editEnds lines cs = some (withEnds lines e, back) ↔
      (withEnds lines e).aligned = true := by
  simp [Document.Layout.editEnds, hx, he, guard, withEnds]
  split <;> simp_all
  exact nofun

private theorem aligned_of_same (x : Document.Layout) (e : Endings)
    (ha : x.aligned = true) (hs : Separators.Same e x.endings) :
    (withEnds x.lines e).aligned = true := by
  have ht : e.tags.size = x.separators.size := by
    rw [← Separators.length_values, hs.1, Separators.length_values]
    rfl
  simpa only [Document.Layout.aligned, withEnds, ht, hs.2.1, Document.Layout.endings] using ha

/-- With the corresponding text changes, undo and redo restore both layouts. -/
theorem edit : EditLaw := by
  intro x y lines cs back h
  cases hx : x.aligned with
  | false => simp [Document.Layout.editEnds, hx, guard] at h; contradiction
  | true =>
    cases hr : x.endings.run cs with
    | none => simp [Document.Layout.editEnds, hx, guard, hr] at h
    | some p =>
      obtain ⟨e, rev⟩ := p
      have hy : (withEnds lines e).aligned = true := by
        apply Classical.byContradiction
        intro hb
        unfold withEnds at hb
        simp [Document.Layout.editEnds, hx, hr, guard, hb] at h
        contradiction
      rw [(applied x lines cs rev e hx hr).mpr hy] at h
      obtain ⟨rfl, rfl⟩ := Option.some.inj h
      have hb : x.endings.finalNewline.toNat ≤ x.endings.tags.size := by
        simp [Document.Layout.aligned] at hx
        simp [Document.Layout.endings, hx.2]
      obtain ⟨z, redo, hu, hz, w, undo, hd, hw⟩ := Separators.transaction _ _ _ _ hb hr
      have ha := aligned_of_same x z hx hz
      refine ⟨rfl, hy, _, redo, (applied _ _ _ _ z hy hu).mpr ha, rfl, hz, _, undo,
        (applied _ _ _ _ w ha hd).mpr ?_, rfl, hw⟩
      exact aligned_of_same (withEnds lines e) w hy hw

/-- Deleting a complete line from a repeated pair with different boundaries succeeds. -/
example :
    let x : Document.Layout := ⟨#["a", "a"], true, false, .explicit #[.lf, .cr]⟩
    ∃ y back, x.editEnds #["a"] [⟨0, 1, .uniform .lf 0, true, false⟩] = some (y, back) ∧
      y.separators.values = #[.cr] := by
  exact ⟨_, _, rfl, rfl⟩

end IdeilProofs.Core.Document
