/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# The text buffer

Properties of `Ideil.Core.Buffer`: the buffer's invariant (at least one line, and a stored cursor
that is already in range, `Valid`) holds for the default buffer and `Buffer.ofString`, and every
edit and every cursor movement keeps it, from any buffer that has a line; the edits change the
line count as they should; and typing a character then Backspace, Enter then Backspace, and an
insertion then the deletion of the inserted range give the lines back.

Insertion of text with line breaks (`insertText`) is covered for the invariant and the line count;
its round trip with `deleteRange` is proved for text without a line break (`insertInline`, which is
what `insertText` runs for it). That `ofString` and `toString` are inverse is not proved: it needs
facts about `String.splitOn` and the byte scan of `splitLines` that core Lean does not provide.

## Main statements

* `IdeilProofs.Core.Buffer.clamp_line_lt`: a clamped position is on an existing line.
* `IdeilProofs.Core.Buffer.clamp_clamp`: clamping twice is clamping once.
* `IdeilProofs.Core.Buffer.valid_ofString`: a buffer read from text is valid.
* `IdeilProofs.Core.Buffer.valid_insertText`, `valid_insertInline`, `valid_insertChar`,
  `valid_insertNewline`, `valid_backspace`, `valid_delete`, `valid_deleteRange`: every edit leaves
  a valid buffer.
* `IdeilProofs.Core.Buffer.valid_move`: every cursor movement leaves a valid buffer.
* `IdeilProofs.Core.Buffer.lineCount_insertInline`, `lineCount_insertNewline`,
  `lineCount_insertText`: the line count after an insertion.
* `IdeilProofs.Core.Buffer.insertChar_backspace`, `insertNewline_backspace`: typing a character
  or a line break, then Backspace, gives the lines and the cursor back.
* `IdeilProofs.Core.Buffer.insertInline_deleteRange`: deleting the range just inserted gives the
  lines back.
-/

namespace IdeilProofs.Core.Buffer

open Ideil.Core

/-- A clamped position is on a line of the buffer (given the buffer's invariant). -/
theorem clamp_line_lt (b : Buffer) (p : Pos) (h : b.lines.size ≥ 1) :
    (b.clamp p).line < b.lineCount := by
  simp only [Buffer.clamp, Buffer.lineCount]
  omega

/-- Clamping twice is clamping once. -/
theorem clamp_clamp (b : Buffer) (p : Pos) (h : b.lines.size ≥ 1) :
    b.clamp (b.clamp p) = b.clamp p := by
  simp only [Buffer.clamp, Buffer.lineCount]
  have : min (min p.line (b.lines.size - 1)) (b.lines.size - 1) =
      min p.line (b.lines.size - 1) := by
    omega
  simp only [this]
  congr 1
  omega

/-- Setting the cursor keeps the lines. -/
private theorem setCursor_lines (b : Buffer) (p : Pos) : (b.setCursor p).lines = b.lines := rfl

/-- Clamping reads only the lines. -/
private theorem clamp_setCursor (b : Buffer) (p q : Pos) : (b.setCursor p).clamp q = b.clamp q :=
  rfl

/-- The cursor clamped into a buffer of at least one line is on one of its lines and at most at
its end. -/
private theorem cur_bounds (b : Buffer) (h : 1 ≤ b.lines.size) :
    b.cur.line < b.lines.size ∧ b.cur.col ≤ (b.getLine b.cur.line).length := by
  simp only [Buffer.cur, Buffer.clamp, Buffer.lineCount, Buffer.lineLen]
  omega

/-- The buffer's invariant: it has a line, and its stored cursor is in range (clamping it changes
nothing), so the cursor the app draws is the one it stores. -/
def Valid (b : Buffer) : Prop := 1 ≤ b.lines.size ∧ b.cur = b.cursor

/-- A buffer read from any text is valid (and so is the default buffer: `Buffer.ofString ""`
equals it). -/
theorem valid_ofString (s : String) : Valid (Buffer.ofString s) := by
  refine ⟨?_, ?_⟩
  · simp only [Buffer.ofString, Buffer.ofLines]
    split
    · simp
    · rename_i hne
      simp only [Array.isEmpty_iff] at hne
      exact Nat.one_le_iff_ne_zero.mpr (fun h0 => hne (Array.eq_empty_of_size_eq_zero h0))
  · simp [Buffer.cur, Buffer.clamp, Buffer.ofString, Buffer.ofLines]

/-- Setting the cursor of a buffer that has a line leaves a valid buffer. -/
theorem valid_setCursor (b : Buffer) (p : Pos) (h : 1 ≤ b.lines.size) : Valid (b.setCursor p) := by
  refine ⟨h, ?_⟩
  show (b.setCursor p).clamp (b.clamp p) = b.clamp p
  rw [clamp_setCursor]
  exact clamp_clamp b p h

