/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.CacheDir
import Ideil.Project.Git
import Ideil.Project.Tree
import Ideil.Project.Trust
import Ideil.Rt.Sysroot
import Ideil.Rt.TestHooks
import Ideil.UI.LibraryState

/-!
# The Library on disk: its folder, the catalogue, Get, Update and Remove

The shell's side of the Library page (`Ideil.UI.LibraryState` has the types and the catalogue's
format).

**The folder** (`dir`): `IDEIL_LIBRARY=<dir>` or `off` (downloads are off; the page still lists
the catalogue and opens its links); unset, the rule of IDEiL's caches
(`Ideil.Project.CacheDir.dirFor`): `IDEIL_HOME/library`, beside `IDEIL_CONFIG`, else
`~/Library/Caches/ideil/library` on macOS. The test harnesses set `IDEIL_LIBRARY=off` unless a
test names its own folder, and the test executables set `disabled`, so no suite reaches a user's
folder. Each downloaded item is a folder named by its id; its record (`recordName`, inside the
folder's `.git`) says what was fetched.

**The catalogue** (`locateCatalogue`): the test build's `IDEIL_LIBRARY_CATALOGUE`
(`Ideil.Rt.TestHooks.Hook.libraryCatalogue`), else next to the running executable in an app bundle
(`Contents/Resources/library/catalogue.txt`), in an `IDEiL.app` beside it, or in the source tree
(`mac/library/catalogue.txt`, for a binary run from `.lake/build/bin`).

**Get and Update** (`fetch`) run `git` as IDEiL's own call in IDEiL's own folder: a new repository
(`git init` with no template, so no hook) in a partial folder beside the item's, then one
shallow `git fetch` of the ref from the catalogue's source, then a checkout of what was fetched.
Every call has the guarded arguments of IDEiL's own git calls (`Ideil.Project.Git.guardedArgs`:
no file system monitor, the repository's own filters switched off) and more for a fetch: only the
source's protocol (`https`, or `file` for a test's local repository), no hooks, no submodules,
symbolic links checked out as plain files (`core.symlinks=false`), and `--end-of-options` before
the source and the ref. The processes start at utility class (`Ideil.Rt.IO.SpawnQos.utility`),
report git's progress lines (`Ideil.UI.Progress.parse`) and end at once on Cancel (`cancel`: the
process and its descendants). Only a whole fetch replaces anything: the partial folder becomes
the item's folder by a rename; for Update the old copy first goes to the Trash, and its trust
record is dropped (the new revision is other code). A refused, cancelled or failed fetch leaves
only what was there before.

**Remove** moves the folder to the Trash (`Ideil.Project.Tree.moveToTrashWith`) and drops the
trust record IDEiL wrote for it on **Trust** (`Ideil.Project.Trust.revoke`). Where there is no
Trash (`IDEIL_TRASH=off`) the folder is deleted without following a symbolic link out of it
(`removeTree`).

Nothing here runs the downloaded code: Get runs only git, and the folder is a workspace like any
other, restricted until the user trusts it through the trust prompt.
-/

namespace Ideil.Project.Library

open Ideil.UI Ideil.Rt.IO System

/-- Set by the test executables: no Library folder (downloads are off). -/
initialize disabled : IO.Ref Bool ← IO.mkRef false

/-- The Library's folder for these values of `IDEIL_LIBRARY` (`env`), `IDEIL_CONFIG`, `HOME`,
`XDG_CACHE_HOME` and `IDEIL_HOME` (`none`: downloads are off); see the module docstring. -/
def dirFor (env config home xdg : Option String) (mac : Bool) (ideilHome : Option String := none) :
    Option FilePath :=
  CacheDir.dirFor "library" env config home xdg mac ideilHome

/-- The Library's folder of this process (`none`: downloads are off, also when `disabled`). -/
def dir : IO (Option FilePath) := do
  if ← disabled.get then return none
  return dirFor (← IO.getEnv "IDEIL_LIBRARY") (← IO.getEnv "IDEIL_CONFIG") (← IO.getEnv "HOME")
    (← IO.getEnv "XDG_CACHE_HOME") System.Platform.isOSX (← IO.getEnv "IDEIL_HOME")

/-! ## The catalogue -/

