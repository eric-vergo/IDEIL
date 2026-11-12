/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.UI.Highlight

/-!
# Declaration status and audit: the UI mirror (E1b)

`docs/plan3/engine.md` §2.2 and §8. No `Lean.*`: `Ideil.UI.EngineBridge` converts the engine's
`DeclStatuses` / `AuditDecl` into these types.

* `UIDeclStatuses` keeps the line texts it was computed for; `atLine` finds the declaration
  that starts on a current buffer line, through the same stale-line index as the semantic
  tokens (`StaleLines.index?`, a line moved by an insertion/deletion is found at its shifted
  index, an edited line has none).
* `KernelFacts` + `kernelStateOf` are the pure kernel merge (`EngineBridge.mergeKernel` builds
  the facts from the last lean4lean route outcome and the last checker verdict).
-/

namespace Ideil.UI

open Ideil.Core

inductive UIDeclState where
  | pending | error | sorry | warning | accomplished | ok
deriving Repr, BEq, Inhabited

inductive UIKernelState where
  | notRun | pending | verified | failed
deriving Repr, BEq, Inhabited

structure UIDeclStatus where
  /-- As written (`instance : C α` for anonymous instances). -/
  name : String
  /-- `theorem`, `definition`, `abbrev`, `example`, `instance`, … -/
  kind : String
  /-- Fully qualified constant names. -/
  constants : Array String := #[]
  axioms : Array String := #[]
  start : Pos
  stop : Pos
  /-- Start of the selection range (the name). -/
  sel : Pos
  status : UIDeclState
  kernel : UIKernelState := .notRun
deriving Repr, BEq, Inhabited

structure UIDeclStatuses where
  /-- Sorted by `start`. -/
  decls : Array UIDeclStatus := #[]
  /-- Line texts of the version the statuses were computed for. -/
  text : Array String := #[]
  version : Nat := 0
  /-- 0-based; declarations starting at/after this line are `pending`. -/
  coveredThroughLine : Nat := 0
  complete : Bool := false
deriving Repr, BEq, Inhabited

/-- The declaration starting on current buffer line `line` (text `cur`, `n` lines in the
buffer), or none: no declaration starts there, or the line changed since the statuses were
computed. -/
def UIDeclStatuses.atLine (d : UIDeclStatuses) (n line : Nat) (cur : String) : Option UIDeclStatus := do
  let j ← StaleLines.index? d.text n line cur
  -- F-2 (QA6-211): the keyword line (`sel`), not the docstring the range starts with
  d.decls.find? (·.sel.line == j)

/-- One constant of the file for the Comparator audit (`EngineUpdate.audit`). -/
structure UIAuditDecl where
  /-- Fully qualified. -/
  name : String
  kind : String
  /-- 0-based line of the declaration. -/
  line : Nat
  typeText : String
  hasSorry : Bool
  axioms : Array String := #[]
deriving Repr, BEq, Inhabited

/-! ## Kernel merge (pure) -/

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
deriving Repr, BEq, Inhabited

/-- Kernel state of a declaration spanning lines `[startLine, stopLine]` with `constants`:
`failed` when a route error line falls in the range, the route rejected the command it belongs
to, or the checker named one of its constants; `verified` when it has constants and its
command replayed (the command is the last recorded one starting at or before `startLine`, so
`mutual` members count) or the checker accepted the file; `pending` while a run is in flight;
else `notRun`. -/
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
  if hasConsts && (cmd?.any (f.okLines.contains ·) || f.accepted) then return .verified
  if f.running then return .pending
  return .notRun

/-- `kernelStateOf` applied to every declaration. -/
def UIDeclStatuses.mergeKernel (d : UIDeclStatuses) (f : KernelFacts) : UIDeclStatuses :=
  { d with decls := d.decls.map fun x =>
      { x with kernel := kernelStateOf f x.start.line x.stop.line x.constants } }

end Ideil.UI
