/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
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
import Ideil.Project.Links

/-!
# Project-aware engine creation

The UI (`Ideil.UI.EngineBridge.createEngine`) and the `ideil-engine` CLI share this module. Thus
both resolve the imports of a Lake package in the same way:

* **external**: the language server of Lean over LSP (`Ideil.Engine.External`), with `cwd :=` the
  workspace root. The *route* of the workspace (`route`, from its `lean-toolchain`) decides which
  server runs:

  * the 4.36.0 of IDEiL (`own`): the `lean --server` of IDEiL itself, by full path (`ownLean`).
    The engines of IDEiL are the default here.
  * a different toolchain of 4.36 or newer with the plugin of Beam (`beam`): the `lean --server`
    of that toolchain, with the plugin of lean-beam. This is a release candidate of 4.36.0, a
    later release, or a nightly.
  * any other installed toolchain (`plain`): the `lean --server` of that toolchain;
  * a toolchain named by the `lean-toolchain` of the project but not installed, or a
    `lean-toolchain` that is empty, malformed or not read (`missing`). Then IDEiL runs its own
    `lean` where there is no lakefile (`/`), with a warning (`Limits.notInstalled`,
    `Limits.outsideProject`). The file is checked, its imports from the project report
    themselves, and Lake does not run.
  * no `lean-toolchain`, and elan names no toolchain for the folder, or one that is not installed
    (`unresolved`): nothing is started (`Limits.noToolchain`, `Limits.elanNotInstalled`).

  **Lake never runs under a toolchain other than that of the project.** The file worker of Lean
  runs `lake setup-file` with the `lake` next to it when a lakefile is in the working directory of
  the server. Thus the server runs in the root only on its own toolchain (`own`, `beam`, `plain`).
  It also runs there only when no dependency is missing, because else `lake setup-file` downloads
  it. Each server gets the environment of its toolchain (`toolchainEnv`). `LEAN_SYSROOT` is the
  root of that toolchain. The environment has none of the variables through which an inherited
  environment can start the worker or `lake` of a different toolchain (`LEAN_WORKER_PATH`, `LAKE`,
  …). No program on the engine path is found through `PATH`.

  A workspace without `lean-toolchain` takes the toolchain that elan picks for its folder
  (`Workspace.origin`, `Ideil.Project.ElanToolchain`). Thus its route is the same as for a project
  that names that toolchain.

  On the `beam` and `plain` routes, the server gets the search paths of Lake (`LEAN_PATH`,
  `LEAN_SRC_PATH`), from one `lake env printenv` (`lakeEnv`). This is how `lake serve` gives them
  to the server under VS Code. Its file workers run `lake setup-file` themselves. On each route, the
  engine answers the navigation requests that the server of Lean has
  (`Ideil.Engine.External.Nav`). On `beam`, it also answers those of lean-beam
  (`Ideil.Engine.Beam.extend`).
* **embedded**: `Ideil.Project.startSetup` (a Lake subprocess, cached) gives the `.olean` roots,
  given as `Embedded.create (searchPath := …)`. The sysroot stays on the path. The
  `LEAN_SRC_PATH` of Lake (or the root and `.lake/packages/*`) becomes `srcRoots` for
  go-to-definition (`Ideil.Engine.SrcPath`). The `options` and `plugins` of Lake for the file also
  go to the engine (`--options`, `--plugin` for the supervised worker). The engine elaborates with
  the options, and loads the plugins when it can (`ProjectInfo.hostsPlugins`).

The guards of the editor (`Ideil.UI.EngineBridge.guardEngine`) give the external engine to a
project on any toolchain other than that of IDEiL. Thus its route decides between Beam and the
plain server. A project on the toolchain of IDEiL keeps the engines of IDEiL.

A later file of a project starts from the project record, and a file that was open before starts
from the answer kept for it (`startSetup`). For a later file, its own `setup-file` runs behind the
engine at once (`ProjectInfo.check?`), and the bridge acts on its verdict
(`ProjectInfo.lateVerdict?`). `ProjectInfo.recheck` starts the same check when an engine that runs
moves to a different file of its project, and after each import that an engine made.

