/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Hashes taken when IDEiL is compiled

The build records the size and the sha256 of programs and libraries of the toolchain that compiles
IDEiL. These are the checker programs (`Ideil.Kernel.checkerPins`) and the libraries of the shared
runtime (`Ideil.Engine.SharedRuntime.buildPins`). Both terms run in the `lean` that compiles them.
The C shims of IDEiL (`Ideil.Rt.IO`, `Ideil.Rt.sha256File`) are not loaded there. Thus,
`/usr/bin/shasum` calculates the hashes, and this module runs it one time for both terms.
-/

namespace Ideil.Kernel.BuildHash

/-- The lowercase hex sha256 of each file of `paths`, in order, from one run of
`/usr/bin/shasum -a 256`. The result is `none` unless the run exited 0 and gave one 64-digit hash
for each file. This function is for the build-time pins only. It starts a process, and IDEiL never
calls it at run time. -/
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
