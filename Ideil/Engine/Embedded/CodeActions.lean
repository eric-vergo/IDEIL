import Lean
import Lean.Server.FileWorker.RequestHandling
import Lean.Server.CodeActions
import Lean.Server.CodeActions.UnknownIdentifier
import Ideil.Engine.Embedded.Requests
import Ideil.Engine.Embedded.GoTo

/-!
# Embedded engine: code actions (E3)

`codeActionsAt st range` runs the toolchain's `handleCodeAction` (every registered provider:
core's `Try this`, `#guard_msgs`, hole/command providers, and Mathlib/Batteries ones through the
environment), resolves lazy actions with `handleCodeActionResolve` in the same request context,
adds `handleUnknownIdentifierCodeAction` when an unknown-identifier error intersects the range,
and appends IDEIL's own unused-variable fix (core 4.35 has none). Every LSP action is
`normalise`d to this document's codepoint `TextEdit`s, sorted descending; actions that touch
another file or carry overlapping edits stay in the list with `unavailable?` set.
docs/plan3/engine.md §4, docs/decisions/WP3-E3-code-actions.md.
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

/-- One LSP code action as IDEIL's `CodeAction` on the document `uri` with text `text`:
own-URI edits only (both `changes?` and `documentChanges?`), codepoints, sorted descending.
Another URI → `edits another file`; overlapping edits → `overlapping edits`; a provider's
`disabled?` reason is kept; no edit at all → `no edits` (command-only actions). -/
def normalise (uri : Lsp.DocumentUri) (text : FileMap) (ca : Lsp.CodeAction) : CodeAction := Id.run do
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

/-- IDEIL's unused-variable fix: for each visible diagnostic tagged `unusedVariable` that meets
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

def isUnknownIdentifier (d : Diagnostic) : Bool :=
  d.severity == .error && (d.message.toLower.splitOn "unknown identifier").length > 1

def codeActionsAt (st : State) (range : Range) : IO (Array CodeAction) := do
  let diags := (← st.report.get).diags
  let unknownId := diags.any fun d => isUnknownIdentifier d && rangesMeet d.range range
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
        if unknownId then
          -- needs the watchdog's `$/lean/queryModule`, which the embedded engine does not
          -- have: answers `#[]` today (docs/decisions/WP3-E3-code-actions.md)
          try
            let rr := text.lspRangeToUtf8Range params.range
            out := out ++ (← FileWorker.handleUnknownIdentifierCodeAction (.num 0) params rr "quickfix")
          catch _ => pure ()
        return out
  let some d ← st.doc.get | return #[]
  let lsp := (r.getD #[]).map (normalise d.dmeta.uri d.dmeta.text)
  return lsp ++ unusedVariableActionsOf d.dmeta.text diags range

end Ideil.Engine.Embedded
