/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO

/-!
# Process sampling

The resident memory and CPU time of a process: read in this process (`sample`, the system's task
information), else from one `ps -o rss=,time=` run (`psSample`). The supervised engine's watchdog
samples its worker every few seconds, and the `ideil-engine` test tool reads the same numbers for
its memory and watchdog checks.
-/

namespace Ideil.Rt.Proc

/-- `ps -o time=` (`[[dd-]hh:]mm:ss.cc`) in ms. -/
def parseCpuTime (s : String) : Option Nat := do
  let (days, hms) ← match s.trimAscii.toString.splitOn "-" with
    | [t] => some (0, t)
    | [d, t] => d.toNat?.map (·, t)
    | _ => none
  let parts := hms.splitOn ":"
  let mut ms := 0
  for p in parts do
    let (w, f) := match p.splitOn "." with
      | [w, f] => (w, f)
      | _ => (p, "")
    let w ← w.toNat?
    let f3 := (f.take 3).toString
    let fms := if f3.isEmpty then 0 else
      (f3.toNat?.getD 0) * (match f3.length with | 1 => 100 | 2 => 10 | _ => 1)
    ms := ms * 60 + w * 1000 + fms
  return days * 86400000 + ms

/-- `pid`'s resident set size (KB) and CPU time (ms, `none` when `ps` printed none it could
read); `none` when `ps` fails, takes longer than `timeoutMs` or the process is gone. -/
def psSample (pid : Nat) (timeoutMs : Nat := 2000) : IO (Option (Nat × Option Nat)) := do
  let ps : Ideil.Rt.IO.SpawnArgs :=
    -- by full path on macOS: never a `ps` that `PATH` or the working directory (an opened folder)
    -- could name
    { cmd := if System.Platform.isOSX then "/bin/ps" else "ps",
      args := #["-o", "rss=,time=", "-p", toString pid] }
  let o? ← try Ideil.Rt.IO.runUngated ps (timeoutMs? := some timeoutMs) catch _ => pure none
  let some o := o? | return none
  let ws := (o.stdout.trimAscii.toString.splitOn " ").filter (!·.isEmpty)
  let some kb := ws[0]?.bind (·.toNat?) | return none
  return some (kb, ws[1]?.bind parseCpuTime)

/-- `pid`'s resident size in KiB (high 32 bits) and CPU time in ms (low 32 bits) from the
system's task information (`c/ideil_procinfo.c`), read without starting a process; `2^64 - 2`
when the system cannot read it (the process is gone, or another user's), `2^64 - 1` when the system
has no such call (not macOS). -/
@[extern "ideil_proc_sample"] opaque sampleRaw (pid : UInt32) : IO UInt64

/-- `pid`'s resident set size (KB) and CPU time (ms), as `psSample` answers them: read in this
process (`sampleRaw`), so a watchdog poll starts no `ps`; `none` for a process the system cannot
read (a worker that is gone is not sampled again by a `ps` each time); from `psSample` only on a
system without the task information (not macOS). -/
def sample (pid : Nat) (timeoutMs : Nat := 2000) : IO (Option (Nat × Option Nat)) := do
  if pid ≥ 2 ^ 32 then return none
  let r ← sampleRaw pid.toUInt32
  if r == UInt64.ofNat (2 ^ 64 - 2) then return none
  if r != UInt64.ofNat (2 ^ 64 - 1) then
    return some ((r >>> 32).toNat, some (r &&& 0xFFFFFFFF).toNat)
  psSample pid timeoutMs

end Ideil.Rt.Proc
