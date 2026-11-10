import Lean.Data.Lsp
import Lean.Server.Utils

/-!
# Engine abstraction

An `Engine` elaborates one Lean document and answers questions about it
(diagnostics, goals). Two implementations exist:

* `Ideil.Engine.Embedded`: elaborates in-process via `Lean.Language.Lean.process`.
* `Ideil.Engine.External`: drives a `lean --server` child process over LSP.

## Threading contract

Every field of `Engine` is safe to call from a single UI thread. Calls never
hand out internal mutable state; elaboration happens in background tasks.
`openDoc`, `update`, `status` and `diagnostics` never block on elaboration.
`goalsAt` and `waitIdle` block at most for their timeout. `restart` and
`shutdown` may block briefly (process teardown, at most a few seconds).

*Query* fields (`goalsAt`, `hoverAt`, `definitionAt`, `completionsAt`,
`semanticTokens`, `symbols`, `referencesAt`, `renameAt`, `goalsStructuredAt`,
`declStatus`, `auditDecls`, `hoverGoalTerm`, `codeActionsAt`) may be called concurrently from several background tasks. *Mutations*
(`openDoc`, `update`, `restart`, `shutdown`) remain single-threaded: call them
from one thread only. For the embedded engine this holds because the snapshot
tree is immutable, every request gets a fresh `EditableDocument` and fresh Meta
state, and the only shared writes are `IO.Ref` sets. An `update` cancels the
embedded engine's in-flight requests (they then answer `none`).

## Positions

`Pos` is 0-based line and 0-based *codepoint* column (not UTF-8 bytes, not
UTF-16 units). Lines are split on `\n`; the engines normalise `\r\n` to `\n`
before elaborating, which keeps logical line/column numbers.
-/

namespace Ideil.Engine

/-- 0-based line, 0-based Unicode codepoint column. -/
structure Pos where
  line : Nat
  col : Nat
  deriving BEq, Repr, Inhabited, Ord, DecidableEq, Lean.ToJson, Lean.FromJson

instance : ToString Pos := ⟨fun p => s!"{p.line}:{p.col}"⟩

/-- Half-open range `[start, stop)`. -/
structure Range where
  start : Pos
  stop : Pos
  deriving BEq, Repr, Inhabited, Ord, Lean.ToJson, Lean.FromJson

inductive Severity where
  | error
  | warning
  | info
  deriving BEq, Repr, Inhabited, Ord, Lean.ToJson, Lean.FromJson

instance : ToString Severity where
  toString
    | .error => "error"
    | .warning => "warning"
    | .info => "info"

-- E1 begin (diagnostic tags; round 3, docs/plan3/engine.md §1)
/-- What Lean tagged a message with (read from the `Lean.Message` before conversion).
`goalsAccomplished` messages are silent: they are never in `Engine.diagnostics`. -/
inductive DiagTag where
  | goalsAccomplished | hasSorry | unsolvedGoals | unusedVariable | deprecated
  deriving BEq, Repr, Inhabited, Ord, Lean.ToJson, Lean.FromJson

-- E1 end

structure Diagnostic where
  /-- Full semantic range of the message (not truncated to one line). -/
  range : Range
  severity : Severity
  /-- Plain-text message; may contain newlines. -/
  message : String
  /-- Lean's tag on the message, if it is one IDEIL cares about (E1). -/
  tag? : Option DiagTag := none
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/--
Goals at a position. `goals = #[]` means "no goals" (proof finished there).
Each entry is the usual pretty-printed `h : t ⊢ goal` text.
-/
structure Goals where
  goals : Array String
  /-- True when no tactic goal was found and this is the expected type of the
  term under the cursor instead (one entry). -/
  isTermGoal : Bool := false
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

structure EngineStatus where
  /-- Elaboration of the current version is still running. -/
  busy : Bool
  /-- 0-based line where elaboration is currently happening, if known. -/
  progressLine : Option Nat
  /-- Last engine-level failure (crashed server, exception in elaboration driver). -/
  lastError : Option String
  /-- Human-readable engine name, e.g. `embedded` or `lean --server (pid 123)`. -/
  label : String
  /-- One-shot note for the message line (E4a: `worker restarted at N MB`); cleared once read. -/
  note? : Option String := none
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-! ## Editor-feature data (round 2; embedded engine only) -/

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

structure Location where
  /-- Source file of the target: the open document's path for this file and
  binders, else the module's `.lean` file found by `Ideil.Project.SrcPath`. Empty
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

