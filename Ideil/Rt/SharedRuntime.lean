/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO

/-!
# The runtime calls for the check of the shared-runtime worker

The shared-runtime worker of the engine (`Ideil.Engine.SharedRuntime`) uses two system calls, over
`c/ideil_rtcheck.c`:

* `sha256File`: the sha256 of a file. The supervisor compares it with the hashes of the runtime
  libraries of the Lean toolchain, recorded when IDEiL was built. It uses CommonCrypto, 1 MiB at a
  time. The 170 MB `libleanshared.dylib` takes about a tenth of a second.
* `runtimeImage`: the file of the loaded image that holds the Lean runtime. In the statically linked
  `ideil-engine`, this is the executable. In the shared-runtime worker, it is the
  `libleanshared.dylib` of the toolchain. Thus, the worker knows that it can load the plugins of
  Lake (`runtimeIsShared`).

Verify This Build (`Ideil.Project.BuildVerify`) also hashes the files of the app with `sha256File`.
It hashes the normalized bytes of a program with `sha256Bytes`. It finds the identity slot in a
program with `bytesFind`.
-/

namespace Ideil.Rt

/-- The lowercase hex sha256 of the bytes of the file at `path`. The function throws when it cannot
open or read the file. -/
@[extern "ideil_sha256_file"] opaque sha256File (path : @& String) : IO String

/-- The lowercase hex sha256 of `b` (`""` on a system without CommonCrypto). -/
@[extern "ideil_sha256_bytes"] opaque sha256Bytes (b : @& ByteArray) : String

/-- The first index at or after `start` where `needle` occurs in `hay`, or else `hay.size`. It uses
`memmem` of the C library, because a loop in Lean over a program of 200 MB takes seconds. -/
@[extern "ideil_bytes_find"]
opaque bytesFind (hay needle : @& ByteArray) (start : USize) : USize

/-- The path of the loaded image (executable or library) that defines the Lean runtime. It is `""`
when the system does not tell. -/
@[extern "ideil_runtime_image"] opaque runtimeImage : Unit → IO String

/-- True if this process runs on the shared runtime of the Lean toolchain. That is, the image that
holds the runtime is `libleanshared.dylib` (`runtimeImage`). -/
def runtimeIsShared : IO Bool := do
  return (System.FilePath.mk (← runtimeImage ())).fileName == some "libleanshared.dylib"

end Ideil.Rt
