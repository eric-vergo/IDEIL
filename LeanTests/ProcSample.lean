/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.Rt.Proc
import LeanTests.Support.Liveness

/-!
# Sampling and ending a process

The supervised engine's watchdog samples its worker's memory and CPU time
(`Ideil.Rt.Proc.sample`). It reads them in this process; a worker that is gone is answered as gone,
so a watchdog that samples it again starts no `ps` each time. A blueprint session that is replaced
is ended with everything it started (`Ideil.Rt.IO.termTree`, what `Project.Build.stopResident`
runs): no grandchild survives. The tests' probe of whether a process exists
(`LeanTests.Support.processExists`) reads only "no such process" as gone (`liveness`).
-/

namespace LeanTests.ProcSample

open LeanTests.Support (Check)

/-- The checks. -/
def run (check : Check) : IO Unit := do
  let me := (← IO.Process.getPID).toNat
  let r ← Ideil.Rt.Proc.sample me
  check "sample: this process's memory and CPU time are read" (r.any (·.1 > 0)) s!"{r}"
  -- a child that ended and was reaped: its pid names no process
  let c ← Ideil.Rt.IO.spawnUngated { cmd := "/usr/bin/true" }
  let pid := c.pid.toNat
  discard <| c.wait
  if System.Platform.isOSX then
    let raw ← Ideil.Rt.Proc.sampleRaw pid.toUInt32
    check "sample: a process that is gone is answered as gone (no ps is started)"
      (raw == UInt64.ofNat (2 ^ 64 - 2)) s!"{raw}"
  check "sample: a process that is gone has no sample" ((← Ideil.Rt.Proc.sample pid).isNone) ""
  -- a child with two grandchildren, ended as a replaced session is
  let p ← Ideil.Rt.IO.spawnUngated
    { cmd := "/bin/sh", args := #["-c", "/bin/sleep 60 & /bin/sleep 60 & wait"] }
  let mut kids : Array Nat := #[]
  for _ in [0:100] do
    kids ← Ideil.Rt.IO.descendants p.pid.toNat
    if kids.size ≥ 2 then break
    IO.sleep 20
  let _ ← IO.asTask (do discard <| p.wait)
  Ideil.Rt.IO.termTree p.pid.toNat
  -- (an ended orphan is reaped by the system shortly after)
  let mut alive := kids
  for _ in [0:50] do
    alive ← kids.filterM LeanTests.Support.processExists
    if alive.isEmpty then break
    IO.sleep 20
  check "end: a replaced session's tree ends, no grandchild survives (termTree)"
    (kids.size ≥ 2 && alive.isEmpty) s!"{kids} alive {alive}"

/-- The tests' probe of a process (`LeanTests.Support.processExists`): this process exists, a
reaped child does not, a process of another user (launchd, process 1) exists, and an id that names
no single process makes the probe throw rather than answer "gone". -/
def liveness (check : Check) : IO Unit := do
  let me := (← IO.Process.getPID).toNat
  check "liveness: this process exists" (← LeanTests.Support.processExists me) ""
  let c ← Ideil.Rt.IO.spawnUngated { cmd := "/usr/bin/true" }
  discard <| c.wait
  let gone ← LeanTests.Support.processExists c.pid.toNat
  check "liveness: a child that ended and was reaped is gone" (!gone) ""
  let other ← try (if ← LeanTests.Support.processExists 1 then pure "" else pure "gone")
    catch e => pure (toString e)
  check "liveness: a process of another user (process 1) exists, the refusal is no \"gone\""
    other.isEmpty other
  for bad in [0, 2 ^ 31, 2 ^ 32 + 5] do
    let r ← try (do discard <| LeanTests.Support.processExists bad; pure "answered")
      catch _ => pure ""
    check s!"liveness: {bad} names no single process: the probe throws, it never says gone"
      r.isEmpty r

end LeanTests.ProcSample
