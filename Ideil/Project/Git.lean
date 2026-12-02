/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Ideil.Rt.Permit
import Ideil.UI.Git

/-!
# Git: the process side

Each call runs `git` through `Ideil.Rt.IO.run` in the tree root (`cwd := root`), with a 5 s
timeout. It runs on a job thread (`App.runCmd`), never on the UI thread. `GIT_OPTIONAL_LOCKS=0`
stops `status` from taking the index lock, so IDEiL does not block a `git` of the user in the
terminal panel. If `git` is missing or the folder is not a repository, the result is `none`. A
missing `git` also sets `missing`. Then the reducer turns git off for the session: one quiet stop,
without many messages. IDEiL gives paths relative to the root, so `/tmp` or `/private/tmp`
(macOS) does not change the result.

IDEiL gives paths to git as literal pathspecs only (`GIT_LITERAL_PATHSPECS=1` for each call). A
file named `*.lean`, `a?.lean` or `:(glob)x` names only that file, never other files. This applies
to the gutter, and to the commit, add and unstage of one file by the user. IDEiL removes some git
variables from the environment that it started from, for each call (`envCleared`: `GIT_DIR`,
`GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_CONFIG_PARAMETERS`, `GIT_EXTERNAL_DIFF`…). These variables
can send a call to a different repository, index, object store or configuration, or start a
different diff program. Thus the repository is the folder itself.

## What the configuration of a repository must not start

A folder can come with its own `.git/config` (an archive, a shared drive, a copied folder). That
file can name programs for git to run. IDEiL starts some calls by itself, without a user action:
`status`, `rev-parse`, `diff` and `show`, for the tree marks and the gutter. These calls run none
of those programs:

* each call gets `-c core.fsmonitor=false` (no file system monitor program or daemon);
* `diff` and `show` get `--no-textconv` (and `diff` keeps `--no-ext-diff`): no diff driver program;
* `status` gets `--ignore-submodules=dirty`, so git starts no `status` inside a submodule, and
  does not examine the configuration of the submodule. The exception is a folder that the user
  trusted (`fullSubmodules`, `Ideil.UI.Trust.fullSubmodules`). There, the changes of a submodule
  are also marked.
* each filter driver that the configuration of the repository (scope `local` or `worktree`)
  defines is switched off for the call. IDEiL adds `-c filter.<name>.clean=`, and the same for
  `smudge`, `process`, and `required=false`. The names come from
  `git config --show-scope --name-only --get-regexp`, which only reads configuration. If `-c`
  cannot carry a name (a name with `=` or a control character), IDEiL does not make the call.

IDEiL does not change filters defined in the global or system configuration of the user, such as
that of a large-file extension. The commands of the user (`run`: commit, stash, add, reset) get
only the first item, and run the hooks of the repository. IDEiL refuses them in a repository whose
own configuration defines a filter driver (`filtersRefusal`). `guardedArgs` and `localFilters` are
pure, so the tests (and proofs) state these properties directly. The real gate for an untrusted
folder is workspace trust. This module is defense in depth below it.
-/

namespace Ideil.Project.Git

open Ideil.UI

/-- `git` did not start (not installed, or not on `PATH`). -/
initialize missing : IO.Ref Bool ← IO.mkRef false

/-- The options every call starts with: no file system monitor. -/
def baseArgs : Array String := #["-c", "core.fsmonitor=false"]

/-- The filter driver names that the configuration of the repository itself defines. They come from
the output of `git config -z --show-scope --name-only --get-regexp ^filter\.`. This output has
`scope NUL name NUL` pairs, and a name is `filter.<driver>.<key>`. The result is the drivers of the
`local` and `worktree` entries, each one time, in order. -/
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

/-- True if `n` is a driver name that a `-c <key>=<value>` option carries without change. It has no
`=`, because git splits the option at the first one. It has no control character. It has no U+FFFD,
which is the mark of bytes in the output of git that were not UTF-8. With such bytes, the name read
is not the name that git knows. -/
def filterNameOk (n : String) : Bool :=
  n.all fun c => c != '=' && c.toNat ≥ 0x20 && c.toNat != 0x7f && c != '\uFFFD'

