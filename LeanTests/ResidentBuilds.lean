/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Build
import Ideil.Project.BlueprintCache
import Ideil.UI.EngineBridge
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Permits
import Ideil.UI.Panel
import LeanTests.Support.TempDir

/-!
# Resident blueprint builds

Resident blueprint builds (`vbp build --resident`), run from `LeanTests/Gui.lean`'s `main`.

1. The protocol's pure parts: the `done` line (`parseResidentDone?`), the restart line, the
   session's arguments and request lines, progress lines dimmed in the Build panel.
2. Feature detection on a project written to a temporary directory: a VersoBlueprint checkout or a
   path package (manifest or `.lake/package-overrides.json`) whose `VbpMain.lean` names
   `--resident` turns it on; an upstream one (no `--resident`) or none leaves builds one-shot, and
   `--reproducible` is still found the same way.
3. The session with a fake `lake` (a shell script speaking the protocol): the first request starts
   it and ends at its first `done` line; later requests are lines on its stdin (`build`,
   `build --full`) served by the same process; a `prepare` hint reaches an idle session and its
   reply ends no build; a failing build ends its request with the exit
   code; `vbp resident: restart` starts a new session that serves the pending request; Cancel ends
   the session (exit 130) and the next request starts a new one; a request for another workspace
   ends the session.

See `docs/design/blueprint.md`.
-/

namespace ResidentBuilds

open Ideil.Project
open LeanTests.Support (Check)
open Ideil.Core Ideil.UI

/-- Wait (up to `ms`) for a run to end; its exit code. The fake session answers in milliseconds;
the bound only stops a hang (with three suites running at once, a first answer took over 10 s). -/
def waitRun (r : Run) (ms : Nat := 60000) : IO (Option UInt32) := do
  LeanTests.Support.waitUntil (do return (← r.exitCode.get).isSome) ms (stepMs := 20)
  r.exitCode.get

/-- A fake `lake` speaking the session protocol. Every start and request is appended to `log`;
a request whose project has a `FAIL` file fails; a `RESTART` file makes the next request print
the restart line and exit 3 (the file is removed, so the new session builds normally). -/
def fakeLake (log : System.FilePath) : String :=
  "#!/bin/sh\n" ++
  s!"echo \"start $*\" >> '{log}'\n" ++
  "echo 'Blueprint: starting html-multi build'\n" ++
  "echo 'vbp resident: done exit=0 mode=full ms=5 chapters='\n" ++
  "while read -r line; do\n" ++
  s!"  echo \"request $line\" >> '{log}'\n" ++
  "  if [ -e RESTART ]; then rm -f RESTART; echo 'vbp resident: restart (lakefile.toml changed)'; \
        exit 3; fi\n" ++
  "  if [ -e SLOW ]; then sleep 30; fi\n" ++
  "  case \"$line\" in prepare*) echo 'vbp resident: Book.Chapter: setup 1 ms, elaboration 2 ms'; \
        echo 'vbp resident: done exit=0 mode=prepare ms=3 chapters=Book.Chapter'; continue ;; \
        esac\n" ++
  "  if [ -e FAIL ]; then echo 'error: blueprint/Chapter.lean:2:1: FAIL'; echo 'vbp resident: done \
        exit=1 mode=chapters ms=3 chapters=Book.Chapter'; continue; fi\n" ++
  "  case \"$line\" in\n" ++
  "    'build --full') echo 'vbp resident: done exit=0 mode=full ms=9 chapters=' ;;\n" ++
  "    *) echo 'vbp resident: elaborating Book.Chapter in-process'; echo 'vbp resident: done \
        exit=0 mode=chapters ms=2 chapters=Book.Chapter' ;;\n" ++
  "  esac\n" ++
  "done\n"

