/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Time
import Ideil.Core.Invisible
import Ideil.Project.CacheDir
import Ideil.Project.Docs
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
(`Ideil.Rt.IO.removeAll`).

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
  return dirFor (← IO.getEnv "IDEIL_LIBRARY") (← IO.getEnv "IDEIL_CONFIG") (← homeDir?)
    (← IO.getEnv "XDG_CACHE_HOME") System.Platform.isOSX (← IO.getEnv "IDEIL_HOME")

/-- Why downloads are off when `dir` is `none`: `IDEIL_LIBRARY=off` (or the test executables'
`disabled`), else that there is no settings folder (`ConfigDir.noDirWhy`). -/
def offWhy : IO String := do
  if (← disabled.get) || (← IO.getEnv "IDEIL_LIBRARY") == some "off" then return "IDEIL_LIBRARY=off"
  match ← ConfigDir.noDirWhy with
  | some w => return s!"no settings folder: {w}"
  | none => return "IDEIL_LIBRARY=off"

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

/-- Whether `v` may be a value of the Library's record: at most 256 characters, its own trimmed
form (so it reads back as written), no control character (C0, DEL, C1: no line break, so a value
cannot add a line) and no bidirectional or invisible character
(`Ideil.Core.Invisible.isFlagged`). -/
def recordValueOk (v : String) : Bool :=
  v.length ≤ 256 && v.trimAscii.toString == v &&
    v.all fun c => 0x20 ≤ c.toNat && !(0x7f ≤ c.toNat && c.toNat ≤ 0x9f) &&
      !Ideil.Core.Invisible.isFlagged c

/-- Whether `c` is a commit as the record keeps it: 40 lowercase hexadecimal digits. -/
def commitOk (c : String) : Bool :=
  c.length == 40 && c.all fun ch => ch.isDigit || ('a' ≤ ch && ch ≤ 'f')

/-- The record's values of the download `i` that keep their rules, the others emptied: the commit
`commitOk`, the ref `Catalogue.refOk`, every value `recordValueOk`. What the record holds and what
the page shows go through it, when the record is written and when it is read. -/
def recordSafe (i : LibraryInstalled) : LibraryInstalled :=
  let keep (v : String) (ok : Bool) := if ok && recordValueOk v then v else ""
  { i with commit := keep i.commit (commitOk i.commit), ref := keep i.ref (Catalogue.refOk i.ref),
           toolchain := keep i.toolchain true }

/-- The record of a download: `key = value` lines (`id`, `commit`, `ref`, `toolchain`, `bytes`),
each value within its rule (`recordSafe`; an id that is not `Catalogue.idOk` is written empty), so
the text has exactly these five lines. -/
def recordText (i : LibraryInstalled) : String :=
  let i := recordSafe i
  Ideil.Core.KeyValue.render
    #[s!"id = {if Catalogue.idOk i.id then i.id else ""}", s!"commit = {i.commit}",
      s!"ref = {i.ref}", s!"toolchain = {i.toolchain}", s!"bytes = {i.bytes}"]

/-- The download of item `id` in folder `path` from its record's text. The first line of a key
counts and a later line with the same key is ignored, so a line added after IDEiL's own cannot
change what it says; a value that breaks its rule is read as empty (`recordSafe`), a size of more
than 20 digits as 0. -/
def parseRecord (id path text : String) : LibraryInstalled := Id.run do
  let mut i : LibraryInstalled := { id, path }
  let mut seen : Array String := #[]
  for l in Ideil.Core.KeyValue.lines text do
    let some (k, v) := Ideil.Core.KeyValue.splitKV? l.trimAscii.toString | continue
    if seen.contains k then continue
    seen := seen.push k
    match k with
    | "commit" => i := { i with commit := v }
    | "ref" => i := { i with ref := v }
    | "toolchain" => i := { i with toolchain := v }
    | "bytes" => i := { i with bytes := if v.length ≤ 20 then v.toNat?.getD 0 else 0 }
    | _ => pure ()
  return recordSafe i

