/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.PixelChromeBase

/-!
# An idle window draws nothing that is already shown

A frame that background work alone asked for (an engine update while the user does nothing) and
whose screen is the one already shown is not drawn: no swap, no frame trace line
(`IdeilGui.sameShown`, `IdeilGui.sameScreen`). A frame with recent input, or one whose screen
changed, is drawn.
-/

namespace IdleFrames

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The number of `endFrame` calls of two loop steps of `b` on `st`: the first draws the window,
the second is asked for by background work (`needFrame`), `change` applied to the state between
them, the last input `inputAgo` ms before the second. -/
def framesOf (b : Backend) (st : State) (change : State → State) (inputAgo : Nat) : IO Nat := do
  let ends ← IO.mkRef 0
  let b := { b with endFrame := do ends.modify (· + 1); b.endFrame, frameWanted := pure false }
  let some sh ← step b {} { st } | return 0
  let now ← IO.monoMsNow
  let sh := { sh with st := change sh.st, needFrame := true, frameAt := 0,
                      inputAt := now - min now inputAgo }
  discard <| step b {} sh
  ends.get

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let st := (PixelChromeBase.guiPx 1500 900).withChrome (some "on")
  let r ← Stub.new 140 40
  let same ← framesOf (Stub.backend r) st id 5000
  check "idle: a background frame that shows what is shown is not drawn" (same == 1)
    s!"{same} frames"
  let r ← Stub.new 140 40
  let typed ← framesOf (Stub.backend r) st id 0
  check "idle: a frame right after input is drawn" (typed == 2) s!"{typed} frames"
  let r ← Stub.new 140 40
  let msg ← framesOf (Stub.backend r) st (·.withMessage "a background job's answer") 5000
  check "idle: a background frame that changes the screen is drawn" (msg == 2) s!"{msg} frames"
  let scr := Screen.blank 10 2
  check "idle: sameScreen tells a changed cell" (sameScreen scr scr &&
    !sameScreen scr (scr.set 0 0 { ch := 'x' })) ""

end IdleFrames
