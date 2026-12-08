/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Script
import IdeilGui.Stub
import IdeilGui.Probe
import LeanTests.PixelChrome
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# What the parity runner needs from scripted runs

Run from `LeanTests/Gui.lean`'s `main`; `scripts/parity.sh` drives hidden instances through these.

**The `idle` step.** While steps remain, a scripted run asks the loop for a
frame on every tick (`Backend.frameWanted`), so the loop draws at the display's rate even while a
`wait` runs; idle CPU measured then is the cost of those frames, not of an idle editor. The
`idle <ms>` step waits as `wait` does and asks for no frame meanwhile (`IdeilGui.Script.wrap`), so
the parity runner (`scripts/parity.sh`, the idle CPU metric) measures idle CPU inside it. Checked
with a fake clock on the stub backend: the step parses, no frame is wanted while it runs, frames
are wanted again once it ends and the next step runs in that same tick.

**The `progress` probe.** File open and elaboration times (the open-and-elaborate metric) end
when the engine has no progress line left for the file: the probe says `line <n>` while it
elaborates and `idle` otherwise.
-/

namespace ParityHarness

open Ideil.Term IdeilGui
open LeanTests.Support (Check)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  check "script idle: idle <ms> parses; without a number it is an error"
    ((Script.parseLine "idle 1500") matches .ok (some (.idle 1500)) &&
      (Script.parseLine "idle") matches .error _ && (Script.parseLine "idle x") matches .error _)
    ""
  let r ← Stub.new 80 24
  -- the loop's own wish is "no frame", as the native backend's when nothing changed
  let inner := { Stub.backend r with frameWanted := pure false }
  let clk ← IO.mkRef 0
  let steps := #[Script.Step.wait 100, .idle 1000, .input #[.key (.char 'x') {}], .wait 50,
    .input #[.key (.char 'y') {}]]
  let b ← Script.wrap inner steps { now := clk.get }
  let e0 ← b.pollInput
  let w0 ← b.frameWanted
  check "script idle: a frame is wanted while a plain wait runs" (e0.isEmpty && w0) ""
  clk.set 100
  let e1 ← b.pollInput
  let w1 ← b.frameWanted
  clk.set 600
  let e2 ← b.pollInput
  let w2 ← b.frameWanted
  check "script idle: no frame is wanted while an idle step runs"
    (e1.isEmpty && e2.isEmpty && !w1 && !w2) s!"{w1} {w2}"
  clk.set 1100
  let e3 ← b.pollInput
  let w3 ← b.frameWanted
  check "script idle: when it ends the next step runs in that tick and frames are wanted again"
    (e3 == #[.key (.char 'x') {}] && w3) s!"{repr e3} {w3}"
  clk.set 1150
  let e4 ← b.pollInput
  check "script idle: the script then goes on as before" (e4 == #[.key (.char 'y') {}]) ""
  -- a script that ends in `idle`: nothing is wanted from then on
  let b2 ← Script.wrap inner #[.input #[.key (.char 'z') {}], .idle 5000] { now := clk.get }
  clk.set 0
  let _ ← b2.pollInput
  check "script idle: a script that ends with an idle step asks for no more frames"
    (!(← b2.frameWanted)) ""
  -- the progress probe on a recorded state
  let st := { (PixelChrome.guiDocs 1440 900 #["/w/a.lean"]) with pxGeom := none }
  let ask : Nat → String → String → IO Unit := fun _ _ _ => pure ()
  let some sh ← IdeilGui.step (Stub.backend r) {} { st }
    | check "parity probe shell" false ""
  let st := sh.st
  Probe.record (st.modifyDoc fun d => { d with progressLine := some 41 }) (Screen.blank 1 1)
  let busy ← Probe.probe ask "progress"
  Probe.record (st.modifyDoc fun d => { d with progressLine := none }) (Screen.blank 1 1)
  let idle ← Probe.probe ask "progress"
  check "parity probe: progress is line <n> (1-based) while elaborating, idle after"
    (busy == "line 42" && idle == "idle") s!"{busy} {idle}"

end ParityHarness
