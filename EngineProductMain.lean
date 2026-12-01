/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import EngineMain

/-!
# `ideil-engine`, the product

The root of the engine program that IDEiL includes, and that each build of the editor starts as
its worker (`lake build ideil-engine`). It is `engineMain` without the test hooks. It does not read
or name the variables of the hooks (`Ideil.Rt.TestHooks`). The test build is `EngineTestMain.lean`.
-/

/-- Run the engine program. -/
def main (args : List String) : IO UInt32 := engineMain args