inductive CompletionKind where
  | keyword | function | variable | field | namespace | type | tactic | other
  /-- Round 5 V5: Lean's `event` (a theorem) and `constant` items (VS Code's kind icons). -/
  | theorem | constant
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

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
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

structure Completions where
  items : Array CompletionItem   -- already sorted (sortText?, then label), truncated to `maxItems`
  isIncomplete : Bool
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

inductive TokenKind where
  | keyword | variable | property | function | sorryLike | other
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- One semantic token; `col`/`len` in codepoints, never spanning a newline. -/
structure Token where
  line : Nat
  col : Nat
  len : Nat
  kind : TokenKind
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

structure Tokens where
  /-- Sorted by (line, col), non-overlapping. -/
  tokens : Array Token
  /-- Document version the tokens describe. -/
  version : Nat
  /-- Tokens cover the file up to (excluding) this line; later lines are not elaborated yet. -/
  coveredThroughLine : Nat
  complete : Bool
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

inductive SymbolKind where
  | namespace | section | declaration
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- Outline entry, preorder with nesting depth (flat; the UI draws an indented list). -/
structure Symbol where
  name : String
  kind : SymbolKind
  range : Range
  selection : Range
  depth : Nat
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

-- E2a begin (tagged goals; docs/plan3/engine.md §3.1)
/-- What a span of printed goal text is: the innermost delaborator tag's expression
(`Embedded.kindOfInfo`), or `keyword` for one of `Embedded.spanKeywords`. -/
inductive SpanKind where
  | const (name : Lean.Name) | «local» | keyword | sort | literal | mvar | other
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- `[start, stop)` in codepoints on one printed line; a line's spans are sorted and
non-overlapping and never cover leading/trailing blanks (uncovered text has no kind). -/
structure Span where
  start : Nat
  stop : Nat
  kind : SpanKind
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson
-- E2a end

structure Hyp where
  names : Array String
  type : String          -- laid out at the requested width
  value? : Option String := none
  isInstance : Bool := false
  isInserted : Bool := false   -- not in the previous tactic state
  isRemoved : Bool := false    -- gone in the next tactic state
  /-- E2a: spans of `type`, one array per line of `type.splitOn "\n"`; `#[]` unless asked
  for (`goalsStructuredAt … (spans := true)`). -/
  typeSpans : Array (Array Span) := #[]
  /-- E2a: spans of `value?`, aligned like `typeSpans`. -/
  valueSpans : Array (Array Span) := #[]
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

structure Goal where
  userName? : Option String := none   -- `case foo`
  hyps : Array Hyp
  type : String
  goalPrefix : String := "⊢ "          -- `∣ ` for conv goals
  isInserted : Bool := false
  isRemoved : Bool := false
  /-- E2a: spans of `type`, one array per line of `type.splitOn "\n"` (`#[]` unless asked for). -/
  typeSpans : Array (Array Span) := #[]
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

structure StructuredGoals where
  goals : Array Goal
  isTermGoal : Bool := false
  /-- For term goals: the term's range (the infoview highlights it). -/
  termRange? : Option Range := none
  /-- E1: `goals` is empty and the enclosing declaration carries Lean's (silent)
  `goalsAccomplished` message. -/
  accomplished : Bool := false
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- One text replacement; non-overlapping, sorted by range. -/
structure TextEdit where
  range : Range
  newText : String
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

-- E1 begin (declaration status; docs/plan3/engine.md §2.1)
inductive DeclKind where
  | theorem | definition | abbrev | example | instance | inductive | structure | axiom | opaque | other
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- Worst first: `Embedded.classify` picks the first that applies. -/
inductive DeclState where
  | pending | error | sorry | warning | accomplished | ok
  deriving BEq, Repr, Inhabited, Ord, Lean.ToJson, Lean.FromJson

inductive KernelState where
  | notRun | pending | verified | failed
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

structure DeclStatus where
  /-- As written, never namespace-qualified; mutual members are separate entries;
  anonymous instances are named `instance : C α`. -/
  name : String
  /-- Constants the declaration added, fully qualified (`#[]` for `example`, while
  pending, or on error). -/
  constants : Array Lean.Name := #[]
  kind : DeclKind
  range : Range
  selection : Range
  status : DeclState
  kernel : KernelState := .notRun
  /-- `collectAxioms` over `constants`, sorted, deduplicated. -/
  axioms : Array Lean.Name := #[]
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

structure DeclStatuses where
  /-- Sorted by `range.start`. -/
  decls : Array DeclStatus
  version : Nat
  /-- 0-based; declarations starting at/after this line are `pending`. -/
  coveredThroughLine : Nat
  complete : Bool
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson
-- E1 end

