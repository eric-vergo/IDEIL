/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Ideil.UI.Git

/-!
# Git: the process side

Every call runs `git` through `Ideil.Rt.IO.run` in the tree root (`cwd := root`) with a 5 s
timeout, on a job thread (`App.runCmd`), never on the UI thread. `GIT_OPTIONAL_LOCKS=0` keeps
`status` from taking the index lock (a user's own `git` in the terminal panel is not blocked).
`git` missing or not a repository → `none`; a missing `git` also sets `missing`, and the reducer
turns git off for the session (one quiet disable, no message storm). Paths are passed relative to
the root, so `/tmp` vs `/private/tmp` (macOS) never matters.
-/

namespace Ideil.Project.Git

open Ideil.UI

/-- `git` could not be started (not installed / not on `PATH`). -/
initialize missing : IO.Ref Bool ← IO.mkRef false

/-- Run `git args` in `root`; `none` when it could not be started or timed out. -/
def git (root : System.FilePath) (args : Array String) : IO (Option Ideil.Rt.IO.Output) := do
  let o? ← try
      Ideil.Rt.IO.run { cmd := "git", args, cwd := some root,
                        env := #[("GIT_OPTIONAL_LOCKS", some "0"), ("LC_ALL", some "C"),
                                 ("GIT_TERMINAL_PROMPT", some "0")] } (timeoutMs? := some 5000)
    catch _ =>
      missing.set true
      pure none
  if let some o := o? then
    if o.exitCode == 127 then missing.set true; return none
  return o?

/-- `git status --porcelain=v1 -z -b` in `root`: the branch (`HEAD@abc1234` when detached) and
the marked paths below `root` (absolute). `none`: not a repository, or git failed. -/
def status (root : System.FilePath) : IO (Option (String × Array (System.FilePath × GitMark))) := do
  let some o ← git root #["status", "--porcelain=v1", "-z", "-b"] | return none
  if o.exitCode != 0 then return none
  let pfx : String := match ← git root #["rev-parse", "--show-prefix"] with
    | some p => if p.exitCode == 0 then p.stdout.trimAscii.toString else ""
    | none => ""
  let (branch?, es) := Git.parseStatus o.stdout
  let branch ← match branch? with
    | some b => pure b
    | none =>
      let h := match ← git root #["rev-parse", "--short", "HEAD"] with
        | some h => if h.exitCode == 0 then h.stdout.trimAscii.toString else "?"
        | none => "?"
      pure s!"HEAD@{h}"
  let es := es.filterMap fun (rel, m) =>
    if rel.startsWith pfx && rel.length > pfx.length then
      some (root / (rel.drop pfx.length).toString, m)
    else none
  return some (branch, es)

/-- `git diff -U0 HEAD -- path` (`path` absolute, below `root`): its hunks. -/
def diffU0 (root path : System.FilePath) : IO (Option (Array Hunk)) := do
  let some rel := Ideil.Core.Path.relTo? path root | return none
  let some o ←
    git root #["diff", "-U0", "--no-color", "--no-ext-diff", "HEAD", "--", rel] | return none
  if o.exitCode != 0 then return none
  return some (Git.parseHunks o.stdout)

/-- `git show HEAD:./path` (`path` absolute, below `root`): the committed text, for the diff. -/
def «show» (root path : System.FilePath) : IO (Option String) := do
  let some rel := Ideil.Core.Path.relTo? path root | return none
  let some o ← git root #["show", s!"HEAD:./{rel}"] | return none
  if o.exitCode != 0 then return none
  return some o.stdout

/-- `git <args>` in `root` (commit, stash): exit code and the output (stdout, then stderr). -/
def run (root : System.FilePath) (args : Array String) : IO (Option (Nat × String)) := do
  let some o ← git root args | return none
  return some (o.exitCode.toNat, o.stdout ++ o.stderr)

end Ideil.Project.Git
