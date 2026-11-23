/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Json
import Ideil.Project.Workspace
import Ideil.Project.ConfigDir
import Ideil.Project.DefaultTarget
import Ideil.Rt.IO
import Ideil.Rt.Permit
import Ideil.Core.Path
import Ideil.Project.JsonCap

/-!
# Per-file search paths and the project record

`searchPath ws file` asks Lake which `.olean` roots the file's imports live in, for the engines
(`Ideil.Project.createEmbedded` and friends) and the Build panel. The lookup runs Lake in the
workspace root (`lakeFor`: the workspace toolchain's `lake`):

1. `lake --no-build setup-file <file>`. On Lake 5.0.0-src (Lean 4.35.0) it prints
   `{"importArts": {"<Mod>": [["/abs/.../Mod.olean", ...]]}, "dynlibs": [...], ...}`; the search
   path is the set of `lib/lean` roots of those oleans (the olean path minus the module's own path
   suffix). `--no-build` makes it exit at once (code 3) when an import is out of date, so a project
   that was never built reports "run build" instead of hanging in a long build.
2. Beside it, one `lake env printenv` (`lakeEnv`): Lake's `LEAN_PATH` (every package's library
   directory: the project-wide roots) and `LEAN_SRC_PATH` (for go-to-definition,
   `SetupResult.srcPath`). When `setup-file` fails, `LEAN_PATH` stands in for its roots.
3. `setup-file` only lists the roots of *this file's* imports, so for a file that imports only
   Mathlib the search path would lack the project's own `.lake/build/lib/lean`, and a later file
   of the project (importing a module of the project) would fail with `unknown module prefix` in
   that worker. The workspace's library directories are therefore appended (`projectLibDirs`: the
   root's and every `lake-manifest.json` package's `.lake/build/lib/lean` that exists), whichever
   file came first.

## The project record

The first lookup in a workspace also fills its `ProjectRecord` (the project-wide roots, the
source path, whether the project has precompiled libraries). `startSetup` lets a later file of the
same project start its engine at once from that record, and `checkFile` then runs the file's own
`setup-file` behind it at utility class; `lateVerdict` says what its answer means for the running
engine (nothing, a late warning, or one restart with the file's own setup). A project with
precompiled libraries starts from the record only for an engine that cannot load Lake's plugins
(the static worker, `Ideil.Engine.Embedded.Plugins`): for one that can, a missing library changes
what elaboration does (`docs/design/engine-pool-and-lake.md`).

When `setup-file` reports imports that are not built, the warning names the first unbuilt module
(`firstUnbuilt?`) and says how to build it (`notBuiltMessage`): Build (F7) when a plain
`lake build` builds it, else `lake build <Module>` (`Ideil.Project.DefaultTarget`). The same text
arrives late, through `checkFile`, for a file whose engine started from the project record.

`setup-file`'s `options` (the lakefile's `leanOptions` for the file's package and library) are
kept (`SetupResult.options`): the engines elaborate with them, as Lean's server does. The lookup's
Lake runs use `lookupThreads` threads unless `LEAN_NUM_THREADS` is set.

Answers are cached per (workspace root, file) and records per root, in the app's process only,
together with the stamps (modification time and size) of the `watchedFiles`: `lakefile.lean`,
`lakefile.toml`, `lake-manifest.json` and `lean-toolchain` in the root. A changed stamp runs Lake
again; `invalidate` forgets a workspace after a build. Every subprocess has a timeout
(`timeoutMs`). Call these from a background task, never the UI thread.
-/

namespace Ideil.Project

open Lean

/-- What the Lake lookup found for one file: the search path and the extras for the engines. -/
structure SetupResult where
  /-- Directories to put before the sysroot on the search path. -/
  searchPath : Array System.FilePath := #[]
  /-- The shared libraries `setup-file` lists for the file's imports (the libraries of precompiled
  modules and the extern libraries they need), which the engine loads before it elaborates
  (`--dynlib` for the worker). -/
  dynlibs : Array System.FilePath := #[]
  /-- The shared libraries of precompiled modules `setup-file` lists as plugins (Lake 5 lists
  them there, not under `dynlibs`): the engines hand them to the import, as Lean's server does
  (`--plugin` for the worker); they also mark the project as precompiled
  (`ProjectRecord.precompiled`). -/
  plugins : Array System.FilePath := #[]
  /-- The options `setup-file` reports for the file (the lakefile's `leanOptions` of its package
  and library), as a compact JSON object (`{}`: none); the engines elaborate with them, as
  Lean's server does (`--options` for the worker). -/
  options : String := "{}"
  /-- `setup-file` / `printenv` / `project` (the project record) / `none`. -/
  source : String := "none"
  /-- Problem for the user (e.g. "imports not built: A.B; run build (F7)"). -/
  warning? : Option String := none
  /-- Lake's `LEAN_SRC_PATH` (package and dependency source directories) for
  go-to-definition (`Ideil.Engine.SrcPath`); `#[]` when Lake failed. -/
  srcPath : Array System.FilePath := #[]
  deriving Repr, Inhabited, BEq

/-- How often (ms) a running Lake lookup asks again whether its permit still stands. -/
def trustRecheckMs : Nat := 250

/-- How a subprocess with a deadline ended (`runWithTimeout`). The three are never folded into
one: a caller says which of them happened. -/
inductive RunEnd where
  /-- It exited: the exit code, its standard output and its standard error. -/
  | exited (code : UInt32) (out err : String)
  /-- It was still running at the deadline and was killed. -/
  | timedOut
  /-- The permit it started under stopped standing while it ran (`why`: the refusal, as
  `Ideil.Rt.Permit.stillHeld` gives it) and it was killed. -/
  | stopped (why : String)
  deriving Repr, Inhabited, BEq