-- E1b begin (audit; docs/plan3/engine.md §2.2)
/-- One constant of the file for the Comparator audit (`Engine.auditDecls`). -/
structure AuditDecl where
  /-- Fully qualified. -/
  name : Lean.Name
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
-- E1b end

-- E2b begin (hover inside goals; docs/plan3/engine.md §3.2, docs/decisions/WP3-E2b-goal-hover.md)
/-- Which printed part of a goal a position refers to: the target, the type of hypothesis
`i` (index into `Goal.hyps`, i.e. a bundle), or the `let` value of hypothesis `i`. -/
inductive GoalPart where
  | target
  | hyp (i : Nat)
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
  doc? : Option String := none
  /-- `const`: where the constant is defined (resolved like `definitionAt`). -/
  defOf? : Option Location := none
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson
-- E2b end

-- E3 begin (code actions; docs/plan3/engine.md §4, docs/decisions/WP3-E3-code-actions.md)
/-- A code action on the current document (`Engine.codeActionsAt`): Lean's providers
(`Try this`, `#guard_msgs`, …) normalised to this document's edits, plus IDEIL's own
unused-variable fix. -/
structure CodeAction where
  title : String
  /-- LSP kind (`quickfix`, `refactor`, …). -/
  kind? : Option String := none
  isPreferred : Bool := false
  /-- This document only, codepoints, non-overlapping, sorted descending by start. -/
  edits : Array TextEdit := #[]
  /-- Why the action cannot be applied (`overlapping edits`, `edits another file`,
  the provider's own `disabled` reason); `edits` is then `#[]`. -/
  unavailable? : Option String := none
  /-- F-V (QA6-522): an IDEIL action with no edit of its own (`Try exact? here`): choosing it
  asks for the code actions at this position, where the engine runs the search. -/
  runAt? : Option Pos := none
  deriving BEq, Repr, Inhabited, Lean.ToJson, Lean.FromJson

/-- F-V (QA6-522): the bound on one `exact?` run of the `Try exact? here` action. The first
search in a worker builds the library-search tree (Mathlib: about 10 s), so it is six goal
timeouts (30 s by default), not one. -/
def exactTimeoutMs (goalTimeoutMs : Nat) : Nat := 6 * goalTimeoutMs
-- E3 end

/-- The environment after one command of the elaborated file. -/
structure CommandEnv where
  /-- 0-based line where the command starts. -/
  line : Nat
  env : Lean.Environment

/-- What an in-process engine elaborated: the imported environment and the
environment after each command, in order (WP-07: kernel checks). -/
structure ElabResult where
  headerEnv : Lean.Environment
  commands : Array CommandEnv

/-- The environment after the last command. -/
def ElabResult.finalEnv (r : ElabResult) : Lean.Environment :=
  (r.commands.back?.map (·.env)).getD r.headerEnv

-- E4b begin
end Ideil.Engine

/-! ## Kernel data (E4b)

The data types of `Ideil.Kernel.Route` and `Ideil.Kernel.Verify` live here (same fully
qualified names) so that `Engine.kernelCheck`/`Engine.verify` can name them and the worker
protocol can serialise them; the functions stay in `Ideil/Kernel/{Route,Verify}.lean`. -/

/-- Checker exit codes on the wire (the toolchain has JSON instances only for `UInt64`). -/
instance : Lean.ToJson UInt32 := ⟨fun n => Lean.toJson n.toNat⟩
instance : Lean.FromJson UInt32 := ⟨fun j => do
  let n ← j.getNat?
  if n < UInt32.size then return n.toUInt32 else throw s!"{n} does not fit in UInt32"⟩

namespace Ideil.Kernel.Route

inductive Mode where
  | cpp
  | lean4lean
  | skip
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

structure KernelError where
  /-- 0-based line of the command whose constants were rejected. -/
  line : Nat
  message : String
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

structure Outcome where
  /-- Declarations lean4lean added (constructors and recursors are generated
  with their inductive and compared, not counted). -/
  checked : Nat := 0
  /-- Commands that added constants. -/
  commands : Nat := 0
  errors : Array KernelError := #[]
  ms : Nat := 0
  /-- E1b: 0-based start lines of the commands whose constants lean4lean accepted (in order). -/
  okLines : Array Nat := #[]
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

end Ideil.Kernel.Route

namespace Ideil.Kernel.Verify

inductive Checker where
  | conLeche
  | leanchecker
  | off
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

inductive Outcome where
  | accepted
  | rejected
  | declined
  | error
  | timeout
  | unavailable
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

structure Verdict where
  outcome : Outcome
  /-- Checker exit code; `none` for a timeout or when no checker ran. -/
  code : Option UInt32 := none
  /-- Declarations the checker reports as accepted. -/
  accepted : Nat := 0
  /-- Short reason for a decline/reject/error. -/
  reason : String := ""
  /-- Export plus checker wall time. -/
  ms : Nat := 0
  exportBytes : Nat := 0
  /-- Of `ms`, the time spent exporting. -/
  exportMs : Nat := 0
  checker : Checker := .conLeche
  /-- E1b: the declaration a reject/decline names (`[at theorem bad, …]`), if any. -/
  failingDecl? : Option Lean.Name := none
deriving BEq, Inhabited, Repr, Lean.ToJson, Lean.FromJson

end Ideil.Kernel.Verify

namespace Ideil.Engine
-- E4b end

/-- See the module docstring for the threading contract. -/
structure Engine where
  /-- Open (or replace) the single document. Version is 0. Non-blocking. -/
  openDoc : System.FilePath → String → IO Unit
  /-- Replace the full text; `version` must increase. Non-blocking. -/
  update : (version : Nat) → (text : String) → IO Unit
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
  shutdown : IO Unit
  /-- Environments of the current version once it is fully elaborated; `none`
  while busy, and always for engines that do not elaborate in this process.
  Non-blocking. -/
  elabResult : IO (Option ElabResult) := pure none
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
  /-- Embedded only. Structured goals printed at `width`; same lookup as `goalsAt`. With
  `spans` (E2a) every type/value also carries its `Span`s (embedded and supervised; the
  external engine has no structured goals at all). -/
  goalsStructuredAt : Pos → (width : Nat := 120) → (spans : Bool := false) →
    IO (Option StructuredGoals) := fun _ _ _ => pure none
  /-- Embedded only (E1). Per-declaration status of the current version; never waits for
  elaboration (unfinished commands are `pending`). -/
  declStatus : IO (Option DeclStatuses) := pure none
  /-- Embedded only (E1b). The file's own constants for the Comparator audit, once the current
  version is fully elaborated (waits up to the goal timeout; `none` otherwise). -/
  auditDecls : IO (Option (Array AuditDecl)) := pure none
  /-- E4b. The lean4lean replay (`Ideil.Kernel.Route.check`) of the current version, once it
  is fully elaborated; `none` while busy and for engines without in-process environments
  (external). Long-running: the bridge runs one at a time. Supervised: in the worker. -/
  kernelCheck : IO (Option Ideil.Kernel.Route.Outcome) := pure none
  /-- E4b. Export the file's constants and run `checker` on them (`Ideil.Kernel.Verify.check`);
  `none` while busy and for the external engine. Long-running, one at a time. -/
  verify : Ideil.Kernel.Verify.Checker → (timeoutMs : Nat) → IO (Option Ideil.Kernel.Verify.Verdict) :=
    fun _ _ => pure none
  /-- E2b. Hover for the term printed at codepoint `(line, col)` of `part` of goal `goalIdx` of
  `goalsStructuredAt pos width` (same `width`, same goal order); `none` for blank/`other`/keyword
  text, a stale index, or an engine without the feature (external). Lazy: one request per hover. -/
  hoverGoalTerm : Pos → (goalIdx : Nat) → GoalPart → (line col : Nat) → (width : Nat := 120) →
    IO (Option GoalTermHover) := fun _ _ _ _ _ _ => pure none
  /-- E3. Code actions whose range intersects `range` (embedded and supervised; `#[]` for the
  external engine). Blocks ≤ the goal timeout (`exact?` may take seconds). -/
  codeActionsAt : Range → IO (Array CodeAction) := fun _ => pure #[]
  -- B6 begin
  /-- Round 4 B6 (the scratchpad). Elaborate `text` (commands such as `#eval`, `#check`) in the
  command state after the current document's last command (the header state when the file has
  none) and return Lean's messages as diagnostics positioned in `text`. Embedded and supervised;
  `#[]` for the external engine. Waits up to the goal timeout for the file to finish
  elaborating, then answers `scratchNotReadyMsg` (an error at 0:0). Blocks while the commands
  run: `#eval` runs in-process (in the worker when supervised); a runaway one is bounded by two
  goal timeouts and reported (`scratchTimeoutMsg`); its task keeps running until the engine is
  restarted (Ctrl-R) or the supervised worker's stuck rule replaces the worker. LAST field. -/
  evalScratch : (text : String) → IO (Array Diagnostic) := fun _ => pure #[]
  -- B6 end

