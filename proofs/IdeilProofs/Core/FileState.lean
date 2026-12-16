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

/-- The live layout has the requested preference. All other fields stay the same. -/
def PreferenceUpdate : Prop :=
  ∀ (s : FileState) (crlf : Bool), (s.prefer crlf).current = { s.current with crlf }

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

open Ideil.Core.Document.FileState

private theorem count_self (a : Array String) (n : Nat) : count a a n = 0 := by
  induction n with
  | zero => rfl
  | succ n ih =>
    simp [count, difference] at ih ⊢
    exact ih

private theorem count_zero (a b : Array String) (n : Nat) :
    count a b n = 0 ↔ ∀ i < n, a[i]? = b[i]? := by
  induction n with
  | zero => simp [count]
  | succ n ih =>
    change count a b (n + 1) = 0 ↔ _
    unfold count
    rw [Nat.fold_succ, Nat.add_eq_zero_iff]
    unfold count at ih
    rw [ih]
    simp [difference, Nat.forall_lt_succ_right]

private theorem update_count (a b : Array String) (i : Nat) (line : String) (n : Nat) :
    let c := a.setIfInBounds i line
    count c b n + (if i < n then difference a b i else 0) =
      count a b n + (if i < n then difference c b i else 0) := by
  intro c
  induction n with
  | zero => simp [count]
  | succ n ih =>
    have step (x : Array String) : count x b (n + 1) = count x b n + difference x b n :=
      Nat.fold_succ n _ _
    rw [step, step]
    by_cases he : i = n
    · subst n
      simp at ih ⊢
      omega
    have hd : difference c b n = difference a b n := by
      simp [difference, c, he]
    simp only [hd, show (i < n + 1) ↔ (i < n) by omega]
    omega

/-- Replacing a line updates only its contribution and leaves the saved file unchanged. -/
theorem line : LineLaw := by
  intro s i text h
  dsimp [replaceLine]
  split
  · rename_i hi
    obtain ⟨ha, hb, hc, hd⟩ := h
    refine ⟨⟨ha, hb, hc, ?_⟩, rfl, rfl⟩
    have he := update_count s.current.lines s.reference i text s.current.lines.size
    simp only [hi, ↓reduceIte] at he
    simp only [Array.size_setIfInBounds, hd]
    have le : difference s.current.lines s.reference i ≤
        count s.current.lines s.reference s.current.lines.size := by
      unfold difference
      split
      · omega
      · rename_i hn
        have hp : count s.current.lines s.reference s.current.lines.size ≠ 0 :=
          fun hz => hn ((count_zero _ _ _).mp hz i hi)
        omega
    omega
  · rename_i hi
    exact ⟨h, rfl, by simp [Array.setIfInBounds, hi]⟩

/-- The live layout differs only in the preference, which takes the requested value. -/
theorem preference_update : PreferenceUpdate :=
  fun _ _ => rfl

/-- Changing the preference preserves the saved image and comparison. -/
theorem preference : PreferenceLaw :=
  fun _ _ h => ⟨h, rfl, rfl⟩

/-- A loaded file is clean and retains the exact input. -/
theorem loadValid : LoadLaw := by
  intro text hide
  have ht := (Document.roundTrip text hide).2.2
  obtain ⟨hl, hf, he⟩ := Document.reload _ _ ht
  dsimp [load, Valid]
  exact ⟨⟨ht, hl.symm, by simp [hf, he], (count_self _ _).symm⟩, rfl,
    by simp [FileState.dirty]⟩

private theorem rebuilt (s : FileState) (x : Layout)
    (h : s.saved.layout.payload = .ok s.saved.baseline.text) :
    Valid (s.rebuild x) := by
  unfold rebuild
  dsimp only
  split
  · rename_i he
    obtain ⟨hl, hf, ht⟩ := Document.reload _ _ h
    simp only [Valid, he, hl, hf, ht]
    exact ⟨h, trivial, trivial, trivial⟩
  · exact ⟨h, rfl, rfl, rfl⟩

/-- A structural edit keeps the saved file and installs the given layout. -/
theorem rebuildValid : RebuildLaw :=
  fun s x h => ⟨rebuilt s x h.1, rfl, rfl⟩

/-- Only a successful write records the frozen layout and payload. Later edits survive it. -/
theorem acknowledged : AcknowledgeLaw := by
  intro s
  refine ⟨rfl, ?_⟩
  intro x image h
  cases hp : x.payload with
  | error e => simp [FileImage.prepare, hp, Bind.bind, Except.bind] at h
  | ok text =>
    simp [FileImage.prepare, hp, Bind.bind, Except.bind, Pure.pure, Except.pure] at h
    subst image
    exact ⟨rebuilt _ _ hp, rfl, rfl, rfl⟩

private theorem same_payload (x y : Layout) (hl : x.lines = y.lines)
    (hf : x.finalNewline = y.finalNewline) (he : x.separators.values = y.separators.values) :
    x.payload = y.payload := by
  have hs : x.separators.size = y.separators.size := by
    rw [← Separators.length_values, he, Separators.length_values]
  have ha : x.aligned = y.aligned := by simp only [Layout.aligned, hl, hf, hs]
  unfold Layout.payload
  rw [ha]
  simp only [Layout.agrees, hl, hf]
  generalize x.separators.values = es at he ⊢
  subst es
  rfl

/-- The cached comparison is clean exactly when the live payload equals the saved text. -/
theorem comparison : ComparisonLaw := by
  intro s h
  obtain ⟨_, hr, he, hd⟩ := h
  simp [FileState.dirty, hd, count_zero, hr, he]
  constructor
  · intro h
    have hl : s.current.lines =
        (decodeLayout s.saved.baseline.text s.current.finalNewline).lines := by
      apply Array.ext h.1.2.symm
      intro i hi hj
      simpa [hi, hj] using h.2 i hi
    rw [same_payload _ _ hl h.1.1.1 h.1.1.2]
    exact (Document.roundTrip _ _).2.2
  · intro h
    obtain ⟨hl, hf, ht⟩ := Document.reload _ _ h
    exact ⟨⟨⟨hf.symm, ht.symm⟩, congrArg Array.size hl⟩, fun _ _ => by rw [hl]⟩

/-- A load, two replacements and a preference change give a state with a valid comparison. -/
example (text a b : String) (i : Nat) :
    Valid ((((FileState.load text true).replaceLine i a).replaceLine i b).prefer false) :=
  (preference _ _ (line _ _ _ (line _ _ _ (loadValid text true).1).1).1).1

/-- Either layout of any input text can be prepared for a successful write. -/
example (text : String) (hide : Bool) :
    ∃ image, FileImage.prepare (decodeLayout text hide) = .ok image := by
  simp [FileImage.prepare, (Document.roundTrip text hide).2.2, Bind.bind, Except.bind,
    Pure.pure, Except.pure]

end IdeilProofs.Core.FileState
