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
fits); both ellipsize rules share `takeWithin`.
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

/-- The number of leading spaces (tabs do not count: Lean source indents with spaces). -/
def leadingSpaces (l : String) : Nat := (l.toList.takeWhile (· == ' ')).length

/-- Newlines replaced by spaces (one display row). -/
def oneLine (s : String) : String := s.map fun c => if c == '\n' then ' ' else c

/-- The first `n` codepoints of `s` (all of it when shorter), in time proportional to `n` (a row
that shows a message's start never reads the rest of a long one). -/
def prefixOf (s : String) (n : Nat) : String := (s.take n).toString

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
