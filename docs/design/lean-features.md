# Lean language features

The Lean features IDEiL builds on its engines: goals and the marks of what a tactic changed, tagged goal
text and hover inside goals, when the infoview asks for goals, completion, code actions, navigation and
Find All References, syntax highlighting, the shared table of declaration heads, looking a declaration's
source up by name, and per-type language handling. Where each part lives:

- the engine side, in IDEiL's own engines: `Ideil/Engine/Embedded/Goals.lean`, `Spans.lean`,
  `GoalHover.lean`, `Completion.lean`, `CodeActions.lean`, `GoTo.lean`, `Tokens.lean`, `Requests.lean`;
  over Lean's language server: `Ideil/Engine/External/Nav.lean` and `Ideil/Engine/Beam.lean`;
- the bridge: `Ideil/UI/EngineBridge/Goals.lean`, `GoalsPace.lean`, `Requests.lean`, `Convert.lean`,
  `Poll.lean`;
- the UI core: `Ideil/UI/Infoview.lean`, `RunInfoview.lean`, `PxInfoBody.lean`, `RunNav.lean`,
  `State/Nav.lean`, `Hover.lean`, `Completion.lean`, `CodeActions.lean`, `Highlight.lean`, `Outline.lean`,
  `RunLang.lean`;
- languages and lexing: `Ideil/Lang/Lex.lean`, `Ideil/Lang/Lang.lean`, `Ideil/Lang/Scan.lean`, the
  scanners `Ideil/Lang/*Lex.lean`, `Ideil/Lang/LeanDecl.lean`, `Ideil/Edit/Brackets.lean`;
- references across built modules: `Ideil/Project/Ilean.lean`, `Ideil/Project/IleanRefs.lean`.

The engines themselves are in `engine-worker.md` and `engine-pool-and-lake.md`. The UI core imports
nothing of the Lean library: every engine answer reaches it as a mirror type (`UIGoals`, `UISpan`,
`UICodeAction`, `UILocation`, …) converted by the bridge.

## The problem

The reference is VS Code with the Lean 4 extension. An expert user expects the same goal display (with
the same marks of what a tactic inserted or removed), hovers inside goals, completion that ranks the
best match first, Lean's code actions ("Try this", `#guard_msgs`), definitions in the toolchain's and the
project's sources, references across the project, and highlighting that is correct while typing in a
50,000-line file. All of it must be answered from the engine without blocking the UI thread, and every
answer must be dropped when the text it describes has changed.

## The design

### Goals and the goal diff

`goalsAt` prints the goals exactly as `$/lean/plainGoal` does: `Lean.Server.FileWorker.findGoalsAt?` on a
synthetic `EditableDocument`, each goal printed with `Widget.goalToInteractive` and `.pretty`. When no
tactic goal is found it falls back to the term goal (`findInfoTreeAtPos` and `termGoalAt?`, as
`$/lean/plainTermGoal`), marked by `Goals.isTermGoal`. `Meta.ppGoal` is not used: its output can differ in
small ways (`case` tags, how hypotheses are grouped).

`goalsStructuredAt pos width spans` gives hypotheses and targets as data. `goalToPlain` is a clone of
`Lean.Widget.goalToInteractive` that prints each part with `Meta.ppExpr` and `Format.pretty` at the
infoview's width less its row's lead (`hypWidth`, `targetWidth`) instead of tagged code at 120 columns.
It marks what a tactic inserted or removed by mirroring `Lean.Widget.diffInteractiveGoals`, which is what
VS Code's infoview shows:

- each displayed goal is paired with its counterpart on the other side of the tactic: the same
  metavariable, or a parent or child goal found through the assignment;
- a goal without a counterpart is inserted (after the tactic) or removed (before), and its hypotheses
  get no marks;
- otherwise a hypothesis bundle is marked when one of its free variables is missing from the
  counterpart's context and no hypothesis there has the same user name (same name means mutated, as by
  `rw at h`, which is not marked).

IDEiL reads the parent links in the metavariable context *after* the tactic for both cursor modes
(`goalToPlain`'s `ctx₀?` is the name-sanitised counterpart context). Read in the context before the
tactic, where nothing is assigned yet, every goal a tactic replaces would be marked removed. Term goals
pass `ctx₀? := none` and get no marks. So before `obtain` the output is `[-] h : p ∧ q` with an unmarked
`⊢`; after it `[+] hp`, `[+] hq`; after `have` or `let` the new hypothesis is `[+]`; before the closing
`exact` only the goal line is `[-]`.

On lean-beam (`engine-pool-and-lake.md`) structured goals come from `$/lean/goalsPrev`, and the removed
marks from `$/lean/goalsAfter` (`Beam.markRemoved`): when the tactic closes every goal each is removed; a
hypothesis bundle whose names are gone in the matched goal is removed. Beam's answers carry no link
between the goals before and after, so goals are matched by case name, else by place; a goal with no
match keeps no mark. Where Beam answers none, the infoview uses `$/lean/plainGoal`'s text.

### The infoview

`Ideil.UI.Infoview` is VS Code's Lean infoview as cells: a title row, then **Tactic state** (one
collapsible block per goal: header, hypotheses, `⊢ target`) or **Expected type** for a term goal,
**Messages** (the diagnostics covering the cursor line, full text) and **All messages** (the whole file,
collapsed by default). `render` is pure (one row of exactly `width` cells per screen row), and
`rowToggles`, `rowTargets` and the hoverable spans come from the same builder, so their row indexes always
agree with `render`'s.

