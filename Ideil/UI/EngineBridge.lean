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

/-! ## Engine guards (moved from `Main.lean`, WP2-C) -/

/-- Whether a line of `text` starts (after indentation) with `#eval`. -/
def hasEval (text : String) : Bool :=
  (text.splitOn "\n").any fun l => (l.trimAsciiStart.copy).startsWith "#eval"

/-- The `IDEIL_EVAL_GUARD=warn` message (the default; docs/decisions/WP2-C-eval-guard-default.md). -/
def evalWarnMessage : String :=
  "#eval runs inside the editor; a runaway #eval cannot be stopped by Ctrl-R (IDEIL_EVAL_GUARD=external for the old behaviour)"

/--
Engine guards for the embedded engine (docs/decisions/WP-08-eval-guard.md,
WP-08-memory-guard.md, WP2-C-eval-guard-default.md), used by both mains and on every tab
switch: a file with more than `IDEIL_EMBEDDED_MAX_LINES` lines (default 10000, 0 = no
limit; QA1-02) is opened with the external engine. A file with `#eval` follows
`IDEIL_EVAL_GUARD`: `warn` (default) stays embedded and says so once, `external` uses the
external engine (a deep recursion there aborts only a `lean` child, QA1-01, and Ctrl-R
stops a runaway loop, QA1-06), `off` says nothing. Returns the engine name to use and a
message for the message line.
-/
def guardEngine (name : String) (path : System.FilePath) : IO (String × String) := do
  if name != "embedded" then return (name, "")
  let text ← try Ideil.Rt.IO.readFile path catch _ => pure ""
  let maxLines := ((← IO.getEnv "IDEIL_EMBEDDED_MAX_LINES").bind String.toNat?).getD 10000
  let lines := (text.splitOn "\n").length - (if text.endsWith "\n" then 1 else 0)
  if maxLines > 0 && lines > maxLines then
    return ("external", s!"{lines} lines > IDEIL_EMBEDDED_MAX_LINES={maxLines}: using the external engine")
  let guard := (← IO.getEnv "IDEIL_EVAL_GUARD").getD "warn"
  if guard == "off" || !hasEval text then return (name, "")
  if guard == "external" then
    return ("external", "File has #eval: using the external engine (IDEIL_EVAL_GUARD=off keeps embedded)")
  return (name, evalWarnMessage)

structure Config where
  /-- The engine asked for (flag / `IDEIL_ENGINE`); each tab's engine is this after the
  guards (`kindFor`). -/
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

/-- The engine for a tab on `path`: `cfg.kind` after `guardEngine`, plus its message. -/
def kindFor (cfg : Config) (path : System.FilePath) : IO (EngineKind × String) := do
  let (name, msg) ← guardEngine cfg.kind.name path
  return ((EngineKind.parse? name).getD cfg.kind, msg)

/-- Create the engine of `kind` for `path`, Lake-project aware (WP-05). -/
def createEngine (cfg : Config) (kind : EngineKind) (path : System.FilePath) :
    IO (Engine.Engine × Project.ProjectInfo) := do
  match kind with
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

-- P5 begin
/-- Structured goals → the infoview's UI mirror (no `Lean.*` on the UI side). -/
def uiGoalsOf (g : Engine.StructuredGoals) : UIGoals where
  goals := g.goals.map fun x => {
    userName? := x.userName?, type := x.type, goalPrefix := x.goalPrefix,
    isInserted := x.isInserted, isRemoved := x.isRemoved,
    hyps := x.hyps.map fun h => {
      names := h.names, type := h.type, value? := h.value?, isInstance := h.isInstance,
      isInserted := h.isInserted, isRemoved := h.isRemoved } }
  isTermGoal := g.isTermGoal

