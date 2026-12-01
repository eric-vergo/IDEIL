/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Edit.Indent
import IdeilProofs.Core.Buffer

/-!
# Enter and Backspace in the editor

These are properties of `Ideil.Edit.Indent.insertNewline` and `Ideil.Edit.Indent.backspace`. The
Enter and Backspace keys of the editor run these functions when nothing is selected
(`State.plainKey`):

* Enter splits the line at the cursor. It gives the new line the indentation of the line, with two
  more columns after a block opener such as `by` or `:=`. It drops the spaces that followed the
  cursor.
* Backspace in the leading spaces deletes back to the previous 2-column stop.

The two keys keep the invariant of the buffer, and Enter adds exactly one line.

Enter and then Backspace give back the text when Enter added no indentation and dropped no space.
That is, the line has no indentation, the text before the cursor opens no block, and no space
follows the cursor. A typed character and then Backspace give back the text when the character is
not a space typed in the leading spaces. In the leading spaces, Backspace deletes to the stop.
Without these hypotheses, the round trips can fail. The examples at the end of the file evaluate
cases where they fail.

This module does not cover what a key does with a selection. It also does not cover the
abbreviation input before the text is typed.

## Main statements

* `IdeilProofs.Edit.Indent.backspace_def`: the test of Backspace for "only spaces before the
  cursor" cuts the line through the hint of the buffer. It is the same as the test on the
  characters of the line.
* `IdeilProofs.Edit.Indent.sliceOpensBlock_eq`, `opensBlock_def`: the block-opener test reads the
  text in place from its two ends. It is the same as the test on the list of its characters.
* `IdeilProofs.Edit.Indent.insertNewline_def`: Enter cuts the line through the hint of the buffer
  and copies the two parts from its bytes. It is the same as Enter on the characters of the line.
* `IdeilProofs.Edit.Indent.valid_insertNewline`, `valid_backspace`: Enter and Backspace keep the
  buffer valid.
* `IdeilProofs.Edit.Indent.lineCount_insertNewline`: Enter adds exactly one line.
* `IdeilProofs.Edit.Indent.cur_insertNewline`: after Enter, the cursor is on the new line, at the
  indentation that Enter gave it.
* `IdeilProofs.Edit.Indent.insertNewline_eq`: if there is no indentation to add and no space to
  drop, then Enter splits the line at the cursor and does nothing else.
* `IdeilProofs.Edit.Indent.insertNewline_backspace`: under those hypotheses, Enter and then
  Backspace give back the lines and the cursor.
* `IdeilProofs.Edit.Indent.insertChar_backspace`: a typed character and then Backspace give back the
  lines and the cursor. The character must not be a space typed in the leading spaces. -/

namespace IdeilProofs.Edit.Indent

open Ideil.Core Ideil.Edit IdeilProofs.Core.Buffer
open Ideil.Core.Text (leadingSpaces)

/-- A line has no leading spaces exactly when it does not start with a space. -/
private theorem leadingSpaces_eq_zero (s : String) :
    leadingSpaces s = 0 ↔ s.toList.head? ≠ some ' ' := by
  have h1 : leadingSpaces s = 0 ↔ (s.takeWhile (· == ' ')).isEmpty = true := by
    rw [String.Slice.isEmpty_eq]; simp [leadingSpaces]
  rw [h1, String.isEmpty_takeWhile, String.startsWith_bool_eq_head?]
  rcases s.toList.head? with _ | c <;> simp

/-- Inserting into a list at an index within it puts the element between the part before and
the part after. -/
private theorem insertIdx_eq_take_drop {α : Type} : ∀ (l : List α) (i : Nat) (x : α), i ≤ l.length →
    l.insertIdx i x = l.take i ++ x :: l.drop i
  | l, 0, x, _ => by simp [List.insertIdx_zero]
  | [], _ + 1, _, h => by simp at h
  | a :: l, i + 1, x, h => by
    rw [List.insertIdx_succ_cons, insertIdx_eq_take_drop l i x (by simp at h; omega)]
    simp