The workspace is that of `engineWorkspace?` (a path package of an enclosing workspace uses that
workspace). A workspace whose dependencies are not downloaded runs no Lake. The warning says so,
and Build gets the dependencies.

A file outside any workspace gets the plain behavior:

* external: the directory of the file, and the `lean` of the toolchain of IDEiL by full path
  (`Ideil.Rt.findSysroot`), never the default channel of elan;
* embedded: the sysroot only.

## Main definitions

* `Route`, `routeOf`, `route`, `noEngineWhy?`: which server the toolchain of a workspace gets.
* `ownLean`, `serverCwd`, `serverEnv`: the program, working directory and environment of the server
  on each route.
* `createExternal`, `createEmbedded`, `createSupervised`: the three engine kinds, each with the
  `ProjectInfo` that the UI shows.
* `ProjectInfo.recheck`, `ProjectInfo.lateVerdict?`: the Lake answer for the file itself, behind an
  engine that started without it.
-/

namespace Ideil.Project

/-- Which server the external engine runs for a workspace (`route`). The module docstring has the
list. -/
inductive Route where
  /-- The toolchain of IDEiL (4.36.0, or none named) gets the engines of IDEiL. The external engine
  runs the `lean` of IDEiL by full path (`ownLean`). -/
  | own
  /-- A toolchain other than that of IDEiL, of 4.36 or newer, that carries the plugin of Beam. The
  server is its `lean --server` with the plugin. `bin` is the `bin/` of the toolchain, and
  `plugin` is the path of the plugin. -/
  | beam (bin plugin : System.FilePath)
  /-- Any other installed toolchain: its plain `lean --server`. -/
  | plain (bin : System.FilePath)
  /-- A toolchain that is not installed (`toolchain`), or a `lean-toolchain` that names none or is
  not read. The server is the `lean` of IDEiL, outside the project, with a warning. -/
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

/-- Why no engine can start for the workspace. An installed foreign server works without
the toolchain of IDEiL. Both the own route and the fallback need that toolchain. -/
def noEngineWhy? (ws : Workspace) : IO (Option String) := do
  let route ← route ws
  match route with
  | .unresolved why => return some why
  | .plain .. | .beam .. => return none
  | .own | .missing _ =>
    let .error why ← Ideil.Rt.findSysroot | return none
    let project ← match route with
      | .missing _ => ws.toolchainProblem?
      | _ => pure none
    return some ((project.map (· ++ ". ")).getD "" ++ Ideil.Rt.sysrootMissing why)

/-- What Lake's answer says about the modules that an import loaded. -/
inductive Account where
  /-- Lake names each module that is not of the toolchain or of the app, with the file that was
  loaded. `stamp` is the number of the files that the import read (`LoadedModules.stamp`). -/
  | all (stamp : UInt64)
  /-- One is not accounted for, with the reason, or nothing tells which modules were loaded. -/
  | missing (why : String)
  /-- The engine has another import now, which gets a question of its own. -/
  | void
  deriving Repr, Inhabited, BEq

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
  /-- The `setup-file` of the file itself, which runs behind an engine that started without it
  (`checkFile`). It is `none` after the bridge read its verdict. -/
  check? : Option (Task (Except IO.Error SetupResult)) := none
  /-- What the answer of `check?` says about the modules that the import loaded, when the marks rest
  on that answer. -/
  account? : Option (Task (Except IO.Error Account)) := none
  /-- Set to true when nobody waits for the answer of `check?` any more (`ProjectInfo.endCheck`). -/
  checkOver? : Option (IO.Ref Bool) := none
  /-- The file `check?` is for (absolute). -/
  checkFile? : Option System.FilePath := none
  /-- The route of the external engine (`route`). It is `none` for the other engines and loose
  files. -/
  route? : Option Route := none
  /-- True if the engine can load the plugins of Lake (`Engine.Embedded.hostsPlugins`). When it
  cannot, the plugins of a late answer do not count. -/
  hostsPlugins : Bool := true
  deriving Inhabited

