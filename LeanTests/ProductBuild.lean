/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Script
import Ideil.Project.Trust
import Ideil.Rt.TestBuild
import Ideil.UI.App
import LeanTests.Support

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
3. **The names**: `Ideil.Rt.TestBuild.envName` names every hook, once, with an `IDEIL_` variable.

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
  check "product: IDEIL_TRUST=off is the settings folder's trust file" (m == .store (some "/h/trust"))
    ""
  let m ← Ideil.Project.Trust.mode
  check "product: Trust.mode is never off" (m != .off) ""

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

/-- Every hook has one `IDEIL_` variable, and no two share one. -/
def envNames (check : Check) : IO Unit := do
  let ns := Hook.all.map Ideil.Rt.TestBuild.envName
  check "names: every hook an IDEIL_ variable" (ns.all (·.startsWith "IDEIL_")) s!"{ns}"
  check "names: no two hooks share one" (ns.toList.eraseDups.length == ns.size) s!"{ns}"
  check "names: the panel drops them all" (Ideil.Rt.TestBuild.table.names == ns) ""
  check "names: the four the security finding names are hooks"
    (["IDEIL_GUI_SCRIPT", "IDEIL_GUI_INJECT", "IDEIL_OPEN_URL", "IDEIL_SHELL",
      "IDEIL_GUI_BACKGROUND"].all ns.contains) ""

/-- All of the above. -/
def run (check : Check) : IO Unit := do
  product check
  testBuild check
  envNames check

end LeanTests.ProductBuild
