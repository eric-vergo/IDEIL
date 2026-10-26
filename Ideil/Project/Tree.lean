import Ideil.Rt.IO
import Ideil.Project.Workspace
import Ideil.UI.FileTree

/-!
# File system side of the file tree and quick open (WP2-P6)

Directory listings for the sidebar (`listEntries`), the workspace scan for quick open
(`walk`), the tree root for a file (`rootFor`) and the recent-files list. All through
`Ideil.Rt.IO` (no `IO.FS`). The shell runs `listEntries`/`walk` in tasks (`App.runCmds`, jobs
`AppJob.listDir`/`scanWorkspace`) and feeds the answers back as `Event.app`.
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
    if !d && FileTree.hiddenFile n then continue  -- F1b (QA4-01, QA5-12)
    out := out.push (n, d)
  return FileTree.sortEntries out

/-- Files under `root` as paths relative to it, depth-first in listing order, skipping
`ignore` names; at most `cap` files and `depthCap` directory levels (symlink loops end
there). The second component says whether the cap was hit. -/
partial def walkCapped (root : System.FilePath) (ignore : List String := FileTree.ignored)
    (cap : Nat := 20000) (depthCap : Nat := 12) : IO (Array String × Bool) := do
  let acc ← IO.mkRef (#[] : Array String)
  let truncated ← IO.mkRef false
  let rec go (dir : System.FilePath) (rel : String) (depth : Nat) : IO Unit := do
    if depth > depthCap || (← truncated.get) then return
    let names ← try Ideil.Rt.IO.listDir dir catch _ => pure #[]
    let mut dirs : Array String := #[]
    for n in names do
      if ignore.contains n then continue
      let r := if rel.isEmpty then n else rel ++ "/" ++ n
      if ← Ideil.Rt.IO.isDir (dir / n) then dirs := dirs.push n
      else if FileTree.hiddenFile n then continue  -- F1b (QA4-01): quick open skips them too
      else
        if (← acc.get).size ≥ cap then
          truncated.set true
          return
        acc.modify (·.push r)
    for n in dirs do
      go (dir / n) (if rel.isEmpty then n else rel ++ "/" ++ n) (depth + 1)
  go root "" 0
  return (← acc.get, ← truncated.get)

/-- `walkCapped` without the truncation flag. -/
def walk (root : System.FilePath) (ignore : List String := FileTree.ignored) (cap : Nat := 20000)
    (depthCap : Nat := 12) : IO (Array String) :=
  return (← walkCapped root ignore cap depthCap).1

/-- The tree root for `file`: its Lake workspace root, else its directory (absolute). Without
a file: the working directory. -/
def rootFor (file? : Option System.FilePath) : IO System.FilePath := do
  let cwd ← IO.currentDir
  match file? with
  | none => return cwd
  | some f =>
    let abs := FileTree.absOf cwd f
    match ← (try Ideil.Project.find? abs catch _ => pure none) with
    | some w => return FileTree.normPath w.root
    | none => return abs.parent.getD cwd

/-! ## Recent files (`~/.config/ideil/recent`, newest first, 20 paths) -/

def recentMax : Nat := 20

/-- F (QA6-506): set by the test executables (they run `IdeilGui.run` / the TUI loop in-process
and cannot set `IDEIL_RECENT=off` for themselves): no recent file is read or written. -/
initialize recentDisabled : IO.Ref Bool ← IO.mkRef false

/-- `IDEIL_RECENT` overrides the file (`off` disables it, as the pty harness does). -/
def recentFile : IO (Option System.FilePath) := do
  if ← recentDisabled.get then return none
  match ← IO.getEnv "IDEIL_RECENT" with
  | some "off" => return none
  | some p => if p.isEmpty then return none else return some p
  | none =>
    match ← IO.getEnv "HOME" with
    | some h => return some ((h : System.FilePath) / ".config" / "ideil" / "recent")
    | none => return none

/-- F-1 (QA6-117): a path in a temporary directory (`$TMPDIR`, `/tmp`, `/private/tmp`,
`/var/folders`): test runs and scratch copies, not worth a "recent" entry. -/
def isTempPath (tmpdir : Option String) (p : System.FilePath) : Bool :=
  let s := p.toString
  let under (d : String) := !d.isEmpty && (s.startsWith (if d.endsWith "/" then d else d ++ "/"))
  under "/tmp" || under "/private/tmp" || under "/var/folders" || under "/private/var/folders" ||
    (tmpdir.map under).getD false

/-- The recent list of earlier sessions, without temporary paths and files that no longer exist
(F-1, QA6-117; this session's own opens stay listed, `addRecent`). -/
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

/-- Record an opened file (absolute path); returns the new list. Errors are ignored. -/
def addRecent (xs : Array System.FilePath) (p : System.FilePath) : IO (Array System.FilePath) := do
  let xs := pushRecent xs p
  if let some f ← recentFile then
    try
      if let some d := f.parent then Ideil.Rt.IO.mkdirAll d
      Ideil.Rt.IO.writeFile f ("\n".intercalate (xs.toList.map (·.toString)) ++ "\n")
    catch _ => pure ()
  return xs

end Ideil.Project.Tree