/-- Plain `goalsAt` text (external engine) → one plain pseudo-goal per goal string (`hyps :=
#[]`, `goalPrefix := ""`: the text is shown as it is); `none` → nothing at the cursor. -/
def plainGoalsOf : Option Engine.Goals → UIGoals
  | none => { note? := some "No goals at cursor" }
  | some g => {
      goals := g.goals.map fun t => { type := t, goalPrefix := "" }
      isTermGoal := g.isTermGoal }
-- P5 end

private def firstLine (s : String) : String :=
  match s.splitOn "\n" with
  | l :: _ => l
  | [] => s

/-- Refs written by background tasks (and read by the UI thread). -/
structure Shared where
  engine : IO.Ref (Option Engine.Engine)
  /-- Kind and Lake workspace root the current engine was created for (WP2-C): a tab switch
  re-points it with `openDoc` when both match, else recreates it. -/
  engineTag : IO.Ref (Option (EngineKind × Option System.FilePath))
  opBusy : IO.Ref Bool
  /-- Exception thrown by the last op (e.g. the engine could not be created). -/
  opError : IO.Ref (Option String)
  /-- Incremented after every op; part of the goals key so goals refresh after
  each new version or restart. -/
  opEpoch : IO.Ref Nat
  goalsBusy : IO.Ref Bool
  /-- Last goals answer, already converted for the infoview (P5), with its request id. -/
  goalsAnswer : IO.Ref (Option (Nat × UIGoals))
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
  -- P3 begin
  /-- A `semanticTokens` request is in flight (single-flight, like `goalsBusy`). -/
  semBusy : IO.Ref Bool
  /-- Last answer: the op epoch and the line texts it was asked for, and the tokens. -/
  semAnswer : IO.Ref (Option (Nat × Array String × Option Engine.Tokens))
  -- P3 end

/-- State only touched by the UI thread. -/
structure Local where
  /-- The document the engine follows: the active tab (WP2-C). -/
  path : System.FilePath := "untitled.lean"
  /-- Its engine (`Config.kind` after the guards). -/
  kind : EngineKind := .embedded
  /-- Read-only or unreadable tab: no engine work at all. -/
  noEngine : Bool := false
  noEngineShown : Bool := false
  /-- The active tab changed; the next poll with no op in flight opens it. -/
  switchWanted : Bool := false
  /-- Guard message for the tab being switched to. -/
  switchMsg : String := ""
  /-- Answers (diagnostics, goals) are for the previous document until `opEpoch` reaches
  this: the switch op's epoch. -/
  switchEpoch : Nat := 0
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
  /-- (position, op epoch, width) of the last goals request (P5: the position is the pinned
  one when the infoview is pinned). -/
  goalsKey : Option (Pos × Nat × Nat) := none
  /-- `IDEIL_INFOVIEW_AUTO=off` disables auto-show (read once; `none` until then). -/
  autoShow? : Option Bool := none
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
  -- P3 begin
  /-- Lines of the text last handed to the engine (`openDoc` / `update` / restart): the text
  semantic tokens describe, kept with them for the per-line stale check. -/
  sentLines : Array String := #[]
  /-- When the last semantic-tokens request went out (ms). -/
  lastSemMs : Nat := 0
  -- P3 end

structure Bridge where
  cfg : Config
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
def openOp (br : Bridge) (kind : EngineKind) (path : System.FilePath) (text : String) :
    Option Engine.Engine → IO Unit := fun eng? => do
  let eng ← match eng? with
    | some e => pure e
    | none =>
      let (e, info) ← createEngine br.cfg kind path
      br.sh.project.set (some info)
      br.sh.engine.set (some e)
      br.sh.engineTag.set (some (kind, (← Project.find? path).map (·.root)))
      pure e
  eng.openDoc (← absolutize path) text

