/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# An initializer that leaves a marker

Planted for the proofs check's self-test, which imports this module in place of the toolchain's
`Init` in the printing step (`printEnvWith`). Its initializer runs only in a process that imports
the module with initializers enabled and its extensions loaded, and then writes the file
`planted-initializer-InitMarkEarly-<pid>` into the process's current folder (the self-test's scratch
folder). So the self-test sees directly whether that import ran an initializer, without reading a
flag of the process.
-/

namespace ProofsPlanted.InitMarkEarly

/-- A reference made after the marker is written. -/
initialize marked : IO.Ref Nat ← do
  IO.FS.writeFile s!"planted-initializer-InitMarkEarly-{← IO.Process.getPID}" ""
  IO.mkRef 0

end ProofsPlanted.InitMarkEarly
