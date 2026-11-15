/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import IdeilProofs.Core.Text
import IdeilProofs.Support

/-!
# The text buffer

Properties of `Ideil.Core.Buffer`, the text buffer's operations: the buffer's invariant (at least
one line, and a stored cursor that is already in range, `Valid`) holds for the default buffer and
`Buffer.ofString`, and every edit and every cursor movement keeps it, from any buffer that has a
line; the edits change the line count as they should; and inserting a character then deleting the
one before the cursor, splitting the line at the cursor then joining it again, and an insertion
then the deletion of the inserted range give the lines back.

These are the buffer's own operations. The editor's Enter and Backspace keys run
`Ideil.Edit.Indent.insertNewline` and `Ideil.Edit.Indent.backspace` (auto-indent, the spaces after
the cursor dropped, deletion to 2-column stops), whose properties are in
`IdeilProofs.Edit.Indent`, proved from these; the plain split `Buffer.insertNewline` is what
the editor's Enter does only when it adds no indentation and drops no space.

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
* `IdeilProofs.Core.Buffer.insertChar_backspace`, `insertNewline_backspace`: inserting a
  character or splitting the line, then the buffer's backspace, gives the lines and the cursor back.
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

/-- Clamping reads only the lines. -/
private theorem clamp_setCursor (b : Buffer) (p q : Pos) : (b.setCursor p).clamp q = b.clamp q :=
  rfl

/-- The cursor clamped into a buffer of at least one line is on one of its lines and at most at
its end. -/
theorem cur_bounds (b : Buffer) (h : 1 ≤ b.lines.size) :
    b.cur.line < b.lines.size ∧ b.cur.col ≤ (b.getLine b.cur.line).length := by
  simp only [Buffer.cur, Buffer.clamp, Buffer.lineCount, Buffer.lineLen]
  omega

/-- An array is its part before `L`, its element at `L` and its part after. -/
private theorem extract_split {α : Type} (a : Array α) (L : Nat) (h : L < a.size) :
    a.extract 0 L ++ #[a[L]] ++ a.extract (L + 1) a.size = a := by
  apply Array.toList_inj.mp
  simp only [Array.toList_append, Array.toList_extract, List.extract_eq_take_drop, List.drop_zero,
    Nat.sub_zero]
  rw [List.take_of_length_le (l := List.drop (L + 1) a.toList) (by simp)]
  rw [List.append_assoc, List.singleton_append,
    show a[L] = a.toList[L]'(by simpa using h) from (Array.getElem_toList ..).symm,
    ← List.drop_eq_getElem_cons, List.take_append_drop]

/-- Clamping a position that is already in range changes nothing. -/
theorem clamp_of_le (b : Buffer) (p : Pos) (hl : p.line < b.lines.size)
    (hc : p.col ≤ (b.getLine p.line).length) : b.clamp p = p := by
  obtain ⟨l, c⟩ := p
  simp only at hl hc
  simp only [Buffer.clamp, Buffer.lineCount, Buffer.lineLen]
  have : min l (b.lines.size - 1) = l := by omega
  rw [this]
  simp only [Pos.mk.injEq, true_and]
  omega

/-- The split at the cursor, as the character lists compute it (the definition cuts the line with
`Text.splitAtCol`, `IdeilProofs.Core.Text.splitAtCol_eq`). -/
theorem insertNewline_def (b : Buffer) :
    b.insertNewline =
      ({ b with
          lines := (b.lines.extract 0 b.cur.line ++
            #[String.ofList ((b.getLine b.cur.line).toList.take b.cur.col),
              String.ofList ((b.getLine b.cur.line).toList.drop b.cur.col)] ++
            b.lines.extract (b.cur.line + 1) b.lines.size) } : Buffer).setCursor
        ⟨b.cur.line + 1, 0⟩ := by
  simp only [Buffer.insertNewline, IdeilProofs.Core.Text.splitAtCol_eq]

