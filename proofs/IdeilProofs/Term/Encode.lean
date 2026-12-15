/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Encode

/-!
# Text pasted into the terminal

These are properties of the paste of `Ideil.Term.Encode`: what the terminal panel sends to the
program on its pty for text from the clipboard, which IDEiL did not write. `pasteText` makes the
text that a paste carries: each `ESC` becomes its picture `␛` and each C1 control is removed. The
text it gives holds no `ESC` (U+001B) and no C1 control (U+0080 to U+009F), whatever the pasted
text is. `paste` sends that text in both modes of the terminal: under bracketed paste between the
start and end markers, and else with its line breaks as `\r` (`pasteLineEnds`), which adds no
character but `\r`. So in both modes no character that comes from the pasted text is an `ESC` or
a C1 control, and under bracketed paste the only `ESC`s are those of the two markers.

That the UTF-8 bytes of a character other than `ESC` never hold the byte `0x1b`, and so that the
bytes of a bracketed paste hold one end marker, its last bytes, is not proved here: the fuzz target
`paste-controls` tests it.

## Main statements

* `IdeilProofs.Term.Encode.pasteText_clean`: no character of `pasteText text` is an `ESC` or a C1
  control.
* `IdeilProofs.Term.Encode.paste_bracketed`: under bracketed paste, `paste` sends the start marker,
  `pasteText text` and the end marker.
* `IdeilProofs.Term.Encode.paste_plain`: without bracketed paste, `paste` sends
  `pasteLineEnds (pasteText text)`.
* `IdeilProofs.Term.Encode.pasteLineEnds_pasteText_clean`: no character of that text is an `ESC`
  or a C1 control.
-/

namespace IdeilProofs.Term.Encode

open Ideil.Term Ideil.Term.Encode

/-- A character that is not `ESC` (U+001B) and not a C1 control (U+0080 to U+009F). -/
def Clean (c : Char) : Prop := c.toNat ≠ 0x1b ∧ (c.toNat < 0x80 ∨ 0x9f < c.toNat)

/-- `ESC`'s picture (`Ideil.Core.Invisible.controlShown`, U+241B) is `Clean`. -/
private theorem shown_esc_clean (c : Char) (hc : c.toNat = 0x1b) :
    Clean (Ideil.Core.Invisible.controlShown c) := by
  have ht : (c == '\t') = false := by
    rw [beq_eq_false_iff_ne]
    intro e
    rw [e] at hc
    exact absurd hc (by decide)
  simp only [Ideil.Core.Invisible.controlShown, ht, hc, Bool.false_eq_true, ite_false]
  rw [ite_eq_right (by decide), ite_eq_left (by decide)]
  unfold Clean
  decide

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

/-- Every character of `pasteText text` is `Clean`: it is not `ESC` and not a C1 control, for
every `text`. This is about the characters of the text; their UTF-8 bytes are not stated. -/
theorem pasteText_clean (text : String) : ∀ c ∈ (pasteText text).toList, Clean c := by
  unfold pasteText
  rw [String.foldl_eq_foldl_toList]
  have h0 : ∀ x ∈ ("" : String).toList, Clean x := by simp [String.toList_empty]
  generalize ("" : String) = acc at h0 ⊢
  generalize text.toList = l
  induction l generalizing acc with
  | nil => simpa using h0
  | cons c l ih =>
    simp only [List.foldl_cons]
    apply ih
    intro x hx
    split at hx
    · rename_i hc
      rw [String.toList_push] at hx
      rcases List.mem_append.mp hx with hx | hx
      · exact h0 x hx
      · simp only [List.mem_singleton] at hx
        subst hx
        exact shown_esc_clean c (by simpa using hc)
    · split at hx
      · exact h0 x hx
      · rename_i hc hb
        rw [String.toList_push] at hx
        rcases List.mem_append.mp hx with hx | hx
        · exact h0 x hx
        · simp only [List.mem_singleton] at hx
          subst hx
          simp only [pasteBlocked, Bool.or_eq_true, beq_iff_eq, Bool.and_eq_true,
            decide_eq_true_eq, not_or, not_and, Nat.not_le] at hb
          exact ⟨hb.1, by omega⟩

/-- With bracketed paste on, `paste text` is the UTF-8 of the start marker `ESC [ 200 ~`, then
`pasteText text`, then the end marker `ESC [ 201 ~`. With `pasteText_clean`, the only `ESC`s of
that string are the markers' two. -/
theorem paste_bracketed (text : String) :
    paste text { bracketedPaste := true } =
      ("\x1b[" ++ "200~" ++ pasteText text ++ "\x1b[" ++ "201~").toUTF8 := by
  rfl

/-- With bracketed paste off, `paste text` is the UTF-8 of `pasteLineEnds (pasteText text)`. -/
theorem paste_plain (text : String) (modes : TermModes) (h : modes.bracketedPaste = false) :
    paste text modes = (pasteLineEnds (pasteText text)).toUTF8 := by
  simp only [paste, h]
  rfl

/-- Every character of `pasteLineEnds (pasteText text)`, the text of a paste without bracketed
paste, is `Clean`, for every `text`. -/
theorem pasteLineEnds_pasteText_clean (text : String) :
    ∀ c ∈ (pasteLineEnds (pasteText text)).toList, Clean c :=
  pasteLineEnds_clean _ (pasteText_clean text)

/-- The hypothesis of `paste_plain` holds for the modes a terminal starts with. -/
example : ({} : TermModes).bracketedPaste = false := rfl

end IdeilProofs.Term.Encode
