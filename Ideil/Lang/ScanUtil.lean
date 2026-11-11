import Ideil.Lang.Lex

/-!
# Helpers shared by the non-Lean line scanners (round 4 C1)

Every scanner takes the line as an `Array Char` and emits `Lex.Span`s (codepoint columns,
half-open, sorted, non-overlapping) of the existing `Lex.Kind`s.
-/

namespace Ideil.Lang.ScanUtil

open Ideil.Lang.Lex (Span Kind)

@[inline] def at? (cs : Array Char) (j : Nat) : Char := cs.getD j '\x00'

@[inline] def isWs (c : Char) : Bool := c == ' ' || c == '\t' || c == '\r'

@[inline] def isIdStart (c : Char) : Bool := c.isAlpha || c == '_'

/-- ASCII identifier characters (letters, digits, `_`): the non-Lean scanners' rule; the Lean rule is
`Lex.isIdRest`, see `Ideil/Core/Ident.lean`. -/
@[inline] def isAsciiIdRest (c : Char) : Bool := c.isAlphanum || c == '_'

def chars (s : String) : Array Char := s.toList.toArray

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

/-- First column `≥ i` where `pat` occurs. -/
def findSeq (cs : Array Char) (i : Nat) (pat : String) : Option Nat := Id.run do
  let mut j := i
  while j < cs.size do
    if matchAt cs j pat then return some j
    j := j + 1
  return none

/-- End of an identifier starting at `i`. -/
def idEnd (cs : Array Char) (i : Nat) (extra : Char → Bool := fun _ => false) : Nat := Id.run do
  let mut j := i
  while j < cs.size && (isAsciiIdRest cs[j]! || extra cs[j]!) do j := j + 1
  return j

/-- A quoted string whose opening quote `q` is at `i`: the end column (past the closing quote)
and whether it closed on this line. `escapes`: `\` escapes the next character. -/
def quotedEnd (cs : Array Char) (i : Nat) (q : Char) (escapes : Bool := true) : Nat × Bool :=
  Id.run do
  let mut j := i + 1
  while j < cs.size do
    let c := cs[j]!
    if escapes && c == '\\' then j := j + 2
    else if c == q then return (j + 1, true)
    else j := j + 1
  return (cs.size, false)

/-- Find the end of `close` from `i` (skipping `\` escapes when `escapes`): the column past it. -/
def closeEnd? (cs : Array Char) (i : Nat) (close : String) (escapes : Bool) : Option Nat := Id.run do
  let k := (chars close).size
  let mut j := i
  while j < cs.size do
    if escapes && cs[j]! == '\\' then j := j + 2
    else if matchAt cs j close then return some (j + k)
    else j := j + 1
  return none

/-- End of a number-ish token starting at `i` (digits, letters, `._:` and a sign after an
exponent / inside a date). -/
def numEnd (cs : Array Char) (i : Nat) : Nat := Id.run do
  let mut j := i + 1
  while j < cs.size do
    let c := cs[j]!
    if c.isAlphanum || c == '.' || c == '_' || c == ':' then j := j + 1
    else if (c == '-' || c == '+') && (at? cs (j-1) == 'e' || at? cs (j-1) == 'E' ||
        (at? cs (j+1)).isDigit) then j := j + 1
    else break
  return j

/-- A number starts at `i`: a digit, or a sign / `.` followed by a digit. -/
def numStart (cs : Array Char) (i : Nat) : Bool :=
  let c := at? cs i
  c.isDigit || ((c == '-' || c == '+' || c == '.') && (at? cs (i+1)).isDigit)

/-- Push a span when non-empty. -/
@[inline] def push (out : Array Span) (a b : Nat) (k : Kind) : Array Span :=
  if b > a then out.push ⟨a, b, k⟩ else out

end Ideil.Lang.ScanUtil
