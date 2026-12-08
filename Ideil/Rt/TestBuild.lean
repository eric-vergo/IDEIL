/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.TestHooks

/-!
# The hook table of the test build

The only module that names the environment variables of the test hooks (`Ideil.Rt.TestHooks`). The
roots of the test build (`Main.lean`, `IdeilGui/Main.lean`, `EngineTestMain.lean`) import it and
call `install` first. The roots of the product (`ProductMain.lean`, `IdeilGui/ProductMain.lean`,
`EngineProductMain.lean`) do not import it. Thus, the product does not read these variables and does
not contain their names. `scripts/product-check.sh static` checks the shipped binaries for the
names.
-/

namespace Ideil.Rt.TestBuild

open Ideil.Rt.TestHooks

/-- The environment variable of each hook (`docs/QA-GUI.md`, the user guide's "Testing and
Scripted Runs"). -/
def envName : Hook → String
  | .guiScript => "IDEIL_GUI_SCRIPT"
  | .guiDemo => "IDEIL_GUI_DEMO"
  | .guiShot => "IDEIL_GUI_SHOT"
  | .guiShotMs => "IDEIL_GUI_SHOT_MS"
  | .guiShotDir => "IDEIL_GUI_SHOT_DIR"
  | .guiShotCanvas => "IDEIL_GUI_SHOT_CANVAS"
  | .guiQuitMs => "IDEIL_GUI_QUIT_MS"
  | .guiUnfocused => "IDEIL_GUI_UNFOCUSED"
  | .guiInject => "IDEIL_GUI_INJECT"
  | .guiBackground => "IDEIL_GUI_BACKGROUND"
  | .openUrl => "IDEIL_OPEN_URL"
  | .shell => "IDEIL_SHELL"
  | .shellArgs => "IDEIL_SHELL_ARGS"
  | .guiTileShift => "IDEIL_GUI_TILE_SHIFT"
  | .guiSubptSample => "IDEIL_GUI_SUBPT_SAMPLE"
  | .libraryCatalogue => "IDEIL_LIBRARY_CATALOGUE"
  | .workerExe => "IDEIL_WORKER_EXE"
  | .guiBin => "IDEIL_GUI_BIN"
  | .blueprintGenerator => "IDEIL_BLUEPRINT_GENERATOR"
  | .siteConLeche => "IDEIL_SITE_CON_LECHE"
  | .siteConRon => "IDEIL_SITE_CON_RON"
  | .siteKernelChecker => "IDEIL_SITE_KERNEL_CHECKER"
  | .trust => "IDEIL_TRUST"
  | .toolchain => "IDEIL_TOOLCHAIN"
  | .guiNoDialogs => "IDEIL_GUI_NO_DIALOGS"
  | .webTestUrl => "IDEIL_WEB_TEST_URL"
  | .webExternal => "IDEIL_WEB_EXTERNAL"
  | .docsBase => "IDEIL_DOCS_BASE"
  | .goalsDelayMs => "IDEIL_GOALS_DELAY_MS"
  | .statusBar => "IDEIL_STATUS_BAR"
  | .keepCrashPorts => "IDEIL_KEEP_CRASH_PORTS"
  | .trustHole => "IDEIL_TRUST_HOLE"
  | .spawnLog => "IDEIL_SPAWN_LOG"
  | .fault => "IDEIL_FAULT"
  | .faultHangMs => "IDEIL_FAULT_HANG_MS"
  | .workerRssFake => "IDEIL_WORKER_RSS_FAKE"
  | .hostId => "IDEIL_TEST_HOST_ID"
  | .inputsPackagesFloorMs => "IDEIL_INPUTS_PACKAGES_FLOOR_MS"
  | .inputsCostFloor => "IDEIL_INPUTS_COST_FLOOR"
  | .savePlant => "IDEIL_SAVE_PLANT"

/-- The table that reads the real variables. -/
def table : Table where
  read h := IO.getEnv (envName h)
  names := Hook.all.map envName

/-- The usage lines of the GUI's hooks (`ideil-gui --help` of the test build). -/
def guiUsage : String :=
  "test build: IDEIL_GUI_SCRIPT (step file, docs/QA-GUI.md), IDEIL_GUI_DEMO=1 (built-in \
   script), IDEIL_GUI_SHOT (window PNG; IDEIL_GUI_SHOT_CANVAS=1: cells only), \
   IDEIL_GUI_SHOT_MS (default 6000), IDEIL_GUI_QUIT_MS (close after, default never), \
   IDEIL_GUI_INJECT, IDEIL_GUI_BACKGROUND, IDEIL_OPEN_URL, IDEIL_SHELL, IDEIL_TRUST=off"

/-- Make this process the test build: its hooks are read from the environment from now on. The
test roots call it before anything else. -/
def install : IO Unit := TestHooks.table.set (some table)

end Ideil.Rt.TestBuild
