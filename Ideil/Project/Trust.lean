/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.ConfigDir
import Ideil.Project.Setup
import Ideil.Rt.Permit
import Ideil.Rt.TestHooks
import Ideil.UI.TrustPolicy

/-!
# Workspace trust: the store on disk

The trust records (`Ideil.UI.TrustStore`: one canonical real path per line, a record covering
everything below it) live in `IDEIL_HOME/trust`, the settings directory's `trust` file. In the
test build the variable `IDEIL_TRUST` (the `trust` hook, `Ideil.Rt.TestHooks`) overrides it: `off`
switches trust off, an absolute path names another file (the test suites' fixture roots, or an
empty file for the tests of trust itself); see `Ideil.UI.TrustMode.of`. The product reads no such
variable: no variable names a trust file by itself and none switches trust off. Its records are
the `trust` file of the settings folder, wherever that folder is: the variables that move the
whole settings folder (`IDEIL_HOME`, `IDEIL_CONFIG`, `HOME`; `Ideil.Project.ConfigDir`) move the
trust file with it. So a process that sets the environment of a launch can hand IDEiL a settings
folder whose trust file trusts every folder; that process runs as the same user, which is not a
boundary IDEiL defends (`SECURITY.md`, the threat model). Trust is on by default (`onByDefault`):
an unset `IDEIL_TRUST` means the settings directory's `trust` file. When there is no settings
directory (`IDEIL_HOME=off`, no `HOME` or not an absolute one) and `IDEIL_TRUST` is unset,
**Trust** records in memory for this run (`sessionGrants`), and the editor says once that the
trust is kept until it quits. The test suites name their own file (`scripts/home-isolate.sh`).

**The subject of a check** is the directory whose code would run, which is not always the folder
that is open: for the engine and `lake build` it is the Lake workspace's root (`lake setup-file`
and `lake build` elaborate that lakefile), else the loose file itself (`workspaceSubject`); for
git it is the repository's top, the nearest directory at or above the folder with a `.git`
(git reads that configuration, `gitSubject`). A record on a folder below the subject does not
cover it.

The checks read the store on every call (a few hundred bytes), so a record written by another
window counts at once.

**The prompt's subjects** (`subjectsOf`): the trust prompt and banner (`Ideil/UI/RunTrust.lean`)
name the directories above, the Lake root and the repository's top of an opened folder (when it
has them) and the Lake root (else the file) of an active Lean file, and **Trust** records exactly
those (`grant`).

