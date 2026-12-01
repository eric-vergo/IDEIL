/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Entry
import Ideil.Rt.TestBuild

/-!
# `ideil-gui`, the test build

The root of the GUI that the suites run (`lake build ideil-gui`). It is `IdeilGui.Entry.main`, with
the test hooks installed first (`Ideil.Rt.TestBuild`): step scripts, injected input, background
instances, shots and a timed close. The product is `IdeilGui/ProductMain.lean`.
-/

/-- Install the test hooks, then run the GUI. -/
def main (args : List String) : IO UInt32 := do
  Ideil.Rt.TestBuild.install
  IdeilGui.Entry.main args Ideil.Rt.TestBuild.guiUsage