- **Per document.** `InfoviewState` lives in `EditorDoc.info`: pins, collapsed goals, scroll and
  `autoShown` belong to a document. `State.infoState` derives the focus and recomputes the cursor line's
  messages from `State.diagnostics`, so diagnostics that arrive without new goals still show.
- **Plain goals** (from `goalsAt`, the external engine without Beam) become one pseudo-goal per string
  (`plainGoalsOf`), so the goal count is right; their `⊢` lines are styled as targets. `goalsAt = none`
  shows `No goals at cursor`; a tab without an engine shows why (`(read-only file; no engine)`, …).
- **`Goals accomplished ✓`** is the row when the engine reports no goals and the enclosing declaration
  done (`UIGoals.accomplished`), in the theme's `success` colour.
- **Selection and keys.** Up/Down/PgUp/PgDn/Home/End move a selected row, which the body scrolls to keep
  visible; Enter toggles the section or goal on it, or jumps on a message row; Left/Right collapse or
  expand. Ctrl-K Ctrl-P (the terminal UI and GUIs other than the macOS app; in the macOS app the palette's
  command) pins the infoview at the cursor (`[pinned]`); F9 there, Ctrl-Shift-Enter in the GUI, toggles it
  and ends auto-show for the document; Ctrl-Shift-Left/Right resize it while it has the focus, 2 columns a step. Pins keep their
  line and column while text above them changes.
- **Mouse** (`RunInfoview`): a press in the pane focuses it; on a body row it selects and toggles as Enter
  does; on a `Messages` or `All messages` row it moves the editor's cursor to the diagnostic's start
  through the navigation stack (`jumpTo`: Go Back returns) and gives the focus to the editor. The GUI shows
  a pointing hand over rows that take a click (`clickable`). The hooks sit in `Update.lean` beside the
  tree's, because `Reduce` is below `RunInfoview` in the import graph. After every goals update
  `clampRows` pulls the selection and scroll back inside the rows. Goal toggles survive an update with the
  same goal count and are dropped otherwise; section toggles always survive.
- **Auto-show.** To notice a document's first goals, the bridge asks for goals while the pane is hidden,
  until `autoShown` is set (by the auto-show itself, by goals arriving while the pane is visible, or by
  F9). `IDEIL_INFOVIEW_AUTO=off` turns auto-show off.
