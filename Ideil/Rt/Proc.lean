/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO

/-!
# Process sampling

The resident memory and CPU time of a process, from one `ps -o rss=,time=` run: the supervised
engine's watchdog samples its worker with it, and the `ideil-engine` test tool reads the same
numbers for its memory and watchdog checks.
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
    { cmd := "ps", args := #["-o", "rss=,time=", "-p", toString pid] }
  let o? ← try Ideil.Rt.IO.run ps (timeoutMs? := some timeoutMs) catch _ => pure none
  let some o := o? | return none
  let ws := (o.stdout.trimAscii.toString.splitOn " ").filter (!·.isEmpty)
  let some kb := ws[0]?.bind (·.toNat?) | return none
  return some (kb, ws[1]?.bind parseCpuTime)

end Ideil.Rt.Proc
