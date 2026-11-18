/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Lsp
import Lean.Server.Utils
import Ideil.Kernel.Types

/-!
# Engine interface

An `Engine` elaborates one Lean document and answers questions about it: diagnostics, goals,
hovers, definitions, completions, semantic tokens, the outline, references and renames,
declaration status, code actions, kernel checks and the scratchpad. Three implementations exist:

* `Ideil.Engine.Embedded`: elaborates in this process through `Lean.Language.Lean.process`.
* `Ideil.Engine.Supervised`: runs the embedded engine in a child process (`ideil-engine --serve`,
  `Ideil.Engine.Worker`) and replaces that process when it would import again; it answers every
  field the embedded engine answers.
* `Ideil.Engine.External`: drives Lean's own language server (`lean --server`, with lean-beam's
  plugin on 4.36 and newer) over LSP; it answers every field the server has a request for
  (`Ideil.Engine.External.Nav`, `Ideil.Engine.Beam`), and the features only IDEiL's own engine has
  say so (`Ideil.Engine.External.Limits`).

Every field after the first eight has a default that answers "unsupported" (`none`, `#[]`), so an
engine implements what it can and the editor degrades gracefully.

## Main definitions

* `Engine`: the interface, a structure of `IO` functions (closures over the engine's state).
* `Pos`, `Range`: positions in codepoints, and their conversions to UTF-8 offsets and LSP
  positions (`Pos.toUtf8`, `Pos.ofLsp`, …).
* The answer types: `Diagnostic`, `Goals`, `StructuredGoals`, `HoverInfo`, `Location`,
  `Completions`, `Tokens`, `Symbol`, `DeclStatuses`, `AuditDecl`, `GoalTermHover`, `CodeAction`.
  They are plain data with JSON instances, so the supervised engine sends them over its pipe
  unchanged.
* The scratchpad's fixed answers (`scratchNotReadyMsg`, `scratchTimeoutMsg`, …) and
  `guardEmbeddedScratch`, which refuses code-running commands in the editor's own process.

## Threading contract

Every field of `Engine` is safe to call from a single UI thread. Calls never hand out internal
mutable state; elaboration happens in background tasks. `openDoc`, `update`, `status` and
`diagnostics` never block on elaboration. `goalsAt` and `waitIdle` block at most for their
timeout. `restart` and `shutdown` may block briefly (process teardown, at most a few seconds).

*Query* fields (`goalsAt`, `hoverAt`, `definitionAt`, `completionsAt`, `semanticTokens`,
`symbols`, `referencesAt`, `renameAt`, `goalsStructuredAt`, `declStatus`, `auditDecls`,
`hoverGoalTerm`, `codeActionsAt`) may be called concurrently from several background tasks.
*Mutations* (`openDoc`, `update`, `restart`, `shutdown`) are single-threaded: call them from one
thread only. For the embedded engine this holds because the snapshot tree is immutable, every
request gets a fresh `EditableDocument` and fresh Meta state, and the only shared writes are
`IO.Ref` sets. An `update` cancels the embedded engine's in-flight requests (they then answer
`none`).

## Positions

`Pos` is a 0-based line and a 0-based *codepoint* column (not UTF-8 bytes, not UTF-16 units).
Lines are split on `\n`; the engines normalise `\r\n` to `\n` before elaborating, which keeps
logical line and column numbers.
-/

namespace Ideil.Engine

/-- 0-based line, 0-based Unicode codepoint column. -/
structure Pos where
  /-- The 0-based line. -/
  line : Nat
  /-- The 0-based column, in codepoints. -/
  col : Nat
  deriving BEq, Repr, Inhabited, Ord, DecidableEq, Lean.ToJson, Lean.FromJson

instance : ToString Pos := ⟨fun p => s!"{p.line}:{p.col}"⟩

/-- Half-open range `[start, stop)`. -/
structure Range where
  /-- The first position inside the range. -/
  start : Pos
  /-- The first position after the range. -/
  stop : Pos
  deriving BEq, Repr, Inhabited, Ord, Lean.ToJson, Lean.FromJson

/-- A diagnostic's severity; LSP's `information` and `hint` both map to `info`. -/
inductive Severity where
  /-- An error (also a message without a severity). -/
  | error
  /-- A warning. -/
  | warning
  /-- Information or a hint. -/
  | info
  deriving BEq, Repr, Inhabited, Ord, Lean.ToJson, Lean.FromJson

instance : ToString Severity where
  toString
    | .error => "error"
    | .warning => "warning"
    | .info => "info"

/-- What Lean tagged a message with (read from the `Lean.Message` before conversion).
`goalsAccomplished` messages are silent: they are never in `Engine.diagnostics`. -/
inductive DiagTag where
  /-- The silent message Lean logs on a declaration whose proof is complete. -/
  | goalsAccomplished
  /-- A declaration uses `sorry`. -/
  | hasSorry
  /-- Unsolved goals (`Tactic.unsolvedGoals`). -/
  | unsolvedGoals
  /-- The unused-variables linter's warning. -/
  | unusedVariable
  /-- A deprecation warning. -/
  | deprecated
  deriving BEq, Repr, Inhabited, Ord, Lean.ToJson, Lean.FromJson

