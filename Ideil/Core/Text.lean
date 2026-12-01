/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Small string helpers

The helpers for padding, prefix measurement and wording that some modules share. Lengths here are
**codepoints**, unless a function takes a width function. Callers that use terminal cells
(`Ideil.Term.charWidth`) or GUI points (`UiMetrics.advance`) give their own measure.

Some functions with the same name have different meanings, and are not merged on purpose:

* `isBlank`: in `Comment`, spaces only. In `Markdown`, spaces and tabs. `EditorDoc.isBlank` is an
  untitled empty tab.
* `firstLine`: in `EngineBridge`, the text up to the first newline. In `RunGit`, the first line that
  is not blank, trimmed. In `BuildPanel`, a scroll position.
* the two `ellipsize` rules: `Layout.ellipsize` keeps one cell for `…`. `UiMetrics.ellipsize` keeps
  the real advance of `…`, and gives `""` when nothing else fits. Both keep the prefix of
  `takeWithin`, in one pass over the start of the text.
-/

namespace Ideil.Core.Text

/-- `n` spaces. -/
def spaces (n : Nat) : String := "".pushn ' ' n

/-- `s` followed by spaces up to `n` codepoints (unchanged when already as long). -/
def padRight (s : String) (n : Nat) : String := s.pushn ' ' (n - s.length)

/-- Spaces before `s` up to `n` codepoints (unchanged when already as long). -/
def padLeft (s : String) (n : Nat) : String := spaces (n - s.length) ++ s

/-- The longest prefix of `cs` whose measures (`adv`) add up to at most `budget`. -/
def takeWithin (adv : Char → Nat) (cs : List Char) (budget : Nat) : List Char := Id.run do
  let mut out : List Char := []
  let mut used := 0
  for c in cs do
    let a := adv c
    if used + a > budget then break
    out := c :: out
    used := used + a
  return out.reverse

/-- `"1 goal"`, `"2 goals"`. `many` is for an irregular plural (`plural n "match" "matches"`). -/
def plural (n : Nat) (one : String) (many : String := one ++ "s") : String :=
  s!"{n} {if n == 1 then one else many}"

/-- The number of leading spaces, in time proportional to that number (the function does not read
the rest of a long line). Tabs do not count, because Lean source indents with spaces. -/
def leadingSpaces (l : String) : Nat := (l.takeWhile (· == ' ')).utf8ByteSize

/-- Newlines replaced by spaces (one row on the screen). -/
def oneLine (s : String) : String := s.map fun c => if c == '\n' then ' ' else c

/-- The first `n` codepoints of `s` (all of `s` when it is shorter), in time proportional to `n`.
Thus, a row that shows the start of a message never reads the rest of a long message. -/
def prefixOf (s : String) (n : Nat) : String := (s.take n).toString

/-! ### A remembered column

To find codepoint `col` of a line that is not ASCII, the code must walk its characters. On a very
long line, the edit at the caret and the reads around it each walk half the line on each key. (These
reads are the completion prefix, the bracket under the caret and the word.) A `ColHint` remembers
one cut of one line, which the last edit made. A walk on the same line starts there. Thus, work near
the cut costs only the distance from the remembered column.

The hint carries a proof that its position is that cut. It is given as a `Hint` (a `Squash`). In the
logic, any two hints are equal. Thus, no statement about a buffer or an edit sees which hint it
holds. A function can read a hint only through a proof that its answer does not depend on the hint
(`posOfCol`).

String equality decides if the hint is about the line in question. The runtime answers this with a
pointer comparison first. The line that the last edit stored is the same object, so the test then
costs nothing. For a hint about a different line, one length comparison (and on rare occasions a
byte comparison) is enough to skip the hint. -/

/-- A remembered cut of `line`. `pos` is the position after the first `col` codepoints of the line.
`splits` holds some `t₁` of `col` codepoints and `t₂` with `line = t₁ ++ t₂`, with `pos` between
them. -/
structure ColHint where
  /-- The line the cut was made in. -/
  line : String
  /-- The position of the cut. -/
  pos : line.Pos
  /-- The codepoints before the cut. -/
  col : Nat
  /-- `pos` is after the first `col` codepoints of `line`. -/
  splits : ∃ t₁ t₂, pos.Splits t₁ t₂ ∧ t₁.length = col

