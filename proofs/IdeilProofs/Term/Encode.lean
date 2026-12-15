/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Encode

/-!
# Text pasted into the terminal

These are properties of the paste of `Ideil.Term.Encode`: what the terminal panel sends to the
program on its pty for text from the clipboard, which IDEiL did not write. `pasteText` makes the
text that a paste carries, one character at a time (`pasteChar?`). In both modes each `ESC`
becomes its picture `␛` and each C1 control is removed; under bracketed paste each other C0
control but a tab, a line feed and a carriage return also becomes its picture, and DEL becomes
`␡`. Every character that is not a control stays as it is, so a text without controls is sent as
it is. The text holds no `ESC` (U+001B) and no C1 control (U+0080 to U+009F) in either mode, and
under bracketed paste no other C0 control but a tab and the line ends and no DEL, whatever the
pasted text is. `paste` sends that text for every mode the product passes: under bracketed paste
between the start and end markers, and else with its line breaks as `\r` (`pasteLineEnds`), which
adds no character but `\r`. A key `paste` of the encoder is that same `paste`.

That the UTF-8 bytes of these characters never hold the byte `0x1b` or another C0 control byte,
and so that the bytes of a bracketed paste hold one end marker, its last bytes, is not proved
here: the fuzz target `paste-controls` tests it.

## Main statements

* `IdeilProofs.Term.Encode.pasteText_toList`: the characters of `pasteText text b` are those that
  `pasteChar? b` gives for the characters of `text`, in order.
* `IdeilProofs.Term.Encode.pasteChar?_keep`, `pasteText_noControl`: a character that is not a
  control is sent as it is, and a text without controls is sent whole.
* `IdeilProofs.Term.Encode.pasteText_clean`: no character of `pasteText text` is an `ESC` or a C1
  control.
* `IdeilProofs.Term.Encode.pasteText_bracketed_clean`: no character of `pasteText text true` is a
  C0 control but a tab, a line feed or a carriage return, DEL or a C1 control.
* `IdeilProofs.Term.Encode.paste_bracketed`: for any modes with bracketed paste on, `paste` sends
  the start marker, `pasteText text true` and the end marker.
* `IdeilProofs.Term.Encode.paste_plain`: for any modes with bracketed paste off, `paste` sends
  `pasteLineEnds (pasteText text)`.
* `IdeilProofs.Term.Encode.pasteLineEnds_pasteText_clean`: no character of that text is an `ESC`
  or a C1 control.
* `IdeilProofs.Term.Encode.key_paste`: the encoder's key `paste text` is `paste text`, for any
  modifiers and modes.
-/

namespace IdeilProofs.Term.Encode

open Ideil.Term Ideil.Term.Encode

/-- A character that is not `ESC` (U+001B) and not a C1 control (U+0080 to U+009F). -/
def Clean (c : Char) : Prop := c.toNat ≠ 0x1b ∧ (c.toNat < 0x80 ∨ 0x9f < c.toNat)

/-- A character that a bracketed paste may carry: no C0 control but a tab, a line feed and a
carriage return, not DEL (U+007F) and not a C1 control. -/
def CleanBracketed (c : Char) : Prop :=
  (c.toNat < 0x20 → c = '\t' ∨ c = '\n' ∨ c = '\r') ∧ c.toNat ≠ 0x7f ∧
    (c.toNat < 0x80 ∨ 0x9f < c.toNat)

/-- A control character: a C0 control (below U+0020), DEL or a C1 control. -/
def IsControl (c : Char) : Prop :=
  c.toNat < 0x20 ∨ c.toNat = 0x7f ∨ (0x80 ≤ c.toNat ∧ c.toNat ≤ 0x9f)

/-- The picture of each C0 control but a tab is `U+2400` plus its code. -/
private theorem picture_toNat : ∀ n, n < 32 → (Char.ofNat (9216 + n)).toNat = 9216 + n := by
  decide

/-- The picture that `controlShown` gives a C0 control other than a tab, or DEL. -/
private theorem shown_toNat (c : Char) (h : c.toNat < 0x20 ∧ c ≠ '\t' ∨ c.toNat = 0x7f) :
    (Ideil.Core.Invisible.controlShown c).toNat = 9216 + c.toNat ∨
      (Ideil.Core.Invisible.controlShown c).toNat = 0x2421 := by
  have ht : (c == '\t') = false := by
    rw [beq_eq_false_iff_ne]
    intro e
    subst e
    rcases h with h | h
    · exact h.2 rfl
    · exact absurd h (by decide)
  unfold Ideil.Core.Invisible.controlShown
  simp only [ht, Bool.false_eq_true, ite_false]
  rcases h with h | h
  · left
    have h7 : (c.toNat == 0x7f) = false := by
      rw [beq_eq_false_iff_ne]
      omega
    simp only [h7, Bool.false_eq_true, h.1, ↓reduceIte]
    exact picture_toNat _ h.1
  · right
    simp only [h, beq_self_eq_true, ite_true]
    decide