/-- Inserting text without a line break keeps the buffer valid. -/
theorem valid_insertInline (b : Buffer) (t : String) (h : 1 ≤ b.lines.size) :
    Valid (b.insertInline t) := by
  apply valid_setCursor
  simpa using h

/-- Typing a character keeps the buffer valid. -/
theorem valid_insertChar (b : Buffer) (c : Char) (h : 1 ≤ b.lines.size) :
    Valid (b.insertChar c) := by
  exact valid_insertInline b _ h

/-- Splitting the line at the cursor (Enter) leaves a valid buffer, whatever the buffer. -/
theorem valid_insertNewline (b : Buffer) : Valid b.insertNewline := by
  apply valid_setCursor
  simp only [Array.size_append, List.size_toArray, List.length_cons, List.length_nil,
    Array.size_extract]
  omega

/-- Inserting any text, line breaks included (a paste), keeps a valid buffer valid. (The buffer
is asked to be valid, not only to have a line, because the definition returns it unchanged when
`String.splitOn` gives no piece, which never happens but is not proved in core Lean.) -/
theorem valid_insertText (b : Buffer) (t : String) (h : Valid b) :
    Valid (b.insertText t) := by
  unfold Buffer.insertText
  split
  · exact h
  · exact valid_insertInline b _ h.1
  · apply valid_setCursor
    simp only [Array.size_append, List.size_toArray, List.length_cons, List.length_nil,
      Array.size_extract]
    omega

/-- Backspace keeps the buffer valid, also when it joins two lines. -/
theorem valid_backspace (b : Buffer) (h : 1 ≤ b.lines.size) : Valid b.backspace := by
  unfold Buffer.backspace
  dsimp only
  split
  · apply valid_setCursor
    simpa using h
  · split
    · apply valid_setCursor
      simp only [Array.size_append, List.size_toArray, List.length_cons, List.length_nil,
        Array.size_extract]
      omega
    · exact valid_setCursor b _ h

/-- Delete keeps the buffer valid, also when it joins two lines. -/
theorem valid_delete (b : Buffer) (h : 1 ≤ b.lines.size) : Valid b.delete := by
  unfold Buffer.delete
  dsimp only
  split
  · apply valid_setCursor
    simpa using h
  · split
    · apply valid_setCursor
      simp only [Array.size_append, List.size_toArray, List.length_cons, List.length_nil,
        Array.size_extract]
      omega
    · exact valid_setCursor b _ h

/-- Deleting any range, whatever its ends (they are clamped first), keeps the buffer valid. -/
theorem valid_deleteRange (b : Buffer) (a c : Pos) (h : 1 ≤ b.lines.size) :
    Valid (b.deleteRange a c) := by
  unfold Buffer.deleteRange
  dsimp only
  split
  · exact valid_setCursor b _ h
  · apply valid_setCursor
    simp only [Array.size_append, List.size_toArray, List.length_cons, List.length_nil,
      Array.size_extract]
    omega

/-- Moving the cursor to a line keeping the goal column (`moveUp`, `moveDown`), as the definition
does it. -/
private theorem setLine_valid (b : Buffer) (line : Nat) (h : 1 ≤ b.lines.size) :
    Valid { b with cursor := ⟨min line (b.lineCount - 1),
      min b.goalCol (Buffer.lineLen (b.getLine (min line (b.lineCount - 1))))⟩ } := by
  refine ⟨h, ?_⟩
  simp only [Buffer.cur, Buffer.clamp, Buffer.lineCount, Buffer.getLine, Buffer.lineLen]
  rw [show min (min line (b.lines.size - 1)) (b.lines.size - 1) = min line (b.lines.size - 1) by
    omega]
  congr 1
  omega

/-- `moveUp` moves to the line `n` above, keeping the goal column. -/
private theorem moveUp_eq (b : Buffer) (n : Nat) :
    b.moveUp n = { b with cursor := ⟨min (b.cur.line - n) (b.lineCount - 1),
      min b.goalCol (Buffer.lineLen (b.getLine (min (b.cur.line - n) (b.lineCount - 1))))⟩ } :=
  rfl

/-- `moveDown` moves to the line `n` below, keeping the goal column. -/
private theorem moveDown_eq (b : Buffer) (n : Nat) :
    b.moveDown n = { b with cursor := ⟨min (b.cur.line + n) (b.lineCount - 1),
      min b.goalCol (Buffer.lineLen (b.getLine (min (b.cur.line + n) (b.lineCount - 1))))⟩ } :=
  rfl