/-- Runs a subprocess with a deadline and says how it ended (`RunEnd`). Starts through
`Ideil.Rt.Permit.spawn`: `p` is the proof that running the workspace's code is allowed (Lake
elaborates its lakefile), which every Lake lookup of this module takes. While the child runs, `p`
is asked every `trustRecheckMs` whether it still stands (`Ideil.Rt.Permit.stillHeld`: a permit of
the trust decision ends when workspace trust is taken back, one of the engine program's own
invocation does not); when it does not, and at the deadline, the child and everything it started
are killed (`Ideil.Rt.IO.killTree`). -/
def runWithTimeout {e : Ideil.Rt.Permit.For} (p : Ideil.Rt.Permit e)
    (cfg : Ideil.Rt.IO.SpawnArgs) (timeoutMs : Nat) : IO RunEnd := do
  let c ← p.spawn { cfg with stdin := .null, stdout := .piped, stderr := .piped }
  let outT ← Ideil.Rt.IO.drainTask c.stdout?
  let errT ← Ideil.Rt.IO.drainTask c.stderr?
  let t0 ← Ideil.Rt.IO.monoMs
  let mut code? : Option UInt32 := none
  let mut cut : RunEnd := .timedOut
  let mut asked := t0
  repeat
    if let some s ← c.tryWait then
      code? := some s
      break
    let now ← Ideil.Rt.IO.monoMs
    if now ≥ t0 + timeoutMs then break
    -- the permit no longer stands (Stop Trusting since the start): the lookup ends now
    if now ≥ asked + trustRecheckMs then
      asked := now
      if let some why ← p.stillHeld then
        cut := .stopped why
        break
    IO.sleep 20
  let some code := code?
    | try
        Ideil.Rt.IO.killTree c.pid.toNat
        discard c.wait
      catch _ => pure ()
      return cut
  let out := match ← IO.wait outT with | .ok s => s | .error _ => ""
  let err := match ← IO.wait errT with | .ok s => s | .error _ => ""
  return .exited code out err

/-- `lib/lean` root of an olean of module `mod`: strip `A/B/C.olean`. -/
def oleanRoot (mod : Name) (olean : System.FilePath) : System.FilePath := Id.run do
  let mut p := olean
  for _ in mod.components do
    p := p.parent.getD p
  return p

