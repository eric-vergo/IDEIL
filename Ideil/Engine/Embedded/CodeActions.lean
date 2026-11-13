/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import Lean.Server.FileWorker.RequestHandling
import Lean.Server.CodeActions
import Lean.Elab.Tactic.LibrarySearch
import Ideil.Engine.Embedded.Requests
import Ideil.Engine.Embedded.GoTo

/-!
# Embedded engine: code actions

`codeActionsAt st range` runs the toolchain's `handleCodeAction` (every registered provider:
core's `Try this`, `#guard_msgs`, hole/command providers, and Mathlib/Batteries ones through the
environment), resolves lazy actions with `handleCodeActionResolve` in the same request context,
and appends IDEiL's own unused-variable fix (core 4.35 has none). Every LSP action is
`normalise`d to this document's codepoint `TextEdit`s, sorted descending; actions that touch
another file or carry overlapping edits stay in the list with `unavailable?` set. IDEiL also
offers `Try exact? here` on every `sorry` (the section of that name below).

Lean's own fix for an unknown identifier (add the import or the namespace of a declaration
found elsewhere, `FileWorker.handleUnknownIdentifierCodeAction`) is not offered: it asks the
language server's watchdog for its index of the project's modules (`$/lean/queryModule`), which
an engine that runs the elaborator itself does not have, so it always answered nothing.

## References

* `docs/decisions/WP3-E3-code-actions.md`: the design of code actions.
-/

namespace Ideil.Engine.Embedded

open Lean Lean.Server RequestM

/-- Inclusive intersection of two ranges (a cursor range `p-p` hits a range containing `p`). -/
def rangesMeet (a b : Range) : Bool :=
  compare a.start b.stop != .gt && compare b.start a.stop != .gt

/-- `edits` sorted descending by start (then by stop); `true` when two of them overlap. -/
def sortEditsDesc (edits : Array TextEdit) : Array TextEdit × Bool := Id.run do
  let es := edits.qsort fun a b =>
    match compare b.range.start a.range.start with
    | .lt => true
    | .gt => false
    | .eq => compare b.range.stop a.range.stop == .lt
  let mut overlap := false
  for i in [1:es.size] do
    -- es[i] starts at/before es[i-1]; they overlap when es[i] ends after es[i-1] starts, or
    -- when both start at the same place and one of them replaces text
    let hi := es[i-1]!
    let lo := es[i]!
    if compare lo.range.stop hi.range.start == .gt then overlap := true
    else if lo.range.start == hi.range.start &&
        (lo.range.start != lo.range.stop || hi.range.start != hi.range.stop) then
      overlap := true
  return (es, overlap)

/-- One LSP code action as IDEiL's `CodeAction` on the document `uri` with text `text`:
own-URI edits only (both `changes?` and `documentChanges?`), codepoints, sorted descending.
Another URI → `edits another file`; overlapping edits → `overlapping edits`; a provider's
`disabled?` reason is kept; no edit at all → `no edits` (command-only actions). -/
def normalise (uri : Lsp.DocumentUri) (text : FileMap) (ca : Lsp.CodeAction) :
    CodeAction := Id.run do
  let base : CodeAction :=
    { title := ca.title, kind? := ca.kind?, isPreferred := ca.isPreferred?.getD false }
  if let some d := ca.disabled? then return { base with unavailable? := some d.reason }
  let some we := ca.edit? | return { base with unavailable? := some "no edits" }
  let mut own : Array Lsp.TextEdit := #[]
  let mut other := false
  for (u, es) in (we.changes?.getD {}).toList do
    let es : Array Lsp.TextEdit := es
    if u == uri then own := own ++ es
    else if !es.isEmpty then other := true
  for dc in we.documentChanges?.getD #[] do
    match dc with
    | .edit te =>
      let es : Array Lsp.TextEdit := te.edits
      if te.textDocument.uri == uri then own := own ++ es
      else if !es.isEmpty then other := true
    | _ => other := true
  if other then return { base with unavailable? := some "edits another file" }
  if own.isEmpty then return { base with unavailable? := some "no edits" }
  let (es, overlap) := sortEditsDesc (own.map fun e =>
    { range := Range.ofLsp text e.range, newText := e.newText })
  if overlap then return { base with unavailable? := some "overlapping edits" }
  return { base with edits := es }

