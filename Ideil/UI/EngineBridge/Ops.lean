/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge.Types
import Ideil.UI.State.Access

/-!
# Engine operations

The serialised engine mutations and the hooks that schedule them: `runOp` (at most one op in
flight, on a dedicated task), `openOp`, `switchOp`, `new`, and the document hooks `onOpen`,
`onDocSwitched`, `onDocChanged`, `onSaved`, `onRestart` and `onQuit`. They record what `poll`
must do or start an op; only `onQuit` waits, at most 3 s, for the op in flight.

## Implementation notes

Every op ends by incrementing `Shared.opEpoch` (also when it threw), so a background answer
computed before an edit, a restart or a switch is recognisably stale. The hooks run on the UI
thread and never block: `onDocChanged` only records the buffer, which `poll` sends after the
debounce; `onDocSwitched` only resets the per-document state, and `poll` starts the switch op
once no op is in flight.
-/

namespace Ideil.UI

open Ideil.Core

namespace EngineBridge

/-- The text the engine gets for buffer `b`: its lines, and a final newline when the file has
one. -/
def textOf (b : Buffer) (finalNewline : Bool) : String :=
  b.toString ++ (if finalNewline then "\n" else "")

/-- `textOf` of the active document. -/
def stateText (s : State) : String := textOf s.buf s.doc.finalNewline

/-- Run `act` in a dedicated background task as the single in-flight op: it sets `opBusy`, records
the start and clears `opError`; the task records an exception in `opError` and, at its end,
increments `opEpoch` and clears `opBusy`. The caller checks that no op is in flight. -/
def runOp (br : Bridge) (act : Option Engine.Engine → IO Unit) : IO Unit := do
  br.sh.opBusy.set true
  br.sh.opSinceMs.set (← IO.monoMsNow)
  br.sh.opError.set none
  let _ ← IO.asTask (prio := .dedicated) do
    try
      act (← br.sh.engine.get)
    catch e =>
      br.sh.opError.set (some (toString e))
    finally
      br.sh.opEpoch.modify (· + 1)
      br.sh.opBusy.set false

/-- Create the engine (if needed) and open the document with `text`. A folder in restricted
mode gets no engine: the refusal is the op's error, never a fallback to another engine. -/
def openOp (br : Bridge) (kind : EngineKind) (path : System.FilePath) (text : String) :
    Option Engine.Engine → IO Unit := fun eng? => do
  let eng ← match eng? with
    | some e => pure e
    | none =>
      unless ← engineAllowed path do throw (IO.userError (Trust.refusal .engine))
      let (kind, e, info) ← try
          let (e, info) ← createEngine br.cfg kind path
          pure (kind, e, info)
        catch err => do
          -- no worker (not built, not bundled): the embedded engine, said once by `poll`
          if kind != .supervised then throw err
          br.sh.supervisedFailed.set (some (some (supervisedFallbackMessage (toString err))))
          let (e, info) ← createEngine br.cfg .embedded path
          pure (EngineKind.embedded, e, info)
      br.sh.project.set (some info)
      br.sh.engine.set (some e)
      -- the workspace of the file's package
      br.sh.engineTag.set (some (kind, (← Project.engineWorkspace? path).map (·.root)))
      pure e
  let abs ← Project.absolutize path
  eng.openDoc abs text
  br.sh.engineDoc.set (some abs)

/-- Whether a tab switch goes back to the document the engine (same kind, same Lake workspace)
already has open (Lean → Markdown → Lean). Such a switch re-sends the text as an `update`
instead of `openDoc`: `openDoc` is a fresh elaboration with its imports, and the supervised
engine starts a new worker for every `openDoc` after the first. -/
def switchKeepsDoc (tag : Option (EngineKind × Option System.FilePath))
    (engineDoc : Option System.FilePath) (kind : EngineKind) (root : Option System.FilePath)
    (abs : System.FilePath) : Bool :=
  tag == some (kind, root) && engineDoc == some abs

