/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import Lean.Server.FileWorker.RequestHandling
import Ideil.Engine.Embedded.Requests
import Ideil.Engine.Embedded.Spans
import Ideil.Engine.Embedded.Goals
import Ideil.Engine.Embedded.GoTo

/-!
# Embedded engine: hover in goals

`hoverGoalTerm st pos goalIdx part line col width` does these steps:

1. It calculates the goals at `pos` again and takes goal `goalIdx`. It does this exactly as
   `goalsStructuredAt` does (the same lookup, the same order, the same `width`).
2. It prints the selected part again with `ppExprWithInfos` + `prettyTagged`.
3. It finds the span and the innermost tag at codepoint `(line, col)` of the printed text of that
   part.
4. It answers with the kind of the term, its type (`inferType` + `ppExpr`) and the docstring. For
   constants, it also gives the definition location (resolved as by `definitionAt`).

It is lazy: nothing here runs when the cursor moves, only on an explicit hover.

## References

* `docs/design/lean-features.md`: the design of hovers in goals.
-/

namespace Ideil.Engine.Embedded

open Lean Lean.Meta Lean.Server Lean.Widget

/-- The hypotheses of the goal in the current local context, as `goalToPlain` groups them. There is
one `(type, value?)` for each printed bundle, with the same filters (`pp.auxDecls`,
`pp.implementationDetailHyps`) and the same `instantiateMVars`. -/
def goalHypExprs (lctx : LocalContext) : MetaM (Array (Expr × Option Expr × Nat)) := do
  let ppAuxDecls := pp.auxDecls.get (← getOptions)
  let ppImplDetailHyps := pp.implementationDetailHyps.get (← getOptions)
  -- each bundle with the length of its names as printed (`a b c`), for `hypWidth`
  let mut out : Array (Expr × Option Expr × Nat) := #[]
  let mut names : Array String := #[]
  let mut prevType? : Option Expr := none
  let len (ns : Array String) : Nat := (" ".intercalate ns.toList).length
  for localDecl in lctx do
    if !ppAuxDecls && localDecl.isAuxDecl ||
        !ppImplDetailHyps && localDecl.isImplementationDetail then
      continue
    match localDecl with
    | LocalDecl.cdecl _ _ n type ..
    | LocalDecl.ldecl _ _ n type (nondep := true) .. =>
      let type ← instantiateMVars type
      if prevType? == none || prevType? == some type then
        names := names.push (toString n)
      else
        if !names.isEmpty then if let some t := prevType? then out := out.push (t, none, len names)
        names := #[toString n]
      prevType? := some type
    | LocalDecl.ldecl _ _ n type val (nondep := false) .. =>
      if !names.isEmpty then if let some t := prevType? then out := out.push (t, none, len names)
      out := out.push (← instantiateMVars type, some (← instantiateMVars val), (toString n).length)
      names := #[]
      prevType? := none
  if !names.isEmpty then if let some t := prevType? then out := out.push (t, none, len names)
  return out

/-- The span of `spans[line]` that contains codepoint `col`. -/
def spanAt? (spans : Array (Array Span)) (line col : Nat) : Option Span :=
  (spans[line]?.getD #[]).find? fun s => s.start ≤ col && col < s.stop

/-- The span kind's name as `GoalTermHover.kind` carries it (the constructor's). -/
def spanKindName : SpanKind → String
  | .const _ => "const" | .local => "local" | .keyword => "keyword" | .sort => "sort"
  | .literal => "literal" | .mvar => "mvar" | .other => "other"

