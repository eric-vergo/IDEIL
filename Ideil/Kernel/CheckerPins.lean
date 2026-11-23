/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Elab.Term

/-!
# The checker programs IDEiL was built with, pinned

The re-check that gives a file its double tick runs a program of the Lean toolchain
(`bin/con-leche`) on an export of the file. Which toolchain is IDEiL's own is
decided at run time (`Ideil.Rt.sysroot`: `LEAN_SYSROOT`, else elan's folder for the version), so
the folder could hold another program under the checker's name. A positive mark must come from
the checker the mark names: the build records the size and sha256 of each checker here, as a
constant of the program, and `Ideil.Kernel.Verify.runChecker` takes no verdict from a program
that differs (it reads the program once, compares those bytes and runs a private copy of them:
`Ideil.Kernel.Verify.stageChecker`).

`checkerPins` is computed while this module is compiled, as the runtime libraries' pins are
(`Ideil.Engine.SharedRuntime.buildPins`, a layer above this one, which is why the few lines that
hash are written again here): the `build_checker_pins%` term reads the checkers beside the
`lean` that runs the elaboration and hashes them with `/usr/bin/shasum`. A toolchain without a
checker gives no pin for it, and then no verdict is taken from any program of that name.

## Main definitions

* `checkerNames`: the checker programs of the toolchain's `bin/`.
* `CheckerPin`: one program's name, size and sha256.
* `checkerPins`: the pins of IDEiL's build.
-/

namespace Ideil.Kernel

/-- The checker programs IDEiL runs from its toolchain's `bin/`. -/
def checkerNames : Array String := #["con-leche"]

/-- One checker program as IDEiL's build saw it. -/
structure CheckerPin where
  /-- The file name in the toolchain's `bin` (one of `checkerNames`). -/
  name : String
  /-- Its size in bytes. -/
  bytes : Nat
  /-- The lowercase hex sha256 of its bytes. -/
  sha256 : String
  deriving Repr, BEq, Inhabited

/-- The pins of the checkers in `dir` (`shasum -a 256`, sizes from the file system): one per
program of `checkerNames` that is there and was hashed. -/
def readCheckerPins (dir : System.FilePath) : IO (Array CheckerPin) := do
  let mut out := #[]
  for n in checkerNames do
    let p := dir / n
    unless ← p.pathExists do continue
    let r ← IO.Process.output { cmd := "/usr/bin/shasum", args := #["-a", "256", p.toString] }
    let h := (r.stdout.splitOn " ").headD ""
    if r.exitCode == 0 && h.length == 64 then
      out := out.push { name := n, bytes := (← p.metadata).byteSize.toNat, sha256 := h }
  return out

/-- `build_checker_pins%`: the pins of the checkers of the toolchain compiling this module, as an
`Array (String × Nat × String)` literal (`elabBuildCheckerPins`). -/
syntax (name := buildCheckerPinsTerm) "build_checker_pins%" : term

open Lean Elab Term in
/-- The elaborator of `build_checker_pins%`: `readCheckerPins` of the folder of the running
`lean`. -/
@[term_elab buildCheckerPinsTerm] def elabBuildCheckerPins : TermElab := fun _ _ => do
  let pins ← match (← IO.appPath).parent with
    | some dir => readCheckerPins dir
    | none => pure #[]
  return toExpr (pins.map fun p => (p.name, p.bytes, p.sha256))

/-- The checker programs of the toolchain IDEiL was built with, as the build saw them. -/
def checkerPins : Array CheckerPin :=
  (build_checker_pins% : Array (String × Nat × String)).map fun (name, bytes, sha256) =>
    { name, bytes, sha256 }

end Ideil.Kernel
