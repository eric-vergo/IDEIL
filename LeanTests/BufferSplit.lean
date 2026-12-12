/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import LeanTests.Support.Check
import LeanTests.Support.Timing

/-!
# The buffer's line cut, on both of its paths

`Ideil.Core.Text.splitAtCol` cuts a line at a column by bytes on an ASCII line and by a walk from
the nearer end on another; `Ideil.Core.Buffer`'s edits and `Text.window` are built on it. The
checks, over seeded random lines (ASCII and not, one-, two-, three- and four-byte characters,
short and long) and columns (inside, at both ends, past the end):

* `splitAtCol` gives what the character lists give (`toList.take` / `toList.drop`), and so does
  `Text.window`; a planted fault (an ASCII cut one byte late) is caught by the same comparison.
* Typing, Backspace, Delete, a text with line breaks and a range deleted give the lines of the
  list-based edits the buffer used before (`ref*`).
* The work: 50 characters typed on a 2,000,000-character line, and as many deleted, cost the copies
  of the line's bytes in CPU time on an ASCII line (anywhere) and near either end of a non-ASCII
  one, a fraction of what the character lists cost (a list of the line per key); after an edit in
  the middle of a non-ASCII line, the reads at the caret walk from the edit's cut (the buffer's
  hint), not half the line each.
-/

namespace LeanTests.BufferSplit

open Ideil.Core
open LeanTests.Support (Check)

/-- The cut by the character lists. -/
def refSplit (s : String) (col : Nat) : String × String :=
  (String.ofList (s.toList.take col), String.ofList (s.toList.drop col))

/-- A planted fault: the ASCII cut one byte late. -/
def faultySplit (s : String) (col : Nat) : String × String :=
  if s.length == s.utf8ByteSize then
    (String.Pos.Raw.extract s ⟨0⟩ ⟨col + 1⟩, String.Pos.Raw.extract s ⟨col + 1⟩ ⟨s.length⟩)
  else Text.splitAtCol s col

/-- A step of a linear congruential generator. -/
def next (x : UInt64) : UInt64 := x * 6364136223846793005 + 1442695040888963407

/-- A line of `n` characters drawn from `alpha` by the generator from `seed`. -/
def lineOf (alpha : Array Char) (n seed : Nat) : String := Id.run do
  let mut x : UInt64 := seed.toUInt64
  let mut out := ""
  for _ in [0:n] do
    x := next x
    out := out.push (alpha[((x >>> 16) % alpha.size.toUInt64).toNat]!)
  return out

/-- ASCII characters. -/
def ascii : Array Char := #['a', 'b', ' ', '(', ')', 'x', '_']

/-- Characters of one to four bytes. -/
def mixed : Array Char := #['a', ' ', 'é', 'α', '∀', '→', '𝔸', '(', 'x']

/-- The sample lines: short ones of both kinds, an empty one, and two long ones. -/
def samples : Array String := Id.run do
  let mut out := #["", "a", "α", "𝔸b"]
  for i in [0:200] do
    out := out.push (lineOf (if i % 2 == 0 then ascii else mixed) (i % 41) (i + 1))
  out := out.push (lineOf ascii 30000 7) |>.push (lineOf mixed 30000 8)
  return out

/-- The columns tried on a line of `n` characters. -/
def cols (n : Nat) : List Nat := [0, 1, n / 3, n / 2, n / 2 + 1, n - min n 1, n, n + 3]

/-- The `(line, column)` pairs where `split` differs from the character lists. -/
def splitBad (split : String → Nat → String × String) : Array (Nat × Nat) := Id.run do
  let mut bad := #[]
  for h : i in [0:samples.size] do
    let s := samples[i]
    for c in cols s.length do
      if split s c != refSplit s c then bad := bad.push (i, c)
  return bad

/-- The pre-change edits, on the character lists. -/
def refInsert (l : String) (c : Nat) (t : String) : String :=
  let cs := l.toList
  String.ofList (cs.take c) ++ t ++ String.ofList (cs.drop c)

/-- Backspace inside a line, on the character lists. -/
def refBackspace (l : String) (c : Nat) : String :=
  let cs := l.toList
  String.ofList (cs.take (c - 1) ++ cs.drop c)

/-- Delete inside a line, on the character lists. -/
def refDelete (l : String) (c : Nat) : String :=
  let cs := l.toList
  String.ofList (cs.take c ++ cs.drop (c + 1))

