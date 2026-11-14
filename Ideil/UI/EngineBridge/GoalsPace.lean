/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# When the infoview asks for the goals

The rule that decides when the engine bridge asks the engine for the goals at a new cursor
position (`EngineBridge.goalsStep`), pure. A position the cursor reaches from rest is asked for
at once; while the cursor keeps moving (a held arrow key, a burst of clicks, a drag of the
infoview's edge that changes its width) the request waits until the cursor has rested for
`goalsRestMs`, and only the position it rests at is asked for. The bridge keeps at most one
request in flight, so a newer position replaces one that has not been asked yet and requests are
never queued behind each other.

The key is what a request is asked for: the position, the op epoch (an edit, a restart, a tab
switch) and the infoview's text width (`Local.goalsKey`).

## Implementation notes

VS Code's Lean infoview waits `lean4.infoview.debounceTime` (50 ms by default) after every
cursor move, the first one included. The wait here is the same, but a move from rest is not
delayed: a single move is answered as soon as the engine answers, and only a moving cursor's
intermediate positions are skipped.

## References

* `docs/decisions/WP7-FX3-goal-request.md`: the measurements and the alternatives.
-/

namespace Ideil.UI.EngineBridge

open Ideil.Core

/-- How long (ms) the cursor must rest before the goals at a position it reached while moving
are asked for; also how long it must have rested before a move counts as a move from rest. -/
def goalsRestMs : Nat := 50

/-- The schedule of the goals requests: the key last seen, when it was first seen and whether
it was reached from rest. -/
structure GoalsPace where
  /-- The key (position, op epoch, width) at the last look; `none` before the first. -/
  seen : Option (Pos × Nat × Nat) := none
  /-- When `seen` was first seen (ms of the monotonic clock). -/
  movedAt : Nat := 0
  /-- `seen` was reached from rest: it may be asked for at once. -/
  fromRest : Bool := true
deriving Repr, Inhabited

namespace GoalsPace

/-- The pace after a look at the key `key` at `now`: a new key is a move, from rest when the key
before it had stayed for `goalsRestMs` (or there was none). -/
def observe (p : GoalsPace) (key : Pos × Nat × Nat) (now : Nat) : GoalsPace :=
  if p.seen == some key then p
  else { seen := some key, movedAt := now,
         fromRest := p.seen.isNone || now ≥ p.movedAt + goalsRestMs }

/-- Whether the key last seen may be asked for at `now`: it was reached from rest, or the
cursor has rested on it for `goalsRestMs`. -/
def due (p : GoalsPace) (now : Nat) : Bool :=
  p.fromRest || now ≥ p.movedAt + goalsRestMs

end GoalsPace

end Ideil.UI.EngineBridge