/-- Parse `lake setup-file` JSON (Lake 5 shape; also accepts the older
`paths.oleanPath` shape). -/
def parseSetupFile (out : String) : Except String SetupResult := do
  -- Lake may print log lines before the JSON object
  let jsonLine := ((out.splitOn "\n").filter (·.startsWith "{")).getLastD ""
  let j ← JsonCap.parse jsonLine
  let mut roots : Array System.FilePath := #[]
  let add (roots : Array System.FilePath) (p : System.FilePath) :=
    if roots.contains p then roots else roots.push p
  if let .ok (.obj arts) := j.getObjVal? "importArts" then
    for ⟨mod, v⟩ in arts.toArray do
      let name := mod.toName
      let files : Array Json := match v with
        | .arr groups => groups.foldl (init := #[]) fun acc g =>
            match g with | .arr fs => acc ++ fs | f => acc.push f
        | _ => #[]
      for f in files do
        if let .str s := f then
          if s.endsWith ".olean" then roots := add roots (oleanRoot name s)
  if let .ok paths := j.getObjVal? "paths" then
    if let .ok (.arr ps) := paths.getObjVal? "oleanPath" then
      for p in ps do
        if let .str s := p then roots := add roots s
  let dynlibs : Array System.FilePath := match j.getObjVal? "dynlibs" with
    | .ok (.arr ds) => ds.filterMap fun | .str s => some s | _ => none
    | _ => #[]
  -- `{"path": "<lib>"}` objects (a bare string is taken too)
  let plugins : Array System.FilePath := match j.getObjVal? "plugins" with
    | .ok (.arr ps) => ps.filterMap fun
      | .str s => some s
      | p => (p.getObjValAs? String "path").toOption.map (·: String → System.FilePath)
    | _ => #[]
  let options := match j.getObjVal? "options" with
    | .ok o@(.obj _) => o.compress
    | _ => "{}"
  return { searchPath := roots, dynlibs, plugins, options, source := "setup-file" }

private def lastLines (s : String) (n : Nat := 3) : String :=
  let ls := (s.splitOn "\n").filter (!·.trimAscii.isEmpty)
  "; ".intercalate (ls.drop (ls.length - n))

/-- The search-path entries of a `PATH`-style value (`:`-separated; empty entries dropped). -/
def splitPathList (v : String) : Array System.FilePath :=
  ((v.splitOn System.SearchPath.separator.toString).filter (!·.isEmpty)).toArray.map
    (·: String → System.FilePath)

/-- `LEAN_PATH` and `LEAN_SRC_PATH` from the output of `printenv` without arguments (one
`NAME=value` per line), `sysLib` (the toolchain's own `lib/lean`) left out of `LEAN_PATH`; `none`
when the output has no `LEAN_PATH` line. -/
def parseEnvDump (out : String) (sysLib : System.FilePath) :
    Option (Array System.FilePath × Array System.FilePath) :=
  let lines := out.splitOn "\n"
  let val (k : String) : Option String :=
    (lines.find? (·.startsWith (k ++ "="))).map fun l => (l.drop (k.length + 1)).toString
  match val "LEAN_PATH" with
  | none => none
  | some lp =>
    some ((splitPathList lp).filter (· != sysLib),
      ((val "LEAN_SRC_PATH").map splitPathList).getD #[])

/-- The threads Lake's lookups run with (`LEAN_NUM_THREADS`) unless the user set that
variable. With one thread per core, Lake's up-to-date check of a large import graph (Mathlib's)
spends most of its time in the kernel at times (`setup-file`: up to 42 s of system time for 1.5 s
of user time, on 24 cores); four threads keep its wall time and bound the rest. -/
def lookupThreads : Nat := 4

/-- The environment overrides of the lookup's Lake runs: `LEAN_NUM_THREADS` = `lookupThreads`
when the variable is not set. -/
def lookupEnv : IO (Array (String × Option String)) := do
  if (← IO.getEnv "LEAN_NUM_THREADS").isSome then return #[]
  return #[("LEAN_NUM_THREADS", some (toString lookupThreads))]

/-- The environment of a Lake run of the lookups with the `lake` at `lake`: its toolchain's
(`toolchainEnvFor`: nothing inherited points it at another Lean) and `lookupEnv`. -/
def lakeRunEnv (lake : System.FilePath) : IO (Array (String × Option String)) :=
  return toolchainEnvFor lake ++ (← lookupEnv)

/-- Lake's view of the whole workspace, from one `lake env printenv`: `LEAN_PATH` (every package's
library directory, built or not, minus the toolchain's own `lib/lean`) and `LEAN_SRC_PATH` (the
package and dependency source directories, for go-to-definition). `none` when Lake fails. -/
def lakeEnv {e : Ideil.Rt.Permit.For} (p : Ideil.Rt.Permit e)
    (ws : Workspace) (lake : System.FilePath) (timeoutMs : Nat) :
    IO (Option (Array System.FilePath × Array System.FilePath)) := do
  let .exited 0 out _ ← runWithTimeout p
      { cmd := lake.toString, args := #["env", "printenv"], cwd := some ws.root,
        env := ← lakeRunEnv lake }
      timeoutMs
    | return none
  return parseEnvDump out ((← Ideil.Rt.sysroot) / "lib" / "lean")

/-- The directory name Lake gives a manifest package: the manifest stores
the package's `Name` escaped (`«verso-slides»`), Lake clones it to `packagesDir / name.toString
(escape := false)` (`verso-slides`). A name that does not parse as a `Name` is kept as written. -/
def lakePackageDirName (name : String) : String :=
  match name.toName with
  | .anonymous => name
  | n => n.toString (escape := false)

/-- One manifest entry's directory candidates, Lake's first (`dir` when the entry has one; else
`packagesDir / <unescaped name> / subDir?`), then the name as written; `none` for an entry the
check does not understand (no name and no `dir`). -/
def manifestEntryDirs (root pkgDir : System.FilePath) (p : Json) : Option (Array System.FilePath) :=
  let abs (p : System.FilePath) : System.FilePath := if p.isAbsolute then p else root / p
  let sub (b : System.FilePath) : System.FilePath :=
    match (p.getObjValAs? String "subDir").toOption with
    | some sd => b / sd
    | none => b
  match (p.getObjValAs? String "dir").toOption, (p.getObjValAs? String "name").toOption with
  | some d, _ => some #[abs d]
  | none, some n =>
    let lk := lakePackageDirName n
    some (if lk == n then #[sub (abs (pkgDir / n))]
      else #[sub (abs (pkgDir / lk)), sub (abs (pkgDir / n))])
  | none, none => none

/-- The manifest's `packagesDir` (default `.lake/packages`) and its entries' candidate lists. -/
def manifestEntries (root : System.FilePath) (manifest : String) : Array (Array System.FilePath) :=
  match JsonCap.parse manifest with
  | .error _ => #[]
  | .ok j =>
    let pkgDir : System.FilePath := match j.getObjValAs? String "packagesDir" with
      | .ok d => d | .error _ => ".lake/packages"
    match j.getObjVal? "packages" with
    | .ok (.arr ps) => ps.filterMap (manifestEntryDirs root pkgDir)
    | _ => #[]

/-- The package directories of `lake-manifest.json` (`packagesDir`/name for a remote package,
plus its `subDir`; `dir` for a path package), relative to the workspace `root`: the directory
Lake uses (the unescaped name). -/
def manifestPackageDirs (root : System.FilePath) (manifest : String) : Array System.FilePath :=
  (manifestEntries root manifest).filterMap (·[0]?)

/-! ## The engine's workspace, and no implicit fetch -/

/-- The local directories a lakefile `require`s: `require x from "dir"` (Lean) or
`path = "dir"` (TOML), relative to `root` (a manifest not written yet still names them here). -/
def lakefilePathRequires (root : System.FilePath) (text : String) :
    Array System.FilePath := Id.run do
  let mut out : Array System.FilePath := #[]
  for l in text.splitOn "\n" do
    let l := l.trimAscii.toString
    let rest? : Option String :=
      if l.startsWith "require " then
        match l.splitOn "from \"" with
        | _ :: r :: _ => some r
        | _ => none
      else if l.startsWith "path" && (l.drop 4).trimAscii.toString.startsWith "=" then
        match l.splitOn "\"" with
        | _ :: r :: _ => some (r ++ "\"")
        | _ => none
      else none
    if let some r := rest? then
      let d := (r.takeWhile (· != '"')).toString
      if !d.isEmpty then
        let dp : System.FilePath := d
        out := out.push (if dp.isAbsolute then dp else root / dp)
  return out

/-- At most this many bytes of a `lake-manifest.json` are read by `includesPackage` (which runs
before the folder is trusted); a larger manifest counts as none there. -/
def manifestProbeBytes : Nat := 1024 * 1024

/-- Whether the workspace `outer` already includes the package rooted at `inner`: a path
package of its manifest or lakefile, or a package under its `packagesDir` (`.lake/packages`). Both
files are read with `Ideil.Rt.IO.readControl` (bounded, never a FIFO or a link). -/
def includesPackage (outer : Workspace) (inner : System.FilePath) : IO Bool := do
  let manifest ← Ideil.Rt.IO.readControlText outer.manifest manifestProbeBytes
  -- the packages directory only (`.lake/packages`), not all of `.lake` (build output, test copies)
  let pkgDir : System.FilePath :=
    match JsonCap.parse manifest >>= (·.getObjValAs? String "packagesDir") with
    | .ok d => d | .error _ => ".lake/packages"
  if Ideil.Core.Path.isUnder inner (outer.root / pkgDir) then return true
  let lakefile ← Ideil.Rt.IO.readControlText outer.lakefile lakefileProbeBytes (truncate := true)
  let dirs := manifestPackageDirs outer.root manifest ++ lakefilePathRequires outer.root lakefile
  return dirs.any fun d => Ideil.Core.Path.normPathRooted d == Ideil.Core.Path.normPathRooted inner

/-- The Lake workspace the engine (and `lake build`) uses for `file`: the nearest enclosing
workspace (`find?`), replaced by an enclosing one as long as that one includes it
(`includesPackage`: a path dependency such as Noperthedron's `Noperthedron/`, or a package under
its `.lake/packages`). This is the workspace `lake env` / the Lean server use from the root, so the
nested package's own manifest is never resolved (no second `.lake/packages`). A nested project
the enclosing one does not include keeps its own workspace. With `toolchain := false` the
toolchain of the workspace found is not looked up (`find?`): for callers that need only the root
(the trust check). -/
partial def engineWorkspace? (file : System.FilePath) (toolchain : Bool := true) :
    IO (Option Workspace) := do
  let some ws ← (try find? file toolchain catch _ => pure none) | return none
  let rec up (ws : Workspace) (fuel : Nat) : IO Workspace := do
    if fuel == 0 then return ws
    let some parent := ws.root.parent | return ws
    if parent == ws.root then return ws
    let some outer ← (try find? parent (toolchain := false) catch _ => pure none) | return ws
    if ← includesPackage outer ws.root then up outer (fuel - 1) else return ws
  let top ← up ws 16
  if !toolchain || top.root == ws.root then return some top
  -- the enclosing workspace was found without its toolchain: look it up now
  let (toolchain?, origin) ← toolchainAt top.root
  return some { top with toolchain?, origin }

/-- The dependencies Lake would have to download before it can answer for `ws`: the manifest's
packages whose directory is missing, or `lake-manifest.json` itself when the lakefile has a
`require` but no manifest was written yet. Empty: Lake can run offline (`setup-file`, `env`). -/
def missingDeps (ws : Workspace) : IO (Array String) := do
  let manifest? ← try some <$> Ideil.Rt.IO.readFile ws.manifest catch _ => pure none
  match manifest? with
  | none =>
    let lakefile ← try Ideil.Rt.IO.readFile ws.lakefile catch _ => pure ""
    let reqs := (lakefile.splitOn "\n").any fun l =>
      let l := l.trimAscii.toString
      l.startsWith "require " || l.startsWith "[[require]]"
    return if reqs then #["lake-manifest.json"] else #[]
  | some m =>
    -- missing only when no candidate directory exists (Lake's unescaped name, or the
    -- name as written); an entry the check does not understand never blocks the engine
    (manifestEntries ws.root m).filterMapM fun ds => do
      if ← ds.anyM Ideil.Rt.IO.isDir then return none
      return ds[0]?.map fun d => d.fileName.getD d.toString

/-- The message for `missingDeps` (the "not built" message path): nothing is fetched implicitly. -/
def missingDepsMessage (ws : Workspace) (miss : Array String) : String :=
  let shown := ", ".intercalate (miss.toList.take 3) ++
    (if miss.size > 3 then s!", +{miss.size - 3}" else "")
  s!"dependencies not downloaded in {ws.root.fileName.getD ws.root.toString} ({shown}): \
    Build (F7) fetches them"

/-- `<root>/.lake/build/lib/lean` and every manifest package's
`.lake/build/lib/lean`, those that exist. -/
def projectLibDirs (ws : Workspace) : IO (Array System.FilePath) := do
  let manifest ← try Ideil.Rt.IO.readFile ws.manifest catch _ => pure ""
  let lib (d : System.FilePath) : System.FilePath := d / ".lake" / "build" / "lib" / "lean"
  let cands := #[lib ws.root] ++ (manifestPackageDirs ws.root manifest).map lib
  cands.filterM fun d => Ideil.Rt.IO.isDir d

/-- `ps` followed by the entries of `extra` it does not contain yet. -/
def appendNew (ps extra : Array System.FilePath) : Array System.FilePath :=
  extra.foldl (init := ps) fun acc p => if acc.contains p then acc else acc.push p

/-! ## Running Lake -/

/-- The `lake` the lookups run in place of the workspace toolchain's (`none`: the toolchain's
`bin/lake`). Only tests set it, to put a logging stand-in there. -/
builtin_initialize lakeOverride : IO.Ref (Option System.FilePath) ← IO.mkRef none

/-- The `lake` that answers for `ws`: `lakeOverride`, else the workspace toolchain's
(`binDir`, never elan's default channel). Throws `Workspace.toolchainProblem?`'s message when the
workspace's toolchain cannot be used: Lake never runs under another toolchain than the project's
(it would rebuild the project, and its packages, with that Lean). -/
def lakeFor (ws : Workspace) : IO System.FilePath := do
  if let some why ← ws.toolchainProblem? then throw (IO.userError why)
  if let some l ← lakeOverride.get then return l
  return (← binDir (some ws)) / "lake"

/-- The warning when `setup-file` reports imports that are not built (its exit code 3) and the
module cannot be named. -/
def notBuiltWarning : String := "imports not built: run build (F7)"

/-- The warning for imports that are not built, naming module `m?` (`firstUnbuilt?`): Build (F7)
when `lake build` builds it (`inDefault? = some true`); `lake build <m>` when it is outside the
default target, or when that is not known (the explicit command is right in every case). -/
def notBuiltMessage (m? : Option String) (inDefault? : Option Bool) : String :=
  match m?, inDefault? with
  | none, _ => notBuiltWarning
  | some m, some true => s!"imports not built: {m}; run build (F7)"
  | some m, some false =>
    s!"imports not built: {m} is outside the default target; run lake build {m}"
  | some m, none => s!"imports not built: {m}; run lake build {m}"

/-- The modules Lake reports out of date in a `--no-build` run's output: the `M` of each
`✖ [i/n] Building M` line, in order, once each. -/
def lakeUnbuilt (out : String) : Array String := Id.run do
  let mut ms := #[]
  for l in out.splitOn "\n" do
    let l := l.trimAscii.toString
    unless l.startsWith "✖" do continue
    match l.splitOn "] Building " with
    | [_, m] =>
      let m := (m.trimAscii.toString.splitOn " ").headD ""
      if !m.isEmpty && !ms.contains m then ms := ms.push m
    | _ => pure ()
  return ms

/-- The first module the file at `file` imports that is not built: the first of its direct
imports with no `.olean` in the project's library directories (`projectLibDirs`) or the
toolchain's, else the first that Lake's output (`lakeOut`, `lakeUnbuilt`) reports out of date,
else the first module Lake reports. -/
def firstUnbuilt? (ws : Workspace) (file : System.FilePath) (lakeOut : String) :
    IO (Option String) := do
  let text ← try Ideil.Rt.IO.readFile file catch _ => pure ""
  let imps ← DefaultTarget.importsOf text file.toString
  let tcLib := (← binDir (some ws)).parent.map (· / "lib" / "lean")
  let libs := (← projectLibDirs ws) ++ tcLib.toArray
  for m in imps do
    let built ← libs.anyM fun d =>
      Ideil.Rt.IO.fileExists ((DefaultTarget.moduleFile d m).withExtension "olean")
    if !built then return some m
  let reported := lakeUnbuilt lakeOut
  if let some m := imps.find? reported.contains then return some m
  return reported[0]?

/-- The warning for `file`'s unbuilt imports (`notBuiltMessage`): the module named, and whether
F7 builds it (`DefaultTarget.inDefault?`, for a module of the root package only). -/
def notBuiltFor (ws : Workspace) (file : System.FilePath) (lakeOut : String) : IO String := do
  let m? ← try firstUnbuilt? ws file lakeOut catch _ => pure none
  let inDef ← match m? with
    | some m =>
      if ← Ideil.Rt.IO.fileExists (DefaultTarget.moduleFile ws.root m) then
        try DefaultTarget.inDefault? ws m catch _ => pure none
      else pure none
    | none => pure none
  return notBuiltMessage m? inDef

/-- The start of `lookupTimeoutMessage`. -/
def lookupTimeoutLead : String :=
  "Lake's lookup of this file (lake setup-file) took longer than its "

/-- The warning when `lake setup-file` did not answer within `timeoutMs`: what took too long and
its limit (the machine is busy, or Lake waits on something). -/
def lookupTimeoutMessage (timeoutMs : Nat) : String :=
  s!"{lookupTimeoutLead}{timeoutMs / 1000} s limit"

/-- Whether a project warning is `lookupTimeoutMessage`'s (the editor then offers the retry). -/
def isLookupTimeout (w : String) : Bool := w.startsWith lookupTimeoutLead

/-- The start of `lookupStoppedMessage`. -/
def lookupStoppedLead : String :=
  "Lake's lookup of this file (lake setup-file) was stopped before it answered: "

/-- The warning when `lake setup-file` was ended because its permit stopped standing while it
ran (`why`: the refusal, workspace trust taken back). Never the timeout's text. -/
def lookupStoppedMessage (why : String) : String := lookupStoppedLead ++ why

/-- Whether a project warning is `lookupStoppedMessage`'s. -/
def isLookupStopped (w : String) : Bool := w.startsWith lookupStoppedLead

/-- `lake --no-build setup-file <file>` alone: the `.olean` roots of the file's imports and the
shared libraries they need, or a result holding only a warning (not built, failed, timed out,
stopped because its permit no longer stood, bad output), each with its own text. `qos`: the
scheduling class Lake runs at (`.utility` for the check behind a fast start). -/
def runSetupFile {e : Ideil.Rt.Permit.For} (p : Ideil.Rt.Permit e)
    (ws : Workspace) (lake file : System.FilePath) (timeoutMs : Nat)
    (qos : Ideil.Rt.IO.SpawnQos := .inherit) : IO SetupResult := do
  let r ← runWithTimeout p
    { cmd := lake.toString, args := #["--no-build", "setup-file", file.toString],
      cwd := some ws.root, qos, env := ← lakeRunEnv lake }
    timeoutMs
  match r with
  | .exited 0 out _ =>
    match parseSetupFile out with
    | .ok r => return r
    | .error e => return { warning? := some s!"lake setup-file: bad output ({e})" }
  | .exited 3 out err =>
    return { warning? := some (← notBuiltFor ws file (out ++ "\n" ++ err)) }
  | .exited c out err =>
    return { warning? := some s!"lake setup-file failed ({c}): {lastLines (out ++ err)}" }
  | .timedOut => return { warning? := some (lookupTimeoutMessage timeoutMs) }
  | .stopped why => return { warning? := some (lookupStoppedMessage why) }

/-- Whether `s` contains `sub`. -/
private def hasSub (s sub : String) : Bool := (s.splitOn sub).length > 1

/-- Whether a lakefile's text turns `precompileModules` on or declares an `extern_lib`: the files
that import such a package load its shared libraries. Comment lines and a comment after `--` or
` #` are ignored. -/
def lakefilePrecompiles (text : String) : Bool :=
  (text.splitOn "\n").any fun l =>
    let l := l.trimAscii.toString
    let code := (((l.splitOn "--").headD "").splitOn " #").headD ""
    !l.startsWith "#" &&
      ((hasSub code "precompileModules" && hasSub code "true") ||
        l.startsWith "extern_lib" || l.startsWith "[[extern_lib]]")

/-- Whether the workspace has precompiled libraries: `lakefilePrecompiles` holds for the root's
lakefile or for the lakefile of a package of `lake-manifest.json`. -/
def workspacePrecompiles (ws : Workspace) : IO Bool := do
  let manifest ← try Ideil.Rt.IO.readFile ws.manifest catch _ => pure ""
  let dirs := #[ws.root] ++ manifestPackageDirs ws.root manifest
  let files := dirs.flatMap fun d => #[d / "lakefile.lean", d / "lakefile.toml"]
  files.anyM fun f => do
    let t ← try Ideil.Rt.IO.readFile f catch _ => pure ""
    return lakefilePrecompiles t

/-! ## The project record -/

/-- One watched file's stamp: modification time (seconds, nanoseconds) and size in bytes; `none`
for a missing file, so creating or removing one is a change too. -/
abbrev FileStamp := Option (Nat × Nat × Nat)

/-- The files of the package in folder `root` whose change makes Lake's answers stale:
`lakefile.lean`, `lakefile.toml`, `lake-manifest.json` and `lean-toolchain`. -/
def watchedFiles (root : System.FilePath) : Array System.FilePath :=
  #[root / "lakefile.lean", root / "lakefile.toml", root / "lake-manifest.json",
    root / "lean-toolchain"]

