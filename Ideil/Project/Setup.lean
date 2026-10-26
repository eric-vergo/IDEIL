import Lean.Data.Json
import Ideil.Project.Workspace
import Ideil.Rt.IO

/-!
# Per-file search paths (WP-05)

`searchPath ws file` asks Lake which `.olean` roots the file's imports live in:

1. `lake --no-build setup-file <file>` in the workspace root. On Lake 5.0.0-src
   (Lean 4.35.0) it prints `{"importArts": {"<Mod>": [["/abs/.../Mod.olean", ...]]},
   "dynlibs": [...], ...}`; the search path is the set of `lib/lean` roots of
   those oleans (the olean path minus the module's own path suffix).
   `--no-build` makes it exit at once (code 3) when an import is out of date,
   so a project that was never built reports "run build" instead of hanging in
   a long build.
2. If that fails, `lake env printenv LEAN_PATH` (Lake's view of the package and
   dependency library directories, built or not).
3. Always, for go-to-definition (WP-E2): `lake env printenv LEAN_SRC_PATH`
   (`SetupResult.srcPath`), cached together with the rest.
4. F-3 (QA6-302): `setup-file` only lists the roots of *this file's* imports, so a file that
   imports only Mathlib gave a worker without the project's own `.lake/build/lib/lean`, and the
   project's next file (`import RokickiConstant`) failed `unknown module prefix` in that worker.
   The workspace's library directories are appended (`projectLibDirs`: the root's and every
   `lake-manifest.json` package's `.lake/build/lib/lean` that exists), whichever file came first.

Results are cached per (workspace root, file) together with the mtimes of the lakefile
and `lake-manifest.json`; a changed config re-runs Lake. Every subprocess has a
timeout (`timeoutMs`). Call this from a background task, never the UI thread.
-/

namespace Ideil.Project

open Lean

structure SetupResult where
  /-- Directories to put before the sysroot on the search path. -/
  searchPath : Array System.FilePath := #[]
  dynlibs : Array System.FilePath := #[]
  /-- `setup-file` / `printenv` / `none`. -/
  source : String := "none"
  /-- Problem for the user (e.g. "imports not built: run build (F7)"). -/
  warning? : Option String := none
  /-- Lake's `LEAN_SRC_PATH` (package and dependency source directories) for
  go-to-definition (`Ideil.Project.SrcPath`); `#[]` when Lake failed. -/
  srcPath : Array System.FilePath := #[]
  deriving Repr, Inhabited, BEq

/-- Output of a subprocess with a deadline. `none` on timeout (the child is killed).
Runs on `Ideil.Rt.IO.run` (WP-09). -/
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
      { cmd := lake.toString, args := #["env", "printenv", "LEAN_PATH"], cwd := some ws.root } timeoutMs
    | return none
  let sysLib := (← Lean.findSysroot) / "lib" / "lean"
  let ps := (out.trimAscii.toString.splitOn System.SearchPath.separator.toString).filter (!·.isEmpty)
  return some (ps.toArray.map (·: String → System.FilePath) |>.filter (· != sysLib))

/-- Lake's `LEAN_SRC_PATH` for the workspace (WP-E2); `#[]` when Lake fails. -/
def printenvSrcPath (ws : Workspace) (lake : System.FilePath) (timeoutMs : Nat) :
    IO (Array System.FilePath) := do
  let some (0, out, _) ← runWithTimeout
      { cmd := lake.toString, args := #["env", "printenv", "LEAN_SRC_PATH"], cwd := some ws.root } timeoutMs
    | return #[]
  let ps := (out.trimAscii.toString.splitOn System.SearchPath.separator.toString).filter (!·.isEmpty)
  return ps.toArray.map (·: String → System.FilePath)

/-- F-3 (QA6-302): the package directories of `lake-manifest.json` (`packagesDir`/name for a
remote package, plus its `subDir`; `dir` for a path package), relative to the workspace `root`. -/
def manifestPackageDirs (root : System.FilePath) (manifest : String) : Array System.FilePath :=
  match Json.parse manifest with
  | .error _ => #[]
  | .ok j =>
    let pkgDir : System.FilePath := match j.getObjValAs? String "packagesDir" with
      | .ok d => d | .error _ => ".lake/packages"
    let abs (p : System.FilePath) : System.FilePath := if p.isAbsolute then p else root / p
    match j.getObjVal? "packages" with
    | .ok (.arr ps) => ps.filterMap fun p =>
      let name := (p.getObjValAs? String "name").toOption
      match (p.getObjValAs? String "type").toOption, name with
      | some "path", _ => (p.getObjValAs? String "dir").toOption.map fun d => abs d
      | _, some n =>
        let base := abs (pkgDir / n)
        some (match (p.getObjValAs? String "subDir").toOption with
          | some sd => base / sd
          | none => base)
      | _, none => none
    | _ => #[]

/-- F-3 (QA6-302): `<root>/.lake/build/lib/lean` and every manifest package's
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
    { cmd := lake.toString, args := #["--no-build", "setup-file", file.toString], cwd := some ws.root }
    timeoutMs
  let mut warning? : Option String := none
  match r? with
  | some (0, out, _) =>
    match parseSetupFile out with
    | .ok r => return r
    | .error e => warning? := some s!"lake setup-file: bad output ({e})"
  | some (3, _, _) => warning? := some "imports not built: run build (F7)"
  | some (c, out, err) => warning? := some s!"lake setup-file failed ({c}): {lastLines (out ++ err)}"
  | none => warning? := some s!"lake setup-file timed out after {timeoutMs / 1000} s"
  match ← printenvPath ws lake timeoutMs with
  | some ps => return { searchPath := ps, source := "printenv", warning? }
  | none => return { warning? }

/-- Uncached lookup: the `.olean` roots plus Lake's `LEAN_SRC_PATH`. -/
def computeSearchPath (ws : Workspace) (file : System.FilePath) (timeoutMs : Nat := 30000) :
    IO SetupResult := do
  let lake := (← binDir (some ws)) / "lake"
  let r ← computeOleanPath ws lake file timeoutMs
  -- F-3 (QA6-302): the whole project's libraries, not only this file's imports
  let searchPath := appendNew r.searchPath (← projectLibDirs ws)
  return { r with searchPath, srcPath := ← printenvSrcPath ws lake timeoutMs }

private def mtime (p : System.FilePath) : IO (Option (Nat × Nat)) :=
  Ideil.Rt.IO.mtime? p

private structure CacheEntry where
  root : System.FilePath
  file : System.FilePath
  stamp : Option (Nat × Nat) × Option (Nat × Nat)
  result : SetupResult

private builtin_initialize cache : IO.Ref (Array CacheEntry) ← IO.mkRef #[]

/-- Cached per workspace root; refreshed when the lakefile or the manifest
changes. A result with a warning (e.g. not built yet) is not cached. -/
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