/-- One message of the elaborator, in this document's codepoint positions. -/
structure Diagnostic where
  /-- Full semantic range of the message (not truncated to one line). -/
  range : Range
  /-- The message's severity. -/
  severity : Severity
  /-- Plain-text message; may contain newlines. -/
  message : String
  /-- Lean's tag on the message, if it is one IDEiL cares about. -/
  tag? : Option DiagTag := none
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/--
Goals at a position. `goals = #[]` means "no goals" (proof finished there).
Each entry is the usual pretty-printed `h : t ⊢ goal` text.
-/
structure Goals where
  /-- The goals, each pretty-printed with its hypotheses. -/
  goals : Array String
  /-- True when no tactic goal was found and this is the expected type of the
  term under the cursor instead (one entry). -/
  isTermGoal : Bool := false
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- An engine's state as the status bar shows it (`Engine.status`). -/
structure EngineStatus where
  /-- Elaboration of the current version is still running. -/
  busy : Bool
  /-- 0-based line where elaboration is currently happening, if known. -/
  progressLine : Option Nat
  /-- Last engine-level failure (crashed server, exception in elaboration driver). -/
  lastError : Option String
  /-- Human-readable engine name, e.g. `embedded` or `lean --server (pid 123)`. -/
  label : String
  /-- One-shot note for the message line (`worker restarted at N MB`); cleared once read. -/
  note? : Option String := none
  /-- The current document's worker stopped and answers nothing until the document is edited
  (the external engine: imports that do not build, or a crash every time it starts): its
  diagnostics are final, and it is not checked. -/
  stopped : Bool := false
  /-- The document version whose check this engine states as finished: said by the running
  engine about the version it was last given (for a child process, received from the live child
  for that version), never inferred from `busy = false`. `none` while it elaborates, before any
  document, after an engine-level failure, and whenever the engine does not run (its worker
  ended, was replaced and has not answered yet, or the engine was shut down). A document is
  shown as checked only on this. -/
  finished : Option Nat := none
  /-- The number of the engine run this status is of (`Engine.runs`): `finished` is the statement
  of that run's process and of no other. A reader that kept the number of an earlier status and
  finds another one knows that everything the engine said before was said by a process that is
  gone (its imports loaded anew since). -/
  run : Nat := 0
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- Whether the build products an engine's current check was computed against are still the ones
on disk (`Engine.inputs`): the `.olean` files of every module the document's header imported,
outside the toolchain's own library, by path, modification time and size as they were when the
header was imported. -/
inductive InputsState where
  /-- The engine does not track its inputs (the external engine), or has no finished header. -/
  | untracked
  /-- All `count` tracked files are as they were when the header was imported. -/
  | unchanged (count : Nat)
  /-- A tracked file changed, went away, or was written while the header was being imported
  (`what`: its module's name). The check describes inputs that are no longer the ones on disk. -/
  | changed (what : String)
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-! ### Editor-feature data -/

/-- Hover at a position: what the language server shows (signature and docstring). -/
structure HoverInfo where
  /-- Lean-code part (type signature / term type), plain text, lines already laid
  out by Lean at 120 columns; may be empty when only a docstring exists. -/
  signature : String
  /-- Docstring (markdown source as written; UI decides how to render). -/
  doc : String
  /-- Source range of the hovered syntax. -/
  range : Range
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- A definition target (`Engine.definitionAt`, `GoalTermHover.defOf?`). -/
structure Location where
  /-- Source file of the target: the open document's path for this file and
  binders, else the module's `.lean` file found by `Ideil.Engine.SrcPath`. Empty
  (`""`) when the module's source was not found; `module?` then still names the
  module, so the UI can say "definition is in module M (source not found)". -/
  path : System.FilePath
  /-- Whole declaration. -/
  range : Range
  /-- The name itself (what the cursor should land on). -/
  selection : Range
  /-- `none` for the current file and for binders. -/
  module? : Option Lean.Name := none
  /-- Produced by the elaborator/parser fallback (`locationLinksDefault`), not by the term. -/
  isFallback : Bool := false
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- A declaration a workspace symbol search found (`Engine.workspaceSymbols`). -/
structure WorkspaceSymbol where
  /-- Its name, as the language server shows it. -/
  name : String
  /-- Its source file. -/
  path : System.FilePath
  /-- The 0-based line its name starts on. -/
  line : Nat
  /-- The column its name starts at, in UTF-16 code units (LSP's): converted with the line's text
  when the declaration is opened. -/
  character : Nat
  deriving BEq, Repr, Inhabited

/-- What a completion item is, as the completion list's icon shows it; mapped from the LSP
item kind. -/
inductive CompletionKind where
  /-- A keyword. -/
  | keyword
  /-- A function, method or constructor. -/
  | function
  /-- A variable. -/
  | variable
  /-- A structure field or property. -/
  | field
  /-- A namespace (LSP's `module`). -/
  | namespace
  /-- A type: class, structure, interface, enumeration or type parameter. -/
  | type
  /-- A tactic (a keyword item that carries documentation). -/
  | tactic
  /-- Anything else. -/
  | other
  /-- A theorem (Lean sends theorems with LSP's `event` kind). -/
  | theorem
  /-- A constant. -/
  | constant
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- The kind's name as the UI shows it (`theorem` and `constant` included). -/
def CompletionKind.name : CompletionKind → String
  | .keyword => "keyword" | .function => "function" | .variable => "variable" | .field => "field"
  | .namespace => "namespace" | .type => "type" | .tactic => "tactic" | .other => "other"
  | .theorem => "theorem" | .constant => "constant"

/-- One completion candidate. -/
structure CompletionItem where
  /-- The text shown in the list (the identifier or keyword). -/
  label : String
  /-- What the item is. -/
  kind : CompletionKind
  /-- Type signature; filled only for the first `resolveTop` items. -/
  detail? : Option String := none
  /-- Text to insert when it differs from `label`. -/
  insertText? : Option String := none
  /-- Range of the partial identifier this item replaces (from Lean's `textEdit?`). -/
  replace? : Option Range := none
  /-- The sort key Lean sent, if any. -/
  sortText? : Option String := none
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- The answer to `Engine.completionsAt`. -/
structure Completions where
  /-- The candidates, already sorted (`sortText?`, then `label`) and truncated to `maxItems`. -/
  items : Array CompletionItem
  /-- Lean's flag: the list is not complete, and typing more may bring other items. -/
  isIncomplete : Bool
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- What a semantic token is, from the LSP token type (`leanSorryLike` is `sorryLike`). -/
inductive TokenKind where
  /-- A keyword. -/
  | keyword
  /-- A variable. -/
  | variable
  /-- A property (structure field). -/
  | property
  /-- A function. -/
  | function
  /-- `sorry` and the like (Lean's `leanSorryLike`). -/
  | sorryLike
  /-- Any other token type. -/
  | other
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- The kind's name (the constructor's). -/
def TokenKind.name : TokenKind → String
  | .keyword => "keyword" | .variable => "variable" | .property => "property"
  | .function => "function" | .sorryLike => "sorryLike" | .other => "other"

/-- One semantic token; `col`/`len` in codepoints, never spanning a newline. -/
structure Token where
  /-- The 0-based line. -/
  line : Nat
  /-- The 0-based start column, in codepoints. -/
  col : Nat
  /-- The length, in codepoints. -/
  len : Nat
  /-- What the token is. -/
  kind : TokenKind
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- The semantic tokens of a document's elaborated prefix (`Engine.semanticTokens`). -/
structure Tokens where
  /-- Sorted by (line, col), non-overlapping. -/
  tokens : Array Token
  /-- Document version the tokens describe. -/
  version : Nat
  /-- Tokens cover the file up to (excluding) this line; later lines are not elaborated yet. -/
  coveredThroughLine : Nat
  /-- The whole file is elaborated, so `tokens` covers all of it. -/
  complete : Bool
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- What an outline entry is. -/
inductive SymbolKind where
  /-- A `namespace … end` block. -/
  | namespace
  /-- A `section … end` block. -/
  | section
  /-- A declaration. -/
  | declaration
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- The kind's name (the constructor's). -/
def SymbolKind.name : SymbolKind → String
  | .namespace => "namespace" | .section => "section" | .declaration => "declaration"

/-- Outline entry, preorder with nesting depth (flat; the UI draws an indented list). -/
structure Symbol where
  /-- The name as the outline shows it. -/
  name : String
  /-- What the entry is. -/
  kind : SymbolKind
  /-- The whole block or declaration. -/
  range : Range
  /-- The name itself (where Go to Symbol puts the cursor). -/
  selection : Range
  /-- Nesting depth, 0 at the top level. -/
  depth : Nat
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- What a span of printed goal text is: the innermost delaborator tag's expression
(`Embedded.kindOfInfo`), or `keyword` for one of `Embedded.spanKeywords`. -/
inductive SpanKind where
  /-- A constant (also the head constant of an application, and a projection's field). -/
  | const (name : Lean.Name)
  /-- A local hypothesis or variable (a free variable). -/
  | «local»
  /-- A keyword of the printed syntax. -/
  | keyword
  /-- A sort (`Prop`, `Type u`). -/
  | sort
  /-- A literal, including a numeral `OfNat.ofNat _ n _`. -/
  | literal
  /-- A metavariable. -/
  | mvar
  /-- Any other tagged term. -/
  | other
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- `[start, stop)` in codepoints on one printed line; a line's spans are sorted and
non-overlapping and never cover leading/trailing blanks (uncovered text has no kind). -/
structure Span where
  /-- The first codepoint column of the span. -/
  start : Nat
  /-- The first codepoint column after the span. -/
  stop : Nat
  /-- What the span's text is. -/
  kind : SpanKind
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- One hypothesis bundle of a structured goal (several names sharing one type). -/
structure Hyp where
  /-- The hypotheses' user names. -/
  names : Array String
  /-- The type, laid out at the requested width. -/
  type : String
  /-- The value of a `let` hypothesis, laid out like `type`. -/
  value? : Option String := none
  /-- The type is a class (an instance hypothesis). -/
  isInstance : Bool := false
  /-- Not in the tactic state before the tactic (shown when the cursor is after it). -/
  isInserted : Bool := false
  /-- Gone in the tactic state after the tactic (shown when the cursor is before it). -/
  isRemoved : Bool := false
  /-- Spans of `type`, one array per line of `type.splitOn "\n"`; `#[]` unless asked
  for (`goalsStructuredAt … (spans := true)`). -/
  typeSpans : Array (Array Span) := #[]
  /-- Spans of `value?`, aligned like `typeSpans`. -/
  valueSpans : Array (Array Span) := #[]
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- One goal of a structured tactic state, as the infoview shows it. -/
structure Goal where
  /-- The goal's case name (`case foo`), if it has one. -/
  userName? : Option String := none
  /-- The hypotheses, in context order. -/
  hyps : Array Hyp
  /-- The target, laid out at the requested width. -/
  type : String
  /-- The marker printed before the target: `⊢ `, or `∣ ` for a `conv` goal. -/
  goalPrefix : String := "⊢ "
  /-- Not among the goals before the tactic (shown when the cursor is after it). -/
  isInserted : Bool := false
  /-- Gone after the tactic (shown when the cursor is before it). -/
  isRemoved : Bool := false
  /-- Spans of `type`, one array per line of `type.splitOn "\n"` (`#[]` unless asked for). -/
  typeSpans : Array (Array Span) := #[]
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- The goals at a position, structured for the infoview (`Engine.goalsStructuredAt`). -/
structure StructuredGoals where
  /-- The goals; empty when there are none left. -/
  goals : Array Goal
  /-- No tactic goal was found: the one entry is the expected type of the term at the position. -/
  isTermGoal : Bool := false
  /-- For term goals: the term's range (the infoview highlights it). -/
  termRange? : Option Range := none
  /-- `goals` is empty and the enclosing declaration carries Lean's (silent)
  `goalsAccomplished` message. -/
  accomplished : Bool := false
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- One text replacement; non-overlapping, sorted by range. -/
structure TextEdit where
  /-- The text replaced. -/
  range : Range
  /-- The replacement. -/
  newText : String
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- What kind of command a declaration is. -/
inductive DeclKind where
  /-- A `theorem`. -/
  | theorem
  /-- A `def`. -/
  | definition
  /-- An `abbrev`. -/
  | abbrev
  /-- An `example`. -/
  | example
  /-- An `instance`. -/
  | instance
  /-- An `inductive`. -/
  | inductive
  /-- A `structure` or `class`. -/
  | structure
  /-- An `axiom`. -/
  | axiom
  /-- An `opaque`. -/
  | opaque
  /-- Any other declaration command. -/
  | other
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- A declaration's state, worst first: `Embedded.classify` picks the first that applies. -/
inductive DeclState where
  /-- Not elaborated yet. -/
  | pending
  /-- An error inside the declaration. -/
  | error
  /-- It uses `sorry` (a `sorry` message, or `sorryAx` among its axioms). -/
  | sorry
  /-- A warning inside the declaration. -/
  | warning
  /-- The proof is complete (Lean's silent `goalsAccomplished` message). -/
  | accomplished
  /-- Elaborated without a message. -/
  | ok
  deriving BEq, Repr, Inhabited, Ord, Lean.ToJson, Lean.FromJson

/-- The kernel's verdict on a declaration. The engines answer `notRun`; the editor fills in the
result of a kernel check. -/
inductive KernelState where
  /-- No kernel check ran. -/
  | notRun
  /-- A check is running. -/
  | pending
  /-- The kernel accepted the declaration. -/
  | verified
  /-- lean4lean replayed the command that declared it and accepted it; the constants it takes
  from imported modules were taken as given, not replayed. -/
  | replayed
  /-- The kernel rejected it. -/
  | failed
  /-- The verified re-check rejected the file without naming a constant of this declaration:
  whether the declaration depends on what was rejected is not known, so it is not shown as
  proved. -/
  | fileRejected
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- The status of one declaration of the document (an entry of `DeclStatuses`). -/
structure DeclStatus where
  /-- As written, never namespace-qualified; mutual members are separate entries;
  anonymous instances are named `instance : C α`. -/
  name : String
  /-- Constants the declaration added, fully qualified (`#[]` for `example`, while
  pending, or on error). -/
  constants : Array Lean.Name := #[]
  /-- What kind of command it is. -/
  kind : DeclKind
  /-- The whole declaration. -/
  range : Range
  /-- Its name (where the cursor goes). -/
  selection : Range
  /-- The elaboration state. -/
  status : DeclState
  /-- The kernel's verdict. -/
  kernel : KernelState := .notRun
  /-- `collectAxioms` over `constants`, sorted, deduplicated. -/
  axioms : Array Lean.Name := #[]
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- The declaration status of a document version (`Engine.declStatus`). -/
structure DeclStatuses where
  /-- Sorted by `range.start`. -/
  decls : Array DeclStatus
  /-- The document version described. -/
  version : Nat
  /-- 0-based; declarations starting at/after this line are `pending`. -/
  coveredThroughLine : Nat
  /-- The whole version is elaborated. -/
  complete : Bool
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- One constant of the file for the Comparator audit (`Engine.auditDecls`). -/
structure AuditDecl where
  /-- Fully qualified. -/
  name : Lean.Name
  /-- What kind of command declared it. -/
  kind : DeclKind
  /-- 0-based line of the declaration (`findDeclarationRanges?`). -/
  line : Nat
  /-- `ppExpr` of the type at width 120 in the final environment, root namespace, no `open`s. -/
  typeText : String
  /-- `axioms.contains ``sorryAx`. -/
  hasSorry : Bool
  /-- `collectAxioms`, sorted, deduplicated. -/
  axioms : Array Lean.Name := #[]
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- Which printed part of a goal a position refers to: the target, the type of hypothesis
`i` (index into `Goal.hyps`, i.e. a bundle), or the `let` value of hypothesis `i`. -/
inductive GoalPart where
  /-- The goal's target. -/
  | target
  /-- The type of hypothesis bundle `i`. -/
  | hyp (i : Nat)
  /-- The `let` value of hypothesis bundle `i`. -/
  | value (i : Nat)
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- What `Engine.hoverGoalTerm` reports for one span of printed goal text. -/
structure GoalTermHover where
  /-- `const`, `local`, `sort`, `literal` or `mvar` (the span's `SpanKind`). -/
  kind : String
  /-- The constant's full name (`const`) or the local's user name (`local`). -/
  name? : Option String := none
  /-- The term's type, `ppExpr` at the requested width. -/
  typeText : String
  /-- The constant's docstring, if it has one. -/
  doc? : Option String := none
  /-- `const`: where the constant is defined (resolved like `definitionAt`). -/
  defOf? : Option Location := none
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- A code action on the current document (`Engine.codeActionsAt`): Lean's providers
(`Try this`, `#guard_msgs`, …) normalised to this document's edits, plus IDEiL's own
unused-variable fix. -/
structure CodeAction where
  /-- The title the menu shows. -/
  title : String
  /-- LSP kind (`quickfix`, `refactor`, …). -/
  kind? : Option String := none
  /-- The provider marked it as the preferred fix. -/
  isPreferred : Bool := false
  /-- This document only, codepoints, non-overlapping, sorted descending by start. -/
  edits : Array TextEdit := #[]
  /-- Why the action cannot be applied (`overlapping edits`, `edits another file`,
  the provider's own `disabled` reason); `edits` is then `#[]`. -/
  unavailable? : Option String := none
  /-- An IDEiL action with no edit of its own (`Try exact? here`): choosing it asks for the
  code actions at this position, where the engine runs the search. -/
  runAt? : Option Pos := none
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- The bound on one `exact?` run of the `Try exact? here` action, in ms. The first search in a
worker builds the library-search tree (Mathlib: about 10 s), so it is six goal timeouts (30 s by
default), not one. -/
def exactTimeoutMs (goalTimeoutMs : Nat) : Nat := 6 * goalTimeoutMs

/-- One Lean engine for one document; see the module docstring for the threading contract.
The first eight fields are required; every later one defaults to "unsupported". -/
structure Engine where
  /-- Open the document and make it the current one (version 0). Most engines hold one document
  and replace it; the external engine keeps the documents opened before (Lean's server keeps a
  worker per open file) until `closeDoc`, and makes one it already holds current again without
  elaborating it. Non-blocking. -/
  openDoc : System.FilePath → String → IO Unit
  /-- Replace the full text; `version` must increase. Non-blocking. -/
  update : (version : Nat) → (text : String) → IO Unit
  /-- The current status (busy, progress, last error, label, one-shot note). Non-blocking:
  reads state only. -/
  status : IO EngineStatus
  /-- Latest known diagnostics for the newest version that has any, sorted by
  range then message. Non-blocking; may be partial while `busy`. -/
  diagnostics : IO (Array Diagnostic)
  /-- Goals at `pos` in the current version. Blocks up to the engine's goal
  timeout (default 5 s); `none` when nothing is there or the timeout hit. -/
  goalsAt : Pos → IO (Option Goals)
  /-- Wait until the current version is fully elaborated. True on success. -/
  waitIdle : (timeoutMs : Nat) → IO Bool
  /-- Throw away all state (and the child process) and re-elaborate. -/
  restart : IO Unit
  /-- End the engine: an orderly shutdown of its child process, if it has one, with bounded
  waits and a kill last. The engine is not used afterwards. -/
  shutdown : IO Unit
  /-- Environments of the current version once it is fully elaborated; `none`
  while busy, and always for engines that do not elaborate in this process.
  Non-blocking. -/
  elabResult : IO (Option Kernel.ElabResult) := pure none
  /-- Embedded and supervised. Signature/doc under the cursor; `none` for nothing there,
  timeout, or an engine without the feature. Blocks ≤ the goal timeout. -/
  hoverAt : Pos → IO (Option HoverInfo) := fun _ => pure none
  /-- Embedded and supervised. Definition targets; `#[]` when unknown. Toolchain/Mathlib/package
  targets are resolved to source files via `Ideil.Engine.SrcPath` (not Lean's
  `documentUriFromModule?`, which cannot see the sysroot from this binary). -/
  definitionAt : Pos → IO (Array Location) := fun _ => pure #[]
  /-- Embedded and supervised. `maxItems` after sorting; the first `resolveTop` get
  `detail?`. -/
  completionsAt : Pos → (maxItems : Nat := 200) → (resolveTop : Nat := 20) →
    IO (Option Completions) := fun _ _ _ => pure none
  /-- Embedded and supervised. Semantic tokens of the finished prefix of the current version;
  non-blocking apart from the processor hand-off. -/
  semanticTokens : IO (Option Tokens) := pure none
  /-- All three engines. Outline of the finished prefix (the external engine: the server's
  `textDocument/documentSymbol`). -/
  symbols : IO (Array Symbol) := pure #[]
  /-- Embedded and supervised. Definition + usages of the identifier under the cursor, this
  file only. -/
  referencesAt : Pos → IO (Array Range) := fun _ => pure #[]
  /-- External. Every use of the identifier under the cursor in every file the language server
  knows (its index of the built modules and the open documents), the declaration included; `none`
  for the engines that answer this file only (`referencesAt`; the editor then reads the other
  files' uses from their `.ilean`). -/
  projectReferencesAt : Pos → IO (Option (Array Location)) := fun _ => pure none
  /-- External. The declarations of the whole workspace that match a query, from the language
  server's own index (`workspace/symbol`), best first; `none` for the engines without such an
  index (the editor then reads the built modules' `.ilean` files,
  `Ideil.Project.WorkspaceSymbols`). -/
  workspaceSymbols : (query : String) → IO (Option (Array WorkspaceSymbol)) := fun _ => pure none
  /-- Embedded and supervised. In-file rename edits; `none` when the identifier is not defined
  in this file (imported constant) or nothing is under the cursor. -/
  renameAt : Pos → (newName : String) → IO (Option (Array TextEdit)) := fun _ _ => pure none
  /-- Embedded and supervised. Structured goals printed at `width`; same lookup as `goalsAt`.
  With `spans` every type/value also carries its `Span`s. -/
  goalsStructuredAt : Pos → (width : Nat := 120) → (spans : Bool := false) →
    IO (Option StructuredGoals) := fun _ _ _ => pure none
  /-- Embedded and supervised. Per-declaration status of the current version; never waits for
  elaboration (unfinished commands are `pending`). -/
  declStatus : IO (Option DeclStatuses) := pure none
  /-- Embedded and supervised. The file's own constants for the Comparator audit, once the
  current version is fully elaborated (waits up to the goal timeout; `none` otherwise). -/
  auditDecls : IO (Option (Array AuditDecl)) := pure none
  /-- The lean4lean replay (`Ideil.Kernel.Route.check`) of the current version, once it
  is fully elaborated; `none` while busy and for engines without in-process environments
  (external). Long-running: the bridge runs one at a time. Supervised: in the worker. -/
  kernelCheck : IO (Option Ideil.Kernel.Route.Outcome) := pure none
  /-- Export the file's constants and run `checker` on them (`Ideil.Kernel.Verify.check`);
  `none` while busy and for the external engine. Long-running, one at a time. -/
  verify : Ideil.Kernel.Verify.Checker → (timeoutMs : Nat) →
    IO (Option Ideil.Kernel.Verify.Verdict) := fun _ _ => pure none
  /-- Hover for the term printed at codepoint `(line, col)` of `part` of goal `goalIdx` of
  `goalsStructuredAt pos width` (same `width`, same goal order); `none` for blank/`other`/keyword
  text, a stale index, or an engine without the feature (external). Lazy: one request per hover. -/
  hoverGoalTerm : Pos → (goalIdx : Nat) → GoalPart → (line col : Nat) → (width : Nat := 120) →
    IO (Option GoalTermHover) := fun _ _ _ _ _ _ => pure none
  /-- Code actions whose range intersects `range` (embedded and supervised; `#[]` for the
  external engine). Blocks ≤ the goal timeout (`exact?` may take seconds). -/
  codeActionsAt : Range → IO (Array CodeAction) := fun _ => pure #[]
  /-- The scratchpad. Elaborate `text` (commands such as `#eval`, `#check`) in the
  command state after the current document's last command (the header state when the file has
  none) and return Lean's messages as diagnostics positioned in `text`. Embedded and supervised;
  `#[]` for the external engine. Waits up to the goal timeout for the file to finish
  elaborating, then answers `scratchNotReadyMsg` (an error at 0:0). Blocks while the commands
  run: `#eval` runs in-process (in the worker when supervised); a runaway one is bounded by two
  goal timeouts and reported (`scratchTimeoutMsg`); its task keeps running until the engine is
  restarted (Ctrl-R) or the supervised worker's stuck rule replaces the worker. -/
  evalScratch : (text : String) → IO (Array Diagnostic) := fun _ => pure #[]
  /-- Supervised. `true` parks the engine's worker while its document is not the active one (its
  threads at utility's priority, `Ideil.Rt.Qos`); `false` makes it active again
  (user-initiated's priority, how a worker starts). Non-blocking; nothing for the other engines. -/
  setParked : Bool → IO Unit := fun _ => pure ()
  /-- The resident memory (MB) of the process this engine runs its document in, as last sampled
  (the supervised engine's watchdog samples its worker every few seconds); `none` before the
  first sample and for the engines without a process of their own. Non-blocking: reads state
  only. -/
  memoryMb : IO (Option Nat) := pure none
  /-- External. Close a document opened before (`openDoc`) that no tab holds any more: the server
  ends its worker. Nothing for the engines that hold one document. Non-blocking. -/
  closeDoc : System.FilePath → IO Unit := fun _ => pure ()
  /-- Embedded and supervised. Whether the build products the current check imported are still
  the ones on disk (`InputsState`): one `stat` per imported module outside the toolchain, in the
  engine's process (the worker when supervised), never on the caller's frame. `untracked` for the
  external engine and without a finished header; throws when a supervised worker gives no
  answer (it ended, is stopped, or hangs). -/
  inputs : IO InputsState := pure .untracked
  /-- How many processes this engine has started for its document so far: the number of its
  present run (`EngineStatus.run` is this number as of that status). The supervised engine counts
  its workers: a restart, an open that starts a new worker, an edit of the header, and a worker it
  replaced by itself (its memory limit, a loop that did not stop) each begin another run, whose
  process imports the header's modules anew. `0` for the engines that never start a process
  again without being told to (`restart`, `openDoc`). Non-blocking, reads state only, and takes
  nothing from the engine (unlike `status`, whose note is given once). -/
  runs : IO Nat := pure 0

/-! ### Scratchpad answers -/

/-- The start of both scratch timeout answers (`isScratchTimeout`). -/
def scratchTimeoutPrefix : String := "scratch evaluation did not finish in"

/-- The scratch answer while the current version is still elaborating. -/
def scratchNotReadyMsg : String := "file still elaborating, try again"

/-- The scratch answer when the commands did not finish in `ms` (the embedded engine: the task
keeps running until Ctrl-R). -/
def scratchTimeoutMsg (ms : Nat) : String :=
  s!"{scratchTimeoutPrefix} {ms} ms (a runaway #eval? Ctrl-R restarts the engine)"

/-- The supervised engine's timeout answer: the worker that ran the runaway was replaced. -/
def scratchTimeoutRestartedMsg (ms : Nat) : String :=
  s!"{scratchTimeoutPrefix} {ms} ms (a runaway #eval?); the worker was restarted"

/-- `d` is a scratch timeout answer (either wording). -/
def isScratchTimeout (d : Diagnostic) : Bool := d.message.startsWith scratchTimeoutPrefix

/-- The supervised engine's answer when the worker's memory grew by more than `cap` MB
(`IDEIL_SCRATCH_RSS_MB`) during a scratch evaluation: it was replaced at `rss` MB. -/
def scratchRssRestartedMsg (rss cap : Nat) : String :=
  s!"scratch evaluation stopped: the worker exceeded {cap} MB of growth (RSS {rss} MB) \
    and was restarted"

/-- `d` is a memory-cap answer (`scratchRssRestartedMsg`). -/
def isScratchRssRestart (d : Diagnostic) : Bool :=
  d.message.startsWith "scratch evaluation stopped: the worker exceeded"

/-- The in-process (embedded) engine's answer to a scratch command that runs code. -/
def embeddedEvalRefusedMsg : String :=
  "#eval is not available with the embedded engine (use the default supervised engine); \
   #check/#print/#reduce work"

/-- `text` holds a command that runs compiled or interpreted code in the engine's
process: a word starting with `#eval` (`#eval`, `#eval!`), or `run_cmd` / `run_elab` / `run_meta` /
`#guard` (the same evaluation under another name). Words are split at whitespace and brackets;
`--` comments are skipped; a string literal holding such a word counts too (refused: harmless). -/
def scratchRunsCode (text : String) : Bool :=
  let code := "\n".intercalate (text.splitOn "\n" |>.map fun l => (l.splitOn "--").headD "")
  let words :=
    (code.map fun c => if c.isWhitespace || "()[]{},;".contains c then ' ' else c).splitOn " "
  words.any fun w =>
    w.startsWith "#eval" || w == "run_cmd" || w == "run_elab" || w == "run_meta" ||
      w == "#guard"

/-- An error diagnostic at the start of the scratch text (`scratchNotReadyMsg` and friends). -/
def scratchError (msg : String) : Diagnostic :=
  { range := ⟨⟨0, 0⟩, ⟨0, 0⟩⟩, severity := .error, message := msg }

/-- The embedded engine's scratchpad in the app: a command that runs code is refused up front
(`embeddedEvalRefusedMsg`), the others go to `eval`. A runaway `#eval` in the app's own process
cannot be stopped (there is no thread kill, and Ctrl-R does not stop its growth) and grows the
app by about 5 GB/s. -/
def guardEmbeddedScratch (eval : String → IO (Array Diagnostic)) (text : String) :
    IO (Array Diagnostic) :=
  if scratchRunsCode text then return #[scratchError embeddedEvalRefusedMsg] else eval text

/-! ### Position conversions and shared helpers -/

open Lean

/-- Codepoint `Pos` to a UTF-8 offset into `text`. -/
def Pos.toUtf8 (text : FileMap) (p : Pos) : String.Pos.Raw :=
  text.ofPosition ⟨p.line + 1, p.col⟩

/-- A UTF-8 offset into `text` to a codepoint `Pos`. -/
def Pos.ofUtf8 (text : FileMap) (b : String.Pos.Raw) : Pos :=
  let p := text.toPosition b
  ⟨p.line - 1, p.column⟩

/-- Codepoint `Pos` to an LSP position (UTF-16 units) in `text`. -/
def Pos.toLsp (text : FileMap) (p : Pos) : Lsp.Position :=
  text.leanPosToLspPos ⟨p.line + 1, p.col⟩

/-- An LSP position (UTF-16 units) in `text` to a codepoint `Pos`. -/
def Pos.ofLsp (text : FileMap) (p : Lsp.Position) : Pos :=
  Pos.ofUtf8 text (text.lspPosToUtf8Pos p)

/-- An LSP range in `text` to a codepoint `Range`. -/
def Range.ofLsp (text : FileMap) (r : Lsp.Range) : Range :=
  ⟨Pos.ofLsp text r.start, Pos.ofLsp text r.end⟩

/-- Converts an LSP diagnostic (UTF-16 positions in `text`) to ours.
Uses `fullRange?` (untruncated) when present. Silent diagnostics are dropped
unless `keepSilent`. -/
def Diagnostic.ofLsp? (text : FileMap) (d : Lsp.Diagnostic) (tag? : Option DiagTag := none)
    (keepSilent := false) : Option Diagnostic :=
  if !keepSilent && d.isSilent?.getD false then none else
  let severity := match d.severity? with
    | some .error | none => Severity.error
    | some .warning => .warning
    | some .information | some .hint => .info
  some { range := Range.ofLsp text (d.fullRange?.getD d.range), severity, message := d.message,
         tag? }

/-- `ds` sorted by range, then by message. -/
def sortDiagnostics (ds : Array Diagnostic) : Array Diagnostic :=
  ds.qsort fun a b =>
    match compare a.range b.range with
    | .lt => true
    | .gt => false
    | .eq => a.message < b.message

/-- Polls `t` until it finishes or `timeoutMs` elapses. -/
def waitTimeout {α : Type} (t : Task α) (timeoutMs : Nat) : IO (Option α) := do
  let deadline := (← IO.monoMsNow) + timeoutMs
  let mut sleep : UInt32 := 1
  repeat
    if ← IO.hasFinished t then return some t.get
    if (← IO.monoMsNow) ≥ deadline then return none
    IO.sleep sleep
    sleep := min 20 (sleep * 2)
  return none

/-- File URI for a path, made absolute first. -/
def pathToUri (path : System.FilePath) : IO Lsp.DocumentUri := do
  let abs ← IO.FS.realPath path <|> pure path
  return System.Uri.pathToUri abs

end Ideil.Engine