-- B6 begin
/-- The start of both scratch timeout answers (`isScratchTimeout`). -/
def scratchTimeoutPrefix : String := "scratch evaluation did not finish in"

/-- The scratch answer while the current version is still elaborating. -/
def scratchNotReadyMsg : String := "file still elaborating, try again"

/-- The scratch answer when the commands did not finish in `ms` (the embedded engine: the task
keeps running until Ctrl-R). -/
def scratchTimeoutMsg (ms : Nat) : String :=
  s!"{scratchTimeoutPrefix} {ms} ms (a runaway #eval? Ctrl-R restarts the engine)"

/-- F-2 (QA7-202): the supervised engine's answer: the worker that ran the runaway was replaced. -/
def scratchTimeoutRestartedMsg (ms : Nat) : String :=
  s!"{scratchTimeoutPrefix} {ms} ms (a runaway #eval?); the worker was restarted"

/-- F-2 (QA7-202): `d` is a scratch timeout answer (either wording). -/
def isScratchTimeout (d : Diagnostic) : Bool := d.message.startsWith scratchTimeoutPrefix

/-- F-3 (QA7-311): the supervised engine's answer when the worker's memory grew by more than
`cap` MB (`IDEIL_SCRATCH_RSS_MB`) during a scratch evaluation: it was replaced at `rss` MB. -/
def scratchRssRestartedMsg (rss cap : Nat) : String :=
  s!"scratch evaluation stopped: the worker exceeded {cap} MB of growth (RSS {rss} MB) and was restarted"

