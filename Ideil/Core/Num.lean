/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Small numeric helpers

The one home of `clampTo`, shared by `UIConfig.clamp` and the session restore
(`Ideil/UI/Session.lean`).
-/

namespace Ideil.Core

/-- `v` clamped to the closed range `r = (lo, hi)`: `max lo (min hi v)` (so `lo` wins when the
range is empty, `lo > hi`). -/
def clampTo (r : Nat × Nat) (v : Nat) : Nat := max r.1 (min r.2 v)

end Ideil.Core
