/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Git
import Ideil.Project.Library
import Ideil.Project.Ignore
import Ideil.Project.Tree
import Ideil.Project.Workspace
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Permits

/-!
# What an opened folder's own files may not make IDEiL do

Three inputs that arrive with a folder someone else wrote, run from `LeanTests/Gui.lean`'s `main`:

1. **its git configuration**: a scratch repository whose `.git/config` names a file system
   monitor, a filter driver, a diff text converter and an external diff command, with a
   submodule whose own configuration names a filter, all of which write a marker file when run.
   `Git.status`, `Git.diffU0` and `Git.show` (what IDEiL runs on its own when a folder or file is
   opened) leave no marker, and still report the modified file and the committed text;
2. **its `lean-toolchain`**: `.`, `..` and other names starting with `.` are refused with a
   message, and IDEiL never resolves them to a directory outside elan's `toolchains/`;
3. **its `.gitignore`**: `*a*a…*a*b` with 20 stars against a name of 40 letters is decided in under
   a millisecond (the backtracking matcher took minutes), and the matcher agrees with the
   backtracking definition (`globNameRef`) on every pattern and name of a small alphabet, on
   random longer ones, and on the patterns and names of this repository's own `.gitignore` files
   and tree.

Parts 1 to 3 (`behaviour`) use only `Git.status` / `diffU0` / `show`, `parseToolchain`,
`toolchainProblem?`, `binDir`, `Ignore.parse` / `ignored` / `globName`, which existed before the
fix, so they run unchanged against the parent commit, where they fail. Part 4 (`pureChecks`)
checks the pure functions the fix added (`guardedArgs`, `localFilters`, `toolchainDir?`,
`globNameRef`). Part 6 (`userGitFilters`, with real `git`) shows that the user's own git commands
are refused, with no program of the repository started, where its configuration defines a filter
driver.
-/

namespace RepoHardening

open LeanTests.Support (Check withTempDir)
open Ideil.Project

/-! ## 1. Git configuration -/

/-- Run `git args` in `dir` for building the fixture, with the user's own git configuration
shut out (so the fixture is the same on every machine); the command's output. -/
private def fixtureGit (dir : System.FilePath) (args : Array String) : IO String := do
  let some o ← Ideil.Rt.IO.runUngated
      { cmd := "git", cwd := some dir,
        args := #["-c", "user.name=t", "-c", "user.email=t@example.invalid",
                  "-c", "init.defaultBranch=main", "-c", "protocol.file.allow=always"] ++ args,
        env := #[("GIT_CONFIG_GLOBAL", some "/dev/null"), ("GIT_CONFIG_NOSYSTEM", some "1"),
                 ("GIT_TERMINAL_PROMPT", some "0")] } (timeoutMs? := some 20000)
    | throw (IO.userError s!"git {args} timed out")
  if o.exitCode != 0 then throw (IO.userError s!"git {args}: {o.stderr}")
  return o.stdout

/-- A shell command, for the fixture's scripts and the configuration values naming them, that
appends `what` to `marks/<what>` and passes standard input through. -/
private def markCmd (marks : System.FilePath) (what : String) : String :=
  s!"sh -c 'echo {what} >> \"{marks / what}\"; cat'"

