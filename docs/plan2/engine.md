# Round 2 design: embedded-engine feature surface and the Lean lexer

Reference for packages WP-E1, WP-E2, WP-E3 and WP-L1 of `docs/PLAN-2.md`. Written by the planning
agent on 2026-10-25 from the tree at `081dde5`. Scope: embedded only; `Ideil/Engine/External.lean` is
untouched (every new `Engine` field has a default); UI packages consume the types in section 1 verbatim.
`$TC` = `~/.elan/toolchains/leanprover--lean4---v4.35.0/src/lean/Lean`.

## 0. Facts verified in the toolchain and the repo that shape the design

| Fact | Where | Consequence |
|---|---|---|
| `RequestContext` in 4.35 = `{rpcSessions : Std.TreeMap UInt64 (IO.Ref RpcSession), doc : EditableDocument, hLog : IO.FS.Stream, initParams : Lsp.InitializeParams, cancelTk : RequestCancellationToken, serverRequestEmitter}` | `$TC/Server/Requests.lean:82-88` | Constructible in-process; `RequestM.runInIO (ctx) : IO α` exists (line 124). |
| `EditableDocumentCore.cmdSnaps` has a default `mkCmdSnaps initSnap` (an `AsyncList` lazily bound onto the snapshot tasks) | `$TC/Server/FileWorker/Utils.lean:68-76` | The existing `toEditableDocument` (`Ideil/Engine/Embedded.lean:217`) already gets a working `cmdSnaps`; handlers that call `doc.cmdSnaps.waitFind?/getFinishedPrefix/waitAll` work unchanged. |
| `findGoalsAt?` waits via `Task.bind (sync := true)` on the command's elab task; handlers only ever see finished snapshots because they go through `Task` results | `RequestHandling.lean:146-180` | Thread safety is by construction: the tree is immutable, every "see the snapshot" step is a task wait. Our timeout (`waitTimeout`) bounds the wait. Same for `withWaitFindSnap` (hover/def), `getFinishedPrefix` (highlight, semantic tokens), `findCmdDataAtPos` (completion). |
| `documentUriFromModule?` resolves module → file via `getSrcSearchPath` = `LEAN_SRC_PATH` ++ `IO.appDir/../src/lean/{lake,}` | `$TC/Server/Utils.lean:186`, `$TC/Util/Path.lean:137-143` | For `ideil`, `IO.appDir` = `.lake/build/bin`, so the sysroot half is dead; `lake env printenv LEAN_SRC_PATH` prints only package dirs. **`locationLinksFromDecl` returns `#[]` when the URI cannot be resolved (`GoTo.lean:98`)**, so `handleDefinition` would silently lose every Init/Lean/Std target. We do decl → (module, ranges) → path ourselves (2.3). |
| Semantic tokens Lean emits: `keyword`, `variable`, `property`, `function`, `leanSorryLike` (`sorry`/`admit`/`stop`/`#exit`), plus Verso doc tokens only inside Verso doc comments | `SemanticHighlighting.lean:36-41, 466-513` | Comments, strings, numbers, attributes, `#commands` need our lexer (section 3). |
| `goalToInteractive` lays out each hypothesis/goal with `ppExprTagged` → `prettyTagged fmt` at `Std.Format.defWidth` (120); `InteractiveGoal.pretty` just `stripTags` | `Widget/InteractiveCode.lean:83-99`, `Widget/InteractiveGoal.lean:76-104` | To honour a width we print from `Format` (`Meta.ppExpr` → `Format.pretty width`), i.e. clone the 50-line loop of `goalToInteractive`. |
| `handleCompletion` returns the structured `ResolvableCompletionList`; `compressFast` is only the wire serializer | `RequestHandling.lean:44-53, 502-507` | In-process we never see the compressed form. `initParams.capabilities` only matters for `insertReplaceSupport` (`CompletionCollectors.lean:527`), which decides whether items carry `textEdit?`. |
| `handleDocumentSymbol` uses `cmdSnaps.waitAll`; its worker `handleDocumentSymbol.toDocumentSymbols text stxs #[] []` is a public `where`-function in `RequestM` | `RequestHandling.lean:316-374` | Call the worker on the finished prefix instead of waiting for the whole file. |
| `findModuleRefs text trees` + `toLspModuleRefs` + `refs.findAt pos (includeStop := true)` give definition + usage ranges in-file | `References.lean:391`, `RequestHandling.lean:268-279` | referencesAt/renameAt are in-file only; rename of imported constants returns `none`. |
| Engine test goals expectations come from `.pretty` | `tests/engine/fixtures/*.goals.*.expected` | Keep `goalsAt`/`Goals` untouched; add new functions and new `.expected` files. |

