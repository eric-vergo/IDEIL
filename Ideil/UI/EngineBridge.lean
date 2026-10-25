import Ideil.Engine
import Ideil.UI.App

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
  key (cursor, op epoch) it was asked for; an answer whose key no longer
  matches the editor is dropped and a fresh request goes out on the next tick.

`status` and `diagnostics` only read refs, so `poll` calls them directly.

## Cursor moves

The reducer emits no command for cursor moves. `Hooks.poll` receives the
`State` instead, and the bridge compares `s.buf.cur` with the position of the
last goals request (see `docs/decisions/WP-03-hooks.md`).
-/

namespace Ideil.UI

open Ideil.Core

inductive EngineKind where
  | embedded
  | external
deriving BEq, Inhabited, Repr

namespace EngineKind

def name : EngineKind → String
  | .embedded => "embedded"
  | .external => "external"

def parse? : String → Option EngineKind
  | "embedded" => some .embedded
  | "external" => some .external
  | _ => none

end EngineKind

namespace EngineBridge

structure Config where
  kind : EngineKind := .embedded
  /-- Wait this long after the last edit before sending the text. -/
  debounceMs : Nat := 200
  /-- Delay before the one automatic restart after an external engine failure. -/
  autoRestartDelayMs : Nat := 1000
  /-- While elaboration runs longer than this, show its partial diagnostics. -/
  progressiveAfterMs : Nat := 1000
  /-- Diagnostics poll interval while the engine is idle (every tick while busy). -/
  idlePollMs : Nat := 500

def absolutize (p : System.FilePath) : IO System.FilePath := do
  if p.isAbsolute then return p
  return (← IO.currentDir) / p

/--
Working directory of the external engine. **WP-05 hook**: Lake project
detection goes here (walk up from the file to the nearest `lakefile.*` /
`lake-manifest.json` and return that root). The embedded engine's search path
is set by `Ideil.Engine.Embedded.initProcess` (sysroot only).
-/
def engineCwd (path : System.FilePath) : IO System.FilePath := do
  let abs ← absolutize path
  return abs.parent.getD (← IO.currentDir)

def createEngine (cfg : Config) (path : System.FilePath) : IO Engine.Engine := do
  match cfg.kind with
  | .embedded => Engine.Embedded.create
  | .external => Engine.External.create (cwd := some (← engineCwd path))

def convertDiag (d : Engine.Diagnostic) : Diag where
  start := ⟨d.range.start.line, d.range.start.col⟩
  stop := ⟨d.range.stop.line, d.range.stop.col⟩
  severity := match d.severity with
    | .error => .error
    | .warning => .warning
    | .info => .info
  message := d.message

