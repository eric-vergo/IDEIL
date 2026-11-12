/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import Lean.Server.FileWorker.RequestHandling
import Ideil.Engine.Types

/-!
# Embedded engine: shared state and request plumbing

The embedded engine's state (`DocState`, `State`) lives here so that the
request modules (`Requests`, `Goals`, `GoTo`) and the core in
`Ideil.Engine.Embedded` share one definition without an import cycle
(docs/decisions/WP2-E1-state-location.md).

Requests run the toolchain's own handlers (`FileWorker.handleHover`, …)
in-process: `mkRequestContext` builds a `RequestContext` on a fresh
`EditableDocument`, `runRequest` runs a handler with a timeout and registers its
cancellation token in `State.inflight`, so that `startRun` (every `update`) can
cancel superseded requests with `cancelByEdit`. Answers that belong to an older
document generation are dropped.
-/

namespace Ideil.Engine.Embedded

open Lean Lean.Language Lean.Server

structure DocState where
  path : System.FilePath
  dmeta : DocumentMeta
  snap : Lean.InitialSnapshot
  /-- Generation counter; reporters of older generations stop publishing. -/
  gen : Nat

structure ReportState where
  gen : Nat := 0
  diags : Array Diagnostic := #[]
  /-- Silent messages that carry a `DiagTag` (`goalsAccomplished`), never shown (E1). -/
  silent : Array Diagnostic := #[]
  done : Bool := true
  progressLine : Option Nat := none
  deriving Inhabited

/-- What `declStatus` derives from one finished command (E1, `Embedded/Status.lean`). -/
structure CmdData where
  /-- Visible diagnostics of the command's whole snapshot subtree. -/
  visible : Array Diagnostic := #[]
  /-- Tagged silent diagnostics of the subtree. -/
  silent : Array Diagnostic := #[]
  /-- New user-facing constants: name, start of its selection range (if Lean recorded
  one), its axioms (sorted, deduplicated). -/
  consts : Array (Name × Option Pos × Array Name) := #[]
  deriving Inhabited

/-- `declStatus` cache: the generation it belongs to and command index → data. -/
structure StatusCache where
  gen : Nat := 0
  cmds : Std.HashMap Nat CmdData := {}
  deriving Inhabited

/-- Requests currently running, with their cancellation tokens. -/
structure Inflight where
  tokens : Array (Nat × RequestCancellationToken) := #[]   -- id, token

structure State where
  processor : IO.Ref (Parser.InputContext → BaseIO Lean.InitialSnapshot)
  doc : IO.Ref (Option DocState)
  report : IO.Ref ReportState
  genCounter : IO.Ref Nat
  /-- Serialises processor invocations (it keeps the previous snapshot). -/
  lastRun : IO.Ref (Task Unit)
  lastError : IO.Ref (Option String)
  goalTimeoutMs : Nat
  /-- Running requests (`runRequest`); `startRun` cancels them. -/
  inflight : IO.Ref Inflight
  nextReq : IO.Ref Nat
  /-- Source roots for go-to-definition, in search order (`Ideil.Engine.SrcPath.roots`). -/
  srcRoots : Array System.FilePath := #[]
  /-- Per-command `declStatus` data of the current generation (E1). -/
  statusCache : IO.Ref StatusCache

/-- Inclusive containment of a position in a range (E1: messages and declarations). -/
def _root_.Ideil.Engine.Range.containsPos (r : Range) (p : Pos) : Bool :=
  compare r.start p != .gt && compare p r.stop != .gt

/-- The current document as a server `EditableDocument`, so request-handling
helpers from the toolchain can be reused unchanged. -/
def toEditableDocument (d : DocState) : BaseIO FileWorker.EditableDocument := do
  let diagnosticsMutex ← Std.Mutex.new { stickyDiagsRef := ← IO.mkRef {} }
  return { «meta» := d.dmeta, initSnap := d.snap, diagnosticsMutex, reporter := ⟨.pure ()⟩ }

