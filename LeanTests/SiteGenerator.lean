/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.CodeSite
import LeanTests.CodeSiteUi
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Permits

/-!
# The blueprint site generator IDEiL runs

Run from `LeanTests/Gui.lean`'s `main` (`ideil-gui-test`; one unit, `SiteGenerator.run`):

1. **Which generator** (`SiteGenerator.locateWith`): `IDEIL_BLUEPRINT_GENERATOR` first (`off`
   names none); then the app's generator, the shared-runtime launcher with
   `Frameworks/libideil_vbp.dylib`, on runtime libraries that pass the check (the installed
   toolchain's) and not on ones that do not (the message says why, and the project's own `vbp` is
   used when there is one); a `vbp` beside the program; the project's own; none.
2. **Graphviz on the PATH** (`dotOnPath?`): a stand-in `dot` found in the second folder of the
   path, a folder named `dot` skipped, none on a path without one.
3. **The build message's clause** (`layoutNote`, `Output`): Graphviz, the page, the page after
   the generator's warning; the output keeps its last 20 lines and the warning.
4. **The run** (`CodeSite.runGenerator`, a stand-in generator script): the kernel replay's
   environment (`replayEnv`: the record, the worker; `replayRecordEnv` for a blueprint build),
   its lines as they come and its last one in the build message (`replayNote`); Build: Cancel ends
   the
   generator and a process it started (its process group); the launcher's arguments
   come before `code-site`; the generator gets the `PATH` given, and the message's clause follows
   it: a `PATH` with a stand-in `dot` (Graphviz), one without (the page), and one whose `dot` the
   generator cannot run (the page, after its warning); the app's generator gets the bundle's math
   font folder in its environment (`mathFontsDir?`), another generator none; a failing
   generator's last line.
5. **The message line** (the reducer): after Blueprint: Open generated the site, the build message
   with its Graphviz clause goes with the open and is on the message line once the tab is open.
-/

namespace LeanTests.SiteGenerator

open LeanTests.Support (Check withTempDir evs cmd hasJob)
open Ideil.Project.SiteGenerator

/-- Writes `text` to `p` (its folder created) and makes it executable when `exec`. -/
def put (p : System.FilePath) (text : String) (exec := false) : IO Unit := do
  if let some d := p.parent then IO.FS.createDirAll d
  IO.FS.writeFile p text
  if exec then
    IO.setAccessRights p { user := { read := true, write := true, execution := true } }

/-- A run's answer as text: `ok: <clause>` or `error: <message>`. -/
def shown (r : Except String String) : String :=
  match r with
  | .ok s => s!"ok: {s}"
  | .error e => s!"error: {e}"

/-- The origin and command of a located generator, or its message. -/
def describe (r : Except String Generator) : String :=
  match r with
  | .ok g => s!"{repr g.origin} {g.cmd} {g.pre}"
  | .error e => e

