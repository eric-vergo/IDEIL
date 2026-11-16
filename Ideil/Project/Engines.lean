/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Types
import Ideil.Engine.Worker
import Ideil.Engine.Client
import Ideil.Engine.Supervised
import Ideil.Engine.Embedded
import Ideil.Engine.External
import Ideil.Project.Setup
import Ideil.Engine.SrcPath
import Ideil.Engine.Beam
import Ideil.Engine.External.Nav
import Ideil.Engine.SharedRuntime

/-!
# Project-aware engine creation

Shared by the UI (`Ideil.UI.EngineBridge.createEngine`) and the `ideil-engine`
CLI so both resolve a Lake package's imports the same way:

* **external**: Lean's own language server over LSP (`Ideil.Engine.External`), with `cwd :=` the
  workspace root. Which server is the workspace's *route* (`route`, from its `lean-toolchain`):

  * IDEiL's 4.35.0 (`own`): IDEiL's own `lean --server` by full path (`ownLean`; IDEiL's engines
    are the default here);
  * 4.36 or newer, with Beam's plugin (`beam`): that toolchain's `lean --server` with lean-beam's
    plugin;
  * any other installed toolchain (`plain`): that toolchain's `lean --server`;
  * named by the project's `lean-toolchain` but not installed, or a `lean-toolchain` that is empty,
    malformed or not read (`missing`): IDEiL's own `lean`, run where no lakefile is (`/`), with a
    warning (`Limits.notInstalled`, `Limits.outsideProject`): the file is checked, its imports from
    the project report themselves, and Lake does not run;
  * no `lean-toolchain`, and elan names no toolchain for the folder or one that is not installed
    (`unresolved`): nothing is started (`Limits.noToolchain`, `Limits.elanNotInstalled`).

  **Lake never runs under another toolchain than the project's.** Lean's file worker runs
  `lake setup-file` with the `lake` beside it whenever a lakefile is in the server's working
  directory, so the server runs in the root only on its own toolchain (`own`, `beam`, `plain`),
  and only when no dependency is missing (else `lake setup-file` would download it). Every server
  gets its toolchain's environment (`toolchainEnv`): `LEAN_SYSROOT` that toolchain's root, and none
  of the variables through which an inherited environment would start another toolchain's worker
  or `lake` (`LEAN_WORKER_PATH`, `LAKE`, …). No program on the engine path is looked up on
  `PATH`.

  A workspace without `lean-toolchain` takes the toolchain elan picks for its folder
  (`Workspace.origin`, `Ideil.Project.ElanToolchain`), so it is routed like a project that names
  that toolchain.

  On the `beam` and `plain` routes the server gets Lake's search paths (`LEAN_PATH`,
  `LEAN_SRC_PATH`, from one `lake env printenv`: `lakeEnv`), as `lake serve` gives them to the
  server under VS Code; its file workers run `lake setup-file` themselves. On every route the
  engine answers the navigation requests Lean's server has (`Ideil.Engine.External.Nav`), and on
  `beam` lean-beam's own (`Ideil.Engine.Beam.extend`).
* **embedded**: `Ideil.Project.startSetup` (Lake subprocess, cached) gives the
  `.olean` roots, passed as `Embedded.create (searchPath := …)`; the sysroot
  stays on the path. Lake's `LEAN_SRC_PATH` (or the root and `.lake/packages/*`)
  becomes `srcRoots` for go-to-definition (`Ideil.Engine.SrcPath`). Lake's `options` and
  `plugins` for the file go to the engine too (`--options`, `--plugin` for the supervised
  worker), which elaborates with the options and loads the plugins when it can
  (`ProjectInfo.hostsPlugins`).

The editor's guards (`Ideil.UI.EngineBridge.guardEngine`) give a project on any toolchain other
than IDEiL's the external engine, so its route decides between Beam and the plain server; a
project on IDEiL's toolchain keeps IDEiL's own engines.

A later file of a project starts from the project record (`startSetup`), and its own
`setup-file` runs behind the engine (`ProjectInfo.check?`); the bridge acts on its verdict
(`ProjectInfo.lateVerdict?`). `ProjectInfo.recheck` starts the same check when a running engine is
pointed at another file of its project.

The workspace is `engineWorkspace?`'s (a path package of an enclosing workspace uses that
workspace), and a workspace whose dependencies are not downloaded runs no Lake (the warning says
so; Build fetches them).

A file outside any workspace gets the plain behaviour (external: the file's directory and
IDEiL's own toolchain's `lean` by full path, `Ideil.Rt.findSysroot`, never elan's default channel;
embedded: the sysroot only).