- **Pixels** (`Ideil.UI.PxInfoBody`, the GUI's pixel chrome). The model is the Lean 4 extension's
  infoview: code in the editor font with the extension's colours (the theme's `infoview.hyp`,
  `infoview.turnstile`, `infoview.case` slots, generated from the extension's `contributes.colors`), prose
  in the UI font at 13 points with a disclosure chevron, the goal count bold, the messages' severity
  codicons, "Restart File" as a primary button. The body keeps its cell rows: the code rows are the cell
  tile itself, and the module draws over the prose and control rows, each over its own row band, so a
  press, the wheel, the span hover and copy keep their cell rules. Rows stay at the cell height rather
  than the extension's `<summary>` margins, so every row band is one reducer row. The terminal keeps the
  cell styles.

### Tagged goal spans

`goalsStructuredAt … (spans := true)` also returns, per printed line of each type and value, the
`Span`s of its subterms (`Ideil/Engine/Types.lean`: `Span {start stop kind}`, codepoint columns,
half-open; `SpanKind`: `const name`, `local`, `keyword`, `sort`, `literal`, `mvar`, `other`).
`Embedded.ppExprSpans e width` (`Spans.lean`) calls `ppExprWithInfos` (a tagged `Format` and the
`Elab.Info` of every tag), lays it out with `TaggedText.prettyTagged` at the same width (both run
`prettyM w 0`, so the string is the one `ppExpr … |>.pretty width` gives), and walks it with the stack of
enclosing tags (`flatten`). With `IDEIL_SPANS_CHECK=1` it also prints the plain way and reports any
difference on stderr; the engine suite sets it for every feature case and fails a case that reports one.

- **Keywords inside `.other` tags.** The delaborator tags the whole `∀ …`, `fun …`, `∃ …` term, so binder
  words are never untagged: a token of `spanKeywords` (`fun λ ↦ let have show from match with do if then
  else ∀ ∃ Type Sort Prop by at`) whose innermost tag is untagged or `.other` is `.keyword`; `Type`,
  `Sort`, `Prop` keep `.sort`.
- **Application heads.** Without `pp.tagAppFns` (which would change the text: no field notation) the head
  constant of `f a b` is not tagged separately; `TagKind.head?` records the head constant of an `.other`
  tag, and an identifier-like token directly inside it (`Nat.succ`, `.x` of `p.x`) gets `.const head`.
  Symbols there (`+`, `=`, `∧`, parentheses) stay `.other`.
- **Literals.** `OfNat.ofNat _ (raw lit) _` and a bare literal are `.literal`.
- **Tokens.** Text splits into blank runs, identifier runs and single other characters; adjacent
  non-blank tokens with the same kind and the same innermost tag merge. Every line array exists, so
  `typeSpans.size` equals the number of printed lines; a hidden `let` value (`⋯`) gets `#[#[]]`.

The infoview colours spans from the editor's token styles (`Infoview.spanStyle`): `const` as a function,
`local` as a variable, `keyword` and `sort` as keywords, `literal` as a number, `mvar` in the stale
colour, `other` as the row; only foreground, bold and italic are taken, so targets stay bold. The text and
its wrapping do not change: the style travels per character through `wrapItems`, and rows with and
without spans hold the same characters. The external engine has no spans (`needsOwnEngine`).

### Hover inside goals

`Engine.hoverGoalTerm pos goalIdx part line col width` (`GoalHover.lean`) recomputes the goals at `pos`
exactly as `goalsStructuredAt` does (same lookup, order and width), takes goal `goalIdx` and the part
(`GoalPart`: `target`, `hyp i`, `value i`, with `i` an index into the bundled `Goal.hyps`), re-prints it
with `ppExprWithInfos` and `prettyTagged`, and finds the span and the innermost tag at codepoint
`(line, col)` of that part's text. The span decides the kind, so the answer agrees with the colour the
user sees: `other`, `keyword` and blank give no hover; a `const` span that is an application head takes
the head constant with its levels from the tag's expression. The type is computed under the tag's own
local context (bound variables of `∀`/`fun` are there) with `inferType` and `ppExpr`; a failure gives an
empty type rather than no hover. The answer (`GoalTermHover`) carries the kind's word, the constant's full
name or the local's user name, the type, the docstring (`findDocString?`) and, for a constant, its
definition (the first `declTargets` target, resolved as `definitionAt` resolves it). Nothing is computed
per span on cursor moves: one `hoverGoalTerm` per explicit hover.

In the UI the bridge passes the width it asked goals with, so the engine re-prints exactly the shown text.
With the infoview focused, Left/Right on a row with spans move a span cursor (on a toggle row they fold
as before); F4 (not in the macOS app) or Ctrl-K Ctrl-I hovers the span under it, else the row's first span; Enter on a `const`
span jumps to its definition (`NavKind.goalHover … (jump := true)`, through the navigation stack,
read-only outside the workspace), on another span hovers; a click selects and hovers, Ctrl-click on a
`const` jumps; in the GUI the 600 ms mouse rest (`RunNav.hoverRestMs`) also fires over a span. The box
(`name : type` in bold, `(kind) defined in File.lean:L (Module)`, then the docstring, the definition line
first so the 8-row cap never cuts it) is placed below or above the infoview row, inside the infoview plus
the text area to its left; it hides when the row scrolls out, and Esc or any key closes it.

### When the infoview asks for goals

`EngineBridge.goalsStep` runs on every tick of the UI thread (`Hooks.pollGoals`), not only in the 100 ms
engine poll: a cursor move is asked for in its own frame, and an answer is shown in the first frame after
it lands. `pollGoals` reads no engine status (that is `poll`'s: reading it takes the supervised engine's
one-shot note); it decides from what the last poll saw and the refs that change between polls (an op in
flight, an unsent edit, a tab switch).

- **Key.** A request is for (position, op epoch, width): the pinned position when pinned, the epoch moving
  with every edit, restart and switch, the width `max 28 infoWidth`.
- **Pace** (`GoalsPace`, pure). A move from rest (the previous key had stayed at least `goalsRestMs`,
  50 ms) is asked for at once; a move within 50 ms of the previous one waits until the cursor has rested
  50 ms, and only that position is asked for. One request is in flight at a time, so a held arrow key never
  queues requests and a newer position replaces one not yet asked. VS Code's infoview waits its
  `lean4.infoview.debounceTime` (50 ms by default) after every move, the first included; IDEiL uses the
  same rest for a moving cursor and none for a single move.
- **While the file is checked.** The goals of a position the engine has passed (`goalsReached`: its
  progress line is below the position's line) are asked for and shown at once; at a position not reached
  yet the infoview shows `Waiting for Lean…` (`waitingGoalsNote`) once instead of the old goals, and asks
  when the progress passes it. While the engine does not hold the current text (an op in flight, an
  unsent edit, a switch) the goals stay, marked `(updating…)`. A request made while elaborating is made
  once more when the engine is idle, so a mark added at the end ("goals accomplished") shows.

With `IDEIL_GUI_TRACE=1` each step of a request logs one `fgo` line on stderr with its time, which the
parity runner uses to split a cursor move's latency.

### Completion

`completionsAt pos maxItems resolveTop` runs the toolchain's `handleCompletion`, ranks, truncates to
`maxItems` and resolves the first `resolveTop` items with `handleCompletionItemResolve` in the same request
context (which fills `detail?` with the type). Lean's 4.35 completion filters identifier candidates by
subsequence match and leaves ranking to the client, as LSP allows, so IDEiL ranks
(`sortCompletions`): by `sortText?` first (so a server that sets it wins), then a match tier of the
label's last component against the typed component before the cursor (`matchTier`: 0 prefix, 1
case-insensitive prefix, 2 substring, 3 other subsequence), then label length, then label. Ranking before
truncating keeps the best matches: by label alone `Nat.su` would list `add_le_of_le_sub…` before `succ`.

Labels are relative to the typed namespace (`Nat.su` gives `succ`), so for an item without a `textEdit?`
the replaced range is the identifier component around the cursor (`identComponentAt`: identifier
characters on both sides, stopping at `.`); an item with a `textEdit?` uses it. Kinds map from LSP
(`completionKindOf`): a keyword with documentation is a tactic, Lean's `event` items are theorems.

In the UI (`Ideil/UI/Completion.lean`, `RunNav.lean`): Ctrl-Space always asks; the automatic trigger is
`.` right after an identifier character or the second character of an identifier component, never in a
comment, string or character literal and never in a read-only tab (`autoCompleteOk`). The bridge waits
150 ms after first seeing a request's id, and every edit inside the word replaces the request, so the
engine is asked once typing pauses. The client filters the answer while the user types: label-prefix
matches first (ignoring case), then the other fuzzy matches, each group in the engine's order. Accepting
replaces `[start, cursor)`, where `start` is the item's `replace?` start when it is on the cursor line,
else the component's start, and the end is always the cursor (the engine's stop is stale once more was
typed). Enter on an untouched popup whose selected item is exactly the typed word inserts a newline, as
in VS Code. On the external engine the same ranking and kinds are applied to the server's items.

