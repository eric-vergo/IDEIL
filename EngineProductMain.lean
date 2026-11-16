/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import EngineMain

/-!
# `ideil-engine`, the product

The root of the engine program that ships and that every build of the editor starts as its worker
(`lake build ideil-engine`): `engineMain` without the test hooks, whose variables it neither
reads nor names (`Ideil.Rt.TestHooks`). The test build is `EngineTestMain.lean`.
-/

/-- Run the engine program. -/
def main (args : List String) : IO UInt32 := engineMain args
