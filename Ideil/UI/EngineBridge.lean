import Ideil.Engine
import Ideil.UI.App
import Ideil.Kernel.Verify
import Ideil.Kernel.Route
import Ideil.Project.Engines
import Ideil.Project.Build
import Ideil.UI.DocsUrl  -- B4
import Ideil.Project.BlueprintCache  -- round 5 B9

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
  /-- E4b: the embedded engine in an `ideil-engine --serve` worker (`Engine.Supervised`), the
  default of both shells. -/
  | supervised
deriving BEq, Inhabited, Repr

namespace EngineKind

def name : EngineKind → String
  | .embedded => "embedded"
  | .external => "external"
  | .supervised => "supervised"

def parse? : String → Option EngineKind
  | "embedded" => some .embedded
  | "external" => some .external
  | "supervised" => some .supervised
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

/-- F1a (QA5-17): the embedded engine may import at most this many headers in one process
(`IDEIL_EMBEDDED_MAX_IMPORTS`, default 4, 0 = no limit): every header change, tab switch to
another file and restart re-imports, and imported environments are never freed. -/
def maxImports : IO Nat := return ((← IO.getEnv "IDEIL_EMBEDDED_MAX_IMPORTS").bind String.toNat?).getD 4

def importGuardMessage (n : Nat) : String :=
  s!"Imports loaded {n} times (memory is not freed): using the external engine (IDEIL_EMBEDDED_MAX_IMPORTS)"

/-- F-A (QA6-A11): the message when `ws` is on a toolchain other than IDEiL's (the editor then
uses the external engine, which runs that toolchain's `lean`); `none` on IDEiL's own. -/
def foreignToolchainMessage? (ws : Project.Workspace) : Option String :=
  ws.foreignToolchain?.map fun t =>
    s!"Project toolchain {Project.Workspace.shortToolchain t} differs from IDEiL's {Project.Workspace.shortToolchain Project.ideilToolchain}: using the external engine"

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
  if name != "embedded" && name != "supervised" then return (name, "")
  -- F-A (QA6-A11): a project on another toolchain has oleans this process (and the supervised
  -- worker, built with the same toolchain) cannot import: only the external engine works there
  if let some ws ← Project.engineWorkspace? path then  -- F-12 (QA8-112)
    if let some msg := foreignToolchainMessage? ws then return ("external", msg)
  -- E4b: the supervised engine imports in its worker and frees that memory on every respawn,
  -- so the import cap is the embedded engine's only
  if name == "embedded" then
    let maxI ← maxImports
    let n ← Ideil.Engine.Embedded.importCount.get
    if maxI > 0 && n ≥ maxI then return ("external", importGuardMessage n)
  let text ← try Ideil.Rt.IO.readFile path catch _ => pure ""
  let maxLines := ((← IO.getEnv "IDEIL_EMBEDDED_MAX_LINES").bind String.toNat?).getD 10000
  let lines := (text.splitOn "\n").length - (if text.endsWith "\n" then 1 else 0)
  if maxLines > 0 && lines > maxLines then
    return ("external", s!"{lines} lines > IDEIL_EMBEDDED_MAX_LINES={maxLines}: using the external engine")
  let guard := (← IO.getEnv "IDEIL_EVAL_GUARD").getD "warn"
  if guard == "off" || !hasEval text then return (name, "")
  if guard == "external" then
    return ("external", s!"File has #eval: using the external engine (IDEIL_EVAL_GUARD=off keeps {name})")  -- F-2 (QA6-216)
  -- E4b: a runaway `#eval` in the worker dies with it on Ctrl-R (QA1-06): nothing to warn about
  if name == "supervised" then return (name, "")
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

/-- Create the engine of `kind` for `path`, Lake-project aware (WP-05). `.supervised` throws
when the worker cannot be started (`openOp` then falls back to embedded). -/
def createEngine (cfg : Config) (kind : EngineKind) (path : System.FilePath) :
    IO (Engine.Engine × Project.ProjectInfo) := do
  match kind with
  | .embedded =>
    -- WP-11: show `#eval` results computed by `Ideil.Rt.Interp` (IDEIL_INTERP=off disables)
    Engine.Embedded.interpDisplay.set true
    let (eng, info) ← Project.createEmbedded path (skipKernelTC := cfg.kernel.skipsCpp)
    -- FV (QA7-502): this engine runs in the app's process: the scratchpad refuses `#eval`
    -- (a runaway one would grow the app without a cap; `ideil-engine --engine embedded` keeps it)
    return ({ eng with evalScratch := Engine.guardEmbeddedScratch eng.evalScratch }, info)
  | .external => Project.createExternal path
  -- E4b: the worker shows `#eval` results the same way (`--interp`; it inherits IDEIL_INTERP)
  | .supervised => Project.createSupervised path (skipKernelTC := cfg.kernel.skipsCpp) (interp := true)

/-- E4b: the message when the supervised engine cannot be started. -/
def supervisedFallbackMessage (e : String) : String :=
  s!"Supervised engine unavailable ({(e.splitOn "\n").headD e}): using the embedded engine"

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
-- E2b begin
/-- Engine span → UI span (`kind` as a word, `name?` for constants). -/
def uiSpanOf (sp : Engine.Span) : UISpan :=
  let (kind, name?) := match sp.kind with
    | .const n => ("const", some (toString n))
    | .local => ("local", none) | .keyword => ("keyword", none) | .sort => ("sort", none)
    | .literal => ("literal", none) | .mvar => ("mvar", none) | .other => ("other", none)
  { start := sp.start, stop := sp.stop, kind, name? }

def uiSpansOf (ls : Array (Array Engine.Span)) : Array (Array UISpan) := ls.map (·.map uiSpanOf)

def uiGoalPartOf : UIGoalPart → Engine.GoalPart
  | .target => .target
  | .hyp i => .hyp i
  | .value i => .value i
-- E2b end

/-- Structured goals → the infoview's UI mirror (no `Lean.*` on the UI side). E2b: with the
spans and `accomplished`. -/
def uiGoalsOf (g : Engine.StructuredGoals) : UIGoals where
  goals := g.goals.map fun x => {
    userName? := x.userName?, type := x.type, goalPrefix := x.goalPrefix,
    isInserted := x.isInserted, isRemoved := x.isRemoved, typeSpans := uiSpansOf x.typeSpans,
    hyps := x.hyps.map fun h => {
      names := h.names, type := h.type, value? := h.value?, isInstance := h.isInstance,
      isInserted := h.isInserted, isRemoved := h.isRemoved,
      typeSpans := uiSpansOf h.typeSpans, valueSpans := uiSpansOf h.valueSpans } }
  isTermGoal := g.isTermGoal
  accomplished := g.accomplished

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

/-- Round 5 B9: a blueprint build as the bridge started it: the fingerprint of the inputs it
builds from (recorded when it exits 0) and the site's page hashes before it (to report the pages
it changed). `run? = none`: no `vbp` ran (Blueprint: Build found the site up to date). -/
structure BpRun where
  seq : Nat
  run? : Option Project.Run
  ws : Project.Workspace
  info? : Option Project.BlueprintInfo
  fp? : Option Project.BlueprintCache.Fingerprint
  flags : Array String
  pages : Array (String × UInt64)
  /-- Reported to the reducer (`BlueprintUpdate.finished?`). -/
  reported : Bool := false
  /-- The report, once made. -/
  finished? : Option BlueprintFinished := none