/-- The tab switch op (WP2-C): the same engine kind in the same Lake workspace is re-pointed
at `path` (`openDoc`, a fresh elaboration); otherwise the old engine is shut down and a new
one created (`Lean.initSearchPath` is process-global, so one engine follows the tab). -/
def switchOp (br : Bridge) (kind : EngineKind) (path : System.FilePath) (text : String) :
    Option Engine.Engine → IO Unit := fun eng? => do
  let root := (← Project.find? path).map (·.root)
  match eng?, ← br.sh.engineTag.get with
  | some e, some (k, r) =>
    if k == kind && r == root then e.openDoc (← absolutize path) text
    else
      e.shutdown
      br.sh.engine.set none
      openOp br kind path text none
  | some e, none =>
    e.shutdown
    br.sh.engine.set none
    openOp br kind path text none
  | none, _ => openOp br kind path text none

def new (cfg : Config) (path : System.FilePath) : IO Bridge := do
  let sh : Shared := {
    engine := ← IO.mkRef none
    engineTag := ← IO.mkRef none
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
    build := ← IO.mkRef none
    semBusy := ← IO.mkRef false
    semAnswer := ← IO.mkRef none }
  return { cfg, sh, loc := ← IO.mkRef { path, kind := cfg.kind } }

/-- A tab without an engine: read-only (go-to-definition targets) or unreadable. -/
def noEngineFor (s : State) : Bool := s.readOnly || s.doc.loadError.isSome

def onOpen (br : Bridge) (s : State) : IO Unit := do
  let path := s.doc.path
  if noEngineFor s then
    br.loc.modify fun l => { l with path, noEngine := true, noEngineShown := false }
    return
  let (kind, _) ← kindFor br.cfg path
  br.loc.modify fun l => { l with busySinceMs := 0, label := "", path, kind, noEngine := false,
                                  sentLines := s.buf.lines }
  runOp br (openOp br kind path (stateText s))

/-- The active tab changed (WP2-C): reset the per-document state and ask `poll` to open the
new document (as soon as no op is in flight, `switchOp`). Answers for the previous
document are dropped: `poll` ignores diagnostics and goals until the switch op's epoch, and
every update carries `path`. Inactive tabs keep their last diagnostics as a snapshot. -/
def onDocSwitched (br : Bridge) (s : State) : IO Unit := do
  let path := s.doc.path
  let noEngine := noEngineFor s
  let l0 ← br.loc.get
  let (kind, msg) ← if noEngine then pure (l0.kind, "") else kindFor br.cfg path
  br.loc.set { l0 with
    path, kind, noEngine, noEngineShown := false, switchWanted := !noEngine, switchMsg := msg,
    pending := none, version := 0, lastDiags := #[], goalsKey := none, openCheckDone := false,
    kernelDiags := #[], wasBusy := true, label := "", checkWanted := false, routeWanted := false,
    restartAt := none, kernelLabelSent := l0.kernelLabelSent && kind == l0.kind && !l0.noEngine,
    projectShown := false, toolchainTag := "", projectWarning := false }

def onDocChanged (br : Bridge) (s : State) : IO Unit := do
  let now ← IO.monoMsNow
  br.loc.modify fun l => { l with pending := some (s.buf, s.doc.finalNewline), lastEditMs := now }

/-- The kernel badge before any lean4lean result. -/
def initialKernelLabel (cfg : Config) (kind : EngineKind := cfg.kind) : String :=
  if kind == .external then "kernel: cpp (external)" else
  match cfg.kernel with
  | .cpp => "kernel: cpp"
  | .skip => "kernel: NONE"
  | .lean4lean => "kernel: lean4lean ⟳"