/-- The fixture in `tmp`: `repo/` (one committed `a.txt`, then changed; a submodule `sub/`) whose
configuration names four marking programs, and the submodule's configuration a fifth. Returns the
repository and the marker directory. Also used by `LeanTests/WorkspaceTrust.lean`. -/
def gitFixture (tmp : System.FilePath) : IO (System.FilePath × System.FilePath) := do
  let marks := tmp / "marks"
  IO.FS.createDirAll marks
  let src := tmp / "subsrc"
  IO.FS.createDirAll src
  discard <| fixtureGit src #["init", "-q"]
  IO.FS.writeFile (src / ".gitattributes") "*.txt filter=submark\n"
  IO.FS.writeFile (src / "s.txt") "s\n"
  discard <| fixtureGit src #["add", "."]
  discard <| fixtureGit src #["commit", "-qm", "s"]
  let repo := tmp / "repo"
  IO.FS.createDirAll repo
  discard <| fixtureGit repo #["init", "-q"]
  IO.FS.writeFile (repo / ".gitattributes") "*.txt filter=mark diff=mark\n"
  IO.FS.writeFile (repo / "a.txt") "one\n"
  discard <| fixtureGit repo #["add", "."]
  discard <| fixtureGit repo #["commit", "-qm", "one"]
  discard <| fixtureGit repo #["submodule", "add", "-q", src.toString, "sub"]
  discard <| fixtureGit repo #["commit", "-qm", "sub"]
  -- the programs, named only now (the commits above ran none of them)
  let hook := tmp / "fsmonitor.sh"
  IO.FS.writeFile hook s!"#!/bin/sh\necho fsmonitor >> \"{marks / "fsmonitor"}\"\nexit 1\n"
  discard <| Ideil.Rt.IO.runUngated { cmd := "chmod", args := #["+x", hook.toString] }
  discard <| fixtureGit repo #["config", "core.fsmonitor", hook.toString]
  discard <| fixtureGit repo #["config", "filter.mark.clean", markCmd marks "clean"]
  discard <| fixtureGit repo #["config", "diff.mark.textconv",
    s!"sh -c 'echo textconv >> \"{marks / "textconv"}\"; cat \"$1\"' -"]
  discard <| fixtureGit repo #["config", "diff.mark.command", markCmd marks "extdiff"]
  discard <| fixtureGit (repo / "sub") #["config", "filter.submark.clean", markCmd marks "subclean"]
  -- same sizes, new times: git must read both files again to tell whether they changed
  IO.FS.writeFile (repo / "a.txt") "two\n"
  IO.FS.writeFile (repo / "sub" / "s.txt") "s\n"
  return (repo, marks)

/-- The marker files present in `marks`. -/
def markers (marks : System.FilePath) : IO (Array String) := do
  let es ← marks.readDir
  return (es.map (·.fileName)).qsort (· < ·)

