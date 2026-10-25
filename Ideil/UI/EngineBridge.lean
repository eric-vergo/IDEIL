import Ideil.Engine
import Ideil.UI.App
import Ideil.Kernel.Verify
import Ideil.Kernel.Route
import Ideil.Project.Engines
import Ideil.Project.Build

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

## Kernel checks (WP-07)

* **check** (`Config.checker`): after Ctrl-S, and once after open when the file
  has no errors, the next idle `poll` with nothing pending starts one
  background task that exports the file's constants and runs con-leche
  (`Ideil.Kernel.Verify`). The result becomes `checkLabel`.
* **kernel route** (`Config.kernel`): with `lean4lean`, every idle transition
  starts (at most one) background replay of the version's commands through
  lean4lean (`Ideil.Kernel.Route`). Its errors are appended to the engine's
  diagnostics; a result for an outdated op epoch is dropped.

## Lake projects (WP-05)

`createEngine` goes through `Ideil.Project.createExternal`/`createEmbedded`
(workspace root as cwd and the project's toolchain for the external server;
Lake's search path for the embedded engine). Its `ProjectInfo` lands in
`Shared.project`; `poll` shows the warning once and appends a foreign
toolchain tag to the engine label. Ctrl-B (`onBuild`) starts `lake build` in
the root (`Ideil.Project.Build`, background tasks); `poll` turns the run's
output into `EngineUpdate.build` while it changes. When a build finishes and
the open file had a setup warning or an import error, the engine restarts so
the fresh `.olean`s are imported.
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
  /-- On-save verified re-check (WP-07). -/
  checker : Kernel.Verify.Checker := .conLeche
  checkTimeoutMs : Nat := 30000
  /-- Who type-checks declarations in the embedded engine (WP-07). -/
  kernel : Kernel.Route.Mode := .cpp

def absolutize (p : System.FilePath) : IO System.FilePath := do
  if p.isAbsolute then return p
  return (← IO.currentDir) / p

/-- Working directory of the external engine: the Lake workspace root
(WP-05), else the file's directory. -/
def engineCwd (path : System.FilePath) : IO System.FilePath :=
  Project.engineCwd path

/-- Create the engine for `path`, Lake-project aware (WP-05). -/
def createEngine (cfg : Config) (path : System.FilePath) : IO (Engine.Engine × Project.ProjectInfo) := do
  match cfg.kind with
  | .embedded =>
    -- WP-11: show `#eval` results computed by `Ideil.Rt.Interp` (IDEIL_INTERP=off disables)
    Engine.Embedded.interpDisplay.set true
    Project.createEmbedded path (skipKernelTC := cfg.kernel.skipsCpp)
  | .external => Project.createExternal path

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
  checkBusy : IO.Ref Bool
  /-- Label of the last finished check, taken by `poll`. -/
  checkAnswer : IO.Ref (Option String)
  routeBusy : IO.Ref Bool
  /-- Last finished lean4lean replay, with the op epoch it ran at. -/
  routeAnswer : IO.Ref (Option (Nat × Kernel.Route.Outcome))
  /-- Set by `createEngine` (WP-05). -/
  project : IO.Ref (Option Project.ProjectInfo)
  /-- Current or last `lake build` (WP-05). -/
  build : IO.Ref (Option Project.Run)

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
  /-- A check is due on the next idle poll (Ctrl-S, or the one after open). -/
  checkWanted : Bool := false
  /-- The automatic check after open has been decided. -/
  openCheckDone : Bool := false
  /-- A lean4lean replay is due on the next idle poll. -/
  routeWanted : Bool := false
  /-- lean4lean errors for the current version, shown with the engine's diagnostics. -/
  kernelDiags : Array Engine.Diagnostic := #[]
  kernelLabelSent : Bool := false
  /-- WP-05: project info shown (warning message, toolchain tag). -/
  projectShown : Bool := false
  toolchainTag : String := ""
  projectWarning : Bool := false
  /-- WP-05: last build output sent (line count, finished, elapsed tenths). -/
  buildSent : Option (Nat × Bool × Nat) := none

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
      let (e, info) ← createEngine br.cfg br.path
      br.sh.project.set (some info)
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
    goalsAnswer := ← IO.mkRef none
    checkBusy := ← IO.mkRef false
    checkAnswer := ← IO.mkRef none
    routeBusy := ← IO.mkRef false
    routeAnswer := ← IO.mkRef none
    project := ← IO.mkRef none
    build := ← IO.mkRef none }
  return { cfg, path, sh, loc := ← IO.mkRef {} }

def onOpen (br : Bridge) (s : State) : IO Unit := do
  br.loc.modify fun l => { l with busySinceMs := 0, label := "" }
  runOp br (openOp br (stateText s))

def onDocChanged (br : Bridge) (s : State) : IO Unit := do
  let now ← IO.monoMsNow
  br.loc.modify fun l => { l with pending := some (s.buf, s.doc.finalNewline), lastEditMs := now }