/-- The editor's Enter builds its lines by inserting the new line after line `L` and setting
line `L`: that is the array split at `L`. -/
private theorem insert_set_eq_split (a : Array String) (L : Nat) (l r : String) (hl : L < a.size) :
    (a.insertIdxIfInBounds (L + 1) r).set! L l =
      a.extract 0 L ++ #[l, r] ++ a.extract (L + 1) a.size := by
  apply Array.toList_inj.mp
  have htake : (a.toList.take L).length = L := by simp; omega
  have hins : a.insertIdxIfInBounds (L + 1) r = a.insertIdx (L + 1) r (by omega) := by
    simp [Array.insertIdxIfInBounds, show L + 1 ≤ a.size by omega]
  rw [hins]
  simp only [Array.set!_eq_setIfInBounds, Array.toList_setIfInBounds, Array.toList_insertIdx,
    Array.toList_append, Array.toList_extract, List.extract_eq_take_drop, List.drop_zero,
    Nat.sub_zero, List.append_assoc]
  rw [insertIdx_eq_take_drop _ _ _ (by simp; omega),
    List.take_of_length_le (l := List.drop (L + 1) a.toList) (by simp),
    List.take_add_one, List.append_assoc]
  rw [List.set_append_right _ _ (by omega), htake, Nat.sub_self,
    List.getElem?_eq_getElem (by simpa using hl)]
  simp

/-- The first `k` characters of a list that does not start with a space are all spaces only when
there are none. -/
private theorem take_space_nil (cs : List Char) (k : Nat) (h0 : cs.head? ≠ some ' ')
    (h : (cs.take k).all (· == ' ') = true) : cs.take k = [] := by
  rcases cs with _ | ⟨x, t⟩
  · simp
  · rcases k with _ | k
    · simp
    · simp only [List.head?_cons, ne_eq, Option.some.injEq] at h0
      simp [h0] at h

/-- Dropping the leading spaces of a list that does not start with one changes nothing. -/
private theorem dropWhile_space (cs : List Char) (h : cs.head? ≠ some ' ') :
    cs.dropWhile (· == ' ') = cs := by
  rcases cs with _ | ⟨x, t⟩
  · rfl
  · simp only [List.head?_cons, ne_eq, Option.some.injEq] at h
    simp [h]

/-- No spaces is the empty string. -/
private theorem spaces_zero : Ideil.Core.Text.spaces 0 = "" := rfl

/-- Enter's new line without an indent is its right part alone, which is that part joined to no
spaces. -/
private theorem ite_spaces_append (n : Nat) (x : String) :
    (if n = 0 then x else Ideil.Core.Text.spaces n ++ x) = Ideil.Core.Text.spaces n ++ x := by
  split <;> simp_all [spaces_zero]

/-- Backspace, written with lists of characters. Its test reads the part of the line before the
position found through the hint of the buffer (`Text.posOfCol`). For each hint, this part is the
first `p.col` characters of the line (`IdeilProofs.Core.Text.posOfCol_splits`). -/
theorem backspace_def (b : Buffer) :
    Indent.backspace b =
      let p := b.cur
      let cs := (b.getLine p.line).toList
      if p.col > 0 && (cs.take p.col).all (· == ' ') then
        b.deleteRange ⟨p.line, (p.col - 1) / Indent.unit * Indent.unit⟩ p
      else b.backspace := by
  simp only [Indent.backspace, String.Slice.all_bool_eq,
    (IdeilProofs.Core.Text.posOfCol_splits _ _ _).copy_sliceTo_eq, String.toList_ofList]

/-- The editor runs the block-opener test on a slice (`Indent.sliceOpensBlock`), and reads the
slice in place from its two ends. This test is the same as the test on the list of its characters.
Drop the trailing whitespace of the text. Then the test is true in two cases:

* the text is exactly `·` after its leading whitespace is also dropped;
* the text ends with an opener that is not the tail of a longer identifier.
-/
theorem sliceOpensBlock_eq (l : String.Slice) :
    Indent.sliceOpensBlock l =
      let t := (l.copy.toList.reverse.dropWhile (·.isWhitespace)).reverse
      if t.dropWhile (·.isWhitespace) == ['·'] then true else
      Indent.openers.any fun o =>
        let oc := o.toList
        let n := oc.length
        let isWord := match oc.head? with | some c => c.isAlpha | none => false
        t.length ≥ n && t.drop (t.length - n) == oc &&
          (!isWord || match (t.take (t.length - n)).getLast? with
            | some c => !Indent.identChar c
            | none => true) := by
  have ht := IdeilProofs.Support.toList_copy_dropEndWhile l Char.isWhitespace
  have hu := IdeilProofs.Support.toList_copy_dropWhile (l.dropEndWhile Char.isWhitespace)
    Char.isWhitespace
  have hdot : (((l.dropEndWhile Char.isWhitespace).dropWhile Char.isWhitespace).utf8ByteSize ==
        "·".utf8ByteSize &&
      ((l.dropEndWhile Char.isWhitespace).dropWhile Char.isWhitespace).copy == "·") =
      ((l.copy.toList.reverse.dropWhile (·.isWhitespace)).reverse.dropWhile (·.isWhitespace) ==
        ['·']) := by
    rw [← String.Slice.utf8ByteSize_copy]
    by_cases h : ((l.dropEndWhile Char.isWhitespace).dropWhile Char.isWhitespace).copy = "·"
    · rw [h, ← ht, ← hu, h]; rfl
    · have h2 : ¬ (((l.copy.toList.reverse.dropWhile (·.isWhitespace)).reverse.dropWhile
          (·.isWhitespace)) = ['·']) := by
        rw [← ht, ← hu]; intro h'; exact h (String.toList_injective h')
      rw [beq_eq_false_iff_ne.mpr h, beq_eq_false_iff_ne.mpr h2, Bool.and_false]
  unfold Indent.sliceOpensBlock
  simp only [hdot, IdeilProofs.Support.endsWith_string_eq, IdeilProofs.Support.not_endsWith_dropEnd,
    ht, String.length_toList]
  rfl

/-- The block-opener test on a string is the test on the list of its characters
(`sliceOpensBlock_eq`). -/
theorem opensBlock_def (l : String) :
    Indent.opensBlock l =
      let t := (l.toList.reverse.dropWhile (·.isWhitespace)).reverse
      if t.dropWhile (·.isWhitespace) == ['·'] then true else
      Indent.openers.any fun o =>
        let oc := o.toList
        let n := oc.length
        let isWord := match oc.head? with | some c => c.isAlpha | none => false
        t.length ≥ n && t.drop (t.length - n) == oc &&
          (!isWord || match (t.take (t.length - n)).getLast? with
            | some c => !Indent.identChar c
            | none => true) := by
  rw [Indent.opensBlock, sliceOpensBlock_eq, String.copy_toSlice]

/-- The block-opener test on a slice is the test on its copy. -/
private theorem sliceOpensBlock_copy (l : String.Slice) :
    Indent.sliceOpensBlock l = Indent.opensBlock l.copy := by
  rw [sliceOpensBlock_eq, opensBlock_def]

/-- The editor calculates the indent of the line that Enter makes through the hint of the buffer
(`Indent.newlineIndent`). This indent is the same as the indent calculated on the characters of
the line. -/
theorem newlineIndent_def (b : Buffer) (p : Pos) :
    Indent.newlineIndent b p =
      leadingSpaces (b.getLine p.line) +
        (if Indent.opensBlock (String.ofList ((b.getLine p.line).toList.take p.col)) then
          Indent.unit else 0) := by
  simp only [Indent.newlineIndent, Indent.indentAfter, sliceOpensBlock_copy,
    (IdeilProofs.Core.Text.posOfCol_splits _ _ _).copy_sliceTo_eq]

