/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import Lean.Server.FileWorker.RequestHandling
import Ideil.Engine.Embedded.Requests
import Ideil.Engine.Embedded.Spans

/-!
# Embedded engine: structured goals

`goalToPlain` is a copy of `Lean.Widget.goalToInteractive` with two differences:

* It prints with `Meta.ppExpr` + `Format.pretty` for the `width` of the pane, not as tagged code at
  120 columns. Each part is at that width less the lead of its row (`hypWidth`, `targetWidth`).
* It marks hypotheses and goals that are new in the tactic (`isInserted`) or gone after it
  (`isRemoved`), as `Lean.Widget.diffInteractiveGoals` does.

`goalsStructuredAt` uses the same lookup as `goalsAt` (`findGoalsAt?`, then the term goal).

## References

* `docs/design/lean-features.md`: how goal changes are marked.
-/

namespace Ideil.Engine.Embedded

open Lean Lean.Meta Lean.Server

/-- The width at which a hypothesis type (and its `let` value) is printed when the pane is `width`
columns. The infoview draws it after `     <names> : ` (`Infoview.goalLines`). The value is at
least 20. -/
def hypWidth (width namesLen : Nat) : Nat := max 20 (width - min width (namesLen + 8))

/-- The width the target is printed at in a pane of `width` columns (after `     ⊢ `). -/
def targetWidth (width : Nat) : Nat := max 20 (width - min width 7)

