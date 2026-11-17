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
  /-- The engine that runs stated that it finished checking the text version the report names
  (`EngineUpdate.gen`), against build products it confirmed are the ones on disk (or does not
  track: the external engine). Never inferred from an engine that is merely not busy. -/
  | ready
  /-- The worker stopped or failed: the file is not checked until the engine restarts. -/
  | stopped
  /-- The last check is no longer confirmed (`why`: a build product it imported changed, its
  worker does not answer, no engine is kept for it while its tab is hidden): the file is checked
  again when its tab is shown. -/
  | unconfirmed (why : String)
  /-- The engine finished the text version the report names, but Lake gave no answer for the file
  (`why`: its lookup took too long, was stopped, failed, or reported imports that are not built),
  so the file was elaborated without the options the project sets for it, and possibly against
  other build products than Lake would name. What the engine found is shown, and none of it is
  the project's verdict: never a positive state. -/
  | noProject (why : String)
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

/-- Whether it is a replay's verdict, which describes one version of the text (a mode such as
`inline` or `skipped` holds for every version). -/
def isVerdict : KernelRun → Bool
  | .replayPassed _ | .replayRejected _ => true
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

/-- Whether it is the re-check's verdict on one version of the text (accepted, declined, rejected,
failed), as against a state of the item (none asked for, switched off, waiting, running, no
checker). -/
def isVerdict : CheckRun → Bool
  | .accepted | .declined _ | .rejected _ | .failed _ => true
  | _ => false

/-- Why the re-check gave no acceptance although nothing went wrong (none asked for yet, switched
off, no checker on this route), if so: the file is then elaborated but not re-checked. -/
def notRun? : CheckRun → Option String
  | .none => some "not re-checked yet (the re-check runs on save)"
  | .off => some "the re-check is switched off"
  | .unavailable why => some s!"no second checker on this route ({why})"
  | _ => Option.none

/-- The reason the re-check qualifies a clean file (declined, failed), if it does. -/
def qualifier? : CheckRun → Option String
  | .declined why => some s!"the verified re-check declined: {why}"
  | .failed why => some s!"the verified re-check ended without a verdict: {why}"
  | _ => Option.none

end CheckRun

/-- What the engine last reported of one document's check, kept with the document
(`EditorDoc.verdict`) as its diagnostics are, so that a tab that is not shown says exactly its own
last verdict. Each item carries the `EditorDoc.editGen` of the text it was reported for: an item
whose generation is not the document's current one describes an older version of its text. -/
structure DocVerdict where
  /-- The engine item (`EngineRun`) and the text generation it was reported at. -/
  engine : Option (EngineRun × Nat) := none
  /-- The kernel item (`KernelRun`) and the text generation it was reported at. -/
  kernel : Option (KernelRun × Nat) := none
  /-- The re-check item (`CheckRun`) and the text generation it was reported at. -/
  check : Option (CheckRun × Nat) := none
  /-- The engine run the engine item was reported in (`EngineUpdate.run`: a number the bridge
  moves with every operation on the document's engine and every replaced worker). Declaration
  statuses count as current only when they name this same run (`UIDeclStatuses.run?`). -/
  run : Option Nat := none
deriving Repr, BEq, Inhabited

namespace DocVerdict

/-- `v` with the items of an engine report recorded: each item the report carries replaces the
one kept, at the text generation the report names (`gen?`, the generation of the text the engine
holds). An item that asserts something of one version of the text (`EngineRun.ready`, a replay's
or re-check's verdict) is recorded only with the generation the report names: without one it is
dropped, never stamped with whatever the document's text is by now (`fallback`, used for the
items that assert nothing of a version: busy, stopped, pending, switched off). With an engine item
the run it was reported in is recorded too (`run?`). -/
def record (v : DocVerdict) (gen? : Option Nat) (fallback : Nat) (e? : Option EngineRun)
    (k? : Option KernelRun) (c? : Option CheckRun) (run? : Option Nat := none) : DocVerdict :=
  let at_ {α : Type} (versioned : α → Bool) (x? : Option α) (old : Option (α × Nat)) :
      Option (α × Nat) :=
    match x?, gen? with
    | some x, some g => some (x, g)
    | some x, none => if versioned x then old else some (x, fallback)
    | none, _ => old
  { engine := at_ (· == .ready) e? v.engine
    kernel := at_ KernelRun.isVerdict k? v.kernel
    check := at_ CheckRun.isVerdict c? v.check
    -- the run of the engine item: an item reported without one is of no known run
    run := if e?.isSome then run? else v.run }

/-- Whether the engine item says that a running engine finished the text at generation `gen`,
against inputs it confirmed and with its project's settings (`EngineRun.ready`, reported for that
generation). Every positive statement about a document starts from this. -/
def finishedAt (v : DocVerdict) (gen : Nat) : Bool := v.engine == some (.ready, gen)

/-- Whether the re-check item `c?` is an acceptance of the text at generation `gen`, of a saved
buffer (`dirty`: it has unsaved changes). The item is one value: while a re-check is asked for or
runs it reads `pending` or `running`, so an acceptance here is one that no re-check of this text
is pending or in flight behind. -/
def checkAccepts (c? : Option (CheckRun × Nat)) (gen : Nat) (dirty : Bool) : Bool :=
  !dirty && c? == some (.accepted, gen)

/-- **The rule of the tick.** A second checker's acceptance may be shown for a document whose
text is at generation `gen` (`dirty`: it has unsaved changes) exactly when the engine item says a
running engine finished that generation against confirmed inputs and with the project's settings
(`finishedAt`), the buffer is saved, and the re-check item is `accepted` for that same generation
(`checkAccepts`). The tab's double tick, the tick beside a declaration, the status bar's check
item and the words of the hovers and presses all read this one function. -/
def recheckAccepted (v : DocVerdict) (gen : Nat) (dirty : Bool) : Bool :=
  v.finishedAt gen && checkAccepts v.check gen dirty

/-- How many of the file's own declarations lean4lean's replay accepted, when the replay's
verdict is of the text at generation `gen` and the engine finished that generation (`finishedAt`):
the rule of the ring, read by the tab's `K+` and the ring beside a declaration. -/
def replayPassedAt? (v : DocVerdict) (gen : Nat) : Option Nat :=
  if !v.finishedAt gen then none else
  match v.kernel with
  | some (.replayPassed n, g) => if g == gen then some n else none
  | _ => none

end DocVerdict

end Ideil.UI
