/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Ideil.Rt.Permit
import Ideil.UI.Git

/-!
# Git: the process side

Every call runs `git` through `Ideil.Rt.IO.run` in the tree root (`cwd := root`) with a 5 s
timeout, on a job thread (`App.runCmd`), never on the UI thread. `GIT_OPTIONAL_LOCKS=0` keeps
`status` from taking the index lock (a user's own `git` in the terminal panel is not blocked).
`git` missing or not a repository → `none`; a missing `git` also sets `missing`, and the reducer
turns git off for the session (one quiet disable, no message storm). Paths are passed relative to
the root, so `/tmp` vs `/private/tmp` (macOS) never matters.

Paths are pathspecs to git only literally (`GIT_LITERAL_PATHSPECS=1` for every call): a file
named `*.lean`, `a?.lean` or `:(glob)x` names that file alone, never other files (the gutter, and
the user's commit, add and unstage of one file). The git variables of the environment IDEiL was
started from that would point a call at another repository, index, object store or configuration,
or start another diff program (`envCleared`: `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`,
`GIT_CONFIG_PARAMETERS`, `GIT_EXTERNAL_DIFF`…), are removed for every call: the repository is the
folder's own.

## What a repository's own configuration may not start

A folder can arrive with its own `.git/config` (an archive, a shared drive, a copied folder), and
that file can name programs for git to run. What IDEiL starts on its own — `status`, `rev-parse`,
`diff` and `show` for the tree marks and the gutter, without any user action — runs none of them:

* every call gets `-c core.fsmonitor=false` (no file system monitor program or daemon);
* `diff` and `show` get `--no-textconv` (and `diff` keeps `--no-ext-diff`): no diff driver program;
* `status` gets `--ignore-submodules=dirty`, so git starts no `status` inside a submodule, whose
  own configuration is not looked at, except in a folder the user trusted (`fullSubmodules`,
  `Ideil.UI.Trust.fullSubmodules`), where a submodule's own changes are marked too;
* every filter driver that the repository's configuration (scope `local` or `worktree`) defines
  is switched off for the call (`-c filter.<name>.clean=` and the same for `smudge`, `process`,
  and `required=false`): its names come from `git config --show-scope --name-only --get-regexp`,
  which only reads configuration. A name that `-c` cannot carry (one with `=` or a control
  character) means the call is not made at all.

Filters defined in the user's own (global or system) configuration, such as a large-file
extension's, are left alone. The user's own commands (`run`: commit, stash, add, reset) get the
first item only, run the repository's hooks, and are refused in a repository whose own
configuration defines a filter driver (`filtersRefusal`). `guardedArgs` and `localFilters` are
pure, so the tests (and proofs) state these
properties directly. The real gate for an untrusted folder is workspace trust; this is defence in
depth beneath it.
-/

namespace Ideil.Project.Git

open Ideil.UI

/-- `git` could not be started (not installed / not on `PATH`). -/
initialize missing : IO.Ref Bool ← IO.mkRef false

/-- The options every call starts with: no file system monitor. -/
def baseArgs : Array String := #["-c", "core.fsmonitor=false"]

/-- The filter driver names that the repository's own configuration defines, from the output of
`git config -z --show-scope --name-only --get-regexp ^filter\.` (`scope NUL name NUL` pairs, a
name being `filter.<driver>.<key>`): the drivers of the `local` and `worktree` entries, once each,
in order. -/
def localFilters (out : String) : Array String := Id.run do
  let fields := out.splitOn "\u0000"
  let mut acc : Array String := #[]
  for i in [0:fields.length / 2] do
    let scope := fields.getD (2 * i) ""
    let name := fields.getD (2 * i + 1) ""
    if scope != "local" && scope != "worktree" then continue
    if !name.startsWith "filter." then continue
    let rest := (name.drop 7).toString
    -- the driver is everything before the last `.` (a driver name may itself contain dots)
    let parts := rest.splitOn "."
    if parts.length < 2 then continue
    let driver := ".".intercalate parts.dropLast
    if !driver.isEmpty && !acc.contains driver then acc := acc.push driver
  return acc

/-- A driver name that a `-c <key>=<value>` option carries intact: no `=` (git splits the option
at the first one), no control character, and no U+FFFD (the mark of bytes that were not UTF-8 in
git's output, so the name read is not the name git knows). -/
def filterNameOk (n : String) : Bool :=
  n.all fun c => c != '=' && c.toNat ≥ 0x20 && c.toNat != 0x7f && c != '\uFFFD'

/-- The options that switch filter driver `n` off for one call. -/
def filterOffArgs (n : String) : Array String :=
  #["-c", s!"filter.{n}.clean=", "-c", s!"filter.{n}.smudge=", "-c", s!"filter.{n}.process=",
    "-c", s!"filter.{n}.required=false"]

/-- The full arguments of a call IDEiL makes on its own (`args` starts with the subcommand),
given the repository's filter drivers (`localFilters`); `none` when a driver's name cannot be
switched off, and then the call is not made. `fullSubmodules` (a trusted folder) leaves out
`--ignore-submodules=dirty`. See the module docstring for what is added. -/
def guardedArgs (filters : Array String) (args : Array String) (fullSubmodules : Bool := false) :
    Option (Array String) :=
  if !filters.all filterNameOk then none
  else
    let sub := args.getD 0 ""
    let extra : Array String :=
      if sub == "diff" || sub == "show" then #["--no-textconv"]
      else if sub == "status" && !fullSubmodules then #["--ignore-submodules=dirty"]
      else #[]
    let cmd := if args.isEmpty then #[] else #[sub] ++ extra ++ args.extract 1 args.size
    some (baseArgs ++ filters.flatMap filterOffArgs ++ cmd)

/-- The git variables of the environment that no call of IDEiL's keeps (module doc): those that
choose another repository, work tree, index, object store or namespace, add configuration on the
command line's level, or start another program (an external diff, git's own helpers from another
folder). The user's own global and system configuration (`GIT_CONFIG_GLOBAL`,
`GIT_CONFIG_SYSTEM`, `GIT_CONFIG_NOSYSTEM`) stays: a commit keeps the user's name. -/
def envCleared : Array String :=
  #["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY",
    "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_COMMON_DIR", "GIT_NAMESPACE", "GIT_CONFIG",
    "GIT_CONFIG_PARAMETERS", "GIT_CONFIG_COUNT", "GIT_EXTERNAL_DIFF",
    "GIT_DIFF_OPTS", "GIT_EXEC_PATH", "GIT_GLOB_PATHSPECS", "GIT_NOGLOB_PATHSPECS",
    "GIT_ICASE_PATHSPECS", "GIT_REPLACE_REF_BASE", "GIT_NO_REPLACE_OBJECTS", "GIT_SHALLOW_FILE",
    "GIT_GRAFT_FILE"]

