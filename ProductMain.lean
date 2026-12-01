/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Cli

/-!
# `ideil`, the product

The root of the terminal editor that `scripts/bundle-app.sh` includes
(`lake build ideil-product`, copied as `ideil`). It is `Ideil.Cli.main` without the test hooks. It
does not read or name the variables of the hooks (`Ideil.Rt.TestHooks`). The test build is
`Main.lean`.
-/

/-- Run the terminal editor. -/
def main (args : List String) : IO UInt32 := Ideil.Cli.main args
