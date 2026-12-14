/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Engines
import Ideil.Engine.SharedRuntime
import LeanTests.Support.Check

/-!
# Which program runs for a project, and what its files can do before it is trusted

The quick checks (`run`, in `ideil-engine-test`, alone with `--project-toolchain`, also in
`--external`):

* `Ideil.Rt.IO.readControl` on a regular file, a FIFO, a link to `/dev/zero`, a large sparse
  file, a folder and a missing path: each answers at once, only the regular file is read;
* `Ideil.Project.find?` with such a file as the project's own `lean-toolchain`, as the
  `lean-toolchain` of the folder above a project without one, and as the lakefile: the answer
  comes at once, the toolchain is reported as not read and nothing can run Lake;
* the project's own `lean-toolchain` resolved as elan resolves it: the short form `v4.34.1`, a
  channel, IDEiL's own version spelled short, a linked toolchain's name, a version that is not
  installed (against this machine's elan home, read only);
* elan's override and a `lean-toolchain` above the folder found along the real path of a project
  opened through a symbolic link (a scratch elan home);
* the server's working directory on each route (the root only where Lake may run, on the
  project's own toolchain), its environment (`LEAN_SYSROOT` that toolchain's, `LEAN_WORKER_PATH`,
  `LAKE` and the other variables unset; Lake's search paths when given), `lakeFor` refusing
  every workspace whose toolchain cannot be used, IDEiL's `lean` by full path, the warning of a
  missing toolchain;
* the shared-runtime worker's environment unsets the dynamic loader's variables.

The engine suite's lane `lakerule` checks the same rule against real servers and Lake.
-/

namespace LeanTests.ProjectToolchain

open Ideil.Project LeanTests.Support

/-- Whether `s` contains `t`. -/
def has (s t : String) : Bool := (s.splitOn t).length > 1

/-- Run `cmd args` (a system tool: `mkfifo`, `ln`), ignoring its output; it throws when the command
did not answer within 10 s, so the unit fails instead of checking an unfinished fixture. -/
def sh (cmd : String) (args : Array String) : IO Unit := do
  let some _ ← Ideil.Rt.IO.runUngated { cmd, args } (some 10000)
    | throw (IO.userError s!"{cmd} {args}: the command did not answer within 10 s")
  pure ()

/-- `act`'s result and its wall time, as a measured time (`timeOf`), compared only through the
support module (`loadBoundTime`: not judged on a loaded machine). -/
def timed {α : Type} (act : IO α) : IO (α × Span) := timeOf act

/-- A file of `size` bytes at `p` that occupies no disk space (one byte at the end). -/
def sparse (p : System.FilePath) (size : Nat) : IO Unit := do
  let f ← Ideil.Rt.IO.Fd.openWrite p
  try
    discard <| f.seek (size - 1)
    f.writeAll (ByteArray.mk #[0x0a])
  finally f.close

/-- The kinds of crafted control file: each made at `p` by its maker. -/
def crafted : Array (String × (System.FilePath → IO Unit)) :=
  #[("a FIFO", fun p => sh "mkfifo" #[p.toString]),
    ("a link to /dev/zero", fun p => sh "ln" #["-s", "/dev/zero", p.toString]),
    ("a 100 MB file", fun p => sparse p (100 * 1024 * 1024))]

/-- The name of a `ControlRead`'s case, for the checks. -/
def caseOf : Ideil.Rt.IO.ControlRead → String
  | .absent => "absent"
  | .refused _ => "refused"
  | .ok b => s!"ok {b.size}"

/-- Equality of elan's picks, for the checks. -/
local instance : BEq ElanToolchain.Pick where
  beq
    | .ok a, .ok b => a == b
    | .error a, .error b => a == b
    | _, _ => false

/-! ## The bounded reader -/

/-- `readControl` on every kind of path: only a regular file is read, each answers at once. -/
def reader (check : Check) : IO Unit := do
  let dir ← Ideil.Rt.IO.createTempDir
  try
    IO.FS.writeFile (dir / "small") "leanprover/lean4:v4.36.0\n"
    for (what, make) in crafted do
      let p := dir / s!"c{what.length}"
      make p
      let (r, ms) ← timed (Ideil.Rt.IO.readControl p)
      check s!"control file: {what} is refused" (caseOf r == "refused") (caseOf r)
      loadBoundTime check s!"control file: {what} is refused at once" ms (Span.ofMs 1000)
        (strict := true)
    let big := dir / "big"
    sparse big 100000
    let (rt, _) ← timed (Ideil.Rt.IO.readControl big 4096 (truncate := true))
    let (rs, _) ← timed (Ideil.Rt.IO.readControl (dir / "small"))
    let (rd, _) ← timed (Ideil.Rt.IO.readControl dir)
    let (ra, _) ← timed (Ideil.Rt.IO.readControl (dir / "none"))
    check "control file: a regular file is read; a larger one up to the limit with truncate"
      (caseOf rs == "ok 25" && caseOf rt == "ok 4096") s!"{caseOf rs} {caseOf rt}"
    check "control file: a folder is refused, a missing path is absent"
      (caseOf rd == "refused" && caseOf ra == "absent") s!"{caseOf rd} {caseOf ra}"
    sh "ln" #["-s", (dir / "small").toString, (dir / "link").toString]
    let rl ← Ideil.Rt.IO.readControl (dir / "link")
    check "control file: a link to a regular file is not followed"
      (match rl with | .refused why => has why "symbolic link" | _ => false) (caseOf rl)
  finally
    discard <| (Ideil.Rt.IO.removeAll dir).toBaseIO

/-! ## `find?` before trust -/

/-- A Lake project at `dir` (a TOML lakefile named `p`, unless `lakefile := false`). -/
def project (dir : System.FilePath) (lakefile : Bool := true) : IO Unit := do
  IO.FS.createDirAll dir
  if lakefile then IO.FS.writeFile (dir / "lakefile.toml") "name = \"p\"\n"

/-- `find?` with a crafted file as the project's `lean-toolchain`, as the one of the folder above
a project without one, and as the lakefile: at once, and nothing can run Lake. -/
def findCrafted (check : Check) : IO Unit := do
  let dir ← Ideil.Rt.IO.createTempDir
  try
    for ((what, make), i) in crafted.toList.zipIdx do
      -- the project's own file
      let own := dir / s!"own{i}"
      project own
      make (own / "lean-toolchain")
      let (ws?, ms) ← timed (find? own)
      let ws := ws?.getD default
      let problem ← ws.toolchainProblem?
      let lake ← try discard <| lakeFor ws; pure "ran" catch e => pure s!"{e}"
      check s!"find?: {what} as the project's lean-toolchain answers"
        (ws?.isSome && ws.toolchain?.isNone &&
         (match ws.origin with | .unreadable _ => true | _ => false)) s!"{repr ws.origin}"
      loadBoundTime check s!"find?: {what} as the project's lean-toolchain answers at once" ms
        (Span.ofMs 1000) (strict := true)
      check s!"find?: {what} as the project's lean-toolchain: no Lake, the external engine \
          outside the project"
        (problem.isSome && lake != "ran" && (← route ws).name == "missing" &&
         serverCwd ws (← route ws) #[] == "/") s!"{problem} {lake}"
      -- the folder above a project without one
      let up := dir / s!"up{i}"
      project (up / "p")
      make (up / "lean-toolchain")
      let (wu?, mu) ← timed (find? (up / "p"))
      let wu := wu?.getD default
      check s!"find?: {what} as the lean-toolchain above answers"
        (wu?.isSome && wu.toolchain?.isNone &&
         (match wu.origin with | .unresolved why => has why "is not read" | _ => false))
        s!"{repr wu.origin}"
      loadBoundTime check s!"find?: {what} as the lean-toolchain above answers at once" mu
        (Span.ofMs 1000) (strict := true)
      -- the lakefile
      let lf := dir / s!"lf{i}"
      project lf (lakefile := false)
      make (lf / "lakefile.toml")
      IO.FS.writeFile (lf / "lean-toolchain") s!"{ideilToolchain}\n"
      let (wl?, ml) ← timed (find? lf)
      check s!"find?: {what} as the lakefile answers" (wl?.any (·.name == s!"lf{i}"))
        s!"{repr wl?}"
      loadBoundTime check s!"find?: {what} as the lakefile answers at once" ml (Span.ofMs 1000)
        (strict := true)
    -- the trust check's root alone: no toolchain is looked up
    let (wr?, _) ← timed (engineWorkspace? (dir / "own0") (toolchain := false))
    let wr := wr?.getD default
    check "find?: the root alone (the trust check) looks up no toolchain and runs nothing"
      (wr.origin == .notRead && wr.toolchain?.isNone && (← wr.toolchainProblem?).isSome &&
       (← route wr).name == "unresolved") s!"{repr wr}"
  finally
    discard <| (Ideil.Rt.IO.removeAll dir).toBaseIO

/-! ## The project's own `lean-toolchain`, as elan reads it -/

/-- elan's forms in a project's own `lean-toolchain`, against this machine's elan home (read
only): each gives the toolchain elan would run. -/
def ownFile (check : Check) : IO Unit := do
  let installed ← match ← Ideil.Rt.elanHome? with
    | some h => ElanToolchain.installedIn h
    | none => pure #[]
  check "resolve: the short form, a channel, a linked name, nothing installed (pure)"
    (ElanToolchain.resolve "v4.8.0" #["leanprover--lean4---v4.8.0"] ==
        some "leanprover/lean4:v4.8.0" &&
     ElanToolchain.resolve "leanprover/lean4:stable"
        #["leanprover--lean4---v4.8.0", "leanprover--lean4---v4.9.0-rc1"] ==
        some "leanprover/lean4:v4.8.0" &&
     ElanToolchain.resolve "mytc" #["mytc"] == some "mytc" &&
     ElanToolchain.resolve "stable" #[] == none) ""
  let dir ← Ideil.Rt.IO.createTempDir
  try
    let cases : List (String × String) :=
      [("v4.34.1", "leanprover/lean4:v4.34.1"), ("v4.36.0", ideilToolchain),
       ("leanprover/lean4:stable",
        (ElanToolchain.resolveChannel "leanprover/lean4:stable" installed).getD
          "leanprover/lean4:stable"),
       ("v4.99.0", "leanprover/lean4:v4.99.0")]
    for ((text, want), i) in cases.zipIdx do
      let p := dir / s!"p{i}"
      project p
      IO.FS.writeFile (p / "lean-toolchain") s!"{text}\n"
      let some ws ← find? p | check s!"own lean-toolchain `{text}`: a workspace" false ""
      let r ← route ws
      let bin? ← toolchainBin? ws
      let wantRoute := if want == ideilToolchain then "own"
        else if bin?.isSome then (if r.name == "beam" then "beam" else "plain") else "missing"
      check s!"own lean-toolchain `{text}`: the toolchain elan runs ({want}), route {wantRoute}"
        (ws.toolchain? == some want && r.name == wantRoute &&
         ((← ws.toolchainProblem?).isNone == (wantRoute != "missing")))
        s!"{ws.toolchain?} {r.name}"
  finally
    discard <| (Ideil.Rt.IO.removeAll dir).toBaseIO

/-- elan's override for a folder above, and a `lean-toolchain` above, found along the real path of
a project opened through a symbolic link (a scratch elan home). -/
def realPath (check : Check) : IO Unit := do
  let dir ← IO.FS.realPath (← Ideil.Rt.IO.createTempDir)
  try
    let home := dir / "elan"
    for t in ["leanprover/lean4:v4.8.0", "leanprover/lean4:v4.34.1", ideilToolchain] do
      IO.FS.createDirAll (home / "toolchains" / Ideil.Rt.elanDirName t)
    let ov := dir / "real" / "ov"
    let tc := dir / "real" / "tc"
    IO.FS.writeFile (home / "settings.toml")
      s!"default_toolchain = \"leanprover/lean4:v4.34.1\"\n\n[overrides]\n\"{ov}\" = \
        \"leanprover/lean4:v4.8.0\"\n"
    project (ov / "p")
    project (tc / "p")
    IO.FS.writeFile (tc / "lean-toolchain") "v4.8.0\n"
    sh "ln" #["-s", (ov / "p").toString, (dir / "ovlink").toString]
    sh "ln" #["-s", (tc / "p").toString, (dir / "tclink").toString]
    let a ← ElanToolchain.forDirIn home none (dir / "ovlink")
    let b ← ElanToolchain.forDirIn home none (dir / "tclink")
    let c ← ElanToolchain.forDirIn home none (dir / "real" / "none")
    check "elan through a link: the override of the real folder above"
      (a == .ok ("leanprover/lean4:v4.8.0", s!"elan's override for {ov}")) s!"{repr a}"
    check "elan through a link: the lean-toolchain above the real folder"
      (b == .ok ("leanprover/lean4:v4.8.0", s!"the lean-toolchain of {tc}")) s!"{repr b}"
    check "elan through a link: elsewhere elan's default" (c == .ok
      ("leanprover/lean4:v4.34.1", "elan's default")) s!"{repr c}"
  finally
    discard <| (Ideil.Rt.IO.removeAll dir).toBaseIO

/-! ## The server: where, with what, and Lake -/

/-- The value `var` has in the environment a child gets with the overrides `env` (`/usr/bin/env`
run with them): `some none` when it is unset there, `none` when `env` did not answer within its
10 s limit, which no check reads as "unset". -/
def childSees (env : Array (String × Option String)) (var : String) :
    IO (Option (Option String)) := do
  let some o ← Ideil.Rt.IO.runUngated { cmd := "/usr/bin/env", env } (some 10000) | return none
  return some <|
    (o.stdout.splitOn "\n").findSome? fun l => (l.dropPrefix? s!"{var}=").map (·.toString)

/-- Working directories, environments, `lakeFor`, IDEiL's `lean`, the warning. -/
def server (check : Check) : IO Unit := do
  let ws (t? : Option String) (origin : ToolchainOrigin := .file) : Workspace :=
    { root := "/w", lakefile := "/w/lakefile.toml", name := "w", toolchain? := t?, origin }
  let w := ws (some "leanprover/lean4:v4.34.1")
  check "server cwd: the root only on the project's own toolchain with nothing to download"
    (serverCwd w .own #[] == "/w" && serverCwd w (.plain "/b") #[] == "/w" &&
     serverCwd w (.beam "/b" "/p") #[] == "/w" && serverCwd w .own #["dep"] == "/" &&
     serverCwd w (.plain "/b") #["dep"] == "/" && serverCwd w (.missing "x") #[] == "/" &&
     serverCwd w (.unresolved "x") #[] == "/") ""
  let env := toolchainEnv "/tc"
  check "server env: LEAN_SYSROOT the toolchain's, Lean's and Lake's other variables unset"
    (env.contains ("LEAN_SYSROOT", some "/tc") &&
     ["LEAN_WORKER_PATH", "LAKE", "LAKE_HOME", "LAKE_OVERRIDE_LEAN", "LEAN", "LEAN_GITHASH",
      "LEAN_PATH", "LEAN_SRC_PATH"].all fun k => env.contains (k, none)) s!"{env}"
  check "server env: the toolchain of a program by its path"
    (toolchainEnvFor "/e/toolchains/x/bin/lean" == toolchainEnv "/e/toolchains/x") ""
  let se := serverEnv "/e/toolchains/x/bin/lean" #[("LEAN_PATH", some "/p/lib")]
  check "server env: a child sees Lake's search path and the toolchain's root"
    ((← childSees se "LEAN_PATH") == some (some "/p/lib") &&
     (← childSees se "LEAN_SYSROOT") == some (some "/e/toolchains/x") &&
     (← childSees se "LEAN_WORKER_PATH") == some none && (← childSees se "LAKE") == some none) ""
  -- Lake refuses every workspace whose toolchain cannot be used
  let bad : List (String × Workspace) :=
    [("not installed", ws (some "leanprover/lean4:v4.99.0")), ("empty", ws (some "")),
     ("malformed", ws (some "two words")), ("not read", ws none (.unreadable "a FIFO")),
     ("not looked up", ws none .notRead),
     ("elan names none", ws none (.unresolved "elan has no default toolchain"))]
  for (what, b) in bad do
    let r ← try discard <| lakeFor b; pure none catch e => pure (some s!"{e}")
    check s!"lakeFor: a toolchain {what} runs no Lake" (r.isSome && r == (← b.toolchainProblem?))
      s!"{r}"
  let own ← ownLean
  check "ownLean: IDEiL's own lean by full path" (own.isAbsolute &&
    own.toString.endsWith "/bin/lean") own.toString
  let m1 ← missingWarning w "leanprover/lean4:v4.99.0"
  let m2 ← missingWarning (ws none (.unreadable "x/lean-toolchain is a symbolic link")) ""
  check "missing route: the warning says what happened and what to do"
    (has m1 "v4.99.0 is not installed" && has m1 "elan toolchain install v4.99.0" &&
     has m1 "IDEiL does not install toolchains" && has m1 "outside the project" &&
     has m2 "is a symbolic link" && has m2 "outside the project") s!"{m1} / {m2}"
  -- the shared-runtime worker: every DYLD_ variable of this process unset
  let le ← Ideil.Engine.SharedRuntime.loaderEnv
  let dyld := (← Ideil.Rt.IO.environ).filter (·.1.startsWith "DYLD_")
  check "shared runtime: the worker starts with this process's DYLD_ variables unset"
    (dyld.all fun (k, _) => le.contains (k, none)) s!"{le}"

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  reader check
  findCrafted check
  ownFile check
  realPath check
  server check

end LeanTests.ProjectToolchain
