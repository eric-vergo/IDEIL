/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Debounced saves

The UI config (`State.configKick`, `RunBounds.lean`) and the session (`State.sessionKick`,
`Session.lean`) are saved in the same way. IDEiL keeps a value that is different from the saved
value, with the time when it first saw the value in that shape. When the value stays the same for
the delay (2000 ms), or when the app quits, IDEiL saves it. `decide` is that rule, and each caller
keeps its own fields.

These do not use this rule: the throttles of `RunChrome` (`synThrottleMs`, `retryMs`), the undo
gap, and the rule for background frames of the GUI loop.
-/

namespace Ideil.UI.Debounce

/-- What a debounced save does next. -/
inductive Action (α : Type) where
  /-- Nothing changes. -/
  | idle
  /-- The current value is the saved value: forget the pending value. -/
  | clearPending
  /-- Keep `(value, first seen at)` as the pending value. -/
  | wait (pending : α × Nat)
  /-- Save the current value now (and forget the pending value). -/
  | save
deriving BEq, Repr

/-- The next step for the current value `cur`. The inputs are these:

* `isSaved`: `cur` is equal to the saved value;
* the `pending` value and the time when it was first seen;
* the time `now` and the `delay`;
* `quitting`: the app quits (save immediately). -/
def decide {α : Type} [BEq α] (isSaved : Bool) (pending : Option (α × Nat)) (cur : α)
    (now delay : Nat) (quitting : Bool) : Action α :=
  if isSaved then (if pending.isSome then .clearPending else .idle)
  else if quitting then .save
  else match pending with
    | some (c, t) =>
      if c == cur then (if now ≥ t + delay then .save else .idle) else .wait (cur, now)
    | none => .wait (cur, now)

end Ideil.UI.Debounce
