/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.Rt.Proc
import LeanTests.Support.TempDir
import Ideil.Project.ConfigDir
import Ideil.Project.Library

/-!
# Sampling and ending a process

The supervised engine's watchdog samples its worker's memory and CPU time
(`Ideil.Rt.Proc.sample`). It reads them in this process; a worker that is gone is answered as gone,
so a watchdog that samples it again starts no `ps` each time. A blueprint session that is replaced
is ended with everything it started (`Ideil.Rt.IO.termTree`, what `Project.Build.stopResident`
runs): no grandchild survives. The process probe
(`Ideil.Rt.IO.probeProcess`) reads only "no such process" as gone (`liveness`).
-/

namespace LeanTests.ProcSample

open LeanTests.Support (Check withRtTempDir)
open Ideil.Rt.IO (ProcessAnswer)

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
    alive ← kids.filterM Ideil.Rt.IO.processExists
    if alive.isEmpty then break
    IO.sleep 20
  check "end: a replaced session's tree ends, no grandchild survives (termTree)"
    (kids.size ≥ 2 && alive.isEmpty) s!"{kids} alive {alive}"

/-- The process probe (`Ideil.Rt.IO.probeProcess`, `processExists`) and the removals that rest
on it: this process runs, a reaped child is gone, a process of another user (launchd, process 1)
is `.otherUser` and exists, an id that names no single process makes the probe throw. A Save's
temporary file named for a gone process is swept and one named for process 1 is kept
(`ConfigDir.sweepTemps`); a Library partial folder recorded for process 1 is held, one recorded
for a gone process is not (`Library.partialOwned`). -/
def liveness (check : Check) : IO Unit := withRtTempDir fun tmp => do
  let me := (← IO.Process.getPID).toNat
  let probe (pid : Nat) : IO String := do
    try return reprStr (← Ideil.Rt.IO.probeProcess pid) catch e => return s!"error {e}"
  check "liveness: this process is running" ((← probe me) == reprStr ProcessAnswer.running) ""
  let c ← Ideil.Rt.IO.spawnUngated { cmd := "/usr/bin/true" }
  discard <| c.wait
  let dead := c.pid.toNat
  check "liveness: a child that ended and was reaped is gone"
    ((← probe dead) == reprStr ProcessAnswer.gone && !(← Ideil.Rt.IO.processExists dead)) ""
  let one ← probe 1
  check "liveness: a process of another user (process 1) is otherUser and exists, never gone"
    (one == reprStr ProcessAnswer.otherUser && (← Ideil.Rt.IO.processExists 1)) one
  for bad in [0, 2 ^ 31, 2 ^ 32 + 5] do
    let r ← probe bad
    check s!"liveness: {bad} names no single process: the probe throws, it never says gone"
      (r.startsWith "error") r
  -- the sweep of a Save's temporary files
  let f := tmp / "a.json"
  IO.FS.writeFile f "{}"
  IO.FS.writeFile (tmp / s!"a.json.{dead}-0.tmp") "x"
  IO.FS.writeFile (tmp / "a.json.1-0.tmp") "x"
  Ideil.Project.ConfigDir.sweepTemps f
  check "sweepTemps: the file of a gone process is removed, that of process 1 is kept"
    (!(← (tmp / s!"a.json.{dead}-0.tmp").pathExists) && (← (tmp / "a.json.1-0.tmp").pathExists)) ""
  -- the process a Library partial folder is recorded for
  let owned (pid : Nat) : IO Bool := do
    let d := tmp / s!"part-{pid}"
    IO.FS.createDirAll (d / ".git")
    IO.FS.writeFile (d / ".git" / Ideil.Project.Library.ownerName) s!"{pid}\n"
    Ideil.Project.Library.partialOwned d
  check "partialOwned: a folder of process 1 is owned, one of a gone process is not"
    ((← owned 1) && !(← owned dead)) ""

end LeanTests.ProcSample
