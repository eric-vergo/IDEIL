import Ideil
import Ideil.UI.EngineBridge
import Ideil.UI.Launch
import IdeilGui.Loop
import IdeilGui.Raylib
import IdeilGui.Script

/-!
# `ideil-gui`

The editor in a raylib window: `IdeilGui.Loop` over `IdeilGui.Raylib.backend`, with
the same engine bridge hooks as the terminal `ideil`. Engine, kernel and checker
come from `IDEIL_ENGINE` / `IDEIL_KERNEL` / `IDEIL_CHECKER` (or `--engine`), as in
the terminal; the font from `IDEIL_GUI_FONT` (a `.ttf`).
-/

open Ideil.UI Ideil.Term IdeilGui

def usage : String :=
  s!"IDEIL {Ideil.version} (GUI)\nusage: ideil-gui [--engine embedded|supervised|external|off] [folder] [file.lean...]\n\
     env: IDEIL_ENGINE, IDEIL_KERNEL, IDEIL_CHECKER, IDEIL_DEBOUNCE_MS, \
     IDEIL_EVAL_GUARD (warn|external|off, default warn), IDEIL_EMBEDDED_MAX_LINES (as for ideil), \
     IDEIL_GUI_FONT (.ttf path), IDEIL_GUI_SIZE (COLSxROWS, default 140x40),\n\
     IDEIL_GUI_SCRIPT (step file, docs/QA-GUI.md), IDEIL_GUI_DEMO=1 (built-in script), IDEIL_GUI_SHOT (window PNG; \
     IDEIL_GUI_SHOT_CANVAS=1: cells only), IDEIL_GUI_SHOT_MS (default 6000), \
     IDEIL_GUI_QUIT_MS (close after, default never),\n\
     IDEIL_GUI_STDERR=1 (keep stderr; else $TMPDIR/ideil-gui-stderr-<pid>.log when not a terminal)"

/-- `[--engine e] [<folder>] <path>...`: one tab per path; WP4-W1: no path at all is the Welcome
tab (no usage message). -/
def parseArgs : List String → Option (Option String × List String)
  | "--engine" :: e :: paths =>
    if paths.any (·.startsWith "--") then none else some (some e, paths)
  | paths => if paths.any (·.startsWith "--") then none else some (none, paths)

def main (args : List String) : IO UInt32 := do
  let some (engine?, args) := parseArgs args
    | IO.eprintln usage; return 2
  let (root?, paths) ← Launch.splitArgs args  -- WP4-W1: the first existing folder is the root
  let path := paths.headD ""
  -- the same launch rules as the terminal (`Launch.chooseEngine`, WP2-P8)
  let (name, startMsg) ← Launch.chooseEngine (← Launch.requested engine?) paths
  let kernelName := (← IO.getEnv "IDEIL_KERNEL").getD "cpp"
  let checkerName := (← IO.getEnv "IDEIL_CHECKER").getD "con-leche"
  let some kernel := Ideil.Kernel.Route.Mode.parse? kernelName
    | IO.eprintln s!"unknown kernel '{kernelName}'"; return 2
  let some checker := Ideil.Kernel.Verify.Checker.parse? checkerName
    | IO.eprintln s!"unknown checker '{checkerName}'"; return 2
  let debounceMs := ((← IO.getEnv "IDEIL_DEBOUNCE_MS").bind String.toNat?).getD 200
  -- round 4 B1: no engine, but the blueprint runs and their Build tab mirror
  let hooks ← if name == "off" then pure (EngineBridge.offHooks (← EngineBridge.new { kind := .embedded, debounceMs, kernel, checker } path)) else
    match EngineKind.parse? name with
    | some kind => pure (EngineBridge.hooks (← EngineBridge.new { kind, debounceMs, kernel, checker } path))
    | none => IO.eprintln s!"unknown engine '{name}'\n{usage}"; return 2
  let (cols, rows) := match ((← IO.getEnv "IDEIL_GUI_SIZE").getD "").splitOn "x" with
    | [c, r] => (c.toNat?.getD 140, r.toNat?.getD 40)
    | _ => (140, 40)  -- P6: room for the sidebar (on by default in the GUI)
  let font := (← IO.getEnv "IDEIL_GUI_FONT").getD ""
  let envNat (k : String) (d : Nat) : IO Nat := return ((← IO.getEnv k).bind String.toNat?).getD d
  -- QA-0 (`IdeilGui.Script`): IDEIL_GUI_SCRIPT / IDEIL_GUI_DEMO steps, window PNGs, close + confirm
  let shotMs ← envNat "IDEIL_GUI_SHOT_MS" 6000
  let b ← Script.wrap (Raylib.backend font) (← Script.fromEnv) (← Raylib.driver)
    ((← IO.getEnv "IDEIL_GUI_SHOT").map (·, shotMs)) (← envNat "IDEIL_GUI_QUIT_MS" 0)
  let code ← IdeilGui.run b (paths.toArray.map System.FilePath.mk) hooks startMsg cols rows 10 20 root?
  IO.Process.exit code.toUInt8
