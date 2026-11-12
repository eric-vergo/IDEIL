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

end LeanTests.Support
