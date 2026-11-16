/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.MathRendered
import LeanTests.PixelChrome

/-!
# A frame that pending work asks for is drawn

An idle window does not draw a frame whose screen is the one shown (`IdeilGui.sameShown`). A frame
that work the screen comparison cannot see asked for is drawn all the same: a formula's mask filled
by a background task is stored only by the frame that draws it, so a skipped frame left a large
formula half drawn for as long as the user did nothing (`Shell.framePending`). These checks run
the loop's steps on the stub backend as the real backend does, without asking for a frame on every
tick (`Backend.frameWanted` is `false`), with the last input long ago: the large formula's mask is
filled in the background, stored and drawn; the idle rule still leaves an unchanged background frame
undrawn.
-/

namespace PendingFrames

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- A comment with a formula whose mask is larger than a frame fills itself (`fillSyncPx`), so a
background task fills it. -/
def wideDoc : String := "-- $\\sqrt{\\rule{0pt}{20pt}\\hspace{800pt}}$ wide\ndef a := 1"

/-- Steps of the loop on `b` from `sh`, the last input `5000` ms ago and no frame drawn for long,
until `done` holds of the log of `mem put` lines or `n` steps ran (each after a short wait, so
the background task can end): the shell, the `mem put` lines and the frames ended. -/
def idleSteps (r : Stub.Rec) (b : Backend) (sh : Shell) (n : Nat) (ends : IO.Ref Nat) :
    IO (Shell × Array String) := do
  let mut sh := sh
  let mut puts : Array String := #[]
  for _ in [0:n] do
    IO.sleep 50
    let now ← IO.monoMsNow
    sh := { sh with inputAt := now - min now 5000, frameAt := 0 }
    let some sh' ← step b {} sh (pollMs := 0) | break
    sh := sh'
    puts := puts ++ (← Stub.take r).filter (·.startsWith "mem put")
    if !sh.needFrame then break
  discard <| ends.get
  return (sh, puts)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let (r, b0) ← PixelChrome.pxShell 1200 800
  let ends ← IO.mkRef 0
  let b := { b0 with endFrame := do ends.modify (· + 1); b0.endFrame, frameWanted := pure false }
  let st := MathRendered.gui wideDoc
  -- the first frame: the formula's mask is too large to fill in the frame, a task fills it
  let some sh ← step b {} { st } (pollMs := 0) | check "pending: first step" false ""; return
  let first ← Stub.take r
  let pending := sh.needFrame && sh.framePending
  check "pending: a large formula's mask is filled in the background and asks for a frame"
    pending s!"{sh.needFrame} {sh.framePending} {first.filter (·.startsWith "mem")}"
  -- no input for 5 s: the frames that the pending fill asks for are drawn until the mask is stored
  let ends0 ← ends.get
  let (sh, puts) ← idleSteps r b sh 100 ends
  let drawn := (← ends.get) - ends0
  check "pending: with no input, the background mask is stored and drawn (not skipped as idle)"
    (!puts.isEmpty && drawn ≥ 1 && !sh.framePending) s!"{puts} {drawn} frames"
  -- the idle rule holds: a background frame that changes nothing is still not drawn
  let ends1 ← ends.get
  let now ← IO.monoMsNow
  let sh := { sh with needFrame := true, inputAt := now - min now 5000, frameAt := 0 }
  discard <| step b {} sh (pollMs := 0)
  check "pending: a background frame that shows what is shown is still not drawn"
    ((← ends.get) == ends1) s!"{(← ends.get) - ends1} frames"
  -- the pure rule: a frame asked for by pending work is never the idle one
  check "pending: sameShown is false for a frame pending work asked for"
    (sameShown { needFrame := true, now := 10000, inputAt := 0, frameAt := 0 } &&
      !sameShown { needFrame := true, pending := true, now := 10000, inputAt := 0, frameAt := 0 })
    ""

end PendingFrames