/-- The downloads in folder `d` among `items` (an item's folder with a record), with their
folders' trust, and one line for each record that is there but cannot be read (not a regular file,
larger than a control file, a read error): such a download is listed with an empty record, and the
line says why, so that it is never shown without a word. -/
def installedScan (d : FilePath) (items : Array LibraryItem) :
    IO (Array LibraryInstalled × Array String) := do
  let mut out := #[]
  let mut errs := #[]
  for it in items do
    if it.kind != .get then continue
    let p := d / it.id
    let rec_ := p / ".git" / recordName
    -- IDEiL's own small file, read as a control file: bounded, never through a link
    let text ← match ← (try readControl rec_ catch e => pure (.refused (toString e))) with
      | .absent => continue
      | .ok b => pure (decodeLossy b)
      | .refused why =>
        errs := errs.push s!"the record of {it.id} could not be read: {why}"
        pure ""
    let i := parseRecord it.id p.toString text
    out := out.push { i with trust := ← Ideil.Project.Trust.levelOf p }
  return (out, errs)

/-- The downloads in folder `d` among `items` (`installedScan` without its lines). -/
def installedIn (d : FilePath) (items : Array LibraryItem) : IO (Array LibraryInstalled) :=
  return (← installedScan d items).1

/-! ## Partial folders -/

/-- The item id of a partial folder's name, `.<id>.partial-<digits>` (`partialDir`), with `id` a
catalogue id (`Catalogue.idOk`, which has no `.`); `none` for every other name. -/
def partialId? (n : String) : Option String :=
  if !n.startsWith "." then none else
  match ((n.drop 1).toString.splitOn ".partial-") with
  | [id, ds] => if Catalogue.idOk id && !ds.isEmpty && ds.all Char.isDigit then some id else none
  | _ => none

/-- A fresh name for a partial folder of item `id` in `d`. -/
def partialDir (d : FilePath) (id : String) : IO FilePath := do
  return d / s!".{id}.partial-{← monoNanos}"

/-- The file in a partial folder's `.git` that names the process fetching into it (its pid). -/
def ownerName : String := "ideil-library-owner"

/-- This process's id (`getpid(2)`, which the C shim does not have; the runtime's call returns at
once). -/
def selfPid : IO Nat := return (← IO.Process.getPID).toNat

/-- The partial folders of this process's running fetches, with their items' ids. -/
initialize running : IO.Ref (Array (String × FilePath)) ← IO.mkRef #[]

/-- How long a partial folder that names no process may be left alone, in seconds: a fetch names
itself right after `git init` made the folder. -/
def unnamedGraceS : Nat := 60

/-- Whether the partial folder `p` belongs to a fetch that is still running: one of this process
(`running`), or the living process its owner file names (another IDEiL using the same folder); a
folder that names no process counts as running while it is younger than `unnamedGraceS`. -/
def partialOwned (p : FilePath) : IO Bool := do
  if (← running.get).any (·.2 == p) then return true
  let text ← try readControlText (p / ".git" / ownerName) catch _ => pure ""
  match text.trimAscii.toString.toNat? with
  | some pid =>
    if pid == (← selfPid) then return false  -- ours, and not running: left over
    -- kill(pid, 0) fails when no such process exists
    (do discard <| sysKill pid.toUInt64 0; pure true) <|> pure false
  | none =>
    let some (secs, _) ← mtime? p | return false
    let now := (← Std.Time.Timestamp.now).toSecondsSinceUnixEpoch.val.toNat
    return secs + unnamedGraceS > now

