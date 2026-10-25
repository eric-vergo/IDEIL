import Ideil
import Ideil.UI.App
import Ideil.UI.EngineBridge

open Ideil.UI

def usage : String :=
  s!"IDEIL {Ideil.version}\nusage: ideil [--engine embedded|external|off] \
     [--kernel cpp|lean4lean|skip] [--checker con-leche|leanchecker|off] <file.lean>...\n\
     env: IDEIL_ENGINE (default engine), IDEIL_KERNEL (default cpp), \
     IDEIL_CHECKER (default con-leche), IDEIL_DEBOUNCE_MS (default 200),\n\
     IDEIL_EVAL_GUARD (warn|external|off, default warn), \
     IDEIL_EMBEDDED_MAX_LINES (default 10000, 0 = no limit)"

structure Flags where
  engine? : Option String := none
  kernel? : Option String := none
  checker? : Option String := none

/-- Flags (in any order), then one or more paths (one tab each); `none` fields mean the
default. -/
def parseArgs (f : Flags := {}) : List String → Option (Flags × List String)
  | "--engine" :: e :: rest => parseArgs { f with engine? := some e } rest
  | "--kernel" :: k :: rest => parseArgs { f with kernel? := some k } rest
  | "--checker" :: c :: rest => parseArgs { f with checker? := some c } rest
  | paths@(_ :: _) => if paths.any (·.startsWith "--") then none else some (f, paths)
  | [] => none

/-- A path that exists but cannot be read as text (a directory, non-UTF-8 bytes). It opens
read-only and empty (QA1-14) and gets no engine, so inside a Lake workspace a failing
`lake setup-file` cannot replace the "Cannot open" message (QA2-02). -/
def unreadable (path : String) : IO Bool := do
  let p : System.FilePath := path
  if !(← p.pathExists) then return false
  if ← p.isDir then return true
  try discard <| IO.FS.readFile p; return false catch _ => return true

def main (args : List String) : IO UInt32 := do
  let some (flags, paths) := parseArgs {} args
    | IO.eprintln usage; return 2
  let path := paths.headD ""
  -- precedence: flag, then environment variable, then default
  let requested := flags.engine?.getD ((← IO.getEnv "IDEIL_ENGINE").getD "embedded")
  -- the guards decide per tab in the bridge (`EngineBridge.kindFor`); here only the message
  -- for the first one
  let (_, startMsg) ← EngineBridge.guardEngine requested path
  -- a single unreadable file gets no engine at all (QA2-02); with several tabs the bridge
  -- skips unreadable ones
  let name ← if paths.length == 1 && (← unreadable path) then pure "off" else pure requested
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
  let code ← run (paths.toArray.map System.FilePath.mk) hooks startMsg
  -- Exit right away: a still-running embedded elaboration task (e.g. a long
  -- `#eval`) would otherwise delay process teardown.
  IO.Process.exit code.toUInt8
