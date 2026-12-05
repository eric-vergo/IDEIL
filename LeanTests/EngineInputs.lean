/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Embedded
import Ideil.UI.EngineBridge.Config
import LeanTests.Support.Check
import LeanTests.Support.TempDir

/-!
# The inputs an engine lists for its check

Checks of the pure parts of `Ideil.Engine.Embedded.inputs` and of the stamps of native libraries:

1. a file is the toolchain's by whole path components of its folder (`inToolchainLib`): a folder
   whose name only begins with the name of the toolchain's library is not it;
2. the files that an import of a module reads (`importParts`): the `.olean` first, the server and
   private parts of a `module` file, the compiled code; for a file that is not a `module` file the
   `.olean` and the compiled code alone;
3. the interval of the periodic question about the inputs (`EngineBridge.inputsIntervalMs`): the
   poll interval while a round is short, else the share's multiple of its measured duration, so a
   round takes at most that part of one core;
4. a native library that this process loaded keeps the stamp it had before the load
   (`noteLoaded`): a later record of the same file does not replace it, so a library rebuilt after
   the load stays a change.
-/

namespace LeanTests.EngineInputs

open Ideil.Engine.Embedded
open LeanTests.Support (Check withTempDir)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let lib := "/opt/lean/lib/lean"
  check "engine inputs: a file is the toolchain's by whole components of its folder"
    (inToolchainLib lib "/opt/lean/lib/lean/Init/Prelude.olean" &&
     inToolchainLib lib "/opt/lean/lib/lean" &&
     !inToolchainLib lib "/opt/lean/lib/lean-x/Lean/Foo.olean" &&
     !inToolchainLib lib "/opt/lean/lib/leanx/Foo.olean" &&
     !inToolchainLib lib "/w/.lake/build/lib/lean/Lean/Foo.olean") ""
  let parts := importParts "/w/.lake/build/lib/lean/A/B.olean"
  check "engine inputs: an import of a module reads its .olean, its server and private parts and \
      its compiled code, the .olean first"
    (parts.map toString == #["/w/.lake/build/lib/lean/A/B.olean",
      "/w/.lake/build/lib/lean/A/B.olean.server", "/w/.lake/build/lib/lean/A/B.olean.private",
      "/w/.lake/build/lib/lean/A/B.ir.sig", "/w/.lake/build/lib/lean/A/B.ir"])
    s!"{parts}"
  let plain := importParts "/w/.lake/build/lib/lean/A/B.olean" (isModule := false)
  check "engine inputs: an import of a file that is not a module file reads its .olean and its \
      compiled code, not the parts of the other levels"
    (plain.map toString == #["/w/.lake/build/lib/lean/A/B.olean",
      "/w/.lake/build/lib/lean/A/B.ir.sig", "/w/.lake/build/lib/lean/A/B.ir"]) s!"{plain}"
  let iv := Ideil.UI.EngineBridge.inputsIntervalMs
  let cfg : Ideil.UI.EngineBridge.Config := {}
  check "engine inputs: the periodic question comes every 2 s while a round takes at most 20 ms, \
      then 100 times the round's duration (at most 1 % of one core); share 0 keeps 2 s"
    (cfg.inputsPollMs == 2000 && cfg.inputsCoreShare == 100 &&
     iv 2000 100 0 == 2000 && iv 2000 100 20 == 2000 && iv 2000 100 21 == 2100 &&
     iv 2000 100 150 == 15000 && iv 2000 0 150 == 2000 &&
     -- the share bound: a round of `c` ms in an interval of `iv … c` ms is at most 1 %
     (List.range 400).all fun c => 100 * c ≤ iv 2000 100 c)
    s!"{iv 2000 100 150}"
  withTempDir fun tmp => do
    let p := tmp / "libprobe.dylib"
    IO.FS.writeFile p "first"
    let before ← fileStamp p
    noteLoaded p before
    IO.sleep 20
    IO.FS.writeFile p "second build"
    noteLoaded p (← fileStamp p)
    let kept := (← loadedLibs.get).find? (·.1 == p) |>.map (·.2)
    check "engine inputs: a library keeps the stamp it had when this process loaded it; a later \
        record does not replace it"
      (before.isSome && kept == some before && (← fileStamp p) != before) s!"{kept} {before}"
    check "engine inputs: the reason of a library changed after its load names the file"
      (libChangedWhy p == "libprobe.dylib changed after its engine loaded it") (libChangedWhy p)

end LeanTests.EngineInputs