/-- Remove the partial folders in the Library's folder `d` that no running fetch owns
(`partialOwned`): a fetch that never returned (IDEiL quit or crashed during the download) leaves
one. Only names of exactly `partialId?`'s pattern directly in `d` are touched, each a real folder
(by `lstat`: a symbolic link is never followed), removed by `Ideil.Rt.IO.removeAll`, which never
follows a link out of it. The names removed; errors are ignored. -/
def sweepPartials (d : FilePath) : IO (Array String) := do
  let mut gone := #[]
  for n in ← (try listDir d catch _ => pure #[]) do
    if (partialId? n).isNone then continue
    let p := d / n
    let some st ← (try some <$> lstat p catch _ => pure none) | continue
    if st.kind != .dir then continue
    if ← partialOwned p then continue
    try removeAll p; gone := gone.push n catch _ => pure ()
  return gone

/-- The downloads in folder `d` among `items` and the records that could not be read
(`installedScan`), after the partial folders that no running fetch owns are removed
(`sweepPartials`): what a scan of the page reads. -/
def scanDir (d : FilePath) (items : Array LibraryItem) :
    IO (Array LibraryInstalled × Array String) := do
  discard <| sweepPartials d
  installedScan d items

/-- The message of a catalogue that is there but cannot be read (not UTF-8, a read error); the
error names the file. -/
def unreadableCatalogue (e : IO.Error) : String :=
  s!"The Library catalogue could not be read: {e}"

/-- What the page shows: the catalogue, the downloads, the folder and IDEiL's Lean version. A
catalogue that is missing or cannot be read is an error the page shows (`errors`), as a bad row
is; it never reads as an empty catalogue. -/
def scan : IO LibraryScan := do
  let lean := Lean.versionStringCore
  let d? ← dir
  let why ← if d?.isSome then pure "IDEIL_LIBRARY=off" else offWhy
  let base : LibraryScan := { dir := (d?.map (·.toString)).getD "", lean, offWhy := why }
  let some f ← locateCatalogue
    | return { base with errors := #["No Library catalogue in this build of IDEiL"] }
  let read : IO (Except IO.Error String) := try .ok <$> readFile f catch e => pure (.error e)
  let text ← match ← read with
    | .ok t => pure t
    | .error e => return { base with errors := #[unreadableCatalogue e], catalogue := f.toString }
  let (items, errors) := Catalogue.parse text
  let (installed, folderErrors) ← match d? with
    | some d => scanDir d items
    | none => pure (#[], #[])
  let books := (← Ideil.Project.Docs.servedBooks).toArray
  return { base with items, errors, folderErrors, installed, catalogue := f.toString, books }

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

/-- The environment of the Library's git calls: no prompt for a password, git's own words, and
none of the variables that would point a call at another repository or configuration
(`Git.envCleared`). -/
def gitEnv : Array (String × Option String) :=
  Git.envCleared.map (·, none) ++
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
      spawnUngated { cmd := "git", args := argv, cwd := some cwd, env := gitEnv, stdin := .null,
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
      -- git and everything under it, also a child it starts meanwhile (an alias, a helper)
      killTree c.pid.toNat
      discard c.wait
      break
    IO.sleep 20
  discard <| IO.wait outT
  discard <| IO.wait errT
  match code with
  | some s => return .exited s.toNat (errTail (← err.get))
  | none => return .cancelled

/-- A short git call in a repository of IDEiL's own Library folder (never a folder the user
opened: no workspace trust applies), with the environment of every git call
(`Ideil.Project.Git.callEnv`); `none` when it could not start or took more than 5 s. -/
def ownGit (repo : FilePath) (argv : Array String) : IO (Option Output) := do
  let a : SpawnArgs :=
    { cmd := "git", args := argv, cwd := some repo, env := Ideil.Project.Git.callEnv }
  try runUngated a (timeoutMs? := some 5000) catch _ => pure none

/-- Run a git call of a fetch with the guarded arguments of IDEiL's own git calls and the fetch's
guards for `source`: the repository's own filters are read first (configuration only) and
switched off, by the one rule of IDEiL's own git calls (`Ideil.Project.Git.guardedArgv`): when the
read fails, no call is made. -/
def guardedGit (repo : FilePath) (source : String) (args : Array String) (id : String)
    (emit : String → Nat → IO Unit := fun _ _ => pure ()) : IO Ran := do
  let read (a : Array String) : IO (Option (Nat × String)) := do
    return (← ownGit repo a).map fun o => (o.exitCode.toNat, o.stdout)
  let some argv ← Ideil.Project.Git.guardedArgv read args
    | return .failed "the repository's filters could not be read or switched off; git did not run"
  runGit repo (fetchGuards source ++ argv) id emit

/-- The size of the files under `p` in bytes, at most `depth` levels deep. A symbolic link counts
nothing and is not followed (a download holds none, `fetchGuards`, but a folder the user built in
may). -/
def sizeOf (p : FilePath) (depth : Nat := 64) : IO Nat := do
  match depth with
  | 0 => return 0
  | d + 1 =>
    let st ← try lstat p catch _ => return 0
    if st.kind == .link then return 0
    if st.kind != .dir then return st.size
    let mut n := 0
    for e in ← (try listDir p catch _ => pure #[]) do
      if e == "." || e == ".." then continue
      n := n + (← sizeOf (p / e) d)
    return n
termination_by structural depth

/-- Move `p` to the Trash (`trash`: the `IDEIL_TRASH` value), else delete it with
`Ideil.Rt.IO.removeAll` (which never follows a symbolic link out of it);
`true`: it went to a Trash. -/
def trashOrRemove (trash : Option String) (p : FilePath) : IO Bool := do
  if ← Ideil.Project.Tree.trashAvailableWith trash then
    Ideil.Project.Tree.moveToTrashWith trash p
  else
    removeAll p
    return false

/-- The message of a git call that did not succeed. -/
def failure (what : String) : Ran → String
  | .exited c e => s!"{what} failed (git exit {c}){if e.isEmpty then "" else s!": {e}"}"
  | .cancelled => "Cancelled"
  | .failed w => w

/-- Whether the trust store holds a record of exactly `p` (not one of a folder above it, which the
user made and which covers what is below it). -/
def trustRecorded (p : FilePath) : IO Bool := do
  let c := Ideil.UI.TrustStore.dropSlashes (← Ideil.Project.Trust.canonical p)
  return (← Ideil.Project.Trust.recordsFor p).any (Ideil.UI.TrustStore.dropSlashes · == c)

/-- **Get** (`update = false`) or **Update** of `item` at `ref` into the Library's folder `d`:
`(ok, message, the download)` (see the module docstring); `emit` gets git's progress, `trash` is
the `IDEIL_TRASH` value Update's old copy goes by (`Ideil.Project.Tree.moveToTrashWith`).

The fetch works in a partial folder (`partialDir`), named in `running` while it runs and naming
this process in its `.git` (`ownerName`), so no sweep removes it (`sweepPartials`, also run here
first). Nothing in `d` changes unless the whole fetch succeeded, except the partial folder while
the fetch runs: a refused, cancelled or failed fetch removes it, and one that never returns (IDEiL
quit or crashed) leaves it to the next sweep (Quit cancels a running fetch first: `stopAll`). For
Update the old copy goes aside first (to the Trash, or deleted when there is none), and only once
it has gone is its trust record dropped: the new revision is other code, and the user is asked
again. -/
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
  discard <| sweepPartials d
  let tmp ← partialDir d item.id
  running.modify (·.push (item.id, tmp))
  try fetchIn d item ref update trash emit dest tmp
  finally
    running.modify (·.filter (·.2 != tmp))
where
  /-- `fetchInto`'s work in the partial folder `tmp`, for the item's folder `dest`. -/
  fetchIn (d : FilePath) (item : LibraryItem) (ref : String) (update : Bool)
      (trash : Option String) (emit : String → Nat → IO Unit) (dest tmp : FilePath) :
      IO (Bool × String × Option LibraryInstalled) := do
    let done (r : Bool × String × Option LibraryInstalled) : IO _ := do
      unless r.1 do try removeAll tmp catch _ => pure ()
      return r
    -- a repository of IDEiL's own: no template (so no hook), then the one fetch and the checkout
    let r ← runGit d (Ideil.Project.Git.baseArgs ++ #["init", "-q", "--template=", tmp.toString])
      item.id
    unless r matches .exited 0 _ do return ← done (false, failure "git init" r, none)
    -- the fetch names its process in the partial folder (`partialOwned`)
    try writeFile (tmp / ".git" / ownerName) s!"{← selfPid}\n" catch _ => pure ()
    if ← isCancelled item.id then return ← done (false, "Cancelled", none)
    let r ← guardedGit tmp item.source (fetchCmd item.source ref) item.id emit
    unless r matches .exited 0 _ do return ← done (false, failure "The download" r, none)
    if ← isCancelled item.id then return ← done (false, "Cancelled", none)
    let r ← guardedGit tmp item.source #["checkout", "-q", "--detach", "FETCH_HEAD"] item.id
    unless r matches .exited 0 _ do return ← done (false, failure "The checkout" r, none)
    if ← isCancelled item.id then return ← done (false, "Cancelled", none)
    let commit ← do
      let o? ← ownGit tmp (Ideil.Project.Git.baseArgs ++ #["rev-parse", "HEAD"])
      pure ((o?.map (·.stdout.trimAscii.toString)).getD "")
    if !item.commit.isEmpty && !update && commit != item.commit then
      let what := if ref.isEmpty then "default branch" else ref
      return ← done (false, s!"{item.title}: the source's {what} is at {commit.take 12}, the \
        catalogue pins {item.commit.take 12}; nothing was kept", none)
    -- the repository's own file: bounded, never through a link, its first line only
    let toolchain ← try
        pure (((← readControlText (tmp / "lean-toolchain")).splitOn "\n").headD "").trimAscii
      catch _ => pure ""
    let bytes ← sizeOf tmp
    let inst := recordSafe
      { id := item.id, path := dest.toString, commit, ref, toolchain := toolchain.toString, bytes }
    try writeFile (tmp / ".git" / recordName) (recordText inst)
    catch e => return ← done (false, s!"Could not write the Library's record: {e}", none)
    try writeFile (tmp / ".git" / ownerName) "" catch _ => pure ()
    -- only a whole fetch replaces anything; Update's old copy goes aside first, then its trust
    -- record is dropped
    let mut old := ""
    if update && (← fileExists dest) then
      let toTrash ← Ideil.Project.Tree.trashAvailableWith trash
      try discard <| trashOrRemove trash dest
      catch e =>
        return ← done (false, if toTrash then
            s!"Could not move the old copy of {item.title} to the Trash: {e}; nothing changed"
          else s!"Could not delete the old copy of {item.title}: {e}; the new copy was not put \
            in place", none)
      old := if toTrash then "the old copy is in the Trash" else "the old copy was deleted"
      discard <| (try Ideil.Project.Trust.revoke dest catch _ => pure false)
      if ← trustRecorded dest then
        return ← done (false, s!"{old}, but IDEiL could not forget that you trusted it, so the \
          new copy of {item.title} was not put in place", none)
    -- in one step, and only while nothing is at `dest` (a folder made there meanwhile is kept)
    try renameExclusive tmp dest
    catch e =>
      return ← done (false, s!"Could not put the new copy of {item.title} in place: {e}\
        {if old.isEmpty then "" else s!"; {old}"}", none)
    let trust ← Ideil.Project.Trust.levelOf dest
    let what := if update then "Updated" else "Got"
    return (true, s!"{what} {item.title} ({commit.take 7}, {Ideil.UI.Library.sizeText bytes})",
      some { inst with trust })

/-- `fetchInto` the Library's folder of this process; refused when downloads are off. -/
def fetch (item : LibraryItem) (ref : String) (update : Bool)
    (emit : String → Nat → IO Unit := fun _ _ => pure ()) :
    IO (Bool × String × Option LibraryInstalled) := do
  let some d ← dir | return (false, s!"Downloads are off ({← offWhy})", none)
  cancelled.modify (·.filter (· != item.id))
  let r ← try fetchInto d item ref update (← IO.getEnv "IDEIL_TRASH") emit
    catch e => pure (false, s!"{item.title}: {e}", none)
  cancelled.modify (·.filter (· != item.id))
  return r

/-- **Remove** item `id`'s folder `path` from the Library's folder `d`: to the Trash (`trash` as
for `fetchInto`; deleted for good when there is none), and once it has gone, the trust record IDEiL
wrote for it dropped; `(ok, what happened or why not)`. When the folder could not be moved or
deleted, its trust record stays. Only the item's own folder in `d` is touched. -/
def removeIn (d : FilePath) (trash : Option String) (id : String) (path : FilePath) :
    IO (Bool × String) := do
  if !Catalogue.idOk id || path != d / id then return (false, s!"{path} is not in the Library")
  if !(← fileExists path) then return (true, s!"{id} was not in the Library")
  let t ← try trashOrRemove trash path
    catch e => return (false, s!"Could not remove {id}: {e}")
  let what := if t then "moved to the Trash" else "deleted"
  -- the trust record of the folder's path (canonical: its parent's real path and its name)
  discard <| (try Ideil.Project.Trust.revoke path catch _ => pure false)
  if ← trustRecorded path then
    return (true, s!"{what}; IDEiL could not forget that you trusted it")
  return (true, what)

/-- At quit: cancel every running fetch of this process (each ends git and everything it started,
`runGit`) and wait, at most `ms` milliseconds, until they have ended and removed their partial
folders. A fetch still running then is left to the next sweep (`sweepPartials`). -/
def stopAll (ms : Nat := 5000) : IO Unit := do
  let rs ← running.get
  if rs.isEmpty then return
  for (id, _) in rs do cancel id
  let deadline := (← IO.monoMsNow) + ms
  while !(← running.get).isEmpty && (← IO.monoMsNow) < deadline do IO.sleep 20

/-- `removeIn` the Library's folder of this process. -/
def remove (id : String) (path : FilePath) : IO (Bool × String) := do
  let some d ← dir | return (false, s!"Downloads are off ({← offWhy})")
  removeIn d (← IO.getEnv "IDEIL_TRASH") id path

end Ideil.Project.Library