/-- `pasteChar? b c` keeps `c` unless `c` is a control. -/
theorem pasteChar?_keep (b : Bool) (c : Char) (h : ¬ IsControl c) : pasteChar? b c = some c := by
  unfold IsControl at h
  unfold pasteChar?
  have h1 : ¬ (0x80 ≤ c.toNat ∧ c.toNat ≤ 0x9f) := fun e => h (Or.inr (Or.inr e))
  have h2 : c.toNat ≠ 0x1b := fun e => h (Or.inl (by omega))
  have h3 : ¬ (c.toNat < 0x20) := fun e => h (Or.inl e)
  have h4 : c.toNat ≠ 0x7f := fun e => h (Or.inr (Or.inl e))
  simp [h1, h2, h3, h4]

/-- What `pasteChar? false` gives is `Clean`. -/
theorem pasteChar?_clean (c d : Char) (h : pasteChar? false c = some d) : Clean d := by
  unfold pasteChar? at h
  split at h
  · simp at h
  · split at h
    · rename_i he
      simp only [Option.some.injEq] at h
      subst h
      rcases shown_toNat c (Or.inl ⟨by simp at he; omega, by
          intro e; subst e; simp at he⟩) with h | h <;>
        · unfold Clean; omega
    · rename_i hc1 he
      simp only [Bool.false_and, Bool.false_eq_true, ite_false, Option.some.injEq] at h
      subst h
      simp only [Bool.and_eq_true, decide_eq_true_eq, not_and, Nat.not_le] at hc1
      simp only [beq_iff_eq] at he
      unfold Clean
      omega

/-- What `pasteChar? true` gives is `CleanBracketed`. -/
theorem pasteChar?_clean_bracketed (c d : Char) (h : pasteChar? true c = some d) :
    CleanBracketed d := by
  unfold pasteChar? at h
  split at h
  · simp at h
  · split at h
    · rename_i he
      simp only [Option.some.injEq] at h
      subst h
      rcases shown_toNat c (Or.inl ⟨by simp at he; omega, by
          intro e; subst e; simp at he⟩) with h | h <;>
        · simp only [beq_iff_eq] at he
          unfold CleanBracketed
          refine ⟨fun hl => by omega, by omega, by omega⟩
    · split at h
      · rename_i hc
        simp only [Option.some.injEq] at h
        subst h
        simp only [Bool.true_and, Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq,
          bne_iff_ne, ne_eq, beq_iff_eq] at hc
        rcases shown_toNat c (by
            rcases hc with ⟨⟨⟨hl, ht⟩, -⟩, -⟩ | h7
            · exact Or.inl ⟨hl, ht⟩
            · exact Or.inr h7) with h | h <;>
          · unfold CleanBracketed
            refine ⟨fun hl => by omega, by omega, by omega⟩
      · rename_i hc1 he hc
        simp only [Option.some.injEq] at h
        subst h
        simp only [Bool.and_eq_true, decide_eq_true_eq, not_and, Nat.not_le] at hc1
        simp only [Bool.true_and, Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq,
          bne_iff_ne, ne_eq, beq_iff_eq, not_or, not_and, Decidable.not_not] at hc
        unfold CleanBracketed
        refine ⟨fun hl => ?_, hc.2, by omega⟩
        by_cases ht : c = '\t'
        · exact Or.inl ht
        · by_cases hn : c = '\n'
          · exact Or.inr (Or.inl hn)
          · exact Or.inr (Or.inr (hc.1 ⟨⟨hl, ht⟩, hn⟩))

/-- The characters of `pasteText text b` are those that `pasteChar? b` gives for the characters
of `text`, in order: nothing else is added, removed or moved. -/
theorem pasteText_toList (text : String) (b : Bool) :
    (pasteText text b).toList = text.toList.filterMap (pasteChar? b) := by
  unfold pasteText
  rw [String.foldl_eq_foldl_toList]
  rw [show text.toList.filterMap (pasteChar? b) =
      ("" : String).toList ++ text.toList.filterMap (pasteChar? b) by simp [String.toList_empty]]
  generalize ("" : String) = acc
  generalize text.toList = l
  induction l generalizing acc with
  | nil => simp
  | cons c l ih =>
    simp only [List.foldl_cons, List.filterMap_cons]
    rw [ih]
    cases hc : pasteChar? b c with
    | none => simp
    | some d => simp [String.toList_push]

/-- A text without a control character is sent as it is, in both modes. -/
theorem pasteText_noControl (text : String) (b : Bool) (h : ∀ c ∈ text.toList, ¬ IsControl c) :
    pasteText text b = text := by
  apply String.ext
  rw [pasteText_toList]
  have : ∀ (l : List Char), (∀ c ∈ l, ¬ IsControl c) → l.filterMap (pasteChar? b) = l := by
    intro l
    induction l with
    | nil => intro; rfl
    | cons c l ih =>
      intro hl
      simp only [List.filterMap_cons, pasteChar?_keep b c (hl c List.mem_cons_self)]
      rw [ih (fun x hx => hl x (List.mem_cons_of_mem _ hx))]
  exact this _ h

