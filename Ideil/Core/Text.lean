/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Small string helpers

The padding, prefix-measuring and wording helpers that several modules share. Lengths here are
**codepoints** unless a function takes a width function: callers that need terminal cells
(`Ideil.Term.charWidth`) or GUI points (`UiMetrics.advance`) pass their own measure.

Not merged on purpose (same name, different meaning): `isBlank` (`Comment`: spaces only;
`Markdown`: spaces and tabs; `EditorDoc.isBlank`: an untitled empty tab), `firstLine`
(`EngineBridge`: up to the first newline; `RunGit`: the first non-blank line, trimmed;
`BuildPanel`: a scroll position) and the two `ellipsize` rules (`Layout.ellipsize` keeps one cell
for `…`, `UiMetrics.ellipsize` reserves the real advance of `…` and gives `""` when nothing else
fits); both keep `takeWithin`'s prefix, in one pass over the text's start.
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

/-- `"1 goal"`, `"2 goals"`; `many` for an irregular plural (`plural n "match" "matches"`). -/
def plural (n : Nat) (one : String) (many : String := one ++ "s") : String :=
  s!"{n} {if n == 1 then one else many}"

/-- The number of leading spaces (tabs do not count: Lean source indents with spaces), in time
proportional to that number (the rest of a long line is not read). -/
def leadingSpaces (l : String) : Nat := (l.takeWhile (· == ' ')).utf8ByteSize

/-- Newlines replaced by spaces (one display row). -/
def oneLine (s : String) : String := s.map fun c => if c == '\n' then ' ' else c

