/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# An initializer that starts from another value

Planted for the proofs check's self-test: the reference starts from an operation's result, not
from the empty state. The check must refuse the initializer, which is not exactly `IO.mkRef ∅`.
-/

namespace ProofsPlanted.RefInitStart

open ProofsPlanted.Cell

/-- The cell of the module. -/
private initialize cell : IO.Ref Cell ← IO.mkRef (run .bump ∅)

/-- The cell in a new generation. -/
def bumpNow : IO Unit := cell.modify (run .bump)

end ProofsPlanted.RefInitStart