/-- The stamp of `p` (`FileStamp`). -/
def fileStamp (p : System.FilePath) : IO FileStamp := do
  try
    let s ← Ideil.Rt.IO.stat p
    return some (s.mtimeSec, s.mtimeNsec, s.size)
  catch _ => return none

/-- At most this many package folders are looked at for a workspace's settings
(`settingsScan`): the workspace's own and the first 63 its manifest and lakefiles place on local
disk. A project with more is told apart by those alone. -/
def settingsPackageCap : Nat := 64

/-- At most this many bytes of one settings file are read (`settingsScan`); a larger file is told
apart by its modification time and size alone. -/
def settingsTextCap : Nat := 1024 * 1024

/-- At most this many bytes of settings files are read for one workspace in one look
(`settingsScan`); the files after that are told apart by their modification time and size
alone. -/
def settingsBytesCap : Nat := 8 * 1024 * 1024

/-- One file of a workspace's settings as `settingsScan` found it. -/
structure SettingsFile where
  /-- The file. -/
  path : System.FilePath
  /-- Its modification time and size (`none`: it does not exist). -/
  stamp : FileStamp
  /-- A 64-bit hash of its text (not a cryptographic one); `0` for a file that does not exist
  or was not read (`settingsTextCap`, `settingsBytesCap`, not a regular file). -/
  text : UInt64
  deriving Repr, Inhabited, BEq