/-- Refs written by background tasks (and read by the UI thread). -/
structure Shared where
  engine : IO.Ref (Option Engine.Engine)
  /-- Kind and Lake workspace root the current engine was created for (WP2-C): a tab switch
  re-points it with `openDoc` when both match, else recreates it. -/
  engineTag : IO.Ref (Option (EngineKind × Option System.FilePath))
  /-- Final fix round (QA7-405): the absolute path of the document the current engine has open
  (its last `openDoc`); `none` with no engine. -/
  engineDoc : IO.Ref (Option System.FilePath)
  opBusy : IO.Ref Bool
  /-- F-4 (QA6-102): when the op in flight started (ms). -/
  opSinceMs : IO.Ref Nat
  /-- Exception thrown by the last op (e.g. the engine could not be created). -/
  opError : IO.Ref (Option String)
  /-- Incremented after every op; part of the goals key so goals refresh after
  each new version or restart. -/
  opEpoch : IO.Ref Nat
  goalsBusy : IO.Ref Bool
  /-- Last goals answer, already converted for the infoview (P5), with its request id. -/
  goalsAnswer : IO.Ref (Option (Nat × UIGoals))
  checkBusy : IO.Ref Bool
  /-- Label of the last finished check, taken by `poll`, with the path of the document it
  checked (F-A, QA6-A06). -/
  checkAnswer : IO.Ref (Option (System.FilePath × String))
  routeBusy : IO.Ref Bool
  /-- F-2 (QA6-202): the supervised worker was replaced while a check / lean4lean replay ran
  (the request failed): `poll` runs it again on the new worker. -/
  checkLost : IO.Ref Bool
  routeLost : IO.Ref Bool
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
  -- P7 begin
  /-- Navigation request kinds in flight (`NavKind.tag`; single-flight per kind). -/
  navBusy : IO.Ref (Array Nat)
  /-- Finished navigation answers with the op epoch they were asked at. -/
  navAnswers : IO.Ref (Array (Nat × EngineUpdate))
  -- P7 end
  -- E1b begin
  /-- A `declStatus` request is in flight (single-flight, like `semBusy`). -/
  declBusy : IO.Ref Bool
  /-- Last answer: the op epoch and the line texts it was asked for, and the statuses. -/
  declAnswer : IO.Ref (Option (Nat × Array String × Option Engine.DeclStatuses))
  /-- Last finished checker verdict, with the op epoch it ran at (`checkAnswer` is its label). -/
  verdictAnswer : IO.Ref (Option (Nat × Kernel.Verify.Verdict))
  -- E1b end
  /-- E4b: the supervised engine could not be started (`some msg` until `poll` shows it, then
  `some none`); later tabs asking for it get the embedded engine (`effKind`). -/
  supervisedFailed : IO.Ref (Option (Option String))
  -- round 4 B1 begin
  /-- The blueprint detected for `blueprintRoot` (`none`: not looked up yet; `some none`: none). -/
  blueprintInfo : IO.Ref (Option (Option Project.BlueprintInfo))
  /-- The workspace root `blueprintInfo` was computed for (a root switch re-detects). -/
  blueprintRoot : IO.Ref (Option String)
  /-- The running (or last) `vbp build --serve`; it also sits in `build` while nothing else builds. -/
  serve : IO.Ref (Option Project.Run)
  -- round 4 B1 end
  -- round 5 B9 begin
  /-- The blueprint builds started (`BlueprintFinished.seq` counts them). -/
  bpSeq : IO.Ref Nat
  /-- The last blueprint build: what was known when it started (`BpRun`). -/
  bpRun : IO.Ref (Option BpRun)
  -- round 5 B9 end

/-- State only touched by the UI thread. -/
structure Local where
  /-- The document the engine follows: the active tab (WP2-C). -/
  path : System.FilePath := "untitled.lean"
  /-- Its engine (`Config.kind` after the guards). -/
  kind : EngineKind := .embedded
  /-- Read-only or unreadable tab: no engine work at all. -/
  noEngine : Bool := false
  noEngineShown : Bool := false
  /-- F-4 (QA6-102): the "not responding" message was shown for the engine being created. -/
  stallShown : Bool := false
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
  /-- F-2: checks / replays re-run after a lost answer (at most 2 for this document). -/
  kernelRetries : Nat := 0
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
  -- P7 begin
  /-- The last `State.navReq?` id started (or answered without the engine). -/
  navSeen : Nat := 0
  /-- When the bridge first saw the pending request (id, ms): completion waits 150 ms. -/
  navFirstSeen : Option (Nat × Nat) := none
  -- P7 end
  -- E1b begin
  /-- When the last `declStatus` request went out (ms). -/
  lastDeclMs : Nat := 0
  /-- Last declaration statuses (op epoch, line texts) before the kernel merge. -/
  lastDecl? : Option (Nat × Array String × Engine.DeclStatuses) := none
  /-- Last lean4lean route outcome and checker verdict, with their op epochs. -/
  lastRoute? : Option (Nat × Kernel.Route.Outcome) := none
  lastVerdict? : Option (Nat × Kernel.Verify.Verdict) := none
  /-- Op epochs of the route / check runs last started. -/
  routeRunEpoch? : Option Nat := none
  checkRunEpoch? : Option Nat := none
  /-- A kernel run for the current epoch was in flight at the last poll. -/
  kernelRunning : Bool := false
  /-- Last progress line sent (`none`: nothing sent yet for this document). -/
  lastProgress : Option (Option Nat) := none
  -- E1b end
  -- round 4 B1 begin
  /-- The last blueprint mirror sent: (detected, outDir, url?, serving, building, exit?, outExists). -/
  bpSent : Option (Bool × String × Option String × Bool × Bool × Option UInt32 × Bool) := none
  /-- `<outDir>/index.html` exists (checked on detection and when a blueprint run ends). -/
  bpOutExists : Bool := false
  /-- The build slot's blueprint run was seen building (to refresh `bpOutExists` when it ends). -/
  bpWasBuilding : Bool := false
  -- round 4 B1 end
  /-- Round 5 B9: the `seq` of the last finished blueprint build sent. -/
  bpFinSent : Nat := 0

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
  br.sh.opSinceMs.set (← IO.monoMsNow)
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
      let (kind, e, info) ← try
          let (e, info) ← createEngine br.cfg kind path
          pure (kind, e, info)
        catch err => do
          -- E4b: no worker (not built, not bundled): the embedded engine, said once by `poll`
          if kind != .supervised then throw err
          br.sh.supervisedFailed.set (some (some (supervisedFallbackMessage (toString err))))
          let (e, info) ← createEngine br.cfg .embedded path
          pure (EngineKind.embedded, e, info)
      br.sh.project.set (some info)
      br.sh.engine.set (some e)
      br.sh.engineTag.set (some (kind, (← Project.engineWorkspace? path).map (·.root)))  -- F-12 (QA8-112)
      pure e
  let abs ← absolutize path
  eng.openDoc abs text
  br.sh.engineDoc.set (some abs)  -- final fix round (QA7-405)

/-- Final fix round (QA7-405): a tab switch back to the document the engine (same kind, same
Lake workspace) already has open — Lean → Markdown → Lean — re-sends its text as an `update`
instead of `openDoc`: `openDoc` is a fresh elaboration with its imports, and the supervised
engine starts a new worker for every `openDoc` after the first. -/
def switchKeepsDoc (tag : Option (EngineKind × Option System.FilePath))
    (engineDoc : Option System.FilePath) (kind : EngineKind) (root : Option System.FilePath)
    (abs : System.FilePath) : Bool :=
  tag == some (kind, root) && engineDoc == some abs

/-- The tab switch op (WP2-C): the same engine kind in the same Lake workspace is re-pointed
at `path` (`openDoc`, a fresh elaboration); otherwise the old engine is shut down and a new
one created (`Lean.initSearchPath` is process-global, so one engine follows the tab). -/
def switchOp (br : Bridge) (kind : EngineKind) (path : System.FilePath) (text : String) :
    Option Engine.Engine → IO Unit := fun eng? => do
  let root := (← Project.engineWorkspace? path).map (·.root)  -- F-12 (QA8-112)
  let abs ← absolutize path
  match eng?, ← br.sh.engineTag.get with
  | some e, some (k, r) =>
    if switchKeepsDoc (some (k, r)) (← br.sh.engineDoc.get) kind root abs then e.update 0 text
    else if k == kind && r == root then
      e.openDoc abs text
      br.sh.engineDoc.set (some abs)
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
    engineDoc := ← IO.mkRef none
    opBusy := ← IO.mkRef false
    opSinceMs := ← IO.mkRef 0
    opError := ← IO.mkRef none
    opEpoch := ← IO.mkRef 0
    goalsBusy := ← IO.mkRef false
    goalsAnswer := ← IO.mkRef none
    checkBusy := ← IO.mkRef false
    checkAnswer := ← IO.mkRef none
    routeBusy := ← IO.mkRef false
    checkLost := ← IO.mkRef false
    routeLost := ← IO.mkRef false
    routeAnswer := ← IO.mkRef none
    project := ← IO.mkRef none
    build := ← IO.mkRef none
    semBusy := ← IO.mkRef false
    semAnswer := ← IO.mkRef none
    navBusy := ← IO.mkRef #[]
    navAnswers := ← IO.mkRef #[]
    declBusy := ← IO.mkRef false
    declAnswer := ← IO.mkRef none
    verdictAnswer := ← IO.mkRef none
    supervisedFailed := ← IO.mkRef none
    blueprintInfo := ← IO.mkRef none, blueprintRoot := ← IO.mkRef none, serve := ← IO.mkRef none  -- round 4 B1
    bpSeq := ← IO.mkRef 0, bpRun := ← IO.mkRef none }  -- round 5 B9
  return { cfg, sh, loc := ← IO.mkRef { path, kind := cfg.kind } }

/-- A tab without an engine: read-only (go-to-definition targets), unreadable, or (round 4 C1)
a language without one (Markdown, TOML, …: the tab stays editable). -/
def noEngineFor (s : State) : Bool :=
  s.readOnly || s.doc.loadError.isSome || !s.cur.lang.hasEngine || s.cur.isUntitled  -- F (QA7-406)