## 1. `Engine` interface additions (`Ideil/Engine/Types.lean`)

All new data types live in Types.lean (the UI converts them to UI types in `EngineBridge`, like
`convertDiag` today, so `Ideil/UI/State.lean` stays free of `Lean.*` imports). Positions are the existing
`Pos` (0-based line, 0-based codepoint column) and `Range`.

```lean
/-- Hover at a position: what the language server shows (signature and docstring). -/
structure HoverInfo where
  /-- Lean-code part (type signature / term type), plain text, lines already laid
  out by Lean at 120 columns; may be empty when only a docstring exists. -/
  signature : String
  /-- Docstring (markdown source as written; UI decides how to render). -/
  doc : String
  /-- Source range of the hovered syntax. -/
  range : Range
  deriving BEq, Repr, Inhabited

structure Location where
  path : System.FilePath
  /-- Whole declaration. -/
  range : Range
  /-- The name itself (what the cursor should land on). -/
  selection : Range
  /-- `none` for the current file and for binders. -/
  module? : Option Name := none
  /-- Produced by the elaborator/parser fallback (`locationLinksDefault`), not by the term. -/
  isFallback : Bool := false
  deriving BEq, Repr, Inhabited

inductive CompletionKind where
  | keyword | function | variable | field | namespace | type | tactic | other
  deriving BEq, Repr, Inhabited

structure CompletionItem where
  label : String
  kind : CompletionKind
  /-- Type signature; filled only for the first `resolveTop` items. -/
  detail? : Option String := none
  /-- Text to insert when it differs from `label`. -/
  insertText? : Option String := none
  /-- Range of the partial identifier this item replaces (from Lean's `textEdit?`). -/
  replace? : Option Range := none
  sortText? : Option String := none
  deriving BEq, Repr, Inhabited

structure Completions where
  items : Array CompletionItem   -- already sorted (sortText?, then label), truncated to `maxItems`
  isIncomplete : Bool
  deriving BEq, Repr, Inhabited

inductive TokenKind where
  | keyword | variable | property | function | sorryLike | other
  deriving BEq, Repr, Inhabited

/-- One semantic token; `col`/`len` in codepoints, never spanning a newline. -/
structure Token where
  line : Nat
  col : Nat
  len : Nat
  kind : TokenKind
  deriving BEq, Repr, Inhabited

structure Tokens where
  /-- Sorted by (line, col), non-overlapping. -/
  tokens : Array Token
  /-- Document version the tokens describe. -/
  version : Nat
  /-- Tokens cover the file up to (excluding) this line; later lines are not elaborated yet. -/
  coveredThroughLine : Nat
  complete : Bool
  deriving BEq, Repr, Inhabited

inductive SymbolKind where
  | namespace | section | declaration
  deriving BEq, Repr, Inhabited

/-- Outline entry, preorder with nesting depth (flat; the UI draws an indented list). -/
structure Symbol where
  name : String
  kind : SymbolKind
  range : Range
  selection : Range
  depth : Nat
  deriving BEq, Repr, Inhabited

structure Hyp where
  names : Array String
  type : String          -- laid out at the requested width
  value? : Option String := none
  isInstance : Bool := false
  isInserted : Bool := false   -- not in the previous tactic state
  isRemoved : Bool := false    -- gone in the next tactic state
  deriving BEq, Repr, Inhabited

structure Goal where
  userName? : Option String := none   -- `case foo`
  hyps : Array Hyp
  type : String
  goalPrefix : String := "⊢ "          -- `∣ ` for conv goals
  isInserted : Bool := false
  isRemoved : Bool := false
  deriving BEq, Repr, Inhabited

structure StructuredGoals where
  goals : Array Goal
  isTermGoal : Bool := false
  /-- For term goals: the term's range (the infoview highlights it). -/
  termRange? : Option Range := none
  deriving BEq, Repr, Inhabited

/-- One text replacement; non-overlapping, sorted by range. -/
structure TextEdit where
  range : Range
  newText : String
  deriving BEq, Repr, Inhabited
```

New `Engine` fields (all after `elabResult`, all with defaults, so `External.create` needs no edit):

