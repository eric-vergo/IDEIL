/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil
import Ideil.UI.App
import Ideil.UI.EngineBridge
import Ideil.UI.Launch
import Ideil.Project.BlueprintCache  -- round 5 B9: --blueprint-status

open Ideil.UI

def usage : String :=
  s!"IDEiL {Ideil.version}\nusage: ideil [--engine embedded|supervised|external|off] \
     [--kernel cpp|lean4lean|skip] [--checker con-leche|leanchecker|off] [folder] [file.lean...]\n\
     env: IDEIL_ENGINE (default supervised), IDEIL_KERNEL (default cpp), \
     IDEIL_CHECKER (default con-leche), IDEIL_DEBOUNCE_MS (default 200),\n\
     IDEIL_EVAL_GUARD (warn|external|off, default warn), \
     IDEIL_EMBEDDED_MAX_LINES (default 10000, 0 = no limit)"

structure Flags where
  engine? : Option String := none
  kernel? : Option String := none
  checker? : Option String := none

/-- Flags (in any order), then the paths (one tab each; WP4-W1: none, or a folder first, see
`Launch.splitArgs`); `none` fields mean the default. -/
def parseArgs (f : Flags := {}) : List String → Option (Flags × List String)
  | "--engine" :: e :: rest => parseArgs { f with engine? := some e } rest
  | "--kernel" :: k :: rest => parseArgs { f with kernel? := some k } rest
  | "--checker" :: c :: rest => parseArgs { f with checker? := some c } rest
  | paths@(_ :: _) => if paths.any (·.startsWith "--") then none else some (f, paths)
  | [] => some (f, [])  -- WP4-W1: no path: the Welcome tab

def main (args : List String) : IO UInt32 := do
  -- round 5 B9: the blueprint's freshness (fingerprint, record, verdict) without the editor
  if let ["--blueprint-status", dir] := args then
    let (text, code) ← Ideil.Project.BlueprintCache.statusReport dir
    IO.println text
    return code
  let some (flags, args) := parseArgs {} args
    | IO.eprintln usage; return 2
  let (root?, paths) ← Launch.splitArgs args  -- WP4-W1: the first existing folder is the root
  -- precedence: flag, then environment variable, then default
  let requested ← Launch.requested flags.engine?
  -- shared with ideil-gui (WP2-P8): the first tab's guard message; no engine for a single
  -- unreadable file (QA2-02); the bridge guards every tab itself
  let (name, startMsg) ← Launch.chooseEngine requested paths
  let kernelName := flags.kernel?.getD ((← IO.getEnv "IDEIL_KERNEL").getD "cpp")
  let checkerName := flags.checker?.getD ((← IO.getEnv "IDEIL_CHECKER").getD "con-leche")
  let some kernel := Ideil.Kernel.Route.Mode.parse? kernelName
    | IO.eprintln s!"unknown kernel '{kernelName}'\n{usage}"; return 2
  let some checker := Ideil.Kernel.Verify.Checker.parse? checkerName
    | IO.eprintln s!"unknown checker '{checkerName}'\n{usage}"; return 2
  let debounceMs := ((← IO.getEnv "IDEIL_DEBOUNCE_MS").bind String.toNat?).getD 200
  -- F-12 (QA8-106): `off` keeps the bridge's build and blueprint parts (`offHooks`)
  let hooks ← if name == "off" then pure (EngineBridge.offHooks (← EngineBridge.new { debounceMs, kernel, checker } (paths.headD ""))) else
    match EngineKind.parse? name with
    | some kind =>
      let br ← EngineBridge.new { kind, debounceMs, kernel, checker } (paths.headD "")
      pure (EngineBridge.hooks br)
    | none =>
      IO.eprintln s!"unknown engine '{name}'\n{usage}"
      return 2
  let code ← run (paths.toArray.map System.FilePath.mk) hooks startMsg root?
  -- Exit right away: a still-running embedded elaboration task (e.g. a long
  -- `#eval`) would otherwise delay process teardown.
  IO.Process.exit code.toUInt8