private def lookup (check : Check) : IO Unit := withTempDir fun tmp => do
  let tmp ← IO.FS.realPath tmp
  let proj := tmp / "proj"
  IO.FS.createDirAll proj
  let bare := tmp / "bare" / "MacOS"
  IO.FS.createDirAll bare
  let noLibs := tmp / "nolibs"
  IO.FS.createDirAll noLibs
  -- the variable wins; `off` names none
  let r ← locateWith (some "/opt/gen/vbp") proj bare noLibs
  check "generator: the IDEIL_BLUEPRINT_GENERATOR variable is used first"
    (match r with | .ok g => g.origin == .variable && g.cmd == "/opt/gen/vbp" | _ => false)
    (describe r)
  let r ← locateWith (some "off") proj bare noLibs
  check "generator: IDEIL_BLUEPRINT_GENERATOR=off names none"
    (match r with | .error e => e == missingMessage none | _ => false) (describe r)
  -- no generator anywhere
  let r ← locateWith none proj bare noLibs
  check "generator: none in the app or the project: the message"
    (match r with | .error e => e == missingMessage none | _ => false) (describe r)
  -- the project's own
  put (projectGenerator proj) "#!/bin/sh\n" (exec := true)
  let r ← locateWith none proj bare noLibs
  check "generator: the project's own VersoBlueprint build"
    (match r with | .ok g => g.origin == .project && g.cmd == projectGenerator proj | _ => false)
    (describe r)
  -- the app's: the launcher with the library in ../Frameworks
  let app := tmp / "IDEiL.app" / "Contents"
  put (app / "MacOS" / "ideil-engine-rt") "#!/bin/sh\n" (exec := true)
  put (app / "Frameworks" / libName) "not a library"
  let real ← (try some <$> ((·  / "lib" / "lean") <$> Ideil.Rt.sysroot) catch _ => pure none)
  if let some libDir := real then
    if System.Platform.isOSX && !Ideil.Engine.SharedRuntime.buildPins.isEmpty then
      let r ← locateWith none proj (app / "MacOS") libDir
      check "generator: the app's, on the installed toolchain's checked runtime, before the \
        project's"
        (match r with
          | .ok g => g.origin == .app && g.cmd == app / "MacOS" / "ideil-engine-rt" &&
              g.pre == #[libDir.toString, (app / "Frameworks" / libName).toString]
          | _ => false) (describe r)
  -- a runtime that fails the check: the project's own, else the message with the reason
  let r ← locateWith none proj (app / "MacOS") noLibs
  check "generator: the app's on an unchecked runtime is skipped for the project's"
    (match r with | .ok g => g.origin == .project | _ => false) (describe r)
  IO.FS.removeFile (projectGenerator proj)
  let r ← locateWith none proj (app / "MacOS") noLibs
  check "generator: the app's on a runtime that fails the check: the message says why"
    (match r with
      | .error e => e.startsWith (missingMessage none) &&
          (e.splitOn "IDEiL's own generator cannot run: the runtime library").length == 2 &&
          (e.splitOn noLibs.toString).length == 2
      | _ => false) (describe r)
  -- a plain `vbp` beside the program
  put (bare / "vbp") "#!/bin/sh\n" (exec := true)
  let r ← locateWith none proj bare noLibs
  check "generator: a vbp beside the program"
    (match r with
      | .ok g => g.origin == .app && g.cmd == bare / "vbp" && g.pre.isEmpty
      | _ => false)
    (describe r)

private def graphviz (check : Check) : IO Unit := withTempDir fun tmp => do
  let tmp ← IO.FS.realPath tmp
  let a := tmp / "a"
  IO.FS.createDirAll (a / "dot")
  put (tmp / "b" / "dot") "#!/bin/sh\n" (exec := true)
  let found ← dotOnPath? s!"{a}::{tmp / "b"}:/usr/bin"
  check "graphviz: a stand-in dot on the PATH (a folder named dot skipped)"
    (found == some (tmp / "b" / "dot")) s!"{found}"
  let none' ← dotOnPath? s!"{a}"
  check "graphviz: no dot on the PATH" none'.isNone s!"{none'}"
  let out := (List.range 25).foldl (fun o i => o.push s!"line {i}") ({} : Output)
  let warned := out.push "Blueprint graph: no Graphviz `dot`; the page lays the graph out"
  let replayed := (warned.push "Kernel replay: 1 of 3 modules to replay").push
    "Kernel replay: rejected (A.B)"
  check "replay: the last kernel replay line, and its clause in the build message"
    (replayed.replay? == some "rejected (A.B)" && warned.replay?.isNone &&
      replayNote replayed == "; kernel replay: rejected (A.B)" && replayNote warned == "")
    s!"{replayed.replay?}"
  check "graphviz: the output keeps 20 lines and the generator's warning"
    (out.tail.size == 20 && out.tail[0]! == "line 5" && !out.pageLayout && warned.pageLayout) ""
  let d : System.FilePath := "/opt/homebrew/bin/dot"
  check "graphviz: the build message's clause"
    (layoutNote (some d) {} == "the graph was laid out with Graphviz (/opt/homebrew/bin/dot)" &&
      layoutNote none {} == "the graph is laid out in the page (no Graphviz `dot` on the PATH)" &&
      layoutNote (some d) warned ==
        "the graph is laid out in the page (Graphviz at /opt/homebrew/bin/dot did not run)")
    (layoutNote (some d) warned)

/-- A stand-in generator: records its arguments and `PATH`, prints the generator's warning when
no `dot` it can run is on the `PATH`, and writes a page. -/
def fakeGenerator (log : System.FilePath) : String :=
  s!"#!/bin/sh\nprintf '%s\\n' \"$@\" > '{log}'\necho \"PATH=$PATH\" >> '{log}'\n\
  echo \"FONTS=$VERSO_BLUEPRINT_MATH_FONTS\" >> '{log}'\n\
  command -v dot >/dev/null 2>&1 || \
  echo 'Blueprint graph: no Graphviz `dot`; the page lays the graph out' >&2\n\
  mkdir -p \"$7/html-multi\" && echo '<html></html>' > \"$7/html-multi/index.html\"\n"

