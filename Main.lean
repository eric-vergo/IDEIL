import Ideil
import Ideil.UI.App
import Ideil.UI.EngineBridge

open Ideil.UI

def usage : String :=
  s!"IDEIL {Ideil.version}\nusage: ideil [--engine embedded|external|off] \
     [--kernel cpp|lean4lean|skip] [--checker con-leche|leanchecker|off] <file.lean>\n\
     env: IDEIL_ENGINE (default engine), IDEIL_KERNEL (default cpp), \
     IDEIL_CHECKER (default con-leche), IDEIL_DEBOUNCE_MS (default 200)"

structure Flags where
  engine? : Option String := none
  kernel? : Option String := none
  checker? : Option String := none

/-- Flags (in any order), then the path; `none` fields mean the default. -/
def parseArgs (f : Flags := {}) : List String → Option (Flags × String)
  | [path] => if path.startsWith "--" then none else some (f, path)
  | "--engine" :: e :: rest => parseArgs { f with engine? := some e } rest
  | "--kernel" :: k :: rest => parseArgs { f with kernel? := some k } rest
  | "--checker" :: c :: rest => parseArgs { f with checker? := some c } rest
  | _ => none

def main (args : List String) : IO UInt32 := do
  let some (flags, path) := parseArgs {} args
    | IO.eprintln usage; return 2
  -- precedence: flag, then environment variable, then default
  let name := flags.engine?.getD ((← IO.getEnv "IDEIL_ENGINE").getD "embedded")
  let kernelName := flags.kernel?.getD ((← IO.getEnv "IDEIL_KERNEL").getD "cpp")
  let checkerName := flags.checker?.getD ((← IO.getEnv "IDEIL_CHECKER").getD "con-leche")
  let some kernel := Ideil.Kernel.Route.Mode.parse? kernelName
    | IO.eprintln s!"unknown kernel '{kernelName}'\n{usage}"; return 2
  let some checker := Ideil.Kernel.Verify.Checker.parse? checkerName
    | IO.eprintln s!"unknown checker '{checkerName}'\n{usage}"; return 2
  let debounceMs := ((← IO.getEnv "IDEIL_DEBOUNCE_MS").bind String.toNat?).getD 200
  let hooks ← if name == "off" then pure {} else
    match EngineKind.parse? name with
    | some kind =>
      let br ← EngineBridge.new { kind, debounceMs, kernel, checker } path
      pure (EngineBridge.hooks br)
    | none =>
      IO.eprintln s!"unknown engine '{name}'\n{usage}"
      return 2
  let code ← run path hooks
  -- Exit right away: a still-running embedded elaboration task (e.g. a long
  -- `#eval`) would otherwise delay process teardown.
  IO.Process.exit code.toUInt8