/-- The editor runs Enter as `Indent.insertNewline`. This function cuts the line through the hint
of the buffer, and reads and copies the parts from its bytes. It is the same as Enter calculated
on the characters of the line:

* the part before the cursor;
* the part after the cursor, without its leading spaces;
* the indent of the new line.

If only spaces are before the cursor, this indent is the indent of the line. If not, it is the
indent from `newlineIndent`. -/
theorem insertNewline_def (b : Buffer) :
    Indent.insertNewline b =
      let p := b.cur
      let line := b.getLine p.line
      let cs := line.toList
      let left := cs.take p.col
      let right := (cs.drop p.col).dropWhile (· == ' ')
      let blankLeft := left.all (· == ' ')
      let n := if blankLeft then leadingSpaces line else
        leadingSpaces line + (if Indent.opensBlock (String.ofList left) then Indent.unit else 0)
      let l := if blankLeft then "" else String.ofList left
      let r := Ideil.Core.Text.spaces n ++ String.ofList right
      ({ b with lines := (b.lines.insertIdxIfInBounds (p.line + 1) r).set! p.line l }).setCursor
        ⟨p.line + 1, n⟩ := by
  have hs := IdeilProofs.Core.Text.posOfCol_splits (b.getLine b.cur.line) b.cur.col b.hint
  have hr : (((b.getLine b.cur.line).sliceFrom
      (Text.posOfCol (b.getLine b.cur.line) b.cur.col b.hint)).dropWhile (· == ' ')).copy =
      String.ofList (((b.getLine b.cur.line).toList.drop b.cur.col).dropWhile (· == ' ')) := by
    apply String.toList_injective
    rw [IdeilProofs.Support.toList_copy_dropWhile, hs.copy_sliceFrom_eq, String.toList_ofList,
      String.toList_ofList]
  simp only [Indent.insertNewline, Indent.indentAfter, String.Slice.all_bool_eq,
    sliceOpensBlock_copy, hs.copy_sliceTo_eq, hr, String.toList_ofList, ite_spaces_append]

/-- At column 0 the editor's Backspace is the buffer's (which joins the line to the one above). -/
private theorem backspace_of_col_zero (b : Buffer) (h : b.cur.col = 0) :
    Indent.backspace b = b.backspace := by
  rw [backspace_def]
  simp [h]

/-- In a buffer that has a line, the Enter key of the editor gives a valid buffer. Enter puts the
cursor on the new line at its indentation. -/
theorem valid_insertNewline (b : Buffer) (h : 1 ≤ b.lines.size) :
    Valid (Indent.insertNewline b) := by
  rw [insertNewline_def]
  dsimp only
  rw [insert_set_eq_split _ _ _ _ (cur_bounds b h).1]
  apply valid_setCursor
  simp only [Array.size_append, List.size_toArray, List.length_cons, List.length_nil,
    Array.size_extract]
  omega

/-- In a buffer that has a line, the Enter key of the editor adds exactly one line. -/
theorem lineCount_insertNewline (b : Buffer) (h : 1 ≤ b.lines.size) :
    (Indent.insertNewline b).lineCount = b.lineCount + 1 := by
  have := (cur_bounds b h).1
  rw [insertNewline_def]
  dsimp only
  rw [insert_set_eq_split _ _ _ _ this]
  simp only [Buffer.lineCount, Buffer.setCursor, Array.size_append, List.size_toArray,
    List.length_cons, List.length_nil, Array.size_extract]
  omega

/-- In a buffer that has a line, the Backspace key of the editor gives a valid buffer. This is
also true when it deletes to a 2-column stop or joins two lines. -/
theorem valid_backspace (b : Buffer) (h : 1 ≤ b.lines.size) : Valid (Indent.backspace b) := by
  rw [backspace_def]
  dsimp only
  split
  · exact valid_deleteRange b _ _ h
  · exact IdeilProofs.Core.Buffer.valid_backspace b h

