/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO

/-!
# The runtime calls of the shared-runtime worker's check

Two system calls the engine's shared-runtime worker needs (`Ideil.Engine.SharedRuntime`), over
`c/ideil_rtcheck.c`:

* `sha256File`: the sha256 of a file, which the supervisor compares with the hashes of the Lean
  toolchain's runtime libraries recorded when IDEiL was built (CommonCrypto, 1 MiB at a time: the
  170 MB `libleanshared.dylib` in about a tenth of a second);
* `runtimeImage`: the file of the loaded image that holds the Lean runtime. In the statically
  linked `ideil-engine` that is the executable; in the shared-runtime worker it is the toolchain's
  `libleanshared.dylib`, which is how the worker knows it may load Lake's plugins
  (`runtimeIsShared`).

Verify This Build (`Ideil.Project.BuildVerify`) hashes the app's files with `sha256File` too, and a
program's normalised bytes with `sha256Bytes`, and finds the identity slot in a program with
`bytesFind`.
-/

namespace Ideil.Rt

/-- The lowercase hex sha256 of the bytes of the file at `path`; throws when it cannot be opened
or read. -/
@[extern "ideil_sha256_file"] opaque sha256File (path : @& String) : IO String

/-- The lowercase hex sha256 of `b` (`""` on a system without CommonCrypto). -/
@[extern "ideil_sha256_bytes"] opaque sha256Bytes (b : @& ByteArray) : String

/-- The first index at or after `start` where `needle` occurs in `hay`, else `hay.size` (the C
library's `memmem`: a Lean loop over a 200 MB program took seconds). -/
@[extern "ideil_bytes_find"]
opaque bytesFind (hay needle : @& ByteArray) (start : USize) : USize

/-- The path of the loaded image (executable or library) that defines the Lean runtime; `""` when
the system does not say. -/
@[extern "ideil_runtime_image"] opaque runtimeImage : Unit → IO String

/-- Whether this process runs on the Lean toolchain's shared runtime: the image that holds the
runtime is `libleanshared.dylib` (`runtimeImage`). -/
def runtimeIsShared : IO Bool := do
  return (System.FilePath.mk (← runtimeImage ())).fileName == some "libleanshared.dylib"

end Ideil.Rt