/-- The kernel badge before any lean4lean result. -/
def initialKernelLabel (cfg : Config) : String :=
  if cfg.kind == .external then "kernel: cpp (external)" else
  match cfg.kernel with
  | .cpp => "kernel: cpp"
  | .skip => "kernel: NONE"
  | .lean4lean => "kernel: lean4lean ⟳"

/-- Called after every successful Ctrl-S: the check starts on the next idle
`poll` (the saved text may still be waiting for the debounce). -/
def onSaved (br : Bridge) (_s : State) : IO (Array EngineUpdate) := do
  if br.cfg.checker == .off then return #[{ checkLabel := some "check: off" }]
  if br.cfg.kind == .external then return #[{ checkLabel := some "check: n/a (external)" }]
  br.loc.modify fun l => { l with checkWanted := true }
  return #[{ checkLabel := some "check: pending" }]

/-- Export and check the engine's current environment in a background task. -/
def startCheck (br : Bridge) (eng : Engine.Engine) : IO Unit := do
  br.sh.checkBusy.set true
  let _ ← IO.asTask (prio := .dedicated) do
    try
      let mut label := "check: error"
      if let some r ← eng.elabResult then
        label := (← Kernel.Verify.check br.cfg.checker r.finalEnv br.cfg.checkTimeoutMs).label
      br.sh.checkAnswer.set (some label)
    catch _ =>
      br.sh.checkAnswer.set (some "check: error")
    finally
      br.sh.checkBusy.set false