/-- **The settings of the workspace at `root`**: the files that decide what Lake gives a file of
the project. They are the `watchedFiles` of the workspace's own folder and of the folder of
every package Lake has on local disk for it: each package of the root's `lake-manifest.json` (a
path package's `dir`; a Git package's clone under the packages directory, `.lake/packages`), and
each folder a lakefile requires by path (`lakefilePathRequires`), followed through those
packages' own lakefiles, so a dependency of a dependency counts with or without a manifest. Each
file is looked at once: its stamp, and a hash of its text. Bounded: `settingsPackageCap`
folders, `settingsTextCap` bytes of a file, `settingsBytesCap` bytes in all; every file is read
with the bounded control-file reader (`Ideil.Rt.IO.readControlText`: never a FIFO or a link).
Lake is not run and nothing is fetched: a package that is not on disk has four missing files. -/
def settingsScan (root : System.FilePath) : IO (Array SettingsFile) := do
  let norm (p : System.FilePath) : String := (Ideil.Core.Path.normPathRooted p).toString
  let mut dirs : Array System.FilePath := #[root]
  let mut seen : Array String := #[norm root]
  let mut out : Array SettingsFile := #[]
  let mut budget := settingsBytesCap
  for i in [0:settingsPackageCap] do
    let some d := dirs[i]? | break
    let mut found : Array System.FilePath := #[]
    for p in watchedFiles d do
      let stamp ← fileStamp p
      let size := match stamp with
        | some (_, _, n) => n
        | none => 0
      let read := stamp.isSome && size ≤ settingsTextCap && size ≤ budget
      let text ← if read then Ideil.Rt.IO.readControlText p settingsTextCap else pure ""
      if read then budget := budget - size
      out := out.push { path := p, stamp, text := if read then hash text else 0 }
      match p.fileName with
      -- the root's manifest names every package Lake resolved, with its folder
      | some "lake-manifest.json" => if i == 0 then found := found ++ manifestPackageDirs d text
      | some "lean-toolchain" => pure ()
      | _ => found := found ++ lakefilePathRequires d text
    for f in found do
      let k := norm f
      if !seen.contains k && dirs.size < settingsPackageCap then
        seen := seen.push k
        dirs := dirs.push f
  return out

