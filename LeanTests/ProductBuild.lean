/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Script
import Ideil.Project.Trust
import Ideil.Project.Viewer
import Ideil.Project.SiteGenerator
import Ideil.Project.Build
import Ideil.Engine.SharedRuntime
import Ideil.Rt.TestBuild
import Ideil.UI.App
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import LeanTests.Support.Check

/-!
# The product honours no test hook; the test build does

Run from `LeanTests/Gui.lean`'s `main`. `Ideil.Rt.TestHooks` reads every test hook through one
table, empty in the product and filled by the test build's roots (`Ideil.Rt.TestBuild.install`).
These checks set the table themselves and put it back as they found it:

1. **The product** (no table): every hook reads `none` whatever the environment holds, no step
   script, the system's URL opener, the user's shell, `IDEIL_TRUST=off` treated as unset, no
   "test mode" in the title, no variable kept from the terminal panel's shell.
2. **The test build** (a table): the hooks read through it, `off` switches trust off, the title
   says "test mode" while a hook is set, the hooks' variables stay out of the panel's shell.
3. **The names**: `Ideil.Rt.TestBuild.envName` names every hook, once, with an `IDEIL_` variable,
   written as a string literal of `Ideil/Rt/TestBuild.lean`, where `scripts/product-check.sh` reads
   the hooks' names (read from the top folder of the checkout).
4. **The programs IDEiL runs and the trust store**: the engine worker (`IDEIL_WORKER_EXE`), the
   terminal's viewer window (`IDEIL_GUI_BIN`), the blueprint site generator
   (`IDEIL_BLUEPRINT_GENERATOR`) and the trust store (`IDEIL_TRUST`) come from the hook table: a
   test build's table names them, the product's absence of one leaves IDEiL's own choices (the
   worker beside it, the settings folder's trust records).

That the product's binaries contain none of the names and none of the C test objects is checked
on the binaries themselves (`scripts/product-check.sh static`), and that a launch of the product
ignores hooks set in its environment by `scripts/product-check.sh launch`.
-/

namespace LeanTests.ProductBuild

open LeanTests.Support (Check)
open Ideil.Rt.TestHooks

/-- Run `act` with the hook table set to `t`, then restore the table that was there. -/
def withTable (t : Option Table) (act : IO Unit) : IO Unit := do
  let saved ← table.get
  table.set t
  try act finally table.set saved

/-- A test build's table where only `openUrl` (`/bin/echo`), `shell` (`/bin/sh`) and `guiDemo`
(`1`) are set. -/
def fake : Table where
  read
    | .openUrl => pure (some "/bin/echo")
    | .shell => pure (some "/bin/sh")
    | .guiDemo => pure (some "1")
    | _ => pure none
  names := #["IDEIL_SHELL", "IDEIL_OPEN_URL"]

/-- A test build's table with no hook set. -/
def unset : Table where
  read _ := pure none
  names := Ideil.Rt.TestBuild.table.names

/-! ## 1. The product -/