/-- Replay the current version through lean4lean in a background task. -/
def startRoute (br : Bridge) (eng : Engine.Engine) (epoch : Nat) : IO Unit := do
  br.sh.routeBusy.set true
  let _ ← IO.asTask (prio := .dedicated) do
    try
      if let some r ← eng.elabResult then
        br.sh.routeAnswer.set (some (epoch, ← Kernel.Route.check r))
    catch e =>
      br.sh.routeAnswer.set (some (epoch, { errors := #[{ line := 0, message := s!"lean4lean: {e}" }] }))
    finally
      br.sh.routeBusy.set false

def kernelDiag (e : Kernel.Route.KernelError) : Engine.Diagnostic where
  range := ⟨⟨e.line, 0⟩, ⟨e.line + 1, 0⟩⟩
  severity := .error
  message := e.message

/-- Ctrl-B (WP-05): start `lake build` in the workspace root. Only spawns the
process; output is collected by background tasks and read in `poll`. -/
def onBuild (br : Bridge) (s : State) : IO Unit := do
  if let some r ← br.sh.build.get then
    if ← r.running then return
  match ← Project.find? br.path with
  | none =>
    br.sh.build.set none
    br.loc.modify fun l => { l with buildSent := none }
    -- a one-line explanation through the panel itself
    let r : Project.Run := {
      root := ← Project.fileDir br.path
      lines := ← IO.mkRef #[s!"{s.doc.displayName} is not in a Lake project (no lakefile.lean/lakefile.toml above it)"]
      exitCode := ← IO.mkRef (some 1), startMs := ← IO.monoMsNow, endMs := ← IO.mkRef (← IO.monoMsNow) }
    br.sh.build.set (some r)
  | some ws =>
    let r ← Project.start ws
    if s.dirty then r.lines.modify (·.push "(unsaved changes in the editor are not built; Ctrl-S first)")
    br.sh.build.set (some r)
    br.loc.modify fun l => { l with buildSent := none }

private def sameFile (a b : System.FilePath) : IO Bool := do
  let ra ← try IO.FS.realPath a catch _ => pure a
  let rb ← try IO.FS.realPath b catch _ => pure b
  if ra == rb then return true
  -- macOS file systems are usually case-insensitive (tests/ vs Tests/)
  return System.Platform.isOSX && ra.toString.toLower == rb.toString.toLower

/-- Build output as panel data, entries resolved against the open file. -/
def buildData (br : Bridge) (r : Project.Run) (snap : Project.Snapshot) : IO BuildData := do
  let me ← absolutize br.path
  let mut entries := #[]
  for e in Project.parseOutput snap.lines do
    let f : System.FilePath := e.file
    let f := if f.isAbsolute then f else r.root / f
    entries := entries.push {
      label := s!"{e.file}:{e.line}:{e.col}", line := e.line, col := e.col,
      isError := e.isError, inOpenFile := ← sameFile f me, outLine := e.outLine : BuildEntry }
  let secs (ms : Nat) : String := s!"{ms / 1000}.{(ms % 1000) / 100} s"
  let nErr := (entries.filter (·.isError)).size
  let summary := match snap.exitCode? with
    | none => s!"running {secs snap.elapsedMs}"
    | some c =>
      let errs := if nErr == 1 then "1 error" else s!"{nErr} errors"
      s!"exit {c} in {secs snap.elapsedMs}, {errs}"
  return { lines := snap.lines, entries, running := snap.exitCode?.isNone, summary }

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
      -- `shownError` stays: the old error is still in the refs until the restart
      -- op clears it, and must not be re-announced as a new one (QA1-10)
      loc := { loc with restartAt := none, pending := none, version := v }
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
  if busy && !loc.wasBusy then
    loc := { loc with busySinceMs := now }
    -- lean4lean errors belong to the previous version
    if !loc.kernelDiags.isEmpty then
      loc := { loc with kernelDiags := #[] }
      out := { out with diagnostics := some (loc.lastDiags.map convertDiag) }
    if cfg.kind == .embedded && cfg.kernel == .lean4lean then
      out := { out with kernelLabel := some "kernel: lean4lean ⟳" }
  if !loc.kernelLabelSent then
    loc := { loc with kernelLabelSent := true }
    out := { out with kernelLabel := some (initialKernelLabel cfg) }
    if cfg.checker == .off then out := { out with checkLabel := some "check: off" }
    else if cfg.kind == .external then out := { out with checkLabel := some "check: n/a (external)" }
  if err != loc.shownError then
    -- recovered: drop the stale "engine error" message (QA1-10)
    if err.isNone && s.message.startsWith "engine error" then
      out := { out with message := some "" }
    loc := { loc with shownError := err }
    if let some e := err then
      let auto := cfg.kind == .external && loc.armed && loc.restartAt.isNone
      if auto then
        loc := { loc with armed := false, restartAt := some (now + cfg.autoRestartDelayMs) }
      let hint := if auto then " (restarting in 1 s)" else " (Ctrl-R restarts)"
      out := { out with message := some s!"engine error: {firstLine e}{hint}" }
  let mark := if err.isSome then "✗" else if busy then "⟳" else "✓"
  let label := s!"{cfg.kind.name} {mark}{loc.toolchainTag}"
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
        out := { out with diagnostics := some ((ds ++ loc.kernelDiags).map convertDiag) }
    -- 4b. kernel checks (WP-07), embedded engine only
    if finished && err.isNone && cfg.kind == .embedded then
      if !loc.openCheckDone then
        let clean := !loc.lastDiags.any (·.severity == .error)
        loc := { loc with openCheckDone := true,
                          checkWanted := loc.checkWanted || (clean && cfg.checker != .off) }
      if cfg.kernel == .lean4lean then loc := { loc with routeWanted := true }
    let quiet := !busy && err.isNone && loc.pending.isNone
    if quiet && loc.checkWanted && !(← br.sh.checkBusy.get) then
      loc := { loc with checkWanted := false }
      out := { out with checkLabel := some "check: running" }
      startCheck br eng
    if quiet && loc.routeWanted && !(← br.sh.routeBusy.get) then
      loc := { loc with routeWanted := false }
      startRoute br eng (← br.sh.opEpoch.get)
  if let some label ← br.sh.checkAnswer.swap none then
    out := { out with checkLabel := some label }
  if let some (epoch, o) ← br.sh.routeAnswer.swap none then
    if epoch == (← br.sh.opEpoch.get) && !busy then
      loc := { loc with kernelDiags := o.errors.map kernelDiag }
      out := { out with kernelLabel := some o.label,
                        diagnostics := some ((loc.lastDiags ++ loc.kernelDiags).map convertDiag) }
  loc := { loc with wasBusy := busy }
  -- 4c. Lake project (WP-05): warning, toolchain tag, build output
  if !loc.projectShown then
    if let some info ← br.sh.project.get then
      loc := { loc with projectShown := true, projectWarning := info.warning?.isSome,
                        toolchainTag := (info.toolchainTag?.map (" [" ++ · ++ "]")).getD "" }
      if let some w := info.warning? then
        if out.message.isNone then out := { out with message := some s!"project: {w}" }
  if let some r ← br.sh.build.get then
    let snap ← r.snapshot
    let done := snap.exitCode?.isSome
    let key := (snap.lines.size, done, snap.elapsedMs / 100)
    if loc.buildSent != some key then
      let firstDone := done && !((loc.buildSent.map (·.2.1)).getD false)
      loc := { loc with buildSent := some key }
      let d ← buildData br r snap
      out := { out with build := some d }
      if firstDone then
        if out.message.isNone then out := { out with message := some s!"Build: {d.summary}" }
        Project.invalidate r.root
        let importErr := loc.lastDiags.any fun d => d.severity == .error && d.range.start.line == 0
        if (loc.projectWarning || importErr) && eng?.isSome && loc.restartAt.isNone then
          loc := { loc with projectWarning := false, restartAt := some now }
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
    out.message.isNone && out.kernelLabel.isNone && out.checkLabel.isNone && out.build.isNone
  return if empty then #[] else #[out]

def hooks (br : Bridge) : Hooks where
  onOpen := onOpen br
  poll := poll br
  onDocChanged := onDocChanged br
  onSaved := onSaved br
  onRestart := onRestart br
  onBuild := onBuild br
  onQuit := onQuit br

end EngineBridge

end Ideil.UI