## Main definitions

* `Route`, `routeOf`, `route`, `noEngineWhy?`: which server a workspace's toolchain gets.
* `ownLean`, `serverCwd`, `serverEnv`: the program, working directory and environment of the server
  on each route.
* `createExternal`, `createEmbedded`, `createSupervised`: the three engine kinds, each with the
  `ProjectInfo` the UI shows.
* `ProjectInfo.recheck`, `ProjectInfo.lateVerdict?`: the file's own Lake answer behind an engine
  that started without it.
-/

namespace Ideil.Project

/-- Which server the external engine runs for a workspace (`route`; the list in the module
docstring). -/
inductive Route where
  /-- IDEiL's own toolchain (4.35.0, or none named): IDEiL's engines; the external engine runs
  IDEiL's `lean` by full path (`ownLean`). -/
  | own
  /-- A toolchain of 4.36 or newer that carries Beam's plugin: its `lean --server` with the plugin
  (`bin` is the toolchain's `bin/`, `plugin` the plugin's path). -/
  | beam (bin plugin : System.FilePath)
  /-- Any other installed toolchain: its plain `lean --server`. -/
  | plain (bin : System.FilePath)
  /-- A toolchain that is not installed (`toolchain`), or a `lean-toolchain` that names none or is
  not read: IDEiL's own `lean`, outside the project, with a warning. -/
  | missing (toolchain : String)
  /-- No `lean-toolchain`, and elan names no toolchain for the folder, or one that is not
  installed: nothing runs (`why` is the message). -/
  | unresolved (why : String)
  deriving BEq, Repr, Inhabited

/-- The route's name, as the engine CLI prints it: `own`, `beam`, `plain`, `missing`,
`unresolved`. -/
def Route.name : Route → String
  | .own => "own"
  | .beam .. => "beam"
  | .plain _ => "plain"
  | .missing _ => "missing"
  | .unresolved _ => "unresolved"

/-- The route of a workspace whose toolchain is `toolchain?`, from `origin`, when that toolchain's
`bin/` is `bin?` (`none`: not installed) and its Beam plugin `plugin?`. -/
def routeOf (toolchain? : Option String) (bin? plugin? : Option System.FilePath)
    (origin : ToolchainOrigin := .file) : Route :=
  match origin, toolchain? with
  | .unresolved why, _ => .unresolved (Engine.External.Limits.noToolchain why)
  | .notRead, _ => .unresolved "the project's toolchain was not looked up"
  | .unreadable _, _ => .missing ""
  | _, none => .own
  | _, some t =>
    if t == ideilToolchain then .own
    -- empty or malformed: no toolchain of the project to run Lake with
    else if (toolchainDir? t).isNone then .missing t
    else match bin?, plugin? with
      | none, _ => match origin with
        | .elan r => .unresolved (Engine.External.Limits.elanNotInstalled t r)
        | _ => .missing t
      | some bin, some p => if Engine.Beam.wants t then .beam bin p else .plain bin
      | some bin, none => .plain bin

/-- The route of workspace `ws` (`routeOf` over its toolchain, where it comes from, and its
installed toolchain and plugin). -/
def route (ws : Workspace) : IO Route := do
  let bin? ← toolchainBin? ws
  let plugin? ← match bin? with
    | some b => Engine.Beam.pluginPath b
    | none => pure none
  return routeOf ws.toolchain? bin? plugin? ws.origin

/-- Why no engine may start for workspace `ws` (`route` is `unresolved`): the message; `none` when
one may. -/
def noEngineWhy? (ws : Workspace) : IO (Option String) := do
  match ← route ws with
  | .unresolved why => return some why
  | _ => return none

/-- What the UI shows about the project (status bar / message line). -/
structure ProjectInfo where
  /-- The workspace of the file (`none` for a file outside any Lake project). -/
  ws? : Option Workspace := none
  /-- Toolchain tag for the status bar when it is not IDEiL's, e.g. `v4.36.0`. -/
  toolchainTag? : Option String := none
  /-- One-line problem for the message line (not built, setup failed, …). -/
  warning? : Option String := none
  /-- The search path and libraries the engine started with (embedded and supervised engines in a
  project). -/
  setup? : Option SetupResult := none
  /-- The file's own `setup-file`, running behind an engine that started without it
  (`checkFile`); `none` once the bridge has read its verdict. -/
  check? : Option (Task (Except IO.Error SetupResult)) := none
  /-- The file `check?` is for (absolute). -/
  checkFile? : Option System.FilePath := none
  /-- The external engine's route (`route`); `none` for the other engines and loose files. -/
  route? : Option Route := none
  /-- Whether the engine can load Lake's plugins (`Engine.Embedded.hostsPlugins`); when it
  cannot, a late answer's plugins do not count. -/
  hostsPlugins : Bool := true
  deriving Inhabited

