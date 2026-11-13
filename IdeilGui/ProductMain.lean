/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Entry

/-!
# `ideil-gui`, the product

The root of the GUI that `scripts/bundle-app.sh` ships as `IDEiL.app` (`lake build
ideil-gui-product`): `IdeilGui.Entry.main` without the test hooks, whose variables it neither
reads nor names (`Ideil.Rt.TestHooks`), linked without the C test objects (`lakefile.lean`). The
test build is `IdeilGui/Main.lean`.
-/

/-- Run the GUI. -/
def main (args : List String) : IO UInt32 := IdeilGui.Entry.main args