/-- IDEiL's unused-variable fix: for each visible diagnostic tagged `unusedVariable` that meets
`range`, insert `_` before the name (not offered when it already starts with `_`). -/
def unusedVariableActionsOf (text : FileMap) (diags : Array Diagnostic) (range : Range) :
    Array CodeAction := Id.run do
  let mut out := #[]
  for d in diags do
    unless d.tag? == some .unusedVariable && rangesMeet d.range range do continue
    let name := rangeText text d.range
    if name.isEmpty || name.startsWith "_" || name.contains '\n' then continue
    out := out.push {
      title := s!"Prefix unused variable `{name}` with `_`", kind? := some "quickfix",
      isPreferred := true, edits := #[{ range := ⟨d.range.start, d.range.start⟩, newText := "_" }] }
  return out

/-- Whether the toolchain's action `ca` makes the same change as one of IDEiL's unused-variable
fixes `uv`: one edit that replaces the name by `_name`. With asynchronous elaboration the
linter's hint (`[apply] _m`) reaches the toolchain's `Try this` provider as well, and the menu
lists the fix once, under IDEiL's title. -/
def sameAsUnusedFix (text : FileMap) (uv : Array CodeAction) (ca : CodeAction) : Bool :=
  match ca.edits with
  | #[e] => uv.any fun u => u.edits.any fun ue =>
      ue.range.start == e.range.start && e.newText == "_" ++ rangeText text e.range
  | _ => false

/-! ### `Try exact? here`

Every `sorry` (tactic or term, written in the source, not from a macro) whose range meets the
request gives the action. For a range that spans more than the cursor (the bridge asks for the
whole line) it is only listed (`runAt?` = the `sorry`'s start, no edit, nothing runs); for an
empty range on the `sorry` (choosing the action, or `--code-actions L:C`) `exact?` runs at the
`sorry`'s goal in the command's final context, bounded by `exactTimeoutMs` and cancelled by an
edit, and its `Try this` suggestions (the `TryThisInfo` leaves the run pushes, the same as
Lean's own `exact?` gives) are the answer. Nothing found: the action stays, unavailable with
`exact? found nothing`. -/

/-- The title of the `Try exact? here` action. -/
def tryExactTitle : String := "Try exact? here"

/-- A `sorry` in the source: its context and info (tactic or term) and range (codepoints). -/
structure SorrySite where
  /-- The context the `sorry` was elaborated in. -/
  ci : Elab.ContextInfo
  /-- Its tactic or term info. -/
  info : Elab.Info
  /-- Its range, in codepoints. -/
  range : Range

/-- The `sorry` sites of an info tree (tactic sites first wins over the term `sorry` the tactic
expands to: same range). -/
partial def sorrySites (text : FileMap) (t : Elab.InfoTree) : Array SorrySite := Id.run do
  let rec go (ctx? : Option Elab.ContextInfo) (acc : Array SorrySite) :
      Elab.InfoTree → Array SorrySite
    | .context pc t => go (pc.mergeIntoOuter? ctx?) acc t
    | .node i cs =>
      let acc := match ctx?, i with
        | some ci, .ofTacticInfo ti =>
          if ti.stx.getKind == `Lean.Parser.Tactic.tacticSorry then push acc ci i else acc
        | some ci, .ofTermInfo ti =>
          if ti.stx.getKind == ``Lean.Parser.Term.sorry then push acc ci i else acc
        | _, _ => acc
      cs.foldl (go ctx?) acc
    | .hole _ => acc
  go none #[] t
where
  push (acc : Array SorrySite) (ci : Elab.ContextInfo) (i : Elab.Info) : Array SorrySite :=
    match i.stx.getRange? (canonicalOnly := true) with
    | none => acc
    | some r =>
      let range : Range := ⟨Pos.ofUtf8 text r.start, Pos.ofUtf8 text r.stop⟩
      if acc.any (·.range == range) then acc else acc.push { ci, info := i, range }

/-- The `TryThisInfo` leaves of info trees, as (title, LSP edit). -/
partial def tryThisLeaves (ts : Array Elab.InfoTree) : Array (String × Lsp.TextEdit) :=
  ts.foldl go #[]
where
  go (acc : Array (String × Lsp.TextEdit)) : Elab.InfoTree → Array (String × Lsp.TextEdit)
    | .context _ t => go acc t
    | .node i cs =>
      let acc := match i with
        | .ofCustomInfo c => match c.value.get? Meta.Tactic.TryThis.TryThisInfo with
          | some tt => acc.push (tt.codeActionTitle, tt.edit)
          | none => acc
        | _ => acc
      cs.foldl go acc
    | .hole _ => acc

/-- The environment before the command that contains `pos` (the previous command's result,
or the header's), so the search never finds the declaration being proved: the info tree's
own context is the command's final one, which already has it. Snapshots up to `pos` are done
when its info tree is. -/
partial def envBefore (snap : Lean.Language.Lean.InitialSnapshot) (pos : String.Pos.Raw) :
    Option Environment := do
  let hp ← snap.processedResult.get
  let rec go (env : Environment) (c : Language.Lean.CommandParsedSnapshot) : Option Environment :=
    if c.stx.getRange?.any (fun r => r.start ≤ pos && pos ≤ r.stop) then some env else
    match c.nextCmdSnap? with
    | some t => go c.elabSnap.resultSnap.get.cmdState.env t.get
    | none => none
  go hp.cmdState.env hp.firstCmdSnap.get

/-- Runs `exact?` at `site` (in its command's final context, with the document's `FileMap` so
the suggestion's edit has the `sorry`'s range); its `Try this` (title, edit) pairs. -/
def runExactAt (text : FileMap) (env? : Option Environment) (site : SorrySite)
    (tk : IO.CancelToken) : IO (Array (String × Lsp.TextEdit)) := do
  let ci := site.ci
  let stx := site.info.stx
  let run : MetaM Unit := match site.info with
    | .ofTacticInfo ti => do
      let some g := ti.goalsBefore.head? | return
      setMCtx ti.mctxBefore
      let _ ← (Elab.Term.TermElabM.run' (ctx := {}) do
        Elab.Tactic.run g (withRef stx (Elab.LibrarySearch.exact? stx {} none true)))
    | .ofTermInfo ti => do
      let ty ← instantiateMVars <| ti.expectedType?.getD (← Meta.inferType ti.expr)
      let goal ← Meta.mkFreshExprMVar ty
      let (_, ig) ← goal.mvarId!.intros
      let r ← ig.withContext (Meta.LibrarySearch.librarySearch ig)
      if r.isNone then Meta.Tactic.TryThis.addTermSuggestion stx (← instantiateMVars goal).headBeta
    | _ => pure ()
  let lctx := site.info.lctx
  let core : CoreM (Array Elab.InfoTree) := do
    Elab.enableInfoTree
    try
      let _ ← (run.run { lctx } { mctx := ci.mctx })
    catch _ => pure ()
    return (← Elab.getInfoState).trees.toArray
  let env := (env?.getD ci.env).setExporting false
  let (ts, _) ← core.toIO
    { fileName := "<exact?>", fileMap := text, options := ci.options,
      currNamespace := ci.currNamespace, openDecls := ci.openDecls, cancelTk? := some tk }
    { env, ngen := ci.ngen }
  return tryThisLeaves ts

/-- The sites of the command at `range.start` (waits for its snapshot up to `timeoutMs`). -/
def sorrySitesAt (d : DocState) (range : Range) (timeoutMs : Nat) : IO (Array SorrySite) := do
  let text := d.dmeta.text
  let t :=
    Language.Lean.findInfoTreeAtPos d.snap text (range.start.toUtf8 text) (includeStop := true)
  let some (some tree) ← waitTimeout t timeoutMs | return #[]
  return (sorrySites text tree).filter (rangesMeet ·.range range)

/-- `Try exact? here` for the request `range` (see above). -/
def exactActionsAt (st : State) (range : Range) : IO (Array CodeAction) := do
  let some d ← st.doc.get | return #[]
  let sites ← try sorrySitesAt d range st.goalTimeoutMs catch _ => pure #[]
  let mut out := #[]
  for site in sites do
    let inside := range.start == range.stop && rangesMeet site.range range
    if !inside then
      out := out.push
        { title := tryExactTitle, kind? := some "quickfix", runAt? := some site.range.start }
      continue
    let tk ← IO.CancelToken.new
    let task ← IO.asTask (prio := .dedicated)
      (runExactAt d.dmeta.text (envBefore d.snap (site.range.start.toUtf8 d.dmeta.text)) site tk)
    let bound := exactTimeoutMs st.goalTimeoutMs
    let mut waited := 0
    let mut res : Option (Array (String × Lsp.TextEdit)) := none
    while waited < bound do
      if ← IO.hasFinished task then
        res := match task.get with | .ok r => some r | .error _ => some #[]
        break
      unless (← st.doc.get).any (·.gen == d.gen) do break
      IO.sleep 50
      waited := waited + 50
    if res.isNone then tk.set
    match res with
    | none =>
      let why :=
        if (← st.doc.get).any (·.gen == d.gen) then "exact? timed out" else "the text changed"
      out := out.push { title := tryExactTitle, kind? := some "quickfix", unavailable? := some why }
    | some found =>
      if found.isEmpty then
        out := out.push { title := tryExactTitle, kind? := some "quickfix",
                          unavailable? := some "exact? found nothing" }
      for (title, e) in found do
        out := out.push { title, kind? := some "quickfix", isPreferred := true,
                          edits := #[{ range := Range.ofLsp d.dmeta.text e.range,
                                       newText := e.newText }] }
  return out

/-- `Engine.codeActionsAt`: the toolchain's providers (lazy ones resolved) normalised to this
document, IDEiL's unused-variable fix, and `Try exact? here` on the `sorry`s in `range`. Waits
up to the goal timeout for the providers; an empty range on a `sorry` runs `exact?`, up to
`exactTimeoutMs`. -/
def codeActionsAt (st : State) (range : Range) : IO (Array CodeAction) := do
  let diags := (← st.report.get).diags
  let r ← runRequest st (timeoutMs := st.goalTimeoutMs) fun d => do
    let text := d.dmeta.text
    let params : Lsp.CodeActionParams :=
      { textDocument := ⟨d.dmeta.uri⟩, range := ⟨range.start.toLsp text, range.stop.toLsp text⟩ }
    let t ← handleCodeAction params
    bindTaskCostly t fun
      | .error e => throw e
      | .ok eager => RequestM.asTask do
        let mut out : Array Lsp.CodeAction := #[]
        for ca in eager do
          if ca.edit?.isNone && ca.data?.isSome then
            -- lazy: resolve in the same context (the completion resolve pattern)
            let rt ← handleCodeActionResolve ca
            match ← IO.wait rt.task with
            | .ok rca => out := out.push rca
            | .error _ => out := out.push ca
          else out := out.push ca
        return out
  let some d ← st.doc.get | return #[]
  let uv := unusedVariableActionsOf d.dmeta.text diags range
  let lsp := ((r.getD #[]).map (normalise d.dmeta.uri d.dmeta.text)).filter
    (!sameAsUnusedFix d.dmeta.text uv ·)
  let exact ← exactActionsAt st range
  return lsp ++ uv ++ exact

end Ideil.Engine.Embedded
