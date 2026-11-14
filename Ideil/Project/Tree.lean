/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Ideil.Project.Workspace
import Ideil.UI.FileTree
import Ideil.Project.Ignore
import Ideil.Core.Path
import Std.Data.HashSet
import Ideil.Project.ConfigDir

/-!
# File system side of the file tree and quick open

Directory listings for the sidebar (`listEntries`), the workspace scan for quick open
(`walk`), the tree root for a file (`rootFor`), the recent-files and recent-projects lists, and
the Explorer's delete to the Trash. All through `Ideil.Rt.IO` (no `IO.FS`). The shell runs
`listEntries`/`walk` in tasks (`App.runCmds`, jobs `AppJob.listDir`/`scanWorkspace`) and feeds the
answers back as `Event.app`.

## Main definitions

* `listEntries`, `walk`, `walkCapped`, `walkEntry`, `insideReal`, `quickOpenRules`: the tree and
  quick open.
* `rootFor`, `rootOfDir`: the tree root of a file or folder.
* `readRecent`, `addRecent`, `readProjects`, `addProject`: the recent lists, saved under
  `~/.config/ideil/` (`recent`, `projects`).
* `trash`, `trashWith`: the Explorer's delete to the Trash, which never deletes for good;
  `moveToTrashWith`: to the Trash when there is one, else for good.
-/

namespace Ideil.Project.Tree

open Ideil.UI

/-- Entries of `dir` as `(name, isDir)`: ignored names dropped, directories first, then
case-insensitive. An unreadable directory lists as empty. -/
def listEntries (dir : System.FilePath) : IO (Array (String × Bool)) := do
  let names ← try Ideil.Rt.IO.listDir dir catch _ => pure #[]
  let mut out : Array (String × Bool) := #[]
  for n in names do
    if FileTree.ignored.contains n then continue
    let d ← Ideil.Rt.IO.isDir (dir / n)
    -- a hidden file (build output, recovery file) is left out; directories stay
    if !d && FileTree.hiddenFile n then continue
    out := out.push (n, d)
  return FileTree.sortEntries out

/-- Whether the real path `real` is the workspace's real path `rootReal` or lies below it (a
textual test on fully resolved paths, so `..` and links cannot appear in either). -/
def insideReal (rootReal real : String) : Bool :=
  real == rootReal || real.startsWith (Ideil.Core.Path.withSlash rootReal)

/-- What the workspace scan does with one entry of a listed directory (`walkEntry`). -/
inductive WalkEntry where
  /-- A real directory: descend into it. -/
  | dir
  /-- A file, or a symbolic link whose target, fully resolved, is a file inside the workspace:
  list it. -/
  | file
  /-- A symbolic link whose target, fully resolved, is the directory `real` inside the workspace:
  descend into it under the link's path, unless that real directory was walked already. -/
  | linkDir (real : String)
  /-- Leave it out: a link whose target is outside the workspace, dangling or part of a link
  cycle, and anything that is neither a file nor a directory. -/
  | skip
  deriving BEq, Repr, Inhabited

/-- How the workspace scan treats the entry `p` (`WalkEntry`): a real file or directory by
`lstat`; a symbolic link by its target's real path at the time of the call (every link along it
resolved), which must be `rootReal` or lie below it. -/
def walkEntry (rootReal : String) (p : System.FilePath) : IO WalkEntry := do
  match ← (try some <$> Ideil.Rt.IO.lstat p catch _ => pure none) with
  | none => pure .skip
  | some st =>
    match st.kind with
    | .dir => pure .dir
    | .file => pure .file
    | .other => pure .skip
    | .link =>
      match ← ConfigDir.realPath? p.toString with
      | none => pure .skip
      | some real =>
        if insideReal rootReal real then
          match ← (try some <$> Ideil.Rt.IO.stat real catch _ => pure none) with
          | some { kind := .dir, .. } => pure (.linkDir real)
          | some { kind := .file, .. } => pure .file
          | _ => pure .skip
        else pure .skip

/-- Files under `root` as paths relative to it, skipping `ignore` names; at most `cap` files and
`depthCap` directory levels. The second component says whether the cap was hit.

