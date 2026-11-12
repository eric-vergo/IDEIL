/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Debounced saves (round 6 B2)

The UI config (`State.configKick`, `RunBounds.lean`) and the session (`State.sessionKick`,
`Session.lean`) are saved the same way: a value that differs from the saved one is remembered
with the time it was first seen in that shape; once it stayed so for the delay (2000 ms), or
the app quits, it is saved. `decide` is that rule; each caller keeps its own fields.

Not this rule: `RunChrome`'s throttles (`synThrottleMs`, `retryMs`), the undo gap, the GUI
loop's background frame rule.
-/

namespace Ideil.UI.Debounce

/-- What a debounced save does next. -/
inductive Action (α : Type) where
  /-- Nothing changes. -/
  | idle
  /-- The current value is the saved one: forget the pending value. -/
  | clearPending
  /-- Remember `(value, first seen at)` as the pending value. -/
  | wait (pending : α × Nat)
  /-- Save the current value now (and forget the pending one). -/
  | save
deriving BEq, Repr

/-- The next step for the current value `cur`: `isSaved` (it equals the saved value), the
`pending` value and when it was first seen, the time `now`, the `delay` and whether the app is
`quitting` (save at once). -/
def decide {α : Type} [BEq α] (isSaved : Bool) (pending : Option (α × Nat)) (cur : α)
    (now delay : Nat) (quitting : Bool) : Action α :=
  if isSaved then (if pending.isSome then .clearPending else .idle)
  else if quitting then .save
  else match pending with
    | some (c, t) => if c == cur then (if now ≥ t + delay then .save else .idle) else .wait (cur, now)
    | none => .wait (cur, now)

end Ideil.UI.Debounce