/-- The catalogue inside an app bundle at `app`. -/
def inApp (app : FilePath) : FilePath :=
  app / "Contents" / "Resources" / "library" / "catalogue.txt"

/-- The places the catalogue is looked for, for an executable at `exe`: the bundle's resources,
an `IDEiL.app` beside the executable, the source tree. -/
def candidates (exe : FilePath) : List FilePath :=
  let d := exe.parent.getD "."
  [d / ".." / "Resources" / "library" / "catalogue.txt", inApp (d / "IDEiL.app"),
   d / ".." / ".." / ".." / "mac" / "library" / "catalogue.txt"]

/-- The catalogue file in use (`none`: none was found). -/
def locateCatalogue : IO (Option FilePath) := do
  if let some f ← Ideil.Rt.TestHooks.get .libraryCatalogue then
    return if ← fileExists f then some f else none
  let exe ← try IO.appPath catch _ => pure "."
  for c in candidates exe do
    if ← fileExists c then return some c
  return none

/-! ## What is downloaded -/

/-- The record's file name, inside the item's `.git` (moved and removed with the folder). -/
def recordName : String := "ideil-library"

/-- The record of a download: `key = value` lines (`commit`, `ref`, `toolchain`, `bytes`). -/
def recordText (i : LibraryInstalled) : String :=
  Ideil.Core.KeyValue.render
    #[s!"id = {i.id}", s!"commit = {i.commit}", s!"ref = {i.ref}", s!"toolchain = {i.toolchain}",
      s!"bytes = {i.bytes}"]

/-- The download of item `id` in folder `path` from its record's text. -/
def parseRecord (id path text : String) : LibraryInstalled := Id.run do
  let mut i : LibraryInstalled := { id, path }
  for l in Ideil.Core.KeyValue.lines text do
    match Ideil.Core.KeyValue.splitKV? l.trimAscii.toString with
    | some ("commit", v) => i := { i with commit := v }
    | some ("ref", v) => i := { i with ref := v }
    | some ("toolchain", v) => i := { i with toolchain := v }
    | some ("bytes", v) => i := { i with bytes := v.toNat?.getD 0 }
    | _ => pure ()
  return i

/-- The downloads in folder `d` among `items` (an item's folder with a record), with their
folders' trust. -/
def installedIn (d : FilePath) (items : Array LibraryItem) : IO (Array LibraryInstalled) := do
  let mut out := #[]
  for it in items do
    if it.kind != .get then continue
    let p := d / it.id
    let rec_ := p / ".git" / recordName
    if !(← fileExists rec_) then continue
    let text ← try readFile rec_ catch _ => pure ""
    let i := parseRecord it.id p.toString text
    out := out.push { i with trust := ← Ideil.Project.Trust.levelOf p }
  return out

/-- What the page shows: the catalogue, the downloads, the folder and IDEiL's Lean version. -/
def scan : IO LibraryScan := do
  let lean := Lean.versionStringCore
  let d? ← dir
  let base : LibraryScan := { dir := (d?.map (·.toString)).getD "", lean }
  let some f ← locateCatalogue
    | return { base with errors := #["No Library catalogue in this build of IDEiL"] }
  let text ← try readFile f catch e => pure s!"# {e}"
  let (items, errors) := Catalogue.parse text
  let installed ← match d? with
    | some d => installedIn d items
    | none => pure #[]
  return { base with items, errors, installed, catalogue := f.toString }

/-! ## Git, for a fetch -/

/-- The options that keep a fetch from starting anything but git itself: only the protocol of
`source` (`file` for a `file://` source, else `https`), no hooks, no submodules, symbolic links as
plain files. They go before the guarded arguments of IDEiL's own git calls. -/
def fetchGuards (source : String) : Array String :=
  let proto := if source.startsWith "file://" then "file" else "https"
  #["-c", "protocol.allow=never", "-c", s!"protocol.{proto}.allow=always",
    "-c", "core.hooksPath=/dev/null", "-c", "core.symlinks=false",
    "-c", "submodule.recurse=false", "-c", "fetch.recurseSubmodules=false"]

/-- The `git fetch` of `ref` (`HEAD` when empty) from `source`: shallow, with progress, no tags. -/
def fetchCmd (source ref : String) : Array String :=
  #["fetch", "--depth", "1", "--progress", "--no-tags", "--no-recurse-submodules",
    "--end-of-options", source, if ref.isEmpty then "HEAD" else ref]

