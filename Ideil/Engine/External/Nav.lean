/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Data.HashMap
import Ideil.Engine.External
import Ideil.Engine.External.Limits
import Ideil.Engine.Embedded.Completion
import Ideil.Engine.Embedded.Tokens
import Ideil.Engine.Embedded.CodeActions
import Ideil.Engine.Embedded.GoTo

/-!
# Navigation and completion over Lean's language server

The requests of IDEiL's `Engine` interface that Lean's own language server answers, for both
routes of the external engine (lean-beam's server on 4.36 and newer, plain `lean --server` on
older toolchains), mapped onto the same answer types the embedded engine gives, so the editor's
hover, Go to Definition, Find All References, completion, rename, code actions and semantic
highlighting take the same paths:

| `Engine` field | LSP request |
|---|---|
| `hoverAt` | `textDocument/hover` (the markdown split as the embedded engine splits it) |
| `definitionAt` | `textDocument/definition` (`Location` or `LocationLink`) |
| `referencesAt`, `projectReferencesAt` | `textDocument/references` (with the declaration) |
| `workspaceSymbols` | `workspace/symbol` (the server's index of every built module) |
| `completionsAt` | `textDocument/completion`, then `completionItem/resolve` for the first items |
| `renameAt` | `textDocument/rename` (this document's edits) |
| `codeActionsAt` | `textDocument/codeAction`, then `codeAction/resolve` for the lazy ones |
| `semanticTokens` | `textDocument/semanticTokens/full`, decoded with the server's legend |

`goalsAt` and `symbols` are `Ideil.Engine.External`'s; lean-beam's own requests are
`Ideil.Engine.Beam`'s.

Every request has the goal timeout as its deadline (`External.callDoc`); a timeout while the
document is checked again re-sends it (`recover`) only when the server reports it idle, since
while it elaborates an answer can wait for its turn. A method the server answers with
`methodNotFound` (an older server) switches its feature off: a one-shot note says so
(`Limits.serverLacks`), and each later request throws `Limits.unavailable` with the same message
at once, without asking the server again. A request that was pending when its own document's
worker crashed (Lean's watchdog answers it with `workerCrashed`) is a strike against it; the
second strike for the same text switches its feature off for that document until it is edited,
closed or the engine restarts (`Limits.crashedOn`, `blameCrash`), so an automatic request cannot
crash the worker over and over, and a feature is never switched off for a crash it did not cause.
While the worker is reported stopped, requests answer nothing at once. The features only IDEiL's
own engine has throw `Limits.unavailable` with `Limits.needsOwnEngine`.

Positions in other files (definitions, references) are converted against that file's text: the
open document's when the server has it open, else the file read from disk once per answer.
-/

namespace Ideil.Engine.External.Nav

open Lean Lean.Lsp
open Ideil.Engine.External (State DocInfo currentDoc? callDoc docPosParams methodNotFound)

/-! ### Asking, and switching a feature off -/

/-- The message line's text for `feature` when the server lacks `method`. -/
def lacksMessage (st : State) (feature method : String) : String :=
  Limits.serverLacks feature st.cfg.toolchain st.cfg.label method

/-- The message line's text for `feature` after its request crashed the server's worker for the
file twice. -/
def crashMessage (st : State) (feature : String) : String :=
  Limits.crashedOn feature st.cfg.toolchain st.cfg.label

/-- Switches `feature` (served by `method`) off: later requests throw at once; one note says so. -/
def switchOff (st : State) (feature method : String) : IO Unit := do
  let fresh ← st.off.modifyGet fun ms =>
    if ms.contains method then (false, ms) else (true, ms.push method)
  if fresh then st.notes.modify (·.push (lacksMessage st feature method))

/-- Records that the request for `method` about document `d` (sent while its worker ran, at
`d`'s version) was pending when that worker crashed (its answer was one of
`External.workerGoneCodes`): the first time for this text it is a strike, the second time the
feature is switched off for that document until it is edited, closed or the engine restarts, with
one note, and the document's crash is not counted against its text (`DocInfo.crashResentAt`: the
cause will not be asked again, so the document is sent again). Nothing when the document was
edited meanwhile (the crash may be the new text's). True when the feature was switched off. -/
def blameCrash (st : State) (feature method : String) (d : DocInfo) : IO Bool := do
  let some now := (← st.docs.get)[d.uri]? | return false
  if now.version != d.version && now.crashResentAt.isNone then return false
  let key := (d.uri, method)
  let second ← st.crashStrikes.modifyGet fun ks =>
    if ks.contains key then (true, ks) else (false, ks.push key)
  if !second then return false
  let fresh ← st.crashOff.modifyGet fun ms =>
    if ms.contains key then (false, ms) else (true, ms.push key)
  External.modifyDoc st d.uri ({ · with crashResentAt := none })
  if fresh then st.notes.modify (·.push (crashMessage st feature))
  return true

/-- Whether the current document is being elaborated. -/
def busy (st : State) : IO Bool := return ((← currentDoc? st).map (·.busy)).getD false

/-- A request about the current document for `feature`: its result with the record of the
document it was asked for (its positions refer to that version's text), `none` for no answer (the
deadline, an error, no document, a worker reported stopped). Throws `Limits.unavailable` when the
server lacks `method` (and switches the feature off the first time), and when the feature is off
for this document after its request crashed the document's worker twice (`blameCrash`). Only a
crash of this request's own document while the request was pending counts: a timeout, or a crash
of another document, never switches a feature off. -/
def askWith (st : State) (feature method : String) (params : DocInfo → Json)
    (timeoutMs : Nat := st.cfg.goalTimeoutMs) : IO (Option (Json × DocInfo)) := do
  if (← st.off.get).contains method then
    throw (Limits.unavailable (lacksMessage st feature method))
  let some d0 ← currentDoc? st | return none
  if (← st.crashOff.get).contains (d0.uri, method) then
    throw (Limits.unavailable (crashMessage st feature))
  -- a stopped worker answers nothing until the next edit sends the document again
  if d0.crashed then return none
  let recover := !d0.busy
  let (r, d?) ← External.callDocWith st method params timeoutMs (recover := recover)
  match r with
  | .ok j => return some (j, d?.getD d0)
  | .error code _ =>
    if code == methodNotFound then
      switchOff st feature method
      throw (Limits.unavailable (lacksMessage st feature method))
    if External.workerGoneCodes.contains code then
      if ← blameCrash st feature method (d?.getD d0) then
        throw (Limits.unavailable (crashMessage st feature))
    return none
  | _ => return none

/-- `askWith`'s answer alone, for a request whose answer is read without the document's text. -/
def ask (st : State) (feature method : String) (params : DocInfo → Json)
    (timeoutMs : Nat := st.cfg.goalTimeoutMs) : IO (Option Json) :=
  return (← askWith st feature method params timeoutMs).map (·.1)

/-- A request that only adds to another one's answer (`completionItem/resolve`,
`codeAction/resolve`): `none` for no answer and when the server lacks it (nothing is switched
off; that method is not asked again). -/
def askExtra (st : State) (method : String) (params : Json) (timeoutMs : Nat) :
    IO (Option Json) := do
  if (← st.off.get).contains method then return none
  match ← External.call st method params timeoutMs with
  | .ok j => return some j
  | .error code _ =>
    if code == methodNotFound then st.off.modify (·.push method)
    return none
  | _ => return none

/-! ### Locations in any file -/

/-- The raw locations of a definition or references answer: `null`, one `Location`, or an array
of `Location`s or `LocationLink`s, each as (URI, range, selection range). -/
def rawLocations (j : Json) : Array (String × Lsp.Range × Lsp.Range) :=
  let one (x : Json) : Option (String × Lsp.Range × Lsp.Range) :=
    match x.getObjValAs? String "targetUri" with
    | .ok u => do
      let r ← (x.getObjValAs? Lsp.Range "targetRange").toOption
      let sel := (x.getObjValAs? Lsp.Range "targetSelectionRange").toOption.getD r
      return (u, r, sel)
    | .error _ => do
      let u ← (x.getObjValAs? String "uri").toOption
      let r ← (x.getObjValAs? Lsp.Range "range").toOption
      return (u, r, r)
  match j with
  | .arr xs => xs.filterMap one
  | .null => #[]
  | x => match one x with
    | some l => #[l]
    | none => #[]

/-- `p` spelled under the server's working directory as the editor spells it: the server names
files by their real path (`/private/tmp/…` for `/tmp/…`), so a path below the real path of
`cwd` is put back below `cwd` (the project root as it was opened). -/
def spelled (cwd? : Option System.FilePath) (p : System.FilePath) : IO System.FilePath := do
  let some cwd := cwd? | return p
  if cwd.toString == "/" then return p
  -- the real path as the server names it (`pathToUri` resolves it)
  let real := (System.Uri.fileUriToPath? (← pathToUri cwd)).getD cwd
  let r := real.toString
  if real == cwd || !(p.toString.startsWith (r ++ "/")) then return p
  return cwd / (p.toString.drop (r.length + 1)).toString

/-- The path a URI names: the open document's own path for one the server has open, else the
`file:` URI's path (`spelled` under the project root; `""` for another scheme). -/
def pathOfUri (st : State) (uri : String) : IO System.FilePath := do
  if let some d := (← st.docs.get)[uri]? then return d.path
  match System.Uri.fileUriToPath? uri with
  | some p => spelled st.cfg.cwd p
  | none => return ""

/-- The text positions in `uri` refer to: the open document's, else the file on disk (read once
per answer, through `cache`); `none` when it cannot be read. -/
def textOf (st : State) (cache : IO.Ref (Std.HashMap String (Option FileMap))) (uri : String)
    (path : System.FilePath) : IO (Option FileMap) := do
  if let some d := (← st.docs.get)[uri]? then return some d.text
  if let some t := (← cache.get)[uri]? then return t
  let t ← try
      pure (some (← Ideil.Rt.IO.readFile path).crlfToLf.toFileMap)
    catch _ => pure none
  cache.modify (·.insert uri t)
  return t

/-- An LSP range in a text (`none`: unread, its line and UTF-16 character taken as they are). -/
def rangeIn (text? : Option FileMap) (r : Lsp.Range) : Range :=
  match text? with
  | some t => Range.ofLsp t r
  | none => ⟨⟨r.start.line, r.start.character⟩, ⟨r.end.line, r.end.character⟩⟩

/-- The locations of a definition or references answer, in codepoints of their own files. -/
def locationsOf (st : State) (j : Json) : IO (Array Location) := do
  let cache ← IO.mkRef ({} : Std.HashMap String (Option FileMap))
  (rawLocations j).mapM fun (u, r, sel) => do
    let path ← pathOfUri st u
    let t? ← textOf st cache u path
    return { path, range := rangeIn t? r, selection := rangeIn t? sel }

/-! ### The requests -/

/-- The markdown of a hover answer: `MarkupContent`, a `MarkedString`, a plain string or an array
of them (joined). -/
def hoverMarkdown (c : Json) : String :=
  match c with
  | .str s => s
  | .arr xs => "\n\n".intercalate (xs.attach.map fun ⟨x, _⟩ => hoverMarkdown x).toList
  | x => match x.getObjValAs? String "value", x.getObjValAs? String "language" with
    | .ok v, .ok lang => s!"```{lang}\n{v}\n```"
    | .ok v, _ => v
    | _, _ => ""

/-- A `textDocument/hover` answer in `text` (signature and docstring split as the embedded engine
splits them); `none` for `null` or an empty hover. -/
def hoverOfJson (text : FileMap) (pos : Pos) (j : Json) : Option HoverInfo := do
  let c ← (j.getObjVal? "contents").toOption
  let md := hoverMarkdown c
  if md.trimAscii.isEmpty then none
  let (signature, doc) := Embedded.splitHover md
  let range := match j.getObjValAs? Lsp.Range "range" with
    | .ok r => Range.ofLsp text r
    | .error _ => ⟨pos, pos⟩
  return { signature, doc, range }

/-- `Engine.hoverAt`: `textDocument/hover`. -/
def hoverAt (st : State) (pos : Pos) : IO (Option HoverInfo) := do
  let some (j, d) ← askWith st "Hover" "textDocument/hover" (docPosParams · pos) | return none
  return hoverOfJson d.text pos j

/-- `Engine.definitionAt`: `textDocument/definition`. -/
def definitionAt (st : State) (pos : Pos) : IO (Array Location) := do
  let some j ← ask st "Go to Definition" "textDocument/definition" (docPosParams · pos)
    | return #[]
  locationsOf st j

/-- `textDocument/references` with the declaration: every use the server knows (its index of
the built modules and the open documents). -/
def allReferences (st : State) (pos : Pos) : IO (Array Location) := do
  let some j ← ask st "Find All References" "textDocument/references" (fun d =>
      json% {textDocument: {uri: $(d.uri)}, position: $(pos.toLsp d.text),
             context: {includeDeclaration: true}})
    | return #[]
  locationsOf st j

/-- The ranges of `locs` in the document at `path`, sorted, without repeats. -/
def rangesIn (path : System.FilePath) (locs : Array Location) : Array Range := Id.run do
  let rs := (locs.filter (·.path == path)).map (·.range)
  let sorted := rs.qsort fun a b => compare a b == .lt
  let mut out : Array Range := #[]
  for r in sorted do
    unless out.contains r do out := out.push r
  return out

/-- `Engine.referencesAt`: this document's references (`allReferences` in it). -/
def referencesAt (st : State) (pos : Pos) : IO (Array Range) := do
  let some d ← currentDoc? st | return #[]
  return rangesIn d.path (← allReferences st pos)

/-- `Engine.projectReferencesAt`: every use in every file (`allReferences`). -/
def projectReferencesAt (st : State) (pos : Pos) : IO (Option (Array Location)) := do
  return some (← allReferences st pos)

/-- The declarations of a `workspace/symbol` answer (`SymbolInformation`s, or `WorkspaceSymbol`s
with a full location) as (name, URI, start of the name's range). -/
def rawSymbols (j : Json) : Array (String × String × Lsp.Position) :=
  match j with
  | .arr xs => xs.filterMap fun x => do
    let name ← (x.getObjValAs? String "name").toOption
    let loc ← (x.getObjVal? "location").toOption
    let uri ← (loc.getObjValAs? String "uri").toOption
    let r ← (loc.getObjValAs? Lsp.Range "range").toOption
    return (name, uri, r.start)
  | _ => #[]

/-- `Engine.workspaceSymbols`: `workspace/symbol`, in the server's order (Lean's server: best
score first, at most 1,000). A server that lacks it switches Go to Symbol in Workspace off, as
`ask` does for a request about the document; no answer (the deadline, an error) is an empty
list. -/
def workspaceSymbols (st : State) (query : String) : IO (Option (Array WorkspaceSymbol)) := do
  let feature := "Go to Symbol in Workspace"
  let method := "workspace/symbol"
  if (← st.off.get).contains method then
    throw (Limits.unavailable (lacksMessage st feature method))
  match ← External.call st method (json% {query: $query}) st.cfg.goalTimeoutMs with
  | .ok j =>
    let paths ← IO.mkRef ({} : Std.HashMap String System.FilePath)
    let out ← (rawSymbols j).mapM fun (name, uri, p) => do
      let path ← match (← paths.get)[uri]? with
        | some q => pure q
        | none => do
          let q ← pathOfUri st uri
          paths.modify (·.insert uri q)
          pure q
      return ({ name, path, line := p.line, character := p.character } : WorkspaceSymbol)
    return some out
  | .error code _ =>
    if code == methodNotFound then
      switchOff st feature method
      throw (Limits.unavailable (lacksMessage st feature method))
    return some #[]
  | .timeout | .failed _ => return some #[]

/-- Whether the LSP range `r` lies in the text `raw` (lines split at `\n`): its start is not after
its end, each end is on a line of the text at a UTF-16 column within that line, or just past the
last line at column 0. A server's position outside the text is refused, never clamped onto it. -/
def lspRangeIn (raw : String) (r : Lsp.Range) : Bool :=
  let lines := (raw.splitOn "\n").toArray
  let posOk (p : Lsp.Position) : Bool :=
    match lines[p.line]? with
    | some l => p.character ≤ l.utf16Length
    | none => p.line == lines.size && p.character == 0
  posOk r.start && posOk r.end && !(r.end < r.start)

/-- Whether a completion item's edit range `r` may be applied for a request at `lp` in the text
`raw`: in the text (`lspRangeIn`), on one line, holding the position. -/
def completionEditFits (raw : String) (lp : Lsp.Position) (r : Lsp.Range) : Bool :=
  lspRangeIn raw r && r.start.line == r.end.line && r.start.line == lp.line &&
    r.start.character ≤ lp.character && lp.character ≤ r.end.character

/-- One completion item of the server's answer, as the embedded engine's ranking and kinds read
it (`data?` dropped: the raw item is kept for `completionItem/resolve`), and its edit: the range
it replaces and the text it inserts (`InsertReplaceEdit` or a plain `TextEdit`). -/
def completionItemOf? (x : Json) :
    Option (Lsp.ResolvableCompletionItem × Option (Lsp.Range × String)) := do
  let label ← (x.getObjValAs? String "label").toOption
  let kind? := (x.getObjValAs? CompletionItemKind "kind").toOption
  let documentation? := (x.getObjValAs? MarkupContent "documentation").toOption.orElse fun _ =>
    (x.getObjValAs? String "documentation").toOption.map fun v => { kind := .plaintext, value := v }
  let sortText? := (x.getObjValAs? String "sortText").toOption
  let detail? := (x.getObjValAs? String "detail").toOption
  let edit? := (x.getObjVal? "textEdit").toOption.bind fun e => do
    let t ← (e.getObjValAs? String "newText").toOption
    let r ← (e.getObjValAs? Lsp.Range "replace").toOption.orElse fun _ =>
      (e.getObjValAs? Lsp.Range "range").toOption
    return (r, t)
  return ({ label, kind?, documentation?, sortText?, detail? }, edit?)

/-- The items of a completion answer (`CompletionList` or a plain array) and `isIncomplete`. -/
def completionItemsOf (j : Json) : Array Json × Bool :=
  match j with
  | .arr xs => (xs, false)
  | x => ((x.getObjValAs? (Array Json) "items").toOption.getD #[],
          (x.getObjValAs? Bool "isIncomplete").toOption.getD false)

/-- `Engine.completionsAt`: `textDocument/completion`, ranked as the embedded engine ranks
(`Embedded.sortCompletions`), truncated to `maxItems`; the first `resolveTop` that carry `data`
get their type from `completionItem/resolve`. An item without an edit, or whose edit is not one
line of the text holding `pos`, replaces the identifier component around `pos`. -/
def completionsAt (st : State) (pos : Pos) (maxItems resolveTop : Nat) :
    IO (Option Completions) := do
  let some (j, d) ← askWith st "Completion" "textDocument/completion" (docPosParams · pos)
    | return none
  let (raw, isIncomplete) := completionItemsOf j
  let (fallback, typed) := Embedded.identComponentAt d.text pos
  let parsed := raw.filterMap fun x => (completionItemOf? x).map fun (i, e) => (i, e, x)
  -- rank by the parsed item, keep the raw one with it (its `data` resolves it)
  let ranked := Embedded.sortCompletions typed (parsed.map (·.1))
  let byLabel : Std.HashMap String (Array (Option (Lsp.Range × String) × Json)) :=
    parsed.foldl (init := {}) fun m (i, e, x) => m.alter i.label fun
      | some a => some (a.push (e, x))
      | none => some #[(e, x)]
  let mut seen : Std.HashMap String Nat := {}
  let mut items : Array CompletionItem := #[]
  let deadline := (← IO.monoMsNow) + st.cfg.goalTimeoutMs
  for i in ranked.extract 0 maxItems do
    let k := seen.getD i.label 0
    seen := seen.insert i.label (k + 1)
    let (e?, x) := ((byLabel[i.label]?.getD #[])[k]?).getD (none, .null)
    let mut detail? := if items.size < resolveTop then i.detail? else none
    let left := deadline - min deadline (← IO.monoMsNow)
    if items.size < resolveTop && detail?.isNone && (x.getObjVal? "data").isOk && left > 0 then
      if let some r ← askExtra st "completionItem/resolve" x left then
        detail? := (r.getObjValAs? String "detail").toOption
    -- the server's edit only when it is one line that holds the position (else the identifier
    -- around it is replaced, as for an item without an edit)
    let lp := pos.toLsp d.text
    let (replace?, insertText?) := match e? with
      | some (r, t) =>
        if completionEditFits d.raw lp r then
          (some (Range.ofLsp d.text r), if t != i.label then some t else none)
        else (some fallback, if t != i.label then some t else none)
      | none => (some fallback, none)
    items := items.push { label := i.label, kind := Embedded.completionKindOf i, detail?,
                          insertText?, replace?, sortText? := i.sortText? }
  return some { items, isIncomplete }

/-- The edits of a `WorkspaceEdit` for the document `uri` (both `changes` and `documentChanges`,
an edit listed in both taken once), in `text` (`raw` the same text as a string), sorted descending
(apply in order); `none` when an edit lies outside the text (`lspRangeIn`) or two edits overlap
(`Embedded.sortEditsDesc`): such an answer is not applied in part. -/
def editsFor (uri : String) (text : FileMap) (raw : String) (we : Lsp.WorkspaceEdit) :
    Option (Array TextEdit) := do
  let fromChanges : Array Lsp.TextEdit := match we.changes? with
    | some m => m.toList.foldl (init := #[]) fun acc (u, es) =>
      let es : Array Lsp.TextEdit := es
      if u == uri then acc ++ es else acc
    | none => #[]
  let fromDocs : Array Lsp.TextEdit := (we.documentChanges?.getD #[]).foldl
    (fun acc dc => match dc with
      | .edit te =>
        let es : Array Lsp.TextEdit := te.edits
        if te.textDocument.uri == uri then acc ++ es else acc
      | _ => acc) #[]
  let all := (fromChanges ++ fromDocs).foldl (init := #[]) fun (acc : Array Lsp.TextEdit) e =>
    if acc.any (fun x => x.range == e.range && x.newText == e.newText) then acc else acc.push e
  guard (all.all fun e => lspRangeIn raw e.range)
  let (es, overlap) := Embedded.sortEditsDesc (all.map fun (e : Lsp.TextEdit) =>
    { range := Range.ofLsp text e.range, newText := e.newText })
  guard !overlap
  return es

/-- `Engine.renameAt`: `textDocument/rename`, this document's edits (the editor renames in the
open file and counts the other files that still name it). `none` when `newName` is not one
identifier component, the identifier is defined in another file (as the embedded engine), the
server renames nothing, the answer is for a version that is no longer the current one, or its
edits do not fit the text they were computed for (`editsFor`). -/
def renameAt (st : State) (pos : Pos) (newName : String) : IO (Option (Array TextEdit)) := do
  unless Embedded.isIdentComponent newName do return none
  let some d ← currentDoc? st | return none
  if let some l := (← definitionAt st pos)[0]? then
    if l.path != d.path then return none
  let some (j, d) ← askWith st "Rename" "textDocument/rename" (fun d =>
      json% {textDocument: {uri: $(d.uri)}, position: $(pos.toLsp d.text), newName: $newName})
    | return none
  -- edits are positions in the version they were computed for: a newer text gets none
  unless (← currentDoc? st).any (·.version == d.version) do return none
  let .ok (we : Lsp.WorkspaceEdit) := fromJson? j | return none
  let some es := editsFor d.uri d.text d.raw we | return none
  return if es.isEmpty then none else some es

/-- The diagnostics the server published for `d` that meet `range` (the code action request's
context, as VS Code sends it). -/
def diagnosticsIn (d : DocInfo) (range : Lsp.Range) : Array Lsp.Diagnostic :=
  let meets (r : Lsp.Range) := !(r.end < range.start) && !(range.end < r.start)
  match d.diagParams with
  | some (_, p) => p.diagnostics.filter (meets ·.range)
  | none => #[]

/-- `Engine.codeActionsAt`: `textDocument/codeAction` over `range` with the diagnostics there;
lazy actions (no edit, with `data`) resolved by `codeAction/resolve`; each normalised to this
document's edits as the embedded engine normalises them (`Embedded.normalise`). -/
def codeActionsAt (st : State) (range : Range) : IO (Array CodeAction) := do
  let some d ← currentDoc? st | return #[]
  let lr : Lsp.Range := ⟨range.start.toLsp d.text, range.stop.toLsp d.text⟩
  let some j ← ask st "Code actions" "textDocument/codeAction" (fun d =>
      json% {textDocument: {uri: $(d.uri)}, range: $(lr),
             context: {diagnostics: $(diagnosticsIn d lr)}})
    | return #[]
  let some xs := j.getArr?.toOption | return #[]
  let mut out := #[]
  let deadline := (← IO.monoMsNow) + st.cfg.goalTimeoutMs
  for x in xs do
    -- a `Command` alone (no `title` + `edit` shape) has nothing to apply
    let x ← if !(x.getObjVal? "edit").isOk && (x.getObjVal? "data").isOk then do
        let left := deadline - min deadline (← IO.monoMsNow)
        pure ((← if left > 0 then askExtra st "codeAction/resolve" x left else pure none).getD x)
      else pure x
    if let .ok (ca : Lsp.CodeAction) := fromJson? x then
      out := out.push (Embedded.normalise d.uri d.text ca)
  return out

/-- The server's semantic token types, in its legend's order (from `initialize`); Lean 4.36's own
list when the server sent none. -/
def tokenLegend (st : State) : IO (Array String) := do
  let caps ← st.caps.get
  let types := (caps.getObjVal? "semanticTokensProvider").toOption.bind fun p =>
    ((p.getObjVal? "legend").toOption.bind fun l => (l.getObjValAs? (Array String) "tokenTypes")
      |>.toOption)
  return types.getD SemanticTokenType.names

/-- Token data re-numbered from the server's `legend` to Lean 4.36's type list (what
`Embedded.decodeTokens` reads); a type 4.36 does not have becomes one past its list (`other`). -/
def remapTypes (legend : Array String) (data : Array Nat) : Array Nat := Id.run do
  let names := SemanticTokenType.names
  let idx := legend.map fun t => (names.idxOf? t).getD names.size
  let mut out := data
  for i in [3:data.size:5] do
    out := out.set! i (idx[data[i]!]?.getD names.size)
  return out

/-- `Engine.semanticTokens`: `textDocument/semanticTokens/full` once the document is checked
(Lean's server answers it for the whole file only), decoded with the server's legend. -/
def semanticTokens (st : State) : IO (Option Tokens) := do
  let some d0 ← currentDoc? st | return none
  if d0.busy then return none
  let some (j, d) ← askWith st "Semantic highlighting" "textDocument/semanticTokens/full"
      (fun d => json% {textDocument: {uri: $(d.uri)}})
    | return none
  let some data := (j.getObjValAs? (Array Nat) "data").toOption | return none
  let tokens := Embedded.decodeTokens d.text (remapTypes (← tokenLegend st) data)
  return some { tokens, version := d.version, coveredThroughLine := d.text.positions.size,
                complete := true }

/-- `eng` (the external engine over `st`) with the requests of this module, and the features
only IDEiL's own engine has answering `Limits.needsOwnEngine`. -/
def extend (st : State) (eng : Engine) : Engine :=
  let own {α : Type} (feature : String) : IO α := throw (Limits.unavailable
    (Limits.needsOwnEngine feature st.cfg.toolchain))
  { eng with
    hoverAt := hoverAt st
    definitionAt := definitionAt st
    referencesAt := referencesAt st
    projectReferencesAt := projectReferencesAt st
    workspaceSymbols := workspaceSymbols st
    completionsAt := fun pos maxItems resolveTop => completionsAt st pos maxItems resolveTop
    renameAt := renameAt st
    codeActionsAt := codeActionsAt st
    semanticTokens := semanticTokens st
    auditDecls := own "Comparator: Audit"
    hoverGoalTerm := fun _ _ _ _ _ _ => own "Hover in the goals"
    evalScratch := fun _ =>
      throw (Limits.unavailable (Limits.needsBeam "The scratchpad" st.cfg.toolchain)) }

end Ideil.Engine.External.Nav
