/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Elab.Term
import Ideil.Kernel.BuildHash

/-!
# The checker programs that IDEiL was built with, pinned

The re-check that gives a file its double tick runs a program of the Lean toolchain
(`bin/con-leche`) on an export of the file. IDEiL decides at run time which toolchain is its own
(`Ideil.Rt.sysroot`: `LEAN_SYSROOT`, or else the folder of elan for the version). Thus, it is
possible that the folder holds a different program with the name of the checker.

A positive mark must come from the checker that the mark names. Thus, the build records the size and
the sha256 of each checker here, as a constant of the program. `Ideil.Kernel.Verify.runChecker`
takes no verdict from a program that is different. It reads the program one time, compares those
bytes, and runs a private copy of the same bytes (`Ideil.Kernel.Verify.stageChecker`).

`checkerPins` is calculated when this module is compiled, in the same way as the pins of the runtime
libraries (`Ideil.Engine.SharedRuntime.buildPins`). The `build_checker_pins%` term reads the
checkers next to the `lean` that runs the elaboration. It hashes them with `/usr/bin/shasum`
(`Ideil.Kernel.BuildHash.sha256Files`, which the pins of the runtime also use). A toolchain without
a checker gives no pin for it. Then IDEiL takes no verdict from a program of that name.

## Main definitions

* `checkerNames`: the checker programs of the `bin/` folder of the toolchain.
* `CheckerPin`: the name, the size and the sha256 of one program.
* `checkerPins`: the pins of the IDEiL build.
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

/-- The pins of the checkers in `dir` (from `Ideil.Kernel.BuildHash.sha256Files`, with the sizes
from the file system). There is one pin for each program of `checkerNames` that is in `dir`. There
are no pins when the hashing fails. -/
def readCheckerPins (dir : System.FilePath) : IO (Array CheckerPin) := do
  let names ← checkerNames.filterM fun (n : String) => (dir / n).pathExists
  let some sums ← Ideil.Kernel.BuildHash.sha256Files (names.map fun (n : String) => dir / n)
    | return #[]
  (names.zip sums).mapM fun (n, h) => do
    return { name := n, bytes := (← (dir / n).metadata).byteSize.toNat, sha256 := h }

/-- `build_checker_pins%`: the pins of the checkers of the toolchain that compiles this module, as
an `Array (String × Nat × String)` literal (`elabBuildCheckerPins`). -/
syntax (name := buildCheckerPinsTerm) "build_checker_pins%" : term

open Lean Elab Term in
/-- The elaborator of `build_checker_pins%`. It gives `readCheckerPins` of the folder of the `lean`
that runs it. -/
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