/-- The buffer's edits against the character-list edits on every sample and column; the failures
named. It takes `()`, so the program
computes it in the check that uses it and not when it starts. -/
def editsBad (_ : Unit) : Array String := Id.run do
  let mut bad := #[]
  for h : i in [0:samples.size] do
    let l := samples[i]
    for c in cols l.length do
      let b := (Buffer.ofLines #["top", l, "end"]).setCursor ⟨1, c⟩
      let c' := min c l.length
      if (b.insertChar 'ω').lines[1]! != refInsert l c' "ω" then bad := bad.push s!"insert {i} {c}"
      if (b.insertText "x𝔸").lines[1]! != refInsert l c' "x𝔸" then bad := bad.push s!"text {i} {c}"
      if c' > 0 && (b.backspace).lines[1]! != refBackspace l c' then
        bad := bad.push s!"backspace {i} {c}"
      if c' < l.length && (b.delete).lines[1]! != refDelete l c' then
        bad := bad.push s!"delete {i} {c}"
      let nl := b.insertText "p\nq"
      if nl.lines != #["top", String.ofList (l.toList.take c') ++ "p",
          "q" ++ String.ofList (l.toList.drop c'), "end"]
      then bad := bad.push s!"line break {i} {c}"
      let a := c' / 2
      let dr := b.deleteRange ⟨1, a⟩ ⟨1, c'⟩
      if dr.lines[1]! != String.ofList (l.toList.take a ++ l.toList.drop c') then
        bad := bad.push s!"range {i} {c}"
      for n in [0, 1, 5] do
        if Text.window l c n != String.ofList ((l.toList.drop c).take n) then
          bad := bad.push s!"window {i} {c} {n}"
  return bad

/-- `k` characters typed at column `c` of `l`, then as many deleted with Backspace: the line
afterwards (forced through its size). -/
def typeAndErase (l : String) (c k : Nat) : Nat := Id.run do
  let mut b := (Buffer.ofLines #[l]).setCursor ⟨0, c⟩
  for _ in [0:k] do b := b.insertChar 'x'
  for _ in [0:k] do b := b.backspace
  return b.lines[0]!.utf8ByteSize

/-- After a character typed at column `c` of line `l`, `k` reads of the three codepoints before
the caret through the buffer's hint (what the completion prefix and the bracket match read): the
total length read. -/
def readsAtCaret (l : String) (c k : Nat) : Nat := Id.run do
  let b := ((Buffer.ofLines #[l]).setCursor ⟨0, c⟩).insertChar 'x'
  let p := b.cur
  let mut n := 0
  for i in [0:k] do
    n := n + (Text.window (b.getLine 0) (p.col - 3 - i % 2) 3 b.hint).length
  return n

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let bad := splitBad Text.splitAtCol
  check "line cut: on ASCII and other lines, at every column, what the character lists give"
    bad.isEmpty s!"{bad.extract 0 5}"
  let planted := splitBad faultySplit
  check "line cut: a planted fault (the ASCII cut a byte late) is caught" (!planted.isEmpty)
    s!"{planted.size}"
  let eb := editsBad ()
  check "line cut: typing, Backspace, Delete, line breaks, ranges and windows equal the \
    character-list edits" eb.isEmpty s!"{eb.extract 0 5}"
  -- the work: CPU time (ps), 50 keys and 50 Backspaces on a 2,000,000-character line
  let n := 2000000
  let la := lineOf ascii n 11
  let lm := lineOf mixed n 12
  -- both lines made before anything is timed
  IO.println s!"line cut: lines of {la.utf8ByteSize} and {lm.utf8ByteSize} bytes"
  let mut rows := #[]
  let mut ok := true
  for (nm, l, c) in [("ASCII start", la, 5), ("ASCII middle", la, n / 2), ("ASCII end", la, n),
      ("non-ASCII start", lm, 5), ("non-ASCII end", lm, n)] do
    let (sz, ms, _) ← LeanTests.Support.timedPure fun _ => typeAndErase l c 50
    rows := rows.push note!"{nm} {ms.msText} ms"
    -- the character lists cost about 25 ms an edit on the ASCII line and 50-85 ms on the other
    -- (4 MB); the cut by bytes costs the copies (and the runtime's count of the codepoints of
    -- each copy, slower on the non-ASCII line)
    ok := ok && sz == l.utf8ByteSize
    LeanTests.Support.boundCheck check s!"line cut: 100 edits on a 2,000,000-character line \
      ({nm}) cost at most {if l == la then "400 ms" else "3 s"} of CPU time, not a list each" ms
      (.ofMs (if l == la then 400 else 3000))
  LeanTests.Support.say note!"line cut: 100 edits on a 2,000,000-character line, CPU: \
    {LeanTests.Support.Note.join ", " rows}"
  LeanTests.Support.checkNote check
    "line cut: 100 edits on a 2,000,000-character line keep the line's length" ok
    (LeanTests.Support.Note.join ", " rows)
  -- the reads at the caret walk from the edit's cut (`Text.ColHint`), not from an end of the line
  let (nr, msr, _) ← LeanTests.Support.timedPure fun _ => readsAtCaret lm (n / 2) 1000
  LeanTests.Support.say
    note!"line cut: 1,000 reads at the caret in the middle of the non-ASCII line, CPU: \
    {msr.msText} ms"
  LeanTests.Support.boundCheck check "line cut: 1,000 reads at the caret after an edit in the \
    middle of a 2,000,000-character non-ASCII line cost at most 200 ms of CPU time (a walk from \
    the edit's cut, not from an end)" msr (.ofMs 200)
  check "line cut: 1,000 reads at the caret read 3,000 codepoints" (nr == 3000)
    s!"{nr} codepoints"

end LeanTests.BufferSplit