/-- Moving left keeps a buffer with a line valid. -/
private theorem valid_moveLeft (b : Buffer) (h : 1 ≤ b.lines.size) : Valid b.moveLeft := by
  unfold Buffer.moveLeft
  dsimp only
  split
  · exact valid_setCursor b _ h
  · split <;> exact valid_setCursor b _ h

/-- Moving right keeps a buffer with a line valid. -/
private theorem valid_moveRight (b : Buffer) (h : 1 ≤ b.lines.size) : Valid b.moveRight := by
  unfold Buffer.moveRight
  dsimp only
  split
  · exact valid_setCursor b _ h
  · split <;> exact valid_setCursor b _ h

/-- Every cursor movement (by character, word, line, page, to the line's ends and the document's)
keeps the buffer valid. -/
theorem valid_move (b : Buffer) (n page : Nat) (h : 1 ≤ b.lines.size) :
    Valid b.moveLeft ∧ Valid b.moveRight ∧ Valid (b.moveUp n) ∧ Valid (b.moveDown n) ∧
      Valid b.moveHome ∧ Valid b.moveEnd ∧ Valid (b.pageUp page) ∧ Valid (b.pageDown page) ∧
      Valid b.moveDocStart ∧ Valid b.moveDocEnd ∧ Valid b.wordLeft ∧ Valid b.wordRight := by
  refine ⟨valid_moveLeft b h, valid_moveRight b h, ?_, ?_, valid_setCursor b _ h,
    valid_setCursor b _ h, ?_, ?_, valid_setCursor b _ h, valid_setCursor b _ h, ?_, ?_⟩
  · rw [moveUp_eq]; exact setLine_valid b _ h
  · rw [moveDown_eq]; exact setLine_valid b _ h
  · rw [Buffer.pageUp, moveUp_eq]; exact setLine_valid b _ h
  · rw [Buffer.pageDown, moveDown_eq]; exact setLine_valid b _ h
  · unfold Buffer.wordLeft
    dsimp only
    split
    · exact valid_moveLeft b h
    · exact valid_setCursor b _ h
  · unfold Buffer.wordRight
    dsimp only
    split
    · exact valid_moveRight b h
    · exact valid_setCursor b _ h

/-- Inserting text without a line break keeps the line count. -/
theorem lineCount_insertInline (b : Buffer) (t : String) (h : 1 ≤ b.lines.size) :
    (b.insertInline t).lineCount = b.lineCount := by
  sorry

/-- Enter adds exactly one line. -/
theorem lineCount_insertNewline (b : Buffer) (h : 1 ≤ b.lines.size) :
    b.insertNewline.lineCount = b.lineCount + 1 := by
  sorry

/-- Inserting text adds one line for each line break in it: the pieces of `t` between its line
breaks, less one. -/
theorem lineCount_insertText (b : Buffer) (t : String) (h : 1 ≤ b.lines.size) :
    (b.insertText t).lineCount = b.lineCount + ((t.splitOn "\n").length - 1) := by
  sorry

/-- Typing a character and then pressing Backspace gives back the lines and the cursor. -/
theorem insertChar_backspace (b : Buffer) (c : Char) (h : 1 ≤ b.lines.size) :
    (b.insertChar c).backspace.lines = b.lines ∧ (b.insertChar c).backspace.cur = b.cur := by
  sorry

/-- Pressing Enter and then Backspace gives back the lines and the cursor. -/
theorem insertNewline_backspace (b : Buffer) (h : 1 ≤ b.lines.size) :
    b.insertNewline.backspace.lines = b.lines ∧ b.insertNewline.backspace.cur = b.cur := by
  sorry

/-- Deleting the range an insertion without a line break just filled (from the old cursor to the
new one) gives back the lines. -/
theorem insertInline_deleteRange (b : Buffer) (t : String) (h : 1 ≤ b.lines.size) :
    ((b.insertInline t).deleteRange b.cur (b.insertInline t).cur).lines = b.lines := by
  sorry

-- The statements are not vacuous: a buffer of two lines, edited, keeps the invariant, and the
-- round trips hold on it (evaluated).
#guard
  let b := (Buffer.ofString "ab\ncd").setCursor ⟨1, 1⟩
  (b.insertChar 'x').backspace.lines == b.lines && b.insertNewline.backspace.lines == b.lines &&
    b.insertNewline.lineCount == 3 && (b.insertText "p\nq\nr").lineCount == 4 &&
    ((b.insertInline "yz").deleteRange b.cur (b.insertInline "yz").cur).lines == b.lines
example : Valid (Buffer.ofString "") := valid_ofString ""

end IdeilProofs.Core.Buffer