/-- The settings of the workspace at `root` as `settingsScan` finds them, in its order (each file's
path, stamp and hash of its text): what Lake's cached answers for the workspace are kept under.
A kept answer is used only while this is equal, so a settings file rewritten with its size and
modification time kept (a copy with `cp -p`, `rsync -a`) is a change: its text hash differs. -/
def stampOf (root : System.FilePath) : IO (Array SettingsFile) :=
  settingsScan root

/-- What a later file of a project needs to start its engine without asking Lake: kept per
workspace root in the app's process (never on disk) and valid while the workspace's settings
(`settingsScan`) are what they were, text included (`stampOf`). -/
structure ProjectRecord where
  /-- The workspace root (the key). -/
  root : System.FilePath
  /-- `stampOf root` when Lake was asked. -/
  stamp : Array SettingsFile
  /-- The project-wide `.olean` roots: Lake's `LEAN_PATH` (every package's library directory)
  and the existing `projectLibDirs`, plus roots late per-file answers added (`merge`). -/
  leanPath : Array System.FilePath
  /-- Lake's `LEAN_SRC_PATH`. -/
  srcPath : Array System.FilePath
  /-- The project has precompiled libraries (`workspacePrecompiles`, or a per-file answer listed
  shared libraries or plugins): a later file does not start from the record. -/
  precompiled : Bool
  /-- The options of the file whose lookup made the record (`SetupResult.options`): a later
  file starts with them, and its own answer restarts it when its options differ. -/
  options : String := "{}"
  deriving Repr, Inhabited, BEq