namespace ColHint

/-- The hint about nothing (the empty line's start): every walk then starts from a line's end. -/
def none : ColHint := ⟨"", "".startPos, 0, ⟨"", "", String.splits_startPos "", rfl⟩⟩

/-- The hint for the line `a ++ r` at the join, after the codepoints of `a`. An edit records this
hint when it builds a line from the part before the caret and the part after it. The line is
`hint.line`, the same object that an edit stores. Thus, the test of the next walk is a pointer
comparison. -/
@[inline] def «at» (a r : String) : ColHint :=
  let n := a.length
  let e := a.endPos
  ⟨a ++ r, e.appendRight r, n, ⟨a, r, ⟨rfl, rfl⟩, rfl⟩⟩

end ColHint

/-- A remembered cut as the buffer holds it. It is a `ColHint` in a squash, so that any two are
equal in the logic (it is only an optimization). At run time, the program keeps the one that it was
given. -/
abbrev Hint : Type := Squash ColHint

instance : Inhabited Hint := ⟨Squash.mk .none⟩

instance : Repr Hint := ⟨fun _ _ => "Hint"⟩

/-- The hint about nothing (`ColHint.none`). -/
def Hint.none : Hint := Squash.mk .none

/-- `posOfCol`'s walk with the hint unpacked: from the hint's cut when it is about `s`, else from
the nearer end of `s`. -/
def posOfColWith (s : String) (col : Nat) (h : ColHint) : s.Pos :=
  if e : h.line = s then
    let p := h.pos.cast e
    if h.col ≤ col then p.nextn (col - h.col) else p.prevn (h.col - col)
  else if 2 * col ≤ s.length then s.startPos.nextn col
  else s.endPos.prevn (s.length - col)

/-- The position of `s` after its first `col` codepoints (the end of `s` when `col` is past it).

* With a hint about `s`, the walk starts at the cut of the hint and costs the distance from its
  column.
* If not, the walk starts at the nearer end of `s`. Thus, a position near either end costs the same
  as on a short line.

All hints give the same position. The proof below shows that the position of each path splits `s`
into its first `col` codepoints and the rest (`IdeilProofs.Core.Text.posOfCol_eq`). -/
def posOfCol (s : String) (col : Nat) (h : Hint := .none) : s.Pos :=
  Quot.lift (posOfColWith s col) (fun a b _ => by
    -- every path splits `s` after its first `col` characters, and such a position is unique
    have takeLen (t₁ t₂ : String) (k : Nat) : String.ofList ((t₁ ++ t₂).toList.take
        (t₁.length + k)) = t₁ ++ String.ofList (t₂.toList.take k) := by
      rw [String.toList_append, List.take_append, ← String.length_toList,
        List.take_of_length_le (by omega),
        show t₁.toList.length + k - t₁.toList.length = k by omega, String.ofList_append,
        String.ofList_toList]
    have dropLen (t₁ t₂ : String) (k : Nat) : String.ofList ((t₁ ++ t₂).toList.drop
        (t₁.length + k)) = String.ofList (t₂.toList.drop k) := by
      rw [String.toList_append, List.drop_append, ← String.length_toList,
        List.drop_eq_nil_of_le (by omega),
        show t₁.toList.length + k - t₁.toList.length = k by omega, List.nil_append]
    have key (h : ColHint) : (posOfColWith s col h).Splits (String.ofList (s.toList.take col))
        (String.ofList (s.toList.drop col)) := by
      simp only [posOfColWith]
      split
      · rename_i e
        obtain ⟨t₁, t₂, hs, hl⟩ := h.splits
        have hs := hs.cast e
        have hst : s = t₁ ++ t₂ := hs.eq_append
        split
        · rename_i hc
          have hk : col = t₁.length + (col - h.col) := by omega
          refine (hs.nextn (col - h.col)).of_eq ?_ ?_
          · conv => rhs; rw [hst, hk, takeLen]
          · conv => rhs; rw [hst, hk, dropLen]
        · rename_i hc
          have this := hs.prevn (h.col - col)
          have hlen : t₁.toList.length - (h.col - col) = col := by
            rw [String.length_toList]; omega
          have h0 : col - t₁.toList.length = 0 := by rw [String.length_toList]; omega
          rw [hlen] at this
          refine this.of_eq ?_ ?_
          · rw [hst, String.toList_append, List.take_append, h0, List.take_zero, List.append_nil]
          · rw [hst, String.toList_append, List.drop_append, h0, List.drop_zero,
              String.ofList_append, String.ofList_toList]
      · split
        · exact String.splits_nextn_startPos s col
        · have hs := String.splits_prevn_endPos s (s.length - col)
          rw [String.length_toList] at hs
          by_cases hc : col ≤ s.length
          · rwa [show s.length - (s.length - col) = col by omega] at hs
          · have h1 : s.toList.length ≤ col := by rw [String.length_toList]; omega
            rw [show s.length - (s.length - col) = s.length by omega, ← String.length_toList,
              List.take_of_length_le (Nat.le_refl _), List.drop_eq_nil_of_le (Nat.le_refl _)] at hs
            rwa [List.take_of_length_le h1, List.drop_eq_nil_of_le h1]
    exact (key a).pos_eq (key b)) h

/-- The codepoints `[a, a + n)` of `s` (fewer at its end). The function does not read the rest of a
long line.

* If `s` is ASCII, the time is proportional to `n`. The codepoints of `s` are its bytes, found in
  constant time, because `length` and `utf8ByteSize` are stored.
* If not, the time is proportional to `n` plus the walk to codepoint `a`. The walk (`posOfCol`)
  starts from hint `h` when it is about `s`, or else from the nearer end of `s`.

Thus, a window near the end of a long line costs the same as a window near its start. -/
def window (s : String) (a n : Nat) (h : Hint := .none) : String :=
  if s.length == s.utf8ByteSize then
    String.Pos.Raw.extract s ⟨min a s.utf8ByteSize⟩ ⟨min (a + n) s.utf8ByteSize⟩
  else ((s.sliceFrom (posOfCol s a h)).take n).copy

/-- Line `s` cut at codepoint `col`. The result is the part before `col` and the part from `col` on
(all of `s` and `""` when `col` is past its end). These are the same strings as
`String.ofList (s.toList.take col)` and `String.ofList (s.toList.drop col)`
(`IdeilProofs.Core.Text.splitAtCol_eq`).

* On an ASCII line, the cut is the byte offset `col`, found in constant time. (On such a line, the
  codepoints are the bytes, because `length` and `utf8ByteSize` are stored.)
* On a different line, `posOfCol` finds the cut. It starts from hint `h` when the hint is about `s`,
  or else from the nearer end of the line. Thus, a cut near the last edit or near either end costs
  the same as on a short line.

Then the function copies the two parts at memory speed. It makes no list of characters. -/
def splitAtCol (s : String) (col : Nat) (h : Hint := .none) : String × String :=
  let n := s.length
  if n == s.utf8ByteSize then
    (String.Pos.Raw.extract s ⟨0⟩ ⟨col⟩, String.Pos.Raw.extract s ⟨col⟩ ⟨n⟩)
  else
    let p := posOfCol s col h
    ((s.sliceTo p).copy, (s.sliceFrom p).copy)

/-- The first `col` codepoints of line `s` (all of `s` when `col` is past its end). This is the
first part of `splitAtCol s col h`. The function finds it in the same way and copies it alone. (It
uses the byte offset `col` on an ASCII line, or else `posOfCol` from hint `h`.) Thus, an edit that
keeps the part before one column and the part from a different column copies each part one time
(`IdeilProofs.Core.Text.takeCol_eq`). -/
def takeCol (s : String) (col : Nat) (h : Hint := .none) : String :=
  if s.length == s.utf8ByteSize then String.Pos.Raw.extract s ⟨0⟩ ⟨col⟩
  else (s.sliceTo (posOfCol s col h)).copy

/-- Line `s` from codepoint `col` on (`""` when `col` is past its end). This is the second part of
`splitAtCol s col h`. The function finds it in the same way and copies it alone
(`IdeilProofs.Core.Text.dropCol_eq`). -/
def dropCol (s : String) (col : Nat) (h : Hint := .none) : String :=
  let n := s.length
  if n == s.utf8ByteSize then String.Pos.Raw.extract s ⟨col⟩ ⟨n⟩
  else (s.sliceFrom (posOfCol s col h)).copy

/-! ### Very long lines

These are the limits that VS Code puts on a long line, so that a long line costs the same to show as
its start. The editor draws the first `renderLimit` codepoints of a line (`shownPart`). It tokenizes
no line of `tokenLimit` codepoints or more (`tooLongToLex`). The text itself is never cut: the
edits, the selection, the search, the copy and the save see the whole line. `String.length` is a
stored count, so each test here takes constant time. -/

/-- The codepoints of a line the editor draws: VS Code's `editor.stopRenderingLineAfter`
(10,000). A longer line ends there with a marker (`overflowCount`). -/
def renderLimit : Nat := 10000

/-- The `editor.maxTokenizationLineLength` of VS Code (20,000). The editor does not tokenize a line
of this many codepoints or more. It draws the line in the text color, and the lexer state goes over
the line unchanged (the `nullTokenize` of VS Code). -/
def tokenLimit : Nat := 20000

/-- True if line `l` is too long to tokenize (`tokenLimit`). The test takes constant time. -/
def tooLongToLex (l : String) : Bool := l.length ≥ tokenLimit

/-- True if line `l` is longer than what the editor draws (`renderLimit`). The test takes constant
time. -/
def cutForView (l : String) : Bool := l.length > renderLimit

/-- The part of line `l` that the editor draws. That is all of the line up to `renderLimit`
codepoints, or else its first `renderLimit` codepoints. The time is proportional to `renderLimit`,
for all lengths of the line. -/
def shownPart (l : String) : String := if cutForView l then prefixOf l renderLimit else l

/-- The byte offset of the first line break (`\n`) of `s` at or after byte `i`, or the end of `s`.
The function is a loop over the bytes with no allocation. -/
def lineEndFrom (s : String) (i : Nat) : Nat :=
  if h : i < s.utf8ByteSize then
    if s.getUTF8Byte ⟨i⟩ h == 10 then i else lineEndFrom s (i + 1)
  else s.utf8ByteSize
termination_by s.utf8ByteSize - i

/-- `s` with each of its lines that is longer than `renderLimit` codepoints cut there, and `mark`
after the cut. The panes that quote text lay out this text (a message, a hover, a Problems row).
Thus, a message that quotes a very long line has a limit, as the lines of the editor do. If `s` is
not longer than `renderLimit`, the result is `s` itself, found in constant time. If not, a byte scan
finds the line breaks, and the function decodes only the kept codepoints. -/
def cutLongLines (s : String) (mark : String := " …") : String := Id.run do
  if s.length ≤ renderLimit then return s
  let n := s.utf8ByteSize
  let mut out := ""
  let mut i := 0
  -- one line a round; a text of `n` bytes has at most `n + 1` lines
  for _ in [0:n + 1] do
    let e := lineEndFrom s i
    let l := String.Pos.Raw.extract s ⟨i⟩ ⟨e⟩
    out := out ++ (if cutForView l then shownPart l ++ mark else l)
    if e ≥ n then break
    out := out.push '\n'
    i := e + 1
  return out

/-- The size of the part of a line that VS Code does not draw (`renderOverflowingCharCount`). Below
1024, it is `n` characters as `"N chars"`. At 1024 and more, it is in tenths of a KB or a MB (1024
characters in a KB). -/
def overflowCount (n : Nat) : String :=
  let tenths (unit : Nat) : String :=
    let t := (n * 10 + unit / 2) / unit
    s!"{t / 10}.{t % 10}"
  if n < 1024 then s!"{n} chars"
  else if n < 1024 * 1024 then s!"{tenths 1024} KB"
  else s!"{tenths (1024 * 1024)} MB"

/-- The codepoint column of UTF-16 column `c` (the columns of LSP) of `line`. Past the end, the
result is the length of the line plus the rest. -/
def colOfUtf16 (line : String) (c : Nat) : Nat := Id.run do
  let mut u := 0
  let mut k := 0
  for ch in line.toList do
    if u ≥ c then return k
    u := u + (if ch.val > 0xFFFF then 2 else 1)
    k := k + 1
  return k + (c - min c u)

end Ideil.Core.Text
