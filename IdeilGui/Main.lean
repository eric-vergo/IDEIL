import Ideil
import Ideil.UI.EngineBridge
import IdeilGui.Loop
import IdeilGui.Raylib

/-!
# `ideil-gui`

The editor in a raylib window: `IdeilGui.Loop` over `IdeilGui.Raylib.backend`, with
the same engine bridge hooks as the terminal `ideil`. Engine, kernel and checker
come from `IDEIL_ENGINE` / `IDEIL_KERNEL` / `IDEIL_CHECKER` (or `--engine`), as in
the terminal; the font from `IDEIL_GUI_FONT` (a `.ttf`).
-/

open Ideil.UI Ideil.Term IdeilGui

def usage : String :=
  s!"IDEIL {Ideil.version} (GUI)\nusage: ideil-gui [--engine embedded|external|off] <file.lean>\n\
     env: IDEIL_ENGINE, IDEIL_KERNEL, IDEIL_CHECKER, IDEIL_DEBOUNCE_MS (as for ideil), \
     IDEIL_GUI_FONT (.ttf path), IDEIL_GUI_SIZE (COLSxROWS, default 100x32),\n\
     IDEIL_GUI_DEMO=1 (scripted keys), IDEIL_GUI_SHOT (PNG path), IDEIL_GUI_SHOT_MS (default 6000), \
     IDEIL_GUI_QUIT_MS (close after, default never)"

def parseArgs : List String → Option (Option String × String)
  | [path] => if path.startsWith "--" then none else some (none, path)
  | ["--engine", e, path] => some (some e, path)
  | _ => none

/-- `#eval` guard as in the terminal `ideil` (docs/decisions/WP-08-eval-guard.md):
a file with `#eval` runs on the external engine unless `IDEIL_EVAL_GUARD=off`. -/
def guardEngine (name path : String) : IO (String × String) := do
  if name != "embedded" then return (name, "")
  if (← IO.getEnv "IDEIL_EVAL_GUARD") == some "off" then return (name, "")
  let text ← try Ideil.Rt.IO.readFile path catch _ => pure ""
  let hasEval := (text.splitOn "\n").any fun l => (l.trimAsciiStart.copy).startsWith "#eval"
  if hasEval then return ("external", "File has #eval: using the external engine")
  return (name, "")

/-- Keys `IDEIL_GUI_DEMO=1` injects after the first frames: type a comment at the end of the
file, then put the cursor in the proof and open the goals pane (Ctrl-G). -/
def demoKeys : Array Key :=
  #[.ctrlEnd, .enter] ++ ("-- typed in the GUI".toList.map Key.char).toArray ++
  #[.ctrlHome, .down, .endKey, .ctrl 'g']

/-- Wrap `b` for unattended runs: inject `keys` at frame 30, save the canvas to `shot?`
after `shotMs`, and press the close button every frame after `quitMs` (0 = never): the
first press asks (the demo leaves the buffer dirty), the next one confirms. Real input
still flows. -/
def scripted (b : Backend) (keys : Array Key) (shot? : Option String) (shotMs quitMs : Nat) :
    IO Backend := do
  let frames ← IO.mkRef 0
  let t0 ← IO.monoMsNow
  let shotDone ← IO.mkRef false
  return { b with
    pollInput := do
      let n ← frames.modifyGet fun n => (n, n + 1)
      let real ← b.pollInput
      return if n == 30 then keys.map (Event.key · {}) ++ real else real
    endFrame := do
      b.endFrame
      if let some p := shot? then
        if !(← shotDone.get) && (← IO.monoMsNow) ≥ t0 + shotMs then
          Raylib.rlShot p
          shotDone.set true
    shouldClose := do
      if quitMs > 0 && (← IO.monoMsNow) ≥ t0 + quitMs then return true
      b.shouldClose }

def main (args : List String) : IO UInt32 := do
  let some (engine?, path) := parseArgs args
    | IO.eprintln usage; return 2
  let name := engine?.getD ((← IO.getEnv "IDEIL_ENGINE").getD "embedded")
  let (name, startMsg) ← guardEngine name path
  let kernelName := (← IO.getEnv "IDEIL_KERNEL").getD "cpp"
  let checkerName := (← IO.getEnv "IDEIL_CHECKER").getD "con-leche"
  let some kernel := Ideil.Kernel.Route.Mode.parse? kernelName
    | IO.eprintln s!"unknown kernel '{kernelName}'"; return 2
  let some checker := Ideil.Kernel.Verify.Checker.parse? checkerName
    | IO.eprintln s!"unknown checker '{checkerName}'"; return 2
  let debounceMs := ((← IO.getEnv "IDEIL_DEBOUNCE_MS").bind String.toNat?).getD 200
  let hooks ← if name == "off" then pure {} else
    match EngineKind.parse? name with
    | some kind => pure (EngineBridge.hooks (← EngineBridge.new { kind, debounceMs, kernel, checker } path))
    | none => IO.eprintln s!"unknown engine '{name}'\n{usage}"; return 2
  let (cols, rows) := match ((← IO.getEnv "IDEIL_GUI_SIZE").getD "").splitOn "x" with
    | [c, r] => (c.toNat?.getD 100, r.toNat?.getD 32)
    | _ => (100, 32)
  let font := (← IO.getEnv "IDEIL_GUI_FONT").getD ""
  let envNat (k : String) (d : Nat) : IO Nat := return ((← IO.getEnv k).bind String.toNat?).getD d
  let demo := (← IO.getEnv "IDEIL_GUI_DEMO") == some "1"
  let b ← scripted (Raylib.backend font) (if demo then demoKeys else #[]) (← IO.getEnv "IDEIL_GUI_SHOT")
    (← envNat "IDEIL_GUI_SHOT_MS" 6000) (← envNat "IDEIL_GUI_QUIT_MS" 0)
  let code ← IdeilGui.run b path hooks startMsg cols rows 10 20
  IO.Process.exit code.toUInt8