private def runs (check : Check) : IO Unit := withTempDir fun tmp => do
  let tmp ← IO.FS.realPath tmp
  let proj := tmp / "proj"
  IO.FS.createDirAll proj
  let log := tmp / "args.txt"
  let gen := tmp / "gen.sh"
  put gen (fakeGenerator log) (exec := true)
  put (tmp / "standin" / "dot") "#!/bin/sh\nexit 0\n" (exec := true)
  put (tmp / "noexec" / "dot") "not a program"
  let data := tmp / "data.json"
  put data "{}"
  let g : Generator := { cmd := gen, origin := .variable }
  let r ← Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    g proj data (tmp / "out")
    (path? := some s!"/usr/bin:/bin:{tmp / "standin"}")
  let lines := (← IO.FS.readFile log).splitOn "\n"
  check "run: a PATH with a stand-in dot: Graphviz, and the generator gets that PATH"
    (shown r == "ok: " ++ s!"the graph was laid out with Graphviz ({tmp / "standin" / "dot"})" &&
      lines.contains s!"PATH=/usr/bin:/bin:{tmp / "standin"}" && lines[0]? == some "code-site")
    s!"{shown r} {lines}"
  let r ← Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    g proj data (tmp / "out")
    (path? := some "/usr/bin:/bin")
  check "run: a PATH without dot: the page lays the graph out"
    (shown r == "ok: the graph is laid out in the page (no Graphviz `dot` on the PATH)")
    (shown r)
  let r ← Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    g proj data (tmp / "out")
    (path? := some s!"/usr/bin:/bin:{tmp / "noexec"}")
  check "run: a dot the generator cannot run: the page, after its warning"
    (shown r == "ok: " ++ s!"the graph is laid out in the page (Graphviz at \
      {tmp / "noexec" / "dot"} did \
      not run)") (shown r)
  -- the launcher's two paths come before the generator's own arguments
  let launched : Generator := { cmd := "/bin/sh", pre := #[gen.toString], origin := .app }
  let r ← Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    launched proj data (tmp / "out")
    (path? := some "/usr/bin:/bin")
  let lines := (← IO.FS.readFile log).splitOn "\n"
  check "run: the launcher's arguments before code-site"
    (r.toOption.isSome && lines.take 3 == ["code-site", "--data", data.toString]) s!"{lines}"
  -- the app's generator is given the bundle's math fonts; any other generator is not
  let app := tmp / "IDEiL.app" / "Contents"
  put (app / "MacOS" / "gen.sh") (fakeGenerator log) (exec := true)
  let appGen : Generator := { cmd := app / "MacOS" / "gen.sh", origin := .app }
  let none' ← mathFontsDir? appGen
  let fonts := app / mathFontsFolder
  put (fonts / "NewCMMath-Book.otf") "a font"
  let found ← mathFontsDir? appGen
  let other ← mathFontsDir? { appGen with origin := .project }
  check "fonts: the app's generator's font folder, when the bundle has the math font"
    (none'.isNone && found == some fonts && other.isNone) s!"{none'} {found} {other}"
  let r ← Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    appGen proj data (tmp / "out") (path? := some "/usr/bin:/bin")
  let lines := (← IO.FS.readFile log).splitOn "\n"
  check "run: the app's generator gets the font folder in its environment"
    (r.toOption.isSome && lines.contains s!"FONTS={fonts}") s!"{shown r} {lines}"
  let r ← Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    g proj data (tmp / "out") (path? := some "/usr/bin:/bin")
  let lines := (← IO.FS.readFile log).splitOn "\n"
  check "run: another generator's environment has no font folder from IDEiL"
    (r.toOption.isSome && lines.contains "FONTS=") s!"{shown r} {lines}"
  -- the kernel replay's environment: its record beside the site, its worker the generator as
  -- IDEiL starts it (the launcher's two paths first), its time inside the generator's
  let env ← Ideil.Project.CodeSite.replayEnv
    { cmd := "/app/rt", pre := #["/tc/lib/lean", "/app/gen.dylib"], origin := .app } "/cache/x"
    600000
  check "replay: the record beside the site, the worker with the launcher's paths"
    (env.contains (Ideil.Project.CodeSite.replayRecordVar, some "/cache/x/kernel-replay.json") &&
      env.contains (Ideil.Project.CodeSite.replayWorkerVar,
        some "/app/rt\n/tc/lib/lean\n/app/gen.dylib") &&
      (env.contains (Ideil.Project.CodeSite.replaySecondsVar, some "480") ||
        (← IO.getEnv Ideil.Project.CodeSite.replaySecondsVar).isSome)) s!"{env}"
  -- a blueprint build's record: in IDEiL's blueprint cache, and none when that cache is off (the
  -- test build's), never the generator's own place in the user's cache folder
  let env ← Ideil.Project.replayRecordEnv
  check "replay: a blueprint build's record is IDEiL's, or none"
    (env == #[(Ideil.Project.replayRecordVar, some "")] ||
      (← IO.getEnv Ideil.Project.replayRecordVar).isSome) s!"{env}"
  -- the kernel replay's lines: each one told as it comes, the last in the build message
  put gen "#!/bin/sh\necho 'Kernel replay: 2 of 2 modules to replay' >&2\n\
    echo 'Kernel replay: accepted, 2 modules' >&2\necho 'written'\n" (exec := true)
  let seen ← IO.mkRef (#[] : Array String)
  let r ← Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    g proj data (tmp / "out") (path? := some "/usr/bin:/bin")
    (onLine := fun l => seen.modify (·.push l))
  let seen ← seen.get
  check "run: the kernel replay's lines as they come, and its outcome in the build message"
    (shown r == "ok: the graph is laid out in the page (no Graphviz `dot` on the PATH); \
        kernel replay: accepted, 2 modules" &&
      seen.contains "Kernel replay: 2 of 2 modules to replay") s!"{shown r} {seen}"
  -- Build: Cancel ends the generator and what it started (a stand-in for a checker process)
  let pids := tmp / "pids.txt"
  put gen s!"#!/bin/sh\nsleep 60 &\necho $! > '{pids}'\necho $$ >> '{pids}'\nwait\n"
    (exec := true)
  Ideil.Project.CodeSite.clearCancel proj
  let start ← IO.monoMsNow
  let run ← IO.asTask (Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    g proj data (tmp / "out") (path? := some "/usr/bin:/bin"))
  let readPids : IO (List Nat) := do
    return ((← (try IO.FS.readFile pids catch _ => pure "")).splitOn "\n").filterMap (·.toNat?)
  for _ in [0:100] do
    if (← readPids).length ≥ 2 then break
    IO.sleep 50
  let started ← readPids
  Ideil.Project.CodeSite.cancel proj
  let r ← IO.ofExcept (← IO.wait run)
  let elapsed := (← IO.monoMsNow) - start
  IO.sleep 200
  let alive ← started.filterM fun pid => do
    return (← (try some <$> Ideil.Rt.IO.sysKill pid.toUInt64 0 catch _ => pure none)).isSome
  Ideil.Project.CodeSite.clearCancel proj
  check "run: Build: Cancel ends the generator and the processes it started"
    (shown r == s!"error: {Ideil.Project.CodeSite.cancelledText}" && started.length == 2 &&
      alive.isEmpty && elapsed < 30000) s!"{shown r} {started} alive {alive}"
  put gen "#!/bin/sh\necho 'the last line' >&2\nexit 3\n" (exec := true)
  let r ← Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    g proj data (tmp / "out") (path? := some "/usr/bin")
  check "run: a failing generator: its exit code and last line"
    (shown r == "error: the generator exited with code 3: the last line") (shown r)

private def shown' (check : Check) : IO Unit := do
  let msg := "Blueprint generated from the code: 3 declarations in 1 modules; the graph is laid \
    out in the page (no Graphviz `dot` on the PATH)"
  let (s, _) := cmd LeanTests.CodeSiteUi.plain .blueprintOpen
  let (s, _) := LeanTests.CodeSiteUi.checked s none
  let (s, c) := evs s [.app (.codeSiteDone "/w/proj" true false msg
    (some LeanTests.CodeSiteUi.siteDir))]
  check "message: the build message goes with the open while the generated site is served"
    ((s.site.pending?.bind (·.note?)) == some msg && hasJob c (· matches .serveCodeSite ..))
    s.message
  let (s, _) := evs s [.app (.siteServed LeanTests.CodeSiteUi.siteDir
    (some "http://127.0.0.1:8200/") "")]
  check "message: the build message replaces the opening message once the tab is open"
    (s.message == msg && (s.curWeb?.map (·.url)) == some "http://127.0.0.1:8200/") s.message

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  lookup check
  graphviz check
  runs check
  shown' check

end LeanTests.SiteGenerator