/-- Ends the question of `check?`, because nobody can use its answer any more. The engine imports
again, or it goes. The Lake of the question ends with all that it started, and its verdict is none
(`lateVerdict?`). The marks go on waiting for the next question. -/
def ProjectInfo.endCheck (info : ProjectInfo) : BaseIO Unit := do
  if let some over := info.checkOver? then over.set true

/-- True if the question of `check?` was ended (`endCheck`). -/
def ProjectInfo.checkEnded (info : ProjectInfo) : BaseIO Bool := do
  let some over := info.checkOver? | return false
  over.get
/-- The directory of `file`, made absolute. It is the current directory when `file` has no parent.
-/
def fileDir (file : System.FilePath) : IO System.FilePath := do
  let abs ← absolutize file
  return abs.parent.getD (← IO.currentDir)

/-- The search paths of Lake for the server of `ws` (`LEAN_PATH`, `LEAN_SRC_PATH`), from one
`lake env printenv` of the `lake` of the workspace toolchain. The result is none when Lake fails
or times out. -/
def lakeServerEnv {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e)
    (ws : Workspace) (timeoutMs : Nat := 30000) :
    IO (Array (String × Option String)) := do
  let join (ps : Array System.FilePath) : String :=
    System.SearchPath.separator.toString.intercalate (ps.map (·.toString)).toList
  match ← lakeEnv permit ws (← lakeFor ws) timeoutMs with
  | some (lp, sp) => return #[("LEAN_PATH", some (join lp)), ("LEAN_SRC_PATH", some (join sp))]
  | none => return #[]

/-- The `lean` of IDEiL by full path (`Ideil.Rt.sysroot`). Throws `Ideil.Rt.sysrootMissing` when
that toolchain is not found. The server runs by absolute path. -/
def ownLean : IO System.FilePath := do
  return (← Ideil.Rt.sysroot) / "bin" / "lean"

/-- The working directory of the server on route `r` for workspace `ws`, whose missing dependencies
are `miss` (`missingDeps`). It is the root only when Lake can run there: the toolchain of the
project itself, with nothing to download. Else it is `/`, where there is no lakefile. -/
def serverCwd (ws : Workspace) (r : Route) (miss : Array String) : System.FilePath :=
  match r with
  | .own | .beam .. | .plain _ => if miss.isEmpty then ws.root else "/"
  | .missing _ | .unresolved _ => "/"

/-- The environment of a server run by `lean` (`<root>/bin/lean`): its toolchain's
(`toolchainEnvFor`), then `lake`'s search paths (`lakeServerEnv`) when there are any. -/
def serverEnv (lean : System.FilePath) (lake : Array (String × Option String)) :
    Array (String × Option String) :=
  toolchainEnvFor lean ++ lake

/-- The warning of route `.missing t` for `ws`. Either the toolchain is not installed
(`Limits.notInstalled`), or the `lean-toolchain` names none or is not read
(`Limits.outsideProject`, with the reason from `Workspace.toolchainProblem?`). -/
def missingWarning (ws : Workspace) (t : String) : IO String := do
  if (toolchainDir? t).isSome then
    return Engine.External.Limits.notInstalled (Workspace.shortToolchain t)
  let why := (← ws.toolchainProblem?).getD s!"the toolchain of {ws.root} cannot be used"
  return Engine.External.Limits.outsideProject why

/-- An engine that runs the language server of Lean for `file` in its project, with the information
of the project. It uses the `route` of the workspace (see the list in the module docstring).
`goalTimeoutMs` is the time bound of one goal request, in milliseconds. IDEiL asks `gate` before
each start of the server (`External.Config.gate`). -/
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
    return (← withLinkNote eng file,
      { ws? := some ws, toolchainTag? := tag, warning?, route? := some r })

