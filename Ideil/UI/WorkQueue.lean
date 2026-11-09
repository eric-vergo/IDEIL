import Ideil.UI.Diff

/-!
# Blueprint work queue: the pure side (round 4 B5)

What is left to do in the Verso blueprint, from the site the reader read (`UIBlueprintSite`,
B2; the manifest's graph statuses): a node whose statement is `ready` to formalize (its
dependencies are formalized), or whose proof is `ready` (statement formalized, dependencies
proved) or `incomplete` (has a `sorry`). The rows are the panel's `AuditRow`s (Work Queue tab,
`Ideil/UI/RunSorries.lean` shows them):

```
○ statement lemma lem_c — Lemma 2.3  needs: thm_a, lem_b
? proof lemma lem_b — Lemma 1.2
```

Statements come first (`ready` first), then proofs ready to start, then the incomplete ones.
The jump of a row is the node's first located Lean declaration (`AuditRow.path/pos`, through
`bpAbs` when the manifest wrote a relative path), else the node's card in the reader
(`WorkQueue.labels`, `State.bpGotoLabel`).
-/

namespace Ideil.UI

open Ideil.Core

namespace WorkQueue

/-- What a queue item asks for. -/
inductive Step | statement | proofReady | proofIncomplete
deriving Repr, BEq, Inhabited

/-- The items of `site`, in queue order: `(node, step)`. -/
def items (site : UIBlueprintSite) : Array (BpNode × Step) :=
  let stmts := site.nodes.filterMap fun n => if n.statementStatus == "ready" then some (n, Step.statement) else none
  let proofsReady := site.nodes.filterMap fun n =>
    if n.statementStatus != "ready" && n.proofStatus == "ready" then some (n, Step.proofReady) else none
  let proofsInc := site.nodes.filterMap fun n =>
    if n.statementStatus != "ready" && n.proofStatus == "incomplete" then some (n, Step.proofIncomplete) else none
  stmts ++ proofsReady ++ proofsInc

/-- The first Lean declaration of `n` with a known location. -/
def locatedDecl? (n : BpNode) : Option BpDecl := n.decls.find? fun d => d.path?.isSome && d.line?.isSome

/-- The row text of an item. -/
def rowText (n : BpNode) (step : Step) : String :=
  let title := if n.title.isEmpty then n.label else n.title
  let kind := if n.kind.isEmpty then "theorem" else n.kind
  match step with
  | .statement =>
    let needs := if n.uses.isEmpty then "" else s!"  needs: {", ".intercalate (n.uses.map (·.1)).toList}"
    s!"○ statement {kind} {n.label} — {title}{needs}"
  | .proofReady => s!"○ proof {kind} {n.label} — {title}"
  | .proofIncomplete => s!"? proof {kind} {n.label} — {title}"

/-- `p` made absolute against `root` (the manifest may write relative paths; `root` empty: as is). -/
def absPath (root : System.FilePath) (p : String) : System.FilePath :=
  let fp : System.FilePath := p
  if fp.isAbsolute || root.toString.isEmpty then fp else root / fp

/-- The panel rows: text, and the first located declaration as the jump (`pos` none: the row
opens the node's card instead). `ok` marks the rows that only wait for a proof to start. -/
def rows (site : UIBlueprintSite) (root : System.FilePath := "") : Array AuditRow :=
  (items site).map fun (n, step) =>
    match locatedDecl? n with
    | some d => { text := rowText n step, ok := step == .proofReady, path := absPath root (d.path?.getD ""),
                  pos := some ⟨d.line?.getD 0, 0⟩ }
    | none => { text := rowText n step, ok := step == .proofReady, path := "", pos := none }

/-- The node labels of the rows, in row order. -/
def labels (site : UIBlueprintSite) : Array String := (items site).map (·.1.label)

/-- `Blueprint.workQueueRows site`: the rows (the name the plan pins). -/
abbrev _root_.Ideil.UI.Blueprint.workQueueRows (site : UIBlueprintSite) (root : System.FilePath := "") : Array AuditRow :=
  rows site root

end WorkQueue

end Ideil.UI