```lean
  /-- Embedded only. Signature/doc under the cursor; `none` for nothing there, timeout, or
  an engine without the feature. Blocks ≤ the goal timeout. -/
  hoverAt : Pos → IO (Option HoverInfo) := fun _ => pure none
  /-- Embedded only. Definition targets; `#[]` when unknown. Toolchain/Mathlib/package
  targets are resolved to source files via `Ideil.Project.SrcPath` (not Lean's
  `documentUriFromModule?`, which cannot see the sysroot from this binary). -/
  definitionAt : Pos → IO (Array Location) := fun _ => pure #[]
  /-- Embedded only. `maxItems` after sorting; the first `resolveTop` get `detail?`. -/
  completionsAt : Pos → (maxItems : Nat := 200) → (resolveTop : Nat := 20) → IO (Option Completions)
    := fun _ _ _ => pure none
  /-- Embedded only. Semantic tokens of the finished prefix of the current version;
  non-blocking apart from the processor hand-off. -/
  semanticTokens : IO (Option Tokens) := pure none
  /-- Embedded only. Outline of the finished prefix. -/
  symbols : IO (Array Symbol) := pure #[]
  /-- Embedded only. Definition + usages of the identifier under the cursor, this file only. -/
  referencesAt : Pos → IO (Array Range) := fun _ => pure #[]
  /-- Embedded only. In-file rename edits; `none` when the identifier is not defined in this
  file (imported constant) or nothing is under the cursor. -/
  renameAt : Pos → (newName : String) → IO (Option (Array TextEdit)) := fun _ _ => pure none
  /-- Embedded only. Structured goals printed at `width`; same lookup as `goalsAt`. -/
  goalsStructuredAt : Pos → (width : Nat := 120) → IO (Option StructuredGoals) := fun _ _ => pure none
```

`goalsAt : Pos → IO (Option Goals)` and `Goals` stay exactly as they are.

**Messages at cursor**: no engine addition. `EngineBridge` already holds `loc.lastDiags` with full
ranges; the infoview filters `d.range.start.line ≤ cursor.line ≤ d.range.stop.line`.

Threading contract amendment in the module docstring: *query* fields (`goalsAt`, the new ones) may be
called concurrently from several background tasks; *mutations* (`openDoc`, `update`, `restart`,
`shutdown`) remain single-threaded. True for Embedded because the snapshot tree is immutable,
`toEditableDocument` makes a fresh mutex per call, `ci.runMetaM` creates fresh Meta state, and the only
shared writes are `IO.Ref` sets.

## 2. Implementation in Embedded

Split: `Ideil/Engine/Embedded.lean` (unchanged core + wiring of the record), new
`Ideil/Engine/Embedded/Requests.lean` (context, running, cancellation, hover, completion, tokens,
symbols, refs/rename), `Ideil/Engine/Embedded/Goals.lean` (structured goals),
`Ideil/Engine/Embedded/GoTo.lean` (definition), `Ideil/Project/SrcPath.lean` (module → source file).
`Ideil.lean` gets the imports.

### 2.1 Request plumbing (`Requests.lean`)

```lean
structure Inflight where tokens : Array (Nat × RequestCancellationToken) := #[]   -- id, token
-- add to Embedded.State:  inflight : IO.Ref Inflight, nextReq : IO.Ref Nat

def mkRequestContext (d : DocState) : IO (RequestContext × RequestCancellationToken) := do
  let doc ← toEditableDocument d
  let cancelTk ← RequestCancellationToken.new
  let rc : RequestContext := {
    rpcSessions := ∅
    doc
    hLog := ← IO.getStderr          -- the TUI already redirects stderr to the log file
    initParams := { capabilities := completionCaps }   -- see 2.4
    cancelTk
    serverRequestEmitter := fun _ _ =>
      return .pure (.failure .internalError "ideil: server requests not supported") }
  return (rc, cancelTk)

/-- Wait for the processor hand-off, run `act`, wait for its task with a timeout; a timeout or
an edit cancels the request. Returns `none` on timeout/error/stale document. -/
def runRequest (st : State) (act : RequestM (RequestTask α)) (timeoutMs : Nat) : IO (Option α) := do
  let _ ← waitTimeout (← st.lastRun.get) timeoutMs      -- same as goalsAt today
  let some d ← st.doc.get | return none
  let (rc, tk) ← mkRequestContext d
  let id ← st.nextReq.modifyGet fun n => (n, n + 1)
  st.inflight.modify fun i => { tokens := i.tokens.push (id, tk) }
  try
    let task ← match ← (act.run rc).toBaseIO with
      | .ok t => pure t | .error e => st.lastError.set (some s!"request: {e.message}"); return none
    match ← waitTimeout task.task timeoutMs with
    | some (.ok v) => if (← st.doc.get).any (·.gen == d.gen) then return some v else return none
    | some (.error e) => (if e.code != .requestCancelled then st.lastError.set (some e.message)); return none
    | none => tk.cancelByCancelRequest; return none
  finally
    st.inflight.modify fun i => { tokens := i.tokens.filter (·.1 != id) }