-- The header that Lake is asked about, when it is not that of `file` on disk. `text?` is the text
-- of the open document, when the caller has one: what the engine imports must not rest on the
-- answer for another header. The lookup is that of the file on disk, whose answer is kept
-- (`kept?`), when the two are the same, and for a header that does not parse.
private def askedFor (file : System.FilePath) (text? : Option String := none) :
    IO (Option Lean.ModuleHeader) := do
  let header? (text : String) : IO (Option Lean.ModuleHeader) :=
    return (← (Lean.parseImports' text file.toString).toBaseIO).toOption
  let some h := (← text?.mapM header?).join | return none
  let saved? := (← (Ideil.Rt.IO.readFile file).toBaseIO).toOption
  let disk? := (← saved?.mapM header?).join
  return if disk?.any (Lean.toJson · == Lean.toJson h) then none else some h

/-- An import that the marks wait for Lake's answer about: the engine that made it, and its number
(`Engine.EngineStatus.imported?`). -/
structure Imported where
  /-- The engine. -/
  engine : Engine.Engine
  /-- The number of the import, as the engine stated it. -/
  number? : Option Nat

-- The modules of the last import of the engine of `made` (`Engine.loadedModules`). An answer with a
-- smaller number than that of `made` says that the list is not made yet: on a busy machine or a
-- slow disk that takes a long time over Mathlib. It does not say that there is another import. So
-- the engine is asked again then, and also when it did not answer in time, until the question is
-- `over` or for `limitMs`. A header that Lean cannot read makes no import: its number is 0, and so
-- is that of its list.
private def loadedBy (made : Imported) (limitMs : Nat) (over : BaseIO Bool) :
    IO (Option Engine.LoadedModules) := do
  let stop := (← IO.monoMsNow) + limitMs
  repeat
    let (loaded?, why) ← match ← made.engine.loadedModules.toBaseIO with
      | .ok none => return none
      | .ok (some l) => pure (some l, "the engine did not end the list of the modules it imported")
      | .error e => pure (none, toString e)
    if loaded?.any (·.importAt ≥ made.number?.getD 0) || (← over) then
      return some (loaded?.getD { importAt := 0 })
    if (← IO.monoMsNow) ≥ stop then throw (IO.userError why)
    IO.sleep 250
  return none

-- What Lake's `answer`, for the header of the import `made`, says about the modules that this
-- import loaded. `limitMs` and `over` are as in `loadedBy`.
private def accountOf (made : Imported) (answer : Task (Except IO.Error SetupResult))
    (limitMs : Nat) (over : BaseIO Bool) : IO Account := do
  let some loaded ← loadedBy made limitMs over
    | return .missing "the engine does not tell which modules it imported"
  if loaded.importAt != 0 && made.number?.isNone then
    return .missing "the engine does not tell which import its check is of"
  if made.number? != some loaded.importAt then return .void
  let r ← IO.ofExcept (← IO.wait answer)
  if let some why := r.warning? then return .missing why
  return (← r.unaccounted? loaded).elim (.all loaded.stamp) .missing

-- `info` with `file`'s own check, for the header of `asked`, started behind its engine (`checkFile`
-- on a dedicated task). With `waits`, the marks of the file wait for the answer: Lake runs in the
-- ordinary scheduling class then, because the utility class makes it many times slower on a busy
-- machine. The answer must account for the modules of the import `made?` then (`accountOf`).
-- `ProjectInfo.endCheck` ends the question.
private def withCheck {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e)
    (info : ProjectInfo) (ws : Workspace) (file : System.FilePath)
    (asked : Option Lean.ModuleHeader) (waits : Bool)
    (made? : Option Imported := none) : IO ProjectInfo := do
  let file ← absolutize file
  let over ← IO.mkRef false
  let permit := permit.withEnd do
    return if ← over.get then some LakeTurns.endedWhy else none
  let t ← IO.asTask (prio := .dedicated) do
    if waits then
      checkFile permit ws file behindTimeoutMs asked .inherit
    else checkFile permit ws file (header? := asked)
  let account? ← made?.mapM fun made =>
    IO.asTask (prio := .dedicated) (accountOf made t behindTimeoutMs over.get)
  return { info with check? := some t, checkFile? := some file, account?, checkOver? := some over }

/-- `info` after its engine moved to `file`, a different file of the same workspace, or started to
import again for the file that it has. Lake is asked about `file` behind the engine (`checkFile`),
and its answer is judged against the setup of the engine. A kept answer does not do: the source of
an import can have changed since then. IDEiL does not change an engine without a setup (external,
outside a project). In a workspace whose dependencies are missing no Lake runs, and the answer is
the warning that says so. `text?` is the text that the engine has, when it can be another one than
that on disk: its header is the one that Lake is asked about. With `waits`, the marks of the file
wait for this answer (`behindTimeoutMs`). `made?` is the import that they are for. The answer counts
only when it accounts for each module that this import loaded (`Account`). The question before it
for the same engine ends (`ProjectInfo.endCheck`). -/
def ProjectInfo.recheck {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e) (info : ProjectInfo)
    (file : System.FilePath) (text? : Option String := none) (waits : Bool := true)
    (made? : Option Imported := none) : IO ProjectInfo := do
  let (some ws, some _) := (info.ws?, info.setup?) | return info
  info.endCheck
  withCheck permit info ws file (← askedFor file text?) waits made?

-- `info` of an engine that starts with the setup `r`. `fast` tells if `r` is one from before
-- (`startSetup`). The project record is that of another file, so Lake is asked immediately if this
-- file needs another setup. A kept answer is that of this file and this header: nothing would come
-- of a question before the import, and the caller asks after it (`ProjectInfo.recheck`).
private def withEarlyCheck {e : Ideil.Rt.Permit.For} (permit : Ideil.Rt.Permit e)
    (info : ProjectInfo) (ws : Workspace) (file : System.FilePath)
    (asked : Option Lean.ModuleHeader) (r : SetupResult) (fast : Bool) : IO ProjectInfo := do
  if fast && r.source != "cached" then withCheck permit info ws file asked false else return info

/-- True if `doc` is the file `file` in the workspace of `info`: the same path, or another spelling
that leads to the same file (`Ideil.Rt.IO.physicalPath`) from the same workspace. -/
private def ProjectInfo.isFile (info : ProjectInfo) (file doc : System.FilePath) : IO Bool := do
  if doc == file then return true
  return (← Ideil.Rt.IO.physicalPath doc) == (← Ideil.Rt.IO.physicalPath file) &&
    (← engineWorkspace? doc) == info.ws?

/-- True if the check of `info` is over and was about another import than the engine has now
(`Account.void`): the import that the engine has needs a question of its own. -/
def ProjectInfo.checkIsVoid (info : ProjectInfo) : IO Bool := do
  let some a := info.account? | return false
  return (← IO.hasFinished a) && a.get matches .ok .void

/-- The number of the files that the import read, when Lake's answer accounts for each of them
(`Account.all`). -/
def ProjectInfo.importStamp? (info : ProjectInfo) : IO (Option UInt64) := do
  let some a := info.account? | return none
  if !(← IO.hasFinished a) then return none
  match a.get with
  | .ok (.all n) => return if n == 0 then none else some n
  | _ => return none

/-- The verdict of the finished check of `info` for the document `doc?` of the engine (`judge`
against `info.setup?`). The result is `none` in these cases:

* when the check runs;
* when there is no check, or it was ended (`ProjectInfo.endCheck`);
* when the engine moved on to a different file (the answer is kept for the next start of that
  file);
* when the engine has another import than the one of the check (`Account.void`).

A check that threw counts as a warning. An answer that leaves out a module of the import does too
(`Account.missing`), unless the engine starts again with that answer. -/
def ProjectInfo.lateVerdict? (info : ProjectInfo) (doc? : Option System.FilePath) :
    IO (Option LateVerdict) := do
  let (some t, some f, some started) := (info.check?, info.checkFile?, info.setup?) | return none
  if !(← IO.hasFinished t) || (← info.checkEnded) then return none
  if let some a := info.account? then
    if !(← IO.hasFinished a) then return none
    if ← info.checkIsVoid then return none
  let some doc := doc? | return none
  unless ← info.isFile f doc do return none
  match t.get with
  | .ok late =>
    let v ← judge started (if info.hostsPlugins then late else { late with plugins := #[] })
    let some a := info.account? | return some v
    match v, a.get with
    | .same, .ok (.missing why) => return some (.warn why)
    | .same, .error e => return some (.warn (toString e))
    | v, _ => return some v
  | .error e => return some (.warn s!"lake setup-file: {e}")

/-! ### The engines of IDEiL -/

/-- The setup for an engine that the caller waits for: `startSetup`, whose question to Lake also
ends when `ended` gives a reason. Then nobody wants the engine any more, and the function throws. -/
private def awaitedSetup (permit : Ideil.Rt.Permit .engine) (ended : IO (Option String))
    (ws : Workspace) (file : System.FilePath) (servePrecompiled : Bool)
    (asked : Option Lean.ModuleHeader) : IO (SetupResult × Bool) := do
  let answer ← startSetup (permit.withEnd ended) ws file (servePrecompiled := servePrecompiled)
    (header? := asked)
  if let some why ← ended then throw (IO.userError (lookupStoppedMessage why))
  return answer

/-- An engine that runs Lean inside this process for `file`, with the project's `.olean` roots on
its search path, and the project's info. `goalTimeoutMs` as in `createExternal`. `text?` is the text
that the engine will be opened with, when it can be another one than that on disk. Its header then
decides what Lake is asked about. When `ended` gives a reason during that question, the question
ends and the function throws. -/
def createEmbedded (permit : Ideil.Rt.Permit .engine) (file : System.FilePath)
    (goalTimeoutMs : Nat := 5000) (text? : Option String := none)
    (ended : IO (Option String) := pure none) :
    IO (Engine.Engine × ProjectInfo) := do
  match ← engineWorkspace? file with
  | none => return (← Engine.Embedded.create permit goalTimeoutMs, {})
  | some ws =>
    let hostsPlugins ← Engine.Embedded.hostsPlugins
    let asked ← askedFor file text?
    let (r, fast) ← awaitedSetup permit ended ws file (!hostsPlugins) asked
    let tag := ws.foreignToolchain?.map Workspace.shortToolchain
    -- oleans of another toolchain cannot be imported by this process
    let warning? := match ws.foreignToolchain? with
      | some t =>
        some s!"project toolchain {t} differs from {ideilToolchain}: use --engine external"
      | none => r.warning?
    -- go-to-definition sources: Lake's `LEAN_SRC_PATH`, else root + `.lake/packages/*`
    let srcRoots ← Engine.SrcPath.projectRoots ws.root r.srcPath
    let eng ← Engine.Embedded.create permit goalTimeoutMs
      (searchPath := r.searchPath)
      (dynlibs := r.dynlibs) (srcRoots := srcRoots) (lakeSources := !r.srcPath.isEmpty)
      (plugins := r.plugins)
      (options := ((Lean.Json.parse r.options >>= Lean.fromJson?).toOption).getD {})
      (importArts := Engine.Embedded.importArtsOf r.importArts)
    let info : ProjectInfo :=
      { ws? := some ws, toolchainTag? := tag, warning?, setup? := some r, hostsPlugins }
    return (← withLinkNote eng file, ← withEarlyCheck permit info ws file asked r fast)

/-- The supervised engine for worker `cmd` (`SharedRuntime.workerCommand`), with the command line
`args` of the worker itself. The arguments of the launcher come first. The built-in engine is the
fallback of a shared-runtime worker whose start fails (`SharedRuntime.noteLaunchFailure` gives its
message). IDEiL asks `gate` before each start of a worker (`Supervised.State.gate`), and writes
`preamble` to its standard input before any request (`Supervised.State.preamble`). -/
def startWorker (cmd : Engine.SharedRuntime.WorkerCmd) (args : Array String)
    (goalTimeoutMs : Nat) (gate : IO (Ideil.Rt.Permit .engine))
    (preamble : Array String := #[]) : IO Engine.Engine :=
  let fallback? := cmd.fallback?.map fun exe =>
    { code := Engine.SharedRuntime.launchFailedCode, exe := exe.toString, args
      onSwitch := fun tail => some <$> Engine.SharedRuntime.noteLaunchFailure tail }
  Engine.Supervised.create cmd.exe (cmd.pre ++ args) goalTimeoutMs (env := cmd.env)
    (fallback? := fallback?) (note? := cmd.note?) (gate := gate) (preamble := preamble)

/-- The embedded engine in a worker process (`Engine.Supervised`). This is the shared-runtime
worker, which loads the plugins of Lake, or the built-in `ideil-engine --serve`
(`Engine.SharedRuntime.workerCommand`). The project is resolved here as in `createEmbedded`. The
worker gets the result as arguments, so it never runs Lake itself.

* `interp`: the worker shows `#eval` results through `Ideil.Rt.Interp` (the setting of the editor,
  or `false` from the CLI).
* `servePrecompiled?`: a later file of a project with precompiled libraries can start from the
  project record. The default is true only for a worker that cannot load plugins (see
  `startSetup`).
* `worker?`: the worker to run instead of the choice of `workerCommand`.
* `gate`: IDEiL asks it before each start of a worker (`Supervised.State.gate`).
* `text?`: the text that the engine will be opened with, as in `createEmbedded`.
* `ended`: what ends the question to Lake before the start, as in `createEmbedded`.

Throws when the worker executable is missing (`Supervised.findWorker`). -/
def createSupervised (permit : Ideil.Rt.Permit .engine) (file : System.FilePath)
    (goalTimeoutMs : Nat := 5000) (interp : Bool := true)
    (servePrecompiled? : Option Bool := none)
    (worker? : Option Engine.SharedRuntime.WorkerCmd := none)
    (gate : IO (Ideil.Rt.Permit .engine) := pure permit) (text? : Option String := none)
    (ended : IO (Option String) := pure none) : IO (Engine.Engine × ProjectInfo) := do
  let cmd ← match worker? with
    | some w => pure w
    | none => Engine.SharedRuntime.workerCommand
  let base : Engine.Worker.Args := { interp, goalTimeoutMs }
  match ← engineWorkspace? file with
  | none =>
    return (← startWorker cmd base.toList goalTimeoutMs gate, {})
  | some ws =>
    let hostsPlugins := cmd.shared
    let asked ← askedFor file text?
    let (r, fast) ← awaitedSetup permit ended ws file (servePrecompiled?.getD !hostsPlugins) asked
    let tag := ws.foreignToolchain?.map Workspace.shortToolchain
    let warning? := match ws.foreignToolchain? with
      | some t =>
        some s!"project toolchain {t} differs from {ideilToolchain}: use --engine external"
      | none => r.warning?
    let srcRoots ← Engine.SrcPath.projectRoots ws.root r.srcPath
    -- (the build products in Lake's artifact cache go to the worker's stdin, not its command line)
    let arts := Engine.Worker.importArtsLines r.importArts
    let args : Engine.Worker.Args :=
      { base with searchPath := r.searchPath, dynlibs := r.dynlibs, srcRoots,
                  lakeSources := !r.srcPath.isEmpty, plugins := r.plugins, options := r.options,
                  importArts := arts.size }
    let eng ← startWorker cmd args.toList goalTimeoutMs gate (preamble := arts)
    let info : ProjectInfo :=
      { ws? := some ws, toolchainTag? := tag, warning?, setup? := some r, hostsPlugins }
    return (← withLinkNote eng file, ← withEarlyCheck permit info ws file asked r fast)

end Ideil.Project