### Code actions

`codeActionsAt range` (`CodeActions.lean`) runs `handleCodeAction` (every registered provider: core's
`Try this` and `#guard_msgs`, Mathlib's and Batteries' through the environment), resolves lazy actions
with `handleCodeActionResolve` in the same request context, under the goal timeout (an `update` cancels it
and the answer is `#[]`). Each LSP action is normalised (`normalise`): the edits for this document from
`changes?` and `documentChanges?`, converted from UTF-16 to codepoints and sorted descending. An action
stays in the list with `unavailable?` set when it edits another file (or creates, renames or deletes one),
when two of its edits overlap, when its provider disabled it, or when it has no edit at all (a
command-only action); its edits are then cleared.

IDEiL adds two actions of its own:

- **Prefix unused variable** (`unusedVariableActionsOf`): one per visible diagnostic tagged
  `unusedVariable` that meets the range (ranges meet inclusively, so a cursor `p-p` hits a diagnostic
  containing `p`), kind `quickfix`, preferred, inserting `_` at the name's start; skipped when the name
  already starts with `_`. With asynchronous elaboration the linter's hint also reaches the toolchain's
  `Try this` provider; the identical edit is dropped (`sameAsUnusedFix`).
- **Try exact? here** on every `sorry` written in the source (tactic or term). For a range wider than the
  cursor it is only listed (`runAt?`, no edit, nothing runs); for an empty range on the `sorry` (choosing
  the action) `exact?` runs at the `sorry`'s goal in the command's final context, bounded by
  `exactTimeoutMs` (6 × goal timeout) and cancelled by an edit, and its `Try this` suggestions are the
  answer; nothing found leaves the action unavailable with `exact? found nothing`. On lean-beam the same
  action comes from `$/lean/todo` and `$/lean/runAt`, which runs `exact?` without changing the file.

Lean's fix for an unknown identifier (add the import, `FileWorker.handleUnknownIdentifierCodeAction`) is
not offered: it asks the language server's watchdog for its index of the project's modules
(`$/lean/queryModule`), which an engine that runs the elaborator itself does not have.

The bridge asks for the whole cursor line, so a fix anywhere on it shows. In the UI (`CodeActions.lean`)
the reducer counts edits per document (`EditorDoc.editGen`, one hook line in `State.update`) because it
does not see the bridge's versions; an answer is stored with its line and generation and shown only while
both are the cursor's. The automatic request goes out once the cursor's (line, generation) has rested
300 ms (`debounceMs`), each pair once, and takes the single navigation slot only when it is free: the
latest request was answered, is itself a code-action request, or is older than 5 s (`slotTimeoutMs`), and
no completion is pending. The lightbulb sits in the marker cell of the cursor line (TUI `*`, GUI `✦` or a
codicon with pixel chrome; a two-cell colour emoji is not used), last in the marker chain after
diagnostics, progress and git. The status bar keeps `N fixes (Alt-Enter)` by shortening the path and
dropping optional check details. The verdict and its qualification take priority on a narrow bar.
The file menu still uses the full path.
Quick Fix is Alt-Enter in the terminal and Ctrl-. or Cmd-. in the GUI, also in the palette, the Edit menu
and the text context menu; while the find bar's replace row is open, Alt-Enter is Replace All. The pick
lists preferred actions first, then the engine's order; an unavailable row shows its reason. Applying
runs `applyTextEdits` inside one edit with undo groups broken before and after (one Ctrl-Z reverts), puts
the cursor at the end of the first edit in the document, and says `Applied: <title>`.

### Navigation

