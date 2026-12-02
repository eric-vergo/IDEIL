/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.Lex
import Ideil.Lang.Chars

/-!
# Helpers shared by the non-Lean line scanners

Each scanner takes the line as an `Array Char`. It gives `Lex.Span`s of the current `Lex.Kind`s,
with codepoint columns. The spans are half-open and sorted, and do not overlap.
-/

namespace Ideil.Lang.ScanUtil

open Ideil.Lang.Lex (Span Kind)

export Ideil.Lang.Chars (at? isWs chars strOf skipWs matchAt)

/-- True if `c` can start an identifier in the non-Lean scanners: it is an ASCII letter or `_`. -/
@[inline] def isIdStart (c : Char) : Bool := c.isAlpha || c == '_'

/-- True if `c` is an ASCII identifier character (letter, digit, `_`). This is the rule of the
non-Lean scanners. The Lean rule is `Lex.isIdRest` (see `Ideil/Core/Ident.lean`). -/
@[inline] def isAsciiIdRest (c : Char) : Bool := c.isAlphanum || c == '_'

/-- First column `≥ i` where `pat` occurs. -/
def findSeq (cs : Array Char) (i : Nat) (pat : String) : Option Nat := Id.run do
  let mut j := i
  while j < cs.size do
    if matchAt cs j pat then return some j
    j := j + 1
  return none

/-- The end of an identifier that starts at `i`. -/
def idEnd (cs : Array Char) (i : Nat) (extra : Char → Bool := fun _ => false) : Nat := Id.run do
  let mut j := i
  while j < cs.size && (isAsciiIdRest cs[j]! || extra cs[j]!) do j := j + 1
  return j

/-- A quoted string whose opening quote `q` is at `i`. The result is the end column (after the
closing quote) and a flag that is true if the string closed on this line. If `escapes` is true, `\`
escapes the next character. -/
def quotedEnd (cs : Array Char) (i : Nat) (q : Char) (escapes : Bool := true) : Nat × Bool :=
  Id.run do
  let mut j := i + 1
  while j < cs.size do
    let c := cs[j]!
    if escapes && c == '\\' then j := j + 2
    else if c == q then return (j + 1, true)
    else j := j + 1
  return (cs.size, false)

/-- Finds the end of `close` from `i`, and returns the column after it. If `escapes` is true, the
function skips `\` escapes. -/
def closeEnd? (cs : Array Char) (i : Nat) (close : String) (escapes : Bool) :
    Option Nat := Id.run do
  let k := (chars close).size
  let mut j := i
  while j < cs.size do
    if escapes && cs[j]! == '\\' then j := j + 2
    else if matchAt cs j close then return some (j + k)
    else j := j + 1
  return none

/-- The end of a token like a number that starts at `i`. The token has digits, letters, `._:`, and a
sign after an exponent or in a date. -/
def numEnd (cs : Array Char) (i : Nat) : Nat := Id.run do
  let mut j := i + 1
  while j < cs.size do
    let c := cs[j]!
    if c.isAlphanum || c == '.' || c == '_' || c == ':' then j := j + 1
    else if (c == '-' || c == '+') && (at? cs (j-1) == 'e' || at? cs (j-1) == 'E' ||
        (at? cs (j+1)).isDigit) then j := j + 1
    else break
  return j

/-- True if a number starts at `i`: a digit, or a sign / `.` followed by a digit. -/
def numStart (cs : Array Char) (i : Nat) : Bool :=
  let c := at? cs i
  c.isDigit || ((c == '-' || c == '+' || c == '.') && (at? cs (i+1)).isDigit)

/-- Push a span when non-empty. -/
@[inline] def push (out : Array Span) (a b : Nat) (k : Kind) : Array Span :=
  if b > a then out.push ⟨a, b, k⟩ else out

end Ideil.Lang.ScanUtil
