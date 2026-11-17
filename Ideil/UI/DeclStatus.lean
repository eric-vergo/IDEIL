/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.UI.Highlight

/-!
# Declaration status and audit: the UI mirror

The per-declaration status (elaboration state, kernel verdict, axioms) and the audit's constants
as the UI sees them. No `Lean.*`: `Ideil.UI.EngineBridge` converts the engine's `DeclStatuses` /
`AuditDecl` into these types.

* `UIDeclStatuses` keeps the line texts it was computed for; `atLine` finds the declaration
  that starts on a current buffer line, through the same stale-line index as the semantic
  tokens (`StaleLines.index?`, a line moved by an insertion/deletion is found at its shifted
  index, an edited line has none).
* `KernelFacts` + `kernelStateOf` are the pure kernel merge (`EngineBridge.mergeKernel` builds
  the facts from the last lean4lean route outcome and the last checker verdict).
-/

namespace Ideil.UI

open Ideil.Core

/-- A declaration's elaboration state, worst first (the engine's `DeclState`). -/
inductive UIDeclState where
  /-- Not elaborated yet. -/
  | pending
  /-- An error inside the declaration. -/
  | error
  /-- It uses `sorry`. -/
  | sorry
  /-- A warning inside the declaration. -/
  | warning
  /-- The proof is complete (Lean's `goalsAccomplished` message). -/
  | accomplished
  /-- Elaborated without a message. -/
  | ok
deriving Repr, BEq, Inhabited

/-- The kernel's verdict on a declaration (`kernelStateOf`). -/
inductive UIKernelState where
  /-- No kernel check ran for this version. -/
  | notRun
  /-- A lean4lean route or a checker run is in flight. -/
  | pending
  /-- The verified re-check accepted the file: the declaration and everything it uses, imported
  constants included, went through a second checker. -/
  | verified
  /-- lean4lean replayed the command that declared it and accepted it. Only the file's own
  declarations are replayed: a constant taken from an imported module is taken as given. Not
  the acceptance `verified` is. -/
  | replayed
  /-- The kernel rejected it. -/
  | failed
  /-- The verified re-check rejected the file without naming a constant of this declaration: it
  is not shown as proved. -/
  | fileRejected
deriving Repr, BEq, Inhabited

/-- The status of one declaration of the document. -/
structure UIDeclStatus where
  /-- As written (`instance : C α` for anonymous instances). -/
  name : String
  /-- `theorem`, `definition`, `abbrev`, `example`, `instance`, … -/
  kind : String
  /-- Fully qualified constant names. -/
  constants : Array String := #[]
  /-- The axioms `constants` depend on, fully qualified, sorted, deduplicated. -/
  axioms : Array String := #[]
  /-- Start of the whole declaration (its docstring included). -/
  start : Pos
  /-- End of the whole declaration. -/
  stop : Pos
  /-- Start of the selection range (the name). -/
  sel : Pos
  /-- The elaboration state. -/
  status : UIDeclState
  /-- The kernel's verdict (`mergeKernel` fills it in). -/
  kernel : UIKernelState := .notRun
deriving Repr, BEq, Inhabited

/-- The declaration statuses of one document version. -/
structure UIDeclStatuses where
  /-- Sorted by `start`. -/
  decls : Array UIDeclStatus := #[]
  /-- Line texts of the version the statuses were computed for. -/
  text : Array String := #[]
  /-- The document version described. -/
  version : Nat := 0
  /-- 0-based; declarations starting at/after this line are `pending`. -/
  coveredThroughLine : Nat := 0
  /-- The whole version is elaborated. -/
  complete : Bool := false
  /-- The text generation (`EditorDoc.editGen`) the engine held when it was asked for these
  statuses: set by the bridge for an answer it took with no operation ended or in flight since
  the question. `none`: not known, so no tick and no ring is drawn from them. -/
  gen? : Option Nat := none
  /-- The engine run the statuses were asked in (`EngineUpdate.run`, as `DocVerdict.run`): a
  restart, an edit handed over, a tab switch and a replaced worker each begin another run, so
  statuses of a run before never name the run of a later finished check. -/
  run? : Option Nat := none
deriving Repr, BEq, Inhabited

/-- The declaration starting on current buffer line `line` (text `cur`, `n` lines in the
buffer), or none: no declaration starts there, or the line changed since the statuses were
computed. -/
def UIDeclStatuses.atLine (d : UIDeclStatuses) (n line : Nat) (cur : String) :
    Option UIDeclStatus := do
  let j ← StaleLines.index? d.text n line cur
  -- the line of the name (`sel`), not the docstring the range starts with
  d.decls.find? (·.sel.line == j)

/-- One constant of the file for the Comparator audit (`EngineUpdate.audit`). -/
structure UIAuditDecl where
  /-- Fully qualified. -/
  name : String
  /-- What kind of command declared it (`theorem`, `definition`, …). -/
  kind : String
  /-- 0-based line of the declaration. -/
  line : Nat
  /-- The type, pretty-printed in the final environment (root namespace, no `open`s). -/
  typeText : String
  /-- Whether it depends on `sorryAx`. -/
  hasSorry : Bool
  /-- The axioms it depends on, fully qualified, sorted, deduplicated. -/
  axioms : Array String := #[]
deriving Repr, BEq, Inhabited

/-! ### Kernel merge (pure) -/

/-- What the kernel runs of the current version say (runs for older versions are left out by
the caller). -/
structure KernelFacts where
  /-- A lean4lean route or a checker run for this version is in flight. -/
  running : Bool := false
  /-- lean4lean: start lines of the commands whose constants replayed. -/
  okLines : Array Nat := #[]
  /-- lean4lean: start lines of the commands it rejected. -/
  errorLines : Array Nat := #[]
  /-- The checker accepted the whole file. -/
  accepted : Bool := false
  /-- The checker rejected/declined, naming this constant (fully qualified). -/
  failing? : Option String := none
  /-- The checker rejected the file (whatever it named). -/
  rejected : Bool := false
deriving Repr, BEq, Inhabited

/-- Kernel state of a declaration spanning lines `[startLine, stopLine]` with `constants`:
`failed` when a route error line falls in the range, the route rejected the command it belongs
to, or the checker named one of its constants; `fileRejected` when the checker rejected the file
without naming it; `verified` when it has constants and the checker accepted the file;
`replayed` when it has constants and its command replayed (the command is the last recorded one
starting at or before `startLine`, so `mutual` members count); `pending` while a run is in
flight; else `notRun`. -/
def kernelStateOf (f : KernelFacts) (startLine stopLine : Nat) (constants : Array String) :
    UIKernelState := Id.run do
  let hasConsts := !constants.isEmpty
  let cmd? := (f.okLines ++ f.errorLines).foldl (init := none) fun acc l =>
    if l ≤ startLine then some (max l (acc.getD 0)) else acc
  let inRange := f.errorLines.any fun l => startLine ≤ l && l ≤ stopLine
  let cmdFailed := hasConsts && cmd?.any (f.errorLines.contains ·)
  let named := match f.failing? with
    | some n => constants.contains n
    | none => false
  if inRange || cmdFailed || named then return .failed
  -- a rejected file proves none of its declarations: the constant it names may be one no
  -- declaration's range holds (added by a command), and others may depend on it
  if f.rejected then return .fileRejected
  if hasConsts && f.accepted then return .verified
  if hasConsts && cmd?.any (f.okLines.contains ·) then return .replayed
  if f.running then return .pending
  return .notRun

/-- `kernelStateOf` applied to every declaration. -/
def UIDeclStatuses.mergeKernel (d : UIDeclStatuses) (f : KernelFacts) : UIDeclStatuses :=
  { d with decls := d.decls.map fun x =>
      { x with kernel := kernelStateOf f x.start.line x.stop.line x.constants } }

end Ideil.UI
