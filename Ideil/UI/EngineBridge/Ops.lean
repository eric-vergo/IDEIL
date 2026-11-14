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

The supervised engine runs one worker per open document, kept in the document pool
(`Shared.pool`, `Ideil.Engine.Pool`): `openOp` adds a new engine to it, `switchOp` makes the
document's own engine the active one again instead of elaborating the file anew, and
`onDocSwitched` keeps the view state of the document left beside its engine (`DocMember.snap`), so
the return restores it. `closeMember` stops the engine of a document no tab holds any more.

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

/-- How engines of `kind` enter the document pool: the supervised engine one worker per document;
the external engine one member per project (Lean's server keeps a worker per open file itself:
the member is re-pointed at each of the project's documents, which stay open on the server until
their tabs close); the embedded engine (one per process: `Lean.initSearchPath` is process-global)
stays outside it (`none`). -/
def poolSharing : EngineKind → Option Engine.Sharing
  | .supervised => some .perDocument
  | .external => some .perProject
  | .embedded => none

/-- The pool key of `abs` for an engine of `kind` in workspace `root?`; `none` for a kind outside
the pool. -/
def poolKey (kind : EngineKind) (abs : System.FilePath) (root? : Option System.FilePath) :
    Option String :=
  (poolSharing kind).map fun sh => Engine.keyFor sh abs root?

/-- The pool key's path for document `path`: absolute, symbolic links resolved, so `/tmp/p` and
`/private/tmp/p` (a tab opened by name and one reached by Go to Definition) share one engine. -/
def docKey (path : System.FilePath) : IO System.FilePath := do
  realOr (← Project.absolutize path)

/-- The Lake workspace root of `path`'s package as the pool keys it (symbolic links resolved, as
`docKey` resolves documents); `none` for a loose file. -/
def poolRoot (path : System.FilePath) : IO (Option System.FilePath) := do
  match ← Project.engineWorkspace? path with
  | some ws => return some (← realOr ws.root)
  | none => return none

/-- Records `text` as what the engine of document `abs` holds (its pool member, if any). -/
def noteText (br : Bridge) (abs : System.FilePath) (text : String) : IO Unit := do
  let k := (← docKey abs).toString
  br.sh.pool.modify (·.modifyState k fun m => { m with text })

/-- The active engine is no longer the active document's: its refs are cleared (the engine itself
stays in the pool, or was shut down by the caller). -/
def detach (br : Bridge) : IO Unit := do
  br.sh.engine.set none
  br.sh.engineTag.set none
  br.sh.engineDoc.set none

