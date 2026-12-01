/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# When the infoview asks for the goals

The pure rule that decides when the engine bridge asks the engine for the goals at a new cursor
position (`EngineBridge.goalsStep`). A position that the cursor reaches from rest is asked for
immediately. The cursor can continue to move: a held arrow key, a burst of clicks, or a drag of the
infoview edge that changes its width. Then the request waits until the cursor rested for
`goalsRestMs`, and only the position that it rests at is asked for. The bridge keeps at most one
request in flight. Thus a newer position replaces one that was not asked yet, and requests never
wait in a queue behind each other.

The key is what a request is asked for (`Local.goalsKey`). It is the position, the op epoch (an
edit, a restart, a tab switch) and the text width of the infoview.

## Implementation notes

The Lean infoview of VS Code waits `lean4.infoview.debounceTime` (50 ms by default) after each
cursor move, including the first move. The wait here is the same, but a move from rest is not
delayed. A single move is answered as soon as the engine answers. Only the intermediate positions of
a moving cursor are skipped.

## References

* `docs/design/lean-features.md`: the measurements and the alternatives.
-/

namespace Ideil.UI.EngineBridge

open Ideil.Core

/-- How long (ms) the cursor must rest before the goals at a position that it reached in a move are
asked for. This is also how long it must have rested before a move counts as a move from rest. -/
def goalsRestMs : Nat := 50

/-- The schedule of the goals requests: the key last seen, when it was first seen, and if it was
reached from rest. -/
structure GoalsPace where
  /-- The key (position, op epoch, width) at the last look. The value is `none` before the first
  look. -/
  seen : Option (Pos × Nat × Nat) := none
  /-- When `seen` was first seen (ms of the monotonic clock). -/
  movedAt : Nat := 0
  /-- True if `seen` was reached from rest, so it can be asked for immediately. -/
  fromRest : Bool := true
deriving Repr, Inhabited

namespace GoalsPace

/-- The pace after a look at the key `key` at `now`. A new key is a move. It is a move from rest
when the key before it stayed for `goalsRestMs` (or there was none). -/
def observe (p : GoalsPace) (key : Pos × Nat × Nat) (now : Nat) : GoalsPace :=
  if p.seen == some key then p
  else { seen := some key, movedAt := now,
         fromRest := p.seen.isNone || now ≥ p.movedAt + goalsRestMs }

/-- True if the key last seen can be asked for at `now`. That is, it was reached from rest, or the
cursor rested on it for `goalsRestMs`. -/
def due (p : GoalsPace) (now : Nat) : Bool :=
  p.fromRest || now ≥ p.movedAt + goalsRestMs

end GoalsPace

end Ideil.UI.EngineBridge