/-- The hover data for `e` printed at `width` (in the context of the goal), at position
`(line, col)` of the printed text. For a `const`, the function also returns the raw definition
targets. -/
def hoverInExpr (e : Expr) (width line col : Nat) :
    MetaM (Option (GoalTermHover × Array RawTarget)) := do
  let ⟨fmt, infos⟩ ← PrettyPrinter.ppExprWithInfos e
  let tt := TaggedText.prettyTagged fmt (w := width)
  let spans := flatten (fun n => tagKindOfInfo infos[n]?) tt
  let some sp := spanAt? spans line col | return none
  match sp.kind with
  | .other | .keyword => return none
  | kind =>
    -- the innermost tag's info: its expression and the local context it was printed in
    let info? := (innermostTagAt tt line col).bind fun (n, _) => infos[n]?
    let (expr?, lctx?) : Option Expr × Option LocalContext := match info? with
      | some (.ofTermInfo ti) => (some ti.expr, some ti.lctx)
      | some (.ofDelabTermInfo ti) => (some ti.expr, some ti.lctx)
      | _ => (none, none)
    let insts ← getLocalInstances
    let run {α} (k : MetaM α) : MetaM α := match lctx? with
      | some l => withLCtx l insts k
      | none => k
    let typeOf (x : Expr) : MetaM String := do
      try return (← ppExpr (← inferType x)).pretty width
      catch _ => return ""
    match kind with
    | .const n =>
      -- the constant itself (with its universe levels) when the tag is the constant or the
      -- application it heads; a field projection otherwise
      let c? : Option Expr := expr?.bind fun x =>
        let f := x.consumeMData.getAppFn.consumeMData
        if f.constName? == some n then some f else none
      let c ← match c? with
        | some c => pure c
        | none => mkConstWithLevelParams n
      let typeText ← run (typeOf c)
      let doc? ← findDocString? (← getEnv) n
      let ts ← try declTargets n catch _ => pure #[]
      return some ({ kind := "const", name? := some (toString n), typeText, doc? }, ts)
    | k =>
      let some x := expr? | return none
      let typeText ← run (typeOf x)
      let name? ← match x.consumeMData, lctx? with
        | .fvar id, some l => pure ((l.find? id).map (toString ·.userName))
        | .fvar id, none => pure (((← getLCtx).find? id).map (toString ·.userName))
        | _, _ => pure none
      return some ({ kind := spanKindName k, name?, typeText }, #[])

/-- `part` of goal `mvarId` (in the current meta context): its expression, or `none` (stale
index, hidden `let` value). -/
def goalPartHover (width : Nat) (mvarId : MVarId) (part : GoalPart) (line col : Nat) :
    MetaM (Option (GoalTermHover × Array RawTarget)) :=
  Widget.withGoalCtx mvarId fun lctx mvarDecl => do
    let tactic := mvarDecl.kind.isSyntheticOpaque
    -- each part at the width `goalToPlain` printed it at
    let e? ← match part with
      | .target => pure (some (← instantiateMVars mvarDecl.type, targetWidth width))
      | .hyp i => pure ((← goalHypExprs lctx)[i]?.map fun (t, _, n) => (t, hypWidth width n))
      | .value i =>
        match (← goalHypExprs lctx)[i]? with
        | some (_, some v, n) =>
          if ← ppGoal.shouldShowLetValue tactic v then pure (some (v, hypWidth width n))
          else pure none
        | _ => pure none
    let some (e, w) := e? | return none
    hoverInExpr e w line col

/-- `Engine.hoverGoalTerm` (see the module docstring). Each lookup waits up to the goal timeout. -/
def hoverGoalTerm (st : State) (pos : Pos) (goalIdx : Nat) (part : GoalPart) (line col : Nat)
    (width : Nat) : IO (Option GoalTermHover) := do
  let _ ← waitTimeout (← st.lastRun.get) st.goalTimeoutMs
  let some d ← st.doc.get | return none
  let hoverPos := pos.toUtf8 d.dmeta.text
  try
    let r? ← do
      -- tactic goals, in `tacticGoalsStructured`'s order
      let doc ← toEditableDocument d
      let some rs? ← waitTimeout (FileWorker.findGoalsAt? doc hoverPos).task st.goalTimeoutMs
        | return none
      match rs? with
      | some rs =>
        let mut all : Array (Elab.ContextInfo × MVarId) := #[]
        for { ctxInfo := ci, tacticInfo := ti, useAfter, .. } in rs do
          let ci := if useAfter then { ci with mctx := ti.mctxAfter }
            else { ci with mctx := ti.mctxBefore }
          let gs := if useAfter then ti.goalsAfter else ti.goalsBefore
          all := all ++ gs.toArray.map (ci, ·)
        let some (ci, g) := all[goalIdx]? | return none
        ci.runMetaM {} (goalPartHover width g part line col)
      | none =>
        -- the term goal, as `termGoalStructured`
        unless goalIdx == 0 do return none
        let text := d.dmeta.text
        let t := Language.Lean.findInfoTreeAtPos d.snap text hoverPos (includeStop := true)
        let some (some infoTree) ← waitTimeout t st.goalTimeoutMs | return none
        let some { ctx := ci, info := i@(Elab.Info.ofTermInfo ti), .. } :=
            infoTree.termGoalAt? hoverPos
          | return none
        let ty ← ci.runMetaM i.lctx do
          instantiateMVars <| ti.expectedType?.getD (← Meta.inferType ti.expr)
        let lctx' := if ti.isBinder then i.lctx.pop else i.lctx
        ci.runMetaM lctx' do
          goalPartHover width (← Meta.mkFreshExprMVar ty).mvarId! part line col
    let some (h, ts) := r? | return none
    let defOf? := (← resolveTargets st d ts)[0]?
    return some { h with defOf? }
  catch e =>
    st.lastError.set (some s!"hoverGoalTerm: {e}")
    return none

end Ideil.Engine.Embedded