**Engine side** (`GoTo.lean`). `definitionAt` mirrors `Lean.Server.locationLinksOfInfo` (term, field,
option, doc-elaborator, delaborator and error-name info, `import` commands, the elaborator fallback) but
produces module-plus-range targets and resolves the module to a source file with `Ideil.Engine.SrcPath`
from the roots IDEiL chooses (Lake's `LEAN_SRC_PATH`, else the root and `.lake/packages/*`, and the
toolchain's sources), each root tried on its own (`SrcPath.resolve?`), so a root with a folder named like
the package but without the file does not end the search. A module whose source is not found is still
returned with `path := ""`, which the UI shows as `Definition is in module M (source not found)`.
`referencesAt` and `renameAt` use `findModuleRefs` on the elaborated commands of this file. `symbols` runs
the toolchain's `handleDocumentSymbol` with `doc.cmdSnaps` set to the finished commands, so its wait
returns at once and nothing is copied from the server.

All four use the finished snapshots (`finishedSnaps`): every command once the current version is fully
reported, the finished prefix while it is still elaborating. After idle the prefix alone is not used: a
fresh `EditableDocument`'s lazily bound command tasks may not be marked finished when the request is
made. Semantic tokens use the same rule (`Tokens.lean`, `computeSemanticTokens`, decoded from the LSP
delta encoding in UTF-16 units into codepoint tokens).

**UI side** (`RunNav.lean`, `State/Nav.lean`). Every request is one `State.navReq?` (`NavRequest` with a
fresh id; the latest wins). The bridge starts each new id once, when the engine holds the current text
(no op in flight, no unsent edit), at most one request of each kind at a time, and returns the answer with
its op epoch. `applyEngineUpdate` only queues answers (`navInbox`); the next tick (`navTick`) handles them
with the whole reducer, so an answer can emit commands such as `Cmd.openFile`. An answer counts only for
the latest id (hover also needs the same cursor; completion the cursor still in its word). Rename edits
are dropped when an op ran or an edit is pending since the request (`Rename cancelled: the file changed`).

- **Go to Definition** (F12, Ctrl-click; Ctrl-] outside the macOS app): a target in the open file moves the cursor; any other
  opens it, read-only when outside the workspace root (both path spellings compared, so a path
  through a symbolic link and its resolved path agree); several targets open a filterable list. Every jump is pushed on the navigation
  stack.
- **Hover** (Ctrl-K Ctrl-I, F4 outside the macOS app, the GUI's mouse rest of 600 ms on an identifier): the signature rows, then
  the docstring with its Markdown rendered, in a box of at most `maxRows` rows, ending with a `Go to
  Definition` link row when the definition is known; the wheel scrolls a box whose text was cut; any
  key, edit, movement or press closes it.
- **Rename** (F2): the prompt is pre-filled with the word under the cursor; the edits go through one edit
  (one undo step). It renames in the open file and counts the other files that name the identifier.
- **Outline** (Ctrl-Shift-O in the GUI, Ctrl-T outside the macOS app, `@` in quick open): `Loading symbols…` until the answer, `No symbols` when empty;
  labels indented by depth.
- **A request the engine cannot answer** gets an empty answer and, for an explicit request, the engine's
  message; a tab without an engine answers `No engine for this file (…)` at once.

**Find All References** (Shift-F12) waits for the checked file. The embedded engines answer from the
finished commands only, so during a re-elaboration a position past the finished prefix would have no
references, shown as final. `EngineBridge.poll` therefore starts a references request only when the
engine is idle; until then the bridge keeps it itself (`Local.refsWaiting`, because automatic requests
take the single navigation slot meanwhile) and the message says `Finding references when the file is
checked…`. The reducer takes the answer of the latest references request (`State.refsReqId`) even when
another request holds the slot; a newer references request replaces the waiting one, and a tab switch
drops it.

The other files' uses come from the built modules' `.ilean` files, as Lean's server answers them
(`Ideil.Project.IleanRefs.find`, `Ideil.Project.Ilean`). After the engine's in-file answer the bridge asks
the same engine for the definition at the position and turns it into the `.ilean` identifier: for a
definition in another module, the declaration of that module's `.ilean` whose name starts on the
definition's line; for one in the open file, the declaration named by the text at the definition, on the
same line, or the nearest such line when the file changed since its build. A declaration of the
workspace's own package is searched for in the workspace's modules only (no package imports the
workspace); a package's declaration in the workspace's and every package's modules; the toolchain's own
`.ilean` files are not read, so a core constant falls back to counting the other files by text. Each
candidate file's bytes are searched for the identifier's key (`mentions`, a Horspool search) and only the
files that contain it are parsed, with Lean's own `Lean.Server.Ilean` format and parser, through the JSON
nesting cap. The References tab lists the open file's rows first (the engine's live answer), then the
other files' rows grouped by file (files sorted by path, each by position). A file whose source is newer
than its `.ilean` is marked `(edited since its build)` and listed with its stored positions; a package's
file opens read-only. The message counts references, files, stale files and the workspace's modules that
are not built (`12 references in 4 files (Enter jumps)`, `; 1 file edited since the build (lines may have
moved)`, `; 130 modules not built (their uses are missing)`). There is no cap on the rows. Positions in an
`.ilean` file are LSP positions (0-based lines, UTF-16 columns) until a caller converts them with the
line's text (`colOfUtf16`). On the external engine references come only from the server
(`projectReferencesAt`, every file it indexed), never mixed with the `.ilean` reader's rows.

### Syntax highlighting

**The lexer** (`Ideil.Lang.Lex`, pure, no `Lean.*` import) lexes one line from a carried `State` and
returns spans (codepoint columns, half-open, sorted, disjoint) and the end state. **The cache**
(`Ideil.UI.HighlightCache`, one per document) keeps the start state of every line:

- lines `[0, valid)` have exact end states; the rest is a stale copy kept for early convergence;
- `invalidateFrom`, called from `State.edit` with the new lines, finds the first changed line and the
  common suffix (pointer-equal strings make that one comparison per line), splices the start states so the
  unchanged suffix keeps its states, and lowers `valid`; taking the new lines (not only the first edited
  line) splices a multi-line paste correctly;
