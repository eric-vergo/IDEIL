/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge
import LeanTests.Support.Check
import LeanTests.Support.TempDir

/-!
# The embedded engine and precompiled code

Run from `LeanTests/Engine.lean`'s `main` (`ideil-engine-test`; `--embedded-refusal` alone). The
editor reaches the embedded engine, which elaborates inside its own process, when the user asks for
it (`IDEIL_ENGINE=embedded`, `--engine embedded`) and when the supervised worker cannot start
(`EngineBridge.openOp`'s fallback). That process cannot load a project's precompiled libraries, so
their code would be interpreted, and Lean ends the whole process when interpreted code calls a
function only the compiled library defines (`tests/fixtures/pluginproj`'s `Native.lean`). The
editor's embedded engine therefore refuses such a file with a message, before anything is
elaborated; a file without precompiled imports is elaborated as before.
-/

namespace LeanTests.EmbeddedRefusal

open LeanTests.Support (Check withTempDir)
open Ideil.UI

/-- The pure rule, and the fixture: built with Lake, then opened with the embedded engine. -/
def run (check : Check) : IO Unit := do
  let lib : System.FilePath := "/p/.lake/build/lib/libPlug.dylib"
  let info (plugins dynlibs : Array System.FilePath) (hosts : Bool) : Ideil.Project.ProjectInfo :=
    { setup? := some { plugins, dynlibs }, hostsPlugins := hosts }
  check "embedded refusal: precompiled imports in a process that cannot load them are refused"
    ((EngineBridge.embeddedRefusal? (info #[lib] #[] false)).any
      (·.startsWith "the built-in engine cannot load this project's precompiled code inside") &&
     (EngineBridge.embeddedRefusal? (info #[] #[lib, lib] false)).isSome) ""
  check "embedded refusal: none without precompiled imports, or in a process that loads them"
    ((EngineBridge.embeddedRefusal? (info #[] #[] false)).isNone &&
     (EngineBridge.embeddedRefusal? (info #[lib] #[lib] true)).isNone &&
     (EngineBridge.embeddedRefusal? {}).isNone) ""
  let noAnswer : Ideil.Project.ProjectInfo :=
    { setup? := some { warning? := some "not built" }, hostsPlugins := false }
  check "embedded refusal: a precompiling workspace whose lookup gave no answer is refused too"
    ((EngineBridge.embeddedRefusal? noAnswer (precompiles := true)).isSome &&
     (EngineBridge.embeddedRefusal? (info #[] #[] false) (precompiles := true)).isNone) ""
  -- the fixture: `Plug` precompiled, `Native.lean` calls its C-only function
  withTempDir fun tmp => do
    let tmp ← IO.FS.realPath tmp
    let proj := tmp / "proj"
    IO.FS.createDirAll proj
    for f in ["lakefile.toml", "lean-toolchain", "Plug.lean", "Native.lean", "Crash.lean"] do
      IO.FS.writeFile (proj / f) (← IO.FS.readFile ("tests/fixtures/pluginproj" / f))
    -- before Lake built the library: the lookup has no answer, the workspace precompiles
    let refusal : IO (Option String) := do
      try
        let (e, _) ← EngineBridge.createEngine {} .embedded (proj / "Native.lean")
        e.shutdown
        pure none
      catch err => pure (some (toString err))
    let b ← IO.Process.output { cmd := "lake", args := #["build"], cwd := proj }
    check "embedded refusal: the fixture's modules build" (b.exitCode == 0) (b.stdout ++ b.stderr)
    let old ← Ideil.Project.Trust.override.get
    Ideil.Project.Trust.override.set (some .off)
    try
      let r0 ← refusal
      check "embedded refusal: with the library not built yet, Native.lean is refused"
        (r0.any (·.startsWith "the built-in engine cannot load this project's precompiled code"))
        s!"{r0}"
      -- Lake builds the shared library when asked for the file's setup
      let s ← IO.Process.output
        { cmd := "lake", args := #["setup-file", "Native.lean"], cwd := proj }
      check "embedded refusal: the fixture's library builds" (s.exitCode == 0)
        (s.stdout ++ s.stderr)
      Ideil.Project.invalidate proj
      let r ← refusal
      check "embedded refusal: once built, the editor's embedded engine still refuses Native.lean"
        (r.any (·.startsWith "the built-in engine cannot load this project's precompiled code"))
        s!"{r}"
      let loose := tmp / "Loose.lean"
      IO.FS.writeFile loose "def x := 1\n"
      let rl ← try
          let (e, _) ← EngineBridge.createEngine {} .embedded loose
          e.shutdown
          pure none
        catch err => pure (some (toString err))
      check "embedded refusal: a file without precompiled imports is not refused" rl.isNone s!"{rl}"
    finally Ideil.Project.Trust.override.set old

end LeanTests.EmbeddedRefusal
