/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Elab.Term

/-!
# The runtime libraries IDEiL was built against, pinned

The shared-runtime worker (`Ideil.Engine.SharedRuntime`) runs IDEiL's engine on the Lean
toolchain's own shared runtime, which it loads from the installed toolchain at run time. It may do
so only when those libraries are the ones IDEiL's engine library was linked against: a library of
another build of the same version can differ in its data layout or its symbols, and the worker
would then fail in ways no message explains. So the build records the size and sha256 of each of
them, here, as a constant of the program, and the supervisor compares the installed files with it
before it starts the worker.

`buildPins` is computed while this module is compiled: the `build_runtime_pins%` term
(`elabBuildRuntimePins`) reads the
libraries of the toolchain that compiles it (the `lean` running the elaboration, the same one Lake
links the engine library with) and hashes them with `/usr/bin/shasum`. Lake compiles a module again
when the toolchain changes, so the constant follows the toolchain. A copy of the hashes beside the
libraries would prove nothing; a constant inside the signed app does. On a system without those
libraries (not macOS) the list is empty and the worker is never started.

## Main definitions

* `libNames`: the toolchain's runtime libraries, in the order the launcher loads them.
* `Pin`: one library's name, size and sha256.
* `buildPins`: the pins of IDEiL's build.

## References

* `docs/decisions/WP7-EN9-shared-runtime-worker.md`: the design and the alternatives.
* `c/ideil_engine_rt.c`: the launcher, which loads the same libraries in the same order.
-/

namespace Ideil.Engine.SharedRuntime

/-- The Lean toolchain's runtime libraries the shared-runtime worker loads, each after the ones it
links (`c/ideil_engine_rt.c` holds the same list), all in the toolchain's `lib/lean`. -/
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

/-- The pins of the libraries in `dir` (`shasum -a 256` over `libNames`, sizes from the file
system); empty unless every library is there and hashed. -/
def readPins (dir : System.FilePath) : IO (Array Pin) := do
  let paths := libNames.map fun (n : String) => dir / n
  unless ← paths.allM (·.pathExists) do return #[]
  let out ← IO.Process.output
    { cmd := "/usr/bin/shasum", args := #["-a", "256"] ++ paths.map (·.toString) }
  if out.exitCode != 0 then return #[]
  let sums := (out.stdout.splitOn "\n").filterMap fun l =>
    (l.splitOn " ").head?.filter (·.length == 64)
  if sums.length != libNames.size then return #[]
  (libNames.zip sums.toArray).mapM fun (n, h) => do
    return { name := n, bytes := (← (dir / n).metadata).byteSize.toNat, sha256 := h }

/-- The `lib/lean` of the toolchain whose `lean` runs this code: the running executable's
`../lib/lean` when it holds `libleanshared.dylib` (the compiler, during a build), else none. -/
def compilerLibDir? : IO (Option System.FilePath) := do
  let some root := (← IO.appPath).parent.bind (·.parent) | return none
  let dir := root / "lib" / "lean"
  return if ← (dir / "libleanshared.dylib").pathExists then some dir else none

/-- `build_runtime_pins%`: the pins of the toolchain compiling this module, as an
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
