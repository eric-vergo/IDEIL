/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Json
import Ideil.Project.Workspace
import Ideil.Rt.IO
import Ideil.Core.Path

/-!
# Per-file search paths

`searchPath ws file` asks Lake which `.olean` roots the file's imports live in, for the engines
(`Ideil.Project.createEmbedded` and friends) and the Build panel. The lookup runs Lake in the
workspace root:

1. `lake --no-build setup-file <file>` in the workspace root. On Lake 5.0.0-src
   (Lean 4.35.0) it prints `{"importArts": {"<Mod>": [["/abs/.../Mod.olean", ...]]},
   "dynlibs": [...], ...}`; the search path is the set of `lib/lean` roots of
   those oleans (the olean path minus the module's own path suffix).
   `--no-build` makes it exit at once (code 3) when an import is out of date,
   so a project that was never built reports "run build" instead of hanging in
   a long build.
2. If that fails, `lake env printenv LEAN_PATH` (Lake's view of the package and
   dependency library directories, built or not).
3. Always, for go-to-definition: `lake env printenv LEAN_SRC_PATH` (`SetupResult.srcPath`),
   cached together with the rest.
4. `setup-file` only lists the roots of *this file's* imports, so for a file that imports only
   Mathlib the search path would lack the project's own `.lake/build/lib/lean`, and a later file
   of the project (importing a module of the project) would fail with `unknown module prefix` in
   that worker. The workspace's library directories are therefore appended (`projectLibDirs`: the
   root's and every `lake-manifest.json` package's `.lake/build/lib/lean` that exists), whichever
   file came first.

Results are cached per (workspace root, file) together with the mtimes of the lakefile
and `lake-manifest.json`; a changed config re-runs Lake. Every subprocess has a
timeout (`timeoutMs`). Call this from a background task, never the UI thread.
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
  /-- `setup-file` / `printenv` / `none`. -/
  source : String := "none"
  /-- Problem for the user (e.g. "imports not built: run build (F7)"). -/
  warning? : Option String := none
  /-- Lake's `LEAN_SRC_PATH` (package and dependency source directories) for
  go-to-definition (`Ideil.Engine.SrcPath`); `#[]` when Lake failed. -/
  srcPath : Array System.FilePath := #[]
  deriving Repr, Inhabited, BEq

/-- Output of a subprocess with a deadline. `none` on timeout (the child is killed).
Runs on `Ideil.Rt.IO.run`. -/
def runWithTimeout (cfg : Ideil.Rt.IO.SpawnArgs) (timeoutMs : Nat) :
    IO (Option (UInt32 × String × String)) := do
  let some o ← Ideil.Rt.IO.run { cfg with stdin := .null } (timeoutMs? := some timeoutMs)
      (pollMs := 20)
    | return none
  return some (o.exitCode, o.stdout, o.stderr)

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
  let j ← Json.parse jsonLine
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
  return { searchPath := roots, dynlibs, source := "setup-file" }

private def lastLines (s : String) (n : Nat := 3) : String :=
  let ls := (s.splitOn "\n").filter (!·.trimAscii.isEmpty)
  "; ".intercalate (ls.drop (ls.length - n))

