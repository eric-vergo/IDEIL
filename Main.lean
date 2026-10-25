import Ideil
import Ideil.UI.App
import Ideil.UI.EngineBridge

open Ideil.UI

def usage : String :=
  s!"IDEIL {Ideil.version}\nusage: ideil [--engine embedded|external|off] \
     [--kernel cpp|lean4lean|skip] [--checker con-leche|leanchecker|off] <file.lean>\n\
     env: IDEIL_ENGINE (default engine), IDEIL_KERNEL (default cpp), \
     IDEIL_CHECKER (default con-leche), IDEIL_DEBOUNCE_MS (default 200),\n\
     IDEIL_EVAL_GUARD (external|warn|off, default external), \
     IDEIL_EMBEDDED_MAX_LINES (default 10000, 0 = no limit)"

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

/-- Whether a line of `text` starts (after indentation) with `#eval`. -/
def hasEval (text : String) : Bool :=
  (text.splitOn "\n").any fun l => (l.trimAsciiStart.copy).startsWith "#eval"

/--
Engine guards for the embedded engine (docs/decisions/WP-08-eval-guard.md,
WP-08-memory-guard.md): a file with `#eval` (a stack overflow there aborts the
whole process, QA1-01; a runaway loop cannot be cancelled, QA1-06) or with more
than `IDEIL_EMBEDDED_MAX_LINES` lines (QA1-02) is opened with the external
engine, whose crashes only kill a `lean` child. Returns the engine to use and a
message for the message line.
-/
def guardEngine (name path : String) : IO (String × String) := do
  if name != "embedded" then return (name, "")
  let text ← try IO.FS.readFile path catch _ => pure ""
  let maxLines := ((← IO.getEnv "IDEIL_EMBEDDED_MAX_LINES").bind String.toNat?).getD 10000
  let lines := (text.splitOn "\n").length - (if text.endsWith "\n" then 1 else 0)
  if maxLines > 0 && lines > maxLines then
    return ("external", s!"{lines} lines > IDEIL_EMBEDDED_MAX_LINES={maxLines}: using the external engine")
  let guard := (← IO.getEnv "IDEIL_EVAL_GUARD").getD "external"
  if guard == "off" || !hasEval text then return (name, "")
  if guard == "warn" then
    return (name, "Warning: #eval runs inside the editor (embedded engine); a crash there ends IDEIL")
  return ("external", "File has #eval: using the external engine (IDEIL_EVAL_GUARD=off keeps embedded)")

/-- A path that exists but cannot be read as text (a directory, non-UTF-8 bytes). It opens
read-only and empty (QA1-14) and gets no engine, so inside a Lake workspace a failing
`lake setup-file` cannot replace the "Cannot open" message (QA2-02). -/
def unreadable (path : String) : IO Bool := do
  let p : System.FilePath := path
  if !(← p.pathExists) then return false
  if ← p.isDir then return true
  try discard <| IO.FS.readFile p; return false catch _ => return true

def main (args : List String) : IO UInt32 := do
  let some (flags, path) := parseArgs {} args
    | IO.eprintln usage; return 2
  -- precedence: flag, then environment variable, then default
  let name := flags.engine?.getD ((← IO.getEnv "IDEIL_ENGINE").getD "embedded")
  let (name, startMsg) ← guardEngine name path
  let name ← if ← unreadable path then pure "off" else pure name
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
  let code ← run path hooks startMsg
  -- Exit right away: a still-running embedded elaboration task (e.g. a long
  -- `#eval`) would otherwise delay process teardown.
  IO.Process.exit code.toUInt8