/-- The environment of every git call: the cleared variables (`envCleared`) removed, paths
literal, no optional lock, no prompt, git's own words. -/
def callEnv : Array (String × Option String) :=
  envCleared.map (·, none) ++
    #[("GIT_LITERAL_PATHSPECS", some "1"), ("GIT_OPTIONAL_LOCKS", some "0"), ("LC_ALL", some "C"),
      ("GIT_TERMINAL_PROMPT", some "0")]

/-- Start `git` with exactly `argv` in `root` (environment `callEnv`); `none` when it could not be
started or timed out. `p`: the proof that workspace trust allows git with this repository's
configuration (`Ideil.Rt.Permit.ask .git`); every function of this module that runs git takes
it. -/
def spawn (p : Ideil.Rt.Permit .git) (root : System.FilePath) (argv : Array String) :
    IO (Option Ideil.Rt.IO.Output) := do
  let o? ← try
      p.run { cmd := "git", args := argv, cwd := some root, env := callEnv }
        (timeoutMs? := some 5000)
    catch _ =>
      missing.set true
      pure none
  if let some o := o? then
    if o.exitCode == 127 then missing.set true; return none
  return o?

/-- The arguments of the read of the repository's filter drivers (configuration only): every
`filter.*` entry with its scope, NUL-separated (`localFilters` reads the answer). -/
def filterReadArgs : Array String :=
  baseArgs ++ #["config", "-z", "--show-scope", "--name-only", "--get-regexp", "^filter\\."]

/-- The filter drivers from the read `filterReadArgs` that ended with exit code `code` and output
`out`; `none` when the read failed. Exit 0 lists entries, exit 1 means there is no filter entry at
all; any other code (a configuration git cannot read, …) is a failure, and then no call may be
made. -/
def filtersOf? (code : Nat) (out : String) : Option (Array String) :=
  if code == 0 then some (localFilters out) else if code == 1 then some #[] else none