namespace ProjectRecord

/-- The setup a later file starts with: the project-wide roots, source path and options, no
shared libraries. -/
def setup (r : ProjectRecord) : SetupResult :=
  { searchPath := r.leanPath, srcPath := r.srcPath, options := r.options, source := "project" }

/-- Whether `r` may serve `file` of the workspace at `root` whose settings are `stamp`:
the same root, unchanged files, `file` inside the root, and no precompiled libraries unless
`servePrecompiled` (an engine that cannot load Lake's plugins elaborates such a file the same way
with or without its own answer). -/
def serves (r : ProjectRecord) (root : System.FilePath) (stamp : Array SettingsFile)
    (file : System.FilePath) (servePrecompiled : Bool := false) : Bool :=
  r.root == root && r.stamp == stamp && Ideil.Core.Path.isUnder file root &&
    (!r.precompiled || servePrecompiled)

/-- `r` after a file's own late answer: its roots are added, and shared libraries or plugins in it
mark the project as precompiled. An answer with a warning changes nothing. -/
def merge (r : ProjectRecord) (late : SetupResult) : ProjectRecord :=
  if late.warning?.isSome then r
  else { r with leanPath := appendNew r.leanPath late.searchPath,
                precompiled := r.precompiled || !late.dynlibs.isEmpty || !late.plugins.isEmpty }

end ProjectRecord

/-- A file's own answer, cached with the settings of its workspace (`stampOf`). -/
private structure CacheEntry where
  root : System.FilePath
  file : System.FilePath
  stamp : Array SettingsFile
  result : SetupResult

private builtin_initialize cache : IO.Ref (Array CacheEntry) ← IO.mkRef #[]

private builtin_initialize records : IO.Ref (Array ProjectRecord) ← IO.mkRef #[]

/-- The record for `ws` while its settings are what they were, text included (`none`
otherwise). -/
def record? (ws : Workspace) : IO (Option ProjectRecord) := do
  let stamp ← stampOf ws.root
  return (← records.get).find? fun r => r.root == ws.root && r.stamp == stamp

/-- Keep `r` as its workspace's record (replacing the previous one; a project once seen to be
precompiled stays so while the settings hold). -/
def putRecord (r : ProjectRecord) : IO Unit :=
  records.modify fun rs =>
    let old? := rs.find? fun o => o.root == r.root && o.stamp == r.stamp
    let r := { r with precompiled := r.precompiled || (old?.map (·.precompiled)).getD false }
    (rs.filter (·.root != r.root)).push r

/-- `file`'s own cached answer in `ws` while the settings are what they were, text included
(`file` absolute). -/
def cached? (ws : Workspace) (file : System.FilePath) : IO (Option SetupResult) := do
  let stamp ← stampOf ws.root
  let e? := (← cache.get).find? fun e => e.root == ws.root && e.file == file && e.stamp == stamp
  return e?.map (·.result)

private def putCache (root file : System.FilePath) (stamp : Array SettingsFile)
    (r : SetupResult) : IO Unit :=
  cache.modify fun c => (c.filter (fun e => !(e.root == root && e.file == file))).push
    { root, file, stamp, result := r }

/-! ## Lookups -/

/-- The uncached full lookup for `file`, and the project record it fills: `setup-file` and one
`lake env printenv` side by side (the lookup takes as long as the slower of the two), the file's
roots followed by the project's library directories (`projectLibDirs`), Lake's `LEAN_SRC_PATH`;
`LEAN_PATH` stands in for the roots when `setup-file` fails. No Lake runs while dependencies are
missing (`setup-file` and `lake env` would clone them) or the toolchain cannot be used. -/
def computeFull {e : Ideil.Rt.Permit.For} (p : Ideil.Rt.Permit e)
    (ws : Workspace) (file : System.FilePath) (timeoutMs : Nat := 30000) :
    IO (SetupResult × Option ProjectRecord) := do
  let miss ← missingDeps ws
  if !miss.isEmpty then return ({ warning? := some (missingDepsMessage ws miss) }, none)
  if let some why ← ws.toolchainProblem? then return ({ warning? := some why }, none)
  let lake ← lakeFor ws
  let file ← absolutize file
  let stamp ← stampOf ws.root
  let env ← IO.asTask (prio := .dedicated) (lakeEnv p ws lake timeoutMs)
  let r ← runSetupFile p ws lake file timeoutMs
  let env? := match ← IO.wait env with
    | .ok e => e
    | .error _ => none
  let libs ← projectLibDirs ws
  let r : SetupResult := match r.warning?, env? with
    | none, _ => r
    | some w, some (lp, _) => { searchPath := lp, source := "printenv", warning? := some w }
    | some w, none => { warning? := some w }
  let srcPath := (env?.map (·.2)).getD #[]
  let precompiled := !r.dynlibs.isEmpty || !r.plugins.isEmpty || (← workspacePrecompiles ws)
  let rec? : Option ProjectRecord := env?.map fun (lp, sp) =>
    { root := ws.root, stamp, leanPath := appendNew lp libs, srcPath := sp, precompiled,
      options := r.options }
  return ({ r with searchPath := appendNew r.searchPath libs, srcPath }, rec?)

/-- The uncached full lookup's result (`computeFull`). -/
def computeSearchPath {e : Ideil.Rt.Permit.For} (p : Ideil.Rt.Permit e)
    (ws : Workspace) (file : System.FilePath) (timeoutMs : Nat := 30000) :
    IO SetupResult :=
  (·.1) <$> computeFull p ws file timeoutMs