/-- Called after every successful Ctrl-S: the check starts on the next idle
`poll` (the saved text may still be waiting for the debounce). -/
def onSaved (br : Bridge) (_s : State) : IO (Array EngineUpdate) := do
  if br.cfg.checker == .off then return #[{ checkLabel := some "check: off" }]
  if (← br.loc.get).noEngine then return #[]
  if (← br.loc.get).kind == .external then return #[{ checkLabel := some "check: n/a (external)" }]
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
  let path := s.doc.path
  match ← Project.find? path with
  | none =>
    br.sh.build.set none
    br.loc.modify fun l => { l with buildSent := none }
    -- a one-line explanation through the panel itself
    let r : Project.Run := {
      root := ← Project.fileDir path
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

/-- Build output as panel data, entries resolved against every open tab (WP2-C): `file` is
the tab's exact `doc.path` when the file is open, else its absolute path; `inOpenFile`
says it is the active tab. -/
def buildData (s : State) (r : Project.Run) (snap : Project.Snapshot) : IO BuildData := do
  let me ← absolutize s.doc.path
  let mut entries := #[]
  for e in Project.parseOutput snap.lines do
    let f : System.FilePath := e.file
    let f := if f.isAbsolute then f else r.root / f
    let mut file := f.toString
    for d in s.docs do
      if ← sameFile f (← absolutize d.doc.path) then
        file := d.doc.path.toString
        break
    entries := entries.push {
      label := s!"{e.file}:{e.line}:{e.col}", line := e.line, col := e.col,
      isError := e.isError, inOpenFile := ← sameFile f me, outLine := e.outLine, file : BuildEntry }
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

/-- Goals at `p` for the infoview: `goalsStructuredAt` at `width`, falling back to the plain
`goalsAt` text when it answers `none` (external engine, or nothing at the position). -/
private def startGoals (br : Bridge) (eng : Engine.Engine) (id : Nat) (p : Pos) (width : Nat) :
    IO Unit := do
  br.sh.goalsBusy.set true
  let _ ← IO.asTask (prio := .dedicated) do
    try
      let ep : Engine.Pos := ⟨p.line, p.col⟩
      let g ← match ← eng.goalsStructuredAt ep width with
        | some g => pure (uiGoalsOf g)
        | none => do pure (plainGoalsOf (← eng.goalsAt ep))
      br.sh.goalsAnswer.set (some (id, g))
    catch _ =>
      br.sh.goalsAnswer.set (some (id, plainGoalsOf none))
    finally
      br.sh.goalsBusy.set false

-- P3 begin
/-- Engine token kind → lexer overlay kind. -/
def semKindOf : Engine.TokenKind → Ideil.Lang.Lex.SemKind
  | .keyword => .keyword
  | .variable => .variable
  | .property => .property
  | .function => .function
  | .sorryLike => .sorryLike
  | .other => .other

/-- Engine tokens grouped per line, paired with the line texts they were computed for. -/
def semLinesOf (t : Engine.Tokens) (lines : Array String) : SemLines := Id.run do
  let mut per : Array (Array Ideil.Lang.Lex.SemTok) := Array.replicate lines.size #[]
  for tk in t.tokens do
    if tk.line < per.size then
      per := per.modify tk.line (·.push ⟨tk.col, tk.len, semKindOf tk.kind⟩)
  return { toks := per, text := lines, version := t.version, complete := t.complete }

/-- Ask for the semantic tokens of the finished prefix in a background task (single-flight). -/
private def startSemTokens (br : Bridge) (eng : Engine.Engine) (epoch : Nat)
    (lines : Array String) : IO Unit := do
  br.sh.semBusy.set true
  let _ ← IO.asTask (prio := .dedicated) do
    try
      br.sh.semAnswer.set (some (epoch, lines, ← eng.semanticTokens))
    catch _ =>
      br.sh.semAnswer.set (some (epoch, lines, none))
    finally
      br.sh.semBusy.set false
-- P3 end

/-- `poll` for a tab without an engine: say so once. -/
def pollNoEngine (br : Bridge) (s : State) (loc : Local) : IO (Array EngineUpdate) := do
  if loc.noEngineShown then return #[]
  br.loc.set { loc with noEngineShown := true }
  let why := if s.readOnly then "read-only" else "unreadable"
  return #[{ path := some loc.path, engineLabel := some s!"engine: - ({why})",
             kernelLabel := some "kernel: -", checkLabel := some "check: -", diagnostics := some #[],
             goalsText := some #[s!"({why} file; no engine)"],
             goals := some ({ note? := some s!"({why} file; no engine)" }, s.buf.cur) }]