/-- The arguments of `git args` as a call IDEiL makes on its own, with the repository's filter
drivers switched off (`guardedArgs`): the drivers are read first with `read` (a runner of git with
the given arguments in the repository: its exit code and output, `none` when git could not run).
`none` when the read did not run or failed (`filtersOf?`), or a driver cannot be switched off:
then no call may be made. The one rule for every caller (`git`, the Library's fetches). -/
def guardedArgv {m : Type → Type} [Monad m] (read : Array String → m (Option (Nat × String)))
    (args : Array String) (fullSubmodules : Bool := false) : m (Option (Array String)) := do
  let some (code, out) ← read filterReadArgs | return none
  let some filters := filtersOf? code out | return none
  return guardedArgs filters args fullSubmodules

/-- Run `git args` in `root` as a call IDEiL makes on its own (`guardedArgv`): first the
repository's filter drivers are read (configuration only), then the call is made with them
switched off. `none` when git could not be started, timed out, the drivers could not be read, or
one of them cannot be switched off. `fullSubmodules` as for `guardedArgs`. -/
def git (p : Ideil.Rt.Permit .git) (root : System.FilePath) (args : Array String)
    (fullSubmodules : Bool := false) : IO (Option Ideil.Rt.IO.Output) := do
  let read (a : Array String) : IO (Option (Nat × String)) := do
    return (← spawn p root a).map fun o => (o.exitCode.toNat, o.stdout)
  let some argv ← guardedArgv read args fullSubmodules | return none
  spawn p root argv

/-- `git status --porcelain=v1 -z -b` in `root`: the branch (`HEAD@abc1234` when detached) and
the marked paths below `root` (absolute). `none`: not a repository, or git failed.
`fullSubmodules` (a trusted folder) also marks a submodule with changes inside it. -/
def status (p : Ideil.Rt.Permit .git) (root : System.FilePath) (fullSubmodules : Bool := false) :
    IO (Option (String × Array (System.FilePath × GitMark))) := do
  let some o ← git p root #["status", "--porcelain=v1", "-z", "-b"] fullSubmodules | return none
  if o.exitCode != 0 then return none
  let pfx : String := match ← git p root #["rev-parse", "--show-prefix"] with
    | some p => if p.exitCode == 0 then p.stdout.trimAscii.toString else ""
    | none => ""
  let (branch?, es) := Git.parseStatus o.stdout
  let branch ← match branch? with
    | some b => pure b
    | none =>
      let h := match ← git p root #["rev-parse", "--short", "HEAD"] with
        | some h => if h.exitCode == 0 then h.stdout.trimAscii.toString else "?"
        | none => "?"
      pure s!"HEAD@{h}"
  let es := es.filterMap fun (rel, m) =>
    if rel.startsWith pfx && rel.length > pfx.length then
      some (root / (rel.drop pfx.length).toString, m)
    else none
  return some (branch, es)

/-- `git diff -U0 HEAD -- path` (`path` absolute, below `root`): its hunks. -/
def diffU0 (p : Ideil.Rt.Permit .git) (root path : System.FilePath) :
    IO (Option (Array Hunk)) := do
  let some rel := Ideil.Core.Path.relTo? path root | return none
  let some o ←
    git p root #["diff", "-U0", "--no-color", "--no-ext-diff", "HEAD", "--", rel] | return none
  if o.exitCode != 0 then return none
  return some (Git.parseHunks o.stdout)

/-- `git show HEAD:./path` (`path` absolute, below `root`): the committed text, for the diff. -/
def «show» (p : Ideil.Rt.Permit .git) (root path : System.FilePath) : IO (Option String) := do
  let some rel := Ideil.Core.Path.relTo? path root | return none
  let some o ← git p root #["show", s!"HEAD:./{rel}"] | return none
  if o.exitCode != 0 then return none
  return some o.stdout

/-- What `run` answers in a repository whose own configuration defines the filter drivers
`filters`: the command is not made. -/
def filtersRefusal (filters : Array String) : String :=
  s!"This repository's configuration defines git filter driver\
    {if filters.size == 1 then "" else "s"} ({", ".intercalate filters.toList}), which IDEiL \
    does not run: use git in a terminal for this repository"

/-- `git <args>` in `root` (commit, stash, add, reset: the user's own commands, with `baseArgs`):
exit code and the output (stdout, then stderr). The repository's hooks run, as for the user's own
`git`. Its filter drivers (scope `local` or `worktree`: a program the repository's configuration
names for `add`, `commit`, `stash` and `checkout` to pipe file contents through) do not: they are
read first (configuration only), and in a repository that defines any the command is refused
with `filtersRefusal` (exit code 1), since running it with the drivers off would store other
contents than the repository means. `none` when git could not run or the drivers could not be
read. -/
def run (p : Ideil.Rt.Permit .git) (root : System.FilePath) (args : Array String) :
    IO (Option (Nat × String)) := do
  let some r ← spawn p root filterReadArgs | return none
  let some filters := filtersOf? r.exitCode.toNat r.stdout | return none
  if !filters.isEmpty then return some (1, filtersRefusal filters)
  let some o ← spawn p root (baseArgs ++ args) | return none
  return some (o.exitCode.toNat, o.stdout ++ o.stderr)

end Ideil.Project.Git