/-- The environment of the Library's git calls: no prompt for a password, git's own words. -/
def gitEnv : Array (String × Option String) :=
  #[("GIT_TERMINAL_PROMPT", some "0"), ("LC_ALL", some "C"), ("GIT_OPTIONAL_LOCKS", some "0")]

/-- The items whose fetch was cancelled and not yet ended. -/
initialize cancelled : IO.Ref (Array String) ← IO.mkRef #[]

/-- Cancel the fetch of item `id` (it ends at its next check, within 50 ms). -/
def cancel (id : String) : IO Unit :=
  cancelled.modify fun a => if a.contains id then a else a.push id

/-- Whether the fetch of `id` was cancelled. -/
def isCancelled (id : String) : IO Bool := return (← cancelled.get).contains id

/-- How a git call of a fetch ended. -/
inductive Ran where
  /-- It exited with this code; the end of its error output. -/
  | exited (code : Nat) (err : String)
  /-- Cancel ended it. -/
  | cancelled
  /-- It could not start. -/
  | failed (why : String)
deriving Repr, BEq, Inhabited

/-- The last lines of git's error output (at most 300 characters), without progress lines. -/
def errTail (s : String) : String :=
  let ls := ((s.splitOn "\n").flatMap (·.splitOn "\r")).filter fun l =>
    let l := l.trimAscii.toString
    !l.isEmpty && (Ideil.UI.Progress.parse l).isNone
  let t := "; ".intercalate (ls.drop (ls.length - min ls.length 3))
  if t.length > 300 then (t.drop (t.length - 300)).toString else t

/-- Run git with `argv` in `cwd` at utility class for the fetch of item `id`: its progress goes
to `emit`; Cancel (`cancel id`) ends it and everything it started. -/
def runGit (cwd : FilePath) (argv : Array String) (id : String)
    (emit : String → Nat → IO Unit := fun _ _ => pure ()) : IO Ran := do
  let c ← try
      spawn { cmd := "git", args := argv, cwd := some cwd, env := gitEnv, stdin := .null,
              stdout := .piped, stderr := .piped, qos := .utility }
    catch e => return .failed s!"git could not start: {e}"
  let outT ← drainTask c.stdout?
  let err ← IO.mkRef ""
  let errT ← IO.asTask (prio := .dedicated) do
    let some f := c.stderr? | return ()
    try
      repeat
        let b ← f.readSome
        if b.isEmpty then break
        let s := decodeLossy b
        -- the end of the output is what an error message needs
        err.modify fun e =>
          (if e.length > 4000 then (e.drop (e.length - 2000)).toString else e) ++ s
        if let some (ph, p) := Ideil.UI.Progress.parse s then emit ph p
    finally f.close
  let mut code := none
  repeat
    if let some s ← c.tryWait then
      code := some s
      break
    if ← isCancelled id then
      let kids ← descendants c.pid.toNat
      killAll kids 15
      c.kill 15
      IO.sleep 100
      killAll kids
      c.kill
      discard c.wait
      break
    IO.sleep 20
  discard <| IO.wait outT
  discard <| IO.wait errT
  match code with
  | some s => return .exited s.toNat (errTail (← err.get))
  | none => return .cancelled

