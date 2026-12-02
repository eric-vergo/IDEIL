/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Character-array helpers for the line scanners

This module holds the helpers that the Lean lexer (`Lex.lean`) and the other scanners
(`ScanUtil.lean`, which exports them again) both use. This module imports nothing. Thus, `Lex` can
use it, although `ScanUtil` imports `Lex`. Each scanner takes its line as an `Array Char`, and the
columns are codepoints.

`insertAfter` and `deleteAt` are the line splices of the caches of start states for each line in the
scanners (`Lex.LexCache`, `Scan.Cache`). These caches are different only in the state that a new
line starts with.
-/

namespace Ideil.Lang.Chars

/-- The character at `j`, `'\x00'` past the end. -/
@[inline] def at? (cs : Array Char) (j : Nat) : Char := cs.getD j '\x00'

/-- True if `c` is blank inside a line: space, tab, carriage return. -/
@[inline] def isWs (c : Char) : Bool := c == ' ' || c == '\t' || c == '\r'

/-- The characters of `s`. -/
def chars (s : String) : Array Char := s.toList.toArray

/-- Columns `a ..< b` as a string. -/
def strOf (cs : Array Char) (a b : Nat) : String :=
  (cs.extract a b).foldl String.push ""

/-- First non-blank column at or after `i`. -/
def skipWs (cs : Array Char) (i : Nat) : Nat := Id.run do
  let mut j := i
  while j < cs.size && isWs cs[j]! do j := j + 1
  return j

/-- True if `pat` occurs at column `i` of `cs`. -/
def matchAt (cs : Array Char) (i : Nat) (pat : String) : Bool := Id.run do
  let p := chars pat
  if i + p.size > cs.size then return false
  for k in [0:p.size] do
    if cs[i+k]! != p[k]! then return false
  return true

/-- A cache with one entry for each line, after `k` lines were inserted after line `ln`. `starts[i]`
is the state that line `i` starts in. The new entries are `fill`. -/
def insertAfter {α : Type} (starts : Array α) (ln k : Nat) (fill : α) : Array α := Id.run do
  let p := min (ln + 1) starts.size
  let n := starts.size
  -- in place: the fills pushed at the end (one copy of a shared array at most), then the entries
  -- after `p` moved up by `k`, each swapped with the fill `k` places above it
  let mut s := starts
  for _ in [0:k] do s := s.push fill
  let mut i := n
  while i > p do
    i := i - 1
    s := s.swapIfInBounds i (i + k)
  return s

/-- A cache with one entry for each line, after `k` lines were deleted from line `ln`. -/
def deleteAt {α : Type} (starts : Array α) (ln k : Nat) : Array α := Id.run do
  let p := min (ln + 1) starts.size
  let k := min k (starts.size - p)
  -- in place: the entries after the deleted ones moved down by `k`, then the last `k` popped
  let mut s := starts
  for i in [p + k:starts.size] do
    s := s.swapIfInBounds (i - k) i
  for _ in [0:k] do s := s.pop
  return s

end Ideil.Lang.Chars