/-- The search path of `file` in `ws` from its own lookup (`computeFull`): cached per (workspace
root, file) while the workspace's settings (`stampOf`) are what they were; the lookup also
fills the project record.
A result with a warning (e.g. not built yet) is not cached. Runs Lake: call it from a background
task, never the UI thread. -/
def searchPath {e : Ideil.Rt.Permit.For} (p : Ideil.Rt.Permit e)
    (ws : Workspace) (file : System.FilePath) (timeoutMs : Nat := 30000) :
    IO SetupResult := do
  let file ← absolutize file
  if let some r ← cached? ws file then return r
  let stamp ← stampOf ws.root
  let (r, rec?) ← computeFull p ws file timeoutMs
  if let some rec := rec? then putRecord rec
  if r.warning?.isNone then putCache ws.root file stamp r
  return r

/-- The setup an engine for `file` starts with, and whether it came from the project record
(`true`: the file's own `setup-file` has not run, and `checkFile` must run behind the engine). The
file's own cached answer when there is one; else the record when it serves the file
(`ProjectRecord.serves`, with `servePrecompiled` for an engine that cannot load plugins) and no
dependency is missing; else the full lookup (`searchPath`), which fills the record. -/
def startSetup {e : Ideil.Rt.Permit.For} (p : Ideil.Rt.Permit e)
    (ws : Workspace) (file : System.FilePath) (timeoutMs : Nat := 30000)
    (servePrecompiled : Bool := false) : IO (SetupResult × Bool) := do
  let file ← absolutize file
  if let some r ← cached? ws file then return (r, false)
  if let some rec ← record? ws then
    if rec.serves ws.root rec.stamp file servePrecompiled && (← missingDeps ws).isEmpty then
      return (rec.setup, true)
  return (← searchPath p ws file timeoutMs, false)

/-- The file's own check behind an engine that started from the record: `setup-file` at utility
class. An answer without a warning is cached for the file (with the project's library directories
and the record's source path, as a full lookup gives) and merged into the record
(`ProjectRecord.merge`). -/
def checkFile {e : Ideil.Rt.Permit.For} (p : Ideil.Rt.Permit e)
    (ws : Workspace) (file : System.FilePath) (timeoutMs : Nat := 30000) :
    IO SetupResult := do
  let file ← absolutize file
  let stamp ← stampOf ws.root
  let r ← runSetupFile p ws (← lakeFor ws) file timeoutMs (qos := .utility)
  if r.warning?.isSome then return r
  let rec? ← record? ws
  let r := { r with searchPath := appendNew r.searchPath (← projectLibDirs ws),
                    srcPath := (rec?.map (·.srcPath)).getD #[] }
  putCache ws.root file stamp r
  if let some rec := rec? then putRecord (rec.merge r)
  return r

/-! ## A late answer -/

/-- What a file's late answer means for its engine, which started with another setup. -/
inductive LateVerdict where
  /-- Nothing the engine lacks: nothing visible happens. -/
  | same
  /-- The answer is a warning (imports not built, Lake failed): it is shown, late. -/
  | warn (w : String)
  /-- The file needs `.olean` roots or shared libraries the engine did not start with: the engine
  is restarted once with the file's own setup, and the status line says why. -/
  | restart (why : String)
  deriving Repr, Inhabited, BEq

/-- The status-line reason for a restart: `roots` folders and `libs` libraries were missing, and
(`options`) the file's own options differ from those it started with. -/
def restartReason (roots libs : Nat) (options : Bool := false) : String :=
  let part (n : Nat) (one many : String) : List String :=
    if n == 0 then [] else [s!"{n} {if n == 1 then one else many}"]
  let what := ", ".intercalate
    (part roots ".olean folder" ".olean folders" ++
      part libs "precompiled library" "precompiled libraries")
  let missing := s!"engine restarted: this file needs {what} its quick start did not have"
  if !options then missing
  else if what.isEmpty then
    "engine restarted: this file's Lake options differ from its quick start's"
  else s!"{missing}, and other Lake options"

/-- `lateVerdict started late`: the verdict for an engine that started with `started` (paths
compared as they are; `judge` makes them canonical first). Only what the engines use counts: the
roots, the shared libraries (`dynlibs` and `plugins`) and the options. -/
def lateVerdict (started late : SetupResult) : LateVerdict :=
  match late.warning? with
  | some w => .warn w
  | none =>
    let roots := late.searchPath.filter (!started.searchPath.contains ·)
    let libs := (late.dynlibs ++ late.plugins).filter
      (!(started.dynlibs ++ started.plugins).contains ·)
    let opts := late.options != started.options
    if roots.isEmpty && libs.isEmpty && !opts then .same
    else .restart (restartReason roots.size libs.size opts)

/-- `lateVerdict` with every path made canonical (`ConfigDir.canonical` of its normal form), so
that `/tmp/p` and `/private/tmp/p` are one folder. -/
def judge (started late : SetupResult) : IO LateVerdict := do
  let canon (ps : Array System.FilePath) : IO (Array System.FilePath) :=
    ps.mapM fun p => do
      return ⟨← ConfigDir.canonical (Ideil.Core.Path.normPathRooted p).toString⟩
  let c (r : SetupResult) : IO SetupResult := do
    return { r with searchPath := ← canon r.searchPath, dynlibs := ← canon r.dynlibs,
                    plugins := ← canon r.plugins }
  return lateVerdict (← c started) (← c late)

/-- Forget the cached answers and the record of the workspace at `root` (after a build, the next
lookup asks Lake again). -/
def invalidate (root : System.FilePath) : IO Unit := do
  cache.modify (·.filter (·.root != root))
  records.modify (·.filter (·.root != root))

end Ideil.Project