/-- The tab switch op: the same engine kind in the same Lake workspace is re-pointed at `path`
(`openDoc`, a fresh elaboration, or an `update` when it already has that document open:
`switchKeepsDoc`); otherwise the old engine is shut down and a new
one created (`Lean.initSearchPath` is process-global, so one engine follows the tab). -/
def switchOp (br : Bridge) (kind : EngineKind) (path : System.FilePath) (text : String) :
    Option Engine.Engine → IO Unit := fun eng? => do
  let root := (← Project.engineWorkspace? path).map (·.root)
  let abs ← Project.absolutize path
  match eng?, ← br.sh.engineTag.get with
  | some e, some (k, r) =>
    if switchKeepsDoc (some (k, r)) (← br.sh.engineDoc.get) kind root abs then e.update 0 text
    else if k == kind && r == root then
      e.openDoc abs text
      br.sh.engineDoc.set (some abs)
      -- the engine's setup is another file's: this file's own Lake answer is judged behind it
      -- (Lake runs only where the engine may: the same trust question as `openOp`)
      if let some info ← br.sh.project.get then
        if ← engineAllowed abs then br.sh.project.set (some (← info.recheck abs))
    else
      e.shutdown
      br.sh.engine.set none
      openOp br kind path text none
  | some e, none =>
    e.shutdown
    br.sh.engine.set none
    openOp br kind path text none
  | none, _ => openOp br kind path text none

/-- A bridge for `cfg` whose first document is `path`: no engine yet (`onOpen` creates it), every
flag clear. -/
def new (cfg : Config) (path : System.FilePath) : IO Bridge := do
  let sh : Shared := {
    engine := ← IO.mkRef none
    engineTag := ← IO.mkRef none
    engineDoc := ← IO.mkRef none
    opBusy := ← IO.mkRef false
    opSinceMs := ← IO.mkRef 0
    opError := ← IO.mkRef none
    opEpoch := ← IO.mkRef 0
    goalsBusy := ← IO.mkRef false
    goalsAnswer := ← IO.mkRef none
    checkBusy := ← IO.mkRef false
    checkAnswer := ← IO.mkRef none
    routeBusy := ← IO.mkRef false
    checkLost := ← IO.mkRef false
    routeLost := ← IO.mkRef false
    routeAnswer := ← IO.mkRef none
    project := ← IO.mkRef none
    build := ← IO.mkRef none
    semBusy := ← IO.mkRef false
    semAnswer := ← IO.mkRef none
    navBusy := ← IO.mkRef #[]
    navAnswers := ← IO.mkRef #[]
    declBusy := ← IO.mkRef false
    declAnswer := ← IO.mkRef none
    verdictAnswer := ← IO.mkRef none
    supervisedFailed := ← IO.mkRef none
    blueprintInfo := ← IO.mkRef none, blueprintRoot := ← IO.mkRef none, serve := ← IO.mkRef none
    bpSeq := ← IO.mkRef 0, bpRun := ← IO.mkRef none }
  return { cfg, sh, loc := ← IO.mkRef { path, kind := cfg.kind } }

/-- A tab without an engine: read-only (go-to-definition targets), unreadable, a language without
one (Markdown, TOML, …: the tab stays editable), or untitled (it gets one once saved). -/
def noEngineFor (s : State) : Bool :=
  s.readOnly || s.doc.loadError.isSome || !s.cur.lang.hasEngine || s.cur.isUntitled

/-- Some open tab (either group) would use an engine. -/
def anyEngineTab (s : State) : Bool :=
  -- an untitled tab gets its engine once saved
  let need (d : EditorDoc) := d.kind == .text && d.lang.hasEngine && !d.readOnly &&
    d.doc.loadError.isNone &&
    !d.isUntitled
  s.docs.any need || (s.other?.map (·.docs.any need)).getD false

/-- Once the supervised engine failed to start, tabs asking for it use the embedded one. -/
def effKind (br : Bridge) (k : EngineKind) : IO EngineKind := do
  if k == .supervised && (← br.sh.supervisedFailed.get).isSome then return .embedded
  return k

/-- `Hooks.onOpen`: create the engine for the first document and open it (an op), or mark the
tab as having none. -/
def onOpen (br : Bridge) (s : State) : IO Unit := do
  let path := s.doc.path
  let restricted ← if noEngineFor s then pure false else pure !(← engineAllowed path)
  if noEngineFor s || restricted then
    br.loc.modify fun l => { l with path, noEngine := true, noEngineShown := false, restricted }
    return
  let (kind, _) ← kindFor br.cfg path
  let kind ← effKind br kind
  br.loc.modify fun l => { l with busySinceMs := 0, label := "", path, kind, noEngine := false,
                                  restricted := false, sentLines := s.buf.lines }
  runOp br (openOp br kind path (stateText s))

