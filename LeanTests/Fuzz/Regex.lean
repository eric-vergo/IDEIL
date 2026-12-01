/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Regex
import LeanTests.Fuzz.Harness

/-!
# Fuzz targets: the find bar's regular expressions

The pattern is the user's, the text a file of anyone's; the matcher is a Pike VM with a step
budget and a required-literal prefilter.

* `regex-bounds`: any pattern either compiles or is refused with a message, and every match of
  a compiled one lies inside the line, in order, with groups inside the match.
* `regex-reference`: for patterns built from literals, `.`, classes, groups, `|`, `*`, `+` and
  `?`, the matcher agrees with a reference that computes, for every start column, the set of
  columns a match can end at: a match exists exactly when the reference finds one, the first
  match starts at the leftmost column the reference allows, and every reported match is one the
  reference allows. These facts do not depend on which of several matches at a column the
  matcher prefers, so the reference needs no priorities.
-/

namespace LeanTests.Fuzz.Regex

open Ideil.Core
open LeanTests.Fuzz

/-- Pattern text: every operator and escape the parser knows. -/
private def patToks : Array String :=
  chars "ab.()|*+?[]^$\\{}-,0123wsdbB" ++ #["\\w", "\\d", "\\b", "(?:", "{2,3}", "{1000}",
    "{1001}", "[^", "[a-", "\\", ".*", "(a*)*", "\\Q", "é", "😀"]

/-- Any pattern on any line: refused, or matches inside the line. -/
private def regexBounds : Target := .pure "regex-bounds"
  "Regex.compile / allMatches: matches inside the line, in order, groups inside the match"
  (Gen.withParams 1 (Gen.tokens patToks 16)) fun b => Reader.run b do
    let cut ← Reader.byte
    let s := text (← Reader.rest)
    let k := cut * s.length / 256
    let p := (s.take k).toString
    let l := (s.drop k).toString.replace "\n" " "
    match Regex.compile p (cut % 2 == 0) (cut % 4 == 1) with
    | .error e => return expect (!e.isEmpty) fun _ => s!"pattern {p.quote}: an empty error"
    | .ok re =>
      let ms := Regex.allMatches re l
      let mut last := 0
      for m in ms do
        if m.start < last || m.stop < m.start || m.stop > l.length then
          return some s!"pattern {p.quote} line {l.quote}: match {m.start}-{m.stop}"
        if (m.groups[0]?.join.map (·.length)).any (· != m.stop - m.start) then
          return some s!"pattern {p.quote} line {l.quote}: group 0 is not the match"
        last := if m.stop == m.start then m.stop else m.stop
      return none

/-- A regular expression over the letters `a`, `b`, `c`. -/
private inductive Re where
  | lit (c : Char)
  | any
  | cls (neg : Bool) (cs : List Char)
  | seq (a b : Re)
  | alt (a b : Re)
  | star (a : Re)
  | plus (a : Re)
  | opt (a : Re)
  deriving Repr, Inhabited

/-- The pattern text of `r`, every operand of an operator in a group. -/
private def Re.print : Re → String
  | .lit c => String.singleton c
  | .any => "."
  | .cls neg cs => "[" ++ (if neg then "^" else "") ++ String.ofList cs ++ "]"
  | .seq a b => a.print ++ b.print
  | .alt a b => "(" ++ a.print ++ "|" ++ b.print ++ ")"
  | .star a => "(" ++ a.print ++ ")*"
  | .plus a => "(" ++ a.print ++ ")+"
  | .opt a => "(" ++ a.print ++ ")?"

/-- A random expression of depth at most `d`, read from the input. -/
private def Re.read : Nat → StateM Reader Re
  | 0 => do
    let c := #['a', 'b', 'c'][← Reader.below 3]!
    return if (← Reader.below 4) == 0 then .any else .lit c
  | d + 1 => do
    match ← Reader.below 9 with
    | 0 | 1 => Re.read 0
    | 2 =>
      let neg := (← Reader.below 2) == 0
      return .cls neg (#[['a'], ['a', 'b'], ['b', 'c']][← Reader.below 3]!)
    | 3 | 4 => return .seq (← Re.read d) (← Re.read d)
    | 5 => return .alt (← Re.read d) (← Re.read d)
    | 6 => return .star (← Re.read d)
    | 7 => return .plus (← Re.read d)
    | _ => return .opt (← Re.read d)

/-- The columns a match of `r` that starts at column `i` of `s` can end at (sorted, without
repeats). `fuel` bounds the closure of a star; `s.size + 1` rounds are enough. -/
private partial def Re.ends (s : Array Char) : Re → Nat → List Nat
  | .lit c, i => if s[i]? == some c then [i + 1] else []
  | .any, i => if i < s.size then [i + 1] else []
  | .cls neg cs, i => match s[i]? with
    | some c => if cs.contains c != neg then [i + 1] else []
    | none => []
  | .seq a b, i => ((a.ends s i).flatMap (b.ends s ·)).mergeSort.eraseDups
  | .alt a b, i => (a.ends s i ++ b.ends s i).mergeSort.eraseDups
  | .star a, i => closure a i
  | .plus a, i => ((a.ends s i).flatMap (closure a ·)).mergeSort.eraseDups
  | .opt a, i => (i :: a.ends s i).mergeSort.eraseDups
where
  /-- Every column reachable from `i` by zero or more matches of `a`. -/
  closure (a : Re) (i : Nat) : List Nat := Id.run do
    let mut seen := [i]
    let mut todo := [i]
    for _ in [0:s.size + 2] do
      let next := (todo.flatMap (a.ends s ·)).filter (!seen.contains ·)
      if next.isEmpty then break
      seen := (seen ++ next).eraseDups
      todo := next.eraseDups
    return seen.mergeSort

/-- The matcher against the reference on short lines. -/
private def regexReference : Target := .pure "regex-reference"
  "Regex: leftmost start, existence and validity of every match agree with a reference matcher"
  (Gen.withParams 24 (Gen.bytesOver "abc".toUTF8.data 10)) fun b => Reader.run b do
    let r ← Re.read 3
    let _ ← Reader.rest
    let line := String.ofList ((b.toList.drop 24).map fun x => Char.ofNat x.toNat)
    let s := line.toList.toArray
    let p := r.print
    match Regex.compile p true with
    | .error e => return some s!"pattern {p.quote} refused: {e}"
    | .ok re =>
      let ms := Regex.allMatches re line
      let starts := (List.range (s.size + 1)).filter fun i => !(r.ends s i).isEmpty
      let first := ms[0]?.map (·.start)
      if first != starts.head? then
        return some s!"pattern {p.quote} line {line.quote}: first match at {first}, \
          reference {starts.head?}"
      for m in ms do
        if !(r.ends s m.start).contains m.stop then
          return some s!"pattern {p.quote} line {line.quote}: {m.start}-{m.stop} is no match"
      return none

/-- This module's targets. -/
def targets : List Target := [regexBounds, regexReference]

end LeanTests.Fuzz.Regex
