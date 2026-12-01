/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# What changed between two versions of the lines of a document

The lines of a document are an `Array String`. Each edit replaces the array with a new array, which
shares the strings that did not change. Some caches with one entry for each line bring themselves up
to a new version. Examples are the lexer states, the math spans and the scan for invisible
characters. To do this, they find the changed lines, that is, the longest common prefix and suffix.
A comparison finds them with one pointer comparison for each line that did not change. For a
keystroke at the end of a very large file, this is one pass over the whole file for each cache.

`LineDiff` is that answer. `LineLog` keeps the answers of the last few versions, each with the
version number of the text that it started from. Thus, a cache can hold an older version (number
`g`). It then gets the change after that version without a pass of its own (`LineLog.since`). The
owner of the log (`HighlightCache`) numbers its versions and never uses a number again. A cache
whose version is not in the log uses its own comparison.
-/

namespace Ideil.Core

/-- True if `a` and `b` are the same array object, or are equal. The function compares them only
when they are not the same object. It compares from the first line on, so two versions that are
different early are found to be different early. -/
@[inline] def sameLines (a b : Array String) : Bool :=
  withPtrEq a b (fun _ => a.size == b.size && Nat.all a.size fun i _ => a[i] == b[i]!)
    (fun h => by subst h; simp [Nat.all_eq_finRange_all])

/-- The run-time `sameOrEq`: one pointer comparison, then the full one. -/
private unsafe def sameOrEqImpl {α : Type} [DecidableEq α] (a b : α) : Bool :=
  ptrAddrUnsafe a == ptrAddrUnsafe b || decide (a = b)

/-- True if `a` and `b` are equal. In the logic, this is `decide (a = b)`. At run time, it is one
pointer comparison when they are the same object, or a full comparison if not. (An example of the
same object is a cache with a key from parts of a document that a frame does not replace.)

Use this function only for a type whose values hold no types or type formers. Such parts are erased
at run time, so two such values can share one object and still not be equal. Each caller compares
arrays of strings, positions and messages. -/
@[implemented_by sameOrEqImpl] def sameOrEq {α : Type} [DecidableEq α] (a b : α) : Bool :=
  decide (a = b)

/-- The pointer comparison behind `samePtr`. -/
private unsafe def samePtrImpl {α : Type} (a b : α) : Bool := ptrAddrUnsafe a == ptrAddrUnsafe b

/-- True if `a` and `b` are the same object in memory. In the logic this is never true. At run time
it is a pointer comparison.

Use this function only for a cache that gives back what it calculated from the same object that it
is asked about. Thus, the answer of the cache is the same as a new calculation, whatever this
function says. An example is a value without decidable equality, such as a theme with styles
selected by functions. -/
@[implemented_by samePtrImpl] def samePtr {α : Type} (_a _b : α) : Bool := false

/-- What changed from one version of the lines to the next. Lines `[0, pre)` are the same strings in
both versions, and so are the last `suf` lines of each. These never overlap the prefix: `pre + suf`
is at most the size of the shorter version. The two versions are the same text when `pre` is equal
to both sizes. -/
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

/-- The length of the common suffix of `old` and `new` from `k` lines on. The suffix does not go
into the first `a` lines of either. -/
def sufFrom (old new : Array String) (a k : Nat) : Nat :=
  if a + k < old.size ∧ a + k < new.size ∧ old[old.size - 1 - k]! == new[new.size - 1 - k]! then
    sufFrom old new a (k + 1)
  else k
termination_by old.size - (a + k)

/-- The diff of `old` to `new`, found by comparison. It costs one comparison for each line that did
not change, by pointer first. A caller that can give two versions that are the same array checks
`sameLines` first. -/
def of (old new : Array String) : LineDiff :=
  let a := preFrom old new (min old.size new.size) 0
  ⟨a, sufFrom old new a 0⟩

/-- The diff over two steps. `d₁` goes from a version of `n₀` lines to the next, and `d₂` goes from
there to a version of `n₂` lines. A line that both steps kept is kept. -/
def andThen (d₁ d₂ : LineDiff) (n₀ n₂ : Nat) : LineDiff :=
  let pre := min d₁.pre d₂.pre
  ⟨pre, min (min d₁.suf d₂.suf) (min n₀ n₂ - pre)⟩

end LineDiff

/-- The changes of the last few versions of the lines of a document. For each change, the log has
the number and the size of the version that it started from. It also has the diff to the next
version. -/
structure LineLog where
  /-- Oldest first: (version, its size, the diff to version + 1). -/
  steps : Array (Nat × Nat × LineDiff) := #[]
deriving Repr, Inhabited

namespace LineLog

/-- How many changes the log keeps (the caches are at most a few edits behind: the keys
between two frames). -/
def depth : Nat := 8

/-- The log after version `g` (`n` lines) was followed by version `g + 1`, which is `d` away from
it. The oldest change is dropped after `depth`. -/
def push (log : LineLog) (g n : Nat) (d : LineDiff) : LineLog :=
  let steps := log.steps.push (g, n, d)
  { steps := if steps.size > depth then steps.extract (steps.size - depth) steps.size else steps }

/-- The diff from version `g` to the current version `cur` (`curSize` lines), when each change
between them is in the log. If not, the result is `none`. -/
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
