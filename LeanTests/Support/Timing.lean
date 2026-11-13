/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# CPU time for timing checks

The CPU time of the test process, for timing checks that must not fail because other processes
load the machine (a wall-clock bound measured the load: `50k first frame < 150 ms` failed at
169 ms under a parallel build and passed at 122 ms alone). Read from `ps -o cputime=` (user plus
system time, centiseconds on macOS and procps); `none` when `ps` cannot be run.
-/

namespace LeanTests.Support

/-- `[[H:]M:]S.cc` (ps's `cputime`) in milliseconds. -/
def parseCpuTime (t : String) : Option Nat := do
  let parts := (t.trimAscii.toString.splitOn ":").reverse
  let secParts := (parts.headD "").splitOn "."
  let s ← (secParts.headD "").toNat?
  let frac := secParts.getD 1 "0"
  let cs ← (frac.take 2).toString.toNat?
  let cs := if frac.length == 1 then cs * 10 else cs
  let m ← (parts.getD 1 "0").toNat?
  let h ← (parts.getD 2 "0").toNat?
  return ((h * 60 + m) * 60 + s) * 1000 + cs * 10

/-- This process's CPU time so far (ms), `none` when unknown. -/
def cpuMs : IO (Option Nat) := do
  try
    let out ← IO.Process.output
      { cmd := "ps", args := #["-o", "cputime=", "-p", toString (← IO.Process.getPID)] }
    return if out.exitCode == 0 then parseCpuTime out.stdout else none
  catch _ => return none

/-- Run `act`; its CPU time (ms) when known, else its wall time, with the wall time. -/
def timed {α : Type} (act : IO α) : IO (α × Nat × Nat) := do
  let c0 ← cpuMs
  let w0 ← IO.monoMsNow
  let a ← act
  let w1 ← IO.monoMsNow
  let c1 ← cpuMs
  let cpu := match c0, c1 with | some x, some y => y - x | _, _ => w1 - w0
  return (a, cpu, w1 - w0)

/-- Evaluate `f ()`; its CPU time (ms) when known, else its wall time, with the wall time. A
thunk, so the work happens between the two readings. -/
def timedPure {α : Type} (f : Unit → α) : IO (α × Nat × Nat) := do
  let c0 ← cpuMs
  let w0 ← IO.monoMsNow
  let a := f ()
  let w1 ← IO.monoMsNow
  let c1 ← cpuMs
  let cpu := match c0, c1 with | some x, some y => y - x | _, _ => w1 - w0
  return (a, cpu, w1 - w0)

/-- The 1-minute load average, from `sysctl` (0 when it cannot be read). -/
def loadAvg : IO Float := do
  try
    let out ← IO.Process.output { cmd := "/usr/sbin/sysctl", args := #["-n", "vm.loadavg"] }
    let toks := (out.stdout.splitOn " ").filter fun t => !t.isEmpty && t != "{" && t != "}"
    match toks.head? with
    | some t =>
      let (i, f) := match t.splitOn "." with | [a, b] => (a, b) | [a] => (a, "") | _ => ("0", "")
      let den := (10 : Float) ^ f.length.toFloat
      return i.toNat!.toFloat + f.toNat!.toFloat / den
    | none => return 0
  catch _ => return 0

/-- Whether this process holds the machine-wide timing lock, or measures without it because it
gave up waiting (`withTimingLock` inside either runs its action at once). -/
initialize timingLockHeld : IO.Ref Bool ← IO.mkRef false

/-- The machine-wide timing lock's folder. -/
def timingLockDir : System.FilePath := "/tmp/ideil-timing.lock"

/-- Take the machine-wide timing lock (`/tmp/ideil-timing.lock`, its `owner` file naming `owner`),
trying every half second at most `tries` times; whether it was taken. -/
def acquireTimingLock (owner : String) (tries : Nat) : IO Bool := do
  for _ in [0:tries] do
    if ← (try IO.FS.createDir timingLockDir; pure true catch _ => pure false) then
      IO.FS.writeFile (timingLockDir / "owner") (owner ++ "\n")
      return true
    IO.sleep 500
  return false

/-- Give the machine-wide timing lock back. -/
def releaseTimingLock : IO Unit := do
  try IO.FS.removeDirAll timingLockDir catch _ => pure ()

/-- Run `act` under the machine-wide timing lock (`/tmp/ideil-timing.lock`, its `owner` file
naming `owner`), waiting for it up to 20 minutes; inside another `withTimingLock` of this process
(or while it measures without the lock, `timingLockHeld`) it runs at once. The lock is given back
when `act` ends or throws. -/
def withTimingLock {α : Type} (act : IO α) (owner : String) : IO α := do
  if ← timingLockHeld.get then return ← act
  unless ← acquireTimingLock owner 2400 do
    throw (IO.userError "timing lock: still held after 20 minutes")
  timingLockHeld.set true
  try
    act
  finally
    timingLockHeld.set false
    releaseTimingLock

end LeanTests.Support
