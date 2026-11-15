/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# What the engine reports about the active document

The status bar's engine, kernel and check items say in words what the engine side knows; the same
facts as data: `EngineRun` (is the document's worker checking, idle, stopped, or is there none),
`KernelRun` (who type-checks its declarations, and how a replay went) and `CheckRun` (the
verified re-check after a save). The engine bridge sends each with its label
(`EngineUpdate.engineRun`, `kernelRun`, `checkRun`), so the tabs' check state (`TabCheck`) and the
status bar's item colours read the data and never the label's text: one source for both.
-/

namespace Ideil.UI

/-- What the active document's engine is doing. -/
inductive EngineRun where
  /-- No engine checks the file (the engine is off; not a Lean file; untitled; no toolchain). -/
  | none
  /-- The folder is in restricted mode: nothing is checked until it is trusted. -/
  | restricted
  /-- The file is being elaborated (or its engine starts, or what it shows is from before a
  restart until the worker is idle again). -/
  | busy
  /-- Idle, the file elaborated. -/
  | ready
  /-- The worker stopped or failed: the file is not checked until the engine restarts. -/
  | stopped
deriving Repr, BEq, Inhabited

/-- Who type-checks the document's declarations, and how a replay went. -/
inductive KernelRun where
  /-- Not reported yet (`kernel: -`). -/
  | unknown
  /-- Lean's own kernel checks each declaration as it is elaborated (`kernel: cpp`, also the
  external engine's). -/
  | inline
  /-- The kernel check is switched off (`kernel: NONE`): declarations are elaborated only. -/
  | skipped
  /-- The lean4lean replay of the current version is running (`kernel: lean4lean ⟳`). -/
  | replayRunning
  /-- The replay accepted `checked` declarations. -/
  | replayPassed (checked : Nat)
  /-- The replay rejected `errors` declarations. -/
  | replayRejected (errors : Nat)
deriving Repr, BEq, Inhabited

/-- The verified re-check of the saved file (an exported environment checked by another
checker). -/
inductive CheckRun where
  /-- None asked for yet (`check: -`). -/
  | none
  /-- Switched off. -/
  | off
  /-- Asked for, waiting for the engine to be idle. -/
  | pending
  /-- Running. -/
  | running
  /-- The checker accepted every declaration. -/
  | accepted
  /-- The checker declined to check (`why`: a `sorry`, an unsupported axiom). -/
  | declined (why : String)
  /-- The checker rejected the file (`why`). -/
  | rejected (why : String)
  /-- The check ended without a verdict (`why`: an error, a timeout). -/
  | failed (why : String)
  /-- No checker for this engine or toolchain (`why`). -/
  | unavailable (why : String)
deriving Repr, BEq, Inhabited

namespace KernelRun

/-- Whether the kernel's verdict on the current version is still to come. -/
def isPending : KernelRun → Bool
  | .replayRunning => true
  | _ => false

/-- Whether the kernel rejected something of the current version. -/
def isRejected : KernelRun → Bool
  | .replayRejected _ => true
  | _ => false

end KernelRun

namespace CheckRun

/-- Whether the re-check's verdict is still to come. -/
def isPending : CheckRun → Bool
  | .pending | .running => true
  | _ => false

/-- The reason the re-check qualifies a clean file (declined, failed), if it does. -/
def qualifier? : CheckRun → Option String
  | .declined why => some s!"the verified re-check declined: {why}"
  | .failed why => some s!"the verified re-check ended without a verdict: {why}"
  | _ => Option.none

end CheckRun

end Ideil.UI