/-- The first `n` codepoints of `s` (all of it when shorter), in time proportional to `n` (a row
that shows a message's start never reads the rest of a long one). -/
def prefixOf (s : String) (n : Nat) : String := (s.take n).toString

/-! ### A remembered column

Finding codepoint `col` of a line that is not ASCII means walking its characters. On a very long
line the edit at the caret and the reads around it (the completion prefix, the bracket under the
caret, the word) would each walk half the line on every key. A `ColHint` remembers one cut of one
line, made by the last edit; a walk on that very line starts there, so nearby work costs the
distance from the remembered column. The hint carries a proof that its position is that cut, and
it is passed as a `Hint` (a `Squash`): in the logic every two hints are equal, so no statement
about a buffer or an edit sees which hint it holds, and a function can read a hint only through a
proof that its answer does not depend on it (`posOfCol`). Whether the hint is about the line asked
about is decided by string equality, which the runtime answers by a pointer comparison first: the
line the last edit stored is that very object, so the test costs nothing then, and a hint about
another line is one length comparison (rarely a byte comparison) away from being passed over. -/

/-- A remembered cut of `line`: `pos` is the position after its first `col` codepoints (`splits`:
some `t₁` of `col` codepoints and `t₂` with `line = t₁ ++ t₂`, `pos` between them). -/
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

/-- The hint for the line `a ++ r` at the join, after the codepoints of `a`: what an edit that
builds a line from the part before the caret and the part after it records. The line is
`hint.line`, the very object an edit stores (so the next walk's test is a pointer comparison). -/
@[inline] def «at» (a r : String) : ColHint :=
  let n := a.length
  let e := a.endPos
  ⟨a ++ r, e.appendRight r, n, ⟨a, r, ⟨rfl, rfl⟩, rfl⟩⟩

end ColHint

/-- A remembered cut as the buffer holds it: a `ColHint` squashed, so that every two are equal in
the logic (an optimisation only) while the run time keeps the one given. -/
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

/-- The position of `s` after its first `col` codepoints (its end when `col` is past it). With a
hint about `s` the walk starts at the hint's cut and costs the distance from its column; otherwise
it starts at the nearer end of `s`, so a position near either end costs what a short line costs.
Every hint gives the same position (the proof below: each path's position splits `s` into its
first `col` codepoints and the rest; `IdeilProofs.Core.Text.posOfCol_eq`). -/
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

/-- Codepoints `[a, a + n)` of `s` (fewer at its end), in time proportional to `n` when `s` is
ASCII (its codepoints are its bytes, found in constant time: `length` and `utf8ByteSize` are
stored), else to `n` plus the walk to codepoint `a` (`posOfCol`: from hint `h` when it is about
`s`, else from the nearer end of `s`): the rest of a long line is not read, and a window near the
end of a long line costs what one near its start costs. -/
def window (s : String) (a n : Nat) (h : Hint := .none) : String :=
  if s.length == s.utf8ByteSize then
    String.Pos.Raw.extract s ⟨min a s.utf8ByteSize⟩ ⟨min (a + n) s.utf8ByteSize⟩
  else ((s.sliceFrom (posOfCol s a h)).take n).copy

/-- Line `s` cut at codepoint `col`: the part before `col` and the part from `col` on (all of `s`
and `""` when `col` is past its end), the same strings as `String.ofList (s.toList.take col)` and
`String.ofList (s.toList.drop col)` (`IdeilProofs.Core.Text.splitAtCol_eq`). On an ASCII line (its
codepoints are its bytes: `length` and `utf8ByteSize` are stored) the cut is the byte offset `col`,
found in constant time; on another line it is found by `posOfCol` (from hint `h` when it is about
`s`, else from the nearer end of the line), so a cut near the last edit's or near either end costs
what a short line costs. The two parts are then copied at memory speed; no list of characters is
built. -/
def splitAtCol (s : String) (col : Nat) (h : Hint := .none) : String × String :=
  let n := s.length
  if n == s.utf8ByteSize then
    (String.Pos.Raw.extract s ⟨0⟩ ⟨col⟩, String.Pos.Raw.extract s ⟨col⟩ ⟨n⟩)
  else
    let p := posOfCol s col h
    ((s.sliceTo p).copy, (s.sliceFrom p).copy)

/-- The first `col` codepoints of line `s` (all of `s` when `col` is past its end): the first part
of `splitAtCol s col h`, found as it finds it (the byte offset `col` on an ASCII line, else
`posOfCol` from hint `h`) and copied alone, so an edit that keeps the part before one column and
the part from another copies each once (`IdeilProofs.Core.Text.takeCol_eq`). -/
def takeCol (s : String) (col : Nat) (h : Hint := .none) : String :=
  if s.length == s.utf8ByteSize then String.Pos.Raw.extract s ⟨0⟩ ⟨col⟩
  else (s.sliceTo (posOfCol s col h)).copy

/-- Line `s` from codepoint `col` on (`""` when `col` is past its end): the second part of
`splitAtCol s col h`, found as it finds it and copied alone
(`IdeilProofs.Core.Text.dropCol_eq`). -/
def dropCol (s : String) (col : Nat) (h : Hint := .none) : String :=
  let n := s.length
  if n == s.utf8ByteSize then String.Pos.Raw.extract s ⟨col⟩ ⟨n⟩
  else (s.sliceFrom (posOfCol s col h)).copy

/-! ### Very long lines

The limits VS Code puts on a long line, so that showing one costs what showing its start costs:
the editor draws the first `renderLimit` codepoints of a line (`shownPart`) and tokenises no line
of `tokenLimit` codepoints or more (`tooLongToLex`). The text itself is never cut: editing,
selection, search, copy and save see the whole line. `String.length` is a stored count, so each
test here is constant time. -/

/-- The codepoints of a line the editor draws: VS Code's `editor.stopRenderingLineAfter`
(10,000). A longer line ends there with a marker (`overflowCount`). -/
def renderLimit : Nat := 10000

/-- VS Code's `editor.maxTokenizationLineLength` (20,000): a line of this many codepoints or more
is not tokenised. It is drawn in the text colour, and the lexer's state passes over it unchanged
(VS Code's `nullTokenize`). -/
def tokenLimit : Nat := 20000

/-- Whether line `l` is too long to tokenise (`tokenLimit`), in constant time. -/
def tooLongToLex (l : String) : Bool := l.length ≥ tokenLimit

/-- Whether line `l` is longer than the editor draws (`renderLimit`), in constant time. -/
def cutForView (l : String) : Bool := l.length > renderLimit

/-- The part of line `l` the editor draws: all of it up to `renderLimit` codepoints, else its
first `renderLimit`, in time proportional to `renderLimit` whatever the line's length. -/
def shownPart (l : String) : String := if cutForView l then prefixOf l renderLimit else l

/-- The byte offset of the first line break (`\n`) of `s` at or after byte `i`, or the end of `s`:
a loop over the bytes with no allocation. -/
def lineEndFrom (s : String) (i : Nat) : Nat :=
  if h : i < s.utf8ByteSize then
    if s.getUTF8Byte ⟨i⟩ h == 10 then i else lineEndFrom s (i + 1)
  else s.utf8ByteSize
termination_by s.utf8ByteSize - i

/-- `s` with each of its lines longer than `renderLimit` codepoints cut there, `mark` after the
cut: what the panes that quote text lay out (a message, a hover, a Problems row), so that a message
quoting a very long line is bounded as the editor's lines are. `s` itself, found in constant time,
when it is no longer than `renderLimit`; otherwise the line breaks are found by a byte scan and
only the kept codepoints are decoded. -/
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

/-- VS Code's size of the part of a line it does not draw (`renderOverflowingCharCount`): `n`
characters as `"N chars"` below 1024, else in tenths of a KB or MB (1024 characters a KB). -/
def overflowCount (n : Nat) : String :=
  let tenths (unit : Nat) : String :=
    let t := (n * 10 + unit / 2) / unit
    s!"{t / 10}.{t % 10}"
  if n < 1024 then s!"{n} chars"
  else if n < 1024 * 1024 then s!"{tenths 1024} KB"
  else s!"{tenths (1024 * 1024)} MB"

/-- The codepoint column of UTF-16 column `c` (LSP's columns) of `line`; past the end, the line's
length plus the rest. -/
def colOfUtf16 (line : String) (c : Nat) : Nat := Id.run do
  let mut u := 0
  let mut k := 0
  for ch in line.toList do
    if u ≥ c then return k
    u := u + (if ch.val > 0xFFFF then 2 else 1)
    k := k + 1
  return k + (c - min c u)

end Ideil.Core.Text