private def countLines (log : System.FilePath) (pfx : String) : IO Nat := do
  let t ← try Ideil.Rt.IO.readFile log catch _ => pure ""
  return (t.splitOn "\n").filter (·.startsWith pfx) |>.length

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- 1. protocol
  let d? := parseResidentDone? "vbp resident: done exit=0 mode=chapters ms=2230 chapters=A.B,C"
  check "resident build: the done line parses into exit, mode, time and chapters"
      (d? == some { exit := 0, mode := "chapters", ms := 2230, chapters := #["A.B", "C"] })
      s!"{repr d?}"
  check "done line: failed, no chapters"
      (parseResidentDone? "vbp resident: done exit=1 mode=full ms=7 chapters=" ==
    some { exit := 1, mode := "full", ms := 7, chapters := #[] }) ""
  check "done line: other lines are not"
      ((parseResidentDone? "vbp resident: elaborating A in-process").isNone &&
    (parseResidentDone? "Blueprint: finished emitting multi-page HTML in 390ms").isNone &&
    (parseResidentDone? "vbp resident: done mode=full").isNone) ""
  check "resident build: a restart line is recognised" (isResidentRestart "vbp resident: restart \
      (lakefile.toml changed)" &&
    !isResidentRestart "vbp resident: done exit=0 mode=full ms=1 chapters=") ""
  check "resident build: the session arguments are built"
      (residentArgs #["--reproducible"] ==
        #["exe", "vbp", "build", "--verbose", "--reproducible", "--resident"] &&
    residentArgs #[] == #["exe", "vbp", "build", "--verbose", "--resident"]) ""
  check "resident build: the request lines are build and build --full"
      (residentRequest false == "build" && residentRequest true == "build --full") ""
  check "resident build: progress lines are dimmed" (isBlueprintProgress "vbp resident: \
      elaborating A in-process" &&
    isBlueprintProgress "vbp resident: done exit=0 mode=full ms=1 chapters=") ""
  check "progress lines are not diagnostics"
    ((parseOutputFor .blueprint #["vbp resident: A.lean:1:1: error: x in-process"]).isEmpty) ""
  -- the reducer's prepare hint: once per switch to a `.lean` document while the site is served
  let st : State :=
      { docs := #[{ doc := { path := "/w/blueprint/Ch1.lean" }, buf := Buffer.ofString "a\n" }],
        cols := 140, rows := 40, isGui := true }
  let st := { st with blueprint := { detected := true }, site :=
                        { dir := "/w/_out/site/html-multi", url? := some "http://127.0.0.1:9/" } }
  let (st1, h1) := st.bpPrepareHint
  let (_, h2) := st1.bpPrepareHint
  let (_, h3) := { st with site := {} }.bpPrepareHint
  check "prepare hint: the served blueprint's .lean document, once"
      (h1 == #[.blueprint (.prepare "/w/blueprint/Ch1.lean")] &&
    h2.isEmpty && h3.isEmpty) s!"{repr h1} {repr h2}"
  let (st4, _) := st1.bpBuildEnded { seq := 1, exit := 0 }
  let (_, h4) := st4.bpPrepareHint
  check "prepare hint: again after a build ended (it may have started the session)"
    (h4 == #[.blueprint (.prepare "/w/blueprint/Ch1.lean")]) s!"{repr h4}"
  -- 2. feature detection
  let tmp := (← IO.getEnv "TMPDIR").getD "/tmp"
  let root : System.FilePath := s!"{tmp}/ideil-resident-{← LeanTests.Support.uniqueTag}"
  let vbpMain (dir : System.FilePath) (text : String) : IO Unit := do
    Ideil.Rt.IO.mkdirAll (dir / "src" / "VersoBlueprint")
    Ideil.Rt.IO.writeFile (dir / "src" / "VersoBlueprint" / "VbpMain.lean") text
  try
    Ideil.Rt.IO.mkdirAll root
    Ideil.Rt.IO.writeFile (root / "lakefile.toml") "name = \"p\"\n"
    Ideil.Rt.IO.writeFile (root / "lake-manifest.json") "{\"version\": \"1.1.0\", \"packages\": []}"
    let ws : Workspace :=
        { root, lakefile := root / "lakefile.toml", name := "p", toolchain? := none }
    check "resident build: a workspace without VersoBlueprint has no resident builder"
        (!(← BlueprintCache.residentAvailable ws)) ""
    vbpMain (root / ".lake" / "packages" / "VersoBlueprint") "| \"--reproducible\", args => …"
    check "detect: upstream-like checkout (one-shot)"
        (!(← BlueprintCache.residentAvailable ws) &&
      (← BlueprintCache.generatorFlags ws) == #["--reproducible"]) ""
    vbpMain (root / ".lake" / "packages" / "VersoBlueprint")
        "| \"--reproducible\", args => …\n| \"--resident\", args => …"
    check "detect: checkout with --resident" (← BlueprintCache.residentAvailable ws) ""
    -- a path override wins over the checkout (Lake builds the override)
    let ovr := root / "vbp-override"
    vbpMain ovr "| \"--reproducible\", args => …"
    Ideil.Rt.IO.writeFile (root / ".lake" / "package-overrides.json")
      s!"\{\"version\": \"1.3.0\", \"packages\": \
            [\{\"type\": \"path\", \"name\": \"VersoBlueprint\", \"dir\": \"{ovr}\"}]}"
    check "detect: override without --resident" (!(← BlueprintCache.residentAvailable ws)) ""
    vbpMain ovr "| \"--resident\", args => …"
    check "detect: override with --resident" (← BlueprintCache.residentAvailable ws) ""
    -- 3. the session with a fake lake
    let log := root / "lake.log"
    let lake := root / "fake-lake.sh"
    Ideil.Rt.IO.writeFile lake (fakeLake log)
    let _ ← Ideil.Rt.IO.runUngated { cmd := "/bin/chmod", args := #["+x", lake.toString] }
    let args := residentArgs #["--reproducible"]
    let (r1, m1) ← startResidentBuild (← LeanTests.Support.permit .lake) root lake args false
    let c1 ← waitRun r1
    let l1 ← r1.lines.get
    check "first request starts the session" (c1 == some 0 && m1 == "resident (new session)" &&
      l1[0]? == some s!"$ lake {" ".intercalate args.toList}" &&
      l1.any (·.startsWith "vbp resident: done exit=0 mode=full")) s!"{c1} {m1} {l1}"
    let (r2, m2) ← startResidentBuild (← LeanTests.Support.permit .lake) root lake args false
    let c2 ← waitRun r2
    let l2 ← r2.lines.get
    check "second request: same process, stdin" (c2 == some 0 && m2 == "resident" &&
      l2.any (·.startsWith "vbp resident: done exit=0 mode=chapters") &&
      !(l1.any (·.contains "mode=chapters")) &&
      (← countLines log "start") == 1 && (← countLines log "request build") == 1) s!"{c2} {m2} {l2}"
    -- a prepare hint: sent to the idle session (path relative to the root); its reply ends no build
    let sentHint ← prepareResident root (root / "blueprint" / "Chapter.lean").toString
    let (r2b, _) ← startResidentBuild (← LeanTests.Support.permit .lake) root lake args false
    let c2b ← waitRun r2b
    check "prepare hint: sent, its reply is not the next build's end"
        (sentHint && c2b == some 0 &&
      (← countLines log "request prepare blueprint/Chapter.lean") == 1 &&
      (← r2b.lines.get).any (·.contains "mode=chapters") &&
      !(← r2b.lines.get).any (·.contains "mode=prepare")) s!"{sentHint} {c2b}"
    check "prepare hint: not to another workspace's session"
        (!(← prepareResident (root / "x") "a.lean")) ""
    let (r3, _) ← startResidentBuild (← LeanTests.Support.permit .lake) root lake args true
    let c3 ← waitRun r3
    check "resident build: a full request runs one full build"
        (c3 == some 0 && (← countLines log "request build --full") == 1 &&
      (← r3.lines.get).any (·.contains "mode=full")) s!"{c3}"
    Ideil.Rt.IO.writeFile (root / "FAIL") ""
    let (r4, _) ← startResidentBuild (← LeanTests.Support.permit .lake) root lake args false
    let c4 ← waitRun r4
    let errs := parseOutputFor .blueprint (← r4.lines.get)
    check "failing build: exit and the error line" (c4 == some 1 && errs.size == 1 &&
      (← countLines log "start") == 1) s!"{c4} {errs.size}"
    let _ ← Ideil.Rt.IO.runUngated { cmd := "/bin/rm", args := #["-f", (root / "FAIL").toString] }
    Ideil.Rt.IO.writeFile (root / "RESTART") ""
    let (r5, _) ← startResidentBuild (← LeanTests.Support.permit .lake) root lake args false
    let c5 ← waitRun r5
    check "restart: a new session serves the request"
        (c5 == some 0 && (← countLines log "start") == 2 &&
      (← r5.lines.get).any (·.startsWith "vbp resident: restart")) s!"{c5} {← r5.lines.get}"
    Ideil.Rt.IO.writeFile (root / "SLOW") ""
    let asked ← countLines log "request"
    let (r6, _) ← startResidentBuild (← LeanTests.Support.permit .lake) root lake args false
    -- (the cancel comes once the session has the request and holds it)
    LeanTests.Support.waitUntil (return (← countLines log "request") > asked) 10000
    r6.cancel
    let c6 ← waitRun r6
    let _ ← Ideil.Rt.IO.runUngated { cmd := "/bin/rm", args := #["-f", (root / "SLOW").toString] }
    check "cancel ends the session (130)"
        (c6 == some 130 && (← r6.lines.get).back? == some "cancelled") s!"{c6}"
    let (r7, m7) ← startResidentBuild (← LeanTests.Support.permit .lake) root lake args false
    let c7 ← waitRun r7
    check "after a cancel: a new session" (c7 == some 0 && m7 == "resident (new session)" &&
      (← countLines log "start") == 3) s!"{c7} {m7}"
    let other := root / "other"
    Ideil.Rt.IO.mkdirAll other
    let (r8, m8) ← startResidentBuild (← LeanTests.Support.permit .lake) other lake args false
    let c8 ← waitRun r8
    check "another workspace: its own session" (c8 == some 0 && m8 == "resident (new session)" &&
      (← countLines log "start") == 4) s!"{c8} {m8}"
    stopResident
    -- The idle timeout ends a session nobody asked anything for a while; its stdin is closed
    -- once (the next session's pipe may reuse the number)
    residentIdleTest.set (some (some 600))
    let (r9, m9) ← startResidentBuild (← LeanTests.Support.permit .lake) root lake args false
    let c9 ← waitRun r9
    let live9 ← residentSession.get
    let alive9Now : IO Bool := match live9 with | some s => s.alive.get | none => pure true
    -- (the session ends by itself after its idle time: a wait for that state. The watchdog takes
    -- the session off `residentSession` before it closes its stdin and sends SIGTERM, so the
    -- process can still be alive just after; the wait is for both)
    LeanTests.Support.waitUntil
      (return (← residentSession.get).isNone && !(← alive9Now)) 10000
    let after ← residentSession.get
    let alive9 ← alive9Now
    check "resident idle: the session ends after the idle time (no request)"
      (c9 == some 0 && m9 == "resident (new session)" && live9.isSome && after.isNone && !alive9)
          s!"{c9} {m9} {after.isSome} {alive9}"
    for i in [0:3] do
      let (r10, m10) ← startResidentBuild (← LeanTests.Support.permit .lake) root lake args false
      let c10 ← waitRun r10
      check s!"resident idle: the next build starts a new session ({i})"
          (c10 == some 0 && m10 == "resident (new session)") s!"{m10}"
      LeanTests.Support.waitUntil (return (← residentSession.get).isNone) 10000
    residentIdleTest.set (some none)
    stopResident
    residentIdleTest.set none
  finally
    try Ideil.Rt.IO.removeAll root catch _ => pure ()

end ResidentBuilds
