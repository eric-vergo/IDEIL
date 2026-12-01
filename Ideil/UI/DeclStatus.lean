/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.UI.Highlight
import Ideil.UI.EngineReport

/-!
# Declaration status and audit: the UI mirror

The status of each declaration (elaboration state, kernel verdict, axioms) and the constants of
the audit, as the UI sees them. There is no `Lean.*` here. `Ideil.UI.EngineBridge` converts the
`DeclStatuses` and `AuditDecl` of the engine into these types.

* `UIDeclStatuses` keeps the line texts for which it was calculated. `atLine` finds the
  declaration that starts on a current buffer line. It uses the same stale-line index as the
  semantic tokens (`StaleLines.index?`). A line that an insertion or deletion moved is found at its
  shifted index, and an edited line has none.
* `KernelFacts` and `kernelStateOf` are the pure merge of the verdict of the re-check
  (`EngineBridge.mergeKernel` builds the facts from the last con-leche verdict).
-/

namespace Ideil.UI

open Ideil.Core

/-- The elaboration state of a declaration, worst first (the `DeclState` of the engine). -/
inductive UIDeclState where
  /-- Not elaborated yet. -/
  | pending
  /-- An error in the declaration. -/
  | error
  /-- It uses `sorry`. -/
  | sorry
  /-- A warning in the declaration. -/
  | warning
  /-- The proof is complete (the `goalsAccomplished` message of Lean). -/
  | accomplished
  /-- Elaborated without a message. -/
  | ok
deriving Repr, BEq, Inhabited

/-- The verdict of the second checker on a declaration (`kernelStateOf`). -/
inductive UIKernelState where
  /-- No re-check ran for this version. -/
  | notRun
  /-- A re-check of this version is in progress. -/
  | pending
  /-- The verified re-check accepted the file. The declaration and all that it uses, with imported
  constants, went through a second checker. -/
  | verified
  /-- The re-check rejected the declaration (con-leche named one of its constants). -/
  | failed
  /-- The verified re-check rejected the file, and did not name a constant of this declaration.
  IDEiL does not show the declaration as proved. -/
  | fileRejected
  /-- The re-check accepted what it judged of the file, and this declaration holds an item that the
  re-check does not judge (`UIDeclStatus.unjudged`). This is not a positive state.
  `EditorDoc.declKernel` decides it, never the merge of the bridge. -/
  | notJudged
deriving Repr, BEq, Inhabited

/-- The status of one declaration of the document. -/
structure UIDeclStatus where
  /-- The name as written (`instance : C α` for anonymous instances). -/
  name : String
  /-- `theorem`, `definition`, `abbrev`, `example`, `instance`, … -/
  kind : String
  /-- The fully qualified constant names. -/
  constants : Array String := #[]
  /-- The axioms that `constants` depend on, fully qualified, sorted, with no duplicates. -/
  axioms : Array String := #[]
  /-- The start of the full declaration (with its docstring). -/
  start : Pos
  /-- The end of the full declaration. -/
  stop : Pos
  /-- The start of the selection range (the name). -/
  sel : Pos
  /-- The elaboration state. -/
  status : UIDeclState
  /-- The verdict of the kernel (`mergeKernel` fills it in). -/
  kernel : UIKernelState := .notRun
  /-- Why the re-check does not judge all of the declaration (an `unsafe` constant, a `partial`
  body, an `example`). It is empty when each constant that the declaration introduced goes into the
  export. -/
  unjudged : Array UnjudgedKind := #[]
deriving Repr, BEq, Inhabited

/-- The declaration statuses of one document version. -/
structure UIDeclStatuses where
  /-- Sorted by `start`. -/
  decls : Array UIDeclStatus := #[]
  /-- The line texts of the version for which the statuses were calculated. -/
  text : Array String := #[]
  /-- The document version described. -/
  version : Nat := 0
  /-- 0-based. Declarations that start at or after this line are `pending`. -/
  coveredThroughLine : Nat := 0
  /-- True if the full version is elaborated. -/
  complete : Bool := false
  /-- The text generation (`EditorDoc.editGen`) that the engine held when IDEiL asked for these
  statuses. The bridge sets it for an answer that it took when no operation ended or was in
  progress after the question. `none` means not known, so IDEiL draws no tick and no ring from
  these statuses. -/
  gen? : Option Nat := none
  /-- The engine run in which IDEiL asked for the statuses (`EngineUpdate.run`, as
  `DocVerdict.run`). A restart, an edit handed over, a tab switch and a replaced worker each start
  a different run. Thus the statuses of an earlier run never name the run of a later finished
  check. -/
  run? : Option Nat := none
deriving Repr, BEq, Inhabited

/-- The declaration that starts on current buffer line `line` (text `cur`, `n` lines in the
buffer). It is none when no declaration starts there, or when the line changed after the statuses
were calculated. -/
def UIDeclStatuses.atLine (d : UIDeclStatuses) (n line : Nat) (cur : String) :
    Option UIDeclStatus := do
  let j ← StaleLines.index? d.text n line cur
  -- the line of the name (`sel`), not the docstring the range starts with
  d.decls.find? (·.sel.line == j)

/-- One constant of the file for the Comparator audit (`EngineUpdate.audit`). -/
structure UIAuditDecl where
  /-- Fully qualified. -/
  name : String
  /-- The kind of command that declared it (`theorem`, `definition`, …). -/
  kind : String
  /-- The 0-based line of the declaration. -/
  line : Nat
  /-- The type, pretty-printed in the final environment (root namespace, no `open`s). -/
  typeText : String
  /-- True if the declaration depends on `sorryAx`. -/
  hasSorry : Bool
  /-- The axioms that it depends on, fully qualified, sorted, with no duplicates. -/
  axioms : Array String := #[]
deriving Repr, BEq, Inhabited

/-! ### Kernel merge (pure) -/

/-- What the re-check of the current version says. The caller leaves out runs for older versions.
-/
structure KernelFacts where
  /-- True if a re-check of this version is in progress. -/
  running : Bool := false
  /-- True if the checker accepted the full file. -/
  accepted : Bool := false
  /-- The checker rejected or declined, and named this constant (fully qualified). -/
  failing? : Option String := none
  /-- True if the checker rejected the file (for any name that it gave). -/
  rejected : Bool := false
deriving Repr, BEq, Inhabited

/-- The state of the re-check for a declaration with `constants`. It is one of these:

* `failed` when the checker named one of its constants;
* `fileRejected` when the checker rejected the file without that name;
* `verified` when the declaration has constants and the checker accepted the file;
* `pending` while a run is in progress;
* else `notRun`. -/
def kernelStateOf (f : KernelFacts) (constants : Array String) : UIKernelState := Id.run do
  let hasConsts := !constants.isEmpty
  let named := match f.failing? with
    | some n => constants.contains n
    | none => false
  if named then return .failed
  -- a rejected file proves none of its declarations: the constant it names may be one no
  -- declaration's range holds (added by a command), and others may depend on it
  if f.rejected then return .fileRejected
  if hasConsts && f.accepted then return .verified
  if f.running then return .pending
  return .notRun

/-- `kernelStateOf` applied to each declaration. -/
def UIDeclStatuses.mergeKernel (d : UIDeclStatuses) (f : KernelFacts) : UIDeclStatuses :=
  { d with decls := d.decls.map fun x =>
      { x with kernel := kernelStateOf f x.constants } }

end Ideil.UI
