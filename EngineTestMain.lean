/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import EngineMain
import Ideil.Rt.TestBuild

/-!
# `ideil-engine-hooks`, the engine program's test build

The root of the engine program the suites run when they need a test hook in the engine itself
(`lake build ideil-engine-hooks`): a worker that hangs or exits on request, a supervisor that
reads its worker's memory from a file. `engineMain` with the test hooks installed first
(`Ideil.Rt.TestBuild`). It is never bundled; the product is `EngineProductMain.lean`.
-/

/-- Install the test hooks, then run the engine program. -/
def main (args : List String) : IO UInt32 := do
  Ideil.Rt.TestBuild.install
  engineMain args
