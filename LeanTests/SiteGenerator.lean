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
2. **The output** (`Output`, `replayNote`): the last 20 lines, the last kernel replay line and its
   clause in the build message.
3. **The run** (`CodeSite.runGenerator`, a stand-in generator script): the arguments are
   `code-site` and its options, none about the graph (the generator lays it out and draws it
   itself) and none naming a layout program; the build message has no clause on the graph's layout
   whatever `dot` is on the `PATH`; the kernel replay's environment (`replayEnv`: the record, the
   worker, no checker named by the environment unless a test hook names a stand-in, no inherited
   `LEAN_SYSROOT`; `replayRecordEnv` for a blueprint build), its lines as they come and its last
   one in the build message (`replayNote`); Build: Cancel ends the generator and a process it
   started (its process group); the launcher's arguments come before `code-site`; the app's
   generator gets the bundle's math font folder in its environment (`mathFontsDir?`), another
   generator none; a failing generator's last line.
4. **A fresh site** (`CodeSite.replaceSite`): a generation's site replaces the earlier one whole:
   a file only the earlier generation wrote is gone, the new pages are in place, nothing is left
   beside them.
5. **The message line** (the reducer): after Blueprint: Open generated the site, the build message
   goes with the open and is on the message line once the tab is open.
-/

namespace LeanTests.SiteGenerator

open LeanTests.Support (Check withTempDir evs cmd hasJob Span Stamp loadBoundTime)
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

private def output (check : Check) : IO Unit := do
  let out := (List.range 25).foldl (fun o i => o.push s!"line {i}") ({} : Output)
  let replayed := (out.push
    "Kernel replay: checking 3 constants (1 MiB, 2 declaration records) with con-leche").push
    "Kernel replay: con-leche (Lean 4.36.0) rejected this build: (A.B)"
  check "replay: the last kernel replay line, and its clause in the build message"
    (replayed.replay? == some "con-leche (Lean 4.36.0) rejected this build: (A.B)" &&
      out.replay?.isNone && replayNote out == "" && replayNote replayed ==
        "; kernel replay: con-leche (Lean 4.36.0) rejected this build: (A.B)")
    s!"{replayed.replay?}"
  -- an acceptance beside sources that changed since the build is the compiled build's: the build
  -- message says so as the site does, never in the bare form; other clauses stay as written
  let bare := "; kernel replay: accepted by both checkers, 9 constants"
  let own := "; kernel replay: both checkers accepted the compiled build (9 constants), not the \
    sources: they changed since that build (Demo.Basic in Demo/Basic.lean); build it again after \
    an edit"
  let rejected := "; kernel replay: con-leche (Lean 4.36.0) rejected this build: (A.B)"
  check "replay: an acceptance beside changed sources is the compiled build's, not the bare form"
    (qualifyReplay bare true == "; kernel replay: both checkers accepted the compiled build \
      (9 constants), not the sources: they changed since that build or are not known to match \
      it; build it again after an edit" &&
      qualifyReplay bare false == bare && qualifyReplay own true == own &&
      qualifyReplay rejected true == rejected && qualifyReplay "" true == "")
    (qualifyReplay bare true)
  -- the page's own record of changed sources, from its tags, never from a sentence
  let band (attrs : String) : String :=
    s!"<div class=\"bp_project_stats\" data-bp-schema-version=\"11\"><p class=\"bp_stats_lead\" \
      data-bp-replay=\"accepted\">Accepted</p>{attrs}</div>"
  check "replay: the stats page's record of sources that changed since the build"
    (Ideil.UI.SiteMarks.sourcesChanged
        (band "<div class=\"bp_stats_replay_source_changed\"><p>2 modules</p></div>") &&
      Ideil.UI.SiteMarks.sourcesChanged (band "<p data-bp-replay=\"changed\">x</p>") &&
      Ideil.UI.SiteMarks.sourcesChanged (band "<p data-bp-replay-sources=\"changed\">x</p>") &&
      !Ideil.UI.SiteMarks.sourcesChanged (band "") &&
      !Ideil.UI.SiteMarks.sourcesChanged
        (band "<p>class=\"bp_stats_replay_source_changed\"</p>\
          <!-- <div class=\"bp_stats_replay_source_changed\"> -->"))
    ""
  check "output: the last 20 lines are kept"
    (out.tail.size == 20 && out.tail[0]! == "line 5" && replayed.tail.back? ==
      some "Kernel replay: con-leche (Lean 4.36.0) rejected this build: (A.B)") s!"{out.tail}"