/-- Run a git call of a fetch with the guarded arguments of IDEiL's own git calls and the fetch's
guards for `source`: the repository's own filters are read first (configuration only) and
switched off. -/
def guardedGit (repo : FilePath) (source : String) (args : Array String) (id : String)
    (emit : String → Nat → IO Unit := fun _ _ => pure ()) : IO Ran := do
  let filters ← do
    if !(← isDir (repo / ".git")) then pure #[]
    else
      let o? ← Ideil.Project.Git.spawn repo
        (Ideil.Project.Git.baseArgs ++
          #["config", "-z", "--show-scope", "--name-only", "--get-regexp", "^filter\\."])
      pure <| match o? with
        | some o => if o.exitCode == 0 then Ideil.Project.Git.localFilters o.stdout else #[]
        | none => #[]
  let some argv := Ideil.Project.Git.guardedArgs filters args
    | return .failed "a filter of the repository cannot be switched off"
  runGit repo (fetchGuards source ++ argv) id emit

/-- The size of the files under `p` in bytes (a folder the Library just checked out, which holds
no symbolic link: `fetchGuards`). -/
partial def sizeOf (p : FilePath) (depth : Nat := 64) : IO Nat := do
  if depth == 0 then return 0
  let st ← try stat p catch _ => return 0
  if st.kind != .dir then return st.size
  let mut n := 0
  for e in ← (try listDir p catch _ => pure #[]) do
    if e == "." || e == ".." then continue
    n := n + (← sizeOf (p / e) (depth - 1))
  return n

/-- Delete `p` for good without following a symbolic link out of it: an entry whose canonical
path is not its own place under `p` is a link (or under one), and only the link is removed. A
download holds no link (`fetchGuards`), but a folder the user built in may (Lake's packages). -/
partial def removeTree (p : FilePath) : IO Unit := do
  let canon ← Ideil.Project.Trust.canonical p
  let place ← match p.parent, p.fileName with
    | some up, some n => pure ((System.FilePath.mk (← Ideil.Project.Trust.canonical up)) / n)
    | _, _ => pure (System.FilePath.mk canon)
  if canon != place.toString then
    discard <| sysUnlink p.toString  -- `p` itself is a link: only the link goes
    return
  if ← isDir p then
    for e in ← listDir p do
      if e == "." || e == ".." then continue
      let c := p / e
      if (← Ideil.Project.Trust.canonical c) != ((System.FilePath.mk canon) / e).toString then
        discard <| sysUnlink c.toString
      else removeTree c
  remove p

/-- Move `p` to the Trash (`trash`: the `IDEIL_TRASH` value), else delete it with `removeTree`;
`true`: it went to a Trash. -/
def trashOrRemove (trash : Option String) (p : FilePath) : IO Bool := do
  if ← Ideil.Project.Tree.trashAvailableWith trash then
    Ideil.Project.Tree.moveToTrashWith trash p
  else
    removeTree p
    return false

/-- A fresh name for a partial folder of item `id` in `d`. -/
def partialDir (d : FilePath) (id : String) : IO FilePath := do
  return d / s!".{id}.partial-{← monoNanos}"

/-- The message of a git call that did not succeed. -/
def failure (what : String) : Ran → String
  | .exited c e => s!"{what} failed (git exit {c}){if e.isEmpty then "" else s!": {e}"}"
  | .cancelled => "Cancelled"
  | .failed w => w

/-- **Get** (`update = false`) or **Update** of `item` at `ref` into the Library's folder `d`:
`(ok, message, the download)` (see the module docstring); `emit` gets git's progress, `trash` is
the `IDEIL_TRASH` value Update's old copy goes by (`Ideil.Project.Tree.moveToTrashWith`). Nothing
in `d` changes unless the whole fetch succeeded. Update also drops the old copy's trust record:
the new revision is other code, and the user is asked again. -/
def fetchInto (d : FilePath) (item : LibraryItem) (ref : String) (update : Bool)
    (trash : Option String) (emit : String → Nat → IO Unit := fun _ _ => pure ()) :
    IO (Bool × String × Option LibraryInstalled) := do
  let dest := d / item.id
  if !Catalogue.idOk item.id || item.kind != .get || !Catalogue.sourceOk item.source ||
      !Catalogue.refOk ref then
    return (false, s!"{item.title} cannot be fetched: the catalogue's row is not usable", none)
  if !update && (← fileExists dest) then
    return (false, s!"{item.title} is already in the Library ({dest})", none)
  if ← isCancelled item.id then return (false, "Cancelled", none)
  mkdirAll d
  let tmp ← partialDir d item.id
  let done (r : Bool × String × Option LibraryInstalled) : IO _ := do
    unless r.1 do try removeTree tmp catch _ => pure ()
    return r
  -- a repository of IDEiL's own: no template (so no hook), then the one fetch and the checkout
  let r ← runGit d (Ideil.Project.Git.baseArgs ++ #["init", "-q", "--template=", tmp.toString])
    item.id
  unless r matches .exited 0 _ do return ← done (false, failure "git init" r, none)
  if ← isCancelled item.id then return ← done (false, "Cancelled", none)
  let r ← guardedGit tmp item.source (fetchCmd item.source ref) item.id emit
  unless r matches .exited 0 _ do return ← done (false, failure "The download" r, none)
  if ← isCancelled item.id then return ← done (false, "Cancelled", none)
  let r ← guardedGit tmp item.source #["checkout", "-q", "--detach", "FETCH_HEAD"] item.id
  unless r matches .exited 0 _ do return ← done (false, failure "The checkout" r, none)
  if ← isCancelled item.id then return ← done (false, "Cancelled", none)
  let commit ← do
    let o? ← Ideil.Project.Git.spawn tmp (Ideil.Project.Git.baseArgs ++ #["rev-parse", "HEAD"])
    pure ((o?.map (·.stdout.trimAscii.toString)).getD "")
  if !item.commit.isEmpty && !update && commit != item.commit then
    let what := if ref.isEmpty then "default branch" else ref
    return ← done (false, s!"{item.title}: the source's {what} is at {commit.take 12}, the \
      catalogue pins {item.commit.take 12}; nothing was kept", none)
  let toolchain ← try pure (← readFile (tmp / "lean-toolchain")).trimAscii.toString
    catch _ => pure ""
  let bytes ← sizeOf tmp
  let inst : LibraryInstalled := { id := item.id, path := dest.toString, commit, ref, toolchain,
                                   bytes }
  try writeFile (tmp / ".git" / recordName) (recordText inst)
  catch e => return ← done (false, s!"Could not write the Library's record: {e}", none)
  -- only a whole fetch replaces anything; Update's old copy goes to the Trash first, and its
  -- trust record with it
  if update && (← fileExists dest) then
    discard <| (try Ideil.Project.Trust.revoke dest catch _ => pure false)
    let old ← try
        let t ← trashOrRemove trash dest
        pure (some t)
      catch _ => pure none
    if old.isNone then
      return ← done
        (false, s!"Could not move the old copy of {item.title} aside; nothing changed", none)
  try rename tmp dest
  catch e => return ← done (false, s!"Could not put the new copy in place: {e}", none)
  let trust ← Ideil.Project.Trust.levelOf dest
  let what := if update then "Updated" else "Got"
  return (true, s!"{what} {item.title} ({commit.take 7}, {Ideil.UI.Library.sizeText bytes})",
    some { inst with trust })

/-- `fetchInto` the Library's folder of this process; refused when downloads are off. -/
def fetch (item : LibraryItem) (ref : String) (update : Bool)
    (emit : String → Nat → IO Unit := fun _ _ => pure ()) :
    IO (Bool × String × Option LibraryInstalled) := do
  let some d ← dir | return (false, "Downloads are off (IDEIL_LIBRARY=off)", none)
  cancelled.modify (·.filter (· != item.id))
  let r ← try fetchInto d item ref update (← IO.getEnv "IDEIL_TRASH") emit
    catch e => pure (false, s!"{item.title}: {e}", none)
  cancelled.modify (·.filter (· != item.id))
  return r

/-- **Remove** item `id`'s folder `path` from the Library's folder `d`: to the Trash (`trash` as
for `fetchInto`), and the trust record IDEiL wrote for it dropped; `(ok, what happened or why
not)`. Only the item's own folder in `d` is touched. -/
def removeIn (d : FilePath) (trash : Option String) (id : String) (path : FilePath) :
    IO (Bool × String) := do
  if !Catalogue.idOk id || path != d / id then return (false, s!"{path} is not in the Library")
  if !(← fileExists path) then return (true, s!"{id} was not in the Library")
  -- the trust record first, while the folder still exists (its canonical path)
  discard <| (try Ideil.Project.Trust.revoke path catch _ => pure false)
  try
    let t ← trashOrRemove trash path
    return (true, if t then "moved to the Trash" else "deleted")
  catch e => return (false, s!"Could not remove {id}: {e}")

/-- `removeIn` the Library's folder of this process. -/
def remove (id : String) (path : FilePath) : IO (Bool × String) := do
  let some d ← dir | return (false, "Downloads are off (IDEIL_LIBRARY=off)")
  removeIn d (← IO.getEnv "IDEIL_TRASH") id path

end Ideil.Project.Library
