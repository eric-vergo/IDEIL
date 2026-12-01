/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Cli
import Ideil.Rt.TestBuild

/-!
# `ideil`, the test build

The root of the terminal editor that the suites run (`lake build ideil`). It is `Ideil.Cli.main`,
with the test hooks installed first (`Ideil.Rt.TestBuild`). The product is `ProductMain.lean`.
-/

/-- Installs the test hooks, then runs the terminal editor. -/
def main (args : List String) : IO UInt32 := do
  Ideil.Rt.TestBuild.install
  Ideil.Cli.main args