/-- Create the engine (if needed) and open the document with `text`. A folder in restricted
mode gets no engine: the refusal is the op's error, never a fallback to another engine. A new
engine of a pooled kind (`poolSharing`) joins the pool under the document's key; a member it
replaces is shut down. -/
def openOp (br : Bridge) (kind : EngineKind) (path : System.FilePath) (text : String) :
    Option Engine.Engine → IO Unit := fun eng? => do
  let abs ← Project.absolutize path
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
      let root ← poolRoot path
      br.sh.engineTag.set (some (kind, root))
      if let some key := poolKey kind (← docKey abs) root then
        let m : Engine.Pool.Member DocMember :=
          { key, engine := e, state := { kind, root, info, text, shown := abs.toString,
                                         docs := #[(← docKey abs).toString] } }
        let old? ← br.sh.pool.modifyGet fun p => let (p', o?) := p.insert m; (o?, p')
        if let some old := old? then try old.engine.shutdown catch _ => pure ()
      pure e
  eng.openDoc abs text
  br.sh.engineDoc.set (some abs)
  noteText br abs text

/-- Whether a tab switch goes back to the document the engine (same kind, same Lake workspace)
already has open (Lean → Markdown → Lean). Such a switch re-sends the text as an `update`
instead of `openDoc`: `openDoc` is a fresh elaboration with its imports, and the supervised
engine starts a new worker for every `openDoc` after the first. -/
def switchKeepsDoc (tag : Option (EngineKind × Option System.FilePath))
    (engineDoc : Option System.FilePath) (kind : EngineKind) (root : Option System.FilePath)
    (abs : System.FilePath) : Bool :=
  tag == some (kind, root) && engineDoc == some abs

/-- The tab switch op. The active engine of a pooled kind stays in the pool with its project
(its parked level is the poll's: `poolUpkeep`). The document's own pooled engine, when the pool
has one, becomes the active engine again: nothing is elaborated, only a text that changed since
the tab was left is sent (`update` at `version`). Otherwise the same engine kind in the same Lake
workspace is re-pointed at `path` (`openDoc`, a fresh elaboration, or an `update` when it already
has that document open: `switchKeepsDoc`); else the old engine is shut down and a new one created
(`Lean.initSearchPath` is process-global, so one embedded engine follows the tab). -/
def switchOp (br : Bridge) (kind : EngineKind) (path : System.FilePath) (text : String)
    (version : Nat := 0) : Option Engine.Engine → IO Unit := fun eng? => do
  let root ← poolRoot path
  let abs ← Project.absolutize path
  -- the active engine of a pooled kind leaves the front: kept, with its project
  if let (some _, some (k, _)) := (eng?, ← br.sh.engineTag.get) then
    if (poolSharing k).isSome then
      if let some d ← br.sh.engineDoc.get then
        if let some info ← br.sh.project.get then
          let k := (← docKey d).toString
          br.sh.pool.modify (·.modifyState k fun m => { m with info })
      detach br
  let eng? ← br.sh.engine.get
  if let some key := poolKey kind (← docKey abs) root then
    if let some m := (← br.sh.pool.get).find? key then
      if m.state.kind == kind then
        -- the document's own engine: it holds the elaborated file
        br.sh.engine.set (some m.engine)
        br.sh.engineTag.set (some (kind, m.state.root))
        br.sh.engineDoc.set (some abs)
        br.sh.project.set (some m.state.info)
        -- shown again: active at once (the poll's upkeep parks what is no longer shown)
        m.engine.setParked false
        br.sh.pool.modify (·.setLevel key false)
        if poolSharing kind == some .perProject then
          -- the project's engine: re-pointed at this document, which it keeps elaborated when
          -- it holds it already (`openDoc`), and which it then holds until its tab closes
          m.engine.openDoc abs text
          let d := (← docKey abs).toString
          br.sh.pool.modify (·.modifyState key fun st =>
            { st with docs := if st.docs.contains d then st.docs else st.docs.push d })
        else if m.state.text != text then
          m.engine.update version text
          noteText br abs text
        return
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
      detach br
      openOp br kind path text none
  | some e, none =>
    e.shutdown
    detach br
    openOp br kind path text none
  | none, _ => openOp br kind path text none

/-- Takes the member under `key` out of the pool and shuts its engine down on a background task
(a worker's orderly shutdown waits for its answer); the active refs are cleared when it was the
active engine. Nothing when the pool has no such member. -/
def closeMember (br : Bridge) (key : String) : IO Unit := do
  let some m ← br.sh.pool.modifyGet (fun p => let (p', m?) := p.erase key; (m?, p')) | return
  if let some d ← br.sh.engineDoc.get then
    if (← docKey d).toString == key then detach br
  let _ ← IO.asTask (prio := .dedicated) (try m.engine.shutdown catch _ => pure ())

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
    wsBusy := ← IO.mkRef false
    wsAnswers := ← IO.mkRef #[]
    declBusy := ← IO.mkRef false
    declAnswer := ← IO.mkRef none
    verdictAnswer := ← IO.mkRef none
    supervisedFailed := ← IO.mkRef none
    blueprintInfo := ← IO.mkRef none, blueprintRoot := ← IO.mkRef none, serve := ← IO.mkRef none
    bpSeq := ← IO.mkRef 0, bpStarting := ← IO.mkRef false, bpRun := ← IO.mkRef none,
    pool := ← IO.mkRef {},
    bannerShown := ← IO.mkRef #[] }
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
  -- a project without a toolchain to run (no `lean-toolchain`, none from elan) starts nothing
  let noToolchain ← if noEngineFor s || restricted then pure none else toolchainRefusal? path
  if noEngineFor s || restricted || noToolchain.isSome then
    br.loc.modify fun l =>
      { l with path, noEngine := true, noEngineShown := false, restricted, noToolchain }
    return
  let (kind, _) ← kindFor br.cfg path (some s.buf.lines)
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
  let noToolchain ← if noEngineFor s || restricted then pure none else toolchainRefusal? path
  let noEngine := noEngineFor s || restricted || noToolchain.isSome
  let l0 ← br.loc.get
  -- the document left keeps its view state beside its pooled engine, for the return
  if !l0.noEngine && (poolSharing l0.kind).isSome then
    let key := (← docKey l0.path).toString
    -- its kernel results only when they describe the text it leaves (no op since they ran):
    -- `restoreKernel` shows them again on the return
    -- (an edit not sent yet, or an op in flight, makes them describe an older text)
    let ep ← br.sh.opEpoch.get
    let current := !l0.pending && !(← br.sh.opBusy.get)
    let snap := { l0 with lastVerdict? := l0.lastVerdict?.filter (current && ·.1 == ep),
                          lastRoute? := l0.lastRoute?.filter (current && ·.1 == ep) }
    br.sh.pool.modify (·.modifyState key fun m => { m with snap := some snap })
  -- a document now in restricted mode loses the engine it had
  if restricted then closeMember br (← docKey path).toString
  let (kind, msg) ← if noEngine then pure (l0.kind, "") else
    kindFor br.cfg path (some s.buf.lines)
  let kind ← effKind br kind
  br.loc.set { l0 with
    path, kind, noEngine, restricted, noToolchain, noEngineShown := false,
    switchWanted := !noEngine,
    switchMsg := msg,
    pending := false, version := 0, lastDiags := #[], goalsKey := none, openCheckDone := false,
    kernelRetries := 0,
    kernelDiags := #[], wasBusy := true, label := "", checkWanted := false,
    routeWanted := false,
    -- the kernel and check badges belong to the previous document: re-sent
    -- (`initialKernelLabel`, `check: -`) by the next `poll`, then the new tab's check runs
    restartAt := none, kernelLabelSent := false,
    projectShown := false, toolchainTag := "", toolchain := "", projectWarning := false,
    lastDecl? := none, lastRoute? := none, lastVerdict? := none, lastProgress := none,
    -- the labels and the stale mark are the previous document's (`restoreDoc` brings a kept
    -- document's back)
    lastKernelLabel := none, lastCheckLabel := none, staleUntilIdle := false, stopped := false }

/-- `Hooks.onDocChanged`: mark the text as edited and remember the time; `poll` sends the
state's text after the debounce. The buffer itself is not kept here: a record shared with the
background tasks would hold the tab's lines, and every next edit would copy the whole array. -/
def onDocChanged (br : Bridge) (_s : State) : IO Unit := do
  let now ← IO.monoMsNow
  br.loc.modify fun l => { l with pending := true, lastEditMs := now }

/-- The kernel badge before any lean4lean result; `toolchain` is the project's when it is not
IDEiL's (`Local.toolchain`), named by the external engine's badge. -/
def initialKernelLabel (cfg : Config) (kind : EngineKind := cfg.kind) (toolchain : String := "") :
    String :=
  if kind == .external then Engine.External.Limits.kernelLabel toolchain else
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
    return #[{ checkLabel := some (Engine.External.Limits.checkLabel (← br.loc.get).toolchain) }]
  br.loc.modify fun l => { l with checkWanted := true }
  return #[{ checkLabel := some "check: pending" }]

/-- `Hooks.onRestart` (Ctrl-R): schedule a restart now (`poll` runs it once no op is in flight)
and allow an automatic restart again. -/
def onRestart (br : Bridge) (_s : State) : IO Unit := do
  let now ← IO.monoMsNow
  br.loc.modify fun l => { l with armed := true, restartAt := some now }

/-- `Hooks.onQuit`: end the blueprint server and builds, wait at most 3 s for the op in flight,
shut the engines down (the active one and every kept one, side by side) and kill every process
the app started. -/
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
  -- the active engine and every kept one, side by side
  let kept := (← br.sh.pool.get).members.map (·.engine)
  let active ← br.sh.engine.get
  let pooled := (← br.sh.engineTag.get).any fun (k, _) => (poolSharing k).isSome
  let extra := if pooled then #[] else active.toArray
  br.sh.pool.set {}
  Engine.shutdownAll (kept ++ extra)
  Ideil.Rt.IO.killAll kids

end EngineBridge

end Ideil.UI