/-- F-3 (QA7-311): `d` is a memory-cap answer. -/
def isScratchRssRestart (d : Diagnostic) : Bool :=
  d.message.startsWith "scratch evaluation stopped: the worker exceeded"

/-- FV (QA7-502): the in-process (embedded) engine's answer to a scratch command that runs code. -/
def embeddedEvalRefusedMsg : String :=
  "#eval is not available with the embedded engine (use the default supervised engine); #check/#print/#reduce work"

/-- FV (QA7-502): `text` holds a command that runs compiled or interpreted code in the engine's
process: a word starting with `#eval` (`#eval`, `#eval!`), or `run_cmd` / `run_elab` / `run_meta` /
`#guard` (the same evaluation under another name). Words are split at whitespace and brackets;
`--` comments are skipped; a string literal holding such a word counts too (refused: harmless). -/
def scratchRunsCode (text : String) : Bool :=
  let code := "\n".intercalate (text.splitOn "\n" |>.map fun l => (l.splitOn "--").headD "")
  let words := (code.map fun c => if c.isWhitespace || "()[]{},;".contains c then ' ' else c).splitOn " "
  words.any fun w => w.startsWith "#eval" || w == "run_cmd" || w == "run_elab" || w == "run_meta" || w == "#guard"

/-- An error diagnostic at the start of the scratch text (`scratchNotReadyMsg` and friends). -/
def scratchError (msg : String) : Diagnostic :=
  { range := ⟨⟨0, 0⟩, ⟨0, 0⟩⟩, severity := .error, message := msg }

/-- FV (QA7-502): the embedded engine's scratchpad in the app: a command that runs code is refused
up front (`embeddedEvalRefusedMsg`), the others go to `eval`. A runaway `#eval` in the app's own
process cannot be stopped (no thread kill; Ctrl-R measured: the growth went on) and grew the app by
≈ 5 GB/s. -/
def guardEmbeddedScratch (eval : String → IO (Array Diagnostic)) (text : String) : IO (Array Diagnostic) :=
  if scratchRunsCode text then return #[scratchError embeddedEvalRefusedMsg] else eval text
-- B6 end

/-! ## Shared helpers -/

open Lean

/-- Codepoint `Pos` to a UTF-8 offset into `text`. -/
def Pos.toUtf8 (text : FileMap) (p : Pos) : String.Pos.Raw :=
  text.ofPosition ⟨p.line + 1, p.col⟩

def Pos.ofUtf8 (text : FileMap) (b : String.Pos.Raw) : Pos :=
  let p := text.toPosition b
  ⟨p.line - 1, p.column⟩

def Pos.toLsp (text : FileMap) (p : Pos) : Lsp.Position :=
  text.leanPosToLspPos ⟨p.line + 1, p.col⟩

def Pos.ofLsp (text : FileMap) (p : Lsp.Position) : Pos :=
  Pos.ofUtf8 text (text.lspPosToUtf8Pos p)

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
  some { range := Range.ofLsp text (d.fullRange?.getD d.range), severity, message := d.message, tag? }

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