/-- F-1 (QA7-116): some open tab (either group) would use an engine. -/
def anyEngineTab (s : State) : Bool :=
  let need (d : EditorDoc) := d.kind == .text && d.lang.hasEngine && !d.readOnly && d.doc.loadError.isNone &&
    !d.isUntitled  -- final fix round (QA7-406): an untitled tab gets its engine once saved
  s.docs.any need || (s.other?.map (·.docs.any need)).getD false

/-- E4b: once the supervised engine failed to start, tabs asking for it use the embedded one. -/
def effKind (br : Bridge) (k : EngineKind) : IO EngineKind := do
  if k == .supervised && (← br.sh.supervisedFailed.get).isSome then return .embedded
  return k

def onOpen (br : Bridge) (s : State) : IO Unit := do
  let path := s.doc.path
  if noEngineFor s then
    br.loc.modify fun l => { l with path, noEngine := true, noEngineShown := false }
    return
  let (kind, _) ← kindFor br.cfg path
  let kind ← effKind br kind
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
  let kind ← effKind br kind
  br.loc.set { l0 with
    path, kind, noEngine, noEngineShown := false, switchWanted := !noEngine, switchMsg := msg,
    pending := none, version := 0, lastDiags := #[], goalsKey := none, openCheckDone := false,
    kernelRetries := 0,
    kernelDiags := #[], wasBusy := true, label := "", checkWanted := false, routeWanted := false,
    -- F-A (QA6-A06): the kernel and check badges belong to the previous document: re-sent
    -- (`initialKernelLabel`, `check: -`) by the next `poll`, then the new tab's check runs
    restartAt := none, kernelLabelSent := false,
    projectShown := false, toolchainTag := "", projectWarning := false,
    lastDecl? := none, lastRoute? := none, lastVerdict? := none, lastProgress := none }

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
def startCheck (br : Bridge) (eng : Engine.Engine) (epoch : Nat := 0) : IO Unit := do
  br.sh.checkBusy.set true
  -- not `eng.status`: its `note?` is one-shot and belongs to `poll`
  let kind := (← br.loc.get).kind
  let kindName := kind.name
  let path := (← br.loc.get).path
  let _ ← IO.asTask (prio := .dedicated) do
    try
      -- E4b: through the engine (in the worker for the supervised engine)
      let label ← match ← eng.verify br.cfg.checker br.cfg.checkTimeoutMs with
        | some v =>
          br.sh.verdictAnswer.set (some (epoch, v))  -- E1b
          pure (some v.label)
        -- F-2: no answer from a supervised worker means it was replaced: `poll` re-runs it
        | none => if kind == .supervised then pure none else pure (some s!"check: n/a ({kindName})")
      match label with
      | some l => br.sh.checkAnswer.set (some (path, l))
      | none => br.sh.checkLost.set true
    catch _ =>
      br.sh.checkAnswer.set (some (path, "check: error"))
    finally
      br.sh.checkBusy.set false