/-- The product: no hook, whatever the environment. -/
def product (check : Check) : IO Unit := withTable none do
  check "product: not the test build" (!(← isTestBuild)) ""
  let reads ← Hook.all.mapM get
  check "product: every hook reads none" (reads.all (·.isNone)) ""
  check "product: no step script, not even the demo" ((← IdeilGui.Script.fromEnv).isEmpty) ""
  let (prog, args) ← Ideil.UI.termCommand
  check "product: the terminal panel runs the user's shell as a login shell"
    (prog == (((← IO.getEnv "SHELL").filter (!·.isEmpty)).getD "/bin/zsh") && args == #["-l"])
    s!"{prog} {args}"
  check "product: IDEIL_TRUST=off not honoured" (!(← trustOffAllowed)) ""
  check "product: no title mark" ((← titleMark) == "" && !(← active)) ""
  check "product: the panel's shell keeps every variable but the terminal's own"
    ((← names).isEmpty && !Ideil.UI.termEnvDropped "IDEIL_SHELL" (← names)) ""
  let m := Ideil.UI.TrustMode.of (some "off") (some "/h") true (offAllowed := false)
  check "product: IDEIL_TRUST=off is the settings folder's trust file"
    (m == .store (some "/h/trust")) ""
  let m ← Ideil.Project.Trust.mode
  check "product: Trust.mode is never off" (m != .off) ""
  -- the status bar: hidden at launch unless the settings file says, whatever the environment
  check "product: the status bar is hidden at launch (IDEIL_STATUS_BAR not honoured)"
    (!Ideil.UI.State.statusBarAtLaunch none (← get .statusBar)) ""

/-! ## 2. The test build -/

/-- The test build: the hooks through the table. -/
def testBuild (check : Check) : IO Unit := do
  withTable (some fake) do
    check "test build: is the test build" (← isTestBuild) ""
    check "test build: openUrl hook read" ((← get .openUrl) == some "/bin/echo") ""
    check "test build: an unset hook reads none" ((← get .guiScript).isNone) ""
    check "test build: the demo script runs" (!(← IdeilGui.Script.fromEnv).isEmpty) ""
    let (prog, _) ← Ideil.UI.termCommand
    check "test build: the shell hook names the panel's program" (prog == "/bin/sh") prog
    check "test build: IDEIL_TRUST=off honoured" (← trustOffAllowed) ""
    check "test build: a hook set, the title says test mode"
      ((← active) && (← titleMark) == " — test mode") (← titleMark)
    let env := Ideil.UI.termEnv #[("IDEIL_SHELL", "/bin/sh"), ("HOME", "/h")] (← names)
    check "test build: the hooks' variables stay out of the panel's shell"
      (!env.any (·.1 == "IDEIL_SHELL") && env.any (·.1 == "HOME")) s!"{env}"
    check "test build: TrustMode.of off" (Ideil.UI.TrustMode.of (some "off") (some "/h") true
      (offAllowed := true) == .off) ""
  withTable (some unset) do
    let trustOff := (← IO.getEnv "IDEIL_TRUST") == some "off"
    check "test build, no hook set: no title mark" ((← titleMark) == "" || trustOff) ""

/-! ## 3. The names -/

/-- Every hook has one `IDEIL_` variable, no two share one, and each is written as a string
literal of `Ideil/Rt/TestBuild.lean`. -/
def envNames (check : Check) : IO Unit := do
  let ns := Hook.all.map Ideil.Rt.TestBuild.envName
  check "names: every hook an IDEIL_ variable" (ns.all (·.startsWith "IDEIL_")) s!"{ns}"
  check "names: no two hooks share one" (ns.toList.eraseDups.length == ns.size) s!"{ns}"
  check "names: the panel drops them all" (Ideil.Rt.TestBuild.table.names == ns) ""
  check "names: the four the security finding names are hooks"
    (["IDEIL_GUI_SCRIPT", "IDEIL_GUI_INJECT", "IDEIL_OPEN_URL", "IDEIL_SHELL",
      "IDEIL_GUI_BACKGROUND"].all ns.contains) ""
  -- the product check finds a hook's name in the product's binaries by the literals of the source
  let src ← IO.FS.readFile ("Ideil" / "Rt" / "TestBuild.lean")
  let notLiteral := ns.filter fun n => (src.splitOn s!"\"{n}\"").length < 2
  check "names: each is a string literal of Ideil/Rt/TestBuild.lean, where the product check \
    reads it" notLiteral.isEmpty s!"{notLiteral}"

/-! ## 4. The programs IDEiL runs and the trust store -/

/-- A test build's table that names a worker, a viewer, a generator and a trust file. -/
def programs (viewer : String) : Table where
  read
    | .workerExe => pure (some "/fx/worker")
    | .guiBin => pure (some viewer)
    | .blueprintGenerator => pure (some "/fx/generator")
    | .trust => pure (some "/fx/trust")
    | _ => pure none
  names := #[]

/-- The worker, the viewer, the generator and the trust store follow the table, and only it. -/
def programHooks (check : Check) : IO Unit := LeanTests.Support.withRtTempDir fun tmp => do
  let viewer := tmp / "viewer"
  IO.FS.writeFile viewer "#!/bin/sh\n"
  let worker ← (try some <$> Ideil.Engine.Supervised.findWorker catch _ => pure none)
  let gen ← Ideil.Project.SiteGenerator.locate tmp
  let saved ← Ideil.Project.Trust.override.get
  Ideil.Project.Trust.override.set none
  try
    withTable (some (programs viewer.toString)) do
      check "test build: the worker hook names the engine worker"
        ((← Ideil.Engine.Supervised.findWorker) == "/fx/worker" &&
          (← Ideil.Engine.SharedRuntime.workerCommand).exe == "/fx/worker") ""
      check "test build: the viewer hook names the viewer window's program"
        ((← Ideil.Project.Viewer.binary?) == some viewer) ""
      check "test build: the generator hook names the site generator"
        (match ← Ideil.Project.SiteGenerator.locate tmp with
          | .ok g => g.cmd == "/fx/generator" | .error _ => false) ""
      check "test build: the trust hook names the trust store"
        ((← Ideil.Project.Trust.mode) == .store (some "/fx/trust")) ""
    withTable none do
      let w ← (try some <$> Ideil.Engine.Supervised.findWorker catch _ => pure none)
      check "product: the engine worker is IDEiL's own, whatever the environment"
        (w == worker && w != some "/fx/worker") s!"{w}"
      let g ← Ideil.Project.SiteGenerator.locate tmp
      check "product: the site generator is the app's or the project's, never a variable's"
        ((match g, gen with
          | .ok a, .ok b => a.cmd == b.cmd && a.origin != .variable
          | .error _, _ => true
          | _, _ => false)) ""
      let replay ← Ideil.Project.replayCheckerEnv
      check "product: a generated site's kernel replay is given no checker by the environment"
        (replay == Ideil.Project.replayCheckerVars.map (·, none)) s!"{replay}"
      let dir ← Ideil.Project.ConfigDir.dir
      check "product: the trust records are the settings folder's own"
        ((← Ideil.Project.Trust.mode) == .store (dir.map (· / "trust"))) ""
  finally Ideil.Project.Trust.override.set saved

/-- All of the above. -/
def run (check : Check) : IO Unit := do
  product check
  testBuild check
  envNames check
  programHooks check

end LeanTests.ProductBuild