- `ensure lines upTo` first re-syncs with the same diff (so undo, redo and reloads that bypass
  `State.edit` are caught), then lexes `[valid, upTo]` and stops early when a re-lexed end state equals the
  stored one at a line at or past `dirtyEnd`, the first line from which the stored chain is consistent
  (the end of the replaced region, or one past the last line lexed when an `ensure` stopped without
  converging). Without that second rule a later edit could converge against states never recomputed (a
  block comment opened far below);
- `State.prepareFrame` is the only place that lexes: it runs `ensure` up to the last visible row and the
  cursor line, lexes the visible rows into `hl.vis` with the semantic overlay applied, and computes the
  bracket pair; `render` only reads `hl.vis`, and ignores it when an edit came after the last
  `prepareFrame` (plain text for that frame rather than shifted colours). `App.tickOnce` calls it for both
  shells.

**Layers** (`View.drawEditorRow`, later wins): the editor base, the current-line background, the lexer
kind's style (`Theme.token`), semantic kinds, trailing-whitespace background (not on the cursor line),
selection, find matches, the bracket pair (bold and `bracketMatchBg`), the pending abbreviation
underline, then diagnostics: always underlined, errors and warnings in the severity colour; information
keeps a token's colour. A diagnostic keeps the cell's bold and italic. Keywords are bold as well as blue.
A terminal with fewer than 256 colours gets the hand-picked `Theme.dark16` rather than a quantised Dark+
(quantising sends comments and strings to the same grey); no token there uses plain red, which is the
error colour.

**Semantic tokens** (`SemLines`). The bridge records the lines of every text it hands to the engine
(`Local.sentLines`) and asks for tokens, single-flight, on the busy-to-idle transition and every
`progressiveAfterMs` (1 s) while busy (less often on large files: every second per 5,000 lines), only when
no op is in flight; an answer whose op epoch moved or that arrives during a switch is dropped. At draw time
a line's tokens are used only while its stored text equals the current line (`SemLines.forLine`); else,
when the line count changed by `k`, line `L - k` is tried; else the line is lexer-only until the next
answer. Tokens never recolour comments, strings, characters or numbers (`Lex.overlay`).

