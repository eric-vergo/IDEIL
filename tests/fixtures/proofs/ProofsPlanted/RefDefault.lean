/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# A reference reset to a starting value

Planted for the proofs check's self-test: `resetDefault` writes `default` and `resetEmpty`
writes `{}` with `ST.Ref.modify`. The check must refuse both writes.
-/

namespace ProofsPlanted.RefDefault

open ProofsPlanted.Cell

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef {}

/-- The cell reset to the default one. -/
def resetDefault : IO Unit := cell.modify fun _ => default

/-- The cell reset to the empty one. -/
def resetEmpty : IO Unit := cell.modify fun _ => {}

end ProofsPlanted.RefDefault
