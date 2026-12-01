/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Highlight
import Ideil.Lang.MathScan

/-!
# The catch-up of the lexer, outside the frame

A frame lexes at most `FarLex.budget` lines past the exact lexer states and math spans of a
document (`HighlightCache.ensure`, `MathScan.Cache.ensure`). The visible lines farther down are
shown from a guessed window (`HighlightCache.view`, `MathScan.Cache.view`). The rest is lexed here,
in a task:

* `Seed` is what the task starts from: the caches of a text version, and the change to the current
  text when edits came after them.
* `run` brings both caches to the end of the text.
* The reducer adopts the answer (`Answer`) when it is for the current text of the tab. When edits
  came in the meantime, the answer is the seed of the next task (`rebase`). Thus a burst of edits
  does not start the lex again from its first line.

The payloads compare by their version numbers and print as a summary. They carry the caches of a
full document, which neither `BEq` nor `Repr` must walk.
-/

namespace Ideil.UI.LexAhead

open Ideil.Core Ideil.Lang

/-- What a catch-up task starts from. It has the caches of text version `from` (the `gen` of the
highlight cache) and the text that it ends at, version `gen`. `diff?` is the change between the two
versions (none when they are the same version). -/
structure Seed where
  /-- The highlight cache the task starts from (it describes version `from`). -/
  hl : HighlightCache
  /-- The math cache that the task starts from (calculated for an earlier highlight generation). -/
  math : MathScan.Cache
  /-- The kind of the math scanner for the document (`.none`: no math preview). -/
  kind : MathScan.DocLang
  /-- The text that the answer is for. -/
  lines : Array String
  /-- Its version number (the highlight `gen` of the tab when it asked for the task). -/
  gen : Nat
  /-- The change from `hl.snap` to `lines`, when they are different. -/
  diff? : Option LineDiff := none
  /-- The number of the job (`State.nextJob`). Only the tab that asked for the answer takes it. -/
  job : Nat := 0
deriving Inhabited

instance : BEq Seed := ⟨fun a b => a.gen == b.gen && a.hl.gen == b.hl.gen && a.kind == b.kind⟩

instance : Repr Seed := ⟨fun s _ => s!"LexAhead.Seed (gen {s.gen}, from {s.hl.gen}, \
  {s.lines.size} lines)"⟩

/-- A finished catch-up: the caches of text version `gen`, exact to its end. -/
structure Answer where
  /-- The text version that the caches describe. -/
  gen : Nat
  /-- The highlight cache, with the state of each line exact. -/
  hl : HighlightCache
  /-- The math cache, with each line scanned (`kind = .none` when the document has no preview). -/
  math : MathScan.Cache
  /-- The lines that the task lexed and scanned. -/
  work : Nat := 0
  /-- The number of the job that it answers (`Seed.job`). -/
  job : Nat := 0
deriving Inhabited

instance : BEq Answer := ⟨fun a b => a.gen == b.gen && a.hl.valid == b.hl.valid &&
  a.math.valid == b.math.valid⟩

instance : Repr Answer := ⟨fun a _ => s!"LexAhead.Answer (gen {a.gen}, {a.hl.valid} lines exact)"⟩

/-- The catch-up itself. It is pure and runs in the task. It brings the highlight cache of the seed
to `lines` (through `diff?`) and lexes it to the end. Then it scans the math spans to the end from
those states. -/
def run (s : Seed) : Answer :=
  -- (without a known change and with another text, `invalidateFrom` compares the lines here)
  let hl0 := s.hl.invalidateFrom s.lines s.diff?
  let hl := hl0.ensure s.lines s.lines.size
  let math := if s.kind == .none then s.math else
    -- the math cache's change since its own generation: the seed's log, then the step above
    let d? := match s.diff? with
      | none => if Ideil.Core.sameLines s.hl.snap s.lines then s.hl.diffSince s.math.gen else none
      | some d => (s.hl.diffSince s.math.gen).map fun d₀ =>
          d₀.andThen d s.hl.snap.size s.lines.size
    -- (its `gen` is the answer's version number: the reducer compares it with the tab's)
    s.math.ensure s.kind s.gen s.lines hl.startState s.lines.size d?
  { gen := s.gen, hl, math, work := hl.lastLexed + (math.valid - min math.valid s.math.valid),
    job := s.job }

/-- The seed of the next task when the text of the tab moved on from the version of the answer. The
new version is the one that the cache `cur` describes (`cur.gen`). The change is `cur.diffSince
a.gen` while the log holds it. Else the task finds it with its own comparison of the two texts. -/
def rebase (a : Answer) (cur : HighlightCache) (kind : MathScan.DocLang) (job : Nat) : Seed :=
  -- the answer's caches describe version `a.gen`: numbered so, the change applies to them
  { hl := { a.hl with gen := a.gen, log := cur.log }, math := a.math, kind, lines := cur.snap,
    gen := cur.gen, diff? := cur.diffSince a.gen, job }

end Ideil.UI.LexAhead
