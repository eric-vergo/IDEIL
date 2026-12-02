/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Entry
import Ideil.Rt.TestBuild

/-!
# `ideil-gui-metal`, the test build on the native view and Metal

The root of the GUI's native build (`lake build ideil-gui-metal`). It is `IdeilGui.Entry.main` with
the test hooks installed first, as `IdeilGui/Main.lean`. The Lean code is the same; the executable
links the window and input of the native view (`c/ideil_gui_nwin.m`, `c/ideil_gui_ninput.m`) and
the Metal backend of `c/ideil_r.h` (`c/ideil_r_metal*`) in place of raylib's and GLFW's, behind the
same calls of `IdeilGui.Raylib` (`docs/design/native-view.md`).
-/

/-- Install the test hooks, then run the GUI. -/
def main (args : List String) : IO UInt32 := do
  Ideil.Rt.TestBuild.install
  IdeilGui.Entry.main args Ideil.Rt.TestBuild.guiUsage
