/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell

/-!
# A guarded reference declared public, of another type

Planted for the proofs check's self-test: the reference `cell` is public, so other modules can
name it, and its type is `ST.Ref IO.RealWorld Cell`, which is `IO.Ref Cell` only after
unfolding. The check must refuse both.
-/

namespace ProofsPlanted.RefDeclared

open ProofsPlanted.Cell

/-- The cell of the module: public, and of an unfolded type. -/
initialize cell : ST.Ref IO.RealWorld Cell ← IO.mkRef ∅

/-- The cell in a new generation. -/
def bumpNow : IO Unit := cell.modify (run .bump)

end ProofsPlanted.RefDeclared