def poll (br : Bridge) (s : State) : IO (Array EngineUpdate) := do
  let now ← IO.monoMsNow
  let cfg := br.cfg
  let mut loc ← br.loc.get
  if loc.noEngine then return ← pollNoEngine br s loc
  let mut out : EngineUpdate := {}
  -- 0. the active tab changed (WP2-C): open it once no op is in flight
  if loc.switchWanted && !(← br.sh.opBusy.get) then
    let epoch ← br.sh.opEpoch.get
    loc := { loc with switchWanted := false, pending := none, version := 0, switchEpoch := epoch + 1,
                      sentLines := s.buf.lines }
    if !loc.switchMsg.isEmpty then out := { out with message := some loc.switchMsg }
    runOp br (switchOp br loc.kind loc.path (stateText s))
  let switching := loc.switchWanted || (← br.sh.opEpoch.get) < loc.switchEpoch
  -- 1. scheduled or forced restart
  if let some t := loc.restartAt then
    if now ≥ t && !(← br.sh.opBusy.get) && !switching then
      -- unsent edits ride along with the restart
      let edited := loc.pending.isSome
      let v := loc.version + 1
      -- `shownError` stays: the old error is still in the refs until the restart
      -- op clears it, and must not be re-announced as a new one (QA1-10)
      loc := { loc with restartAt := none, pending := none, version := v, sentLines := s.buf.lines }
      let text := stateText s
      runOp br fun eng? => do
        match eng? with
        | some e =>
          e.restart
          if edited then e.update v text
        | none => openOp br loc.kind loc.path text none
  -- 2. debounced edit
  let eng? ← br.sh.engine.get
  if let some (buf, fnl) := loc.pending then
    if let some eng := eng? then
      if now - loc.lastEditMs ≥ cfg.debounceMs && !(← br.sh.opBusy.get) && !switching then
        let v := loc.version + 1
        loc := { loc with pending := none, version := v, sentLines := buf.lines }
        let text := textOf buf fnl
        runOp br fun _ => eng.update v text
  -- 3. status, errors, label
  let opBusy ← br.sh.opBusy.get
  let st? ← eng?.mapM (·.status)
  let err := (st?.bind (·.lastError)) <|> (← br.sh.opError.get)
  let busy := opBusy || switching || loc.pending.isSome || (st?.map (·.busy)).getD false
  if busy && !loc.wasBusy then
    loc := { loc with busySinceMs := now }
    -- P5: the infoview shows `(updating…)` until fresh goals arrive
    out := { out with infoStale := some true }
    -- lean4lean errors belong to the previous version
    if !loc.kernelDiags.isEmpty then
      loc := { loc with kernelDiags := #[] }
      out := { out with diagnostics := some (loc.lastDiags.map convertDiag) }
    if loc.kind == .embedded && cfg.kernel == .lean4lean then
      out := { out with kernelLabel := some "kernel: lean4lean ⟳" }
  if !loc.kernelLabelSent then
    loc := { loc with kernelLabelSent := true }
    out := { out with kernelLabel := some (initialKernelLabel cfg loc.kind) }
    if cfg.checker == .off then out := { out with checkLabel := some "check: off" }
    else if loc.kind == .external then out := { out with checkLabel := some "check: n/a (external)" }
  if err != loc.shownError then
    -- recovered: drop the stale "engine error" message (QA1-10)
    if err.isNone && s.message.startsWith "engine error" then
      out := { out with message := some "" }
    loc := { loc with shownError := err }
    if let some e := err then
      let auto := loc.kind == .external && loc.armed && loc.restartAt.isNone
      if auto then
        loc := { loc with armed := false, restartAt := some (now + cfg.autoRestartDelayMs) }
      let hint := if auto then " (restarting in 1 s)" else " (Ctrl-R restarts)"
      out := { out with message := some s!"engine error: {firstLine e}{hint}" }
  let mark := if err.isSome then "✗" else if busy then "⟳" else "✓"
  let label := s!"{loc.kind.name} {mark}{loc.toolchainTag}"
  if label != loc.label then
    loc := { loc with label }
    out := { out with engineLabel := some label }
  -- 4. diagnostics: on every idle transition, then on change
  if let some eng := (if switching then none else eng?) then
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
    -- 4a. semantic tokens (P3): on the idle transition and every `progressiveAfterMs` while
    -- busy; only when the engine holds `sentLines` (no op in flight), single-flight
    let semDue := finished || (busy && now - loc.lastSemMs ≥ cfg.progressiveAfterMs)
    if semDue && err.isNone && !opBusy && !(← br.sh.semBusy.get) then
      loc := { loc with lastSemMs := now }
      startSemTokens br eng (← br.sh.opEpoch.get) loc.sentLines
    -- 4b. kernel checks (WP-07), embedded engine only
    if finished && err.isNone && loc.kind == .embedded then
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
  if let some (epoch, lines, toks?) ← br.sh.semAnswer.swap none then
    -- an answer from before the latest op (edit, restart, switch) is dropped
    if epoch == (← br.sh.opEpoch.get) && !switching then
      if let some toks := toks? then
        out := { out with semTokens := some (semLinesOf toks lines) }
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
      let d ← buildData s r snap
      out := { out with build := some d }
      if firstDone then
        if out.message.isNone then out := { out with message := some s!"Build: {d.summary}" }
        Project.invalidate r.root
        let importErr := loc.lastDiags.any fun d => d.severity == .error && d.range.start.line == 0
        if (loc.projectWarning || importErr) && eng?.isSome && loc.restartAt.isNone then
          loc := { loc with projectWarning := false, restartAt := some now }
  -- 5. goals (P5): accept a fresh answer, then ask again if the key moved. The position is
  -- the pinned one when the infoview is pinned; the width is the infoview's hypothesis width.
  -- While the pane is hidden goals are still asked for until the document's auto-show fired.
  let gpos := s.cur.info.pinned.getD s.buf.cur
  let gwidth := max 20 (s.infoWidth - 6)
  let key := (gpos, ← br.sh.opEpoch.get, gwidth)
  if let some (id, g) ← br.sh.goalsAnswer.swap none then
    if id == loc.goalsReq && loc.goalsKey == some key && !busy then
      out := { out with goals := some (g, gpos) }
  let autoShow ← match loc.autoShow? with
    | some b => pure b
    | none => do
      let b := (← IO.getEnv "IDEIL_INFOVIEW_AUTO") != some "off"
      loc := { loc with autoShow? := some b }
      pure b
  let wanted := s.showGoals ||
    (autoShow && !s.cur.info.autoShown && Layout.infoFits s.prefs s.cols)
  if let some eng := eng? then
    if wanted && !busy && err.isNone && loc.goalsKey != some key
        && !(← br.sh.goalsBusy.get) then
      let id := loc.goalsReq + 1
      loc := { loc with goalsReq := id, goalsKey := some key }
      startGoals br eng id gpos gwidth
  br.loc.set loc
  let empty := out.engineLabel.isNone && out.diagnostics.isNone && out.goalsText.isNone &&
    out.goals.isNone && out.infoStale.isNone &&
    out.message.isNone && out.kernelLabel.isNone && out.checkLabel.isNone && out.build.isNone &&
    out.semTokens.isNone
  -- the document these answers are for: the reducer drops doc-level fields for another tab
  return if empty then #[] else #[{ out with path := some loc.path }]

def hooks (br : Bridge) : Hooks where
  onOpen := onOpen br
  poll := poll br
  onDocChanged := onDocChanged br
  onSaved := onSaved br
  onRestart := onRestart br
  onBuild := onBuild br
  onDocSwitched := onDocSwitched br
  onQuit := onQuit br

end EngineBridge

end Ideil.UI