/-- An insertion without a line break, as the character lists compute it (the definition cuts
the line with `Text.splitAtCol`). -/
theorem insertInline_def (b : Buffer) (t : String) :
    b.insertInline t =
      ({ b with
          lines := (b.lines.set! b.cur.line
            (String.ofList ((b.getLine b.cur.line).toList.take b.cur.col) ++ t ++
              String.ofList ((b.getLine b.cur.line).toList.drop b.cur.col))) } : Buffer).setCursor
        ⟨b.cur.line, b.cur.col + t.length⟩ := by
  simp only [Buffer.insertInline, IdeilProofs.Core.Text.splitAtCol_eq, Buffer.lineLen]
  exact congrArg (Buffer.setCursor · _) (IdeilProofs.Support.buffer_ext _ _ rfl rfl rfl)

/-- Backspace, as the character lists compute it (the definition cuts the line with
`Text.splitAtCol`, `IdeilProofs.Core.Text.splitAtCol_eq`). -/
theorem backspace_def (b : Buffer) :
    b.backspace =
      let p := b.cur
      if p.col > 0 then
        let cs := (b.getLine p.line).toList
        let s := String.ofList (cs.take (p.col - 1) ++ cs.drop p.col)
        ({ b with lines := b.lines.set! p.line s }).setCursor ⟨p.line, p.col - 1⟩
      else if p.line > 0 then
        let prev := b.getLine (p.line - 1)
        let joined := prev ++ b.getLine p.line
        ({ b with lines := (b.lines.eraseIdxIfInBounds p.line).set! (p.line - 1) joined }).setCursor
          ⟨p.line - 1, Buffer.lineLen prev⟩
      else b.setCursor p := by
  simp only [Buffer.backspace, IdeilProofs.Core.Text.splitAtCol_eq, String.toList_ofList,
    List.take_take, String.ofList_append]
  split
  · rename_i h
    congr 3
    · simp only [Text.ColHint.at]
      rw [Nat.min_eq_left (by omega)]
    · exact Subsingleton.elim _ _
  · rfl

/-- Delete, as the character lists compute it (the definition cuts the line with
`Text.splitAtCol`). -/
theorem delete_def (b : Buffer) :
    b.delete =
      let p := b.cur
      let line := b.getLine p.line
      if p.col < Buffer.lineLen line then
        let cs := line.toList
        let s := String.ofList (cs.take p.col ++ cs.drop (p.col + 1))
        ({ b with lines := b.lines.set! p.line s }).setCursor p
      else if p.line + 1 < b.lineCount then
        let joined := line ++ b.getLine (p.line + 1)
        ({ b with lines := (b.lines.eraseIdxIfInBounds (p.line + 1)).set! p.line joined }).setCursor
          p
      else b.setCursor p := by
  simp only [Buffer.delete, IdeilProofs.Core.Text.splitAtCol_eq, String.toList_ofList,
    List.drop_drop, String.ofList_append]
  split
  · exact congrArg (Buffer.setCursor · _) (IdeilProofs.Support.buffer_ext _ _ rfl rfl rfl)
  · rfl

