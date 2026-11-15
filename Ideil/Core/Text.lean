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

/-- Codepoints `[a, a + n)` of `s` (fewer at its end), in time proportional to `n` when `s` is
ASCII (its codepoints are its bytes, found in constant time: `length` and `utf8ByteSize` are
stored), else to `n` plus the distance from `a` to the nearer end of `s` (the start is found by
walking from that end): the rest of a long line is not read, and a window near the end of a long
line costs what one near its start costs. -/
def window (s : String) (a n : Nat) : String :=
  if s.length == s.utf8ByteSize then
    String.Pos.Raw.extract s ⟨min a s.utf8ByteSize⟩ ⟨min (a + n) s.utf8ByteSize⟩
  else if 2 * a ≤ s.length then ((s.drop a).take n).toString
  else ((s.takeEnd (s.length - a)).take n).toString

/-- Line `s` cut at codepoint `col`: the part before `col` and the part from `col` on (all of `s`
and `""` when `col` is past its end), the same strings as `String.ofList (s.toList.take col)` and
`String.ofList (s.toList.drop col)`. On an ASCII line (its codepoints are its bytes: `length` and
`utf8ByteSize` are stored) the cut is the byte offset `col`, found in constant time; on another
line it is found by walking from the nearer end of the line, so a cut near either end costs what a
short line costs. The two parts are then copied at memory speed; no list of characters is built. -/
def splitAtCol (s : String) (col : Nat) : String × String :=
  let n := s.length
  if n == s.utf8ByteSize then
    (String.Pos.Raw.extract s ⟨0⟩ ⟨col⟩, String.Pos.Raw.extract s ⟨col⟩ ⟨n⟩)
  else if 2 * col ≤ n then
    let p := s.startPos.nextn col
    ((s.sliceTo p).copy, (s.sliceFrom p).copy)
  else
    let p := s.endPos.prevn (n - col)
    ((s.sliceTo p).copy, (s.sliceFrom p).copy)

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
