/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge.Types
import Ideil.UI.State.Access
import Ideil.Engine.Pool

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

A member is keyed by its document's identity (`docIdentity`: the real path, read from the disk).
The identity of each open tab's path is read again on every round the tabs are held against the
engines, at every hand-over of a text, and at a save, a restart and a tab switch (`rekey`); between
those `docKey` answers from what was last read. The active engine's member is known by the key
stored when it became active (`Shared.activeKey`). Every text handed to an engine is recorded
beside it (`noteActive`), so a return sends exactly what the engine lacks. When workspace trust is
taken back, everything of the refused folders stops at once (`stopRefused`).

**No engine without its record.** Every engine the bridge uses is the one `Guard.wrap` returned
(`openOp`, the one place an engine is created), with its record beside it (`DocMember.guard`,
`Shared.guard`): whatever is handed to it, and its shutdown, first drops what it said
(`Guard.lean`). An engine is shut down by `release` and `releaseAll`, lets a document go by
`releaseDoc`, and leaves the front by `detach`.

## Implementation notes

Every op on the active document or its engine ends by incrementing `Shared.opEpoch` (also when
it threw), so a background answer computed before an edit, a restart or a switch is recognisably
stale. The epoch counts the active document's ops only: the op that hands the kept engine of a
hidden tab its text (`sendHidden`) leaves it, so the active document's replay and re-check
verdicts stay in its declaration statuses, as they stay on its tab. The hooks run on the UI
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

/-- `textOf` of the active document made by the task that runs it (`IO.lazyPure`), not by the
frame that starts the task: the document's text is a pass over all its lines (about 10 ms for
500,000 lines). Only the buffer and its final-newline flag are kept for the task. -/
def stateTextLater (s : State) : IO String :=
  let (b, nl) := (s.buf, s.doc.finalNewline)
  IO.lazyPure fun _ => textOf b nl

/-- Run `act` in a dedicated background task as the single in-flight op: it sets `opBusy`, records
the start and clears `opError`; the task records an exception in `opError` and, at its end,
increments `opEpoch` and clears `opBusy`. The caller checks that no op is in flight.
`onActive := false` is for an op that touches neither the active document nor its engine (the
kept engine of a hidden tab is handed its tab's text): it is serialised like every op and leaves
`opEpoch` as it is, so what was answered of the active document stays current. -/
def runOp (br : Bridge) (act : Option Engine.Engine → IO Unit) (onActive : Bool := true) :
    IO Unit := do
  br.sh.opBusy.set true
  br.sh.opSinceMs.set (← IO.monoMsNow)
  br.sh.opError.set none
  let _ ← IO.asTask (prio := .dedicated) do
    try
      act (← br.sh.engine.get)
    catch e =>
      br.sh.opError.set (some (toString e))
    finally
      if onActive then br.sh.opEpoch.modify (· + 1)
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

/-- The identity of document `path` read from the disk now (`docIdentity`), kept in `Shared.keys`
for `docKey`. Called wherever the identity is used for a decision that outlives the moment: every
hand-over of a text (`openOp`, `switchOp`), a save, a restart, a tab switch, and for every open tab
on each round the tabs are held against the engines (`publish`). -/
def rekey (br : Bridge) (path : System.FilePath) : IO System.FilePath := do
  let abs ← Project.absolutize path
  let k : System.FilePath := ⟨← docIdentity abs⟩
  br.sh.keys.modify (·.insert abs.toString k)
  return k

/-- The pool key's path for document `path`: its identity (`docIdentity`: symbolic links resolved,
so `/tmp/p` and `/private/tmp/p`, a tab opened by name and one reached by Go to Definition, share
one engine) as last read from the disk (`rekey`), read now for a path not seen yet. Never older
than `Config.holdMs` for an open tab's path. -/
def docKey (br : Bridge) (path : System.FilePath) : IO System.FilePath := do
  let abs ← Project.absolutize path
  if let some k := (← br.sh.keys.get)[abs.toString]? then return k
  rekey br path

/-- The Lake workspace root of `path`'s package as the pool keys it (symbolic links resolved, as
`docKey` resolves documents); `none` for a loose file. -/
def poolRoot (path : System.FilePath) : IO (Option System.FilePath) := do
  match ← Project.engineWorkspace? path with
  | some ws => return some (← realOr ws.root)
  | none => return none

