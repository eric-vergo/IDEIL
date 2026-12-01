/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import EngineMain
import Ideil.Rt.TestBuild

/-!
# `ideil-engine-hooks`, the engine program's test build

The root of the engine program that the suites run when they use a test hook in the engine itself
(`lake build ideil-engine-hooks`). Examples are a worker that hangs or exits on request, and a
supervisor that reads the memory of its worker from a file. It is `engineMain` with the test hooks
installed first (`Ideil.Rt.TestBuild`). It is never bundled. The product is
`EngineProductMain.lean`.
-/

/-- Install the test hooks, then run the engine program. -/
def main (args : List String) : IO UInt32 := do
  Ideil.Rt.TestBuild.install
  engineMain args