The real directories come first, depth-first in listing order; then the symbolic links to
directories found on the way, in the order found (a folder reached through one may hold more).
A link is followed only when its target, fully resolved, lies inside the workspace
(`walkEntry`), and each real directory is walked once (the set of real paths walked), so a link
cycle, a link to an ancestor and two links to one folder all end, and a folder that is walked
for real is not listed again under a link's path. A link to a file inside is listed under its
own path. Nothing outside the workspace is listed. -/
partial def walkCapped (root : System.FilePath) (ignore : List String := FileTree.ignored)
    (cap : Nat := 20000) (depthCap : Nat := 12) (rules : Array Ignore.Rule := #[]) :
    IO (Array String × Bool) := do
  let acc ← IO.mkRef (#[] : Array String)
  let truncated ← IO.mkRef false
  let walked ← IO.mkRef (Std.HashSet.emptyWithCapacity : Std.HashSet String)
  -- links to directories not yet followed: (path, relative path, real path, depth)
  let links ← IO.mkRef (#[] : Array (System.FilePath × String × String × Nat))
  let rootReal ← ConfigDir.canonical root.toString
  let rec go (dir : System.FilePath) (rel real : String) (depth : Nat) : IO Unit := do
    if depth > depthCap || (← truncated.get) || (← walked.get).contains real then return
    walked.modify (·.insert real)
    let names ← try Ideil.Rt.IO.listDir dir catch _ => pure #[]
    let mut dirs : Array String := #[]
    for n in names do
      if ignore.contains n then continue
      let r := if rel.isEmpty then n else rel ++ "/" ++ n
      let e ← walkEntry rootReal (dir / n)
      if e == .skip then continue
      let isDir := e != .file
      if !rules.isEmpty && Ignore.ignored rules r isDir then continue
      match e with
      | .dir => dirs := dirs.push n
      | .linkDir t => links.modify (·.push (dir / n, r, t, depth + 1))
      | _ =>
        if FileTree.hiddenFile n then continue  -- quick open skips hidden files too
        if (← acc.get).size ≥ cap then
          truncated.set true
          return
        acc.modify (·.push r)
    for n in dirs do
      let r := if rel.isEmpty then n else rel ++ "/" ++ n
      go (dir / n) r (Ideil.Core.Path.withSlash real ++ n) (depth + 1)
  go root "" rootReal 0
  -- the links, in the order found; `go` may add more while this runs
  let rec follow (i : Nat) : IO Unit := do
    let some (p, r, t, d) := (← links.get)[i]? | return
    go p r t d
    follow (i + 1)
  follow 0
  return (← acc.get, ← truncated.get)

/-- `walkCapped` without the truncation flag. -/
def walk (root : System.FilePath) (ignore : List String := FileTree.ignored) (cap : Nat := 20000)
    (depthCap : Nat := 12) (rules : Array Ignore.Rule := #[]) : IO (Array String) :=
  return (← walkCapped root ignore cap depthCap rules).1

/-- Quick open's rules for `root`: `Ignore.defaults`, then the root's `.gitignore` and
`.git/info/exclude` (VS Code's `search.useIgnoreFiles`); `IDEIL_QUICKOPEN_IGNORED=show` lists
everything. -/
def quickOpenRules (root : System.FilePath) : IO (Array Ignore.Rule) := do
  if (← IO.getEnv "IDEIL_QUICKOPEN_IGNORED") == some "show" then return #[]
  let rd (f : System.FilePath) : IO String := try Ideil.Rt.IO.readFile f catch _ => pure ""
  return Ignore.defaults ++ Ignore.parse (← rd (root / ".gitignore")) ++
    Ignore.parse (← rd (root / ".git" / "info" / "exclude"))

/-- The tree root for `file`: its Lake workspace root, else its directory (absolute). Without
a file: the working directory. -/
def rootFor (file? : Option System.FilePath) : IO System.FilePath := do
  let cwd ← IO.currentDir
  match file? with
  | none => return cwd
  | some f =>
    let abs := Ideil.Core.Path.absOf f cwd
    match ← (try Ideil.Project.find? abs catch _ => pure none) with
    | some w => return Ideil.Core.Path.normPath w.root
    | none => return abs.parent.getD cwd

/-! ## Recent files (`~/.config/ideil/recent`, newest first, 20 paths) -/

/-- The most entries a recent list keeps (files and projects). -/
def recentMax : Nat := 20

/-- Set by the test executables (they run `IdeilGui.run` / the TUI loop in-process
and cannot set `IDEIL_RECENT=off` for themselves): no recent file is read or written. -/
initialize recentDisabled : IO.Ref Bool ← IO.mkRef false

/-- The recent-files file for an `IDEIL_RECENT` value and `$HOME`: `off` and an **empty value**
disable it (unlike the other settings files, `Project/ConfigDir.lean`). -/
def recentFileFor (env home : Option String) : Option System.FilePath :=
  ConfigDir.resolve env home "recent" (emptyIsOff := true)

/-- `recentFileFor` in the settings directory `dir` (`ConfigDir.dir`). -/
def recentFileIn (env : Option String) (dir : Option System.FilePath) :
    Option System.FilePath :=
  ConfigDir.resolveIn env dir "recent" (emptyIsOff := true)

/-- `IDEIL_RECENT` overrides the file (`off` disables it, as the pty harness does). -/
def recentFile : IO (Option System.FilePath) := do
  if ← recentDisabled.get then return none
  return recentFileIn (← IO.getEnv "IDEIL_RECENT") (← ConfigDir.dir)

/-- Whether `p` is in a temporary directory (`$TMPDIR`, `/tmp`, `/private/tmp`,
`/var/folders`): test runs and scratch copies, not worth a "recent" entry. -/
def isTempPath (tmpdir : Option String) (p : System.FilePath) : Bool :=
  let s := p.toString
  -- the temporary directory itself too (a launch in `/tmp`)
  let under (d : String) := !d.isEmpty &&
    (s.startsWith (Ideil.Core.Path.withSlash d) ||
      s == (if d.endsWith "/" then d.dropEnd 1 else d))
  under "/tmp" || under "/private/tmp" || under "/var/folders" || under "/private/var/folders" ||
    (tmpdir.map under).getD false

/-- The recent list of earlier sessions, without temporary paths and files that no longer exist
(this session's own opens stay listed, `addRecent`). -/
def readRecent : IO (Array System.FilePath) := do
  let some f ← recentFile | return #[]
  try
    let t ← Ideil.Rt.IO.readFile f
    let tmp ← IO.getEnv "TMPDIR"
    let xs := ((t.splitOn "\n").filter (!·.isEmpty)).toArray.map System.FilePath.mk
    let xs ← xs.filterM fun p => do
      if isTempPath tmp p then return false
      try Ideil.Rt.IO.fileExists p catch _ => return false
    return xs.extract 0 recentMax
  catch _ => return #[]

/-- `p` first, without duplicates, at most `recentMax`. -/
def pushRecent (xs : Array System.FilePath) (p : System.FilePath) : Array System.FilePath :=
  (#[p] ++ xs.filter (· != p)).extract 0 recentMax

/-- Write a path list (one per line) to `f`; errors are ignored. -/
def writeList (f : System.FilePath) (xs : Array System.FilePath) : IO Unit := do
  discard <| ConfigDir.writeText f ("\n".intercalate (xs.toList.map (·.toString)) ++ "\n")

/-- Write the recent-files list as given (for `addRecent`, and to forget an entry). -/
def writeRecent (xs : Array System.FilePath) : IO Unit := do
  if let some f ← recentFile then writeList f xs

/-- Record an opened file (absolute path); returns the new list. Errors are ignored. -/
def addRecent (xs : Array System.FilePath) (p : System.FilePath) :
    IO (Array System.FilePath) := do
  let xs := pushRecent xs p
  writeRecent xs
  return xs

/-! ## Recent projects (`~/.config/ideil/projects`, newest first, 20 folders) -/

/-- The recent-projects file. `IDEIL_RECENT` governs it too: `off` disables it, a path puts it
next to that file (its sibling `projects`); `recentDisabled` (the test executables) too. -/
def projectsFileFor (env home : Option String) : Option System.FilePath :=
  (recentFileFor env home).map fun f => (f.parent.getD ".") / "projects"

/-- The recent-projects file in use (`none`: off, or `recentDisabled` is set). -/
def projectsFile : IO (Option System.FilePath) := do
  if ← recentDisabled.get then return none
  return (recentFileIn (← IO.getEnv "IDEIL_RECENT") (← ConfigDir.dir)).map fun f =>
    (f.parent.getD ".") / "projects"

/-- The recent projects of earlier sessions: existing directories only, no temporary paths, at
most `recentMax`. -/
def readProjects : IO (Array System.FilePath) := do
  let some f ← projectsFile | return #[]
  try
    let t ← Ideil.Rt.IO.readFile f
    let tmp ← IO.getEnv "TMPDIR"
    let xs := ((t.splitOn "\n").filter (!·.isEmpty)).toArray.map System.FilePath.mk
    let xs ← xs.filterM fun p => do
      if isTempPath tmp p then return false
      try Ideil.Rt.IO.isDir p catch _ => return false
    return xs.extract 0 recentMax
  catch _ => return #[]

/-- Write the recent-projects list as given (temporary paths are left out of the file). -/
def writeProjects (xs : Array System.FilePath) : IO Unit := do
  if let some f ← projectsFile then
    let tmp ← IO.getEnv "TMPDIR"
    writeList f (xs.filter (!isTempPath tmp ·))

/-- Record a workspace folder (absolute); returns the new list. Errors are ignored. -/
def addProject (xs : Array System.FilePath) (p : System.FilePath) :
    IO (Array System.FilePath) := do
  let xs := pushRecent xs p
  writeProjects xs
  return xs

/-- The workspace root for folder `d`: its Lake workspace (`Workspace.find?`, which starts at
`d` itself), else `d`; absolute and normalised. -/
def rootOfDir (d : System.FilePath) : IO System.FilePath := do
  let abs := Ideil.Core.Path.absOf d (← IO.currentDir)
  match ← (try Ideil.Project.find? abs catch _ => pure none) with
  | some w => return Ideil.Core.Path.normPath w.root
  | none => return abs

/-- Whether an Explorer delete goes to a Trash, for an `IDEIL_TRASH` value `t`: `<dir>` (tests)
that directory, `off` (the test harnesses: the user's Trash is under HOME) nowhere (deleted for
good), else macOS's `/usr/bin/trash` when there is one. -/
def trashAvailableWith (t : Option String) : IO Bool := do
  match t with
  | some "off" => return false
  | some d => if d.isEmpty then System.FilePath.pathExists "/usr/bin/trash" else return true
  | none => System.FilePath.pathExists "/usr/bin/trash"

/-- `trashAvailableWith` for the process environment's `IDEIL_TRASH`. -/
def trashAvailable : IO Bool := do trashAvailableWith (← IO.getEnv "IDEIL_TRASH")

/-- Move `p` to the Trash (`t`: the `IDEIL_TRASH` value): into that directory, else with
macOS's `/usr/bin/trash`. Never deletes anything for good: without a Trash
(`trashAvailableWith`), or when the move fails, this throws and `p` stays where it was. -/
def trashWith (t : Option String) (p : System.FilePath) : IO Unit := do
  if !(← trashAvailableWith t) then throw (IO.userError "there is no Trash")
  if let some d := t.filter (!·.isEmpty) then
    Ideil.Rt.IO.rename p ((d : System.FilePath) / (p.fileName.getD "item"))
    return
  let some o ← Ideil.Rt.IO.run { cmd := "/usr/bin/trash", args := #[p.toString], stdin := .null }
      (timeoutMs? := some 30000) (pollMs := 20)
    | throw (IO.userError "trash timed out")
  if o.exitCode != 0 then throw (IO.userError s!"trash: {(o.stdout ++ o.stderr).trimAscii}")

/-- `trashWith` for the process environment's `IDEIL_TRASH`. -/
def trash (p : System.FilePath) : IO Unit := do trashWith (← IO.getEnv "IDEIL_TRASH") p

/-- Move `p` to the Trash when there is one (`trashAvailableWith`; `t`: the `IDEIL_TRASH`
value), else delete it for good with `Ideil.Rt.IO.removeAll`, which never follows a symbolic
link out of it. `true`: it went to a Trash. For callers that asked the user for either; the
Explorer's Delete asks again before a permanent delete when the Trash fails (`trashWith`). -/
def moveToTrashWith (t : Option String) (p : System.FilePath) : IO Bool := do
  if !(← trashAvailableWith t) then Ideil.Rt.IO.removeAll p; return false
  trashWith t p
  return true

end Ideil.Project.Tree