/-- The active tab changed: reset the per-document state and ask `poll` to open the
new document (as soon as no op is in flight, `switchOp`). Answers for the previous
document are dropped: `poll` ignores diagnostics and goals until the switch op's epoch, and
every update carries `path`. Inactive tabs keep their last diagnostics as a snapshot. -/
def onDocSwitched (br : Bridge) (s : State) : IO Unit := do
  let path := s.doc.path
  let restricted ← if noEngineFor s then pure false else pure !(← engineAllowed path)
  let noEngine := noEngineFor s || restricted
  let l0 ← br.loc.get
  let (kind, msg) ← if noEngine then pure (l0.kind, "") else kindFor br.cfg path
  let kind ← effKind br kind
  br.loc.set { l0 with
    path, kind, noEngine, restricted, noEngineShown := false, switchWanted := !noEngine,
    switchMsg := msg,
    pending := none, version := 0, lastDiags := #[], goalsKey := none, openCheckDone := false,
    kernelRetries := 0,
    kernelDiags := #[], wasBusy := true, label := "", checkWanted := false,
    routeWanted := false,
    -- the kernel and check badges belong to the previous document: re-sent
    -- (`initialKernelLabel`, `check: -`) by the next `poll`, then the new tab's check runs
    restartAt := none, kernelLabelSent := false,
    projectShown := false, toolchainTag := "", projectWarning := false,
    lastDecl? := none, lastRoute? := none, lastVerdict? := none, lastProgress := none }

/-- `Hooks.onDocChanged`: remember the buffer and the time; `poll` sends it after the
debounce. -/
def onDocChanged (br : Bridge) (s : State) : IO Unit := do
  let now ← IO.monoMsNow
  br.loc.modify fun l => { l with pending := some (s.buf, s.doc.finalNewline), lastEditMs := now }

/-- The kernel badge before any lean4lean result. -/
def initialKernelLabel (cfg : Config) (kind : EngineKind := cfg.kind) : String :=
  if kind == .external then "kernel: cpp (external)" else
  match cfg.kernel with
  | .cpp => "kernel: cpp"
  | .skip => "kernel: NONE"
  | .lean4lean => "kernel: lean4lean ⟳"

/-- Called after every successful Ctrl-S: the check starts on the next idle
`poll` (the saved text may still be waiting for the debounce). -/
def onSaved (br : Bridge) (_s : State) : IO (Array EngineUpdate) := do
  if br.cfg.checker == .off then return #[{ checkLabel := some "check: off" }]
  if (← br.loc.get).noEngine then return #[]
  if (← br.loc.get).kind == .external then
    return #[{ checkLabel := some "check: n/a (external)" }]
  br.loc.modify fun l => { l with checkWanted := true }
  return #[{ checkLabel := some "check: pending" }]

/-- `Hooks.onRestart` (Ctrl-R): schedule a restart now (`poll` runs it once no op is in flight)
and allow an automatic restart again. -/
def onRestart (br : Bridge) (_s : State) : IO Unit := do
  let now ← IO.monoMsNow
  br.loc.modify fun l => { l with armed := true, restartAt := some now }

/-- `Hooks.onQuit`: end the blueprint server and builds, wait at most 3 s for the op in flight,
shut the engine down and kill every process the app started. -/
def onQuit (br : Bridge) : IO Unit := do
  -- every process the app started (the worker and the `lake` / `git` it runs),
  -- found now, while they are still our descendants, and killed after the shutdown
  let kids ← try Ideil.Rt.IO.descendants (← IO.Process.getPID).toNat catch _ => pure #[]
  -- the blueprint server and a running build end first (SIGTERM; SIGKILL below)
  if let some r ← br.sh.serve.get then try r.cancel catch _ => pure ()
  if let some r ← br.sh.build.get then try r.cancel catch _ => pure ()
  -- let an in-flight op (usually a quick `update`) finish, but not forever
  let deadline := (← IO.monoMsNow) + 3000
  while (← br.sh.opBusy.get) && (← IO.monoMsNow) < deadline do
    IO.sleep 10
  if let some e ← br.sh.engine.get then
    e.shutdown
  Ideil.Rt.IO.killAll kids

end EngineBridge

end Ideil.UI
