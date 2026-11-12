/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Character-array helpers for the line scanners

Round 6 B2: the helpers the Lean lexer (`Lex.lean`) and the other scanners (`ScanUtil.lean`, which
re-exports them) both need. This module imports nothing, so `Lex` can use it although `ScanUtil`
imports `Lex`. Every scanner takes its line as an `Array Char`; columns are codepoints.

`insertAfter` / `deleteAt` are the line splices of the scanners' per-line start-state caches
(`Lex.LexCache`, `Scan.Cache`), which differ only in what a new line starts with.
-/

namespace Ideil.Lang.Chars

/-- The character at `j`, `'\x00'` past the end. -/
@[inline] def at? (cs : Array Char) (j : Nat) : Char := cs.getD j '\x00'

/-- Blank inside a line: space, tab, carriage return. -/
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

/-- `pat` occurs at column `i`. -/
def matchAt (cs : Array Char) (i : Nat) (pat : String) : Bool := Id.run do
  let p := chars pat
  if i + p.size > cs.size then return false
  for k in [0:p.size] do
    if cs[i+k]! != p[k]! then return false
  return true

/-- A per-line cache (`starts[i]` = the state line `i` starts in) after `k` lines were inserted
after line `ln`: the new entries are `fill`. -/
def insertAfter {α : Type} (starts : Array α) (ln k : Nat) (fill : α) : Array α := Id.run do
  let p := min (ln + 1) starts.size
  let mut s := starts.extract 0 p
  for _ in [0:k] do s := s.push fill
  return s ++ starts.extract p starts.size

/-- A per-line cache after `k` lines were deleted starting at line `ln`. -/
def deleteAt {α : Type} (starts : Array α) (ln k : Nat) : Array α :=
  let p := min (ln + 1) starts.size
  starts.extract 0 p ++ starts.extract (p + k) starts.size

end Ideil.Lang.Chars
