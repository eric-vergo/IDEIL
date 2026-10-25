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
Calling from several threads concurrently is not supported.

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
  deriving BEq, Repr, Inhabited, Ord, DecidableEq

instance : ToString Pos := ⟨fun p => s!"{p.line}:{p.col}"⟩

/-- Half-open range `[start, stop)`. -/
structure Range where
  start : Pos
  stop : Pos
  deriving BEq, Repr, Inhabited, Ord

inductive Severity where
  | error
  | warning
  | info
  deriving BEq, Repr, Inhabited, Ord

instance : ToString Severity where
  toString
    | .error => "error"
    | .warning => "warning"
    | .info => "info"

structure Diagnostic where
  /-- Full semantic range of the message (not truncated to one line). -/
  range : Range
  severity : Severity
  /-- Plain-text message; may contain newlines. -/
  message : String
  deriving BEq, Repr, Inhabited

/--
Goals at a position. `goals = #[]` means "no goals" (proof finished there).
Each entry is the usual pretty-printed `h : t ⊢ goal` text.
-/
structure Goals where
  goals : Array String
  /-- True when no tactic goal was found and this is the expected type of the
  term under the cursor instead (one entry). -/
  isTermGoal : Bool := false
  deriving BEq, Repr, Inhabited

structure EngineStatus where
  /-- Elaboration of the current version is still running. -/
  busy : Bool
  /-- 0-based line where elaboration is currently happening, if known. -/
  progressLine : Option Nat
  /-- Last engine-level failure (crashed server, exception in elaboration driver). -/
  lastError : Option String
  /-- Human-readable engine name, e.g. `embedded` or `lean --server (pid 123)`. -/
  label : String
  deriving Repr, Inhabited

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
Uses `fullRange?` (untruncated) when present. Silent diagnostics are dropped. -/
def Diagnostic.ofLsp? (text : FileMap) (d : Lsp.Diagnostic) : Option Diagnostic :=
  if d.isSilent?.getD false then none else
  let severity := match d.severity? with
    | some .error | none => Severity.error
    | some .warning => .warning
    | some .information | some .hint => .info
  some { range := Range.ofLsp text (d.fullRange?.getD d.range), severity, message := d.message }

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