/-- Take a buffer `b` whose cursor is on one of its lines. Replace that line with two lines: `l`,
and `n` spaces followed by `rest`. Then set the cursor at column `n` of the second line. The cursor
of the result is at that position. -/
private theorem cur_setCursor_split (b : Buffer) (hl : b.cur.line < b.lines.size) (l : String)
    (n : Nat) (rest : String) :
    (({ b with lines := b.lines.extract 0 b.cur.line ++ #[l, Ideil.Core.Text.spaces n ++ rest] ++
        b.lines.extract (b.cur.line + 1) b.lines.size } : Buffer).setCursor
        ⟨b.cur.line + 1, n⟩).cur = ⟨b.cur.line + 1, n⟩ := by
  let B0 : Buffer := { b with lines := b.lines.extract 0 b.cur.line ++
    #[l, Ideil.Core.Text.spaces n ++ rest] ++ b.lines.extract (b.cur.line + 1) b.lines.size }
  have hm : min b.cur.line b.lines.size = b.cur.line := by omega
  have e := clamp_of_le B0 ⟨b.cur.line + 1, n⟩ (by simp [B0]; omega)
    (by
      simp only [B0, Buffer.getLine, Array.getD, Array.size_append, Array.size_extract, hm,
        List.size_toArray, List.length_cons, List.length_nil]
      rw [dite_eq_left (by omega)]
      simp [Ideil.Core.Text.spaces, hm])
  show B0.clamp (B0.clamp _) = _
  rw [e, e]

/-- In a buffer that has a line, the Enter key of the editor puts the cursor on the new line. The
cursor is at the indentation that Enter gave the line. If only spaces are before the cursor, this
is the indentation of the line. If not, it is the indentation from `newlineIndent`. That is the
indentation of the line, with two more columns after a block opener. -/
theorem cur_insertNewline (b : Buffer) (h : 1 ≤ b.lines.size) :
    (Indent.insertNewline b).cur =
      ⟨b.cur.line + 1,
        if ((b.getLine b.cur.line).toList.take b.cur.col).all (· == ' ') then
          leadingSpaces (b.getLine b.cur.line)
        else Indent.newlineIndent b b.cur⟩ := by
  rw [insertNewline_def, newlineIndent_def]
  dsimp only
  rw [insert_set_eq_split _ _ _ _ (cur_bounds b h).1]
  exact cur_setCursor_split b (cur_bounds b h).1 _ _ _

/-- Take a buffer that has a line, with three conditions:

* the line of the cursor has no indentation;
* the text before the cursor opens no block;
* no space follows the cursor.

Then the Enter key of the editor splits the line at the cursor and does nothing else. The result
is the text of the line up to the cursor, and then the rest of the line as a new line below it.
The cursor is at the start of that new line. -/
theorem insertNewline_eq (b : Buffer) (h : 1 ≤ b.lines.size)
    (hind : leadingSpaces (b.getLine b.cur.line) = 0)
    (hopen : Indent.opensBlock (String.ofList ((b.getLine b.cur.line).toList.take b.cur.col)) =
      false)
    (hsp : ((b.getLine b.cur.line).toList.drop b.cur.col).head? ≠ some ' ') :
    Indent.insertNewline b =
      ({ b with
          lines := b.lines.extract 0 b.cur.line ++
            #[String.ofList ((b.getLine b.cur.line).toList.take b.cur.col),
              String.ofList ((b.getLine b.cur.line).toList.drop b.cur.col)] ++
            b.lines.extract (b.cur.line + 1) b.lines.size } : Buffer).setCursor
        ⟨b.cur.line + 1, 0⟩ := by
  have h0 : (b.getLine b.cur.line).toList.head? ≠ some ' ' := (leadingSpaces_eq_zero _).mp hind
  rw [insertNewline_def]
  dsimp only
  rw [insert_set_eq_split _ _ _ _ (cur_bounds b h).1, dropWhile_space _ hsp]
  by_cases hb : ((b.getLine b.cur.line).toList.take b.cur.col).all (· == ' ') = true
  · have ht := take_space_nil _ _ h0 hb
    rw [ht] at hb ⊢
    simp only [hb, ↓reduceIte, hind, spaces_zero, String.empty_append]
  · simp only [Bool.not_eq_true] at hb
    simp only [hb, Bool.false_eq_true, ↓reduceIte, hind, hopen, Nat.zero_add,
      spaces_zero, String.empty_append]