**Comments inside attributes.** A docstring inside an attribute (`@[blueprint (statement := /-- … -/)]`)
must be coloured as a comment and seen by the math preview, which reads the lexer's `comment` and
`docComment` spans. The line state for a comment carries the attribute's bracket depth: `State.blockComment
(depth : Nat) (doc : Bool) (attr : Nat := 0)`, `0` for a comment in code. Every reader that asks "is this
line inside a block comment?" matches `.blockComment ..` and needs no change; when the comment closes the
line goes on in the attribute (`State.attribute d`). Inside an attribute, block comments get `comment`,
doc comments `docComment` (nesting included), line comments `comment` to the line's end; string literals
are stepped over when counting brackets and looking for comment openers, so `@[deprecated "use [x]"]` does
not end the attribute, and brackets inside a comment do not count. Start states the lexer never produces
itself (`.attribute 0`, `.blockComment 0 …`) push no empty span: the line goes on in code or in the
attribute. A new constructor (`attrComment`) or a comment inside `State.attribute` were rejected: every
`.blockComment ..` match, in the math scanner and elsewhere, would need a second arm.

**Brackets** (`Ideil.Edit.Brackets.matchAt`): with the cursor on or just after a bracket of
`()[]{}⟨⟩⦃⦄«»`, the partner of the same pair, skipping brackets inside comments, strings and character
literals on both ends, scanning at most `maxLines` lines. Lines above the cursor are lexed from the cache's
exact prefix, lines below carry the state forward from the cursor line, so stale entries below the screen
are never trusted. A line too long to tokenise counts every bracket and reads at most a bounded number of
codepoints.

### Declaration heads

`Ideil/Lang/LeanDecl.lean` is one table of the words that start a Lean declaration and of the modifiers
before them, shared by project search's Go to Symbol (`Search.declaredName?`), the Sorries tab
(`Sorries.declName?`) and the outline's byte scanner (`Outline.leanSymbols`), so the three agree on what
a declaration is:

- `declKeywords`: `def theorem lemma abbrev instance structure class inductive coinductive opaque axiom
  example irreducible_def` (Lean 4's declaring commands plus Mathlib's `lemma` and `irreducible_def`);
- `modifiers`: `private protected public noncomputable unsafe partial nonrec meta scoped local` (with the
  module system's `public` and `meta`);
- `head? line`: attributes `@[…]` (also over several words) and modifiers skipped, then a keyword; `class
  inductive` is one keyword and `instance (priority := n)` skips its priority; the name is cut at `.{`,
  `(`, `{`, `[`, `:`; nothing left is unnamed. `Search.declaredName? = head?.name`, `Sorries.declName? =
  head?.name.getD keyword` (an unnamed `instance :` is `instance`, an `example` is `example`).

So `meta def foo`, `local instance bar`, `coinductive Stream'`, `irreducible_def baz`, `class inductive Q`
and `instance (priority := 100) inst` all name their declaration in all three. Syntax highlighting keeps
its own, larger list (`Lex.keywords`: every keyword, not only declaration heads). None of the three knows
`elab`, `macro` or `syntax` declarations or `mutual` heads.

### Looking a declaration's source up by name

The blueprint viewer shows a declaration's highlighted source by name. The lookup is
`SubVerso.Module.Decl.Module.findDecl? mod n (pos? := none)` in IDEiL's SubVerso fork (pinned in
`generator/lake-manifest.json` and `manual/lake-manifest.json`), used by VersoBlueprint's declaration
sources. Three steps, generic over the extracted module data:

1. the item whose `defines` contains `n`, private names compared by their user names;
2. otherwise, when a position is given, the item whose source range contains it: anonymous instances
   (their `instance` command), derived instances (the `deriving` clause or command), constructors and
   recursors (the structure) are found this way; callers with an environment pass the position Lean
   recorded (`Lean.findDeclarationRanges?`);
3. otherwise the item that defines the nearest proper prefix of `n`: `Point.mk`, `Point.rec`,
   `Point.casesOn` map to the structure, an equation lemma `f.eq_1` to `f`.

The position step comes before the prefix step because it is ground truth when the caller has an
environment; otherwise a theorem `Point.add_x` without a `defines` entry would be attributed to `structure
Point`. `owner?` records which name matched (`none` when matched by position), so a consumer can tell an
exact match from an attribution. `defines` and the JSON format are unchanged: Verso uses `defines` for
definition-site links, and the position parameter gives callers with an environment the same coverage as
adding every generated constant would.

### Per-type languages

`Ideil.Lang.Lang` is `lean | markdown | toml | json | yaml | shell | python | text`; `Lang.ofPath` picks
it from the lowercased extension, with `lakefile.lean` (Lean), `lakefile.toml` (TOML),
`lake-manifest.json` (JSON) and `lean-toolchain` (plain text) matched first. Only `lean` has an engine
(`hasEngine`); `lean` and `markdown` keep the `\alpha` abbreviations (`abbrevs`); `commentPrefix` and
`isProjectConfig` (saving a Lake project file says once that Restart Engine reloads the search path)
complete it.

- Six scanners (`MarkdownLex`, `TomlLex`, `JsonLex`, `YamlLex`, `ShellLex`, `PythonLex`, with
  `ScanUtil`) emit the lexer's kinds. A Markdown fence with info `lean` or `lean4` is lexed by the Lean
  lexer with its state carried inside the Markdown state; other fences are strings.
- `Ideil.Lang.Scan` dispatches `scanLine lang st line` and keeps a per-language `Cache`; the highlight
  cache resets on a language change and applies the semantic overlay only when `hasEngine`. Brackets use
  the Lean lexer's state (`startOfLean`).
- A tab whose language has no engine stays editable and gets no engine at all: `EngineBridge.noEngineFor`
  includes `!lang.hasEngine`, so no worker is started; the engine item says `engine: -`, the infoview
  `(Markdown file; no engine)`, navigation `No engine for this file (Markdown)`.
- `Ideil.UI.Outline.symbols` gives such tabs an outline: Markdown headings with depth and ranges, TOML
  tables (depth by dots), Python `def`/`class` by indentation, shell functions, YAML top-level keys; none
  for JSON and plain text.
- The status bar's language item (`{} Lean 4`, `{} Markdown`, …) and the palette's Change Language Mode
  (`Command.changeLanguage`, `RunLang`) set the tab's language; accepting resets highlighting, symbols,
  semantic tokens and diagnostics and attaches or detaches the engine. The plain terminal status bar
  shows ` | <name>` only for non-Lean tabs.
- Verso blueprint chapters are `.lean` files and stay Lean: engine-attached, with abbreviations.

## Alternatives considered

- **The goal diff by unions of free variables** (a hypothesis inserted when none of its variables was in
  any goal before, and so on): almost every tactic replaces the main goal with a fresh metavariable, so
  this rule marks every goal before a tactic removed and every hypothesis after a closing `exact`; term
  goals, which have no before or after, get every hypothesis removed. Mirroring `diffInteractiveGoals` gives VS
  Code's marks. Reading parent links in the displayed context, as Lean's infoview code does, marks every
  replaced goal removed before the tactic; IDEiL reads them after the tactic in both modes.
- **`pp.tagAppFns`** for application heads: it changes the printed text (no field notation).
- **Polling the whole bridge every tick** for goals: `poll` reads the status, the diagnostics, the pool and
  the build; the goals need two refs. **No wait at all, the single flight alone**: a held key would ask for
  about every other position.
- **Sorting completion by label then truncating**: drops the best matches.
- **Waiting inside the engine for references** (blocking `referencesAt` until the file is checked): holds a
  request task for as long as the file takes, the goal timeout would cut it, and both IDEiL engines would
  need it; the bridge already knows when any engine is idle. **Waiting only for the snapshot that covers the
  position** (as a hover does): uses after the position are part of the answer.
- **Returning the `.ilean` identifier from the engine**: would change the protocol and the worker; the
  definition answer already identifies the declaration (its module and the line its name starts on are
  what the defining module's `.ilean` records).
- **Loading every `.ilean` into memory**, as Lean's watchdog does (Measurements): rejected for its cost;
  candidate files are found by their bytes first.
- **Staleness by Lake's trace hashes** rather than modification times: the trace format is Lake's
  internal; "edited since the build" is what a modification-time comparison says.
- **The external engine's `.ilean` reader** on other toolchains: the format can change between
  toolchains; the server's own answer is exact for its toolchain.
- **Ansi quantisation of Dark+ for 16-colour terminals**: comments and strings both quantise to grey.
- **A separate `setLanguage` pick action**: a `String`-payload command keeps the command list
  dependency-free and needs no new hook.

## Measurements

Where a figure below names no machine or no date, it was not recorded.

**Goals after a cursor move** (parity metric M7: ten moves between lines 60 and 61 of the Rokicki
project's `PartialSums.lean`, from the move to the goals drawn, five runs; the bridge's `fgo` trace and the
frame trace split it). With the goals asked only in the 100 ms engine poll: median 197.7 ms (p95 203.8,
load 9–13), about 92 ms from the move to the request and about 100 ms from the answer to the screen, the
supervised worker's answer itself about 5 ms. With goals asked on every tick: median 39.2–51.7 ms (p95
64–74, load 3–12); the request 0.2 ms after a move from rest and 50 ms inside a burst, the engine's answer
4.6 ms median, the answer to the screen 10 ms median. VS Code's median on the same moves is 91 ms;
`scripts/parity.sh` fails M7 above it in a run that opened the project (`--rok`, `--only m7`).

**Highlighting a large file** (Apple Silicon, `ideil-test`). A 50,000-line buffer generated in the test (an
8-line template of dense Lean: `theorem … := by simp`, a doc comment, an `s!` string with holes, an
attribute, numbers, Unicode), cursor on the last line: `prepareFrame` and `render` take 83–85 ms for the
first frame, which must lex all 50,000 lines once, and 0–1 ms for the frame after a keystroke there.

**Loading every `.ilean` file** of a PrimeNumberTheoremAnd copy: 9,259 files, 155 MB of JSON; parsing all
of them with Lean's own parser took 14 s in the interpreter and 1.4 GB resident.

## What is tested and what is proved

Tested:

- `tests/engine/run.sh` with the fixtures of `tests/engine/fixtures/`: goals (`*.goals.*`), structured
  goals (`*.goals2.*`), spans (`*.goals2spans.*`, under `IDEIL_SPANS_CHECK=1`), hover inside goals
  (`*.hovergoal.*`), hover, definition, references, rename, symbols, tokens, completion
  (`features.complete.37_24.expected`), code actions (`actions.*`, `sorryaction.*`, `sorryterm.*`), each
  in the embedded and supervised engines against the expected file and against each other.
- `LeanTests/Engine.lean` (`ideil-engine-test`): `flatten`, `ppExprSpans`, `hoverInExpr`, the JSON round
  trips of `GoalPart`, `GoalTermHover`, `CodeAction`, `normalise`, the unused-variable action.
- `LeanTests/Unit.lean` (`ideil-test`): `HighlightTests` (cache convergence, splices, undo resync, block
  comments, colours, the 16-colour theme, brackets, the semantic overlay and its stale rule, the 50k
  timing), `InfoviewTests`, `InfoviewMouseTests`, `GoalHoverTests`, `CodeActionsT`.
- `LeanTests/GoalTiming.lean` (the pace, one move, a burst, a held key), `LeanTests/GoalsWhileChecking.lean`,
  `LeanTests/GoalsSlowTail.lean`, `LeanTests/FindReferences.lean`, `LeanTests/ExternalNav.lean`,
  `LeanTests/LeanOutline.lean`, `LeanTests/SharedHelpers.lean` (the declaration-head table),
  `LeanTests/AttrMath.lean` (attribute comments; a property test lexing random lines from every kind of
  start state: spans in bounds, non-empty, ordered, disjoint), `LeanTests/PerTypeLanguages.lean`,
  `LeanTests/GuiFeatures.lean`, `LeanTests/CellPagesPixel.lean` (the pixel infoview body),
  `LeanTests/WorkspaceSymbols.lean`.
- Scenarios `tests/scenarios/29_highlight_colours.txt`, `30_current_line_bracket.txt`,
  `35_infoview_sections.txt`, `36_infoview_pin_scroll.txt`, `45_nav_external.txt`,
  `60_infoview_mouse.txt`, `67_goal_hover.txt`, `71_code_actions.txt`, `79_language_modes.txt`,
  `truecolor_env.txt`; GUI scripts `tests/gui/goal_hover.txt`, `tests/gui/infoview_click.txt`
  (`scripts/gui-regress.sh`), `tests/gui/lang_mouse.txt`; `tests/pty/test_engine_ui.py` (goals pane).
- The declaration lookup is tested in the SubVerso fork's own suite, not in this repository.

Proved: nothing in this note is proved in `proofs/`.

## Known limits

- A hover asked while the goals are stale (the engine re-elaborated after they arrived) may describe the
  new goals' term at the same coordinates; the UI does not refuse it.
- Completion ignores `isIncomplete`: the client filters the first answer and does not ask again while the
  popup is open.
- Rename edits the open file only; references and rename in the embedded engines cover the open file from
  the engine and the other files from built `.ilean` files, so uses in modules that are not built are
  missing (the message counts them).
- Lean's unknown-identifier action (add the import) is not offered by IDEiL's own engines.
- The lightbulb is not drawn on a line whose marker cell holds a diagnostic, which is where most fixes
  are; the status part is the reliable hint there.
- Pins are not shifted by edits above them.
- Bracket matching in non-Lean files uses the Lean lexer's state, so brackets inside TOML or JSON strings
  may match; word-at-cursor lookups for navigation and the context menu also lex as Lean.
- Multi-line strings inside attributes are not tracked: an unclosed string runs to the line's end.
- The declaration-head table knows no `elab`, `macro`, `syntax` or `mutual` heads.