/-- Replay the current version through lean4lean in a background task. -/
def startRoute (br : Bridge) (eng : Engine.Engine) (epoch : Nat) : IO Unit := do
  br.sh.routeBusy.set true
  let sup := (← br.loc.get).kind == .supervised
  let _ ← IO.asTask (prio := .dedicated) do
    try
      -- E4b: through the engine (in the worker for the supervised engine)
      match ← eng.kernelCheck with
      | some o => br.sh.routeAnswer.set (some (epoch, o))
      | none => if sup then br.sh.routeLost.set true
    catch e =>
      br.sh.routeAnswer.set (some (epoch, { errors := #[{ line := 0, message := s!"lean4lean: {e}" }] }))
    finally
      br.sh.routeBusy.set false

def kernelDiag (e : Kernel.Route.KernelError) : Engine.Diagnostic where
  range := ⟨⟨e.line, 0⟩, ⟨e.line + 1, 0⟩⟩
  severity := .error
  message := e.message

-- E1b begin: kernel merge, UI mirrors, declaration-status requests
/-- The kernel facts of op epoch `epoch`: route outcomes and verdicts of other epochs are
ignored (they describe another version). -/
def kernelFacts (route? : Option (Nat × Kernel.Route.Outcome))
    (check? : Option (Nat × Kernel.Verify.Verdict)) (epoch : Nat) (running : Bool := false) :
    KernelFacts :=
  let route := route?.bind fun (e, o) => if e == epoch then some o else none
  let verdict := check?.bind fun (e, v) => if e == epoch then some v else none
  { running
    okLines := (route.map (·.okLines)).getD #[]
    errorLines := (route.map (·.errors.map (·.line))).getD #[]
    accepted := (verdict.map (·.outcome == .accepted)).getD false
    -- F (QA6-505): only a rejection is a kernel failure; a declined check (a `sorry`, an axiom
    -- the checker will not take) leaves the declaration's own status (`?`) in charge
    failing? := verdict.bind fun v =>
      if v.outcome == .rejected then v.failingDecl?.map toString else none }

def engineKernelState : UIKernelState → Engine.KernelState
  | .notRun => .notRun | .pending => .pending | .verified => .verified | .failed => .failed

/-- docs/plan3/engine.md §2.2: `failed` if a route error line falls in the range (or the
checker names one of its constants), `verified` if its command replayed or the verdict is
`accepted` and it has constants, `pending` while a run of this epoch is in flight, else
`notRun` (`kernelStateOf`). -/
def mergeKernel (ds : Engine.DeclStatuses) (route? : Option (Nat × Kernel.Route.Outcome))
    (check? : Option (Nat × Kernel.Verify.Verdict)) (epoch : Nat) (running : Bool := false) :
    Engine.DeclStatuses :=
  let f := kernelFacts route? check? epoch running
  let kernelOf (d : Engine.DeclStatus) : Engine.KernelState :=
    engineKernelState (kernelStateOf f d.range.start.line d.range.stop.line (d.constants.map toString))
  { ds with decls := ds.decls.map fun d => { d with kernel := kernelOf d } }

def uiDeclState : Engine.DeclState → UIDeclState
  | .pending => .pending | .error => .error | .sorry => .sorry | .warning => .warning
  | .accomplished => .accomplished | .ok => .ok

def uiKernelState : Engine.KernelState → UIKernelState
  | .notRun => .notRun | .pending => .pending | .verified => .verified | .failed => .failed

/-- F-2 (QA6-212): `sorry` from `sorryAx` alone (no `declaration uses 'sorry'` in the
declaration) while another declaration of the file has an error: the `sorryAx` is most likely
the errored one's (an error elaborates to `sorryAx`), so the dependant is shown `ok`, not `?`. -/
def demoteDependentSorry (ds : Engine.DeclStatuses) (diags : Array Engine.Diagnostic) :
    Engine.DeclStatuses :=
  if !ds.decls.any (·.status == .error) then ds else
  let within (r : Engine.Range) (p : Engine.Pos) : Bool := compare r.start p != .gt && compare p r.stop != .gt
  { ds with decls := ds.decls.map fun d =>
      if d.status == .sorry && !diags.any (fun g => g.tag? == some .hasSorry && within d.range g.range.start)
      then { d with status := .ok } else d }

/-- Engine statuses → the UI mirror, with the line texts they were computed for. -/
def uiDeclStatusesOf (ds : Engine.DeclStatuses) (lines : Array String) : UIDeclStatuses where
  decls := ds.decls.map fun d => {
    name := d.name, kind := Engine.Embedded.DeclKind.name d.kind,
    constants := d.constants.map toString, axioms := d.axioms.map toString,
    start := ⟨d.range.start.line, d.range.start.col⟩, stop := ⟨d.range.stop.line, d.range.stop.col⟩,
    sel := ⟨d.selection.start.line, d.selection.start.col⟩,
    status := uiDeclState d.status, kernel := uiKernelState d.kernel }
  text := lines
  version := ds.version
  coveredThroughLine := ds.coveredThroughLine
  complete := ds.complete

def uiAuditOf (a : Engine.AuditDecl) : UIAuditDecl where
  name := toString a.name
  kind := Engine.Embedded.DeclKind.name a.kind
  line := a.line
  typeText := a.typeText
  hasSorry := a.hasSorry
  axioms := a.axioms.map toString

/-- Ask for the declaration statuses in a background task (single-flight, like
`startSemTokens`). -/
def startDeclStatus (br : Bridge) (eng : Engine.Engine) (epoch : Nat) (lines : Array String) :
    IO Unit := do
  br.sh.declBusy.set true
  let _ ← IO.asTask (prio := .dedicated) do
    try
      br.sh.declAnswer.set (some (epoch, lines, ← eng.declStatus))
    catch _ =>
      br.sh.declAnswer.set (some (epoch, lines, none))
    finally
      br.sh.declBusy.set false
-- E1b end

/-- Ctrl-B (WP-05): start `lake build` in the workspace root. Only spawns the
process; output is collected by background tasks and read in `poll`. -/
def onBuild (br : Bridge) (s : State) : IO Unit := do
  if let some r ← br.sh.build.get then
    if ← r.running then return
  let path := s.doc.path
  match ← Project.engineWorkspace? path with  -- F-12 (QA8-112): the package's workspace
  | none =>
    br.sh.build.set none
    br.loc.modify fun l => { l with buildSent := none }
    -- a one-line explanation through the panel itself
    let r ← Project.Run.message (← Project.fileDir path)
      #[s!"{s.doc.displayName} is not in a Lake project (no lakefile.lean/lakefile.toml above it)"]
    br.sh.build.set (some r)
  | some ws =>
    let r ← Project.start ws
    if s.dirty then r.lines.modify (·.push "(unsaved changes in the editor are not built; Ctrl-S first)")
    br.sh.build.set (some r)
    br.loc.modify fun l => { l with buildSent := none }

/-- Round 4 B1: the Lake workspace a blueprint operation runs in: the open folder's, else the
active document's. -/
def blueprintWs (s : State) : IO (Option Project.Workspace) := do
  if !s.tree.root.toString.isEmpty then
    if let some ws ← Project.find? s.tree.root then return some ws
  Project.find? s.doc.path

/-- Round 5 B9: start a blueprint build in the build slot. The fingerprint of the inputs is
taken first (`BlueprintCache.compute`, a few ms: an mtime + size prefilter, nothing read when
nothing changed); when the site is up to date with it and `force` is off, no `vbp` runs: the
Build panel says so (a finished run, exit 0, `skipped`). Otherwise `lake exe vbp build --verbose`
(+ the generic `--reproducible` when the project's VersoBlueprint has it) runs; the fingerprint
and the site's page hashes are kept in `bpRun` for `pollBlueprint`. -/
def startBlueprintBuild (br : Bridge) (ws : Project.Workspace) (force : Bool) : IO Unit := do
  let t0 ← Ideil.Rt.IO.monoMs
  let info? ← try ws.blueprint? catch _ => pure none
  let flags ← try Project.BlueprintCache.generatorFlags ws catch _ => pure #[]
  let rec? ← try Project.BlueprintCache.load ws.root catch _ => pure none
  let fp? ← match info? with
    | some info => try some <$> Project.BlueprintCache.compute ws info flags ((rec?.map (·.files)).getD #[]) catch _ => pure none
    | none => pure none
  let stamp? ← match info? with
    | some info => Project.BlueprintCache.siteStamp info.outDir
    | none => pure none
  let seq ← br.sh.bpSeq.modifyGet fun n => (n + 1, n + 1)
  let fresh := match fp?.map (Project.BlueprintCache.verdict · stamp? rec?) with
    | some (.fresh _) => true
    | _ => false
  if fresh && !force then
    let r ← Project.Run.message ws.root #[s!"$ lake {" ".intercalate (Project.vbpArgs .blueprint ++ flags).toList}",
      s!"The blueprint is up to date: its sources, packages and flags are those of the last build (fingerprint {(fp?.map (·.total)).getD ""}); nothing to build.",
      "Blueprint: Rebuild (force) builds anyway."] .blueprint 0
    br.sh.build.set (some r)
    br.sh.bpRun.set (some { seq, run? := none, ws, info?, fp?, flags, pages := #[] })
    Project.BlueprintCache.trace s!"build {seq} skipped: fresh (no vbp) in {(← Ideil.Rt.IO.monoMs) - t0} ms"
  else
    let pages ← match info? with
      | some info => try Project.BlueprintCache.pageHashes info.outDir catch _ => pure #[]
      | none => pure #[]
    let resident ← try Project.BlueprintCache.residentAvailable ws catch _ => pure false
    let (r, mode) ← Project.startBlueprint ws flags resident (full := force)
    br.sh.build.set (some r)
    br.sh.bpRun.set (some { seq, run? := some r, ws, info?, fp?, flags, pages })
    Project.BlueprintCache.trace s!"build {seq} start{if force then " (force)" else ""}: lake {" ".intercalate (Project.vbpArgs .blueprint ++ flags).toList} ({(← Ideil.Rt.IO.monoMs) - t0} ms before the spawn, {pages.size} pages) mode {mode}"
  br.loc.modify fun l => { l with buildSent := none }

/-- Round 5 B9: the last blueprint build's report once it ended (computed once: the commit of its
fingerprint on exit 0, the pages whose bytes changed). -/
def bpFinished (br : Bridge) : IO (Option BlueprintFinished) := do
  let some b ← br.sh.bpRun.get | return none
  if let some f := b.finished? then return some f
  let exit? ← match b.run? with
    | none => pure (some 0)
    | some r => r.exitCode.get
  let some code := exit? | return none
  let mut f : BlueprintFinished := { seq := b.seq, exit := code, skipped := b.run?.isNone }
  if b.run?.isSome && code == 0 then
    if let (some info, some fp) := (b.info?, b.fp?) then
      let committed ← try Project.BlueprintCache.commit b.ws info fp b.flags catch _ => pure false
      let after ← try Project.BlueprintCache.pageHashes info.outDir catch _ => pure #[]
      f := { f with committed, pages := Project.BlueprintCache.changedPages b.pages after }
  Project.BlueprintCache.trace s!"build {b.seq} ended: exit {code}, {f.pages.size} pages changed{if f.committed then ", recorded" else ""}"
  br.sh.bpRun.set (some { b with finished? := some f })
  return some f

/-- Round 4 B1: `Cmd.blueprint op`. A build takes the lake build slot (single-flight with `lake
build`; a serve run sitting in the slot is replaced, it keeps running in `serve`); a serve run
has its own slot and also shows in the Build panel while nothing else builds; stop cancels the
server, cancel the build slot's run (descendants included, `Project.Run.cancel`). -/
def onBlueprint (br : Bridge) (s : State) (op : BlueprintOp) : IO Unit := do
  let noProject (kind : Project.BuildKind) : IO Unit := do
    let r ← Project.Run.message (← Project.fileDir s.doc.path)
      #["no Lake project: open a folder with a lakefile (and a BlueprintMain.lean / blueprint/)"] kind
    br.sh.build.set (some r)
    br.loc.modify fun l => { l with buildSent := none }
  match op with
  | .build | .buildForce =>
    if let some r ← br.sh.build.get then
      if (← r.running) && r.kind != .blueprintServe then return
    match ← blueprintWs s with
    | none => noProject .blueprint
    | some ws => startBlueprintBuild br ws (force := op == .buildForce)
  | .serve =>
    if let some r ← br.sh.serve.get then
      if ← r.running then return
    match ← blueprintWs s with
    | none => noProject .blueprintServe
    | some ws =>
      let r ← Project.startWith ws .blueprintServe (Project.vbpArgs .blueprintServe)
      br.sh.serve.set (some r)
      let free ← match ← br.sh.build.get with
        | some b => do pure !(← b.running)
        | none => pure true
      if free then
        br.sh.build.set (some r)
        br.loc.modify fun l => { l with buildSent := none }
  | .stop => if let some r ← br.sh.serve.get then r.cancel
  | .cancelBuild => if let some r ← br.sh.build.get then r.cancel
  | .prepare path =>
    if let some ws ← blueprintWs s then
      let sent ← Project.prepareResident ws.root path
      if sent then Project.BlueprintCache.trace s!"prepare {path}: sent to the resident session"

/-- `realPath`, or the path itself when that fails. -/
private def realOr (p : System.FilePath) : IO System.FilePath :=
  try IO.FS.realPath p catch _ => pure p

private def sameFile (a b : System.FilePath) : IO Bool := do
  let ra ← realOr a
  let rb ← realOr b
  if ra == rb then return true
  -- macOS file systems are usually case-insensitive (tests/ vs Tests/)
  return System.Platform.isOSX && ra.toString.toLower == rb.toString.toLower

/-- Build output as panel data, entries resolved against every open tab (WP2-C): `file` is
the tab's exact `doc.path` when the file is open, else its absolute path; `inOpenFile`
says it is the active tab. -/
def buildData (s : State) (r : Project.Run) (snap : Project.Snapshot) : IO BuildData := do
  let me ← absolutize s.doc.path
  let mut entries := #[]
  for e in Project.parseOutputFor r.kind snap.lines do  -- F-2 (QA7-203): no progress lines
    let f : System.FilePath := e.file
    let f := if f.isAbsolute then f else r.root / f
    -- F-2 (QA7-203): `lake exe vbp` replays the lint warnings of the Lake packages it builds
    -- (`src/VersoBlueprint/Data.lean:443:0`, a path relative to that package, twice per run):
    -- not this project's problems. A blueprint run only reports files that exist under the root.
    if r.kind != .lake && !(← Ideil.Rt.IO.fileExists f) then continue
    let mut file := f.toString
    for d in s.allDocs do  -- round 4 C4: both editor groups
      if ← sameFile f (← absolutize d.doc.path) then
        file := d.doc.path.toString
        break
    entries := entries.push {
      label := s!"{e.file}:{e.line}:{e.col}", line := e.line, col := e.col,
      isError := e.isError, inOpenFile := ← sameFile f me, outLine := e.outLine, file : BuildEntry }
  let secs (ms : Nat) : String := s!"{ms / 1000}.{(ms % 1000) / 100} s"
  let nErr := (entries.filter (·.isError)).size
  -- round 4 B1: `vbp build: …` / `vbp serve: …`; a serving run says `serving :<port>`
  let (kind, pfx) : BuildKind × String := match r.kind with
    | .lake => (.lake, "") | .blueprint => (.blueprint, "vbp build: ") | .blueprintServe => (.blueprintServe, "vbp serve: ")
  let summary := match snap.exitCode? with
    | none => match r.kind, snap.url? with
      | .blueprintServe, some u => s!"{pfx}serving :{(Project.previewPort? u).getD 0}"
      | _, _ => s!"{pfx}running {secs snap.elapsedMs}"
    | some c =>
      let errs := if nErr == 1 then "1 error" else s!"{nErr} errors"
      s!"{pfx}exit {c} in {secs snap.elapsedMs}, {errs}"
  return { lines := snap.lines, entries, running := snap.exitCode?.isNone, summary, kind }

/-- Round 4 B1: the build slot's output as panel data when it changed since the last poll
(`buildSent`); `firstDone` on the poll that sees the run end. A serving run with its URL known
no longer changes with the clock (no repaint every tick). -/
def pollBuild (br : Bridge) (s : State) (loc : Local) : IO (Local × Option BuildData × Bool) := do
  let some r ← br.sh.build.get | return (loc, none, false)
  let snap ← r.snapshot
  let done := snap.exitCode?.isSome
  let clock := if r.kind == .blueprintServe && snap.url?.isSome then 0 else snap.elapsedMs / 100
  let key := (snap.lines.size, done, clock)
  if loc.buildSent == some key then return (loc, none, false)
  let firstDone := done && !((loc.buildSent.map (·.2.1)).getD false)
  let d ← buildData s r snap
  return ({ loc with buildSent := some key }, some d, firstDone)

/-- Round 4 B1: the blueprint mirror (`EngineUpdate.blueprint`): detection once per workspace
root (`Workspace.blueprint?`), the serve run's URL and life, the build slot's blueprint run,
the site's existence; sent when anything changed. -/
def pollBlueprint (br : Bridge) (s : State) (loc : Local) : IO (Local × Option BlueprintUpdate) := do
  let mut loc := loc
  let rootKey := if s.tree.root.toString.isEmpty then none else some s.tree.root.toString
  if (← br.sh.blueprintRoot.get) != rootKey || (← br.sh.blueprintInfo.get).isNone then
    br.sh.blueprintRoot.set rootKey
    let info? ← match rootKey with
      | some r => do
        match ← (try Project.find? (System.FilePath.mk r) catch _ => pure none) with
        | some ws => try ws.blueprint? catch _ => pure none
        | none => pure none
      | none => pure none
    br.sh.blueprintInfo.set (some info?)
    loc := { loc with bpOutExists := ← match info? with
      | some i => Ideil.Rt.IO.fileExists (i.outDir / "index.html")
      | none => pure false }
  let info? := (← br.sh.blueprintInfo.get).getD none
  let (serving, url?) ← match ← br.sh.serve.get with
    | some r => do
      let snap ← r.snapshot
      pure (if snap.exitCode?.isNone then (true, snap.url?) else (false, none))
    | none => pure (false, none)
  let (building, exit?) ← match ← br.sh.build.get with
    | some r =>
      if r.kind == .lake then pure (false, none) else do
        let snap ← r.snapshot
        pure (match snap.exitCode? with
          | none => (r.kind == .blueprint || snap.url?.isNone, none)
          | some c => (false, some c))
    | none => pure (false, none)
  -- the site may have appeared: a build ended, or the server printed its URL
  if (loc.bpWasBuilding && !building) || (url?.isSome && (loc.bpSent.map (·.2.2.1)).getD none != url?) then
    if let some i := info? then loc := { loc with bpOutExists := ← Ideil.Rt.IO.fileExists (i.outDir / "index.html") }
  loc := { loc with bpWasBuilding := building }
  let outDir := (info?.map (·.outDir.toString)).getD ""
  let fin? ← if building then pure none else bpFinished br  -- round 5 B9
  let key := (info?.isSome, outDir, url?, serving, building, exit?, loc.bpOutExists)
  let finSeq := (fin?.map (·.seq)).getD 0
  if loc.bpSent == some key && loc.bpFinSent == finSeq then return (loc, none)
  loc := { loc with bpSent := some key, bpFinSent := finSeq }
  return (loc, some { detected? := some info?.isSome, outDir? := some outDir, url? := some url?, serving? := some serving,
                      building? := some building, exit? := some exit?, outExists? := some loc.bpOutExists,
                      finished? := fin? })

def onRestart (br : Bridge) (_s : State) : IO Unit := do
  let now ← IO.monoMsNow
  br.loc.modify fun l => { l with armed := true, restartAt := some now }

def onQuit (br : Bridge) : IO Unit := do
  -- F (QA6-509): every process the app started (the worker and the `lake` / `git` it runs),
  -- found now, while they are still our descendants, and killed after the shutdown
  let kids ← try Ideil.Rt.IO.descendants (← IO.Process.getPID).toNat catch _ => pure #[]
  -- round 4 B1: the blueprint server and a running build end first (SIGTERM; SIGKILL below)
  if let some r ← br.sh.serve.get then try r.cancel catch _ => pure ()
  if let some r ← br.sh.build.get then try r.cancel catch _ => pure ()
  -- let an in-flight op (usually a quick `update`) finish, but not forever
  let deadline := (← IO.monoMsNow) + 3000
  while (← br.sh.opBusy.get) && (← IO.monoMsNow) < deadline do
    IO.sleep 10
  if let some e ← br.sh.engine.get then
    e.shutdown
  Ideil.Rt.IO.killAll kids

/-- Goals at `p` for the infoview: `goalsStructuredAt` at `width`, falling back to the plain
`goalsAt` text when it answers `none` (external engine, or nothing at the position). -/
private def startGoals (br : Bridge) (eng : Engine.Engine) (id : Nat) (p : Pos) (width : Nat) :
    IO Unit := do
  br.sh.goalsBusy.set true
  let _ ← IO.asTask (prio := .dedicated) do
    try
      let ep : Engine.Pos := ⟨p.line, p.col⟩
      let g ← match ← eng.goalsStructuredAt ep width (spans := true) with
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

-- E3 begin
/-- An engine code action for the UI (no `Lean.*` there). -/
def uiCodeActionOf (c : Engine.CodeAction) : UICodeAction :=
  { title := c.title, kind? := c.kind?, isPreferred := c.isPreferred, unavailable? := c.unavailable?
    edits := c.edits.map fun e =>
      { start := ⟨e.range.start.line, e.range.start.col⟩, stop := ⟨e.range.stop.line, e.range.stop.col⟩,
        newText := e.newText }
    runAt? := c.runAt?.map fun p => ⟨p.line, p.col⟩ }  -- F-V
-- E3 end

-- P7 begin: navigation requests (`State.navReq?`, `Ideil/UI/RunNav.lean`)

def _root_.Ideil.UI.NavKind.tag : NavKind → Nat
  | .hover => 0 | .definition => 1 | .completion => 2 | .references => 3 | .symbols => 4
  | .rename _ => 5
  | .audit => 8  -- E1b (6, 7: E2b goal hover, E3 code actions)
  | .goalHover .. => 6  -- E2b
  | .codeActions _ => 7  -- E3
  | .docs => 9  -- B4
  | .scratch _ => 10  -- B6

def uiPos (p : Engine.Pos) : Pos := ⟨p.line, p.col⟩
def uiRange (r : Engine.Range) : Pos × Pos := (uiPos r.start, uiPos r.stop)

def completionKindName : Engine.CompletionKind → String
  | .keyword => "keyword" | .function => "function" | .variable => "variable" | .field => "field"
  | .namespace => "namespace" | .type => "type" | .tactic => "tactic" | .other => "other"
  | .theorem => "theorem" | .constant => "constant"  -- round 5 V5

def symbolKindName : Engine.SymbolKind → String
  | .namespace => "namespace" | .section => "section" | .declaration => "declaration"

def uiCompletion (c : Engine.CompletionItem) : UICompletionItem where
  label := c.label
  kind := completionKindName c.kind
  detail? := c.detail?
  insertText? := c.insertText?
  replace? := c.replace?.map uiRange

/-- `p` is `root` or below it (both spellings: as given and after `realPath`). -/
def isUnder (root p : System.FilePath) : IO Bool := do
  let under (r q : System.FilePath) := q == r || q.toString.startsWith (r.toString ++ "/")
  return under root p || under (← realOr root) (← realOr p)

/-- F1a (QA5-02): a definition target is opened read-only (no engine, no recovery copy, no
edits) when it is outside the workspace root `root` or below a `.lake` directory inside it
(Lake dependencies such as Mathlib in `.lake/packages`, build outputs): library sources are
not the user's code. A plain path test; `uiLocation` also tries the `realPath` spellings. -/
def readOnlyTarget (root p : System.FilePath) : Bool :=
  FileTree.readOnlyUnder root p  -- WP4-W1: one implementation

/-- A definition target for the UI: the document's own path for this file (so the reducer
compares tab paths directly), read-only when outside the workspace root (`Project.find?`, else
the document's directory) or inside one of its `.lake` directories (`readOnlyTarget`). -/
def uiLocation (docPath : System.FilePath) (l : Engine.Location) : IO UILocation := do
  let module? := l.module?.map toString
  let selection := uiRange l.selection
  if l.path.toString.isEmpty then return { path := "", selection, module? }
  let me ← absolutize docPath
  if l.path == me || l.path == docPath || (← realOr l.path) == (← realOr me) then
    return { path := docPath, selection, module? }
  let root ← match ← Project.find? docPath with
    | some ws => pure ws.root
    | none => pure (me.parent.getD ".")
  -- writable when either spelling (as given, after `realPath`) is in the root and not in `.lake`
  let ro := readOnlyTarget root l.path && readOnlyTarget (← realOr root) (← realOr l.path)
  return { path := l.path, selection, module?, readOnly := ro }

/-- The answer when the engine cannot run the request (external engine). WP5-O1: the external
engine answers the outline (`textDocument/documentSymbol`), so `.symbols` no longer comes here;
its branch stays for a caller that refuses it. -/
def unavailableAnswer (r : NavRequest) : EngineUpdate :=
  { message := if r.auto then none else some "Not available with the external engine",
    symbols := if r.kind == .symbols then some (r.id, #[]) else none
    audit := if r.kind == .audit then some (r.id, #[]) else none
    goalHover := if r.kind.tag == 6 then some (r.id, none) else none  -- E2b
    codeActions := if r.kind.tag == 7 then some (r.id, #[]) else none  -- E3
    scratch := if r.kind.tag == 10 then some (r.id, #[convertDiag (Engine.scratchError "Scratchpad needs the embedded or supervised engine")]) else none }  -- B6

/-- Run request `r` on the engine in a background task (single-flight per kind); the answer
goes to `navAnswers` with the op epoch it was asked at. -/
private def startNav (br : Bridge) (eng : Engine.Engine) (r : NavRequest) (epoch : Nat)
    (goalWidth : Nat := 120) : IO Unit := do
  let tag := r.kind.tag
  br.sh.navBusy.modify (·.push tag)
  let docPath := r.path
  let _ ← IO.asTask (prio := .dedicated) do
    let empty : EngineUpdate := match r.kind with
      | .hover => { hover := some (r.id, none) }
      | .definition => { definitions := some (r.id, #[]) }
      | .completion => { completions := some (r.id, #[]) }
      | .references => { references := some (r.id, #[]) }
      | .symbols => { symbols := some (r.id, #[]) }
      | .rename _ => { renameEdits := some (r.id, some #[]) }
      | .audit => { audit := some (r.id, #[]), auditReady := some false }  -- F-3
      | .goalHover .. => { goalHover := some (r.id, none) }  -- E2b
      | .codeActions _ => { codeActions := some (r.id, #[]) }  -- E3
      | .docs => { docs := some (r.id, none, "") }  -- B4
      | .scratch _ => { scratch := some (r.id, #[]) }  -- B6
    try
      let ep : Engine.Pos := ⟨r.pos.line, r.pos.col⟩
      let u : EngineUpdate ← match r.kind with
        | .hover => do
          let h ← eng.hoverAt ep
          pure { hover := some (r.id, h.map fun h => { signature := h.signature, doc := h.doc }) }
        | .definition => do
          let ls ← eng.definitionAt ep
          pure { definitions := some (r.id, ← ls.mapM (uiLocation docPath)) }
        | .completion => do
          let c ← eng.completionsAt ep Completion.maxItems 20
          pure { completions := some (r.id, ((c.map (·.items)).getD #[]).map uiCompletion) }
        | .references => do
          pure { references := some (r.id, (← eng.referencesAt ep).map uiRange) }
        | .symbols => do
          -- WP5-O1: while the engine elaborates its outline is partial (embedded: the finished
          -- prefix) or not there (external: the server waits for the whole file); answer
          -- "none yet" (asked again in `RunChrome.retryMs`) and keep the syntactic outline
          let ss ← if (← eng.status).busy then pure #[] else eng.symbols
          pure { symbols := some (r.id, ss.map fun x =>
            { name := x.name, kind := symbolKindName x.kind, selection := uiRange x.selection,
              depth := x.depth, range := uiRange x.range }) }  -- WP3-U8: range
        | .rename n => do
          let es ← eng.renameAt ep n
          pure { renameEdits := some (r.id, es.map (·.map fun e =>
            { start := uiPos e.range.start, stop := uiPos e.range.stop, newText := e.newText })) }
        | .audit => do  -- E1b
          let ds? ← eng.auditDecls
          -- F-3 (QA6-301): `none` (not fully elaborated yet) is not "no declarations"
          pure { audit := some (r.id, (ds?.getD #[]).map uiAuditOf), auditReady := some ds?.isSome }
        | .goalHover g part line col _ => do  -- E2b: same width as the goals request
          let h? ← eng.hoverGoalTerm ep g (uiGoalPartOf part) line col goalWidth
          let h? ← h?.mapM fun h => do
            let defOf? ← h.defOf?.mapM (uiLocation docPath)
            pure ({ kind := h.kind, name? := h.name?, typeText := h.typeText, doc? := h.doc?,
                    defOf? } : UIGoalTermHover)
          pure { goalHover := some (r.id, h?) }
        | .codeActions line => do  -- E3: the whole line up to the request's position (its end)
          -- F-V (QA6-522): a point request (`Try exact? here` chosen) asks the empty range
          let cas ← eng.codeActionsAt (if r.point then ⟨ep, ep⟩ else ⟨⟨line, 0⟩, ep⟩)
          pure { codeActions := some (r.id, cas.map uiCodeActionOf) }
        | .docs => do  -- B4: the definition's file (its module page) and the hover's full name
          let ls ← eng.definitionAt ep
          let loc? ← ls[0]?.mapM (uiLocation docPath)
          let h? ← eng.hoverAt ep
          pure { docs := some (r.id, loc?, (h?.map fun h => DocsUrl.fullNameOfSignature h.signature).getD "") }
        | .scratch t => do  -- B6: the commands after the file's last command
          pure { scratch := some (r.id, (← eng.evalScratch t).map convertDiag) }
      br.sh.navAnswers.modify (·.push (epoch, { u with path := some docPath }))
    catch e =>
      let msg := s!"engine error: {e}"
      let empty := if r.kind.tag == 10 then { empty with scratch := some (r.id, #[convertDiag (Engine.scratchError msg)]) } else empty  -- B6
      let u : EngineUpdate := { empty with path := some docPath, message := some msg }
      br.sh.navAnswers.modify (·.push (epoch, u))
    finally
      br.sh.navBusy.modify (·.filter (· != tag))
-- P7 end

/-- `poll` for a tab without an engine: say so once. -/
def pollNoEngine (br : Bridge) (s : State) (loc : Local) : IO (Array EngineUpdate) := do
  -- F-1 (QA7-116): no tab needs the engine any more (a tab's language changed away from Lean):
  -- it is shut down (its worker exits); a Lean tab later creates a new one (`switchOp`)
  if !anyEngineTab s && !(← br.sh.opBusy.get) && (← br.sh.engine.get).isSome then
    runOp br fun eng? => do
      if let some e := eng? then e.shutdown
      br.sh.engine.set none
      br.sh.engineTag.set none
      br.sh.engineDoc.set none
  -- P7: a navigation request on a read-only tab gets an answer at once
  let mut loc := loc
  let mut nav : Array EngineUpdate := #[]
  if let some r := s.navReq? then
    if r.id != loc.navSeen then
      loc := { loc with navSeen := r.id }
      br.loc.set loc
      if !r.auto then
        let what := if !s.cur.lang.hasEngine then s!"({s.cur.lang.name})"  -- C1
          else if s.cur.isUntitled then "(untitled: save it first)" else "(read-only)"  -- F (QA7-406)
        nav := #[{ path := some loc.path, message := some s!"No engine for this file {what}",
                   symbols := if r.kind == .symbols then some (r.id, #[]) else none,
                   codeActions := if r.kind.tag == 7 then some (r.id, #[]) else none }]  -- E3
  if loc.noEngineShown then return nav
  br.loc.set { loc with noEngineShown := true }
  let why := if !s.cur.lang.hasEngine then s!"{s.cur.lang.name}"  -- round 4 C1
    else if s.cur.isUntitled then "untitled" -- final fix round (QA7-406): attached once saved
    else if s.readOnly then "read-only" else "unreadable"
  let label := if !s.cur.lang.hasEngine then "engine: -" else s!"engine: - ({why})"
  return #[{ path := some loc.path, engineLabel := some label,
             kernelLabel := some "kernel: -", checkLabel := some "check: -", diagnostics := some #[],
             goalsText := some #[s!"({why} file; no engine)"],
             goals := some ({ note? := some s!"({why} file; no engine)" }, s.buf.cur) }] ++ nav

/-- WP3-U4: the label's ` L42` (1-based) while elaboration is at 0-based line 41; nothing when
idle, when the line is unknown or after an error. -/
def progressTagOf (progress? : Option Nat) (errored : Bool) : String :=
  match progress?, errored with
  | some l, false => s!" L{l + 1}"
  | _, _ => ""

/-- E4b: ` (pid N) rss=NM` from the supervised engine's label `supervised (pid N) rss=NM`. -/
def supervisedDetail (label : String) : String :=
  match label.splitOn " (pid " with
  | _ :: rest :: _ => s!" (pid {rest}"
  | _ => ""

/-- F-4 (QA6-102): how long a supervised engine may take to start before the status says it
is not responding. -/
def stallMs : Nat := 10000

/-- F-4 (QA6-102): the supervised engine is not responding: its worker never said `hello`
(the status label ends in `Supervised.noAnswerTag`), or it is still being created after
`stallMs` (`creatingStalled`). -/
def supervisedStalled (kind : EngineKind) (label? : Option String) (creatingStalled : Bool) : Bool :=
  kind == .supervised && (creatingStalled || label?.any (·.endsWith Engine.Supervised.noAnswerTag))

def poll (br : Bridge) (s : State) : IO (Array EngineUpdate) := do
  let now ← IO.monoMsNow
  let cfg := br.cfg
  let mut loc ← br.loc.get
  if loc.noEngine then
    let base ← pollNoEngine br s loc
    -- round 4 B1: the Build panel and the blueprint mirror also for tabs without an engine
    let loc0 ← br.loc.get
    let (loc1, d?, firstDone) ← pollBuild br s loc0
    let (loc2, bp?) ← pollBlueprint br s loc1
    br.loc.set loc2
    if firstDone then if let some r ← br.sh.build.get then Project.invalidate r.root
    let msg? := if firstDone then d?.map fun d => s!"Build: {d.summary}" else none
    return base ++ (if d?.isSome || bp?.isSome then #[{ build := d?, blueprint := bp?, message := msg? }] else #[])
  let mut out : EngineUpdate := {}
  -- F1a (QA5-17): too many imports in this process; move this tab to the external engine
  if loc.kind == .embedded && !loc.switchWanted then
    let maxI ← maxImports
    let n ← Ideil.Engine.Embedded.importCount.get
    if maxI > 0 && n > maxI then
      loc := { loc with kind := .external, switchWanted := true, switchMsg := importGuardMessage n,
                        label := "" }
      br.loc.set loc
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
  -- E4b: the supervised engine could not be started; this tab runs embedded
  if let some (some m) ← br.sh.supervisedFailed.get then
    br.sh.supervisedFailed.set (some none)
    if loc.kind == .supervised then loc := { loc with kind := .embedded, label := "" }
    out := { out with message := some m }
  -- 3. status, errors, label
  let opBusy ← br.sh.opBusy.get
  let st? ← eng?.mapM (·.status)
  -- E4b: one-shot engine note (`worker restarted at N MB`)
  if let some n := st?.bind (·.note?) then
    if out.message.isNone then out := { out with message := some n }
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
    if loc.kind != .external && cfg.kernel == .lean4lean then
      out := { out with kernelLabel := some "kernel: lean4lean ⟳" }
  if !loc.kernelLabelSent then
    loc := { loc with kernelLabelSent := true }
    out := { out with kernelLabel := some (initialKernelLabel cfg loc.kind) }
    if cfg.checker == .off then out := { out with checkLabel := some "check: off" }
    else if loc.kind == .external then out := { out with checkLabel := some "check: n/a (external)" }
    else out := { out with checkLabel := some "check: -" }
  if err != loc.shownError then
    -- recovered: drop the stale "engine error" message (QA1-10)
    if err.isNone && s.message.startsWith "engine error" then
      out := { out with message := some "" }
    loc := { loc with shownError := err }
    if let some e := err then
      -- E4b: a dead worker or `lean --server` restarts once by itself; an embedded error does not
      let auto := loc.kind != .embedded && loc.armed && loc.restartAt.isNone
      if auto then
        loc := { loc with armed := false, restartAt := some (now + cfg.autoRestartDelayMs) }
      let hint := if auto then " (restarting in 1 s)" else " (Ctrl-R restarts)"
      -- F-2 (QA6-215): the goals will not be updated by this engine: no `(updating…)`
      out := { out with message := some s!"engine error: {firstLine e}{hint}", infoStale := some false }
  let mark := if err.isSome then "✗" else if busy then "⟳" else "✓"
  -- E1b: `embedded ⟳ L42` while busy with a known progress line (1-based)
  let progress? := if busy && !switching then st?.bind (·.progressLine) else none
  let progressTag := progressTagOf progress? err.isSome
  -- E4b: the worker's pid and RSS after the label (`View.statusText` drops them when the bar
  -- is narrow)
  let detail := if loc.kind == .supervised then (st?.map fun st => supervisedDetail st.label).getD "" else ""
  -- F-4 (QA6-102): a supervised engine that is still being created after `stallMs` (its
  -- `lake` children or the worker blocked, e.g. by a macOS permission prompt), or a worker
  -- that never said `hello`: `supervised ○ (worker not responding: …)` and one message
  let creatingStalled := loc.kind == .supervised && opBusy && eng?.isNone &&
    now ≥ (← br.sh.opSinceMs.get) + stallMs
  let stalled := err.isNone && supervisedStalled loc.kind (st?.map (·.label)) creatingStalled
  let (mark, detail) := if stalled then ("○", s!" ({Engine.Supervised.stalledNote})")
    else (mark, (detail.splitOn Engine.Supervised.noAnswerTag).head!)
  if creatingStalled && !loc.stallShown && out.message.isNone then
    out := { out with message := some s!"Engine: {Engine.Supervised.stalledNote}" }
  loc := { loc with stallShown := creatingStalled }
  let label := s!"{loc.kind.name} {mark}{progressTag}{loc.toolchainTag}{detail}"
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
    -- A3 (QA8-318): on a big file the progressive refreshes (each a full token / status list over
    -- the worker's JSON, then a highlight rebuild) come less often: every `progressiveAfterMs` per
    -- 5000 lines (10 s on a 50 000-line file); the idle transition still refreshes at once
    let every := cfg.progressiveAfterMs * max 1 (loc.sentLines.size / 5000)
    let semDue := finished || (busy && now - loc.lastSemMs ≥ every)
    if semDue && err.isNone && !opBusy && !(← br.sh.semBusy.get) then
      loc := { loc with lastSemMs := now }
      startSemTokens br eng (← br.sh.opEpoch.get) loc.sentLines
    -- 4a'. declaration status (E1b): the same schedule as the semantic tokens
    let declDue := finished || (busy && now - loc.lastDeclMs ≥ every)
    if declDue && err.isNone && !opBusy && loc.kind != .external && !(← br.sh.declBusy.get) then
      loc := { loc with lastDeclMs := now }
      startDeclStatus br eng (← br.sh.opEpoch.get) loc.sentLines
    -- 4b. kernel checks (WP-07): embedded and supervised (E4b: `kernelCheck`/`verify`)
    if finished && err.isNone && loc.kind != .external then
      if !loc.openCheckDone then
        let clean := !loc.lastDiags.any (·.severity == .error)
        loc := { loc with openCheckDone := true,
                          checkWanted := loc.checkWanted || (clean && cfg.checker != .off) }
      if cfg.kernel == .lean4lean then loc := { loc with routeWanted := true }
    -- F-2 (QA6-202): a check / replay lost to a worker respawn runs again (twice at most)
    if ← br.sh.checkLost.swap false then
      if loc.kernelRetries < 2 then
        loc := { loc with checkWanted := true, kernelRetries := loc.kernelRetries + 1 }
        out := { out with checkLabel := some "check: pending" }
      else out := { out with checkLabel := some s!"check: n/a ({loc.kind.name})" }
    if ← br.sh.routeLost.swap false then
      if loc.kernelRetries < 2 then
        loc := { loc with routeWanted := true, kernelRetries := loc.kernelRetries + 1 }
    let quiet := !busy && err.isNone && loc.pending.isNone
    if quiet && loc.checkWanted && !(← br.sh.checkBusy.get) then
      loc := { loc with checkWanted := false }
      out := { out with checkLabel := some "check: running" }
      let ep ← br.sh.opEpoch.get
      loc := { loc with checkRunEpoch? := some ep }
      startCheck br eng ep
    if quiet && loc.routeWanted && !(← br.sh.routeBusy.get) then
      let ep ← br.sh.opEpoch.get
      loc := { loc with routeWanted := false, routeRunEpoch? := some ep }
      startRoute br eng ep
  if let some (epoch, lines, toks?) ← br.sh.semAnswer.swap none then
    -- an answer from before the latest op (edit, restart, switch) is dropped
    if epoch == (← br.sh.opEpoch.get) && !switching then
      if let some toks := toks? then
        out := { out with semTokens := some (semLinesOf toks lines) }
  if let some (p, label) ← br.sh.checkAnswer.swap none then
    -- F-A (QA6-A06): a check of the previous tab's document finishing after a switch is dropped
    if p == loc.path then out := { out with checkLabel := some label }
  -- E1b: declaration statuses and kernel results, merged and re-sent when either changes
  let mut declChanged := false
  if let some v ← br.sh.verdictAnswer.swap none then
    loc := { loc with lastVerdict? := some v }
    declChanged := true
  if let some (epoch, o) ← br.sh.routeAnswer.swap none then
    loc := { loc with lastRoute? := some (epoch, o) }
    declChanged := true
    if epoch == (← br.sh.opEpoch.get) && !busy then
      loc := { loc with kernelDiags := o.errors.map kernelDiag }
      out := { out with kernelLabel := some o.label,
                        diagnostics := some ((loc.lastDiags ++ loc.kernelDiags).map convertDiag) }
  -- E1b begin
  let curEpoch ← br.sh.opEpoch.get
  if let some (epoch, lines, ds?) ← br.sh.declAnswer.swap none then
    if epoch == curEpoch && !switching then
      if let some ds := ds? then
        loc := { loc with lastDecl? := some (epoch, lines, ds) }
        declChanged := true
  let kernelRunning := ((← br.sh.routeBusy.get) && loc.routeRunEpoch? == some curEpoch) ||
    ((← br.sh.checkBusy.get) && loc.checkRunEpoch? == some curEpoch)
  if kernelRunning != loc.kernelRunning then
    loc := { loc with kernelRunning }
    declChanged := true
  if declChanged && !switching then
    if let some (epoch, lines, ds) := loc.lastDecl? then
      if epoch == curEpoch then
        let merged := mergeKernel ds loc.lastRoute? loc.lastVerdict? epoch kernelRunning
        out := { out with declStatus := some (uiDeclStatusesOf (demoteDependentSorry merged loc.lastDiags) lines) }
  -- progress line, sent when it changes (`none` while idle)
  if !switching && loc.lastProgress != some progress? then
    loc := { loc with lastProgress := some progress? }
    out := { out with progressLine := some progress? }
  -- E1b end
  loc := { loc with wasBusy := busy }
  -- 4c. Lake project (WP-05): warning, toolchain tag, build output
  if !loc.projectShown then
    if let some info ← br.sh.project.get then
      loc := { loc with projectShown := true, projectWarning := info.warning?.isSome,
                        toolchainTag := (info.toolchainTag?.map (" [" ++ · ++ "]")).getD "" }
      if let some w := info.warning? then
        if out.message.isNone then out := { out with message := some s!"project: {w}" }
  if let some r ← br.sh.build.get then
    let (loc', d?, firstDone) ← pollBuild br s loc  -- round 4 B1: shared with the no-engine path
    loc := loc'
    if let some d := d? then
      out := { out with build := some d }
      if firstDone then
        if out.message.isNone then out := { out with message := some s!"Build: {d.summary}" }
        Project.invalidate r.root
        let importErr := loc.lastDiags.any fun d => d.severity == .error && d.range.start.line == 0
        if (loc.projectWarning || importErr) && eng?.isSome && loc.restartAt.isNone then
          loc := { loc with projectWarning := false, restartAt := some now }
  -- round 4 B1: the blueprint mirror
  let (loc', bp?) ← pollBlueprint br s loc
  loc := loc'
  if bp?.isSome then out := { out with blueprint := bp? }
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
  let wanted := (s.showGoals ||
    (autoShow && !s.cur.info.autoShown && Layout.infoFits s.prefs s.cols)) && s.goalsAllowed  -- WP3-U8: ‖
  if let some eng := eng? then
    if wanted && !busy && err.isNone && loc.goalsKey != some key
        && !(← br.sh.goalsBusy.get) then
      let id := loc.goalsReq + 1
      loc := { loc with goalsReq := id, goalsKey := some key }
      startGoals br eng id gpos gwidth
  let mut navOut0 : Array EngineUpdate := #[]  -- E2b: unavailable goal hovers
  -- 6. navigation requests (P7): start the latest one once the engine holds the current text
  -- (completion 150 ms after it first appeared); the external engine answers "not available"
  if let some r := s.navReq? then
    if r.id != loc.navSeen then
      if r.path != loc.path || switching then
        if r.path != loc.path then loc := { loc with navSeen := r.id }
      else if loc.kind == .external && r.kind != .symbols then  -- WP5-O1: symbols run below
        loc := { loc with navSeen := r.id }
        let u := unavailableAnswer r
        out := { out with message := u.message.orElse fun _ => out.message, symbols := u.symbols,
                          audit := u.audit }
        if u.goalHover.isSome then navOut0 := navOut0.push { goalHover := u.goalHover }  -- E2b
        if u.codeActions.isSome then navOut0 := navOut0.push { codeActions := u.codeActions }  -- E3
        if u.scratch.isSome then navOut0 := navOut0.push { scratch := u.scratch }  -- B6
      else
        let first := match loc.navFirstSeen with
          | some (i, t) => if i == r.id then t else now
          | none => now
        loc := { loc with navFirstSeen := some (r.id, first) }
        let waited := r.kind != .completion || now ≥ first + 150
        let ready := waited && !(← br.sh.opBusy.get) && loc.pending.isNone && err.isNone
        if ready && !(← br.sh.navBusy.get).contains r.kind.tag then
          if let some eng := eng? then
            loc := { loc with navSeen := r.id }
            startNav br eng r (← br.sh.opEpoch.get) (goalWidth := gwidth)
  let mut navOut : Array EngineUpdate := navOut0.map ({ · with path := some loc.path })
  for (epoch, u) in ← br.sh.navAnswers.swap #[] do
    -- rename edits are positions in the text they were computed for
    if u.renameEdits.isSome && (epoch != (← br.sh.opEpoch.get) || loc.pending.isSome) then
      navOut := navOut.push { path := u.path, message := some "Rename cancelled: the file changed" }
    else navOut := navOut.push u
  br.loc.set loc
  let empty := out.engineLabel.isNone && out.diagnostics.isNone && out.goalsText.isNone &&
    out.goals.isNone && out.infoStale.isNone &&
    out.message.isNone && out.kernelLabel.isNone && out.checkLabel.isNone && out.build.isNone &&
    out.semTokens.isNone && out.symbols.isNone &&
    out.declStatus.isNone && out.progressLine.isNone && out.audit.isNone &&  -- E1b
    out.blueprint.isNone  -- round 4 B1
  -- the document these answers are for: the reducer drops doc-level fields for another tab
  return (if empty then #[] else #[{ out with path := some loc.path }]) ++ navOut

def hooks (br : Bridge) : Hooks where
  onOpen := onOpen br
  poll := poll br
  onDocChanged := onDocChanged br
  onSaved := onSaved br
  onRestart := onRestart br
  onBuild := onBuild br
  onBlueprint := onBlueprint br  -- round 4 B1
  onDocSwitched := onDocSwitched br
  onQuit := onQuit br

/-- F-12 (QA8-106): `IDEIL_ENGINE=off` / `--engine off`: no engine, but the workspace features
that never needed one still run: the blueprint's detection, build, serve and freshness, and
`lake build` (the Build panel). `poll` only mirrors the build slot and the blueprint. -/
def pollOff (br : Bridge) (s : State) : IO (Array EngineUpdate) := do
  let loc0 ← br.loc.get
  let (loc1, d?, firstDone) ← pollBuild br s loc0
  let (loc2, bp?) ← pollBlueprint br s loc1
  br.loc.set loc2
  if firstDone then if let some r ← br.sh.build.get then Project.invalidate r.root
  let msg? := if firstDone then d?.map fun d => s!"Build: {d.summary}" else none
  return if d?.isSome || bp?.isSome then #[{ build := d?, blueprint := bp?, message := msg? }] else #[]

def offHooks (br : Bridge) : Hooks where
  poll := pollOff br
  onBuild := onBuild br
  onBlueprint := onBlueprint br
  onQuit := onQuit br

end EngineBridge

end Ideil.UI
