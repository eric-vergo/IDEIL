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
import IdeilGui.Raylib

/-!
# The GUI shell

The root of the `IdeilGui` library: the editor's GUI shell over a drawing backend. The library's
`globs` build every `IdeilGui.*` module; this root imports the main ones.

* `IdeilGui.Backend`: the interface a window implements (cells, pixel chrome, input, web views).
* `IdeilGui.Render`: a `Screen`, or the change from the last one, as backend calls.
* `IdeilGui.Loop`: the frame loop over the shared editor loop of `Ideil.UI.App`.
* `IdeilGui.Raylib`: the macOS backend, bindings to the C and Objective-C layer under `c/`.
* `IdeilGui.Stub`: the recording backend the tests run the GUI on.
* `IdeilGui.Keys`, `IdeilGui.Mouse`: the native input words decoded into editor events.

The executable's entry point is `IdeilGui.Main`.
-/