/-- `e` printed at `width`, with its spans when `spans` (otherwise `#[]`). -/
def ppAt (width : Nat) (spans : Bool) (e : Expr) : MetaM (String × Array (Array Span)) := do
  if spans then ppExprSpans e width else return ((← ppExpr e).pretty width, #[])

/-- The value of a `let` hypothesis, or `⋯` when the pp options hide it. -/
def ppLetValue (width : Nat) (tactic : Bool) (val : Expr) (spans := false) :
    MetaM (String × Array (Array Span)) := do
  if ← ppGoal.shouldShowLetValue tactic val then
    ppAt width spans val
  else
    return ("⋯", if spans then #[#[]] else #[])

/-- Prints goal `mvarId` at `width`. `ctx₀?` is the local context (with sanitized names) of the
matching goal on the other side of the tactic. If it is `none` (no counterpart, or a term goal), no
hypothesis is marked.

* With `useAfter`, a bundle is `isInserted` when one of its fvars is not in `ctx₀`. That fvar must
  also have no user name in common with a hypothesis there. (The same name means a mutation, for
  example `rw at`, which is not marked.)
* Without `useAfter`, such a bundle is `isRemoved`.

This is the same as `Lean.Widget.diffHypothesesBundle`. With `spans`, the strings come from
`ppExprSpans` (the same text), and `typeSpans` and `valueSpans` are filled. -/
def goalToPlain (width : Nat) (ctx₀? : Option LocalContext) (useAfter : Bool)
    (mvarId : MVarId) (spans : Bool := false) : MetaM Goal := do
  let ppAuxDecls := pp.auxDecls.get (← getOptions)
  let ppImplDetailHyps := pp.implementationDetailHyps.get (← getOptions)
  Widget.withGoalCtx mvarId fun lctx mvarDecl => do
    let tactic := mvarDecl.kind.isSyntheticOpaque
    let mkHyp (ids : Array (String × FVarId)) (type : Expr) (value? : Option Expr) :
        MetaM Hyp := do
      let changed := match ctx₀? with
        | none => false
        | some ctx₀ => ids.any fun (n, fv) =>
          !ctx₀.contains fv && (ctx₀.findFromUserName? (.mkSimple n)).isNone
      -- the pane's width less the row's lead, so the infoview never wraps a printed line again
      let w := hypWidth width (" ".intercalate (ids.map Prod.fst).toList).length
      let (typeStr, typeSpans) ← ppAt w spans type
      let v? ← value?.mapM (ppLetValue w tactic (spans := spans))
      return {
        names := ids.map Prod.fst
        type := typeStr
        value? := v?.map (·.1)
        typeSpans
        valueSpans := (v?.map (·.2)).getD #[]
        isInstance := (← isClass? type).isSome
        isInserted := useAfter && changed
        isRemoved := !useAfter && changed }
    let pushPending (ids : Array (String × FVarId)) (type? : Option Expr) (hyps : Array Hyp) :
        MetaM (Array Hyp) :=
      if ids.isEmpty then pure hyps else
      match type? with
      | none => pure hyps
      | some type => return hyps.push (← mkHyp ids type none)
    let mut varNames : Array (String × FVarId) := #[]
    let mut prevType? : Option Expr := none
    let mut hyps : Array Hyp := #[]
    for localDecl in lctx do
      if !ppAuxDecls && localDecl.isAuxDecl ||
          !ppImplDetailHyps && localDecl.isImplementationDetail then
        continue
      else
        match localDecl with
        | LocalDecl.cdecl _index fvarId varName type ..
        | LocalDecl.ldecl _index fvarId varName type (nondep := true) .. =>
          let varName := toString varName
          let type ← instantiateMVars type
          if prevType? == none || prevType? == some type then
            varNames := varNames.push (varName, fvarId)
          else
            hyps ← pushPending varNames prevType? hyps
            varNames := #[(varName, fvarId)]
          prevType? := some type
        | LocalDecl.ldecl _index fvarId varName type val (nondep := false) .. => do
          let varName := toString varName
          hyps ← pushPending varNames prevType? hyps
          let type ← instantiateMVars type
          let val ← instantiateMVars val
          hyps := hyps.push (← mkHyp #[(varName, fvarId)] type (some val))
          varNames := #[]
          prevType? := none
    hyps ← pushPending varNames prevType? hyps
    let goalTp ← instantiateMVars mvarDecl.type
    let userName? := match mvarDecl.userName with
      | Name.anonymous => none
      | name => some <| toString name.eraseMacroScopes
    let (type, typeSpans) ← ppAt (targetWidth width) spans goalTp
    return {
      userName?
      hyps
      type
      typeSpans
      goalPrefix := getGoalPrefix mvarDecl }

/-- Tactic goals at `hoverPos`: outer `none` = timeout, inner `none` = no tactic there. -/
def tacticGoalsStructured (d : DocState) (hoverPos : String.Pos.Raw) (width timeoutMs : Nat)
    (spans : Bool := false) :
    IO (Option (Option StructuredGoals)) := do
  let doc ← toEditableDocument d
  let some rs? ← waitTimeout (FileWorker.findGoalsAt? doc hoverPos).task timeoutMs
    | return none
  let some rs := rs? | return some none
  let mut out := #[]
  for { ctxInfo := ci, tacticInfo := ti, useAfter, .. } in rs do
    -- parent links: the mvars each goal before was assigned to, read in the
    -- context after the tactic (Lean reads them in the displayed context,
    -- which for `useAfter = false` never links; see the decision file)
    let parents : Array (MVarId × Array MVarId) ← ({ ci with mctx := ti.mctxAfter }).runMetaM {} do
      ti.goalsBefore.toArray.mapM fun g => return (g, ← Meta.getMVars (.mvar g))
    let isParent (before after : MVarId) : Bool :=
      parents.any fun (g, ms) => g == before && ms.contains after
    let goals₀ := if useAfter then ti.goalsBefore else ti.goalsAfter
    let mctx₀ := if useAfter then ti.mctxBefore else ti.mctxAfter
    let ci :=
      if useAfter then { ci with mctx := ti.mctxAfter } else { ci with mctx := ti.mctxBefore }
    let gs := if useAfter then ti.goalsAfter else ti.goalsBefore
    let goals ← ci.runMetaM {} do
      gs.toArray.mapM fun g₁ => do
        let g₀? := if goals₀.contains g₁ then some g₁ else
          goals₀.find? fun g₀ => if useAfter then isParent g₀ g₁ else isParent g₁ g₀
        match g₀? with
        | none =>
          let goal ← goalToPlain width none useAfter g₁ spans
          return { goal with isInserted := useAfter, isRemoved := !useAfter }
        | some g₀ =>
          let ctx₀? ← match mctx₀.findDecl? g₀ with
            | some md₀ => pure (some (md₀.lctx.sanitizeNames.run' { options := (← getOptions) }))
            | none => pure none
          goalToPlain width ctx₀? useAfter g₁ spans
    out := out ++ goals
  return some (some { goals := out })

/-- The expected type of the term at `hoverPos` (mirrors `getInteractiveTermGoal`). -/
def termGoalStructured (d : DocState) (hoverPos : String.Pos.Raw) (width timeoutMs : Nat)
    (spans : Bool := false) :
    IO (Option StructuredGoals) := do
  let text := d.dmeta.text
  let t := Language.Lean.findInfoTreeAtPos d.snap text hoverPos (includeStop := true)
  let some (some infoTree) ← waitTimeout t timeoutMs | return none
  let some { ctx := ci, info := i@(Elab.Info.ofTermInfo ti), .. } := infoTree.termGoalAt? hoverPos
    | return none
  let ty ← ci.runMetaM i.lctx do
    instantiateMVars <| ti.expectedType?.getD (← Meta.inferType ti.expr)
  -- for binders, hide the last hypothesis (the binder itself)
  let lctx' := if ti.isBinder then i.lctx.pop else i.lctx
  let g ← ci.runMetaM lctx' do
    goalToPlain width none false (← Meta.mkFreshExprMVar ty).mvarId! spans
  let termRange? :=
    i.range?.map fun r => (⟨Pos.ofUtf8 text r.start, Pos.ofUtf8 text r.stop⟩ : Range)
  return some { goals := #[g], isTermGoal := true, termRange? }

/-- `g`, with `accomplished` set when no goals are left and `pos` is in a declaration that Lean
tagged `goalsAccomplished`. (That tag is a silent message logged on the whole declaration.) -/
def markAccomplished (st : State) (d : DocState) (pos : Pos) (g : StructuredGoals) :
    IO StructuredGoals := do
  unless g.goals.isEmpty do return g
  let r ← st.report.get
  unless r.gen == d.gen do return g
  let accomplished := r.silent.any fun s =>
    s.tag? == some .goalsAccomplished && s.range.containsPos pos
  return { g with accomplished }

/-- `Engine.goalsStructuredAt`: the tactic goals at `pos`, or else the term goal there, printed at
`width`. Each step waits up to the goal timeout. -/
def goalsStructuredAt (st : State) (pos : Pos) (width : Nat) (spans : Bool := false) :
    IO (Option StructuredGoals) := do
  -- make sure the latest `update` has reached the processor
  let _ ← waitTimeout (← st.lastRun.get) st.goalTimeoutMs
  let some d ← st.doc.get | return none
  let hoverPos := pos.toUtf8 d.dmeta.text
  try
    match ← tacticGoalsStructured d hoverPos width st.goalTimeoutMs spans with
    | some (some g) => return some (← markAccomplished st d pos g)
    | some none =>
      let some g ← termGoalStructured d hoverPos width st.goalTimeoutMs spans | return none
      return some (← markAccomplished st d pos g)
    | none => return none
  catch e =>
    st.lastError.set (some s!"goalsStructuredAt: {e}")
    return none

end Ideil.Engine.Embedded