**A remembered Stay restricted** (`rememberRestricted`, `remembered`): the prompt's **Stay
restricted** writes the subjects it named to a second file beside the trust file (`restrictedFile?`:
the trust file's path with `.restricted` appended), in the trust file's form and under the same
rules: canonical real paths only, a path that is not `TrustStore.recordable` never written, the file
read with the same bounded reader (`ConfigDir.read`, `ConfigDir.smallCap`, a regular file and never
through a link). Its records only stop the prompt from opening by itself: one matches exactly its
own path (`TrustStore.remembers`), never a folder inside it, and no trust decision reads the file
(`levelOf` reads the trust file alone), so a tampered file can at most make IDEiL ask again or not
ask, never run anything. **Trust** forgets the choice for what it records. With no settings folder
the choice is kept in memory for this run (`sessionRestricted`), as trust is.
-/

namespace Ideil.Project.Trust

open Ideil.UI

/-- Whether trust is on when `IDEIL_TRUST` is unset: on, so a folder no record covers runs nothing
until the user trusts it (the prompt, `Ideil/UI/RunTrust.lean`). -/
def onByDefault : Bool := true

/-- A mode set by a test main in place of `IDEIL_TRUST` (`none`: the environment decides). -/
initialize override : IO.Ref (Option TrustMode) ← IO.mkRef none

/-- The trust mode of this process: `override`, else the test build's `trust` hook
(`IDEIL_TRUST`), else the settings directory's file. -/
def mode : IO TrustMode := do
  if let some m ← override.get then return m
  return TrustMode.of (← Ideil.Rt.TestHooks.get .trust) (← ConfigDir.dir) onByDefault
    (← Ideil.Rt.TestHooks.trustOffAllowed)

/-- The records made in this run while trust has no store file only because there is no
settings directory (`sessionOnly`); gone when the process ends. -/
initialize sessionGrants : IO.Ref (Array String) ← IO.mkRef #[]

/-- Whether trust is on with no store file because there is no settings directory (`IDEIL_TRUST`
unset or empty): records are then kept in memory for this run (`sessionGrants`). Any other value
of `IDEIL_TRUST` that names no file fails closed, with no records. -/
def sessionOnly (m : TrustMode) : IO Bool := do
  if m != .store none || (← override.get).isSome then return false
  return ((← Ideil.Rt.TestHooks.get .trust).getD "").isEmpty && (← ConfigDir.dir).isNone

/-- The remembered **Stay restricted** records made in this run while there is no settings
directory (`sessionOnly`); gone when the process ends. -/
initialize sessionRestricted : IO.Ref (Array String) ← IO.mkRef #[]

/-- What is used in place of a trust store that cannot be read (`ConfigDir.readText?`'s note). -/
def unreadNote : String := "no folder is trusted until it can be read"

/-- The records of `m` (none when trust is off, there is no file, or it cannot be read, which is
said once on the message line; this run's `sessionGrants` when `sessionOnly`). -/
def entries (m : TrustMode) : IO (Array String) := do
  match m with
  | .store (some f) =>
    return ((← ConfigDir.readText? f ConfigDir.smallCap unreadNote).map TrustStore.parse).getD #[]
  | _ => if ← sessionOnly m then sessionGrants.get else return #[]

/-- The canonical spelling of `p`: absolute, symbolic links resolved (`realpath(3)`), so
`/tmp/x` and `/private/tmp/x` are one path. A path that does not exist yet (a new file not saved)
is its nearest existing ancestor's canonical spelling followed by the rest, so a record of a folder
covers a new file in it whichever spelling opened it. -/
def canonical (p : System.FilePath) : IO String := ConfigDir.canonicalPath p

/-- The trust of path `p` (a folder or a file), from the store. -/
def levelOf (p : System.FilePath) : IO Trust := do
  let m ← mode
  if m == .off then return .unchecked
  return TrustStore.decide m (← entries m) (← canonical p)

/-- Whether `path`, by its real path, lies in the `src/` folder of a toolchain IDEiL itself
resolves: one installed under elan's home (`Ideil.Rt.elanHome?`, `toolchains/<name>/src/`) or
IDEiL's own (`Ideil.Rt.findSysroot`, `src/`). Such a file is a toolchain's own source, opened
read-only by Go to Definition; a path that cannot be resolved is not one. -/
def toolchainSource (path : System.FilePath) : IO Bool := do
  let real (p : System.FilePath) : IO (Option String) := ConfigDir.realPath? p.toString
  let some f ← real path | return false
  let under (dir : String) : Bool := f.startsWith (dir ++ "/")
  if let some h ← Ideil.Rt.elanHome? then
    if let some tcs ← real (h / "toolchains") then
      if under tcs then
        -- `<toolchains>/<name>/src/…`
        match ((f.drop (tcs.length + 1)).toString.splitOn "/") with
        | _ :: "src" :: _ :: _ => return true
        | _ => pure ()
  if let .ok root ← Ideil.Rt.findSysroot then
    if let some src ← real (root / "src") then
      if under src then return true
  return false

/-- The directory whose code an elaboration or a build of `path` runs: its Lake workspace's root
(`engineWorkspace?`, without looking up its toolchain), else `path` itself (a loose file). -/
def workspaceSubject (path : System.FilePath) : IO System.FilePath := do
  match ← (try engineWorkspace? path (toolchain := false) catch _ => pure none) with
  | some ws => return ws.root
  | none => return path

/-- The directory whose configuration git reads in `root`: the nearest one at or above `root`'s
real path (`canonical`: git finds the repository from the physical folder, so through a link it
walks the target's parents, not the link's) with a `.git` (a directory, or a file for a worktree or
submodule), else that real path. Every folder from that real path up to `/` is looked at (one per
component of the path, however deep), so the answer is that real path only when no folder above
it has a `.git`. -/
def gitSubject (root : System.FilePath) : IO System.FilePath := do
  let abs := System.FilePath.mk (← canonical root)
  let mut d := abs
  -- a canonical path has finitely many components: the walk reaches `/` before the bound
  for _ in [0:abs.components.length + 1] do
    if ← (d / ".git").pathExists then return d
    match d.parent with
    | some p => if p == d then break else d := p
    | none => break
  return abs

/-- The trust for elaborating or building `path` (`workspaceSubject`). -/
def forWorkspace (path : System.FilePath) : IO Trust := do
  if (← mode) == .off then return .unchecked
  levelOf (← workspaceSubject path)

/-- The trust for git in `root` (`gitSubject`). -/
def forGit (root : System.FilePath) : IO Trust := do
  if (← mode) == .off then return .unchecked
  levelOf (← gitSubject root)

/-- The effect a permit of kind `e` allows (`Ideil.Rt.Permit.For`). -/
def effectOf : Ideil.Rt.Permit.For → Effect
  | .engine => .engine
  | .lake => .lake
  | .git => .git
  | .blueprint => .blueprint

/-- The name of each effect's gate as the test build's `trustHole` hook spells it (`""`: an
effect that runs none of a folder's code has no gate). -/
def gateName : Effect → String
  | .engine => "engine"
  | .lake => "lake"
  | .git => "git"
  | .blueprint | .site => "blueprint"
  | .inProcess | .tool | .terminal => ""

/-- Whether trust `t` lets effect `e` run, as every check that decides about a start asks it:
`Trust.permits`, or, in the test build only, the `trustHole` hook naming `e`'s gate (the trust
suites open one gate at a time to show that their detectors fire; the product reads no hook). -/
def lets (t : Trust) (e : Effect) : IO Bool := do
  if t.permits e then return true
  let g := gateName e
  if g.isEmpty then return false
  Ideil.Rt.TestHooks.holeOpen g

/-- The process's trust decision (`Ideil.Rt.Permit.Decider`): `e` at `path` is allowed when the
trust of its subject permits the effect (`forGit` for git, `forWorkspace` for the rest); the
refusal otherwise. Asked at every start of a process that runs a folder's code and before any of
its code is loaded, through `Ideil.Rt.Permit.ask`. -/
def decide (e : Ideil.Rt.Permit.For) (path : System.FilePath) : IO (Except String String) := do
  let t ← match e with
    | .git => forGit path
    | _ => forWorkspace path
  if ← lets t (effectOf e) then return .ok path.toString
  return .error (Trust.refusal (effectOf e))

/-- The one installation of the process's trust decision, as the program starts
(`Ideil.Rt.Permit.installTrustDecision` refuses a second one). -/
initialize Ideil.Rt.Permit.installTrustDecision decide

/-- The nearest directory at or above `root` with a `.git` (a directory, or a file for a worktree
or submodule); `none` when there is none. -/
def gitTop? (root : System.FilePath) : IO (Option System.FilePath) := do
  let top ← gitSubject root
  return if ← (top / ".git").pathExists then some top else none

/-- The records that cover path `p` (its own record, or a folder above it), in the store's order;
none when trust is off. -/
def recordsFor (p : System.FilePath) : IO (Array String) := do
  let m ← mode
  if m == .off then return #[]
  let c ← canonical p
  return (← entries m).filter (TrustStore.coversOne · c)

/-- The trust store file in use; `none` when trust is off or there is no file. -/
def file? : IO (Option System.FilePath) := do
  match ← mode with
  | .store (some f) => return some f
  | _ => return none

/-- The file of the remembered **Stay restricted** records: the trust file's path with
`.restricted` appended; `none` when trust is off or there is no trust file. -/
def restrictedFile? : IO (Option System.FilePath) := do
  return (← file?).map fun f => System.FilePath.mk (f.toString ++ ".restricted")

/-- Whether `f` is the trust file itself under another name (a link to it): it is then neither read
nor written as the remembered records, so a link cannot make a grant erase its own record. -/
def sameAsTrustFile (f : System.FilePath) : IO Bool := do
  let some t ← file? | return false
  match ← ConfigDir.realPath? f.toString, ← ConfigDir.realPath? t.toString with
  | some a, some b => return a == b
  | _, _ => return false

/-- The remembered **Stay restricted** records (none when trust is off or there is no file, or it
cannot be read; this run's `sessionRestricted` when `sessionOnly`). -/
def restrictedEntries : IO (Array String) := do
  match ← restrictedFile? with
  | some f =>
    if ← sameAsTrustFile f then return #[]
    return ((← ConfigDir.readText? f ConfigDir.smallCap
      "IDEiL asks again about the folders it was told to keep restricted").map
      TrustStore.parse).getD #[]
  | none => if ← sessionOnly (← mode) then sessionRestricted.get else return #[]

/-- Whether **Stay restricted** is remembered for exactly `p` (by its canonical path:
`TrustStore.remembers`, never a folder above it). -/
def remembered (p : System.FilePath) : IO Bool := do
  if (← mode) == .off then return false
  return TrustStore.remembers (← restrictedEntries) (← canonical p)

/-- Edit the remembered records' text with `f` (the canonical path of `p` given); `false` when there
is no file for them, it cannot be read (kept as it is) or written, or `p` is not recordable. -/
private def editRestricted (p : System.FilePath) (f : String → String → String)
    (session : Array String → String → Array String) : IO Bool := do
  let c ← canonical p
  unless TrustStore.recordable c do return false
  let some file ← restrictedFile? | do
    if !(← sessionOnly (← mode)) then return false
    sessionRestricted.modify (session · (TrustStore.dropSlashes c))
    return true
  if ← sameAsTrustFile file then return false
  let text ← match ← ConfigDir.read file ConfigDir.smallCap with
    | .ok t => pure t
    | .absent => pure ""
    | .refused _ | .notText _ => return false
  ConfigDir.writeText file (f text c)

/-- Remember **Stay restricted** for `p`, by its canonical path (`editRestricted`); nothing to do
(`true`) when `p` is no longer restricted (trusted meanwhile, from another window). -/
def rememberRestricted (p : System.FilePath) : IO Bool := do
  if (← levelOf p) != .restricted then return true
  editRestricted p TrustStore.add fun rs c => if rs.contains c then rs else rs.push c

/-- Forget the remembered **Stay restricted** of exactly `p`; `true` when there was none. -/
def forgetRestricted (p : System.FilePath) : IO Bool := do
  if !(← remembered p) then return true
  editRestricted p TrustStore.remove fun rs c => rs.filter (· != c)

/-- Record `p` (a folder or a loose file) as trusted, by its canonical path (in `sessionGrants`
when `sessionOnly`); `false` when there is no store file, it cannot be read (it is kept as it is),
it could not be written, or the path cannot be recorded as itself (`TrustStore.recordable`: a line
break, a control character or a blank at an edge in it). -/
def grant (p : System.FilePath) : IO Bool := do
  unless TrustStore.recordable (← canonical p) do return false
  let some f ← file? | do
    if !(← sessionOnly (← mode)) then return false
    let c := TrustStore.dropSlashes (← canonical p)
    sessionGrants.modify fun gs => if gs.contains c then gs else gs.push c
    discard <| forgetRestricted p
    return true
  let text ← match ← ConfigDir.read f ConfigDir.smallCap with
    | .ok t => pure t
    | .absent => pure ""
    | .refused _ | .notText _ => return false
  let ok ← ConfigDir.writeText f (TrustStore.add text (← canonical p))
  -- trusting a folder forgets a remembered Stay restricted for it
  if ok then discard <| forgetRestricted p
  return ok

/-- Remove the record of exactly `p` (records above or below it stay), and a remembered **Stay
restricted** of it; `false` when there is no store file, it cannot be read (it is kept as it is)
or it could not be written. -/
def revoke (p : System.FilePath) : IO Bool := do
  let some f ← file? | do
    if !(← sessionOnly (← mode)) then return false
    let c := TrustStore.dropSlashes (← canonical p)
    sessionGrants.modify (·.filter (· != c))
    return true
  let text ← match ← ConfigDir.read f ConfigDir.smallCap with
    | .ok t => pure t
    | .absent => return true
    | .refused _ | .notText _ => return false
  let ok ← ConfigDir.writeText f (TrustStore.remove text (← canonical p))
  -- a stale remembered choice would keep the next session from asking
  if ok then discard <| forgetRestricted p
  return ok

/-- The subjects of a trust check of `path` (`AppJob.checkTrust`): for a workspace root
(`file = false`) its Lake workspace's root and its repository's top, each when there is one; for
a file its Lake workspace's root, else the file itself; none for a toolchain's own source
(`toolchainSource`). One subject per canonical path (a Lake
root that is also the repository's top is named once, as the Lake project), each with its level
(`levelOf`), the records that cover it (`recordsFor`) and, when restricted, whether **Stay
restricted** is remembered for it (`remembered`). -/
def subjectsOf (path : System.FilePath) (file : Bool) : IO (Array TrustSubject) := do
  -- an installed toolchain's own sources (Go to Definition into `Init`, `Lean`, `Std`, `Lake`)
  -- open read-only with no engine: nothing of theirs runs, so nothing is asked
  if file then
    if ← toolchainSource path then return #[]
  let lake? ← (try engineWorkspace? path (toolchain := false) catch _ => pure none)
  let mut cands : Array (System.FilePath × TrustSubjectKind) := #[]
  match lake? with
  | some ws => cands := cands.push (ws.root, .lakeRoot)
  | none => if file then cands := cands.push (path, .file)
  unless file do
    if let some top ← gitTop? path then cands := cands.push (top, .gitTop)
  let mut out : Array TrustSubject := #[]
  for (p, kind) in cands do
    let c ← canonical p
    unless out.any (·.path == c) do
      let level ← levelOf p
      let kept ← if level == .restricted then remembered p else pure false
      out := out.push { path := c, kind, level, records := ← recordsFor p, remembered := kept }
  return out

end Ideil.Project.Trust