/-- The directory of `file` (made absolute; the current directory when it has no parent). -/
def fileDir (file : System.FilePath) : IO System.FilePath := do
  let abs ← absolutize file
  return abs.parent.getD (← IO.currentDir)

/-- Lake's search paths for the server of `ws` (`LEAN_PATH`, `LEAN_SRC_PATH`), from one
`lake env printenv` of the workspace toolchain's `lake`; none when Lake fails or times out. -/
def lakeServerEnv {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e)
    (ws : Workspace) (timeoutMs : Nat := 30000) :
    IO (Array (String × Option String)) := do
  let join (ps : Array System.FilePath) : String :=
    System.SearchPath.separator.toString.intercalate (ps.map (·.toString)).toList
  match ← lakeEnv permit ws (← lakeFor ws) timeoutMs with
  | some (lp, sp) => return #[("LEAN_PATH", some (join lp)), ("LEAN_SRC_PATH", some (join sp))]
  | none => return #[]

/-- IDEiL's own `lean` by full path (`Ideil.Rt.sysroot`); throws `Ideil.Rt.sysrootMissing` when
that toolchain is not found (nothing is looked up on `PATH`). -/
def ownLean : IO System.FilePath := do
  return (← Ideil.Rt.sysroot) / "bin" / "lean"

/-- The working directory of the server on route `r` for workspace `ws` whose missing
dependencies are `miss` (`missingDeps`): the root only when Lake may run there (the project's own
toolchain, nothing to download), else `/`, where no lakefile is. -/
def serverCwd (ws : Workspace) (r : Route) (miss : Array String) : System.FilePath :=
  match r with
  | .own | .beam .. | .plain _ => if miss.isEmpty then ws.root else "/"
  | .missing _ | .unresolved _ => "/"

/-- The environment of a server run by `lean` (`<root>/bin/lean`): its toolchain's
(`toolchainEnvFor`), then `lake`'s search paths (`lakeServerEnv`) when there are any. -/
def serverEnv (lean : System.FilePath) (lake : Array (String × Option String)) :
    Array (String × Option String) :=
  toolchainEnvFor lean ++ lake

