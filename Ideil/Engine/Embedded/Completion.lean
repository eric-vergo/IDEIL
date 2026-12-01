/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import Lean.Server.FileWorker.RequestHandling
import Ideil.Engine.Embedded.Requests

/-!
# Embedded engine: completion

`completionsAt` runs the `handleCompletion` of the toolchain, sorts by `sortText?` then `label`, and
cuts the list. It resolves the first `resolveTop` items with `handleCompletionItemResolve` in the
same request context. This fills `detail?` with the pretty-printed type.

This module fills two gaps of the 4.36 server:

* The server sets no `sortText?` and leaves the ranking to the client. Thus, this module ranks items
  by how well the label matches the typed component.
* Only option and error-name completions carry a `textEdit?` (`insertReplaceSupport`, declared by
  `clientCaps`). Thus, for the other items, `replace?` is the identifier component around the
  cursor.

## References

* `docs/design/lean-features.md`: ranking and replace ranges.
-/

namespace Ideil.Engine.Embedded

open Lean Lean.Server RequestM

/-- IDEiL's kind of an LSP completion item: a keyword with documentation is a tactic, Lean's
`event` items are theorems. -/
def completionKindOf (i : Lsp.ResolvableCompletionItem) : CompletionKind :=
  match i.kind? with
  | some .keyword => if i.documentation?.isSome then .tactic else .keyword
  | some .function | some .method | some .constructor => .function
  | some .variable => .variable
  | some .field | some .property => .field
  | some .module => .namespace
  | some .class | some .struct | some .interface | some .enum | some .typeParameter => .type
  | some .event => .theorem  -- Lean sends theorems as `event`
  | some .constant => .constant
  | _ => .other

/-- The item back as a plain `Lsp.CompletionItem`, for `handleCompletionItemResolve`. -/
def toLspItem (i : Lsp.ResolvableCompletionItem) : Lsp.CompletionItem :=
  { label := i.label, detail? := i.detail?, documentation? := i.documentation?, kind? := i.kind?,
    textEdit? := i.textEdit?, sortText? := i.sortText?, data? := i.data?.map toJson,
    tags? := i.tags? }

/-- The identifier component around `pos`, as a range (on its line, and it stops at `.`). Also the
part of it before `pos`, which is what the user typed up to now. The identifier labels of Lean are
relative to the typed namespace (`Nat.su` → `succ`). Thus, an item replaces this component. -/
def identComponentAt (text : FileMap) (pos : Pos) : Range × String := Id.run do
  let lineStart := Pos.toUtf8 text ⟨pos.line, 0⟩
  let lineStop := Pos.toUtf8 text ⟨pos.line + 1, 0⟩
  let line := (String.Pos.Raw.extract text.source lineStart lineStop).toList
  let before := line.take pos.col
  let after := line.drop pos.col
  let typed := (before.reverse.takeWhile isIdRest).reverse
  let fwd := (after.takeWhile isIdRest).length
  return (⟨⟨pos.line, pos.col - typed.length⟩, ⟨pos.line, pos.col + fwd⟩⟩, String.ofList typed)

/-- The match quality of `label` (its last component) against the typed text. It is 0 for a prefix,
1 for a case-insensitive prefix, 2 for a substring, and 3 for all other labels. (Lean already
filtered by subsequence match.) -/
def matchTier (typed label : String) : Nat :=
  let comp := (label.splitOn ".").getLastD label
  if typed.isEmpty || comp.startsWith typed then 0
  else if comp.toLower.startsWith typed.toLower then 1
  else if (comp.splitOn typed).length > 1 then 2
  else 3

/-- `items` ranked. Lean 4.36 sets no `sortText?` and leaves the ranking to the client. Thus, the
function sorts by `sortText?`, then match tier, then label length, then label. -/
def sortCompletions (typed : String) (items : Array Lsp.ResolvableCompletionItem) :
    Array Lsp.ResolvableCompletionItem :=
  let key (i : Lsp.ResolvableCompletionItem) :=
    (i.sortText?.getD "", matchTier typed i.label, i.label.length)
  items.qsort fun a b =>
    let (sa, ta, la) := key a
    let (sb, tb, lb) := key b
    if sa != sb then sa < sb
    else if ta != tb then ta < tb
    else if la != lb then la < lb
    else a.label < b.label

/-- `Engine.completionsAt`: the completion of the toolchain at `pos`, ranked and cut to `maxItems`,
with the first `resolveTop` items resolved for their types. The function waits up to the goal
timeout. -/
def completionsAt (st : State) (pos : Pos) (maxItems resolveTop : Nat) :
    IO (Option Completions) := do
  let r ← runRequest st (timeoutMs := st.goalTimeoutMs) fun d => do
    let typed := (identComponentAt d.dmeta.text pos).2
    let t ← FileWorker.handleCompletion {
      textDocument := ⟨d.dmeta.uri⟩, position := pos.toLsp d.dmeta.text }
    bindTaskCostly t fun
      | .error e => throw e
      | .ok list => RequestM.asTask do
        let items := (sortCompletions typed list.items).extract 0 maxItems
        let mut out : Array (Lsp.ResolvableCompletionItem × Option String) := #[]
        for h : k in [0:items.size] do
          let i := items[k]
          if k < resolveTop && i.data?.any (fun dt => dt.id?.isSome && dt.cPos?.isSome) then
            let rt ← FileWorker.handleCompletionItemResolve (toLspItem i)
            match ← IO.wait rt.task with
            | .ok ri => out := out.push (i, ri.detail?)
            | .error e => throw e
          else
            out := out.push (i, if k < resolveTop then i.detail? else none)
        return (out, list.isIncomplete)
  let some (items, isIncomplete) := r | return none
  let some d ← st.doc.get | return none
  let text := d.dmeta.text
  let fallback := (identComponentAt text pos).1
  let items := items.map fun (i, detail?) =>
    let (replace?, insertText?) := match i.textEdit? with
      | some e =>
        (some (Range.ofLsp text e.replace), if e.newText != i.label then some e.newText else none)
      | none => (some fallback, none)
    { label := i.label, kind := completionKindOf i, detail?, insertText?, replace?,
      sortText? := i.sortText? : CompletionItem }
  return some { items, isIncomplete }

end Ideil.Engine.Embedded
