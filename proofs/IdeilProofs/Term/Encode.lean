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

/-- `pasteChar? b c` keeps `c` unless `c` is a control. -/
theorem pasteChar?_keep (b : Bool) (c : Char) (h : ¬ IsControl c) : pasteChar? b c = some c := by
  sorry

/-- What `pasteChar? false` gives is `Clean`. -/
theorem pasteChar?_clean (c d : Char) (h : pasteChar? false c = some d) : Clean d := by
  sorry

/-- What `pasteChar? true` gives is `CleanBracketed`. -/
theorem pasteChar?_clean_bracketed (c d : Char) (h : pasteChar? true c = some d) :
    CleanBracketed d := by
  sorry

/-- The characters of `pasteText text b` are those that `pasteChar? b` gives for the characters
of `text`, in order: nothing else is added, removed or moved. -/
theorem pasteText_toList (text : String) (b : Bool) :
    (pasteText text b).toList = text.toList.filterMap (pasteChar? b) := by
  sorry

/-- A text without a control character is sent as it is, in both modes. -/
theorem pasteText_noControl (text : String) (b : Bool) (h : ∀ c ∈ text.toList, ¬ IsControl c) :
    pasteText text b = text := by
  sorry

/-- Every character of `pasteText text`, the text of a paste without bracketed paste, is `Clean`:
it is not `ESC` and not a C1 control, for every `text`. This is about the characters of the text;
their UTF-8 bytes are not stated. -/
theorem pasteText_clean (text : String) : ∀ c ∈ (pasteText text).toList, Clean c := by
  sorry

/-- Every character of `pasteText text true`, the text of a bracketed paste, is
`CleanBracketed`: no C0 control but a tab, a line feed or a carriage return, not DEL and not a C1
control, for every `text`. Their UTF-8 bytes are not stated. -/
theorem pasteText_bracketed_clean (text : String) :
    ∀ c ∈ (pasteText text true).toList, CleanBracketed c := by
  sorry

/-- `pasteLineEnds` keeps every character `Clean` when its text's characters are. -/
theorem pasteLineEnds_clean (s : String) (hs : ∀ c ∈ s.toList, Clean c) :
    ∀ c ∈ (pasteLineEnds s).toList, Clean c := by
  sorry

/-- For any modes with bracketed paste on, `paste text` is the UTF-8 of the start marker
`ESC [ 200 ~`, then `pasteText text true`, then the end marker `ESC [ 201 ~`. With
`pasteText_bracketed_clean`, the only `ESC`s of that string are the markers' two. -/
theorem paste_bracketed (text : String) (modes : TermModes) (h : modes.bracketedPaste = true) :
    paste text modes =
      ("\x1b[" ++ "200~" ++ pasteText text true ++ "\x1b[" ++ "201~").toUTF8 := by
  sorry

/-- For any modes with bracketed paste off, `paste text` is the UTF-8 of
`pasteLineEnds (pasteText text)`. -/
theorem paste_plain (text : String) (modes : TermModes) (h : modes.bracketedPaste = false) :
    paste text modes = (pasteLineEnds (pasteText text)).toUTF8 := by
  sorry

/-- Every character of `pasteLineEnds (pasteText text)`, the text of a paste without bracketed
paste, is `Clean`, for every `text`. -/
theorem pasteLineEnds_pasteText_clean (text : String) :
    ∀ c ∈ (pasteLineEnds (pasteText text)).toList, Clean c := by
  sorry

/-- The encoder's key `paste text` is `paste text`, for any modifiers and modes: the terminal
panel sends a paste only through `paste`. -/
theorem key_paste (text : String) (m : Mods) (modes : TermModes) :
    key (.paste text) m modes = paste text modes := by
  sorry

/-- The hypothesis of `paste_plain` holds for the modes a terminal starts with. -/
example : ({} : TermModes).bracketedPaste = false := rfl

/-- The hypothesis of `paste_bracketed` holds once a program turns bracketed paste on. -/
example : ({ bracketedPaste := true } : TermModes).bracketedPaste = true := rfl

/-- The hypothesis of `pasteText_noControl` holds for a text of letters. -/
example : ∀ c ∈ ['l', 's', ' ', '-', 'a'], ¬ IsControl c := by
  simp only [IsControl]
  decide

end IdeilProofs.Term.Encode
