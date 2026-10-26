# Round 3 design: engine side (declaration status, tagged goals, code actions, supervised worker, audit)

Reference for packages E1a, E1b, E2a, E2b, E3, E4a, E4b of `docs/PLAN-3.md`. Written by the planning
agent on 2026-10-25 from the tree at `610d802` and the toolchain at
`~/.elan/toolchains/leanprover--lean4---v4.35.0/src/lean/Lean` (`$TC`). Additive to the round-2
contract: every new `Engine` field has a default; `goalsAt`/`Goals`/all existing `.expected` files stay
byte-identical. Where this document and PLAN-3 differ, PLAN-3 wins.

## 0. Facts verified in the toolchain and the repo

| Fact | Where | Consequence |
|---|---|---|
| `msgToInteractiveDiagnostic` maps only `Tactic.unsolvedGoals` and `goalsAccomplished` to `leanTags?`, `isUnusedVariableWarning`/`isDeprecationWarning` to `tags?`; `hasSorry` is not mapped to any LSP tag; `isSilent? := some true` for silent messages | `$TC/Widget/InteractiveDiagnostic.lean:249-263` | Read the tag from the `Lean.Message` (`m.data.hasTag (· == \`hasSorry)`) in `convertMessages` (`Ideil/Engine/Embedded.lean:81-88`) before `Diagnostic.ofLsp?`. |
| `logGoalsAccomplishedSnapshotTask` logs at `view.ref` = the whole declaration syntax, via `Core.logSnapshotTask` (a child snapshot of the command's tree); only checks `inServer` | `$TC/Elab/MutualDef.lean:1471-1510`, `$TC/Elab/DefView.lean:145-206` | `reportTree` already waits on it; range containment finds it. Fires for every `theorem` and Prop `example`. |
| `warnIfUsesSorry` warns only when `decl.hasSorry` (own expressions) | `$TC/AddDecl.lean:79-96` | `theorem b := ⟨a_with_sorry, rfl⟩` gets no warning and does get `goalsAccomplished`; only `collectAxioms` detects it (imports pre-computed, local closure walked, fresh cache per call). |
| `handleDocumentSymbol.toDocumentSymbols` matches only `Lean.Parser.Command.declaration`; `mutual` is a different kind | `$TC/Server/FileWorker/RequestHandling.lean:316-374` | E1 walks the command chain itself with a port of that matcher plus the `mutual` case. |
| `example` elaborates under `_example` and is not added to the environment | `$TC/Elab/DefView.lean:204` | No constant/axioms/kernel state for examples; status from messages only. |
| `cmdSnaps` yields a `Snapshot` only after the command is elaborated | `$TC/Server/FileWorker/Utils.lean:68-76` | Walk `CommandParsedSnapshot` (`stx`, `elabSnap`, `nextCmdSnap?`) with `IO.hasFinished`, as `Embedded.elabResult` already does. |
| `ppExpr` = `ppUsing e delab`; `ppExprWithInfos` = the same with `delabCore` returning `(stx, infos)`; `Format.pretty w` and `TaggedText.prettyTagged f (w := w)` both run `prettyM w 0` | `$TC/PrettyPrinter.lean:26-56`, `Delaborator/Basic.lean:540-542`, `$TC/Widget/TaggedText.lean:103` | `stripTags (prettyTagged fmt w) == fmt.pretty w` exactly; tags are `(n, indent)` keyed into `infos : Std.TreeMap Nat Elab.Info`. |
| Code-action providers in core 4.35: `tryThisProvider` (`$TC/Meta/Tactic/TryThis.lean:39`, eager, `quickfix`, edit from `TryThisInfo.edit`), `holeCodeActionProvider` and `cmdCodeActionProvider` (`$TC/Server/CodeActions/Provider.lean:34,173`; core registers `guardMsgsCodeAction`). Unknown-identifier "Import X from M"/"Change to X" is `handleUnknownIdentifierCodeAction id params requestedRange kind : RequestM (Array CodeAction)` (`$TC/Server/CodeActions/UnknownIdentifier.lean:262`). No unused-variable action in core. | `$TC/Server/CodeActions/Basic.lean:116-174`, `$TC/Server/FileWorker.lean:775-830` | E3 = `handleCodeAction` + `handleCodeActionResolve` + `handleUnknownIdentifierCodeAction` + one IDEIL-native unused-variable action. |
| `Ideil.Rt.IO` has `spawn/Child/tryWait/kill/LineReader/Fd.writeAll/run`; `c/ideil_sys.c`/`c/ideil_term.c` are full; `harness_py.proc_rss` samples `ps -o rss= -p PID` | `Ideil/Rt/IO.lean:252-415` | Worker protocol = newline-delimited `Json.compress` over `Rt.IO` pipes (no new C); RSS polled by the parent with `ps`. |
| `Language.Lean.process` wraps elaboration in `IO.FS.withIsolatedStreams` | `$TC/Language/Lean.lean:768` | `#eval` output inside the worker becomes messages, never raw stdout. |
| `elabResult` consumers: `EngineBridge.startCheck/startRoute`, `EngineMain.runKernel`; `interpDiags` runs inside `Embedded.startRun` behind the process-global `interpDisplay` ref | `EngineBridge.lean:442-465`, `EngineMain.lean:259-285`, `Embedded.lean:108-211` | Only kernel route and con-leche need new `Engine` fields; interp display needs a worker flag. |
| `ideil-engine` is not a `@[default_target]` | `lakefile.lean` | E4 makes it one (the bridge spawns it). |
| `Alt+Enter` decodes as `.key .enter { alt := true }`; `Ctrl-.` does not exist in the terminal | `Ideil/Term/Input.lean:199-204` | TUI binding for code actions: Alt-Enter; GUI adds Ctrl-. / Cmd-. |
| con-leche `--progress[=stride]` prints heartbeat lines; a rejection names only the first failing declaration (`[at theorem bad, …]`, which `parseReason` strips) | `con-leche --help` | Not used in round 3: whole-file semantics plus `failingDecl?` instead. |

## 1. Shared type additions (`Ideil/Engine/Types.lean`)

Every new type derives `BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson` (E4 serialises them); existing types gain `deriving ToJson, FromJson` in E4a. Each package appends its own `-- E1 begin/end` block; `Engine` gains fields only after `goalsStructuredAt`, all defaulted.

```lean
inductive DiagTag where
  | goalsAccomplished | hasSorry | unsolvedGoals | unusedVariable | deprecated
  deriving BEq, Repr, Inhabited, Ord, ToJson, FromJson
structure Diagnostic where          -- existing, one new defaulted field
  range : Range; severity : Severity; message : String
  tag? : Option DiagTag := none
inductive DeclKind where
  | theorem | definition | abbrev | example | instance | inductive | structure | axiom | opaque | other
inductive DeclState where           -- worst-first; `classify` picks the first that applies
  | pending | error | sorry | warning | accomplished | ok
inductive KernelState where | notRun | pending | verified | failed
structure DeclStatus where
  name : String                     -- as written, never namespace-qualified; mutual members separate
  constants : Array Lean.Name := #[]  -- constants added, fully qualified (`#[]` for `example`, while pending, or on error)
  kind : DeclKind
  range : Range
  selection : Range
  status : DeclState
  kernel : KernelState := .notRun
  axioms : Array Lean.Name := #[]   -- collectAxioms over `constants`, sorted, deduplicated
structure DeclStatuses where
  decls : Array DeclStatus          -- sorted by range.start
  version : Nat
  coveredThroughLine : Nat          -- declarations starting at/after this line are `pending`
  complete : Bool
structure AuditDecl where
  name : Lean.Name; kind : DeclKind; line : Nat
  typeText : String                 -- `ppExpr` at width 120 in the final environment, root namespace, no `open`s
  hasSorry : Bool                   -- `axioms.contains ``sorryAx`
  axioms : Array Lean.Name
inductive SpanKind where
  | const (name : Lean.Name) | «local» | keyword | sort | literal | mvar | other
structure Span where start : Nat; stop : Nat; kind : SpanKind   -- codepoints, half-open, sorted, non-overlapping
structure Hyp where … typeSpans : Array (Array Span) := #[]; valueSpans : Array (Array Span) := #[]
structure Goal where … typeSpans : Array (Array Span) := #[]
structure StructuredGoals where … accomplished : Bool := false   -- goals.isEmpty and the enclosing declaration carries goalsAccomplished
inductive GoalPart where | hypType (hypIdx : Nat) | hypValue (hypIdx : Nat) | target
structure GoalTermHover where
  kind : SpanKind; typeText : String; doc? : Option String := none; defOf? : Option Location := none
structure CodeAction where
  title : String; kind? : Option String := none; isPreferred : Bool := false
  edits : Array TextEdit            -- this document, codepoints, non-overlapping, sorted descending
  unavailable? : Option String := none
structure EngineStatus where … note? : Option String := none   -- one-shot note for the message line
```

Kernel data types move (same fully qualified names) into `Types.lean` under `namespace Ideil.Kernel.Route` / `Ideil.Kernel.Verify`, with `ToJson, FromJson` and two additions: `Route.Outcome.okLines : Array Nat := #[]`, `Verify.Verdict.failingDecl? : Option Lean.Name := none`.

New `Engine` fields (after `goalsStructuredAt`):

```lean
  declStatus : IO (Option DeclStatuses) := pure none
  auditDecls : IO (Option (Array AuditDecl)) := pure none
  goalsStructuredAt : Pos → (width : Nat := 120) → (spans : Bool := false) → IO (Option StructuredGoals)
  hoverGoalTerm : Pos → (goalIdx : Nat) → GoalPart → (line col : Nat) → (width : Nat := 120) →
    IO (Option GoalTermHover) := fun _ _ _ _ _ _ => pure none
  codeActionsAt : Range → IO (Array CodeAction) := fun _ => pure #[]
  kernelCheck : IO (Option Kernel.Route.Outcome) := pure none
  verify : Kernel.Verify.Checker → (timeoutMs : Nat) → IO (Option Kernel.Verify.Verdict) := fun _ _ => pure none
```

`goalsStructuredAt` gains one defaulted parameter; `Embedded.create`'s lambda must take it. Threading note: `declStatus`, `hoverGoalTerm`, `codeActionsAt`, `auditDecls` join the concurrent query set; `kernelCheck`/`verify` are long-running queries, one at a time by the bridge.

## 2. E1 Declaration status

### 2.1 Engine side (`Ideil/Engine/Embedded/Status.lean`, package E1a)

**Tags before the silent drop.** `tagOf (m : Message) : Option DiagTag` (goalsAccomplished > hasSorry > Tactic.unsolvedGoals > isUnusedVariableWarning > isDeprecationWarning); `convertMessages (text) (log) : BaseIO (Array Diagnostic × Array Diagnostic)` (visible, silent); `Diagnostic.ofLsp?` gets `(tag? : Option DiagTag := none) (keepSilent := false)`. `ReportState` gains `silent : Array Diagnostic := #[]` (only tagged silent ones); `reportTree` pushes to both. `diagnostics` unchanged (visible only, `tag?` filled; `fmtDiag` ignores it so `*.diags.expected` stay identical).

**Declaration walk** (`declsOfDoc (d : DocState) : IO (Array RawDecl × Nat × Bool)`): start at `hps.firstCmdSnap`; for each `CommandParsedSnapshot` already parsed (`IO.hasFinished` on `nextCmdSnap?.task`, never block): `finished := treeFinished (toSnapshotTree cur.elabSnap)` (every task in the command's subtree, including the goalsAccomplished task); matcher `declsOfStx` = port of `toDocumentSymbols`' declaration case (`declId`, the `instance` special case, `isIdOrAtom?` fallback), kind from `stx[1].getKind`; for `Lean.Parser.Command.mutual` recurse into `stx[1].getArgs`. `coveredThroughLine` = line of the first unfinished command; `complete` = all finished and no more commands.

**Per-command constants and axioms** (only when `finished`): `newConsts := env.constants.foldStage2` filtered to names absent from the previous command's env (as `Route.newConstants`), minus `Name.isInternalDetail`/aux recursors/`_proof_`/`match_`/`eq_`; attach each to the declaration whose `selection` contains `(findDeclarationRanges? n).selectionRange.pos` (`where` helpers fold into the parent by containment). Axioms: `collectAxioms n` in `CoreM` (`CoreM.toIO`) once per constant; cache per `(gen, cmd index)` in an `IO.Ref` so polls while busy only compute newly finished commands.

**Classification** (pure, unit-tested):

```lean
def classify (finished : Bool) (inside : Array Diagnostic) (silent : Array Diagnostic) (axioms : Array Name) : DeclState :=
  if !finished then .pending
  else if inside.any (·.severity == .error) then .error
  else if inside.any (·.tag? == some .hasSorry) || axioms.contains ``sorryAx then .sorry
  else if inside.any (·.severity == .warning) then .warning
  else if silent.any (·.tag? == some .goalsAccomplished) then .accomplished
  else .ok
```
`inside` = diagnostics whose `range.start` lies within the declaration's `range`. `declStatus st` = `waitTimeout lastRun`, read `doc`/`report`, walk, return `{decls, version, coveredThroughLine, complete}`.

**`goalsStructuredAt … accomplished`**: `accomplished := goals.isEmpty && (← st.report.get).silent.any (fun s => s.tag? == some .goalsAccomplished && s.range contains pos)`.

**CLI** `--decl-status F`: `L:C-L:C sel L:C-L:C <kind> <name> <status>[ kernel=<state>][ axioms=a,b][ consts=x,y]` per declaration, then `covered=<line> complete=<bool>`. `run.sh`: `<b>.status.expected`, embedded-only section. Fixture `tests/engine/fixtures/status.lean`:

```lean
theorem fine : 1 + 1 = 2 := rfl                     -- accomplished
theorem holed : 2 + 2 = 4 := by sorry               -- sorry
theorem viaHoled : 2 + 2 = 4 ∧ 1 = 1 := ⟨holed, rfl⟩   -- sorry: transitive, no warning, still tagged goalsAccomplished
def dropsArg (n m : Nat) : Nat := n                 -- warning (unused variable `m`)
theorem broken : 1 = 2 := rfl                        -- error
def plain : Nat := 3                                 -- ok
example : 1 = 1 := rfl                               -- accomplished (Prop example)
example : Nat := 5                                   -- ok
mutual
  def isEven : Nat → Bool | 0 => true | n + 1 => isOdd n
  def isOdd : Nat → Bool | 0 => false | n + 1 => isEven n
end                                                  -- two `ok` entries
instance : Inhabited Unit := ⟨()⟩                    -- ok, name `instance : Inhabited Unit`
```
Acceptance greps: `viaHoled .* sorry`, `dropsArg .* warning`, `fine .* accomplished`, `isOdd .* ok`, `complete=true`.

**Unit tests**: new exe `ideil-engine-test` (`LeanTests/Engine.lean`, `supportInterpreter`, qa stage `engine-unit`), because `LeanTests/Unit.lean` must stay free of `Lean.*`: `classify` cases, `declsOfStx` on a parsed `mutual` block and an anonymous `instance` (needs `importModules #[Init]` once), `tagOf` on hand-built messages.

### 2.2 Bridge, kernel merge, audit (package E1b)

**Kernel per command**: `Route.checkKernelEnvs` pushes `line` to `okLines` on success. `Verify.parseFailingDecl? (out : String) : Option Name` extracts the `[at <kind> <name>,` token. Whole-file semantics: `accepted` → every declaration with constants `verified`; `rejected`/`declined` → `failingDecl?`'s declaration `failed`, others `notRun`; `pending` while a run is in flight.

**Merge** (pure, in `EngineBridge`, unit-tested): `mergeKernel (ds : DeclStatuses) (route? : Option (Nat × Route.Outcome)) (check? : Option (Nat × Verify.Verdict)) (epoch : Nat) : DeclStatuses` — `failed` if an `errors[i].line` falls in the range, `verified` if the start line is in `okLines` or the verdict is `accepted` and `constants ≠ #[]`, `pending` while running, else `notRun`. Both results are kept in `Local` (`lastRoute?`, `lastVerdict?`).

**Push**: `Shared.declBusy`, `declAnswer : IO.Ref (Option (Nat × Array String × Option DeclStatuses))`, `startDeclStatus` single-flight like `startSemTokens` (idle transition and every `progressiveAfterMs` while busy); re-merged and re-sent when route/check answers arrive. UI mirror (no `Lean.*`):

```lean
-- Ideil/UI/DeclStatus.lean
inductive UIDeclState | pending | error | sorry | warning | accomplished | ok
inductive UIKernelState | notRun | pending | verified | failed
structure UIDeclStatus where
  name : String; kind : String; constants : Array String; axioms : Array String
  start stop sel : Pos; status : UIDeclState; kernel : UIKernelState
structure UIDeclStatuses where
  decls : Array UIDeclStatus; text : Array String; version : Nat; coveredThroughLine : Nat; complete : Bool
def UIDeclStatuses.atLine (d : UIDeclStatuses) (n line : Nat) (cur : String) : Option UIDeclStatus
```
`SemLines.forLine`'s shift heuristic is factored into `Ideil.UI.StaleLines.index?` in `Highlight.lean` and used by both. `EngineUpdate.declStatus : Option UIDeclStatuses`, `EngineUpdate.progressLine : Option (Option Nat)` (sent on change), stored in `EditorDoc.declStatus`/`EditorDoc.progressLine`.

**Audit**: `Embedded.auditDecls` = after `report.done` for `d.gen`: for each local, non-internal constant of `elabResult.finalEnv` with a declaration range in this file: `typeText := (← ppExpr ci.type).pretty 120` via `Meta.MetaM.toIO` with default `Core.Context` (names print fully qualified), `axioms := collectAxioms`, `hasSorry`, `kind` from `ConstantInfo` (instances via `isInstance`). CLI `--audit F`: `name<TAB>kind<TAB>line<TAB>sorry=<bool><TAB>axioms=a,b<TAB>type`; `status.audit.expected`. UI mirror `UIAuditDecl {name kind line typeText hasSorry axioms : Array String}` delivered through the nav path: `NavKind.audit` → `EngineUpdate.audit : Option (Nat × Array UIAuditDecl)` (the Comparator asks when each tab is active, since the engine follows the active tab; caches per path).

## 3. E2 Tagged goals and infoview interactions

### 3.1 Spans (`Ideil/Engine/Embedded/Spans.lean`, package E2a)

```lean
/-- `(fmt.pretty width, spans per line)`; the string equals `(← ppExpr e).pretty width` exactly. -/
def ppExprSpans (e : Expr) (width : Nat) : MetaM (String × Array (Array Span)) := do
  let ⟨fmt, infos⟩ ← ppExprWithInfos e
  let tt := Widget.TaggedText.prettyTagged fmt (w := width)
  return (tt.stripTags, flatten infos tt)
```
`flatten` walks the `TaggedText (Nat × Nat)` with a stack of enclosing `(n, kindOfInfo (infos.get? n))`, tracking `(line, col)` through `text` pieces split on `\n`; each run gets the innermost tag's kind (`.other` when untagged, `.keyword` for a 20-entry static word set: `fun λ let have show from match with do if then else ∀ ∃ Type Sort Prop by at`); adjacent runs with the same kind and tag merge. `kindOfInfo`: `.ofTermInfo ti` by `ti.expr.consumeMData`: `.const n _` → `.const n`, `.fvar` → `.local`, `.sort` → `.sort`, `.lit` → `.literal`, `.mvar` → `.mvar`, else `.other`; `.ofFieldInfo fi` → `.const fi.projName`; `.ofDelabTermInfo` as its `toTermInfo`. `goalToPlain` takes `(spans : Bool)`; the string is taken from `stripTags`; `IDEIL_SPANS_CHECK=1` asserts equality with `.pretty`. The bridge asks with `spans := true` always.

CLI: `--goals-structured L:C F --spans` prints, after each hypothesis/target line, an indented `  @<k>: s-e kind[(name)] …` line per printed line; `<b>.goals2spans.<L>_<C>.expected`. Unit (`ideil-engine-test`): `flatten` on a hand-built `TaggedText` with nested tags across a newline; `stripTags == pretty` on `features.lean`'s `pair` goal at widths 40 and 120.

### 3.2 Hover inside goals (package E2b)

`hoverGoalTerm st pos goalIdx part line col width`: recompute the goals exactly as `tacticGoalsStructured`/`termGoalStructured` do, pick goal `goalIdx`, then inside `ci.runMetaM {}` under `withGoalCtx`: re-run `ppExprWithInfos` for the chosen part, `prettyTagged`, find the innermost tag at `(line, col)` → `Elab.Info`; for `.ofTermInfo ti`: `typeText := (← ppExpr (← inferType ti.expr)).pretty width`, `doc? := findDocString? env n`, `defOf?` for `.const n` via `declTargets n` resolved with a `resolveTargets` helper factored out of `definitionAt`. Eager per-span types are rejected (10-50 ms per goal on every cursor move); the lazy request costs that once. Stretch: `HoverInfo.signatureSpans` for `.const` hovers.

CLI: `--hover-goal L:C G P LINE:COL F` (`P` = `t` | `h<i>` | `v<i>`); prints `kind[ name]`, `typeText` lines, `---`, doc lines, `def <path-substituted location>`; expected `<b>.hovergoal.<L>_<C>_<G>_<P>_<LINE>_<COL>.expected`. Bridge: `NavKind.goalHover (goalIdx part line col)` (tag 6), `EngineUpdate.goalHover : Option (Nat × Option UIGoalTermHover)`; `UIGoalTermHover {kind : String, name? : Option String, typeText, doc?, defOf? : Option UILocation}`; `uiGoalsOf` copies spans into `UIHyp.typeSpans/valueSpans`, `UIGoal.typeSpans : Array (Array UISpan)`, `UISpan {start stop : Nat, kind : String, name? : Option String}`; `UIGoals.accomplished : Bool`.

## 4. E3 Code actions (`Ideil/Engine/Embedded/CodeActions.lean`)

```lean
def codeActionsAt (st : State) (range : Range) : IO (Array CodeAction) := do
  let r ← runRequest st (timeoutMs := st.goalTimeoutMs) fun d => do
    let params : Lsp.CodeActionParams := { textDocument := ⟨d.dmeta.uri⟩, range := toLsp range }
    let t ← Lean.Server.handleCodeAction params
    bindTaskCostly t fun
      | .error e => throw e
      | .ok eager => RequestM.asTask do
        let mut out := #[]
        for ca in eager do   -- resolve lazy ones in the same context (Completion's resolve loop pattern)
          out := out.push (← if ca.edit?.isNone && ca.data?.isSome then (← handleCodeActionResolve ca).task |> IO.wait |>.toOption.getD ca else pure ca)
        let rr := d.dmeta.text.lspRangeToUtf8Range params.range
        out := out ++ (← Lean.Server.handleUnknownIdentifierCodeAction (.num 0) params rr "quickfix")
        return out
  let lsp := r.getD #[]
  let some d ← st.doc.get | return #[]
  return (lsp.map (normalise d)) ++ (← unusedVariableActions st range)
```
`normalise`: take `edit?.changes?[uri]` and `documentChanges?` `.edit` entries for `d.dmeta.uri`; `TextEdit {Range.ofLsp text e.range, e.newText}`; sort descending, reject overlaps (`unavailable? := "overlapping edits"`); other URIs → `"edits another file"`. `unusedVariableActions`: for each visible diagnostic with `tag? = some .unusedVariable` intersecting `range`: title `Prefix unused variable \`x\` with \`_\``, edit inserting `_` at `start`. Mathlib/Batteries providers are picked up automatically through `handleCodeAction`.

CLI `--code-actions L:C F`: `title<TAB>kind<TAB>preferred=<bool>[<TAB>unavailable: why]` then `  L:C-L:C -> text` per edit; `none` when empty. Fixture `tests/engine/fixtures/actions.lean`:

```lean
theorem comm (a b : Nat) : a + b = b + a := by
  exact?                                        -- 2:3: Try this: exact Nat.add_comm a b
def dropsArg (n m : Nat) : Nat := n             -- 3:17: Prefix unused variable `m` with `_`
/-- info: 3 -/
#guard_msgs in
#eval 2 + 2                                     -- 6:1: Update #guard_msgs with tactic output
```
`actions.actions.{2_3,3_17,6_1}.expected` + `actions.diags.expected` (both engines agree). `run.sh` greps `Try this: exact Nat.add_comm a b` and `-> _`. Unit (`ideil-engine-test`): `normalise` 4 cases. Bridge: `NavKind.codeActions (line)` (tag 7), `EngineUpdate.codeActions : Option (Nat × Array UICodeAction)`, `UICodeAction {title, kind?, isPreferred, edits : Array UITextEdit, unavailable?}`.

**UI contract**: the reducer sets `navReq? := { kind := .codeActions cursorLine, auto := true }` when the cursor line changes or a new version is sent (debounced 300 ms in `navTick`); answer stored as `EditorDoc.codeActions : Option (line, version, Array UICodeAction)`, dropped when line/version differ; a lightbulb glyph in the marker column when non-empty and no diagnostic marker occupies the cell; status `N fixes (Alt-Enter)`; keys TUI Alt-Enter, GUI Ctrl-. and Cmd-. plus Alt-Enter; palette "Quick Fix…"; QuickPick of titles (preferred first; unavailable greyed); accepting applies `applyTextEdits` as one undo group; external engine: "Not available with the external engine".

## 5. E4 Supervised child-process engine

### 5.1 Protocol and worker (`Ideil/Engine/Protocol.lean`, `Worker.lean`, `Supervised.lean`; package E4a)

**Wire**: one JSON object per line (`Json.compress` never emits a newline) over `Ideil.Rt.IO.spawn` pipes; parent → child `{"id":n,"req":<Req>}`, child → parent `{"id":n,"resp":<Resp>}` and unsolicited `{"notify":<Notify>}`; `deriving ToJson, FromJson` on the ADTs.

```lean
inductive Req where
  | openDoc (path : System.FilePath) (text : String) | update (version : Nat) (text : String)
  | goalsAt (pos : Pos) | waitIdle (timeoutMs : Nat) | restart | shutdown
  | hoverAt (pos : Pos) | definitionAt (pos : Pos) | completionsAt (pos : Pos) (maxItems resolveTop : Nat)
  | semanticTokens | symbols | referencesAt (pos : Pos) | renameAt (pos : Pos) (newName : String)
  | goalsStructuredAt (pos : Pos) (width : Nat) (spans : Bool)
  | declStatus | auditDecls | hoverGoalTerm (pos : Pos) (goalIdx : Nat) (part : GoalPart) (line col width : Nat)
  | codeActionsAt (range : Range) | kernelCheck | verify (checker : Kernel.Verify.Checker) (timeoutMs : Nat)
inductive Resp where
  | unit | bool (b : Bool) | goals (g : Option Goals) | hover (h : Option HoverInfo)
  | locations (ls : Array Location) | completions (c : Option Completions)
  | tokens (t : Option WireTokens) | symbols (ss : Array Symbol) | ranges (rs : Array Range)
  | edits (es : Option (Array TextEdit)) | structured (g : Option StructuredGoals)
  | declStatus (d : Option DeclStatuses) | audit (a : Option (Array AuditDecl))
  | goalHover (h : Option GoalTermHover) | codeActions (as : Array CodeAction)
  | kernel (o : Option Kernel.Route.Outcome) | verdict (v : Option Kernel.Verify.Verdict)
  | error (message : String)
structure WireTokens where data : Array Nat; version coveredThroughLine : Nat; complete : Bool   -- [line, col, len, kindIdx]*
inductive Notify where
  | status (s : EngineStatus)                  -- whenever busy/progressLine/lastError change (child polls its refs every 50 ms)
  | diagnostics (rev : Nat) (ds : Array Diagnostic)   -- coalesced to ≤ 10/s while busy
  | hello (pid : Nat)
```
`status` and `diagnostics` are pushed and mirrored in parent refs, so `EngineBridge.poll`'s direct calls stay non-blocking.

**Worker** = `ideil-engine --serve [--search-path P]* [--dynlib D]* [--src-root R]* [--skip-kernel-tc] [--interp] [--goal-timeout MS]` (`Worker.serve`): creates today's `Embedded` engine with those arguments (the parent passes its cached `SetupResult`), sets `interpDisplay` from `--interp`, writes `hello`, loops on `LineReader.next` over fd 0. Mutations run inline on the reader thread in order; queries run in `IO.asTask (prio := .dedicated)` and write under a `Std.Mutex Unit`. `kernelCheck` = `Route.check` on `elabResult`; `verify` = `Verify.check checker finalEnv timeoutMs`. `shutdown` → answer, exit 0. `IDEIL_FAULT=worker-exit-on-goals` makes the worker `exit 3` on the first `goalsAt`.

**Supervised** (pattern of `External.lean`): `State {conn : IO.Ref (Option Conn), genCounter, nextId, pending : HashMap Nat (Promise (Except String Resp)), writeLock, current : Option (path, version, text), status mirror refs, diags, diagRev, stderrTail, lastError, workerArgs, exe}`; `Conn {gen, child, stdin : Fd, alive}`; reader task, stderr tail task, waiter. `request/await` as in External. Reader EOF → `lastError := "worker exited (exit code N): <stderr tail>"`, `busy := false`, fail pending. `restart` = kill + respawn + `openDoc` of `current` (memory reclaim; replaces the import cap). `shutdown` = `Req.shutdown`, wait ≤ 2 s, kill. `elabResult := pure none`. Label `supervised (pid N)`.

Policies (env-tunable): header respawn `IDEIL_WORKER_RESPAWN_ON_HEADER=1` (an `update` whose `import` line set differs is kill + respawn + `openDoc`); RSS watchdog every `IDEIL_WORKER_RSS_POLL_MS=3000` via `ps -o rss= -p <pid>`, above `IDEIL_WORKER_MAX_RSS_MB=4096` and idle → `restart` with `note? := "worker restarted at N MB"`; label carries `rss=NM`; worker exe `IDEIL_WORKER_EXE`, else `(← IO.appPath).parent / "ideil-engine"`, else PATH; not found → `create` throws and the bridge falls back to embedded with a message.

`EngineMain` gains `--engine supervised` for every mode; `run.sh` loops `for e in embedded supervised external` for diags/goals/scenario, and the feature-mode section runs embedded and supervised and checks them against each other. Crash test: `IDEIL_FAULT=worker-exit-on-goals ideil-engine --engine supervised --goals 3:5 ok.lean` → exit 2 and `worker exited (exit code 3)` on stderr. Unit: JSON round trips for every constructor, `WireTokens` ↔ `Tokens`, `importKey`.

First task of E4a (risk): confirm the Lean runtime ignores SIGPIPE or that a write to a dead child's stdin surfaces as an `IO.Error` (probe with `Rt.IO.spawn` of `/bin/true` and `Fd.writeAll`). If the parent dies, add `signal(SIGPIPE, SIG_IGN)` in a new `c/ideil_sig.c` (< 10 lines, one PURITY row).

### 5.2 Kernel/verify behind the engine, default switch, tests (package E4b)

- `Embedded`: `kernelCheck`/`verify` implemented on `elabResult`; `Embedded.lean` imports `Ideil.Kernel.{Route,Verify}`.
- `EngineBridge.startCheck` → `eng.verify cfg.checker cfg.checkTimeoutMs` (`none` → `check: n/a (<label>)`); `startRoute` → `eng.kernelCheck`; `EngineKind.supervised`; `createEngine .supervised` → `Project.createSupervised` (mirror of `createEmbedded`, passes `SetupResult`/`srcRoots`); `guardEngine`: for `supervised` skip the import cap and the `warn` eval message, keep the line guard; auto-restart condition `loc.kind != .embedded`; `status.note?` → `message` once.
- Defaults: `Main.lean`, `IdeilGui/Main.lean` (through `Launch.chooseEngine`) default `"supervised"`; usage strings; `lakefile.lean` makes `ideil-engine` a `@[default_target]`; `scripts/bundle-app.sh` copies `ideil-engine` into `Contents/MacOS` (and `mac-smoke.sh` checks it); `docs/MAC-APP.md` row.
- Tests: `run.sh` memory section: CLI `--header-cycles N F` (toggles a `--` on the first import line N=6 times with `waitIdle`, prints `cycle i: parentRss workerPid workerRss`): last `parentRss` < 400 MB and `workerPid` changes every cycle; the embedded run of the same mode printed for the report. pty: `46_supervised_default.txt` (`expect_row -1 supervised ✓`), `47_supervised_worker_crash.txt` (`kill_child("ideil-engine")`, `supervised ✗` then `✓`), `test_crash` runaway-eval supervised variant (Ctrl-R, CPU idle, new worker pid), `test_kernel.py` and `test_interp.py` under `IDEIL_ENGINE=supervised` too. Scenarios that pin `embedded ✓` keep `env IDEIL_ENGINE=embedded`.
- Decision file `docs/decisions/WP3-E4-supervised.md`; BUGS rows QA1-02/QA1-06/QA5-17 updated.

## 6. Packages (each ≤ 90 min, one agent, worktree)

| # | Package | Owned files | Needs | Acceptance (plus common) |
|---|---|---|---|---|
| E1a | Tags + declaration status + `accomplished` | `Types.lean` (E1 block), `Embedded.lean` (`convertMessages`, `ReportState.silent`, record line), `Embedded/Requests.lean`, `Embedded/Status.lean` (new), `Embedded/Goals.lean`, `EngineMain.lean` (`--decl-status`), `run.sh`, `tests/engine/fixtures/status.*`, `LeanTests/Engine.lean` + `lakefile.lean` (`ideil-engine-test`), `scripts/qa.sh`, `Ideil.lean` | round 2 | `run.sh` green, old `.expected` unchanged; `status.status.expected` greps; `ideil-engine-test` 0 failed |
| E1b | Kernel merge, bridge push, progressLine, audit | `Kernel/Route.lean` (`okLines`), `Kernel/Verify.lean` (`parseFailingDecl?`), `Embedded/Status.lean` (`auditDecls`), `Types.lean`, `Ideil/UI/DeclStatus.lean` (new), `Ideil/UI/Highlight.lean` (`StaleLines.index?`), `EngineBridge.lean`, `State.lean` (hook lines), `EngineMain.lean` (`--audit`), `run.sh`, `LeanTests/Unit.lean`, `LeanTests/Kernel.lean` | E1a | `status.audit.expected` lists `viaHoled … sorry=true axioms=sorryAx`; unit `mergeKernel` 5 cases, `parseFailingDecl?`, `atLine` shift; kernel tests green |
| E2a | Spans | `Embedded/Spans.lean` (new), `Goals.lean`, `Types.lean`, `Embedded.lean`, `EngineMain.lean` (`--spans`), `run.sh`, expected files, `LeanTests/Engine.lean` | E1a (test exe; else creates it) | old `goals2` expected unchanged; spans list `const` (`Nat`/`HAdd.hAdd`) and `local` (`hp`); unit `stripTags == pretty` at two widths |
| E2b | Hover in goals + bridge | `Embedded/Spans.lean` (`hoverGoalTerm`), `GoTo.lean` (`resolveTargets`), `Types.lean`, `Embedded.lean`, `EngineMain.lean` (`--hover-goal`), `run.sh`, expected files, `EngineBridge.lean`, `State.lean` hook lines, `Ideil/UI/Infoview.lean` (`UISpan`, `typeSpans`, `accomplished`) | E2a | `--hover-goal 18:24 0 h0 0 5 features.lean` prints a kind, a type and an `Init/Prelude.lean` definition |
| E3 | Code actions | `Embedded/CodeActions.lean` (new), `Types.lean`, `Embedded.lean`, `EngineMain.lean` (`--code-actions`), `run.sh`, `tests/engine/fixtures/actions.*`, `LeanTests/Engine.lean`, `EngineBridge.lean`, `State.lean` hook lines | round 2 (E1a's `tag?`; adds it itself if first) | expected files contain `Try this: exact Nat.add_comm a b`, `-> _`, `guard_msgs`; external prints `unavailable`; unit `normalise` 4 cases |
| E4a | Protocol, worker, Supervised core | `Protocol.lean`, `Worker.lean`, `Supervised.lean` (new), `Types.lean` (`deriving ToJson, FromJson`, `note?`), `EngineMain.lean` (`--serve`, `--engine supervised`), `Project/Engines.lean` (`createSupervised`), `run.sh`, `LeanTests/Engine.lean`, `Ideil.lean`, `docs/PURITY.md` if `c/ideil_sig.c` | round 2 | supervised outputs identical to embedded; crash test; SIGPIPE probe recorded |
| E4b | Kernel/verify behind the engine, default switch, tests | `Types.lean` (kernel types moved), `Kernel/{Route,Verify}.lean`, `Embedded.lean`, `Supervised.lean`, `Worker.lean`, `EngineBridge.lean`, `Main.lean`, `IdeilGui/Main.lean`, `Ideil/UI/Launch.lean`, `lakefile.lean`, `scripts/bundle-app.sh`, `scripts/mac-smoke.sh`, `EngineMain.lean` (`--header-cycles`), `run.sh`, scenarios 46/47, `tests/pty/test_{crash,kernel,interp,engine_ui}.py`, `docs/decisions/WP3-E4-supervised.md`, `docs/qa/BUGS.md` | E4a (E1a/E2/E3 forwarding lines added as they merge) | `test_kernel.py` green under both; `--header-cycles 6` parent RSS < 400 MB with 6 worker pids; scenarios 46/47; bundle ships `ideil-engine`; qa.sh PASS with the new default |

Hot spots: `Types.lean` (append-only blocks), `Embedded.create` record (one line per field), `EngineMain.lean` (`Args` field + one block per mode), `run.sh` (one section per package), `EngineBridge.lean` (one `Shared` slot + one `poll` step per package), `State.lean` hook lines. `LeanTests/Engine.lean` is created by whichever of E1a/E2a/E4a merges first. **Engine field checklist** (every package after E4a): one `Req`/`Resp` constructor, one `Worker` case, one `Supervised` line per new field.

## 7. Risks

E1: `collectAxioms` cost (cached per generation/command); `example`s have no constants; macro-generated names get `constants := #[]`; the goalsAccomplished task finishes after the main task (`treeFinished` must include every child). E2: layout guarantee rests on `ppExprWithInfos`/`ppExpr` sharing `ppTerm` (assertion + unchanged expected files catch divergence); `hoverGoalTerm` recomputation must use identical `width` and goal order. E3: `exact?` fixture time (1-3 s) and determinism; third-party providers run through the interpreter; edits are UTF-16 (`Range.ofLsp`). E4: SIGPIPE (probe first); worker single-document like today; `ps` fork every 3 s (`IDEIL_WORKER_RSS_POLL_MS=0` disables); pty tests that count descendants now see `ideil-engine`; `ideil-engine` must be built and shipped; `Environment` is never serialised.

## 8. Data the engine side delivers to the UI

`EngineUpdate.declStatus : Option UIDeclStatuses` (+ `atLine`), `EngineUpdate.progressLine : Option (Option Nat)`; gutter precedence: diagnostic marker > kernel `failed` (`✗`) > status glyph (`✓` accomplished/ok+verified, `?` sorry, `!` warning, `⟳` pending, `✗` error) > lightbulb; infoview `Goals accomplished ✓` when `UIGoals.accomplished`, kernel suffix from the enclosing declaration. `UIGoals.goals[i].hyps[j].typeSpans/valueSpans`, `UIGoal.typeSpans : Array (Array UISpan)` aligned with `type.splitOn "\n"`; `NavKind.goalHover goalIdx part line col` → `EngineUpdate.goalHover`; F4 / Ctrl-K Ctrl-I with the infoview focused on a span (Left/Right move a span cursor on the selected row), GUI mouse rest 600 ms; Enter on a `const` span jumps via `defOf?`. `NavKind.codeActions line` → `EngineUpdate.codeActions`. `NavKind.audit` → `EngineUpdate.audit`. Engine labels: `embedded`, `supervised (pid N) rss=NM`, `lean --server (pid N)`; `EngineStatus.note?` arrives as a one-shot `message`.