/-- Lines for the goals pane. Goals are separated by a blank line. -/
def goalsLines : Option Engine.Goals → Array String
  | none => #["(no goals at cursor)"]
  | some g =>
    if g.goals.isEmpty then #["no goals"] else
    let body := g.goals.foldl (init := #[]) fun acc goal =>
      (if acc.isEmpty then acc else acc.push "") ++ (goal.splitOn "\n").toArray
    if g.isTermGoal then #["expected type:"] ++ body else body

private def firstLine (s : String) : String :=
  match s.splitOn "\n" with
  | l :: _ => l
  | [] => s

/-- Refs written by background tasks (and read by the UI thread). -/
structure Shared where
  engine : IO.Ref (Option Engine.Engine)
  opBusy : IO.Ref Bool
  /-- Exception thrown by the last op (e.g. the engine could not be created). -/
  opError : IO.Ref (Option String)
  /-- Incremented after every op; part of the goals key so goals refresh after
  each new version or restart. -/
  opEpoch : IO.Ref Nat
  goalsBusy : IO.Ref Bool
  goalsAnswer : IO.Ref (Option (Nat × Option Engine.Goals))

/-- State only touched by the UI thread. -/
structure Local where
  /-- Edited buffer not sent yet, with the file's final-newline flag. -/
  pending : Option (Buffer × Bool) := none
  lastEditMs : Nat := 0
  /-- Last version handed to `update` (`openDoc` is version 0). -/
  version : Nat := 0
  lastDiags : Array Engine.Diagnostic := #[]
  lastDiagPollMs : Nat := 0
  wasBusy : Bool := true
  busySinceMs : Nat := 0
  label : String := ""
  shownError : Option String := none
  /-- One automatic restart is allowed until the engine next reaches idle cleanly. -/
  armed : Bool := true
  restartAt : Option Nat := none
  goalsReq : Nat := 0
  goalsKey : Option (Pos × Nat) := none

structure Bridge where
  cfg : Config
  path : System.FilePath
  sh : Shared
  loc : IO.Ref Local

def textOf (b : Buffer) (finalNewline : Bool) : String :=
  b.toString ++ (if finalNewline then "\n" else "")

def stateText (s : State) : String := textOf s.buf s.doc.finalNewline

/-- Run `act` in a dedicated background task as the single in-flight op. -/
def runOp (br : Bridge) (act : Option Engine.Engine → IO Unit) : IO Unit := do
  br.sh.opBusy.set true
  br.sh.opError.set none
  let _ ← IO.asTask (prio := .dedicated) do
    try
      act (← br.sh.engine.get)
    catch e =>
      br.sh.opError.set (some (toString e))
    finally
      br.sh.opEpoch.modify (· + 1)
      br.sh.opBusy.set false

/-- Create the engine (if needed) and open the document with `text`. -/
def openOp (br : Bridge) (text : String) : Option Engine.Engine → IO Unit := fun eng? => do
  let eng ← match eng? with
    | some e => pure e
    | none =>
      let e ← createEngine br.cfg br.path
      br.sh.engine.set (some e)
      pure e
  eng.openDoc (← absolutize br.path) text

def new (cfg : Config) (path : System.FilePath) : IO Bridge := do
  let sh : Shared := {
    engine := ← IO.mkRef none
    opBusy := ← IO.mkRef false
    opError := ← IO.mkRef none
    opEpoch := ← IO.mkRef 0
    goalsBusy := ← IO.mkRef false
    goalsAnswer := ← IO.mkRef none }
  return { cfg, path, sh, loc := ← IO.mkRef {} }

def onOpen (br : Bridge) (s : State) : IO Unit := do
  br.loc.modify fun l => { l with busySinceMs := 0, label := "" }
  runOp br (openOp br (stateText s))

def onDocChanged (br : Bridge) (s : State) : IO Unit := do
  let now ← IO.monoMsNow
  br.loc.modify fun l => { l with pending := some (s.buf, s.doc.finalNewline), lastEditMs := now }

/--
**WP-07 hook**: called after every successful Ctrl-S. Start the on-save kernel
check (con-leche) here in a background task and report its result through a
later `poll` (`checkLabel`/`kernelLabel`). For now it only marks the check as
pending.
-/
def onSaved (_br : Bridge) (_s : State) : IO (Array EngineUpdate) :=
  return #[{ checkLabel := some "check: pending" }]

def onRestart (br : Bridge) (_s : State) : IO Unit := do
  let now ← IO.monoMsNow
  br.loc.modify fun l => { l with armed := true, restartAt := some now }

def onQuit (br : Bridge) : IO Unit := do
  -- let an in-flight op (usually a quick `update`) finish, but not forever
  let deadline := (← IO.monoMsNow) + 3000
  while (← br.sh.opBusy.get) && (← IO.monoMsNow) < deadline do
    IO.sleep 10
  if let some e ← br.sh.engine.get then
    e.shutdown

private def startGoals (br : Bridge) (eng : Engine.Engine) (id : Nat) (p : Pos) : IO Unit := do
  br.sh.goalsBusy.set true
  let _ ← IO.asTask (prio := .dedicated) do
    try
      let g ← eng.goalsAt ⟨p.line, p.col⟩
      br.sh.goalsAnswer.set (some (id, g))
    catch _ =>
      br.sh.goalsAnswer.set (some (id, none))
    finally
      br.sh.goalsBusy.set false

def poll (br : Bridge) (s : State) : IO (Array EngineUpdate) := do
  let now ← IO.monoMsNow
  let cfg := br.cfg
  let mut loc ← br.loc.get
  let mut out : EngineUpdate := {}
  -- 1. scheduled or forced restart
  if let some t := loc.restartAt then
    if now ≥ t && !(← br.sh.opBusy.get) then
      -- unsent edits ride along with the restart
      let edited := loc.pending.isSome
      let v := loc.version + 1
      loc := { loc with restartAt := none, shownError := none, pending := none, version := v }
      let text := stateText s
      runOp br fun eng? => do
        match eng? with
        | some e =>
          e.restart
          if edited then e.update v text
        | none => openOp br text none
  -- 2. debounced edit
  let eng? ← br.sh.engine.get
  if let some (buf, fnl) := loc.pending then
    if let some eng := eng? then
      if now - loc.lastEditMs ≥ cfg.debounceMs && !(← br.sh.opBusy.get) then
        let v := loc.version + 1
        loc := { loc with pending := none, version := v }
        let text := textOf buf fnl
        runOp br fun _ => eng.update v text
  -- 3. status, errors, label
  let opBusy ← br.sh.opBusy.get
  let st? ← eng?.mapM (·.status)
  let err := (st?.bind (·.lastError)) <|> (← br.sh.opError.get)
  let busy := opBusy || loc.pending.isSome || (st?.map (·.busy)).getD false
  if busy && !loc.wasBusy then loc := { loc with busySinceMs := now }
  if err != loc.shownError then
    loc := { loc with shownError := err }
    if let some e := err then
      let auto := cfg.kind == .external && loc.armed && loc.restartAt.isNone
      if auto then
        loc := { loc with armed := false, restartAt := some (now + cfg.autoRestartDelayMs) }
      let hint := if auto then " (restarting in 1 s)" else " (Ctrl-R restarts)"
      out := { out with message := some s!"engine error: {firstLine e}{hint}" }
  let mark := if err.isSome then "✗" else if busy then "⟳" else "✓"
  let label := s!"{cfg.kind.name} {mark}"
  if label != loc.label then
    loc := { loc with label }
    out := { out with engineLabel := some label }
  -- 4. diagnostics: on every idle transition, then on change
  if let some eng := eng? then
    let finished := loc.wasBusy && !busy
    if finished && err.isNone then loc := { loc with armed := true }
    let due := if busy then now - loc.busySinceMs ≥ cfg.progressiveAfterMs
      else finished || now - loc.lastDiagPollMs ≥ cfg.idlePollMs
    if due then
      let ds ← eng.diagnostics
      loc := { loc with lastDiagPollMs := now }
      if finished || ds != loc.lastDiags then
        loc := { loc with lastDiags := ds }
        out := { out with diagnostics := some (ds.map convertDiag) }
  loc := { loc with wasBusy := busy }
  -- 5. goals: accept a fresh answer, then ask again if the key moved
  let key := (s.buf.cur, ← br.sh.opEpoch.get)
  if let some (id, g) ← br.sh.goalsAnswer.swap none then
    if id == loc.goalsReq && loc.goalsKey == some key && !busy then
      out := { out with goalsText := some (goalsLines g) }
  if let some eng := eng? then
    if s.showGoals && !busy && err.isNone && loc.goalsKey != some key
        && !(← br.sh.goalsBusy.get) then
      let id := loc.goalsReq + 1
      loc := { loc with goalsReq := id, goalsKey := some key }
      startGoals br eng id s.buf.cur
  br.loc.set loc
  let empty := out.engineLabel.isNone && out.diagnostics.isNone && out.goalsText.isNone &&
    out.message.isNone
  return if empty then #[] else #[out]

def hooks (br : Bridge) : Hooks where
  onOpen := onOpen br
  poll := poll br
  onDocChanged := onDocChanged br
  onSaved := onSaved br
  onRestart := onRestart br
  onQuit := onQuit br

end EngineBridge

end Ideil.UI