/-- Records `text`, taken from the tab `uid` at its `EditorDoc.editGen` `gen`, as what the active
engine holds (its pool member, `Shared.activeKey`; nothing for an engine outside the pool). Every
text handed to the active engine is recorded so: the open, the debounced edit, the edit that rides
along with a restart, the text sent on a return. -/
def noteActive (br : Bridge) (text : String) (gen : Option Nat) (uid : Nat := 0) : IO Unit := do
  if let some k ← br.sh.activeKey.get then
    br.sh.pool.modify (·.modifyState k fun m =>
      { m with text, gen, uid := if uid == 0 then m.uid else uid })

/-- The active engine is no longer the active document's: its refs and its record's are cleared
(the engine itself stays in the pool with its record, or is released by the caller), and the
bridge's version counter moves, so what the tabs show is built again from the records that are
left (`publish`). -/
def detach (br : Bridge) : IO Unit := do
  br.sh.engine.set none
  br.sh.guard.set none
  br.sh.engineTag.set none
  br.sh.engineDoc.set none
  br.sh.activeKey.set none
  br.sh.rev.modify (· + 1)

/-- **The one way an engine is shut down**: on a background task (`background`; a worker's orderly
shutdown waits for its answer, and a failure is dropped), or at once on the caller's thread, where
a failure is the caller's. `e` is the engine `Guard.wrap` returned, so its record says nothing
from the moment the shutdown is called (not from when it has ended). The caller has taken the
engine out of the pool and out of the active refs, or does so in the same op. -/
def release (_br : Bridge) (e : Engine.Engine) (background : Bool := true) : IO Unit := do
  if background then
    let _ ← IO.asTask (prio := .dedicated) (try e.shutdown catch _ => pure ())
  else e.shutdown

