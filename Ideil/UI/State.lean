/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Cmd
import Ideil.UI.State.Nav
import Ideil.UI.State.Blueprint
import Ideil.UI.State.Doc
import Ideil.UI.State.Record
import Ideil.UI.State.Access
import Ideil.UI.State.Math
import Ideil.UI.State.Groups
import Ideil.UI.State.TabCheck
import Ideil.UI.State.TabStrip
import Ideil.UI.State.Layout
import Ideil.UI.State.Engine
import Ideil.UI.State.Frame
import Ideil.UI.State.Problems

/-!
# Editor state (re-export)

The pure state of the editor UI, and the accessors and updates every other UI module is written
against. Importing this module imports all of its parts; a module that needs only one part may
import that part. Everything stays in the namespace `Ideil.UI` (the record's operations in
`Ideil.UI.State`), whichever part defines it.

The parts, bottom first:

* `State/Cmd.lean`: `Cmd`, `AppJob`, `BlueprintOp`, what the reducer asks the shell to do.
* `State/Nav.lean`: `NavKind`, `NavRequest`, `NavAnswer`, the engine-backed navigation.
* `State/Blueprint.lean`: `BlueprintUpdate`, `BlueprintState`, the blueprint mirror.
* `State/Doc.lean`: `EngineUpdate`, `EditorDoc`, `EditorGroup`.
* `State/Record.lean`: the `State` record and the modes and small records it holds.
* `State/Access.lean`: the active document's accessors and setters, the message line.
* `State/Math.lean`: the math preview's spans, the formulas LeAnTeX lays out, the display map.
* `State/Groups.lean`: the split editor's groups, tab names, the window title.
* `State/TabCheck.lean`: a Lean tab's check state while the status bar is hidden.
* `State/TabStrip.lean`: tab labels and widths, cells and points.
* `State/Layout.lean`: `layout`, hit-testing, scrolling, `resize`.
* `State/Engine.lean`: `applyEngineUpdate`, the infoview state, diagnostics alignment.
* `State/Frame.lean`: find and abbreviation decorations, enclosing symbols, `prepareFrame`.
* `State/Problems.lean`: the Problems tab's rows, the outline's empty text.

The engine fields (`engineLabel`, `kernelLabel`, `checkLabel`, `diagnostics`, `goalsText`) are
owned by the engine integration (`Ideil.UI.EngineBridge`), which feeds them in through
`State.applyEngineUpdate`.
-/
