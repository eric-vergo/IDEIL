/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# What changed between two versions of a document's lines

A document's lines are an `Array String` that every edit replaces by a new array sharing the
unchanged strings. Several per-line caches (the lexer states, the math spans, the scan for
invisible characters) bring themselves up to a new version by finding the changed lines: the
longest common prefix and suffix. Found by comparison that costs one pointer comparison per
unchanged line, which for a keystroke at the end of a very large file is a pass over the whole
file, once per cache.

`LineDiff` is that answer, and `LineLog` keeps the answers of the last few versions, each under
the version number of the text it started from, so a cache that holds an older version (number
`g`) gets the change since then without a pass of its own (`LineLog.since`). The owner of the log
(`HighlightCache`) numbers its versions and never reuses a number; a cache whose version is not in
the log falls back to its own comparison.
-/

namespace Ideil.Core

/-- `a` and `b` are the same array object, or equal: compared from the first line on (so two
versions that differ early are told apart early) only when they are not the same object. -/
@[inline] def sameLines (a b : Array String) : Bool :=
  withPtrEq a b (fun _ => a.size == b.size && Nat.all a.size fun i _ => a[i] == b[i]!)
    (fun h => by subst h; simp [Nat.all_eq_finRange_all])

/-- The run-time `sameOrEq`: one pointer comparison, then the full one. -/
private unsafe def sameOrEqImpl {α : Type} [DecidableEq α] (a b : α) : Bool :=
  ptrAddrUnsafe a == ptrAddrUnsafe b || decide (a = b)

/-- `a` and `b` are equal: in the logic `decide (a = b)`; at run time one pointer comparison when
they are the same object (a cache keyed by a document's parts that a frame does not replace), a
full comparison otherwise. Only for a type whose values hold no types or type formers (they are
erased at run time, so two such values can share one object without being equal): every caller
compares arrays of strings, positions and messages. -/
@[implemented_by sameOrEqImpl] def sameOrEq {α : Type} [DecidableEq α] (a b : α) : Bool :=
  decide (a = b)

/-- The pointer comparison behind `samePtr`. -/
private unsafe def samePtrImpl {α : Type} (a b : α) : Bool := ptrAddrUnsafe a == ptrAddrUnsafe b

/-- Whether `a` and `b` are the same object in memory: in the logic never, at run time a pointer
comparison. Only for a cache that hands back what it computed from the very object it is asked
about (so its answer is the one computed afresh whatever this says): a value without decidable
equality, such as a theme with styles chosen by functions. -/
@[implemented_by samePtrImpl] def samePtr {α : Type} (_a _b : α) : Bool := false

/-- What changed from one version of the lines to the next: lines `[0, pre)` are the same strings
in both, and so are the last `suf` lines of each (never overlapping the prefix: `pre + suf` is at
most the shorter version's size). Both versions are the same text when `pre` is both sizes. -/
structure LineDiff where
  /-- The common prefix: lines `[0, pre)` of both versions. -/
  pre : Nat
  /-- The common suffix: the last `suf` lines of both versions. -/
  suf : Nat
deriving Repr, BEq, Inhabited

namespace LineDiff

/-- The length of the common prefix of `old` and `new` from line `a` on, at most `m`. -/
def preFrom (old new : Array String) (m a : Nat) : Nat :=
  if a < m ∧ old[a]! == new[a]! then preFrom old new m (a + 1) else a
termination_by m - a

/-- The length of the common suffix of `old` and `new` from `k` lines on, not reaching into the
first `a` lines of either. -/
def sufFrom (old new : Array String) (a k : Nat) : Nat :=
  if a + k < old.size ∧ a + k < new.size ∧ old[old.size - 1 - k]! == new[new.size - 1 - k]! then
    sufFrom old new a (k + 1)
  else k
termination_by old.size - (a + k)

/-- The diff of `old` to `new`, by comparison: one comparison per unchanged line, pointer first
(a caller that may hand two versions that are the same array checks `sameLines` first). -/
def of (old new : Array String) : LineDiff :=
  let a := preFrom old new (min old.size new.size) 0
  ⟨a, sufFrom old new a 0⟩

/-- The diff over two steps, `d₁` from a version of `n₀` lines to the next and `d₂` from there to
one of `n₂` lines: a line both steps kept is kept. -/
def andThen (d₁ d₂ : LineDiff) (n₀ n₂ : Nat) : LineDiff :=
  let pre := min d₁.pre d₂.pre
  ⟨pre, min (min d₁.suf d₂.suf) (min n₀ n₂ - pre)⟩

end LineDiff

/-- The changes of the last few versions of a document's lines: for each, the number of the
version it started from, that version's size, and the diff to the next version. -/
structure LineLog where
  /-- Oldest first: (version, its size, the diff to version + 1). -/
  steps : Array (Nat × Nat × LineDiff) := #[]
deriving Repr, Inhabited

namespace LineLog

/-- How many changes the log keeps (the caches are at most a few edits behind: the keys
between two frames). -/
def depth : Nat := 8

/-- The log after version `g` (`n` lines) was followed by version `g + 1`, `d` away from it; the
oldest change is dropped beyond `depth`. -/
def push (log : LineLog) (g n : Nat) (d : LineDiff) : LineLog :=
  let steps := log.steps.push (g, n, d)
  { steps := if steps.size > depth then steps.extract (steps.size - depth) steps.size else steps }

/-- The diff from version `g` to the current version `cur` (`curSize` lines), when every change
between them is in the log; `none` otherwise. -/
def since (log : LineLog) (g cur curSize : Nat) : Option LineDiff := Id.run do
  if g == cur then return some ⟨curSize, 0⟩
  let some i := log.steps.findIdx? (·.1 == g) | return none
  let (_, n₀, d₀) := log.steps[i]!
  let mut d := d₀
  let mut v := g + 1
  for j in [i + 1:log.steps.size] do
    let (vj, _, dj) := log.steps[j]!
    if vj != v then return none
    -- the size after this step: the next step's start, or the current version
    let after := (log.steps[j + 1]?.map (·.2.1)).getD curSize
    d := d.andThen dj n₀ after
    v := v + 1
  if v != cur then return none
  return some d

end LineLog

end Ideil.Core
