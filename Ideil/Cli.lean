/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil
import Ideil.UI.App
import Ideil.UI.EngineBridge
import Ideil.UI.Launch
import Ideil.Project.BlueprintCache
import Ideil.Project.BuildVerify

/-!
# The `ideil` terminal editor

The entry point of `ideil`, IDEiL's terminal UI: parses the command line, picks the engine,
kernel route and checker (flag, then `IDEIL_ENGINE` / `IDEIL_KERNEL` / `IDEIL_CHECKER`, then the
default), creates the engine bridge and runs the shared shell loop (`Ideil.UI.App`) on the
terminal. `ideil --blueprint-status DIR` prints the blueprint's freshness without the editor, and
`ideil --verify-build [APP]` checks the app this program belongs to (or `APP`) against its build
manifests, as Help: Verify This Build does (`Ideil.Project.BuildVerify`).

Two roots call `Ideil.Cli.main`: `ProductMain.lean` (the product, `ideil-product`, shipped as
`ideil`) and `Main.lean` (the test build `ideil`, which honours the test hooks of
`Ideil.Rt.TestHooks`).
-/

namespace Ideil.Cli

open Ideil.UI

/-- The usage text, with the version and the environment variables that matter at start. -/
def usage : String :=
  s!"IDEiL {Ideil.version}\nusage: ideil [--engine embedded|supervised|external|off] \
     [--kernel cpp|lean4lean|skip] [--checker con-leche|leanchecker|off] [folder] [file.lean...]\n\
     or: ideil --verify-build [IDEiL.app]  (Help: Verify This Build, printed)\n\
     env: IDEIL_ENGINE (default supervised), IDEIL_KERNEL (default cpp), \
     IDEIL_CHECKER (default con-leche), IDEIL_DEBOUNCE_MS (default 200),\n\
     IDEIL_EVAL_GUARD (warn|external|off, default warn), \
     IDEIL_EMBEDDED_MAX_LINES (default 10000, 0 = no limit)"

/-- The command-line flags; `none` means the environment variable or the default. -/
structure Flags where
  /-- `--engine`: `embedded`, `supervised`, `external` or `off`. -/
  engine? : Option String := none
  /-- `--kernel`: the kernel route, `cpp`, `lean4lean` or `skip`. -/
  kernel? : Option String := none
  /-- `--checker`: the external checker, `con-leche`, `leanchecker` or `off`. -/
  checker? : Option String := none

/-- Flags (in any order), then the paths (one tab each; none, or a folder first, see
`Launch.splitArgs`); `none` fields mean the default. `none` overall: a flag after a path. -/
def parseArgs (f : Flags := {}) : List String → Option (Flags × List String)
  | "--engine" :: e :: rest => parseArgs { f with engine? := some e } rest
  | "--kernel" :: k :: rest => parseArgs { f with kernel? := some k } rest
  | "--checker" :: c :: rest => parseArgs { f with checker? := some c } rest
  | paths@(_ :: _) => if paths.any (·.startsWith "--") then none else some (f, paths)
  | [] => some (f, [])  -- no path: the Welcome tab

/-- Runs the editor; the exit code (2 for a usage error). -/
def main (args : List String) : IO UInt32 := do
  -- the build identity (`Ideil.versionLine`) and the usage text, on stdout
  if args == ["--version"] then IO.println s!"IDEiL {Ideil.versionLine}"; return 0
  if args == ["--help"] then IO.println usage; return 0
  -- this thread runs the editor's loop: it draws and answers input (`Ideil.Rt.Qos`)
  discard <| Ideil.Rt.Qos.setSelf .userInteractive
  -- the blueprint's freshness (fingerprint, record, verdict) without the editor
  if let ["--blueprint-status", dir] := args then
    let (text, code) ← Ideil.Project.BlueprintCache.statusReport dir
    IO.println text
    return code
  -- Verify This Build without the editor: the app around this program, or the one named
  if args.head? == some "--verify-build" then
    let app? ← match args with
      | [_] => Ideil.Project.BuildVerify.locate
      | [_, a] => pure (some (System.FilePath.mk a))
      | _ => IO.eprintln usage; return 2
    let r ← match app? with
      | some a => Ideil.Project.BuildVerify.check a
      | none => pure { error? := some Ideil.Project.BuildVerify.noApp }
    IO.println r.text
    return if r.ok then 0 else 1
  let some (flags, args) := parseArgs {} args
    | IO.eprintln usage; return 2
  Launch.cleanStale  -- per-process files of killed instances, a day old
  let (root?, paths) ← Launch.splitArgs args  -- the first existing folder is the root
  -- precedence: flag, then environment variable, then default
  let requested ← Launch.requested flags.engine?
  -- shared with ideil-gui: the first tab's guard message; no engine for a single unreadable
  -- file; the bridge guards every tab itself
  let (name, startMsg) ← Launch.chooseEngine requested paths
  let kernelName := flags.kernel?.getD ((← IO.getEnv "IDEIL_KERNEL").getD "cpp")
  let checkerName := flags.checker?.getD ((← IO.getEnv "IDEIL_CHECKER").getD "con-leche")
  let some kernel := Ideil.Kernel.Route.Mode.parse? kernelName
    | IO.eprintln s!"unknown kernel '{kernelName}'\n{usage}"; return 2
  let some checker := Ideil.Kernel.Verify.Checker.parse? checkerName
    | IO.eprintln s!"unknown checker '{checkerName}'\n{usage}"; return 2
  let debounceMs := ((← IO.getEnv "IDEIL_DEBOUNCE_MS").bind String.toNat?).getD 200
  -- `off` has no engine but keeps the bridge's build and blueprint parts (`offHooks`)
  let hooks ← if name == "off" then
      pure (EngineBridge.offHooks
        (← EngineBridge.new { debounceMs, kernel, checker } (paths.headD ""))) else
    match EngineKind.parse? name with
    | some kind =>
      let br ← EngineBridge.new { kind, debounceMs, kernel, checker } (paths.headD "")
      pure (EngineBridge.hooks br)
    | none =>
      IO.eprintln s!"unknown engine '{name}'\n{usage}"
      return 2
  let code ← try run (paths.toArray.map System.FilePath.mk) hooks startMsg root?
    catch e =>
      -- the terminal is restored by `run`'s own `finally`; then exit explicitly (below)
      IO.eprintln s!"ideil: stopped by an internal error: {e}"
      pure 1
  -- after an orderly quit on a signal, the shell's conventional status 128 + signal
  let sig ← Ideil.Rt.Signal.pending
  let code := if sig != 0 then 128 + sig else code
  -- Exit right away: a still-running embedded elaboration task (e.g. a long
  -- `#eval`) would otherwise delay process teardown.
  IO.Process.exit code.toUInt8

end Ideil.Cli
