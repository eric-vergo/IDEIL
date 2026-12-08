/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Backend
import IdeilGui.Render
import IdeilGui.Stub
import IdeilGui.Keys
import IdeilGui.Mouse
import IdeilGui.Loop
import IdeilGui.Native

/-!
# The GUI shell

The root of the `IdeilGui` library: the GUI shell of the editor over a drawing backend. The `globs`
of the library build each `IdeilGui.*` module. This root imports the main ones.

* `IdeilGui.Backend`: the interface that a window implements (cells, pixel chrome, input, web
  views).
* `IdeilGui.Render`: a `Screen`, or the change from the last one, as backend calls.
* `IdeilGui.Loop`: the frame loop over the shared editor loop of `Ideil.UI.App`.
* `IdeilGui.Native`: the macOS backend, bindings to the C and Objective-C layer under `c/`.
* `IdeilGui.Stub`: the recording backend on which the tests run the GUI.
* `IdeilGui.Keys`, `IdeilGui.Mouse`: the native input words decoded into editor events.

The roots of the executables are `IdeilGui.Main` (the test build `ideil-gui`) and
`IdeilGui.ProductMain` (the product `ideil-gui-product`). Both call `IdeilGui.Entry.main`.
-/