/-- Client capabilities we claim: completion items with insert/replace edits
(so completion answers carry the replaced range). -/
def clientCaps : Lsp.ClientCapabilities :=
  { textDocument? := some { completion? := some { completionItem? := some {
      insertReplaceSupport? := some true } } } }

def mkRequestContext (d : DocState) : IO (RequestContext × RequestCancellationToken) := do
  let doc ← toEditableDocument d
  let cancelTk ← RequestCancellationToken.new
  let rc : RequestContext := {
    rpcSessions := ∅
    doc
    hLog := ← IO.getStderr          -- the TUI already redirects stderr to the log file
    initParams := { capabilities := clientCaps }
    cancelTk
    serverRequestEmitter := fun _ _ =>
      return .pure (.failure .internalError "ideil: server requests not supported") }
  return (rc, cancelTk)

/-- Cancel every in-flight request (called by `startRun` on each new version). -/
def cancelInflight (st : State) : IO Unit := do
  for (_, tk) in (← st.inflight.get).tokens do tk.cancelByEdit

/-- Errors that are expected outcomes of cancellation, not engine failures. -/
def isCancellation (e : RequestError) : Bool :=
  e.code == .requestCancelled || e.code == .contentModified

/-- Wait for the processor hand-off, build a context on the current document,
run `act`, wait for its task with a timeout; a timeout or an edit cancels the
request. Returns `none` on timeout/error/stale document. -/
def runRequest {α : Type} (st : State) (act : DocState → RequestM (RequestTask α))
    (timeoutMs : Nat) : IO (Option α) := do
  let _ ← waitTimeout (← st.lastRun.get) timeoutMs      -- same as goalsAt
  let some d ← st.doc.get | return none
  let (rc, tk) ← mkRequestContext d
  let id ← st.nextReq.modifyGet fun n => (n, n + 1)
  st.inflight.modify fun i => { tokens := i.tokens.push (id, tk) }
  try
    let task ← match ← ((act d).run rc).toBaseIO with
      | .ok t => pure t
      | .error e =>
        unless isCancellation e do st.lastError.set (some s!"request: {e.message}")
        return none
    match ← waitTimeout task.task timeoutMs with
    | some (.ok v) =>
      if (← st.doc.get).any (·.gen == d.gen) then return some v else return none
    | some (.error e) =>
      unless isCancellation e do st.lastError.set (some s!"request: {e.message}")
      return none
    | none => tk.cancelByCancelRequest; return none
  finally
    st.inflight.modify fun i => { tokens := i.tokens.filter (·.1 != id) }

/-! ## Hover -/

/-- Splits the server's hover markdown: the first fenced `lean` block is the
signature, the text after the first `***` line is the docstring (which may end
with the `*import M*` line the server adds). -/
def splitHover (md : String) : String × String :=
  let fence := "```"
  match md.splitOn "\n" with
  | first :: rest =>
    if first == fence ++ "lean" then
      let sig := rest.takeWhile (· != fence)
      let after := (rest.dropWhile (· != fence)).drop 1
      let doc := match after with
        | "***" :: d => d
        | d => d
      ("\n".intercalate sig, ("\n".intercalate doc).trimAscii.toString)
    else ("", md.trimAscii.toString)
  | [] => ("", "")

def hoverAt (st : State) (pos : Pos) : IO (Option HoverInfo) := do
  let r ← runRequest st (timeoutMs := st.goalTimeoutMs) fun d =>
    FileWorker.handleHover {
      textDocument := ⟨d.dmeta.uri⟩, position := pos.toLsp d.dmeta.text }
  let some (some h) := r | return none
  let some d ← st.doc.get | return none
  let text := d.dmeta.text
  let (signature, doc) := splitHover h.contents.value
  let range := match h.range? with
    | some r => Range.ofLsp text r
    | none => ⟨pos, pos⟩
  return some { signature, doc, range }

end Ideil.Engine.Embedded
