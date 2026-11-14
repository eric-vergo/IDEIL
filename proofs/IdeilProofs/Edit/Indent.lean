/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Edit.Indent
import IdeilProofs.Core.Buffer

/-!
# The editor's Enter and Backspace

Properties of `Ideil.Edit.Indent.insertNewline` and `Ideil.Edit.Indent.backspace`, which the
editor's Enter and Backspace keys run when nothing is selected (`State.plainKey`): Enter splits
the line at the cursor, gives the new line the line's indentation (two more columns after a block
opener such as `by` or `:=`) and drops the spaces that followed the cursor; Backspace inside the
leading spaces deletes back to the previous 2-column stop. Both keep the buffer's invariant, and
Enter adds exactly one line.

Enter then Backspace gives the text back only when Enter added no indentation and dropped no
space: the line has no indentation, the text before the cursor opens no block, and no space
follows the cursor. Typing a character then Backspace gives it back unless the character is a
space typed inside the leading spaces, where Backspace deletes to the stop. Outside those
hypotheses the round trips are false, and the examples at the end of the file evaluate cases where
they fail. What a key does with a selection, and the abbreviation input before typing, are not
covered.

## Main statements

* `IdeilProofs.Edit.Indent.valid_insertNewline`, `valid_backspace`: Enter and Backspace keep the
  buffer valid.
* `IdeilProofs.Edit.Indent.lineCount_insertNewline`: Enter adds exactly one line.
* `IdeilProofs.Edit.Indent.insertNewline_eq`: without indentation to add or spaces to drop, Enter
  is the buffer's plain split.
* `IdeilProofs.Edit.Indent.insertNewline_backspace`: Enter then Backspace gives the lines and the
  cursor back, under those hypotheses.
* `IdeilProofs.Edit.Indent.insertChar_backspace`: typing a character then Backspace gives the
  lines and the cursor back, unless a space was typed in the leading spaces.
-/

namespace IdeilProofs.Edit.Indent

open Ideil.Core Ideil.Edit IdeilProofs.Core.Buffer
open Ideil.Core.Text (leadingSpaces)

/-- The editor's Enter leaves a valid buffer, whatever the buffer: it always has a line, and the
cursor is put on the new line at its indentation. -/
theorem valid_insertNewline (b : Buffer) : Valid (Indent.insertNewline b) := by
  sorry

/-- The editor's Enter adds exactly one line. -/
theorem lineCount_insertNewline (b : Buffer) (h : 1 ≤ b.lines.size) :
    (Indent.insertNewline b).lineCount = b.lineCount + 1 := by
  sorry

/-- The editor's Backspace keeps the buffer valid, also when it deletes to a 2-column stop or
joins two lines. -/
theorem valid_backspace (b : Buffer) (h : 1 ≤ b.lines.size) : Valid (Indent.backspace b) := by
  sorry

/-- When the line has no indentation, the text before the cursor opens no block and no space
follows the cursor, the editor's Enter is the buffer's plain split at the cursor
(`Buffer.insertNewline`): no indentation is added and nothing is dropped. -/
theorem insertNewline_eq (b : Buffer) (hind : leadingSpaces (b.getLine b.cur.line) = 0)
    (hopen : Indent.opensBlock (String.ofList ((b.getLine b.cur.line).toList.take b.cur.col)) =
      false)
    (hsp : ((b.getLine b.cur.line).toList.drop b.cur.col).head? ≠ some ' ') :
    Indent.insertNewline b = b.insertNewline := by
  sorry

/-- The editor's Enter then its Backspace gives back the lines and the cursor, when the line has
no indentation, the text before the cursor opens no block and no space follows the cursor. Without
these hypotheses it is false: Backspace then deletes the added indentation, or the join loses the
dropped spaces (see the examples below). -/
theorem insertNewline_backspace (b : Buffer) (h : 1 ≤ b.lines.size)
    (hind : leadingSpaces (b.getLine b.cur.line) = 0)
    (hopen : Indent.opensBlock (String.ofList ((b.getLine b.cur.line).toList.take b.cur.col)) =
      false)
    (hsp : ((b.getLine b.cur.line).toList.drop b.cur.col).head? ≠ some ' ') :
    (Indent.backspace (Indent.insertNewline b)).lines = b.lines ∧
      (Indent.backspace (Indent.insertNewline b)).cur = b.cur := by
  sorry

/-- Typing a character as the editor does (`Buffer.insertChar`) then the editor's Backspace gives
back the lines and the cursor, unless the character is a space typed where only spaces are before
the cursor: there Backspace deletes back to the previous 2-column stop. -/
theorem insertChar_backspace (b : Buffer) (c : Char) (h : 1 ≤ b.lines.size)
    (hc : c ≠ ' ' ∨ ((b.getLine b.cur.line).toList.take b.cur.col).all (· == ' ') = false) :
    (Indent.backspace (b.insertChar c)).lines = b.lines ∧
      (Indent.backspace (b.insertChar c)).cur = b.cur := by
  sorry

-- The hypotheses can be met: a line without indentation, the cursor after `a` of `ab`, and a
-- letter typed in the middle of `ab cd`; the round trips hold there (evaluated).
#guard
  let b := (Buffer.ofString "ab\ncd").setCursor ⟨1, 1⟩
  leadingSpaces (b.getLine 1) == 0 && !Indent.opensBlock "c" &&
    (Indent.backspace (Indent.insertNewline b)).lines == b.lines &&
    (Indent.backspace (Indent.insertNewline b)).cur == b.cur &&
    (Indent.backspace (b.insertChar 'x')).lines == b.lines

-- Where the round trips fail, as the docstrings say: Enter in `  ab` after `  a` indents the new
-- line, which Backspace then deletes back to a stop; Enter in `ab cd` before the space drops it;
-- Enter after `x :=` indents; a space typed in `  x`'s leading spaces is deleted with the one
-- before it (evaluated).
#guard
  let enterBack (s : String) (p : Pos) : Array String :=
    (Indent.backspace (Indent.insertNewline ((Buffer.ofString s).setCursor p))).lines
  enterBack "  ab" ⟨0, 3⟩ == #["  a", "b"] && enterBack "ab cd" ⟨0, 2⟩ == #["abcd"] &&
    enterBack "x := y" ⟨0, 4⟩ == #["x :=", "y"] &&
    (Indent.backspace (((Buffer.ofString "  x").setCursor ⟨0, 1⟩).insertChar ' ')).lines ==
      #[" x"]

end IdeilProofs.Edit.Indent
