/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App
import Ideil.UI.EngineBridge.Config
import Ideil.UI.EngineBridge.Convert
import Ideil.UI.EngineBridge.Guard
import Ideil.UI.EngineBridge.Types
import Ideil.UI.EngineBridge.Ops
import Ideil.UI.EngineBridge.Kernel
import Ideil.UI.EngineBridge.Build
import Ideil.UI.EngineBridge.Requests
import Ideil.UI.EngineBridge.GoalsPace
import Ideil.UI.EngineBridge.Goals
import Ideil.UI.EngineBridge.Poll

/-!
# Engine bridge

Owns one `Ideil.Engine.Engine` and implements the editor's `Hooks`.

## Threading

The hooks run on the UI thread and never call an engine function that can
block (`openDoc`/`update`/`restart` on the external engine write to a pipe and
`restart` waits for the `initialize` handshake; `goalsAt` waits up to 5 s).
Those run in `IO.asTask (prio := .dedicated)` tasks:

* **ops** (create + `openDoc`, `update`, `restart`): at most one in flight. The
  UI thread starts the next one from `poll` only when the previous one has
  finished, so engine mutations stay serialised as the engine contract asks.
* **goals** (`goalsAt`): at most one in flight, tagged with a request id and the
  key (cursor, op epoch, width) it was asked for; an answer whose key no longer
  matches the editor is dropped and a fresh request goes out on the next tick
  (`pollGoals` runs every tick; a moving cursor is asked for once it rests,
  `GoalsPace`).

`status` and `diagnostics` only read refs, so `poll` calls them directly.

## Cursor moves

The reducer emits no command for cursor moves. `Hooks.pollGoals` (every tick) and
`Hooks.poll` receive the `State` instead, and the bridge compares `s.buf.cur` with
the position of the last goals request (`docs/design/product-build.md`).

## Kernel checks

* **check** (`Config.checker`): after Ctrl-S, and once after open when the file
  has no errors, the next idle `poll` with nothing pending starts one
  background task that exports the file's constants and runs con-leche
  (`Ideil.Kernel.Verify`). The result becomes `checkLabel`.
* **kernel route** (`Config.kernel`): with `lean4lean`, every idle transition
  starts (at most one) background replay of the version's commands through
  lean4lean (`Ideil.Kernel.Route`). Its errors are appended to the engine's
  diagnostics; a result for an outdated op epoch is dropped.

## Lake projects

`createEngine` goes through `Ideil.Project.createExternal`/`createEmbedded`
(workspace root as cwd and the project's toolchain for the external server;
Lake's search path for the embedded engine). Its `ProjectInfo` lands in
`Shared.project`; `poll` shows the warning once and appends a foreign
toolchain tag to the engine label. F7 (`onBuild`) starts `lake build` in
the root (`Ideil.Project.Build`, background tasks); `poll` turns the run's
output into `EngineUpdate.build` while it changes. When a build finishes and
the open file had a setup warning or an import error, the engine restarts so
the fresh `.olean`s are imported.

## Modules

The bridge is split by responsibility; importing this module imports all of it, and everything
stays in the namespace `Ideil.UI.EngineBridge`. Bottom first:

* `EngineBridge/Config.lean`: `EngineKind`, `Config`, the guards, `createEngine`.
* `EngineBridge/Convert.lean`: engine data to UI data (diagnostics, goals, tokens, positions).
* `EngineBridge/Guard.lean`: the record that travels with each engine (what it says of its
  documents), and the engine wrapped with it.
* `EngineBridge/Types.lean`: `Shared`, `Local`, `Bridge`.
* `EngineBridge/Ops.lean`: the serialised ops and the document hooks.
* `EngineBridge/Kernel.lean`: kernel checks and declaration status.
* `EngineBridge/Build.lean`: `lake build` and the blueprint.
* `EngineBridge/Requests.lean`: goals, semantic tokens and navigation requests.
* `EngineBridge/GoalsPace.lean`, `EngineBridge/Goals.lean`: when the goals at the cursor are asked
  for, on every tick (`pollGoals`).
* `EngineBridge/Poll.lean`: `poll`, the per-tick work.

This module assembles them into the editor's `Hooks` (`hooks`, and `offHooks` for
`IDEIL_ENGINE=off`).
-/

namespace Ideil.UI

open Ideil.Core

namespace EngineBridge

/-- The editor's `Hooks`, implemented by bridge `br`. -/
def hooks (br : Bridge) : Hooks where
  onOpen := onOpen br
  poll := poll br
  pollGoals := fun s => pollGoals br s
  pollSymbols := pollWsTick br
  onDocChanged := onDocChanged br
  onSaved := onSaved br
  onRestart := onRestart br
  onBuild := onBuild br
  onBlueprint := onBlueprint br
  onDocSwitched := onDocSwitched br
  onQuit := onQuit br

/-- `IDEIL_ENGINE=off` / `--engine off`: no engine, but the workspace features
that never needed one still run: the blueprint's detection, build, serve and freshness, and
`lake build` (the Build panel). `poll` only mirrors the build slot and the blueprint. -/
def pollOff (br : Bridge) (s : State) : IO (Array EngineUpdate) := do
  let loc0 ← br.loc.get
  let (loc1, d?, firstDone) ← pollBuild br s loc0
  let (loc2, bp?) ← pollBlueprint br s loc1
  br.loc.set loc2
  if firstDone then if let some r ← br.sh.build.get then Project.invalidate r.root
  let msg? := if firstDone then d?.map fun d => s!"Build: {d.summary}" else none
  return if d?.isSome || bp?.isSome then #[{ build := d?, blueprint := bp?, message := msg? }] else
    #[]

/-- The `Hooks` for `IDEIL_ENGINE=off`: `pollOff`, the Lake and blueprint builds, the quit; no
engine is ever created. -/
def offHooks (br : Bridge) : Hooks where
  poll := pollOff br
  onBuild := onBuild br
  onBlueprint := onBlueprint br
  onQuit := onQuit br

end EngineBridge

end Ideil.UI