/-- **The one way a shared engine lets a document go** (`Engine.closeDoc`: the external engine's
server ends that file's worker; its record drops what it said of the document). A failure is
dropped. -/
def releaseDoc (_br : Bridge) (e : Engine.Engine) (doc : String) : IO Unit := do
  try e.closeDoc doc catch _ => pure ()

/-- **The one way several engines are shut down side by side** (`Engine.shutdownAll`, at quit). -/
def releaseAll (_br : Bridge) (engines : Array Engine.Engine) : IO Unit := do
  Engine.shutdownAll engines

/-- Takes the member under `key` out of the pool and shuts its engine down on a background task
(`release`); the active refs are cleared when it is the
active engine (`Shared.activeKey`, the key stored when it became active, never recomputed from its
document's path). Nothing when the pool has no such member. -/
def closeMember (br : Bridge) (key : String) : IO Unit := do
  let some m ← br.sh.pool.modifyGet (fun p => let (p', m?) := p.erase key; (m?, p')) | return
  if (← br.sh.activeKey.get) == some key then detach br
  -- (out of the pool, so nothing reads its record from here on)
  br.sh.rev.modify (· + 1)
  release br m.engine

/-- Document `doc` (its key, `docKey`) now uses an engine of `kind` (its project's toolchain or
route changed, or a guard moved it): its per-document member of another kind is closed, and a
per-project member of another kind lets the document go (`Engine.closeDoc`), closed when it held
no other document. The old engine of the tab is not kept beside the new one. -/
def closeOtherKinds (br : Bridge) (kind : EngineKind) (doc : String) : IO Unit := do
  for m in (← br.sh.pool.get).members do
    if m.state.kind == kind then continue
    if m.key == doc || (m.state.docs.contains doc && m.state.docs.size ≤ 1) then
      closeMember br m.key
    else if m.state.docs.contains doc then
      releaseDoc br m.engine doc
      br.sh.pool.modify (·.modifyState m.key fun st =>
        { st with docs := st.docs.filter (· != doc) })

/-- Create the engine (if needed) and open the document with `text`. A folder in restricted
mode gets no engine: the refusal is the op's error, never a fallback to another engine. A new
engine of a pooled kind (`poolSharing`) joins the pool under the document's key; a member it
replaces is shut down. `gen`, `uid`: the tab's `EditorDoc.editGen` that `text` was taken at, and
the tab (`EditorDoc.uid`). -/
def openOp (br : Bridge) (kind : EngineKind) (path : System.FilePath) (text : String)
    (gen : Option Nat := none) (uid : Nat := 0) : Option Engine.Engine → IO Unit := fun eng? => do
  let abs ← Project.absolutize path
  let eng ← match eng? with
    | some e => pure e
    | none =>
      unless ← engineAllowed path do throw (IO.userError (Trust.refusal .engine))
      -- what the engine is created for, read before its project is looked up: a change of the
      -- settings during the lookup is found by the first round of questions after it
      let token ← settingsToken path
      let (kind, e, info) ← try
          let (e, info) ← createEngine br.cfg kind path
          pure (kind, e, info)
        catch err => do
          -- no worker (not built, not bundled): the embedded engine, said once by `poll`
          if kind != .supervised then throw err
          br.sh.supervisedFailed.set (some (some (supervisedFallbackMessage (toString err))))
          let (e, info) ← createEngine br.cfg .embedded path
          pure (EngineKind.embedded, e, info)
      -- the engine with its record: the only form of it the bridge keeps or uses
      let (e, guard) ← Guard.wrap (poolSharing kind != some .perProject) br.sh.rev token e
      br.sh.project.set (some info)
      br.sh.engine.set (some e)
      br.sh.guard.set (some guard)
      -- the workspace of the file's package
      let root ← poolRoot path
      br.sh.engineTag.set (some (kind, root))
      let dk ← rekey br abs
      if let some key := poolKey kind dk root then
        -- the document's engine of another kind is not kept beside this one
        closeOtherKinds br kind dk.toString
        let m : Engine.Pool.Member DocMember :=
          { key, engine := e, state := { kind, root, info, text, gen, shown := abs.toString,
                                         docs := #[dk.toString], guard, uid } }
        let old? ← br.sh.pool.modifyGet fun p => let (p', o?) := p.insert m; (o?, p')
        if let some old := old? then
          try release br old.engine (background := false) catch _ => pure ()
        br.sh.activeKey.set (some key)
      pure e
  eng.openDoc abs text
  br.sh.engineDoc.set (some abs)
  noteActive br text gen uid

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
has one, becomes the active engine again: nothing is elaborated, only a text other than the one
it holds (`DocMember.text`) is sent (`update` at `version`). The document's engine of another kind
is closed first (`closeOtherKinds`). Otherwise the same engine kind in the same Lake workspace is
re-pointed at `path` (`openDoc`, a fresh elaboration, or an `update` when it already has that
document open: `switchKeepsDoc`); else the old engine is shut down and a new one created
(`Lean.initSearchPath` is process-global, so one embedded engine follows the tab). `gen`, `uid`:
the tab's `EditorDoc.editGen` that `text` was taken at, and the tab. -/
def switchOp (br : Bridge) (kind : EngineKind) (path : System.FilePath) (text : String)
    (version : Nat := 0) (gen : Option Nat := none) (uid : Nat := 0) :
    Option Engine.Engine → IO Unit := fun eng? => do
  let root ← poolRoot path
  let abs ← Project.absolutize path
  -- the active engine of a pooled kind leaves the front: kept, with its project
  if let (some _, some (k, _)) := (eng?, ← br.sh.engineTag.get) then
    if (poolSharing k).isSome then
      if let some ak ← br.sh.activeKey.get then
        if let some info ← br.sh.project.get then
          br.sh.pool.modify (·.modifyState ak fun m => { m with info })
      detach br
  let eng? ← br.sh.engine.get
  let dk ← rekey br abs
  -- the document's engine of another kind (its toolchain, its route or a guard changed) stops
  closeOtherKinds br kind dk.toString
  if let some key := poolKey kind dk root then
    if let some m := (← br.sh.pool.get).find? key then
      if m.state.kind == kind then
        -- the document's own engine: it holds the elaborated file
        br.sh.engine.set (some m.engine)
        br.sh.guard.set (some m.state.guard)
        br.sh.engineTag.set (some (kind, m.state.root))
        br.sh.engineDoc.set (some abs)
        br.sh.activeKey.set (some key)
        br.sh.project.set (some m.state.info)
        -- shown again: active at once (the poll's upkeep parks what is no longer shown)
        m.engine.setParked false
        br.sh.pool.modify (·.setLevel key false)
        if poolSharing kind == some .perProject then
          -- the project's engine: re-pointed at this document, which it keeps elaborated when
          -- it holds it already (`openDoc`), and which it then holds until its tab closes
          m.engine.openDoc abs text
          let d := dk.toString
          br.sh.pool.modify (·.modifyState key fun st =>
            { st with docs := if st.docs.contains d then st.docs else st.docs.push d })
        else if m.state.text != text then
          -- the engine holds another text than the tab (an edit not sent before the tab was
          -- left, a reload from the disk): the tab's text goes out
          m.engine.update version text
          noteActive br text gen uid
        else noteActive br text gen uid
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
        if let some permit ← (try some <$> Ideil.Rt.Permit.ask .engine abs catch _ => pure none)
          then br.sh.project.set (some (← info.recheck permit abs))
    else
      release br e (background := false)
      detach br
      openOp br kind path text gen uid none
  | some e, none =>
    release br e (background := false)
    detach br
    openOp br kind path text gen uid none
  | none, _ => openOp br kind path text gen uid none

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
    checkOwner := ← IO.mkRef none
    checkCount := ← IO.mkRef 0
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
    activeKey := ← IO.mkRef none, keys := ← IO.mkRef {},
    bannerShown := ← IO.mkRef #[]
    inputsBusy := ← IO.mkRef false, inputsAnswers := ← IO.mkRef #[],
    inputsSilent := ← IO.mkRef #[],
    inputsRounds := ← IO.mkRef 0, guard := ← IO.mkRef none, rev := ← IO.mkRef 0,
    trustDue := ← IO.mkRef true, settingsChanged := ← IO.mkRef #[] }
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
                                  restricted := false, sentLines := s.buf.lines,
                                  sentGen := some s.cur.editGen }
  -- the text made in the op's task (`stateTextLater`)
  let later := stateTextLater s
  let gen := some s.cur.editGen
  let uid := s.cur.uid
  runOp br fun eng? => do openOp br kind path (← later) gen uid eng?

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
  -- the document left keeps its view state beside its pooled engine, for the return; not when
  -- the switch to it was never carried out (a second switch came first): `l0` is then the state
  -- this hook reset for it, and what its engine's member keeps from its last visit stays
  if !l0.noEngine && !l0.switchWanted && (poolSharing l0.kind).isSome then
    let key := (← docKey br l0.path).toString
    -- its kernel results only when they describe the text it leaves (no op since they ran):
    -- `restoreKernel` shows them again on the return
    -- (an edit not sent yet, or an op in flight, makes them describe an older text)
    let ep ← br.sh.opEpoch.get
    let current := !l0.pending && !(← br.sh.opBusy.get)
    -- a re-check that was asked for or runs is owed to the document: its answer is not taken
    -- once another tab is followed, so it runs again on the return
    let owed := l0.checkWanted || l0.lastCheckRun.any CheckRun.isPending
    let snap := { l0 with lastVerdict? := l0.lastVerdict?.filter (current && ·.1 == ep),
                          lastRoute? := l0.lastRoute?.filter (current && ·.1 == ep),
                          checkWanted := owed && br.cfg.checker != .off }
    br.sh.pool.modify (·.modifyState key fun m => { m with snap := some snap })
  -- what the tabs show is built again from the engines' records (`publish`), with trust asked
  -- for every tab: the document left may have no engine (one outside the pool follows the active
  -- tab), a tab may name another file than before (a rename ends in this hook), and trust may
  -- have changed (**Trust** does)
  br.sh.trustDue.set true
  br.sh.rev.modify (· + 1)
  -- the identity of the document shown is read from the disk now
  discard <| rekey br path
  -- a document now in restricted mode loses the engine it had
  if restricted then closeMember br (← docKey br path).toString
  let (kind, msg) ← if noEngine then pure (l0.kind, "") else
    kindFor br.cfg path (some s.buf.lines)
  let kind ← effKind br kind
  br.loc.set { l0 with
    path, kind, noEngine, restricted, noToolchain, noEngineShown := false,
    sentGen := none, inputsEpoch? := none, runSeen := none, said := {}, reopen? := none,
    switchWanted := !noEngine,
    switchMsg := msg,
    pending := false, version := 0, lastDiags := #[], goalsKey := none, openCheckDone := false,
    kernelRetries := 0,
    kernelDiags := #[], wasBusy := true, label := "", checkWanted := false,
    routeWanted := false,
    -- the kernel and check badges belong to the previous document: re-sent
    -- (`initialKernelLabel`, `check: -`) by the next `poll`, then the new tab's check runs
    restartAt := none, relookup := false, kernelLabelSent := false,
    projectShown := false, toolchainTag := "", toolchain := "", projectWarning := false,
    lastDecl? := none, lastDeclGen? := none, lastDeclRun? := none, declWanted := false,
    semWanted := false, lastRoute? := none,
    lastVerdict? := none, lastProgress := none,
    -- the labels and the stale mark are the previous document's (`restoreDoc` brings a kept
    -- document's back)
    lastKernelLabel := none, lastCheckLabel := none, lastKernelRun := none, lastCheckRun := none,
    staleUntilIdle := false, stopped := false }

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

/-- What `initialKernelLabel` says, as data: Lean's own kernel inline (`cpp`, the external
engine's too), switched off, or a lean4lean replay that starts. -/
def initialKernelRun (cfg : Config) (kind : EngineKind := cfg.kind) : KernelRun :=
  if kind == .external then .inline else
  match cfg.kernel with
  | .cpp => .inline
  | .skip => .skipped
  | .lean4lean => .replayRunning

/-- Called after every successful Ctrl-S: the check starts on the next idle
`poll` (the saved text may still be waiting for the debounce). -/
def onSaved (br : Bridge) (s : State) : IO (Array EngineUpdate) := do
  -- the file the tab names is read from the disk again: the save went to it
  discard <| rekey br s.doc.path
  if br.cfg.checker == .off then
    return #[{ checkLabel := some "check: off", checkRun := some .off }]
  if (← br.loc.get).noEngine then return #[]
  if (← br.loc.get).kind == .external then
    let tc := (← br.loc.get).toolchain
    return #[{ checkLabel := some (Engine.External.Limits.checkLabel tc),
               checkRun := some (externalCheckRun tc) }]
  -- kept with the document too, so a return before the check ran shows it pending, not the
  -- verdict of the version before the save
  -- (and in what the bridge says of the document: no acceptance of the re-check before stands
  -- from here on, `Local.said`)
  br.loc.modify fun l =>
    { l with checkWanted := true, lastCheckLabel := some "check: pending",
             lastCheckRun := some .pending,
             said := l.said.record l.sentGen s.cur.editGen none none (some .pending) l.said.run }
  return #[{ checkLabel := some "check: pending", checkRun := some .pending }]

/-- Every engine, build and served site whose folder workspace trust now refuses
(`engineAllowed`) stops, whatever tab is shown: each kept engine (per document or per project,
hidden tabs' included), the active engine outside the pool, a running `lake build` or blueprint
build, and the blueprint server. Nothing for what may still run. -/
def stopRefused (br : Bridge) : IO Unit := do
  for m in (← br.sh.pool.get).members do
    let doc := if m.state.shown.isEmpty then m.key else m.state.shown
    unless ← engineAllowed doc do closeMember br m.key
  -- an engine outside the pool (the built-in one) on a document now refused
  if (← br.sh.activeKey.get).isNone then
    if let (some e, some d) := (← br.sh.engine.get, ← br.sh.engineDoc.get) then
      unless ← engineAllowed d do
        detach br
        release br e
  for r? in [← br.sh.build.get, ← br.sh.serve.get] do
    if let some r := r? then
      unless ← engineAllowed r.root do try r.cancel catch _ => pure ()

/-- `Hooks.onRestart` (Ctrl-R, and the end of **Stop Trusting**): schedule a restart now (`poll`
runs it once no op is in flight) that asks Lake about the file again (`Local.relookup`: never a
cached answer), and allow an automatic restart again. What workspace trust now refuses stops at
once (`stopRefused`), whatever tab is shown. -/
def onRestart (br : Bridge) (s : State) : IO Unit := do
  let now ← IO.monoMsNow
  br.loc.modify fun l => { l with armed := true, restartAt := some now, relookup := true }
  stopRefused br
  -- every tab of a folder that trust now refuses says so, shown or not (`publish`)
  br.sh.trustDue.set true
  br.sh.rev.modify (· + 1)
  -- the file the tab names is read from the disk again
  discard <| rekey br s.doc.path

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
  releaseAll br (kept ++ extra)
  Ideil.Rt.IO.killAll kids

end EngineBridge

end Ideil.UI