```

`startRun` adds, right after `st.report.set { gen, done := false }`: `for (_, tk) in (←
st.inflight.get).tokens do tk.cancelByEdit`. Handlers call `RequestM.checkCancelled` between steps, so a
superseded request ends with `requestCancelled` instead of burning CPU. The `gen` check after the wait
covers the case where the answer belongs to an older `DocState`; the bridge additionally drops answers
whose `(cursor, opEpoch)` key moved, exactly like `startGoals` (`Ideil/UI/EngineBridge.lean:361-370,
493-503`).

Non-task handlers (`computeSemanticTokens`, `toDocumentSymbols`) are run with `RequestM.runInIO rc`,
wrapped in `IO.asTask` so the same `waitTimeout` applies.

### 2.2 `hoverAt`

Use `FileWorker.handleHover { textDocument := ⟨d.dmeta.uri⟩, position := pos.toLsp text }` through
`runRequest`. Convert `Hover`: `contents.value` is markdown of the form ```` ```lean\n<sig>\n```\n***\n<doc> ````
(or just the doc). Split: the first fenced block → `signature` (fence lines removed), text after the
first `***` → `doc`; `range? → Range.ofLsp`. Width: Lean formats the signature at 120 columns; the UI
wraps with the existing `wrapLine` (`Ideil/UI/View.lean:148`).

### 2.3 `definitionAt` (`GoTo.lean` + `Ideil/Project/SrcPath.lean`)

Own dispatch (mirrors `Lean.Server.locationLinksOfInfo`, but produces `(declName?, module?, ranges)` and
never drops a target because of URI resolution):

1. Snapshot: `cmdSnaps.waitFind? (·.endPos ≥ hoverPos)` as `handleDefinition` does;
   `snap.infoTree.hoverableInfoAtM? (m := IO) hoverPos (includeStop := true) (filter := …)` with the
   same instance-projection filter (copy the 8 lines from `RequestHandling.lean:132-139`;
   `isInstanceProjectionInfoFor` is public in `GoTo.lean`).
2. Inside `ictx.ctx.runMetaM ictx.info.lctx`:
   - `.ofTermInfo ti`: `GoToKind.definition.determineTargetExprs ti` → for `Expr.const n` → decl `n`;
     `Expr.fvar id` → binder: `infoTree.findInfo? (isBinder && expr == .fvar id)` → `Location` in the
     current file; otherwise instance projection: `locationLinksFromInstanceProjection.extractInstances`
     (public `where`-function) + the projection name.
   - `.ofFieldInfo fi` → `fi.projName`; `.ofOptionInfo oi` → `oi.declName`; `.ofDocElabInfo dei` →
     `dei.name`; `.ofDelabTermInfo dti` with `location? = some loc` → `(loc.module, loc.range)` directly;
     `.ofCommandInfo` for `import M` → the module file, range 0:0.
   - Fallback (`locationLinksDefault`): elaborator/parser decl names with `isFallback := true`.
3. For each decl name `n`: `findModuleOf? n` (`$TC/MonadEnv.lean:192`; `none` = current file) and
   `findDeclarationRanges? n` (`$TC/DeclarationRange.lean:41`). `DeclarationRange.pos : Lean.Position`
   is 1-based line / codepoint column → `Pos ⟨pos.line - 1, pos.column⟩` (do not use `charUtf16`).
4. Module → path via `Ideil.Project.SrcPath.resolve? (roots : Array FilePath) (mod : Name) : IO (Option
   FilePath)` with roots, in this order:
   1. `LEAN_SRC_PATH` entries from the environment (if the user set it);
   2. the workspace's `lake env printenv LEAN_SRC_PATH` (add it to `Ideil.Project.SetupResult` as
      `srcPath : Array FilePath`, fetched next to `printenvPath` in `Ideil/Project/Setup.lean:88-95`,
      cached by the same stamp; it already lists dependency source dirs);
   3. fallback when Lake fails: `ws.root` and every directory under `ws.root/.lake/packages/*`;
   4. `(← Lean.findSysroot) / "src" / "lean" / "lake"` then `(← Lean.findSysroot) / "src" / "lean"`.
      Verified present: `~/.elan/toolchains/leanprover--lean4---v4.35.0/src/lean/Init`.
   Lookup = `System.SearchPath.findModuleWithExt roots "lean" mod`. Never use `IO.appDir` here.
5. `Location.path` for the current file = `d.path`; `module? := none`.

`Embedded.create` gains `(srcRoots : Array FilePath := #[])`, filled by `Project.createEmbedded`
(`Ideil/Project/Engines.lean:66-79`) from the new `SetupResult.srcPath` plus the fallbacks; the sysroot
roots are appended inside `SrcPath`.

### 2.4 `completionsAt`

`handleCompletion { textDocument, position }` via `runRequest`. Capabilities: set
`insertReplaceSupport? := some true` so items carry `textEdit? : InsertReplaceEdit {newText, insert,
replace}` → `replace? := Range.ofLsp text e.replace`, `insertText? := if newText != label then some
newText`. Confirm the nesting `ClientCapabilities.textDocument?.completion?.completionItem?.insertReplaceSupport?`
in `$TC/Data/Lsp/Capabilities.lean`. Sort by `sortText?`, then `label`; truncate to `maxItems`. Resolve:
for the first `resolveTop` items whose `data?` parses as `ResolvableCompletionItemData` with `id?` and
`cPos?`, call `handleCompletionItemResolve item` (same `rc`) and take `detail?`. Kind map from
`Lsp.CompletionItemKind`: keyword→keyword; function/method/constructor→function; variable→variable;
field/property→field; module/namespace→namespace; class/struct/interface/enum/typeParameter→type; else
other. Tactic completions arrive as `keyword` with a tactic doc in `documentation?`; map `kind? =
keyword ∧ documentation?.isSome` to `tactic`. `isIncomplete` passes through.

### 2.5 `semanticTokens`

```lean
let (snaps, _, complete) ← rc.doc.cmdSnaps.getFinishedPrefix     -- never blocks on elaboration
let st ← (FileWorker.computeSemanticTokens rc.doc 0 none snaps).runInIO rc
```
Decode `st.data` (groups of 5: deltaLine, deltaStart, length, type, modifiers; UTF-16 units): keep
`(line, char)` running totals, `start := Pos.ofLsp text ⟨line, char⟩`, `stop := Pos.ofLsp text ⟨line,
char + length⟩`, `len := stop.col - start.col`; kind by `SemanticTokenType.names[type]!`: `"keyword"`,
`"variable"`, `"property"`, `"function"`, `"leanSorryLike"`→`sorryLike`, else `other`.
`coveredThroughLine := (text.toPosition lastSnap.endPos).line - 1` (or 0 when `snaps` is empty),
`version := d.dmeta.version`, `complete`. The bridge asks once per idle transition and every
`progressiveAfterMs` while busy, single-flight keyed on `opEpoch`. `computeSemanticTokens doc beginPos
endPos? snaps` supports a range if a later profile shows cost.

### 2.6 `symbols`

`getFinishedPrefix` → `stxs := snaps.map (·.stx)` → `(FileWorker.handleDocumentSymbol.toDocumentSymbols
text stxs #[] []).runInIO rc` → flatten `Lsp.DocumentSymbol` preorder with depth; kind: `.namespace`
with name `"<section>"` → `section`, other `.namespace` → `namespace`, `.method` → `declaration`.

### 2.7 `referencesAt` / `renameAt`

`getFinishedPrefix` → `trees := snaps.map (·.infoTree)` → `(refs, _) ← (findModuleRefs text
trees).toLspModuleRefs` → `idents := refs.findAt lspPos (includeStop := true)`; for each `refs.get?
ident`: `definition?.range` + `usages.map (·.range)` → `Range.ofLsp`, dedupe, sort. `renameAt`: `none`
if no ident or `definition?.isNone` (imported constant); else for each range compute the current text
and replace **only the last dotted component** when it equals the component under the cursor; skip
ranges whose text does not end with that component. Return edits sorted descending. `newName` must be a
valid identifier component (reject spaces/dots: `none`).

### 2.8 `goalsStructuredAt` (`Goals.lean`)

Same lookup as today (`tacticGoals`/`termGoal` in `Embedded.lean:222-249`), but each `MVarId` goes
through a clone of `goalToInteractive`:

```lean
def goalToPlain (width : Nat) (before : Std.HashSet FVarId) (after : Std.HashSet FVarId)
    (mvarId : MVarId) : MetaM Goal :=
  Widget.withGoalCtx mvarId fun lctx mvarDecl => do
    -- identical loop to goalToInteractive (skip auxDecl/implDetail per pp options, bundle
    -- consecutive hyps with the same instantiated type, ldecl with value as its own bundle);
    -- per bundle: type := (← ppExpr type).pretty width, value? := (← ppExpr val).pretty width
    --   (honouring Meta.ppGoal.shouldShowLetValue as the original does),
    --   isInstance := (← isClass? type).isSome,
    --   isInserted := useAfter && fvarIds.all (!before.contains ·),
    --   isRemoved := !useAfter && fvarIds.all (!after.contains ·)
    -- type := (← ppExpr (← instantiateMVars mvarDecl.type)).pretty width
    -- userName? / goalPrefix := getGoalPrefix mvarDecl exactly as goalToInteractive
```
`before`/`after` = the union of local-context fvarIds of `ti.goalsBefore` / `ti.goalsAfter` (looked up in
`ti.mctxBefore`/`ti.mctxAfter`), and `Goal.isInserted := useAfter && mvarId ∉ goalsBefore`, `isRemoved
:= !useAfter && mvarId ∉ goalsAfter`. `width` defaults to 120 so that, for the `--goals-structured` test
fixtures, text matches `.pretty` modulo layout. Term goal: `isTermGoal := true`, `termRange? :=
Range.ofLsp (i.range?.toLspRange)`.

## 3. Lexer: `Ideil/Lang/Lex.lean` (namespace `Ideil.Lang.Lex`)

Pure, no `Lean.*` import (so `Ideil/UI/View.lean` and the GUI stub tests can use it, and it compiles
fast). Keyword source: **a static list**, not `Parser.getTokenTable env`: the view is pure and cannot
touch an environment; the token table contains every notation symbol; tests need determinism. Semantic
`keyword` tokens from the engine cover user-defined keywords later (overlay below).

```lean
inductive Kind where
  | text | comment | docComment | string | interp   -- `{…}` hole inside s!/m!/f! strings
  | char | number | keyword | hashCommand | attribute | sorry | ident | symbol
  | variable | property | function                   -- semantic overlay kinds
inductive State where
  | normal
  | blockComment (depth : Nat) (doc : Bool)
  | string (interp : Bool) (holeDepth : Nat)
  | rawString (hashes : Nat)
  | attribute (bracketDepth : Nat)        -- `@[` … `]` across lines
  deriving BEq, Repr, Inhabited
structure Span where start : Nat; stop : Nat; kind : Kind   -- codepoint columns, half-open
def scanLine (st : State) (line : String) : Array Span × State
```

Rules:
- `--` starts a line comment except inside string/char/raw string; `/-` opens a block comment (`/--`,
  `/-!` set `doc := true` for the outermost level), nested `/- -/` counts depth; `-/` closes one level.
- Strings: `"` with escapes `\"`, `\\`, `\n`, `\t`, `\x..`, `\u{...}`, and a trailing `\` + newline
  continues; literal newlines inside strings are legal in Lean 4, hence the carried state. `s!"`, `m!"`,
  `f!"`, `throwError m!"` etc.: an identifier immediately followed by `!"` sets `interp := true`; inside,
  `{` opens a hole (`holeDepth`), `}` closes it; `{{`/`}}` are escapes.
- Raw strings `r"…"`, `r#"…"#` (count hashes).
- Char literal: `'` starts a char only when the previous codepoint is not an identifier char (so `h'`,
  `x''` stay identifiers); content is one codepoint or an escape, then `'`.
- Numbers: decimal, `0x`, `0b`, `0o`, decimals `1.5`, exponent `e3`; a number must not be preceded by an
  identifier char (`x1` is an identifier).
- Identifiers: `isIdFirst`/`isIdRest` semantics (letters incl. Greek/subscripts, `_`, `?`, `!`, `'` as
  rest), `«…»` as one identifier, dotted names kept as one `ident` span per component.
- `#` + identifier at the start of a line (after indentation) → `hashCommand`; elsewhere `#` is a
  `symbol`.
- `@[` → `attribute` until the matching `]` (depth counter in state); the whole `@[simp, norm_cast]` is
  one `attribute` span.
- `sorry`, `admit`, `stop` → `sorry`.
- Static keyword list: commands `theorem lemma def abbrev instance structure class inductive coinductive
  axiom example opaque namespace section end open export universe variable import prelude set_option
  attribute deriving mutual where extends with macro macro_rules syntax notation infix infixl infixr
  prefix postfix elab elab_rules declare_syntax_cat initialize builtin_initialize private protected
  public noncomputable partial unsafe nonrec local scoped meta include omit`; terms `fun λ let have show
  from by do then else if match return for in unless break continue try catch finally at calc Type Sort
  Prop forall ∀ ∃ exists`; tactics are left to the semantic `keyword` token.

**Per-line cache**: `structure LexCache where starts : Array State` (state at the start of each line,
`starts.size = lines.size + 1`). `LexCache.rescan (c) (lines) (fromLine)`: rescan from `fromLine` and
stop at the first line whose newly computed end state equals the stored start state of the next line.
The reducer calls it for the edited line on every edit (lines inserted/deleted: splice `starts` first).
`View.drawEditorRow` then calls `scanLine starts[line] text` once per visible row: O(line).

**Overlay**: `def overlay (spans : Array Span) (toks : Array Token /- same line -/) : Array Span` — a
semantic token replaces the lexer kind on the covered range only when the lexer kind is `ident`,
`keyword`, `symbol`, or `text` (never `comment`/`string`/`char`/`number`); mapping keyword→keyword,
variable→`variable`, property→`property`, function→`function`, sorryLike→`sorry`. Stale-safety: the UI
stores `Tokens` with `version` and, per line, the line text it was computed against; at draw time a
line's tokens are used only if the stored text equals the current text, else the line is drawn
lexer-only until the next version arrives. Cheap line-shift heuristic: if `lines.size` differs by `k`
from the token version's line count and line `L-k` matches, use it.

## 4. The `#eval` guard

Decision (user, PLAN-2): new default `warn` (stay embedded, one message); `external` and `off` remain
explicit values. Message text for `warn`: `#eval runs inside the editor; a runaway #eval cannot be
stopped by Ctrl-R (IDEIL_EVAL_GUARD=external for the old behaviour)`. Rationale and costs: the
"embedded iff the interpreter can evaluate every `#eval`" idea needs the file elaborated to know what
each `#eval` is, which is the thing being avoided; QA1-06 stays true (an infinite `#eval` in-process is
unstoppable); QA1-01 stays true (interpreter deep recursion → abort; WP-08's crash path writes
`<file>.ideil-recover`). The structural fix is the supervised child-process embedded engine (NIGHT-REPORT
j.4), out of scope.

Changes (owned by WP-C in PLAN-2): move `guardEngine` (with `hasEval`, line-count guard, the three
modes) into `Ideil/UI/EngineBridge.lean` as `EngineBridge.guardEngine`, call it from both mains, delete
the GUI copy; usage strings say `default warn`. Tests: `tests/scenarios/QA1-01_embedded_stack_overflow_survives.txt`
sets `env IDEIL_EVAL_GUARD=external`; `tests/pty/test_crash.py` "both guards" assertions flip to the new
default; `test_engine_ui.py:84`, `test_kernel.py`, `test_interp.py` keep `IDEIL_EVAL_GUARD=off`.
Decision file `docs/decisions/WP2-C-eval-guard-default.md`.

## 5. Engine tests (`EngineMain.lean`, `tests/engine/run.sh`)

New modes (positions 1-based as today; `fmtPos`):

| Flag | Output (embedded) | External |
|---|---|---|
| `--hover L:C F` | `L:C-L:C` then signature lines, a `---` line, doc lines; or `none` | prints `unavailable`, exit 0 |
| `--def L:C F` | one line per target: `<path> L:C-L:C sel L:C-L:C [module] [fallback]`; paths with `$SYSROOT`, `$ROOT` (workspace root), `$DIR` (file dir) substituted | `unavailable` |
| `--complete L:C F [--top N]` | `incomplete=<bool>` then `label<TAB>kind<TAB>detail` for the first N (default 20) | `unavailable` |
| `--tokens F` | `L:C+len kind` per token, then `covered=<line> complete=<bool>` | `unavailable` |
| `--symbols F` | `<2*depth spaces>name kind L:C-L:C` | `unavailable` |
| `--refs L:C F`, `--rename L:C NEW F` | ranges / `L:C-L:C -> text` edits or `none` | `unavailable` |
| `--goals-structured L:C F [--width W]` | per goal: `case name` (if any), `[+]`/`[-]` markers, `names : type` or `names : type := value`, `[inst]` suffix, `⊢ type`; goals separated by `---`; `expected type:` header for term goals | `unavailable` |

`run.sh`: a new section after the goals loop that, for every `$fx/$b.<mode>.<tag>.expected`, runs
**embedded only** and `check`s against the expected (the external diff is skipped for these modes; one
explicit check that `--engine external --hover 1:1 ok.lean` prints `unavailable`). `--update`
regenerates them from embedded as today. Fixture: `tests/engine/fixtures/features.lean` (~40 lines:
`namespace`/`section` nesting, a `structure` with fields and an `instance`, a `theorem` using
`obtain`/`have`/`let` so hyps bundle and insert/remove, `Nat.add_comm` for a sysroot definition, a
`sorry`, `s!"{x}"`, a nested comment, `@[simp]`, `#check`); expected files for `hover`, `def` (one into
Init, one in-file, one binder), `complete` (prefix `Nat.su`), `tokens`, `symbols`, `refs`, `rename`,
`goals2`. Lakeproj: add `--def` on `Lakeproj/B.lean` expecting `$ROOT/Lakeproj/A.lean`.

Lexer tests go in `LeanTests/Unit.lean`: nested comment across three lines with carried state, string
with escapes and a newline, `s!"a{f x}b"` → interp span, `h'` ident vs `'a'` char, `0x1F`/`1.5e3`/`x1`,
`«a b»`, `#eval` at line start vs `#[1]`, `@[simp]` over two lines, convergence of `LexCache.rescan`.

## Work packages (WP-E1, WP-L1, WP-E2, WP-E3)

Common constraints: `source scripts/env.sh`; `lake build --wfail` clean; no C; Lean only; deviations →
`docs/decisions/`; status → `docs/status/WP2-xx.md`.

**WP-E1 — Request plumbing, hover, structured goals**
Goal: `Types.lean` additions (section 1, all of them), `Embedded/Requests.lean` (`mkRequestContext`,
`runRequest`, `Inflight` + cancel-on-edit in `startRun`), `hoverAt`, `Embedded/Goals.lean`
(`goalToPlain`, `goalsStructuredAt`, term goal), `ideil-engine --hover`, `--goals-structured`,
`--width`; `features.lean` fixture; `run.sh` embedded-only section; the "unavailable" path for external.
Files: `Ideil/Engine/Types.lean`, `Ideil/Engine/Embedded.lean`, `Ideil/Engine/Embedded/{Requests,Goals}.lean`,
`Ideil.lean`, `EngineMain.lean`, `tests/engine/run.sh`, `tests/engine/fixtures/features.*`.
Acceptance: `lake build --wfail && bash tests/engine/run.sh` (all old expected files unchanged, new
hover/goals2 files present) and `./.lake/build/bin/ideil-engine --engine external --hover 3:5
tests/engine/fixtures/ok.lean` prints `unavailable`.
Risks: `Std.TreeMap.empty` type ascription for `rpcSessions`; `ppGoal.shouldShowLetValue` visibility;
`withGoalCtx` is `public` (verified at `InteractiveGoal.lean:151`).

**WP-L1 — Lexer and cache (independent)**
Goal: `Ideil/Lang/Lex.lean` (`Kind`, `State`, `Span`, `scanLine`, static keywords, `LexCache`,
`overlay`), unit tests in `LeanTests/Unit.lean`, a 20-line `tests/fixtures/lex_sample.lean` used by a
test that lexes the whole file and checks the end state is `normal`. No View changes (P3 wires it).
Files: `Ideil/Lang/Lex.lean`, `Ideil.lean`, `LeanTests/Unit.lean`, `tests/fixtures/lex_sample.lean`.
Acceptance: `lake build --wfail && lake exe ideil-test` (0 failed), plus a timing check in the test:
lexing a 10k-line synthetic file < 200 ms.
Risks: `'` disambiguation, `«»`, interpolation holes with nested braces, unicode identifier classes
(copy `isLetterLike`/`isSubScriptAlnum` logic; do not import `Lean.Parser`).

**WP-E2 — Definition, references/rename, symbols (needs E1)**
Goal: `Ideil/Project/SrcPath.lean` (+ `SetupResult.srcPath` via `lake env printenv LEAN_SRC_PATH`,
`.lake/packages/*` fallback, sysroot `src/lean/{lake,}`; `Embedded.create (srcRoots := …)`,
`createEmbedded` wiring), `Embedded/GoTo.lean` (`definitionAt` dispatch of 2.3), `referencesAt`,
`renameAt`, `symbols`; CLI `--def --refs --rename --symbols`; fixtures incl. lakeproj cross-module def.
Files: `Ideil/Project/{SrcPath,Setup,Engines}.lean`, `Ideil/Engine/Embedded/{GoTo,Requests}.lean`,
`Ideil/Engine/Embedded.lean`, `EngineMain.lean`, `tests/engine/run.sh`, fixtures.
Acceptance: `tests/engine/run.sh` green; `ideil-engine --def` on `Nat.add_comm` in `features.lean`
prints a `$SYSROOT/src/lean/Init/...` path that exists (the test greps for `Init/`); lakeproj `--def`
resolves to `$ROOT/Lakeproj/A.lean`.
Risks: `findDeclarationRanges?` for the decl under definition in its own command env;
`hoverableInfoAtM?` filter typing; `lake env` cost (cached with the setup-file stamp; only inside a
workspace).

**WP-E3 — Semantic tokens, completion (needs E1)**
Goal: `semanticTokens` (decode delta data, `coveredThroughLine`), `completionsAt` (caps with
`insertReplaceSupport`, sort/truncate, resolve top N), CLI `--tokens --complete [--top N]`, fixtures.
(The eval-guard default change is owned by WP-C in PLAN-2.)
Files: `Ideil/Engine/Embedded/Requests.lean`, `Ideil/Engine/Embedded.lean`, `EngineMain.lean`,
`tests/engine/*`.
Acceptance: `tests/engine/run.sh` green; `--tokens` on `features.lean` lists a `sorryLike` and a
`function` token; `--complete` lists `Nat.succ` within the top 20 with a `detail`.
Risks: capability field path for `insertReplaceSupport?`; Mathlib-sized completion lists (truncate
before resolving); `semanticTokens` data uses UTF-16 columns (use `Pos.ofLsp` for both ends, never
`length` directly).