/-- Take a buffer that has a line, with three conditions:

* the line of the cursor has no indentation;
* the text before the cursor opens no block;
* no space follows the cursor.

Then the Enter key of the editor and then its Backspace key give back the lines and the cursor.
Without these hypotheses, this can fail. Backspace then deletes the added indentation, or the join
loses the dropped spaces (see the examples below). -/
theorem insertNewline_backspace (b : Buffer) (h : 1 ≤ b.lines.size)
    (hind : leadingSpaces (b.getLine b.cur.line) = 0)
    (hopen : Indent.opensBlock (String.ofList ((b.getLine b.cur.line).toList.take b.cur.col)) =
      false)
    (hsp : ((b.getLine b.cur.line).toList.drop b.cur.col).head? ≠ some ' ') :
    (Indent.backspace (Indent.insertNewline b)).lines = b.lines ∧
      (Indent.backspace (Indent.insertNewline b)).cur = b.cur := by
  have hcol : (Indent.insertNewline b).cur.col = 0 := by
    rw [cur_insertNewline b h, newlineIndent_def]
    split <;> simp [hind, hopen]
  rw [backspace_of_col_zero _ hcol, insertNewline_eq b h hind hopen hsp]
  exact IdeilProofs.Core.Buffer.backspace_split b h

/-- In a buffer that has a line, type a character as the editor does (`Buffer.insertChar`). Then
press the Backspace key of the editor. This gives back the lines and the cursor, if one condition
is true. The character is not a space, or there is a character other than a space before the
cursor. In the other case, Backspace can delete back to the previous 2-column stop. -/
theorem insertChar_backspace (b : Buffer) (c : Char) (h : 1 ≤ b.lines.size)
    (hc : c ≠ ' ' ∨ ((b.getLine b.cur.line).toList.take b.cur.col).all (· == ' ') = false) :
    (Indent.backspace (b.insertChar c)).lines = b.lines ∧
      (Indent.backspace (b.insertChar c)).cur = b.cur := by
  have hlen : ((b.getLine b.cur.line).toList.take b.cur.col).length = b.cur.col := by
    have := (cur_bounds b h).2
    simp only [List.length_take, String.length_toList]
    omega
  have hbs : Indent.backspace (b.insertChar c) = (b.insertChar c).backspace := by
    rw [backspace_def]
    dsimp only
    rw [cur_insertChar b c h]
    have hall : (((b.insertChar c).getLine b.cur.line).toList.take (b.cur.col + 1)).all
        (· == ' ') = false := by
      rw [getLine_insertChar b c h]
      simp only [String.toList_append, String.toList_ofList, String.toList_singleton,
        List.append_assoc, List.take_append, hlen, Nat.add_sub_cancel_left, List.take_succ_cons,
        List.take_zero, List.all_append, List.all_cons, List.all_nil, Bool.and_true,
        List.take_of_length_le (Nat.le_succ_of_le (Nat.le_of_eq hlen))]
      rcases hc with hc | hc
      · simp [hc]
      · simp [hc]
    simp [hall]
  rw [hbs]
  exact IdeilProofs.Core.Buffer.insertChar_backspace b c h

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