/-- Every character of `pasteText text`, the text of a paste without bracketed paste, is `Clean`:
it is not `ESC` and not a C1 control, for every `text`. This is about the characters of the text;
their UTF-8 bytes are not stated. -/
theorem pasteText_clean (text : String) : ∀ c ∈ (pasteText text).toList, Clean c := by
  intro c hc
  rw [pasteText_toList, List.mem_filterMap] at hc
  obtain ⟨a, -, ha⟩ := hc
  exact pasteChar?_clean a c ha

/-- Every character of `pasteText text true`, the text of a bracketed paste, is
`CleanBracketed`: no C0 control but a tab, a line feed or a carriage return, not DEL and not a C1
control, for every `text`. Their UTF-8 bytes are not stated. -/
theorem pasteText_bracketed_clean (text : String) :
    ∀ c ∈ (pasteText text true).toList, CleanBracketed c := by
  intro c hc
  rw [pasteText_toList, List.mem_filterMap] at hc
  obtain ⟨a, -, ha⟩ := hc
  exact pasteChar?_clean_bracketed a c ha

/-- `pasteLineEnds` keeps every character `Clean` when its text's characters are. -/
theorem pasteLineEnds_clean (s : String) (hs : ∀ c ∈ s.toList, Clean c) :
    ∀ c ∈ (pasteLineEnds s).toList, Clean c := by
  unfold pasteLineEnds
  rw [String.foldl_eq_foldl_toList]
  have h0 : ∀ x ∈ ((("" : String), false).1).toList, Clean x := by simp [String.toList_empty]
  generalize (("" : String), false) = st at h0 ⊢
  generalize s.toList = l at hs ⊢
  induction l generalizing st with
  | nil => simpa using h0
  | cons c l ih =>
    simp only [List.foldl_cons]
    have hc := hs c List.mem_cons_self
    apply ih
    · obtain ⟨acc, b⟩ := st
      intro x hx
      simp only at hx h0
      split at hx
      · split at hx
        · exact h0 x hx
        · rw [String.toList_push] at hx
          rcases List.mem_append.mp hx with hx | hx
          · exact h0 x hx
          · simp only [List.mem_singleton] at hx
            subst hx
            unfold Clean
            decide
      · rw [String.toList_push] at hx
        rcases List.mem_append.mp hx with hx | hx
        · exact h0 x hx
        · simp only [List.mem_singleton] at hx
          subst hx
          exact hc
    · intro x hx
      exact hs x (List.mem_cons_of_mem _ hx)

/-- For any modes with bracketed paste on, `paste text` is the UTF-8 of the start marker
`ESC [ 200 ~`, then `pasteText text true`, then the end marker `ESC [ 201 ~`. With
`pasteText_bracketed_clean`, the only `ESC`s of that string are the markers' two. -/
theorem paste_bracketed (text : String) (modes : TermModes) (h : modes.bracketedPaste = true) :
    paste text modes =
      ("\x1b[" ++ "200~" ++ pasteText text true ++ "\x1b[" ++ "201~").toUTF8 := by
  simp only [paste, h]
  rfl

/-- For any modes with bracketed paste off, `paste text` is the UTF-8 of
`pasteLineEnds (pasteText text)`. -/
theorem paste_plain (text : String) (modes : TermModes) (h : modes.bracketedPaste = false) :
    paste text modes = (pasteLineEnds (pasteText text)).toUTF8 := by
  simp only [paste, h]
  rfl

/-- Every character of `pasteLineEnds (pasteText text)`, the text of a paste without bracketed
paste, is `Clean`, for every `text`. -/
theorem pasteLineEnds_pasteText_clean (text : String) :
    ∀ c ∈ (pasteLineEnds (pasteText text)).toList, Clean c :=
  pasteLineEnds_clean _ (pasteText_clean text)

/-- The encoder's key `paste text` is `paste text`, for any modifiers and modes: the terminal
panel sends a paste only through `paste`. -/
theorem key_paste (text : String) (m : Mods) (modes : TermModes) :
    key (.paste text) m modes = paste text modes := by
  simp [key]

/-- The hypothesis of `paste_plain` holds for the modes a terminal starts with. -/
example : ({} : TermModes).bracketedPaste = false := rfl

/-- The hypothesis of `paste_bracketed` holds once a program turns bracketed paste on. -/
example : ({ bracketedPaste := true } : TermModes).bracketedPaste = true := rfl

/-- The hypothesis of `pasteText_noControl` holds for a text of letters. -/
example : ∀ c ∈ ['l', 's', ' ', '-', 'a'], ¬ IsControl c := by
  simp only [IsControl]
  decide

end IdeilProofs.Term.Encode