/-- Deleting a range, as the character lists compute it (the definition cuts the two lines with
`Text.splitAtCol`). -/
theorem deleteRange_def (b : Buffer) (a c : Pos) :
    b.deleteRange a c =
      let (a, c) := b.ordered a c
      if a == c then b.setCursor a else
      let l := String.ofList ((b.getLine a.line).toList.take a.col)
      let r := String.ofList ((b.getLine c.line).toList.drop c.col)
      let before := b.lines.extract 0 a.line
      let after := b.lines.extract (c.line + 1) b.lines.size
      ({ b with lines := before ++ #[l ++ r] ++ after }).setCursor a := by
  simp only [Buffer.deleteRange, IdeilProofs.Core.Text.splitAtCol_eq]
  split
  · rfl
  · exact congrArg (Buffer.setCursor · _) (IdeilProofs.Support.buffer_ext _ _ rfl rfl rfl)

/-- After the split at the cursor the cursor is at the start of the new line. -/
theorem cur_insertNewline (b : Buffer) (h : 1 ≤ b.lines.size) :
    b.insertNewline.cur = ⟨b.cur.line + 1, 0⟩ := by
  have hl := (cur_bounds b h).1
  rw [insertNewline_def]
  let B0 : Buffer := { b with
    lines := b.lines.extract 0 b.cur.line ++
      #[String.ofList ((b.getLine b.cur.line).toList.take b.cur.col),
        String.ofList ((b.getLine b.cur.line).toList.drop b.cur.col)] ++
      b.lines.extract (b.cur.line + 1) b.lines.size }
  have e := clamp_of_le B0 ⟨b.cur.line + 1, 0⟩ (by simp [B0]; omega) (by simp)
  show B0.clamp (B0.clamp _) = _
  rw [e, e]

/-- After a character is inserted at the cursor, the cursor is one column further right. -/
theorem cur_insertChar (b : Buffer) (c : Char) (h : 1 ≤ b.lines.size) :
    (b.insertChar c).cur = ⟨b.cur.line, b.cur.col + 1⟩ := by
  obtain ⟨hl, hc⟩ := cur_bounds b h
  let line := b.getLine b.cur.line
  let line' := String.ofList (line.toList.take b.cur.col) ++ String.singleton c ++
    String.ofList (line.toList.drop b.cur.col)
  have hcs : line.toList.length = line.length := String.length_toList
  have hlen' : line'.length = line.length + 1 := by
    simp [line', ← String.length_toList]; omega
  let B0 : Buffer := { b with lines := b.lines.set! b.cur.line line' }
  have hB : b.insertChar c = B0.setCursor ⟨b.cur.line, b.cur.col + 1⟩ := by
    simp [Buffer.insertChar, insertInline_def, B0, line', line]
  have hg : B0.getLine b.cur.line = line' := by simp [B0, Buffer.getLine, hl]
  have e := clamp_of_le B0 ⟨b.cur.line, b.cur.col + 1⟩ (by simp [B0, hl])
    (by simp only [hg, hlen']; exact Nat.succ_le_succ hc)
  rw [hB]
  show B0.clamp (B0.clamp _) = _
  rw [e, e]

/-- After a character `c` is inserted at the cursor, the cursor's line is the text before the
cursor, `c`, and the text after it. -/
theorem getLine_insertChar (b : Buffer) (c : Char) (h : 1 ≤ b.lines.size) :
    (b.insertChar c).getLine b.cur.line =
      String.ofList ((b.getLine b.cur.line).toList.take b.cur.col) ++ String.singleton c ++
        String.ofList ((b.getLine b.cur.line).toList.drop b.cur.col) := by
  have hl := (cur_bounds b h).1
  simp [Buffer.insertChar, insertInline_def, Buffer.setCursor, Buffer.getLine, hl]

/-- A position is before the same position further right on its line. -/
private theorem pos_le (p : Pos) (k : Nat) : decide (p ≤ ⟨p.line, p.col + k⟩) = true := by
  obtain ⟨L, C⟩ := p
  show (compare (⟨L, C⟩ : Pos) ⟨L, C + k⟩).isLE = true
  show (match compare L L with
    | .eq => compare C (C + k)
    | o => o).isLE = true
  rw [Nat.compare_eq_eq.mpr rfl]
  simp only [Ordering.isLE_iff_ne_gt, Nat.compare_eq_gt]
  omega

/-- Setting element `L` does not change the part before it. -/
private theorem extract_set_left {α : Type} (a : Array α) (L : Nat) (v : α) :
    (a.set! L v).extract 0 L = a.extract 0 L := by
  apply Array.ext
  · simp
  · intro i h1 h2
    simp at h1 h2
    simp only [Array.getElem_extract, Array.set!_eq_setIfInBounds]
    rw [Array.getElem_setIfInBounds_ne _ (by omega)]

/-- Setting element `L` does not change the part after it. -/
private theorem extract_set_right {α : Type} (a : Array α) (L : Nat) (v : α) :
    (a.set! L v).extract (L + 1) (a.set! L v).size = a.extract (L + 1) a.size := by
  apply Array.ext
  · simp
  · intro i h1 h2
    simp at h1 h2
    simp only [Array.getElem_extract, Array.set!_eq_setIfInBounds]
    rw [Array.getElem_setIfInBounds_ne _ (by omega)]

/-- A join of two lines as the buffer computes it (an element erased, then one set) has one
element fewer. -/
private theorem size_join (a : Array String) (i j : Nat) (s : String) (h : i < a.size) :
    ((a.eraseIdxIfInBounds i).set! j s).size = a.size - 1 := by
  simp [Array.set!_eq_setIfInBounds, Array.eraseIdxIfInBounds_eq, h]

/-- Splitting element `L` in two and joining the two again, as the buffer's join computes it
(element `L + 1` erased, element `L` set to the whole), gives the array back. -/
private theorem join_split (a : Array String) (L : Nat) (l r : String) (hl : L < a.size) :
    ((a.extract 0 L ++ #[l, r] ++ a.extract (L + 1) a.size).eraseIdxIfInBounds (L + 1)).set! L
      a[L] = a := by
  apply Array.toList_inj.mp
  have htake : (a.toList.take L).length = L := by simp; omega
  simp only [Array.set!_eq_setIfInBounds, Array.toList_setIfInBounds,
    Array.toList_eraseIdxIfInBounds, Array.toList_append, Array.toList_extract,
    List.extract_eq_take_drop, List.drop_zero, Nat.sub_zero, List.append_assoc]
  rw [List.take_of_length_le (l := List.drop (L + 1) a.toList) (by simp)]
  rw [List.eraseIdx_append_of_length_le (by omega), htake, Nat.add_sub_cancel_left]
  rw [List.set_append_right _ _ (by omega), htake, Nat.sub_self]
  simp only [List.cons_append, List.eraseIdx_cons_succ, List.eraseIdx_cons_zero, List.set_cons_zero,
    List.nil_append]
  rw [show a[L] = a.toList[L]'(by simpa using hl) from (Array.getElem_toList ..).symm,
    ← List.drop_eq_getElem_cons, List.take_append_drop]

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

/-- Splitting the line at the cursor (`Buffer.insertNewline`) leaves a valid buffer, whatever the
buffer. -/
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
  have hl := (cur_bounds b h).1
  rw [backspace_def]
  dsimp only
  split
  · apply valid_setCursor
    simpa using h
  · split
    · apply valid_setCursor
      rw [size_join _ _ _ _ hl]
      omega
    · exact valid_setCursor b _ h

/-- Delete keeps the buffer valid, also when it joins two lines. -/
theorem valid_delete (b : Buffer) (h : 1 ≤ b.lines.size) : Valid b.delete := by
  rw [delete_def]
  dsimp only
  split
  · apply valid_setCursor
    simpa using h
  · split
    · rename_i hn
      apply valid_setCursor
      rw [size_join _ _ _ _ (by simpa [Buffer.lineCount] using hn)]
      simp only [Buffer.lineCount] at hn
      omega
    · exact valid_setCursor b _ h

/-- Deleting any range, whatever its ends (they are clamped first), keeps the buffer valid. -/
theorem valid_deleteRange (b : Buffer) (a c : Pos) (h : 1 ≤ b.lines.size) :
    Valid (b.deleteRange a c) := by
  rw [deleteRange_def]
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
theorem lineCount_insertInline (b : Buffer) (t : String) :
    (b.insertInline t).lineCount = b.lineCount := by
  simp [Buffer.insertInline, Buffer.lineCount, Buffer.setCursor]

/-- Splitting the line at the cursor adds exactly one line. -/
theorem lineCount_insertNewline (b : Buffer) (h : 1 ≤ b.lines.size) :
    b.insertNewline.lineCount = b.lineCount + 1 := by
  have := (cur_bounds b h).1
  simp only [Buffer.insertNewline, Buffer.lineCount, Buffer.setCursor, Array.size_append,
    List.size_toArray, List.length_cons, List.length_nil, Array.size_extract]
  omega

/-- Inserting text adds one line for each line break in it: the pieces of `t` between its line
breaks, less one. -/
theorem lineCount_insertText (b : Buffer) (t : String) (h : 1 ≤ b.lines.size) :
    (b.insertText t).lineCount = b.lineCount + ((t.splitOn "\n").length - 1) := by
  have := (cur_bounds b h).1
  unfold Buffer.insertText
  split
  · rename_i heq; simp [heq]
  · rename_i heq; rw [heq, lineCount_insertInline b _]; rfl
  · rename_i first rest hne heq
    have hr : rest ≠ [] := fun h0 => hne (by rw [h0])
    have hl : rest.length ≠ 0 := by simpa using hr
    rw [heq]
    simp only [Buffer.lineCount, Buffer.setCursor, Array.size_append, List.size_toArray,
      List.length_cons, List.length_nil, Array.size_extract, List.length_dropLast]
    omega

/-- Inserting a character at the cursor (`Buffer.insertChar`) and then deleting the character
before the cursor (`Buffer.backspace`) gives back the lines and the cursor. The editor's Backspace
is `Indent.backspace`, which agrees with this one except after a space in the leading spaces
(`IdeilProofs.Edit.Indent.insertChar_backspace`). -/
theorem insertChar_backspace (b : Buffer) (c : Char) (h : 1 ≤ b.lines.size) :
    (b.insertChar c).backspace.lines = b.lines ∧ (b.insertChar c).backspace.cur = b.cur := by
  obtain ⟨hl, hc⟩ := cur_bounds b h
  generalize hp : b.cur = p at hl hc
  generalize hL : b.getLine p.line = line at hc
  have hget : b.lines[p.line]'hl = line := by
    rw [← hL]; simp [Buffer.getLine, Array.getD, hl]
  let line' := String.ofList (line.toList.take p.col) ++ String.singleton c ++
    String.ofList (line.toList.drop p.col)
  have hlen' : line'.length = line.length + 1 := by
    simp [line', ← String.length_toList]; omega
  let b1 : Buffer := { b with lines := b.lines.set! p.line line' }
  have hb1 : b.insertChar c = b1.setCursor ⟨p.line, p.col + 1⟩ := by
    simp [Buffer.insertChar, insertInline_def, hp, hL, b1, line']
  have hb1l : b1.lines.size = b.lines.size := by simp [b1]
  have hb1g : b1.getLine p.line = line' := by simp [b1, Buffer.getLine, hl]
  have hcur1 : (b.insertChar c).cur = ⟨p.line, p.col + 1⟩ := by
    rw [hb1]
    show b1.clamp (b1.clamp _) = _
    have e := clamp_of_le b1 ⟨p.line, p.col + 1⟩ (by simp [hb1l, hl]) (by simp [hb1g, hlen']; omega)
    rw [e, e]
  have hBl : (b.insertChar c).lines = b1.lines := by rw [hb1]; rfl
  have hBg : (b.insertChar c).getLine p.line = line' := by
    rw [← hb1g]; simp only [Buffer.getLine, hBl]
  have hcs : line.toList.length = line.length := String.length_toList
  have hs : String.ofList (List.take p.col line'.toList ++ List.drop (p.col + 1) line'.toList) =
      line := by
    have hcs1 : line'.toList = line.toList.take p.col ++ (c :: line.toList.drop p.col) := by
      simp [line']
    have hlt : (line.toList.take p.col).length = p.col := by simp; omega
    have hd : List.drop (p.col + 1) (line.toList.take p.col ++ c :: line.toList.drop p.col) =
        line.toList.drop p.col := by
      rw [List.drop_append, hlt, List.drop_of_length_le (by omega)]
      simp
    rw [hcs1, List.take_left' hlt, hd, List.take_append_drop, String.ofList_toList]
  rw [backspace_def]
  dsimp only
  rw [hcur1]
  simp only [Nat.add_sub_cancel, show p.col + 1 > 0 from Nat.succ_pos _, ↓reduceIte, hBg, hs]
  have hlines : (b.insertChar c).lines.set! p.line line = b.lines := by
    rw [hBl]
    apply Array.ext
    · simp [b1]
    · intro i h1 h2
      by_cases hi : p.line = i
      · subst hi; simp [b1, hget]
      · simp only [b1, Array.set!_eq_setIfInBounds]
        rw [Array.getElem_setIfInBounds_ne _ hi, Array.getElem_setIfInBounds_ne _ hi]
        simpa using h2
  refine ⟨hlines, ?_⟩
  let b2 : Buffer := { b.insertChar c with lines := (b.insertChar c).lines.set! p.line line }
  have hb2l : b2.lines = b.lines := hlines
  have e := clamp_of_le b2 ⟨p.line, p.col⟩ (by simp [hb2l, hl])
    (by simp only [Buffer.getLine, hb2l]; simp only [Buffer.getLine] at hL; rw [hL]; exact hc)
  show b2.clamp (b2.clamp _) = _
  rw [e, e]

/-- Splitting the line at the cursor (`Buffer.insertNewline`) and then the buffer's backspace at
the new line's start, which joins the two lines, gives back the lines and the cursor. The editor's
Enter is this split only when it adds no indentation and drops no space
(`IdeilProofs.Edit.Indent.insertNewline_backspace`). -/
theorem insertNewline_backspace (b : Buffer) (h : 1 ≤ b.lines.size) :
    b.insertNewline.backspace.lines = b.lines ∧ b.insertNewline.backspace.cur = b.cur := by
  obtain ⟨hl, hc⟩ := cur_bounds b h
  generalize hp : b.cur = p at hl hc
  generalize hL : b.getLine p.line = line at hc
  have hget : b.lines[p.line]'hl = line := by
    rw [← hL]; simp [Buffer.getLine, Array.getD, hl]
  have hcs : line.toList.length = line.length := String.length_toList
  let l := String.ofList (line.toList.take p.col)
  let r := String.ofList (line.toList.drop p.col)
  have hlr : l ++ r = line := by
    simp only [l, r, ← String.ofList_append, List.take_append_drop, String.ofList_toList]
  have hll : l.length = p.col := by simp [l]; omega
  let L1 := b.lines.extract 0 p.line ++ #[l, r] ++ b.lines.extract (p.line + 1) b.lines.size
  have hL1s : L1.size = b.lines.size + 1 := by simp [L1]; omega
  have hm : min p.line b.lines.size = p.line := by omega
  have hL1a : L1.getD p.line "" = l := by
    simp [L1, Array.getD, hm]
  have hL1b : L1.getD (p.line + 1) "" = r := by
    simp [L1, Array.getD, hm]
    intro; omega
  have hB : b.insertNewline = ({ b with lines := L1 } : Buffer).setCursor ⟨p.line + 1, 0⟩ := by
    rw [insertNewline_def, hp, hL]
  have hBcur : b.insertNewline.cur = ⟨p.line + 1, 0⟩ := by
    rw [hB]
    let B0 : Buffer := { b with lines := L1 }
    have e := clamp_of_le B0 ⟨p.line + 1, 0⟩ (by simp [B0, hL1s]; omega) (by simp)
    show B0.clamp (B0.clamp _) = _
    rw [e, e]
  have hBl : b.insertNewline.lines = L1 := by rw [hB]; rfl
  rw [backspace_def]
  dsimp only
  rw [hBcur]
  simp only [Nat.lt_irrefl, ↓reduceIte, show p.line + 1 > 0 from Nat.succ_pos _,
    Nat.add_sub_cancel, Buffer.getLine, hBl, hL1a, hL1b, hlr, Buffer.lineLen, hll]
  have hlines : (L1.eraseIdxIfInBounds (p.line + 1)).set! p.line line = b.lines := by
    rw [← hget]; exact join_split b.lines p.line l r hl
  rw [hlines]
  refine ⟨rfl, ?_⟩
  let B2 : Buffer := { b.insertNewline with lines := b.lines }
  have e := clamp_of_le B2 ⟨p.line, p.col⟩ (by simp [B2, hl])
    (by simp only [B2, Buffer.getLine] at hL ⊢; rw [hL]; exact hc)
  show B2.clamp (B2.clamp _) = _
  rw [e, e]

/-- Deleting the range an insertion without a line break just filled (from the old cursor to the
new one) gives back the lines. -/
theorem insertInline_deleteRange (b : Buffer) (t : String) (h : 1 ≤ b.lines.size) :
    ((b.insertInline t).deleteRange b.cur (b.insertInline t).cur).lines = b.lines := by
  obtain ⟨hl, hc⟩ := cur_bounds b h
  generalize hp : b.cur = p at hl hc
  generalize hL : b.getLine p.line = line at hc
  have hget : b.lines[p.line]'hl = line := by
    rw [← hL]; simp [Buffer.getLine, Array.getD, hl]
  have hcs : line.toList.length = line.length := String.length_toList
  let l := String.ofList (line.toList.take p.col)
  let r := String.ofList (line.toList.drop p.col)
  have hlr : l ++ r = line := by
    simp only [l, r, ← String.ofList_append, List.take_append_drop, String.ofList_toList]
  have hll : l.toList.length = p.col := by simp [l]; omega
  let line' := l ++ t ++ r
  have hlen' : line'.length = line.length + t.length := by
    simp only [line', String.length_append, ← hlr]; omega
  let B0 : Buffer := { b with lines := b.lines.set! p.line line' }
  have hB : b.insertInline t = B0.setCursor ⟨p.line, p.col + t.length⟩ := by
    rw [insertInline_def, hp, hL]
  have hB0l : B0.lines.size = b.lines.size := by simp [B0]
  have hB0g : B0.getLine p.line = line' := by simp [B0, Buffer.getLine, hl]
  have eB0 := clamp_of_le B0 ⟨p.line, p.col + t.length⟩ (by simp [hB0l, hl])
    (by simp only [hB0g, hlen']; omega)
  have hBcur : (b.insertInline t).cur = ⟨p.line, p.col + t.length⟩ := by
    rw [hB]; show B0.clamp (B0.clamp _) = _; rw [eB0, eB0]
  have hBl : (b.insertInline t).lines = B0.lines := by rw [hB]; rfl
  let B := b.insertInline t
  have hBg : B.getLine p.line = line' := by
    simp only [B, Buffer.getLine, hBl]; exact hB0g
  have ea : B.clamp p = p := clamp_of_le B p (by simp [B, hBl, hB0l, hl])
    (by rw [hBg, hlen']; omega)
  have ec : B.clamp ⟨p.line, p.col + t.length⟩ = ⟨p.line, p.col + t.length⟩ :=
    clamp_of_le B _ (by simp [B, hBl, hB0l, hl]) (by simp only [hBg, hlen']; omega)
  have hset : b.lines.set! p.line line = b.lines := by
    apply Array.ext
    · simp
    · intro i h1 h2
      by_cases hi : p.line = i
      · subst hi; simp [hget]
      · simp only [Array.set!_eq_setIfInBounds]; rw [Array.getElem_setIfInBounds_ne _ hi]
  rw [hBcur]
  show (B.deleteRange p ⟨p.line, p.col + t.length⟩).lines = b.lines
  rw [deleteRange_def]
  unfold Buffer.ordered
  simp only [ea, ec, pos_le, ↓reduceIte]
  split
  · rename_i heq
    obtain ⟨L, C⟩ := p
    simp [BEq.beq, Ideil.Core.instBEqPos.beq] at heq
    have ht : t = "" := heq
    show B.lines = b.lines
    have hBl' : B.lines = b.lines.set! L line' := hBl
    rw [hBl']
    simp only [line', ht, String.append_empty, hlr, hset]
  · have hl2 : String.ofList ((B.getLine p.line).toList.take p.col) = l := by
      rw [hBg]
      simp only [line', String.toList_append, List.append_assoc]
      rw [List.take_left' hll, String.ofList_toList]
    have hr2 : String.ofList ((B.getLine p.line).toList.drop (p.col + t.length)) = r := by
      rw [hBg]
      simp only [line', String.toList_append, List.append_assoc]
      rw [← List.append_assoc, List.drop_left' (by simp [hll, String.length_toList]),
        String.ofList_toList]
    simp only [Buffer.setCursor, hl2, hr2, hlr]
    have hBl' : B.lines = b.lines.set! p.line line' := hBl
    rw [hBl', extract_set_left, extract_set_right, ← hget]
    exact extract_split b.lines p.line hl

-- The statements are not vacuous: a buffer of two lines, edited with the buffer's operations,
-- keeps the invariant, and the round trips hold on it (evaluated).
#guard
  let b := (Buffer.ofString "ab\ncd").setCursor ⟨1, 1⟩
  (b.insertChar 'x').backspace.lines == b.lines && b.insertNewline.backspace.lines == b.lines &&
    b.insertNewline.lineCount == 3 && (b.insertText "p\nq\nr").lineCount == 4 &&
    ((b.insertInline "yz").deleteRange b.cur (b.insertInline "yz").cur).lines == b.lines
example : Valid (Buffer.ofString "") := valid_ofString ""

end IdeilProofs.Core.Buffer