/-- The warning of route `.missing t` for `ws`: the toolchain is not installed
(`Limits.notInstalled`), or the `lean-toolchain` names none or is not read
(`Limits.outsideProject`, with `Workspace.toolchainProblem?`'s reason). -/
def missingWarning (ws : Workspace) (t : String) : IO String := do
  if (toolchainDir? t).isSome then
    return Engine.External.Limits.notInstalled (Workspace.shortToolchain t)
  let why := (← ws.toolchainProblem?).getD s!"the toolchain of {ws.root} cannot be used"
  return Engine.External.Limits.outsideProject why

/-- An engine that runs Lean's language server for `file` in its project, on the workspace's
`route` (the list in the module docstring), with the project's info. `goalTimeoutMs` is the time
bound of one goal request, in milliseconds. `gate` is asked before every start of the server
(`External.Config.gate`). -/
def createExternal (permit : Ideil.Rt.Permit .engine) (file : System.FilePath)
    (goalTimeoutMs : Nat := 5000) (gate : IO (Ideil.Rt.Permit .engine) := pure permit) :
    IO (Engine.Engine × ProjectInfo) := do
  match ← engineWorkspace? file with
  | none =>
    -- a loose file: IDEiL's own toolchain by full path, never elan's default channel (which
    -- can mean the network)
    let lean ← ownLean
    let st ← Engine.External.start
      { cwd := some (← fileDir file), goalTimeoutMs, leanCmd := lean.toString, gate,
        env := serverEnv lean #[] }
    return (Engine.External.Nav.extend st (Engine.External.engineOf st), {})
  | some ws =>
    let r ← route ws
    let tag := ws.foreignToolchain?.map Workspace.shortToolchain
    let miss ← missingDeps ws
    let cwd := serverCwd ws r miss
    let (lean, args, label, warning?) ← match r with
      | .own => pure (← ownLean, #[], "lean --server", none)
      | .beam bin plugin =>
        pure (bin / "lean", Engine.Beam.serverArgs plugin, Engine.Beam.label, none)
      | .plain bin => pure (bin / "lean", #[], "lean --server", none)
      | .missing t => pure (← ownLean, #[], "lean --server", some (← missingWarning ws t))
      | .unresolved why => throw (IO.userError why)
    -- a missing toolchain says so first: it decides more than the missing dependencies
    let warning? := match r, miss.isEmpty with
      | .missing _, _ | _, true => warning?
      | _, false => some (missingDepsMessage ws miss)
    -- Lake's search paths, as `lake serve` gives them to the server (the project's own toolchain)
    let lakeEnv ← match r with
      | .beam .. | .plain _ => if miss.isEmpty then lakeServerEnv permit ws else pure #[]
      | _ => pure #[]
    -- the messages about the server and its workers name the Lean that runs: IDEiL's own on
    -- route `missing` (the status bar's tag still names the project's toolchain)
    let serverTc := match r with
      | .missing _ => ""
      | _ => tag.getD ""
    let st ← Engine.External.start { leanCmd := lean.toString, serverArgs := args,
                                     cwd := some cwd, env := serverEnv lean lakeEnv,
                                     goalTimeoutMs, label, toolchain := serverTc, gate }
    let eng := Engine.External.Nav.extend st (Engine.External.engineOf st)
    let eng := match r with
      | .beam .. => Engine.Beam.extend st eng
      | _ => eng
    return (eng, { ws? := some ws, toolchainTag? := tag, warning?, route? := some r })

/-- `info` with `file`'s own check started behind its engine (`checkFile` on a dedicated task)
when `fast` (the engine started from the project record). -/
def withCheck {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e)
    (info : ProjectInfo) (ws : Workspace)
    (file : System.FilePath) (fast : Bool) : IO ProjectInfo := do
  if !fast then return info
  let file ← absolutize file
  let t ← IO.asTask (prio := .dedicated) (checkFile permit ws file)
  return { info with check? := some t, checkFile? := some file }

/-- `info` after its engine was pointed at `file`, another file of the same workspace: `file`'s
own answer judged against the engine's setup, at once when it is cached, else by `checkFile`
behind the engine. An engine without a setup (external, outside a project) is left alone, and so
is a workspace whose dependencies are missing (no Lake runs there). -/
def ProjectInfo.recheck {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e) (info : ProjectInfo)
    (file : System.FilePath) : IO ProjectInfo := do
  let (some ws, some _) := (info.ws?, info.setup?) | return info
  let file ← absolutize file
  if let some r ← cached? ws file then
    return { info with check? := some (Task.pure (.ok r)), checkFile? := some file }
  if !(← missingDeps ws).isEmpty then return { info with check? := none, checkFile? := none }
  withCheck permit info ws file true

/-- The verdict of `info`'s finished check for the engine's document `doc?` (`judge` against
`info.setup?`): `none` while it runs, when there is none, or when the engine has moved on to
another file (the answer is cached for that file's next start). A check that threw counts as a
warning. -/
def ProjectInfo.lateVerdict? (info : ProjectInfo) (doc? : Option System.FilePath) :
    IO (Option LateVerdict) := do
  let (some t, some f, some started) := (info.check?, info.checkFile?, info.setup?) | return none
  if !(← IO.hasFinished t) then return none
  if doc? != some f then return none
  match t.get with
  | .ok late =>
    return some (← judge started (if info.hostsPlugins then late else { late with plugins := #[] }))
  | .error e => return some (.warn s!"lake setup-file: {e}")

/-- An engine that runs Lean inside this process for `file`, with the project's `.olean` roots on
its search path, and the project's info. `goalTimeoutMs` as in `createExternal`; `skipKernelTC`
turns off the kernel typechecking of the declarations. -/
def createEmbedded (permit : Ideil.Rt.Permit .engine) (file : System.FilePath)
    (goalTimeoutMs : Nat := 5000) (skipKernelTC : Bool := false) :
    IO (Engine.Engine × ProjectInfo) := do
  match ← engineWorkspace? file with
  | none => return (← Engine.Embedded.create permit goalTimeoutMs skipKernelTC, {})
  | some ws =>
    let hostsPlugins ← Engine.Embedded.hostsPlugins
    let (r, fast) ← startSetup permit ws file (servePrecompiled := !hostsPlugins)
    let tag := ws.foreignToolchain?.map Workspace.shortToolchain
    -- oleans of another toolchain cannot be imported by this process
    let warning? := match ws.foreignToolchain? with
      | some t =>
        some s!"project toolchain {t} differs from {ideilToolchain}: use --engine external"
      | none => r.warning?
    -- go-to-definition sources: Lake's `LEAN_SRC_PATH`, else root + `.lake/packages/*`
    let srcRoots ← Engine.SrcPath.projectRoots ws.root r.srcPath
    let eng ← Engine.Embedded.create permit goalTimeoutMs skipKernelTC
      (searchPath := r.searchPath)
      (dynlibs := r.dynlibs) (srcRoots := srcRoots) (plugins := r.plugins)
      (options := ((Lean.Json.parse r.options >>= Lean.fromJson?).toOption).getD {})
    let info : ProjectInfo :=
      { ws? := some ws, toolchainTag? := tag, warning?, setup? := some r, hostsPlugins }
    return (eng, ← withCheck permit info ws file fast)

/-- The supervised engine for worker `cmd` (`SharedRuntime.workerCommand`) with the worker's own
command line `args`: the launcher's arguments first, and the built-in engine as the fallback of a
shared-runtime worker whose launch fails (`SharedRuntime.noteLaunchFailure` gives its message).
`gate` is asked before every start of a worker (`Supervised.State.gate`). -/
def startWorker (cmd : Engine.SharedRuntime.WorkerCmd) (args : Array String)
    (goalTimeoutMs : Nat) (gate : IO (Ideil.Rt.Permit .engine)) : IO Engine.Engine :=
  let fallback? := cmd.fallback?.map fun exe =>
    { code := Engine.SharedRuntime.launchFailedCode, exe := exe.toString, args
      onSwitch := fun tail => some <$> Engine.SharedRuntime.noteLaunchFailure tail }
  Engine.Supervised.create cmd.exe (cmd.pre ++ args) goalTimeoutMs (env := cmd.env)
    (fallback? := fallback?) (note? := cmd.note?) (gate := gate)

/-- The embedded engine in a worker process (`Engine.Supervised`): the shared-runtime worker,
which loads Lake's plugins, or the built-in `ideil-engine --serve`
(`Engine.SharedRuntime.workerCommand`). The project is resolved here as in `createEmbedded`; the
worker gets the result as arguments, so it never runs Lake itself. `interp`: the worker shows
`#eval` results through `Ideil.Rt.Interp` (the editor's setting; the CLI passes `false`).
`servePrecompiled?`: whether a later file of a project with precompiled libraries may start from
the project record (default: only for a worker that cannot load plugins; see `startSetup`).
`worker?`: the worker to run instead of `workerCommand`'s choice. `gate`: asked before every
start of a worker (`Supervised.State.gate`). Throws when the worker executable is missing
(`Supervised.findWorker`). -/
def createSupervised (permit : Ideil.Rt.Permit .engine) (file : System.FilePath)
    (goalTimeoutMs : Nat := 5000) (skipKernelTC : Bool := false) (interp : Bool := true)
    (servePrecompiled? : Option Bool := none)
    (worker? : Option Engine.SharedRuntime.WorkerCmd := none)
    (gate : IO (Ideil.Rt.Permit .engine) := pure permit) : IO (Engine.Engine × ProjectInfo) := do
  let cmd ← match worker? with
    | some w => pure w
    | none => Engine.SharedRuntime.workerCommand
  let base : Engine.Worker.Args := { skipKernelTC, interp, goalTimeoutMs }
  match ← engineWorkspace? file with
  | none =>
    return (← startWorker cmd base.toList goalTimeoutMs gate, {})
  | some ws =>
    let hostsPlugins := cmd.shared
    let (r, fast) ← startSetup permit ws file
      (servePrecompiled := servePrecompiled?.getD !hostsPlugins)
    let tag := ws.foreignToolchain?.map Workspace.shortToolchain
    let warning? := match ws.foreignToolchain? with
      | some t =>
        some s!"project toolchain {t} differs from {ideilToolchain}: use --engine external"
      | none => r.warning?
    let srcRoots ← Engine.SrcPath.projectRoots ws.root r.srcPath
    let args : Engine.Worker.Args :=
      { base with searchPath := r.searchPath, dynlibs := r.dynlibs, srcRoots,
                  plugins := r.plugins, options := r.options }
    let eng ← startWorker cmd args.toList goalTimeoutMs gate
    let info : ProjectInfo :=
      { ws? := some ws, toolchainTag? := tag, warning?, setup? := some r, hostsPlugins }
    return (eng, ← withCheck permit info ws file fast)

end Ideil.Project