/-- Lake's `LEAN_PATH` for the workspace, minus the toolchain's own `lib/lean`. -/
def printenvPath (ws : Workspace) (lake : System.FilePath) (timeoutMs : Nat) :
    IO (Option (Array System.FilePath)) := do
  let some (0, out, _) ← runWithTimeout
      { cmd := lake.toString, args := #["env", "printenv", "LEAN_PATH"], cwd := some ws.root }
      timeoutMs
    | return none
  let sysLib := (← Ideil.Rt.sysroot) / "lib" / "lean"
  let ps := (out.trimAscii.toString.splitOn System.SearchPath.separator.toString).filter
    (!·.isEmpty)
  return some (ps.toArray.map (·: String → System.FilePath) |>.filter (· != sysLib))

/-- Lake's `LEAN_SRC_PATH` for the workspace; `#[]` when Lake fails. -/
def printenvSrcPath (ws : Workspace) (lake : System.FilePath) (timeoutMs : Nat) :
    IO (Array System.FilePath) := do
  let some (0, out, _) ← runWithTimeout
      { cmd := lake.toString, args := #["env", "printenv", "LEAN_SRC_PATH"], cwd := some ws.root }
      timeoutMs
    | return #[]
  let ps := (out.trimAscii.toString.splitOn System.SearchPath.separator.toString).filter
    (!·.isEmpty)
  return ps.toArray.map (·: String → System.FilePath)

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
  match Json.parse manifest with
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

/-- Whether the workspace `outer` already includes the package rooted at `inner`: a path
package of its manifest or lakefile, or a package under its `packagesDir` (`.lake/packages`). -/
def includesPackage (outer : Workspace) (inner : System.FilePath) : IO Bool := do
  let manifest ← try Ideil.Rt.IO.readFile outer.manifest catch _ => pure ""
  -- the packages directory only (`.lake/packages`), not all of `.lake` (build output, test copies)
  let pkgDir : System.FilePath :=
    match Json.parse manifest >>= (·.getObjValAs? String "packagesDir") with
    | .ok d => d | .error _ => ".lake/packages"
  if Ideil.Core.Path.isUnder inner (outer.root / pkgDir) then return true
  let lakefile ← try Ideil.Rt.IO.readFile outer.lakefile catch _ => pure ""
  let dirs := manifestPackageDirs outer.root manifest ++ lakefilePathRequires outer.root lakefile
  return dirs.any fun d => Ideil.Core.Path.normPathRooted d == Ideil.Core.Path.normPathRooted inner

/-- The Lake workspace the engine (and `lake build`) uses for `file`: the nearest enclosing
workspace (`find?`), replaced by an enclosing one as long as that one includes it
(`includesPackage`: a path dependency such as Noperthedron's `Noperthedron/`, or a package under
its `.lake/packages`). This is the workspace `lake env` / the Lean server use from the root, so the
nested package's own manifest is never resolved (no second `.lake/packages`). A nested project
the enclosing one does not include keeps its own workspace. -/
partial def engineWorkspace? (file : System.FilePath) : IO (Option Workspace) := do
  let some ws ← (try find? file catch _ => pure none) | return none
  let rec up (ws : Workspace) (fuel : Nat) : IO Workspace := do
    if fuel == 0 then return ws
    let some parent := ws.root.parent | return ws
    if parent == ws.root then return ws
    let some outer ← (try find? parent catch _ => pure none) | return ws
    if ← includesPackage outer ws.root then up outer (fuel - 1) else return ws
  return some (← up ws 16)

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

/-- `.olean` roots via `setup-file`, else `printenv LEAN_PATH`. -/
def computeOleanPath (ws : Workspace) (lake file : System.FilePath) (timeoutMs : Nat) :
    IO SetupResult := do
  let file ← absolutize file
  let r? ← runWithTimeout
    { cmd := lake.toString, args := #["--no-build", "setup-file", file.toString],
      cwd := some ws.root }
    timeoutMs
  let mut warning? : Option String := none
  match r? with
  | some (0, out, _) =>
    match parseSetupFile out with
    | .ok r => return r
    | .error e => warning? := some s!"lake setup-file: bad output ({e})"
  | some (3, _, _) => warning? := some "imports not built: run build (F7)"
  | some (c, out, err) =>
    warning? := some s!"lake setup-file failed ({c}): {lastLines (out ++ err)}"
  | none => warning? := some s!"lake setup-file timed out after {timeoutMs / 1000} s"
  match ← printenvPath ws lake timeoutMs with
  | some ps => return { searchPath := ps, source := "printenv", warning? }
  | none => return { warning? }

/-- Uncached lookup: the `.olean` roots plus Lake's `LEAN_SRC_PATH`. -/
def computeSearchPath (ws : Workspace) (file : System.FilePath) (timeoutMs : Nat := 30000) :
    IO SetupResult := do
  -- `setup-file` and `lake env` would clone missing packages: never implicitly
  let miss ← missingDeps ws
  if !miss.isEmpty then return { warning? := some (missingDepsMessage ws miss) }
  -- no Lake of another toolchain than the project's
  if let some why ← ws.toolchainProblem? then return { warning? := some why }
  let lake := (← binDir (some ws)) / "lake"
  -- the two Lake runs are independent: side by side, the lookup takes as long as the slower one
  -- (each about a second on a Mathlib project)
  let src ← IO.asTask (prio := .dedicated) (printenvSrcPath ws lake timeoutMs)
  let r ← computeOleanPath ws lake file timeoutMs
  -- the whole project's libraries, not only this file's imports
  let searchPath := appendNew r.searchPath (← projectLibDirs ws)
  let srcPath := match ← IO.wait src with
    | .ok ps => ps
    | .error _ => #[]
  return { r with searchPath, srcPath }

private def mtime (p : System.FilePath) : IO (Option (Nat × Nat)) :=
  Ideil.Rt.IO.mtime? p

private structure CacheEntry where
  root : System.FilePath
  file : System.FilePath
  stamp : Option (Nat × Nat) × Option (Nat × Nat)
  result : SetupResult

private builtin_initialize cache : IO.Ref (Array CacheEntry) ← IO.mkRef #[]

/-- The search path of `file` in `ws` (`computeSearchPath`), cached per (workspace root, file) and
refreshed when the lakefile or the manifest changes. A result with a warning (e.g. not built yet)
is not cached. Runs Lake: call it from a background task, never the UI thread. -/
def searchPath (ws : Workspace) (file : System.FilePath) (timeoutMs : Nat := 30000) :
    IO SetupResult := do
  let file ← absolutize file
  let stamp := (← mtime ws.lakefile, ← mtime ws.manifest)
  if let some e := (← cache.get).find? (fun e => e.root == ws.root && e.file == file) then
    if e.stamp == stamp then return e.result
  let r ← computeSearchPath ws file timeoutMs
  if r.warning?.isNone then
    cache.modify fun c => (c.filter (fun e => !(e.root == ws.root && e.file == file))).push
      { root := ws.root, file, stamp, result := r }
  return r

/-- Forget cached results (after a build, the next lookup asks Lake again). -/
def invalidate (root : System.FilePath) : IO Unit :=
  cache.modify (·.filter (·.root != root))

end Ideil.Project
