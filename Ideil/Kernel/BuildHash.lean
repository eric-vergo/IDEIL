/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Hashes taken while IDEiL compiles

The build records the size and sha256 of programs and libraries of the toolchain that compiles it
(the checker programs, `Ideil.Kernel.checkerPins`; the shared runtime's libraries,
`Ideil.Engine.SharedRuntime.buildPins`). Both terms run inside the compiling `lean`, where IDEiL's
C shims (`Ideil.Rt.IO`, `Ideil.Rt.sha256File`) are not loaded, so the hashes are taken by
`/usr/bin/shasum`: here, once for both.
-/

namespace Ideil.Kernel.BuildHash

/-- The lowercase hex sha256 of each file of `paths`, in order, by one run of
`/usr/bin/shasum -a 256`; `none` unless the run exited 0 and gave one 64-digit hash per file. For
the build-time pins only: it starts a process and is never called at run time. -/
def sha256Files (paths : Array System.FilePath) : IO (Option (Array String)) := do
  if paths.isEmpty then return some #[]
  let out ← IO.Process.output
    { cmd := "/usr/bin/shasum", args := #["-a", "256"] ++ paths.map (·.toString) }
  if out.exitCode != 0 then return none
  let sums := (out.stdout.splitOn "\n").filterMap fun l =>
    (l.splitOn " ").head?.filter (·.length == 64)
  if sums.length != paths.size then return none
  return some sums.toArray

end Ideil.Kernel.BuildHash