/-- The options that switch filter driver `n` off for one call. -/
def filterOffArgs (n : String) : Array String :=
  #["-c", s!"filter.{n}.clean=", "-c", s!"filter.{n}.smudge=", "-c", s!"filter.{n}.process=",
    "-c", s!"filter.{n}.required=false"]

/-- The full arguments of a call that IDEiL makes by itself (`args` starts with the subcommand),
with the filter drivers of the repository (`localFilters`). The result is `none` when the name of
a driver cannot be switched off, and then IDEiL does not make the call. `fullSubmodules` (a trusted
folder) does not add `--ignore-submodules=dirty`. See the module docstring for what is added. -/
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

/-- The git variables of the environment that no call of IDEiL keeps (see the module doc). These
variables can do these things:

* choose a different repository, work tree, index, object store or namespace;
* add configuration at the level of the command line;
* start a different program (an external diff, the helpers of git from a different folder).

The global and system configuration of the user (`GIT_CONFIG_GLOBAL`, `GIT_CONFIG_SYSTEM`,
`GIT_CONFIG_NOSYSTEM`) stays. Thus a commit keeps the name of the user. -/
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

/-- Starts `git` with exactly `argv` in `root` (environment `callEnv`). The result is `none` when
git did not start or timed out. `p` is the proof that workspace trust lets git run with the
configuration of this repository (`Ideil.Rt.Permit.ask .git`). Each function of this module that
runs git takes it. -/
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
`out`. The result is `none` when the read failed. Exit 0 lists entries, and exit 1 means that there
is no filter entry at all. Any other code (a configuration that git cannot read, …) is a failure,
and then IDEiL must not make a call. -/
def filtersOf? (code : Nat) (out : String) : Option (Array String) :=
  if code == 0 then some (localFilters out) else if code == 1 then some #[] else none

/-- The arguments of `git args` as a call that IDEiL makes by itself, with the filter drivers of the
repository switched off (`guardedArgs`). IDEiL first reads the drivers with `read`. This is a runner
of git with the given arguments in the repository. It gives its exit code and output, or `none` when
git did not run. The result is `none` in these cases, and then IDEiL must not make a call:

* the read did not run or failed (`filtersOf?`);
* a driver cannot be switched off.

This is the one rule for each caller (`git`, the downloads of the Library). -/
def guardedArgv {m : Type → Type} [Monad m] (read : Array String → m (Option (Nat × String)))
    (args : Array String) (fullSubmodules : Bool := false) : m (Option (Array String)) := do
  let some (code, out) ← read filterReadArgs | return none
  let some filters := filtersOf? code out | return none
  return guardedArgs filters args fullSubmodules

/-- Runs `git args` in `root` as a call that IDEiL makes by itself (`guardedArgv`). First, IDEiL
reads the filter drivers of the repository (configuration only). Then it makes the call with them
switched off. The result is `none` when git did not start, timed out, or the drivers were not
read. It is also `none` when one of the drivers cannot be switched off. `fullSubmodules` is as for
`guardedArgs`. -/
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

/-- `git <args>` in `root` (commit, stash, add, reset: the commands of the user, with `baseArgs`).
The result is the exit code and the output (stdout, then stderr). The hooks of the repository run,
as for the `git` of the user. Its filter drivers do not run. A filter driver is a program that the
configuration of the repository names (scope `local` or `worktree`). `add`, `commit`, `stash` and
`checkout` pipe file contents through it. IDEiL reads the drivers first (configuration only). In a
repository that defines a driver, IDEiL refuses the command with `filtersRefusal` (exit code 1).
This is because, with the drivers off, the command stores contents that are different from what the
repository means. The result is `none` when git did not run or the drivers were not read. -/
def run (p : Ideil.Rt.Permit .git) (root : System.FilePath) (args : Array String) :
    IO (Option (Nat × String)) := do
  let some r ← spawn p root filterReadArgs | return none
  let some filters := filtersOf? r.exitCode.toNat r.stdout | return none
  if !filters.isEmpty then return some (1, filtersRefusal filters)
  let some o ← spawn p root (baseArgs ++ args) | return none
  return some (o.exitCode.toNat, o.stdout ++ o.stderr)

end Ideil.Project.Git
