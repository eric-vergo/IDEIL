/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Elab.Term
import Ideil.Kernel.BuildHash

/-!
# The runtime libraries that IDEiL was built against, pinned

The shared-runtime worker (`Ideil.Engine.SharedRuntime`) runs the engine of IDEiL on the own shared
runtime of the Lean toolchain. It loads this runtime from the installed toolchain at run time. It
can do this only when those libraries are the libraries that the engine library of IDEiL was linked
against. A library of a different build of the same version can have a different data layout or
different symbols. The worker then fails in ways that no message explains. Thus, the build records
the size and the sha256 of each of them here, as a constant of the program. The supervisor compares
the installed files with it before it starts the worker.

`buildPins` is calculated when this module is compiled. The `build_runtime_pins%` term
(`elabBuildRuntimePins`) reads the libraries of the toolchain that compiles it. That is the `lean`
that runs the elaboration, the same one that Lake links the engine library with. The term hashes the
libraries with `/usr/bin/shasum` (`Ideil.Kernel.BuildHash.sha256Files`, which the checker pins also
use). Lake compiles a module again when the toolchain changes, so the constant follows the
toolchain. A copy of the hashes next to the libraries proves nothing, but a constant in the signed
app does. On a system without those libraries (not macOS), the list is empty and the worker never
starts.

## Main definitions

* `libNames`: the runtime libraries of the toolchain, in the order that the launcher loads them.
* `Pin`: the name, size and sha256 of one library.
* `buildPins`: the pins of the IDEiL build.

## References

* `docs/design/engine-worker.md`: the design and the alternatives.
* `c/ideil_engine_rt.c`: the launcher, which loads the same libraries in the same order.
-/

namespace Ideil.Engine.SharedRuntime

/-- The runtime libraries of the Lean toolchain that the shared-runtime worker loads, each after the
libraries that it links (`c/ideil_engine_rt.c` holds the same list). All are in the `lib/lean` of
the toolchain. -/
def libNames : Array String :=
  #["libleanshared.dylib", "libleanshared_1.dylib", "libleanshared_2.dylib",
    "libInit_shared.dylib", "libLake_shared.dylib"]

/-- One runtime library as IDEiL's build saw it. -/
structure Pin where
  /-- The file name in the toolchain's `lib/lean` (one of `libNames`). -/
  name : String
  /-- Its size in bytes. -/
  bytes : Nat
  /-- The lowercase hex sha256 of its bytes. -/
  sha256 : String
  deriving Repr, BEq, Inhabited

/-- The pins of the libraries in `dir` (`shasum -a 256` over `libNames`, with sizes from the file
system). The result is empty unless each library is there and hashed. -/
def readPins (dir : System.FilePath) : IO (Array Pin) := do
  let paths := libNames.map fun (n : String) => dir / n
  unless ← paths.allM (·.pathExists) do return #[]
  let some sums ← Ideil.Kernel.BuildHash.sha256Files paths | return #[]
  (libNames.zip sums).mapM fun (n, h) => do
    return { name := n, bytes := (← (dir / n).metadata).byteSize.toNat, sha256 := h }

/-- The `lib/lean` of the toolchain whose `lean` runs this code. This is the `../lib/lean` of the
running executable when it holds `libleanshared.dylib` (the compiler, during a build). If not, the
result is none. -/
def compilerLibDir? : IO (Option System.FilePath) := do
  let some root := (← IO.appPath).parent.bind (·.parent) | return none
  let dir := root / "lib" / "lean"
  return if ← (dir / "libleanshared.dylib").pathExists then some dir else none

/-- `build_runtime_pins%`: the pins of the toolchain that compiles this module, as an
`Array (String × Nat × String)` literal (`elabBuildRuntimePins`). -/
syntax (name := buildRuntimePinsTerm) "build_runtime_pins%" : term

open Lean Elab Term in
/-- The elaborator of `build_runtime_pins%`: `readPins` of `compilerLibDir?`, empty where there is
no such toolchain. -/
@[term_elab buildRuntimePinsTerm] def elabBuildRuntimePins : TermElab := fun _ _ => do
  let pins ← match ← compilerLibDir? with
    | some dir => readPins dir
    | none => pure #[]
  return toExpr (pins.map fun p => (p.name, p.bytes, p.sha256))

/-- The runtime libraries of the toolchain IDEiL was built with, as the build saw them. -/
def buildPins : Array Pin :=
  (build_runtime_pins% : Array (String × Nat × String)).map fun (name, bytes, sha256) =>
    { name, bytes, sha256 }

end Ideil.Engine.SharedRuntime
