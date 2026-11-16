/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Script
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.PixelChromeBase

/-!
# The named-targets file is a scripted run's only

The GUI loop hands the hit map's named targets to `Backend.setTargets` (the file
`scripts/mac-drive.sh target` reads) only while `Backend.wantsTargets` says a driver reads them:
a scripted run (`IdeilGui.Script.wrap` with steps). Without one, as in the product, which honours
no script, a frame neither forces the targets' lines nor writes them.
-/

namespace TargetsFile

open Ideil.Core Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- `k` loop steps of `b` on a GUI state with the chrome on, after a key each; the number of
`setTargets` calls they made. -/
def callsOver (b : Backend) (st : State) (k : Nat) : IO Nat := do
  let calls ← IO.mkRef 0
  let b := { b with setTargets := fun _ => calls.modify (· + 1) }
  let mut sh : Shell := { st }
  for _ in [0:k] do
    let some sh' ← step b {} sh | break
    sh := { sh' with st := (update sh'.st (.key (.char 'x') {})).1 }
  calls.get

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let st := (PixelChromeBase.guiPx 1500 900).withChrome (some "on")
  check "targets: the frames have pixel chrome (the targets' call site is reached)"
    st.pxGeom.isSome ""
  let r ← Stub.new 140 40
  let plain ← callsOver (Stub.backend r) st 5
  check "targets: without a script (the product) five frames write no targets file"
    (plain == 0) s!"{plain} calls"
  let steps := (Script.parse "wait 100000\nquit\n").toOption.getD #[]
  let r ← Stub.new 140 40
  let scripted ← callsOver (← Script.wrap (Stub.backend r) steps) st 5
  check "targets: a scripted run hands its driver the targets" (scripted > 0) s!"{scripted} calls"

end TargetsFile
