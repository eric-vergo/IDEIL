import Ideil
import Ideil.UI.App
import Ideil.UI.EngineBridge

open Ideil.UI

def usage : String :=
  s!"IDEIL {Ideil.version}\nusage: ideil [--engine embedded|external|off] <file.lean>\n\
     env: IDEIL_ENGINE (default engine), IDEIL_DEBOUNCE_MS (default 200)"

/-- `(engine?, path)`; `engine? = none` means the default. -/
def parseArgs : List String → Option (Option String × String)
  | [path] => some (none, path)
  | ["--engine", e, path] => some (some e, path)
  | _ => none

def main (args : List String) : IO UInt32 := do
  let some (flag?, path) := parseArgs args
    | IO.eprintln usage; return 2
  -- precedence: --engine, then IDEIL_ENGINE, then embedded
  let name := flag?.getD ((← IO.getEnv "IDEIL_ENGINE").getD "embedded")
  let debounceMs := ((← IO.getEnv "IDEIL_DEBOUNCE_MS").bind String.toNat?).getD 200
  let hooks ← if name == "off" then pure {} else
    match EngineKind.parse? name with
    | some kind =>
      let br ← EngineBridge.new { kind, debounceMs } path
      pure (EngineBridge.hooks br)
    | none =>
      IO.eprintln s!"unknown engine '{name}'\n{usage}"
      return 2
  let code ← run path hooks
  -- Exit right away: a still-running embedded elaboration task (e.g. a long
  -- `#eval`) would otherwise delay process teardown.
  IO.Process.exit code.toUInt8