/-- A stand-in generator: records its arguments, its `PATH` and its font folder, and writes a
page. -/
def fakeGenerator (log : System.FilePath) : String :=
  s!"#!/bin/sh\nprintf '%s\\n' \"$@\" > '{log}'\necho \"PATH=$PATH\" >> '{log}'\n\
  echo \"FONTS=$VERSO_BLUEPRINT_MATH_FONTS\" >> '{log}'\n\
  echo \"CHECKERS=$\{VERSO_BLUEPRINT_CON_LECHE-unset}:$\{VERSO_BLUEPRINT_CON_RON-unset}:\
  $\{VERSO_BLUEPRINT_KERNEL_CHECKER-unset}:$\{LEAN_SYSROOT-unset}\" >> '{log}'\n\
  mkdir -p \"$7/html-multi\" && echo '<html></html>' > \"$7/html-multi/index.html\"\n"

private def runs (check : Check) : IO Unit := withTempDir fun tmp => do
  let tmp ← IO.FS.realPath tmp
  let proj := tmp / "proj"
  IO.FS.createDirAll proj
  let log := tmp / "args.txt"
  let gen := tmp / "gen.sh"
  put gen (fakeGenerator log) (exec := true)
  let data := tmp / "data.json"
  put data "{}"
  let g : Generator := { cmd := gen, origin := .variable }
  let r ← Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    g proj data (tmp / "out")
  let lines := (← IO.FS.readFile log).splitOn "\n"
  let args := lines.takeWhile (!·.startsWith "PATH=")
  check "run: code-site and its options, none about the graph or a layout program"
    (args == ["code-site", "--data", data.toString, "--root", proj.toString, "--output",
        (tmp / "out").toString, "--reproducible"] &&
      !args.any fun a => a.startsWith "--graph" || a.startsWith "--no-graph" || a == "dot")
    s!"{args}"
  check "run: the build message has no clause on the graph's layout"
    (shown r == "ok: ") (shown r)
  -- the launcher's two paths come before the generator's own arguments
  let launched : Generator := { cmd := "/bin/sh", pre := #[gen.toString], origin := .app }
  let r ← Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    launched proj data (tmp / "out")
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
    appGen proj data (tmp / "out")
  let lines := (← IO.FS.readFile log).splitOn "\n"
  check "run: the app's generator gets the font folder in its environment"
    (r.toOption.isSome && lines.contains s!"FONTS={fonts}") s!"{shown r} {lines}"
  let r ← Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    g proj data (tmp / "out")
  let lines := (← IO.FS.readFile log).splitOn "\n"
  check "run: another generator's environment has no font folder from IDEiL"
    (r.toOption.isSome && lines.contains "FONTS=") s!"{shown r} {lines}"
  -- the generator gets no checker from the environment IDEiL was started with; a test hook names
  -- a stand-in checker, and only in the test build (the product reads no hook)
  check "run: the generator is given no checker and no other Lean installation"
    (lines.any (·.startsWith "CHECKERS=unset:unset:unset:")) s!"{lines}"
  let saved ← Ideil.Rt.TestHooks.table.get
  Ideil.Rt.TestHooks.table.set (some {
    read := fun h => pure <| match h with
      | .siteConLeche => some "/stand/in/con-leche"
      | .siteConRon => some "/stand/in/con-ron"
      | _ => none
    names := #[] })
  let hooked ← Ideil.Project.replayCheckerEnv
  Ideil.Rt.TestHooks.table.set none
  let product ← Ideil.Project.replayCheckerEnv
  Ideil.Rt.TestHooks.table.set saved
  check "replay: a test hook's stand-in checker reaches the generator; none in the product"
    (hooked == #[("VERSO_BLUEPRINT_CON_LECHE", some "/stand/in/con-leche"),
        ("VERSO_BLUEPRINT_CON_RON", some "/stand/in/con-ron"),
        ("VERSO_BLUEPRINT_KERNEL_CHECKER", none)] &&
      product == Ideil.Project.replayCheckerVars.map (·, none)) s!"{hooked} {product}"
  -- the kernel replay's environment: its record beside the site, its worker the generator as
  -- IDEiL starts it (the launcher's two paths first), its time inside the generator's, and no
  -- checker named by the environment IDEiL was started with (the hooks are unset here)
  let env ← Ideil.Project.CodeSite.replayEnv
    { cmd := "/app/rt", pre := #["/tc/lib/lean", "/app/gen.dylib"], origin := .app } "/cache/x"
    600000
  check "replay: the record beside the site, the worker with the launcher's paths"
    (env.contains (Ideil.Project.CodeSite.replayRecordVar,
        some "/cache/x/kernel-replay-checkers.json") &&
      env.contains (Ideil.Project.CodeSite.replayWorkerVar,
        some "/app/rt\n/tc/lib/lean\n/app/gen.dylib") &&
      (env.contains (Ideil.Project.CodeSite.replaySecondsVar, some "480") ||
        (← IO.getEnv Ideil.Project.CodeSite.replaySecondsVar).isSome)) s!"{env}"
  check "replay: the checker variables are removed unless a test hook names them"
    (Ideil.Project.replayCheckerVars.all fun v => env.contains (v, none)) s!"{env}"
  check "replay: no LEAN_SYSROOT is inherited for a project whose Lean is not installed"
    (Ideil.Project.CodeSite.sysrootEnv none == #[("LEAN_SYSROOT", none)] &&
      Ideil.Project.CodeSite.sysrootEnv (some "/tc") == #[("LEAN_SYSROOT", some "/tc")]) ""
  -- a blueprint build's record: in IDEiL's blueprint cache, and none when that cache is off (the
  -- test build's), never the generator's own place in the user's cache folder nor a file the
  -- environment names; its checkers are the project's
  let env ← Ideil.Project.replayRecordEnv
  check "replay: a blueprint build's record is IDEiL's, or none, and names no checker"
    (env.contains (Ideil.Project.replayRecordVar, some "") &&
      Ideil.Project.replayCheckerVars.all fun v => env.contains (v, none)) s!"{env}"
  -- the kernel replay's lines: each one told as it comes, the last in the build message
  put gen "#!/bin/sh\n\
    echo 'Kernel replay: checking 9 constants (1 MiB, 4 declaration records) with con-leche' >&2\n\
    echo 'Kernel replay: con-leche ran for 1 s, at most 20 MiB of memory' >&2\n\
    echo 'Kernel replay: accepted by both checkers, 9 constants' >&2\necho 'written'\n"
    (exec := true)
  let seen ← IO.mkRef (#[] : Array String)
  let r ← Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    g proj data (tmp / "out")
    (onLine := fun l => seen.modify (·.push l))
  let seen ← seen.get
  check "run: the kernel replay's lines as they come, and its outcome in the build message"
    (shown r == "ok: ; kernel replay: accepted by both checkers, 9 constants" &&
      seen.contains "Kernel replay: con-leche ran for 1 s, at most 20 MiB of memory")
    s!"{shown r} {seen}"
  -- Build: Cancel ends the generator and what it started (a stand-in for a checker process)
  let pids := tmp / "pids.txt"
  put gen s!"#!/bin/sh\nsleep 60 &\necho $! > '{pids}'\necho $$ >> '{pids}'\nwait\n"
    (exec := true)
  Ideil.Project.CodeSite.clearCancel proj
  let start ← Stamp.now
  let run ← IO.asTask (Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    g proj data (tmp / "out"))
  let readPids : IO (List Nat) := do
    return ((← (try IO.FS.readFile pids catch _ => pure "")).splitOn "\n").filterMap (·.toNat?)
  for _ in [0:100] do
    if (← readPids).length ≥ 2 then break
    IO.sleep 50
  let started ← readPids
  Ideil.Project.CodeSite.cancel proj
  let r ← IO.ofExcept (← IO.wait run)
  let elapsed ← start.elapsed
  IO.sleep 200
  let alive ← started.filterM Ideil.Rt.IO.processExists
  Ideil.Project.CodeSite.clearCancel proj
  check "run: Build: Cancel ends the generator and the processes it started"
    (shown r == s!"error: {Ideil.Project.CodeSite.cancelledText}" && started.length == 2 &&
      alive.isEmpty) s!"{shown r} {started} alive {alive}"
  -- the stand-in's own child sleeps 60 s: a run that ends well before that was cancelled
  loadBoundTime check "run: Build: Cancel ends the generator well before its child's 60 s"
    elapsed (Span.ofMs 30000) (strict := true)
  put gen "#!/bin/sh\necho 'the last line' >&2\nexit 3\n" (exec := true)
  let r ← Ideil.Project.CodeSite.runGenerator (← LeanTests.Support.permit .blueprint)
    g proj data (tmp / "out")
  check "run: a failing generator: its exit code and last line"
    (shown r == "error: the generator exited with code 3: the last line") (shown r)

/-- A generation's site replaces the earlier one whole (`replaceSite`). -/
private def fresh (check : Check) : IO Unit := withTempDir fun tmp => do
  let folder ← IO.FS.realPath tmp
  put (folder / "site" / "html-multi" / "gone" / "index.html") "a module that is gone"
  put (folder / "site" / "vendor" / "old.js") "an earlier generator's file"
  put (Ideil.Project.CodeSite.nextSite folder / "html-multi" / "index.html") "<html></html>"
  Ideil.Project.CodeSite.replaceSite folder
  let gone ← System.FilePath.pathExists (folder / "site" / "html-multi" / "gone")
  let old ← System.FilePath.pathExists (folder / "site" / "vendor")
  let page ← System.FilePath.pathExists (folder / "site" / "html-multi" / "index.html")
  let left ← (← folder.readDir).mapM fun e => pure e.fileName
  check "fresh: the new site replaces the earlier one, nothing of it left"
    (!gone && !old && page && left == #["site"]) s!"{gone} {old} {page} {left}"

private def shown' (check : Check) : IO Unit := do
  let msg := "Blueprint generated from the code: 3 declarations in 1 modules; \
    kernel replay: accepted by both checkers, 12 constants"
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
  output check
  runs check
  fresh check
  shown' check

end LeanTests.SiteGenerator