/-- What IDEiL runs on its own in the fixture leaves no marker, and still answers. -/
def gitConfig (check : Check) : IO Unit := withTempDir fun tmp => do
  let (repo, marks) ← gitFixture tmp
  let st ← Git.status (← LeanTests.Support.permit .git) repo
  let a := repo / "a.txt"
  let hunks ← Git.diffU0 (← LeanTests.Support.permit .git) repo a
  let shown ← Git.«show» (← LeanTests.Support.permit .git) repo a
  let ms ← markers marks
  check "git: status, diff and show run no program the repository's configuration names"
    ms.isEmpty s!"markers written: {ms}"
  check "git: status still reports the branch and the changed file"
    (match st with
     | some (b, es) => b == "main" && es.any (fun (p, _) => p.fileName == some "a.txt")
     | none => false)
    s!"{st.map fun (b, es) => (b, es.map fun (e : System.FilePath × Ideil.UI.GitMark) => e.1)}"
  check "git: the gutter's diff and the committed text still arrive"
    (hunks.map (·.size) == some 1 && shown == some "one\n") s!"{hunks.map (·.size)} {shown}"
  -- the same repository through plain git, run ungated: the fixture does mark
  let plain ← Ideil.Rt.IO.runUngated
    { cmd := "git", args := #["status", "--porcelain=v1"], cwd := some repo,
      env := #[("GIT_OPTIONAL_LOCKS", some "0")] } (timeoutMs? := some 20000)
  let ms ← markers marks
  check "git: the fixture is live (plain `git status` there runs its programs)"
    (plain.isSome && ms.contains "fsmonitor" && ms.contains "clean") s!"{ms}"

/-! ## 2. Toolchain names -/

/-- `.`, `..` and names starting with `.` are refused, with a message; IDEiL's own `bin/` is used
instead of anything under elan's home. -/
def toolchainNames (check : Check) : IO Unit := do
  let bad := [".", "..", "./x", "../x", "../..", ".hidden", "..--bin"]
  let refused (t : String) := match parseToolchain t with | .ok _ => false | .error _ => true
  check "parseToolchain: `.`, `..` and names starting with `.` are refused"
    (bad.all refused) s!"{bad.filter (!refused ·)}"
  let good := ["leanprover/lean4:v4.36.0", "v4.36.0", "stable", "nightly-2026-01-01", "my.link"]
  check "parseToolchain: elan's forms still accepted" (good.all (!refused ·)) ""
  let ws (t : String) : Workspace :=
    { root := "/w", lakefile := "/w/lakefile.toml", name := "w", toolchain? := some t }
  let elan := (← Ideil.Rt.elanHome?).getD "/nonexistent-elan"
  let own := (← Ideil.Rt.sysroot) / "bin"
  for t in [".", ".."] do
    let why ← (ws t).toolchainProblem?
    check s!"toolchainProblem?: `{t}` is refused with a message"
      (match why with | some m => (m.splitOn "names a path").length > 1 | none => false)
      s!"{why}"
    let b ← binDir (some (ws t))
    check s!"binDir: `{t}` resolves to IDEiL's own toolchain, nothing under elan's home"
      (b == own && b != elan / "bin" && b != elan / "toolchains" / t / "bin") s!"{b}"

/-! ## 3. The `.gitignore` glob -/

/-- Every string over `alpha` of length exactly `n`. -/
private def exactly (alpha : List Char) : Nat → List (List Char)
  | 0 => [[]]
  | n + 1 => (exactly alpha n).flatMap fun s => alpha.map (· :: s)

/-- Every string over `alpha` of length at most `n`. -/
private def strings (alpha : List Char) (n : Nat) : List (List Char) :=
  (List.range (n + 1)).flatMap (exactly alpha)

/-- A small xorshift generator (deterministic, so a failure is reproducible). -/
private def next (x : UInt64) : UInt64 :=
  let x := x ^^^ (x <<< 13)
  let x := x ^^^ (x >>> 7)
  x ^^^ (x <<< 17)

/-- `n` pseudo-random strings over `alpha` of length below `maxLen`, from seed `seed`. -/
private def randomStrings (alpha : Array Char) (maxLen n : Nat) (seed : UInt64) :
    Array (List Char) := Id.run do
  let mut x := seed
  let mut out := #[]
  for _ in [0:n] do
    x := next x
    let len := (x % maxLen.toUInt64).toNat
    let mut s := []
    for _ in [0:len] do
      x := next x
      s := alpha[(x % alpha.size.toUInt64).toNat]! :: s
    out := out.push s
  return out

/-- Wall time of `f ()`, the least of `k` runs. -/
private def leastNs (k : Nat) (f : Unit → Bool) : IO (LeanTests.Support.Span × Bool) := do
  let mut times := #[]
  let mut r := false
  for _ in [0:k] do
    let (r', t) ← LeanTests.Support.timeOfPure f
    r := r'
    times := times.push t
  return (.least times, r)

/-- The pathological pattern, decided fast: against HARDENING's name (refused by its last
letter), against names that end in `b` (so every position is followed: one too short to match,
one that matches), and through a whole rule. A timing unit: the timing stage of `scripts/qa.sh`
runs it. -/
def globTiming (check : Check) : IO Unit := do
  let pat := String.join (List.replicate 20 "*a") ++ "*b"
  let as (n : Nat) := String.ofList (List.replicate n 'a')
  for (name, want) in [(as 40, false), (as 19 ++ "b", false), (as 40 ++ "b", true)] do
    let (ns, r) ← leastNs 5 fun _ => Ignore.globName pat.toList name.toList
    LeanTests.Support.boundCheck check
        s!"glob: `*a` × 20 + `*b` against {name.length} letters ending \
      `{name.takeEnd 1}` is decided in under 1 ms" ns (.ofMs 1) (strict := true)
    check s!"glob: `*a` × 20 + `*b` against {name.length} letters ending `{name.takeEnd 1}` \
      is decided {want}" (r == want) s!"matched {r}"
  let rules := Ignore.parse (pat ++ "\n")
  let (ns, r) ← leastNs 5 fun _ => Ignore.ignored rules ("src/" ++ as 19 ++ "b") false
  LeanTests.Support.boundCheck check
      "glob: the same pattern in a `.gitignore`, one path, under 1 ms" ns (.ofMs 1)
    (strict := true)
  check "glob: the same pattern in a `.gitignore` does not ignore the path" (!r) s!"ignored {r}"

/-- The behaviour checks (parts 1 to 3; the glob's time, `globTiming`, is a unit of its own):
they need only the long-standing entry points. -/
def behaviour (check : Check) : IO Unit := do
  gitConfig check
  toolchainNames check

/-! ## 4. The pure functions of the fix -/

/-- `globName` against the backtracking reference. -/
private def same (p s : List Char) : Bool :=
  Ignore.globName p s == Ignore.globNameRef (p.length + s.length + 1) p s

/-- The `.gitignore` files of this repository (read from the current directory, the repository
root under the test runner): their patterns' components. -/
private def repoPatterns : IO (Array String) := do
  let files := [".gitignore", "tests/fixtures/.gitignore", "tests/harness/.gitignore"]
  let mut out := #[]
  for f in files do
    if ← (f : System.FilePath).pathExists then
      for r in Ignore.parse (← IO.FS.readFile f) do
        out := out ++ r.parts.toArray
  return out

/-- The matcher agrees with the reference: exhaustively on a small alphabet, on random longer
patterns and names, and on this repository's patterns against its own names. -/
def globAgrees (check : Check) : IO Unit := do
  let ps := strings ['a', 'b', '*', '?'] 5
  let ns := strings ['a', 'b', '*'] 6
  let bad := ps.flatMap fun p => (ns.filter (!same p ·)).map (String.ofList p, String.ofList ·)
  check s!"glob: equal to the reference on all {ps.length} × {ns.length} small pairs"
    bad.isEmpty s!"{bad.take 5}"
  let rp := randomStrings #['a', 'b', '.', '*', '?', '*'] 12 4000 0x9E3779B97F4A7C15
  let rn := randomStrings #['a', 'b', '.', '*'] 16 4000 0xD1B54A32D192ED03
  -- at most eight stars, so the reference stays quick
  let pairs := (rp.zip rn).filter fun (p, _) => (p.filter (· == '*')).length ≤ 8
  let bad := pairs.filter fun (p, s) => !same p s
  check s!"glob: equal to the reference on {pairs.size} random pairs" bad.isEmpty
    s!"{(bad.take 5).map fun (p, s) => (String.ofList p, String.ofList s)}"
  let pats ← repoPatterns
  let names := ((← Tree.walk "." (cap := 20000)).toList.flatMap (·.splitOn "/")).eraseDups
  let bad := pats.toList.flatMap fun p => (names.filter (!same p.toList ·.toList)).map (p, ·)
  check s!"glob: equal to the reference on this repository's {pats.size} patterns × \
    {names.length} names" (!pats.isEmpty && names.length > 100 && bad.isEmpty) s!"{bad.take 5}"

/-- `localFilters` and `guardedArgs`. -/
def gitArgs (check : Check) : IO Unit := do
  let out := "global\u0000filter.lfs.clean\u0000local\u0000filter.mark.clean\u0000\
    local\u0000filter.mark.process\u0000worktree\u0000filter.a.b.smudge\u0000\
    command\u0000filter.c.clean\u0000"
  check "localFilters: the repository's drivers (local, worktree), once, dotted names whole"
    (Git.localFilters out == #["mark", "a.b"]) s!"{Git.localFilters out}"
  let g := Git.guardedArgs #["mark"] #["status", "--porcelain=v1", "-z", "-b"]
  check "guardedArgs: status starts with the monitor off, the driver off, no submodule status"
    (g == some (#["-c", "core.fsmonitor=false", "-c", "filter.mark.clean=",
      "-c", "filter.mark.smudge=", "-c", "filter.mark.process=", "-c", "filter.mark.required=false",
      "status", "--ignore-submodules=dirty", "--porcelain=v1", "-z", "-b"])) s!"{g}"
  let d := Git.guardedArgs #[] #["diff", "-U0", "HEAD"]
  let s := Git.guardedArgs #[] #["show", "HEAD:./a"]
  check "guardedArgs: diff and show get --no-textconv after the subcommand"
    (d == some #["-c", "core.fsmonitor=false", "diff", "--no-textconv", "-U0", "HEAD"] &&
     s == some #["-c", "core.fsmonitor=false", "show", "--no-textconv", "HEAD:./a"]) s!"{d} {s}"
  check "guardedArgs: a driver name `-c` cannot carry means no call"
    ((Git.guardedArgs #["a=b"] #["status"]).isNone &&
     (Git.guardedArgs #["a\x01"] #["status"]).isNone &&
     (Git.guardedArgs #["a\uFFFD"] #["status"]).isNone) ""

/-- `toolchainDir?`: one component under `toolchains/`, for elan's forms and random names. -/
def toolchainDirs (check : Check) : IO Unit := do
  check "toolchainDir?: elan's directory names"
    (toolchainDir? "leanprover/lean4:v4.36.0" == some "leanprover--lean4---v4.36.0" &&
     toolchainDir? "stable" == some "stable" && toolchainDir? ".." == none &&
     toolchainDir? "." == none && toolchainDir? "" == none) ""
  let rs := randomStrings #['.', '/', ':', 'a', '-', '\n', ' '] 8 4000 0x2545F4914F6CDD1D
  let bad := rs.filter fun s => match toolchainDir? (String.ofList s) with
    | some d => !isOneComponent d || d.startsWith "."
    | none => false
  check "toolchainDir?: every accepted random name is one component, not starting with `.`"
    bad.isEmpty s!"{(bad.take 5).map String.ofList}"

/-- The pure checks (part 4). -/
def pureChecks (check : Check) : IO Unit := do
  globAgrees check
  gitArgs check
  toolchainDirs check

/-! ## 5. Paths as literal pathspecs; git's environment -/

/-- A file named like a glob (`*.lean`) or like pathspec magic (`:(glob)*.lean`) names that file
alone: the gutter's diff shows no other file's hunks, and adding it from Source Control stages no
other file; every call clears the git variables that would choose another repository. -/
def pathspecsAndEnv (check : Check) : IO Unit := withTempDir fun tmp => do
  let repo := tmp / "repo"
  IO.FS.createDirAll repo
  discard <| fixtureGit repo #["init", "-q"]
  for n in ["ab.lean", "*.lean", ":(glob)*.lean"] do
    IO.FS.writeFile (repo / n) "def a := 1\ndef b := 2\n"
  discard <| fixtureGit repo #["add", "."]
  discard <| fixtureGit repo #["commit", "-qm", "one"]
  IO.FS.writeFile (repo / "ab.lean") "def a := 10\ndef b := 20\n"
  for n in ["*.lean", ":(glob)*.lean"] do
    let hs ← Git.diffU0 (← LeanTests.Support.permit .git) repo (repo / n)
    check s!"the gutter of the unchanged `{n}` shows no other file's changes"
      (hs == some #[]) s!"{repr hs}"
    let r ← Git.run (← LeanTests.Support.permit .git) repo #["add", "--", n]
    let staged ← fixtureGit repo #["diff", "--cached", "--name-only"]
    check s!"adding `{n}` stages no other file"
      ((r.map (·.1)) == some 0 && staged.trimAscii.isEmpty) s!"{staged} {repr r}"
  let hs ← Git.diffU0 (← LeanTests.Support.permit .git) repo (repo / "ab.lean")
  check "the changed file's own gutter still shows its change"
    ((hs.map (·.size)) == some 1) s!"{repr hs}"
  let cleared := Git.callEnv.filterMap fun (k, v) => if v.isNone then some k else none
  check "every git call clears the variables that choose another repository or program"
    (["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY", "GIT_CONFIG_PARAMETERS",
      "GIT_CONFIG_COUNT", "GIT_EXTERNAL_DIFF", "GIT_EXEC_PATH", "GIT_NAMESPACE"].all
        cleared.contains &&
      Git.callEnv.contains ("GIT_LITERAL_PATHSPECS", some "1") &&
      !cleared.contains "GIT_CONFIG_GLOBAL") s!"{cleared}"
  check "the Library's git calls clear them too"
    (Git.envCleared.all fun k => Ideil.Project.Library.gitEnv.contains (k, none)) ""

/-! ## 6. The user's own git commands and the repository's filter drivers -/

/-- Whether `git` can be started (`git --version` exits 0); `none` when it did not answer within
its 5 s limit, which the caller fails rather than reads as "not installed". -/
private def gitInstalled : IO (Option Bool) := do
  try
    let some o ← Ideil.Rt.IO.runUngated { cmd := "git", args := #["--version"] }
      (timeoutMs? := some 5000) | return none
    return some (o.exitCode == 0)
  catch _ => return some false

/-- The refusal's wording for one driver and for two. -/
def filtersRefusalWording (check : Check) : IO Unit := do
  check "filtersRefusal: one driver is named, in the singular"
    (Git.filtersRefusal #["fake"] == "This repository's configuration defines git filter driver \
      (fake), which IDEiL does not run: use git in a terminal for this repository")
    (Git.filtersRefusal #["fake"])
  check "filtersRefusal: two drivers are named, in the plural"
    (Git.filtersRefusal #["a", "b"] == "This repository's configuration defines git filter \
      drivers (a, b), which IDEiL does not run: use git in a terminal for this repository")
    (Git.filtersRefusal #["a", "b"])

/-- `Git.run` (the user's own git commands) in a repository whose configuration defines a filter
driver: refused with `filtersRefusal` before git runs, so the driver's program leaves no marker and
the file stays unstaged; in a repository with no driver the same command runs. Needs `git`. -/
def userGitFilters (check : Check) : IO Unit := withTempDir fun tmp => do
  match ← gitInstalled with
  | some true => pure ()
  | some false =>
    IO.println "user git commands and filter drivers: git is not installed, skipped"
    return
  | none =>
    check "user git commands and filter drivers: `git --version` answers" false
      "the probe did not answer within 5 s"
    return
  let marker := tmp / "marker"
  let script := tmp / "fake-clean.sh"
  IO.FS.writeFile script s!"#!/bin/sh\necho ran >> \"{marker}\"\ncat\n"
  discard <| Ideil.Rt.IO.runUngated { cmd := "chmod", args := #["+x", script.toString] }
  let repo := tmp / "repo"
  IO.FS.createDirAll repo
  discard <| fixtureGit repo #["init", "-q"]
  IO.FS.writeFile (repo / "a.txt") "one\n"
  discard <| fixtureGit repo #["add", "."]
  discard <| fixtureGit repo #["commit", "-qm", "one"]
  IO.FS.writeFile (repo / ".gitattributes") "* filter=fake\n"
  discard <| fixtureGit repo #["config", "filter.fake.clean", script.toString]
  IO.FS.writeFile (repo / "a.txt") "one and two\n"
  let permit ← LeanTests.Support.permit .git
  let r ← Git.run permit repo #["add", "-A"]
  check "Git.run add in a repository with a filter driver: refused, naming the driver"
    (r == some (1, Git.filtersRefusal #["fake"]) && ((r.map (·.2)).getD "").contains "fake")
    s!"{repr r}"
  check "Git.run add in a repository with a filter driver: the driver's program never ran"
    (!(← marker.pathExists)) ""
  let st ← Git.git permit repo #["status", "--porcelain"]
  let lines := ((st.map (·.stdout)).getD "").splitOn "\n"
  check "Git.run add in a repository with a filter driver: the file is still unstaged"
    (lines.contains " M a.txt" && !(← marker.pathExists)) s!"{lines}"
  let plain := tmp / "plain"
  IO.FS.createDirAll plain
  discard <| fixtureGit plain #["init", "-q"]
  IO.FS.writeFile (plain / "a.txt") "one\n"
  discard <| fixtureGit plain #["add", "."]
  discard <| fixtureGit plain #["commit", "-qm", "one"]
  IO.FS.writeFile (plain / "a.txt") "one and two\n"
  let r ← Git.run permit plain #["add", "-A"]
  let staged ← fixtureGit plain #["diff", "--cached", "--name-only"]
  check "Git.run add in a repository without a filter driver: runs and stages the file"
    ((r.map (·.1)) == some 0 && staged.trimAscii.toString == "a.txt") s!"{repr r} {staged}"

/-- Every check of this file except the timing unit. -/
def run (check : Check) : IO Unit := do
  behaviour check
  pureChecks check
  pathspecsAndEnv check
  filtersRefusalWording check
  userGitFilters check

end RepoHardening
