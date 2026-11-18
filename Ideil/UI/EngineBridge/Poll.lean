/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge.Build
import Ideil.UI.EngineBridge.Ops
import Ideil.UI.EngineBridge.Goals
import Ideil.UI.EngineBridge.Symbols
import Ideil.UI.State.Engine
import Ideil.Engine.Pool

/-!
# Engine poll

`poll`, the bridge's work on every tick of the UI thread, in the order of its numbered
comments: open the active tab (0), a scheduled restart (1), the file's late Lake answer (1b: a
warning shown late, or one restart with the file's own setup), the debounced edit (2), the status,
error and engine label (3), the diagnostics, semantic tokens, declaration status and kernel
checks (4), the answers the background tasks left and the Lake build and blueprint mirror, the
goals at the cursor (5) and the navigation requests (6), merged into `EngineUpdate`s.
`pollNoEngine` is its counterpart for a tab without an engine.

## Implementation notes

The steps run in this order for a reason: the switch (0) and the restart (1) must see that no op
is in flight before the edit (2) may start one; the status (3) decides `busy`, which the
diagnostics, tokens, status and kernel steps (4) need; goals (5) and navigation (6) are asked
only when the engine holds the current text. `switching` (a switch wanted, or its op's epoch not
reached yet) holds back every answer, since until then the engine still describes the previous
tab. The returned updates carry `path`, so the reducer drops doc-level fields meant for a tab
that is no longer active.

**A tab says only what an engine that still serves it said.** However an engine went away (a
closed tab, a renamed file or folder, a kind or toolchain that changed, trust taken back, a
restart that looked the file up again) it left through `release`, `releaseDoc` or `detach`
(`Ops.lean`), which mark the tabs for an audit; `holdTabs` makes it, and makes it again every
`Config.holdMs` without being asked: an open tab whose engine item still claims an engine (`ready`,
`busy`, `noProject`) and for whose file, as the tab names it now, no engine is kept is reported
`unconfirmed`, or `restricted` when trust refuses its folder; a hidden tab whose kept engine
began another run by itself is reported `unconfirmed` too. With the audit asked for, every tab of
a folder that trust refuses is reported `restricted`, whatever it showed.

**A run of an engine is numbered by the op epoch.** Every op on the shown document's engine moves
it; so does the engine when it starts another process by itself (`Engine.EngineStatus.run`
against `Local.runSeen`: its memory limit, a loop that did not stop, also while the tab was
hidden). Every answer of a background task carries the epoch it was asked at and counts only at
that epoch, so nothing a process said is read as said by the one after it.

An answer that asserts something of one version of the text (the re-check's verdict, the replay's)
is reported only while the engine still holds the text the question was asked of. The op epoch
alone does not say so: it moves when an op ends, while `Local.sentGen`, the generation every
report names, moves when the op starts. So such an answer also needs no op in flight and the
generation its question started at (`Local.checkRunGen?`, `Local.routeRunGen?`); otherwise an
answer about the text before an edit, arriving while the edit is on its way to the engine, would
be recorded as a verdict on the text after it.

The end of "busy" is the bridge's one signal that a text was finished (it reads the diagnostics,
asks for the tokens and statuses, starts the checks). A poll that finds the engine not busy at
another op epoch than the last such poll did, with no busy poll in between, is such an end too
(`Local.idleEpoch?`): an edit handed over and finished between two reads of the status is not
reported as checked with the diagnostics of the text before it.
-/

namespace Ideil.UI

open Ideil.Core

namespace EngineBridge

private def firstLine (s : String) : String :=
  match s.splitOn "\n" with
  | l :: _ => l
  | [] => s

/-- The refusals the UI core gets for an engine of `kind` (`EngineUpdate.engineRefusals`): the
external engine's features only IDEiL's own engines have, naming the project's `toolchain`
(`Engine.External.Limits.ownEngineRefusals`); none for the others. -/
def refusalsFor (kind : EngineKind) (toolchain : String) : Array (String × String) :=
  if kind == .external then Engine.External.Limits.ownEngineRefusals toolchain else #[]

/-- `poll` for a tab without an engine: say so once. -/
def pollNoEngine (br : Bridge) (s : State) (loc : Local) : IO (Array EngineUpdate) := do
  -- no open tab needs the engine (a tab's language changed away from Lean): it is shut down
  -- (its worker exits); a Lean tab later creates a new one (`switchOp`). A kept engine is the
  -- pool's to stop (`poolUpkeep`)
  let pooled := (← br.sh.engineTag.get).any fun (k, _) => (poolSharing k).isSome
  if !anyEngineTab s && !pooled && !(← br.sh.opBusy.get) && (← br.sh.engine.get).isSome then
    runOp br fun eng? => do
      if let some e := eng? then release br e (background := false)
      detach br
  -- a navigation request on a tab without an engine gets an answer at once
  let mut loc := loc
  let mut nav : Array EngineUpdate := #[]
  if let some r := s.navReq? then
    if r.id != loc.navSeen then
      loc := { loc with navSeen := r.id }
      br.loc.set loc
      if !r.auto then
        let what := if loc.restricted then "(restricted mode)"
          else if loc.noToolchain.isSome then "(no toolchain)"
          else if !s.cur.lang.hasEngine then s!"({s.cur.lang.name})"
          else if s.cur.isUntitled then "(untitled: save it first)" else "(read-only)"
        nav := #[{ path := some loc.path, message := some s!"No engine for this file {what}",
                   symbols := if r.kind == .symbols then some (r.id, #[]) else none,
                   codeActions := if r.kind.tag == 7 then some (r.id, #[]) else none }]
  if loc.noEngineShown then return nav
  br.loc.set { loc with noEngineShown := true }
  -- an untitled tab gets its engine once saved
  let why := if loc.restricted then "restricted"
    else if loc.noToolchain.isSome then "no toolchain"
    else if !s.cur.lang.hasEngine then s!"{s.cur.lang.name}"
    else if s.cur.isUntitled then "untitled"
    else if s.readOnly then "read-only" else "unreadable"
  let label := if !s.cur.lang.hasEngine && !loc.restricted then "engine: -"
    else s!"engine: - ({why})"
  let note := if loc.restricted then s!"({Trust.refusal .engine})"
    else if let some w := loc.noToolchain then s!"({w})"
    else s!"({why} file; no engine)"
  return #[{ path := some loc.path, engineLabel := some label, message := loc.noToolchain,
             engineRefusals := some #[],
             kernelLabel := some "kernel: -", checkLabel := some "check: -", diagnostics :=
               some #[],
             engineRun := some (if loc.restricted then .restricted else .none),
             kernelRun := some .unknown, checkRun := some .none,
             goalsText := some #[note],
             goals := some ({ note? := some note }, s.buf.cur) }] ++ nav

/-- The label's ` L42` (1-based) while elaboration is at 0-based line 41; nothing when
idle, when the line is unknown or after an error. -/
def progressTagOf (progress? : Option Nat) (errored : Bool) : String :=
  match progress?, errored with
  | some l, false => s!" L{l + 1}"
  | _, _ => ""

/-- ` (pid N) rss=NM` from the supervised engine's label `supervised (pid N) rss=NM`. -/
def supervisedDetail (label : String) : String :=
  match label.splitOn " (pid " with
  | _ :: rest :: _ => s!" (pid {rest}"
  | _ => ""

/-- The message while a references request waits for the file to be checked. -/
def refsWaitMessage : String := "Finding references when the file is checked…"

/-- `cur` (the state `onDocSwitched` reset for the document switched to) with the per-document
view state of `snap`, the same document's `Local` when its tab was left: the versions and the text
its kept engine holds, its diagnostics, its labels, its project and check bookkeeping. The engine
is read afresh on the next poll (`wasBusy`), as after any switch. -/
def restoreDoc (cur snap : Local) : Local :=
  { cur with
    version := snap.version, sentLines := snap.sentLines, lastDiags := snap.lastDiags,
    openCheckDone := snap.openCheckDone, kernelRetries := snap.kernelRetries,
    checkWanted := snap.checkWanted, armed := snap.armed, staleUntilIdle := snap.staleUntilIdle,
    projectShown := snap.projectShown, toolchainTag := snap.toolchainTag,
    toolchain := snap.toolchain,
    projectWarning := snap.projectWarning, lastKernelLabel := snap.lastKernelLabel,
    lastCheckLabel := snap.lastCheckLabel, lastKernelRun := snap.lastKernelRun,
    lastCheckRun := snap.lastCheckRun, restartAt := snap.restartAt }

/-- `cur` with the kernel results of `snap` (the same document's `Local` when its tab was left:
the checker's verdict, the lean4lean replay and its errors, each kept only when it described the
text of that moment), moved to op epoch `epoch`, the epoch of the switch that showed the document
again, when its kept engine still holds that text (`sameText`: nothing was sent on the return);
else `cur` without the replay's and re-check's verdict labels (`KernelRun.isVerdict`,
`CheckRun.isVerdict`), which then describe another version. The declaration statuses asked for after
the return then merge them, so a
return shows the kernel marks the document had, without a new check. -/
def restoreKernel (cur snap : Local) (epoch : Nat) (sameText : Bool) : Local :=
  -- a replay's or re-check's verdict label comes back only with the result it names (kept by
  -- `onDocSwitched` only when it described the text left, and only for that same text); else the
  -- labels start again from the initial ones (`kernelLabelSent`), never an older version's
  let keepRoute := sameText && snap.lastRoute?.isSome
  let keepCheck := sameText && snap.lastVerdict?.isSome
  let cur := if !keepRoute && cur.lastKernelRun.any KernelRun.isVerdict then
      { cur with lastKernelLabel := none, lastKernelRun := none } else cur
  let cur := if !keepCheck && cur.lastCheckRun.any CheckRun.isVerdict then
      { cur with lastCheckLabel := none, lastCheckRun := none } else cur
  if !sameText then cur else
  { cur with lastVerdict? := snap.lastVerdict?.map fun (_, v) => (epoch, v),
             lastRoute? := snap.lastRoute?.map fun (_, o) => (epoch, o),
             kernelDiags := if snap.lastRoute?.isSome then snap.kernelDiags else #[] }

/-- Whether a document's worker should start again once a build of its workspace has finished:
its last check failed at the imports (an error on the first line) or its project warned (an
import not built). -/
def needsRestartAfterBuild (l : Local) : Bool :=
  l.projectWarning || l.lastDiags.any fun d => d.severity == .error && d.range.start.line == 0

/-- After a build of the workspace at `root` finished: every kept engine of a document of that
workspace other than the shown one (`activeKey`) whose view state `needsRestartAfterBuild` gets a
restart marked in it, which runs when its tab is shown again (`restoreDoc` carries `restartAt`); a
hidden tab's worker is not restarted at once, so a build does not start every kept worker's
elaboration side by side. -/
def markRestartAfterBuild (br : Bridge) (root : System.FilePath) (activeKey : String) :
    IO Unit := do
  let rootR ← realOr root
  for m in (← br.sh.pool.get).members do
    if m.key == activeKey then continue
    let some r := m.state.root | continue
    let some sn := m.state.snap | continue
    if !needsRestartAfterBuild sn || (← realOr r) != rootR then continue
    br.sh.pool.modify (·.modifyState m.key fun st =>
      { st with snap := some { sn with restartAt := some 0, projectWarning := false } })

/-- The engine label's tail with several kept workers: the active worker's pid, how many workers
are kept and their memory together, ` (pid N, K workers) rss=TM`; `single` (the active worker's own
` (pid N) rss=NM`) with one worker or none. -/
def poolDetail (single : String) (workers : Nat) (totalMb? : Option Nat) : String :=
  if workers ≤ 1 then single else
  let pid := match single.splitOn " (pid " with
    | _ :: rest :: _ => ((rest.splitOn ")").headD "")
    | _ => ""
  let head := if pid.isEmpty then s!" ({workers} workers)" else s!" (pid {pid}, {workers} workers)"
  match totalMb? with
  | some t => s!"{head} rss={t}M"
  | none => head

/-- The engine item's mark while the engine holds a finished check: a word, not a tick. -/
def idleMark : String := "idle"

/-- The tag after the engine item's mark when the engine finished a file Lake gave no answer for
(`EngineRun.noProject`): the file was elaborated without the project's settings. -/
def noProjectTag : String := " [no project settings]"

/-- The tag after the busy mark while the engine has finished the text and the file's own answer
from Lake is still to come: the engine started with the settings another file of the project was
given (`Project.startSetup`), and the file counts as still being checked until Lake confirms
them. -/
def awaitingLakeTag : String := " [awaiting Lake]"

/-- Why what the engine finished before the file's own answer from Lake arrived is no verdict
yet (`EngineRun.noProject`, reported while the engine item still shows the busy mark). -/
def awaitingLakeWhy : String :=
  "Lake has not answered for this file yet; its engine started with the settings of another \
    file of the project"

/-- The message when a document's worker stopped and a new one took its place. -/
def workerRestartedMessage : String :=
  "Engine worker stopped and was restarted: the diagnostics shown are from before, \
    until the file is checked again"

/-- What an engine error's message says when the worker stopped again after its one automatic
restart (the restart is armed again only by a finished check): the file is not checked. -/
def stoppedAgainNote : String := "stopped again after its one automatic restart; "

/-- The infoview's note while the document's worker is stopped (`Engine.EngineStatus.stopped`). -/
def stoppedGoalsNote : String :=
  "The worker for this file stopped: no goals until the file is edited or the engine restarts"

/-- How often (ms) the bridge reads the pool's memory for the status bar (the workers' own
samples are refreshed every few seconds by their watchdogs). -/
def memoryPollMs : Nat := 2000

/-- How often (ms) the bridge checks the pool against the open tabs (`poolUpkeep`). -/
def upkeepMs : Nat := 250

/-- Whether tab `d` would use an engine (a Lean text tab, writable, read, saved once). -/
def needsEngine (d : EditorDoc) : Bool :=
  d.kind == .text && d.lang.hasEngine && !d.readOnly && d.doc.loadError.isNone && !d.isUntitled

/-- The documents of the open tabs of both editor groups that would use an engine (their keys,
`docKey`), and those shown in a group (each group's active tab). The keys of paths no tab holds any
more are dropped from `Shared.keys`. -/
def openEngineDocs (br : Bridge) (s : State) : IO (Array String × Array String) := do
  let groups := #[(s.docs, s.active)] ++ (s.other?.map fun g => #[(g.docs, g.active)]).getD #[]
  let mut held := #[]
  let mut shown := #[]
  let mut paths : Array String := #[]
  for (docs, active) in groups do
    for h : i in [0:docs.size] do
      let d := docs[i]
      paths := paths.push (← Project.absolutize d.doc.path).toString
      if needsEngine d then
        let k := (← docKey br d.doc.path).toString
        held := held.push k
        if i == active then shown := shown.push k
  br.sh.keys.modify fun m => m.filter fun p _ => paths.contains p
  return (held, shown)

/-- The kept engines of the open tabs other than the focused one (`focus`, its key) whose text is
not the one their engine holds (a tab reloaded from the disk while hidden, after a git checkout in a
terminal; an edit not sent before the tab was left): each gets the tab's text as an `update`, in one
op, at the version after the one its tab's view state holds, and the view state forgets its kernel
results (they describe the older text). The op leaves the op epoch as it is (`runOp` with
`onActive := false`): nothing of the active document changed. A tab's `EditorDoc.editGen` is
compared first, so an
unchanged tab costs nothing. -/
def sendHidden (br : Bridge) (s : State) (focus : Option String) : IO Unit := do
  let mut sends : Array (String × Engine.Engine × Nat × String × Nat) := #[]
  for d in s.allDocs do
    if !needsEngine d then continue
    let k := (← docKey br d.doc.path).toString
    if focus == some k || sends.any (·.1 == k) then continue
    let some m := (← br.sh.pool.get).find? k | continue
    if m.state.gen == some d.editGen then continue
    let text := textOf d.buf d.doc.finalNewline
    if text == m.state.text then
      br.sh.pool.modify (·.modifyState k fun st => { st with gen := some d.editGen })
      continue
    let some sn := m.state.snap | continue
    let v := sn.version + 1
    sends := sends.push (k, m.engine, v, text, d.editGen)
    br.sh.pool.modify (·.modifyState k fun st =>
      { st with snap := some { sn with version := v, lastVerdict? := none, lastRoute? := none,
                                       kernelDiags := #[], lastDecl? := none } })
  if sends.isEmpty then return
  -- not an op on the active document: its epoch, and with it its kernel verdicts, stay
  runOp br (onActive := false) fun _ => do
    for (k, e, v, text, gen) in sends do
      e.update v text
      br.sh.pool.modify (·.modifyState k fun st => { st with text, gen := some gen })

/-- The pool against the open tabs, at most every `upkeepMs`: the engine of a document no tab
holds any more is shut down (closing a tab stops its worker; a per-project engine closes that
document, and is shut down with its project's last tab), each kept engine gets its level:
active while its document is shown in an editor group, parked otherwise (`Engine.setParked`), and
the kept engine of a tab other than the focused one gets its tab's text when it changed
(`sendHidden`).
Nothing while an op is in flight, so the active engine is never taken from under it. -/
def poolUpkeep (br : Bridge) (s : State) (loc : Local) (now : Nat) : IO Local := do
  if now < loc.lastUpkeepMs + upkeepMs || (← br.sh.opBusy.get) then return loc
  let loc := { loc with lastUpkeepMs := now }
  let pool ← br.sh.pool.get
  if pool.size == 0 then return loc
  let (held, shown) ← openEngineDocs br s
  for key in pool.unheld held do closeMember br key
  -- a per-project engine closes the documents of its project no tab holds any more
  for m in (← br.sh.pool.get).members do
    let gone := m.state.docs.filter (!held.contains ·)
    if gone.isEmpty then continue
    for d in gone do releaseDoc br m.engine d
    br.sh.pool.modify (·.modifyState m.key fun st =>
      { st with docs := st.docs.filter (held.contains ·) })
  for (key, parked) in (← br.sh.pool.get).levelChanges shown do
    if let some m := (← br.sh.pool.get).find? key then
      m.engine.setParked parked
      br.sh.pool.modify (·.setLevel key parked)
  -- the kept engines of the other tabs get the text their tab holds now
  let focus ← if loc.noEngine then pure none else pure (some (← docKey br loc.path).toString)
  sendHidden br s focus
  return loc

/-- The kept workers and their memory (`EngineUpdate.workers`), when they changed since `loc`
last sent them, at most every `memoryPollMs`; and the total for the engine label. -/
def poolMemory (br : Bridge) (loc : Local) (now : Nat) :
    IO (Local × Option (Array EngineWorker)) := do
  if now < loc.lastMemMs + memoryPollMs then return (loc, none)
  let pool ← br.sh.pool.get
  let us ← pool.usage
  let loc := { loc with lastMemMs := now }
  if us == loc.workersSent then return (loc, none)
  -- each worker under the path its tab shows (the key is the canonical one); a project's server
  -- under its project's folder
  let shown (k : String) := ((pool.find? k).map (·.state.shown)).getD k
  return ({ loc with workersSent := us },
    some (us.map fun u =>
      if u.key.startsWith "project:" then
        { file := (u.key.drop 8).toString, mb? := u.mb?, parked := u.parked, server := true }
      else { file := shown u.key, mb? := u.mb?, parked := u.parked }))

/-! ### The inputs of a check

A document is shown as checked only while its engine confirms that the build products its check
imported are the ones on disk (`Engine.inputs`). The bridge asks the active engine once per op
epoch before it reports `EngineRun.ready`, then every `Config.inputsPollMs`; one kept engine of a
hidden
tab per round; and every engine at once when a build ends. An answer of `changed` restarts the
active document's engine and reports a hidden document as no longer confirmed, with a restart for
when its tab is shown. -/

/-- The message when the active document is checked again because an import was rebuilt. -/
def inputsChangedMessage (what : String) : String :=
  s!"Checking again: {what} was rebuilt since this file was checked"

/-- Why a hidden document's check is no longer confirmed after `i`, its engine's answer about its
inputs (`afterBuild`: the round followed a build; `tracks`: the engine lists its imports), and
whether its engine restarts when the tab is shown; `none`: still confirmed. -/
def unconfirmedWhy (i : Engine.InputsState) (afterBuild tracks : Bool) :
    Option (String × Bool) :=
  match i with
  | .changed what => some (s!"{what} was rebuilt since this file was checked", true)
  | .unchanged _ => none
  | .untracked =>
    if afterBuild then some ("the project was built since this file was checked", true)
    else if tracks then some ("its engine has not reported a finished check", false)
    else none

/-- Asks engines about their inputs on one background task (single-flight): the active engine
(`active?`, with the op epoch) and the kept engines `members` (pool key, engine). The answers are
left in `Shared.inputsAnswers`; an engine that throws answers `untracked`. -/
def startInputs (br : Bridge) (active? : Option (Engine.Engine × Nat))
    (members : Array (String × Engine.Engine)) (afterBuild : Bool) : IO Unit := do
  br.sh.inputsBusy.set true
  let _ ← IO.asTask (prio := .dedicated) do
    try
      if let some (e, epoch) := active? then
        let i ← try e.inputs catch _ => pure .untracked
        br.sh.inputsAnswers.modify (·.push ("", epoch, afterBuild, i))
      for (k, e) in members do
        let i ← try e.inputs catch _ => pure .untracked
        br.sh.inputsAnswers.modify (·.push (k, 0, afterBuild, i))
      br.sh.inputsRounds.modify (· + 1)
    finally
      br.sh.inputsBusy.set false

/-- The pool key of the engine whose document is the shown tab's: the active engine's
(`Shared.activeKey`), and none while the shown tab has no engine (a Markdown tab, a restricted
one): the engine that was active before it is then a hidden tab's, asked as the others are. -/
def shownKey (br : Bridge) (loc : Local) : IO (Option String) := do
  if loc.noEngine then return none
  br.sh.activeKey.get

/-- Takes the answers about the engines' inputs (`startInputs`). The active engine's, of the
current op epoch: `changed` schedules its restart now and says why; anything else confirms the
epoch (`Local.inputsEpoch?`). A hidden tab's engine: when its check is no longer confirmed
(`unconfirmedWhy`), each of its hidden documents is reported so (`EngineRun.unconfirmed`), once,
with a restart for when its tab is shown. -/
def takeInputs (br : Bridge) (s : State) (loc : Local) (now : Nat) :
    IO (Local × Array EngineUpdate) := do
  let mut loc := loc
  let mut ups : Array EngineUpdate := #[]
  let answers ← br.sh.inputsAnswers.swap #[]
  if answers.isEmpty then return (loc, ups)
  let epoch ← br.sh.opEpoch.get
  let activeKey ← shownKey br loc
  for (key, ep, afterBuild, i) in answers do
    if key.isEmpty then
      if ep != epoch || loc.noEngine then continue
      match i with
      | .changed what =>
        if loc.restartAt.isNone then
          loc := { loc with restartAt := some now, inputsEpoch? := none }
          ups := ups.push { path := some loc.path, message := some (inputsChangedMessage what) }
      | .untracked =>
        -- an engine that lists no imports: its documents are checked again after a build
        if afterBuild && loc.kind == .external && loc.restartAt.isNone then
          loc := { loc with restartAt := some now, inputsEpoch? := none }
        else loc := { loc with inputsEpoch? := some ep }
      | .unchanged _ => loc := { loc with inputsEpoch? := some ep }
    else
      if activeKey == some key then continue
      let some m := (← br.sh.pool.get).find? key | continue
      if m.state.unconfirmed then continue
      let some (why, restart) := unconfirmedWhy i afterBuild (m.state.kind != .external)
        | continue
      br.sh.pool.modify (·.modifyState key fun st =>
        let snap := if restart then st.snap.map fun sn => { sn with restartAt := some 0 }
          else st.snap
        { st with unconfirmed := true, snap })
      -- the member's documents, by the paths their tabs name them
      let activeDoc ← if loc.noEngine then pure none
        else pure (some (← docKey br loc.path).toString)
      for d in s.allDocs do
        if !needsEngine d then continue
        let k := (← docKey br d.doc.path).toString
        if some k == activeDoc then continue
        if k == key || m.state.docs.contains k then
          ups := ups.push { path := some d.doc.path, engineRun := some (.unconfirmed why) }
  return (loc, ups)

/-- Starts the next round of questions about the engines' inputs when one is due and none is in
flight: the active engine (`active?`, given only while it states its check finished) at once
while its epoch is not confirmed, else every `Config.inputsPollMs`; with it one kept engine of a
hidden
tab (in turn), or every one after a build (`Local.inputsSweep`). The external engine's members
are asked only after a build. -/
def askInputs (br : Bridge) (loc : Local) (now : Nat) (active? : Option Engine.Engine) :
    IO Local := do
  if ← br.sh.inputsBusy.get then return loc
  let epoch ← br.sh.opEpoch.get
  let unconfirmed := active?.isSome && loc.inputsEpoch? != some epoch
  if !unconfirmed && !loc.inputsSweep && now < loc.lastInputsMs + br.cfg.inputsPollMs then
    return loc
  let activeKey ← shownKey br loc
  let hidden := (← br.sh.pool.get).members.filter fun m =>
    some m.key != activeKey && !m.state.unconfirmed &&
      (loc.inputsSweep || m.state.kind != .external)
  -- an unconfirmed epoch asks the active engine alone, so its answer is not kept waiting
  let periodic := loc.inputsSweep || now ≥ loc.lastInputsMs + br.cfg.inputsPollMs
  let members := if loc.inputsSweep then hidden
    else if periodic then hidden[loc.inputsCursor % max hidden.size 1]?.toArray
    else #[]
  if active?.isNone && members.isEmpty then
    -- a round with no engine to ask is answered in full at once
    br.sh.inputsRounds.modify (· + 1)
    return { loc with inputsSweep := false, lastInputsMs := if periodic then now else
      loc.lastInputsMs }
  let (afterBuild, lastInputsMs, inputsCursor) :=
    (loc.inputsSweep, if periodic then now else loc.lastInputsMs,
      if periodic then loc.inputsCursor + 1 else loc.inputsCursor)
  startInputs br (active?.map (·, epoch)) (members.map fun m => (m.key, m.engine)) afterBuild
  return { loc with inputsSweep := false, lastInputsMs, inputsCursor }

/-- A build of a workspace ended: nothing counts as confirmed until the engines were asked again
(`askInputs`, every engine at once). -/
def afterBuild (loc : Local) : Local :=
  { loc with inputsSweep := true, inputsEpoch? := none }

/-- `loc` with nothing of its engine's kernel and re-check results: the labels are sent afresh
(`check: -`), the results go, and the check after open runs again. For an engine that starts
over (a restart, a new engine with the file's own setup, a worker the engine replaced by
itself): what the run before it found was found against the imports of that run. The caller
also sends the tab empty declaration statuses (`forgotStatuses`), so no mark of the run before
stays in the gutter. -/
def forgetCheck (loc : Local) : Local :=
  { loc with openCheckDone := false, checkWanted := false, routeWanted := false,
             kernelLabelSent := false, lastKernelLabel := none, lastCheckLabel := none,
             lastKernelRun := none, lastCheckRun := none, lastVerdict? := none,
             lastRoute? := none, kernelDiags := #[], lastDecl? := none, lastDeclGen? := none,
             lastDeclRun? := none, declWanted := false, kernelRetries := 0 }

/-- The declaration statuses a tab gets when its engine starts another run (`forgetCheck`): none,
of no text, so the marks of the run before leave the gutter until the new run's arrive. -/
def forgotStatuses : UIDeclStatuses := {}

/-- Why a hidden tab's check is no longer confirmed when no engine is kept for its file. -/
def notKeptWhy : String := "no engine is kept for it while its tab is hidden"

/-- Why a hidden tab's check is no longer confirmed when its kept engine began another run by
itself (its worker was replaced: its memory limit, a loop that did not stop). -/
def newRunWhy : String := "its engine started again since this file was checked"

/-- What to tell the open tabs that an engine no longer serves as they show (the reports, and the
keys of the kept engines whose documents are thereby said to be no longer confirmed); nothing is
changed here. Every tab that would use an engine (`needsEngine`), in both editor groups, other
than the one the bridge follows (its engine item is the status step's, or `pollNoEngine`'s):

* with `trust`, workspace trust is asked for its file: refused, the tab is `restricted` whatever
  it showed; allowed again, a tab that said `restricted` says nothing (`EngineRun.none`) until it
  is checked;
* a tab whose engine item claims an engine (`ready`, `busy`, `noProject`) and for whose file, as
  the tab names it now (`docKey`), the pool keeps none is `unconfirmed` (`notKeptWhy`), or
  `restricted` when trust refuses its folder: its file or folder was renamed, its engine was
  stopped or closed, or an engine outside the pool went on to another tab;
* a tab whose kept engine has begun another run than the one it was last read in while its tab
  was shown (`Engine.runs` against `DocMember.run`) is `unconfirmed` (`newRunWhy`), once. -/
def tabsToTell (br : Bridge) (s : State) (loc : Local) (trust : Bool) :
    IO (Array EngineUpdate × Array String) := do
  let pool ← br.sh.pool.get
  let focus ← if loc.noEngine then pure none else pure (some (← docKey br loc.path).toString)
  let mut ups : Array EngineUpdate := #[]
  let mut marked : Array String := #[]
  let mut seen : Array System.FilePath := #[]
  for d in s.allDocs do
    if !needsEngine d || seen.contains d.doc.path then continue
    seen := seen.push d.doc.path
    if loc.noEngine && d.doc.path == loc.path then continue
    let k := (← docKey br d.doc.path).toString
    if focus == some k then continue
    let item := d.verdict.engine.map (·.1)
    let tell (run : EngineRun) : EngineUpdate := { path := some d.doc.path, engineRun := some run }
    let mut allowed? : Option Bool := none
    if trust then
      let a ← engineAllowed d.doc.path
      allowed? := some a
      if !a then
        if item != some .restricted then ups := ups.push (tell .restricted)
        continue
      if item == some .restricted then
        ups := ups.push (tell .none)
        continue
    let claims := match item with
      | some .ready | some .busy | some (.noProject _) => true
      | _ => false
    if !claims then continue
    match pool.members.find? fun m => m.key == k || m.state.docs.contains k with
    | none =>
      let a ← match allowed? with
        | some a => pure a
        | none => engineAllowed d.doc.path
      ups := ups.push (tell (if a then .unconfirmed notKeptWhy else .restricted))
    | some m =>
      if m.state.unconfirmed || marked.contains m.key then continue
      if let some r := m.state.run then
        if (← m.engine.runs) != r then
          ups := ups.push (tell (.unconfirmed newRunWhy))
          marked := marked.push m.key
  return (ups, marked)

/-- **The one place where a tab is told that the engine behind what it shows is gone**
(`tabsToTell`): at once after an engine left the bridge, the shown document changed or trust may
have changed (`Shared.audit`, with workspace trust asked for every tab), and every
`Config.holdMs` whatever happened (without the trust question for tabs that claim nothing). An op
in flight does not hold it back: an op replaces the engine of the document the bridge follows
only, which is not judged here. -/
def holdTabs (br : Bridge) (s : State) (loc : Local) (now : Nat) :
    IO (Local × Array EngineUpdate) := do
  let asked ← br.sh.audit.swap false
  if !asked && now < loc.lastHoldMs + br.cfg.holdMs then return (loc, #[])
  let (ups, marked) ← tabsToTell br s loc asked
  for k in marked do
    br.sh.pool.modify (·.modifyState k fun st => { st with unconfirmed := true })
  return ({ loc with lastHoldMs := now }, ups)

/-- How long (ms) a supervised engine may take to start before the status says it
is not responding. -/
def stallMs : Nat := 10000

/-- The status detail while the supervised engine is still being created after `stallMs`: Lake's
lookup of the file (`lake setup-file`, `lake env`) is what runs then. -/
def lookupWaitNote : String := "waiting for Lake's lookup"

/-- The message, once, when the supervised engine is still being created after `ms`. -/
def lookupWaitMessage (ms : Nat) : String :=
  s!"Engine: still starting: Lake's lookup of this file (lake setup-file) has taken more than \
    {ms / 1000} s"

/-- The project warning as the message line shows it: after Lake's lookup took longer than its
limit (`Project.isLookupTimeout`), how to try again (`key`: Restart Engine's key). A lookup that
was stopped because workspace trust was taken back (`Project.isLookupStopped`) says only that:
a restart is refused while the folder is restricted. -/
def projectWarningMessage (w key : String) : String :=
  if Project.isLookupTimeout w then s!"project: {w}; Restart Engine ({key}) looks it up again"
  else s!"project: {w}"

/-- The supervised engine is not responding: its worker never said `hello`
(the status label ends in `Supervised.noAnswerTag`), or it is still being created after
`stallMs` (`creatingStalled`). -/
def supervisedStalled (kind : EngineKind) (label? : Option String) (creatingStalled : Bool) :
    Bool :=
  kind == .supervised && (creatingStalled || label?.any (·.endsWith Engine.Supervised.noAnswerTag))

/-- `Hooks.poll`: the bridge's per-tick work (the steps are in the module docstring). Starts the
ops and background requests that are due and returns what changed as `EngineUpdate`s, for the
active document (`path`) and the navigation answers. -/
def poll (br : Bridge) (s : State) : IO (Array EngineUpdate) := do
  let now ← IO.monoMsNow
  let cfg := br.cfg
  let mut loc ← br.loc.get
  if loc.noEngine then
    -- the hidden tabs' engines are still asked about their inputs
    let (locI, inputUps) ← takeInputs br s loc now
    let (locH, holdUps) ← holdTabs br s locI now
    br.loc.set (← poolUpkeep br s locH now)
    let inputUps := inputUps ++ holdUps
    let base ← pollNoEngine br s (← br.loc.get)
    -- the Build panel and the blueprint mirror also for tabs without an engine
    let loc0 ← br.loc.get
    let (loc1, d?, firstDone) ← pollBuild br s loc0
    let (loc2, bp?) ← pollBlueprint br s loc1
    let loc2 := if firstDone then afterBuild loc2 else loc2
    br.loc.set (← askInputs br loc2 now none)
    if firstDone then
      if let some r ← br.sh.build.get then
        Project.invalidate r.root
        markRestartAfterBuild br r.root (← docKey br loc1.path).toString
    let msg? := if firstDone then d?.map fun d => s!"Build: {d.summary}" else none
    return base ++ inputUps ++
      (if d?.isSome || bp?.isSome then #[{ build := d?, blueprint := bp?, message := msg? }] else
      #[])
  let mut out : EngineUpdate := {}
  -- the engines' answers about their inputs, first: a changed import restarts the engine in
  -- this same poll (step 1), so the document is never reported ready in between
  let (locI, inputUps) ← takeInputs br s loc now
  loc := locI
  -- the tabs against the engines that are kept: a tab no engine serves any more is told so
  let (locH, holdUps) ← holdTabs br s loc now
  loc := locH
  let inputUps := inputUps ++ holdUps
  -- too many imports in this process; move this tab to the external engine
  if loc.kind == .embedded && !loc.switchWanted then
    let maxI ← maxImports
    let n ← Ideil.Engine.Embedded.importCount.get
    if maxI > 0 && n > maxI then
      loc := { loc with kind := .external, switchWanted := true, switchMsg := importGuardMessage n,
                        label := "" }
      br.loc.set loc
  -- 0. the active tab changed: open it once no op is in flight
  if loc.switchWanted && !(← br.sh.opBusy.get) then
    let epoch ← br.sh.opEpoch.get
    -- the document's kept engine, if the pool has one, and its view state from when it was left
    -- (a per-document key needs no workspace root)
    let key ← docKey br loc.path
    let pool ← br.sh.pool.get
    let kept? := (poolKey loc.kind key none).bind pool.find?
    let kept? := kept?.filter (·.state.kind == loc.kind)
    let text := stateText s
    let gen := some s.cur.editGen
    match kept?.bind (·.state.snap) with
    | some snap =>
      -- the kept engine holds the text it had: the switch sends nothing (`switchOp`)
      let sameText := kept?.any (·.state.text == text)
      loc := { restoreKernel (restoreDoc loc snap) snap (epoch + 1) sameText with
                switchWanted := false, pending := false, version := snap.version + 1,
                switchEpoch := epoch + 1, sentLines := s.buf.lines, sentGen := gen }
    | none =>
      loc :=
        { loc with switchWanted := false, pending := false, version := 0, switchEpoch := epoch + 1,
                        sentLines := s.buf.lines, sentGen := gen }
    -- the run its kept engine was in when the document was last the shown one: another one by
    -- now is found at the first read of its status after the switch
    loc := { loc with runSeen := kept?.bind (·.state.run) }
    if !loc.switchMsg.isEmpty then out := { out with message := some loc.switchMsg }
    -- shown again: its engine is asked about its inputs afresh
    if let some m := kept? then
      br.sh.pool.modify (·.modifyState m.key fun st => { st with unconfirmed := false })
    runOp br (switchOp br loc.kind loc.path text (version := loc.version) (gen := gen))
  loc ← poolUpkeep br s loc now
  let switching := loc.switchWanted || (← br.sh.opEpoch.get) < loc.switchEpoch
  -- 1. scheduled or forced restart
  if let some t := loc.restartAt then
    -- workspace trust asked again first, the path made canonical now: a trusted folder replaced
    -- by a link to an untrusted one is in restricted mode at the restart, as at a fresh open
    if now ≥ t && !(← br.sh.opBusy.get) && !switching && !(← engineAllowed loc.path) then
      -- the document's engine and every kept engine of its workspace stop
      let root ← poolRoot loc.path
      for m in (← br.sh.pool.get).members do
        if root.isSome && m.state.root == root then closeMember br m.key
      closeMember br (← docKey br loc.path).toString
      runOp br fun eng? => do
        if let some e := eng? then release br e (background := false)
        detach br
      loc := { loc with restartAt := none, pending := false, noEngine := true,
                        noEngineShown := false, restricted := true }
    else if now ≥ t && !(← br.sh.opBusy.get) && !switching then
      -- unsent edits ride along with the restart
      let edited := loc.pending
      let v := loc.version + 1
      -- a supervised worker that died is replaced for this document only; its last diagnostics
      -- stay, marked stale, until the new worker has checked the file
      let died := loc.kind == .supervised && loc.shownError.isSome
      if died then out := { out with message := some workerRestartedMessage }
      -- `shownError` stays: the old error is still in the refs until the restart
      -- op clears it, and must not be re-announced as a new one
      let gen := some s.cur.editGen
      -- a restart imports again: no kernel or re-check verdict of the run before it stays
      let fresh := forgetCheck loc
      out := { out with declStatus := some forgotStatuses }
      loc := { fresh with
                        restartAt := none, pending := false, version := v, sentLines := s.buf.lines,
                        sentGen := gen, staleUntilIdle := loc.staleUntilIdle || died }
      -- the text made in the op's task (`stateTextLater`)
      let later := stateTextLater s
      -- after a lookup Lake gave no answer to (too long, stopped, failed, imports not built), a
      -- restart looks the file up again: a new engine (a pooled one replaces the document's
      -- member, which is shut down)
      let relookup := (← br.sh.project.get).any (·.warning?.isSome)
      if relookup then loc := { loc with projectShown := false, projectWarning := false }
      runOp br fun eng? => do
        let text ← later
        match eng? with
        | some e =>
          -- a pooled engine that is no longer in the pool was stopped: a new one takes its place
          -- (restarting it would start a worker no rule of the pool reaches)
          let pooled := (← br.sh.engineTag.get).any fun (k, _) => (poolSharing k).isSome
          let kept ← match ← br.sh.activeKey.get with
            | some k => pure ((← br.sh.pool.get).contains k)
            | none => pure false
          let orphan := pooled && !kept
          if relookup || orphan then
            if (poolSharing loc.kind).isNone || orphan then release br e (background := false)
            detach br
            openOp br loc.kind loc.path text gen none
          else
            e.restart
            if edited then
              e.update v text
              noteActive br text gen
        | none => openOp br loc.kind loc.path text gen none
  -- 1b. the file's own Lake answer, late: its engine started from the project record
  if !(← br.sh.opBusy.get) && !switching then
    if let some info ← br.sh.project.get then
      if let some v ← info.lateVerdict? (← br.sh.engineDoc.get) then
        br.sh.project.set (some { info with check? := none })
        match v with
        | .same => pure ()
        | .warn w =>
          br.sh.project.set (some { info with check? := none, warning? := some w })
          loc := { loc with projectShown := false }
        | .restart why =>
          -- a new engine with the file's own setup (cached now); the old one's answers are
          -- dropped like a switch's
          out := { out with message := some s!"project: {why}" }
          let epoch ← br.sh.opEpoch.get
          let fresh := forgetCheck loc
          out := { out with declStatus := some forgotStatuses }
          loc := { fresh with pending := false, version := 0, switchEpoch := epoch + 1,
                              sentLines := s.buf.lines, sentGen := some s.cur.editGen,
                              runSeen := none }
          let later := stateTextLater s
          let gen := some s.cur.editGen
          runOp br fun eng? => do
            if let some e := eng? then release br e (background := false)
            br.sh.engine.set none
            openOp br loc.kind loc.path (← later) gen none
  -- 2. debounced edit
  let eng? ← br.sh.engine.get
  if loc.pending then
    if let some eng := eng? then
      if now - loc.lastEditMs ≥ cfg.debounceMs && !(← br.sh.opBusy.get) && !switching then
        let v := loc.version + 1
        let gen := some s.cur.editGen
        loc := { loc with pending := false, version := v, sentLines := s.buf.lines,
                          sentGen := gen }
        -- the text made in the op's task (`stateTextLater`), not in this frame
        let later := stateTextLater s
        runOp br fun _ => do
          let text ← later
          eng.update v text
          -- what the engine holds now, for a return to this tab
          noteActive br text gen
  -- the supervised engine could not be started; this tab runs embedded
  if let some (some m) ← br.sh.supervisedFailed.get then
    br.sh.supervisedFailed.set (some none)
    if loc.kind == .supervised then loc := { loc with kind := .embedded, label := "" }
    out := { out with message := some m }
  -- 3. status, errors, label
  let opBusy ← br.sh.opBusy.get
  let st? ← eng?.mapM (·.status)
  -- a one-shot engine note (`worker restarted at N MB`)
  if let some n := st?.bind (·.note?) then
    if out.message.isNone then out := { out with message := some n }
    -- the watchdog replaced the worker (memory, a loop that did not stop): the same stale rule
    if n.startsWith "worker restarted" then loc := { loc with staleUntilIdle := true }
  -- the engine's own run number against the one last read for this document (kept with its view
  -- state while its tab was hidden): another one means the engine started a process by itself
  -- since, which imported again. Nothing the run before said stays (`forgetCheck`: no kernel or
  -- re-check verdict, no declaration statuses; a re-check that is owed stays owed), and the op
  -- epoch moves as after an op on the engine, so every answer still on its way from the process
  -- before is out of date, the inputs are confirmed again by the new one, and the next poll that
  -- finds it not busy ends a busy stretch (`idleEpoch?`) even when no poll saw it busy. (Not
  -- while a switch runs: the engine read then may still be the document's left.)
  if !switching then
    if let some st := st? then
      if loc.runSeen.any (· != st.run) then
        br.sh.opEpoch.modify (· + 1)
        loc := { forgetCheck loc with checkWanted := loc.checkWanted }
        out := { out with declStatus := some forgotStatuses }
      if loc.runSeen != some st.run then
        loc := { loc with runSeen := some st.run }
        -- kept beside the document's engine, for the audit of the tabs while it is hidden
        if let some k ← br.sh.activeKey.get then
          br.sh.pool.modify (·.modifyState k fun m => { m with run := some st.run })
  let err := (st?.bind (·.lastError)) <|> (← br.sh.opError.get)
  -- the engine's own statement that it finished the version it holds (`EngineStatus.finished`):
  -- the only thing that ends `busy`. An engine that is merely silent (its worker ended and the
  -- exit is not reported yet, a worker just started, a status not read) has not finished.
  let stated := (st?.any (·.finished.isSome)) && err.isNone
  let halted := err.isSome || (st?.any (·.stopped))
  let busy := opBusy || switching || loc.pending || (st?.map (·.busy)).getD false ||
    (st?.isSome && !stated && !halted)
  -- an op started and ended, and the engine finished its text, between two reads of the status:
  -- no poll saw it busy, yet this poll ends a "busy" as any other does (step 4: the diagnostics,
  -- the tokens and statuses, the checks); otherwise the new text would be reported checked with
  -- the diagnostics of the text before. (Not busy means no op in flight, so the epoch read here
  -- is stable: ops start on this thread only.)
  let epochNow ← br.sh.opEpoch.get
  let missed := st?.isSome && !busy && !loc.wasBusy && loc.idleEpoch? != some epochNow
  if st?.isSome && !busy then loc := { loc with idleEpoch? := some epochNow }
  -- what the start of a busy stretch does about the replay (below) is done here for it: the
  -- lean4lean errors and the replay's label belong to the version before
  if missed then
    if !loc.kernelDiags.isEmpty then loc := { loc with kernelDiags := #[] }
    if loc.kind != .external && cfg.kernel == .lean4lean then
      out := { out with kernelLabel := some "kernel: lean4lean ⟳",
                        kernelRun := some .replayRunning }
  if busy && !loc.wasBusy then
    loc := { loc with busySinceMs := now }
    -- the infoview shows `(updating…)` until fresh goals arrive
    out := { out with infoStale := some true }
    -- lean4lean errors belong to the previous version
    if !loc.kernelDiags.isEmpty then
      loc := { loc with kernelDiags := #[] }
      out := { out with diagnostics := some (loc.lastDiags.map convertDiag) }
    if loc.kind != .external && cfg.kernel == .lean4lean then
      out := { out with kernelLabel := some "kernel: lean4lean ⟳",
                        kernelRun := some .replayRunning }
  if !loc.kernelLabelSent then
    loc := { loc with kernelLabelSent := true }
    out := { out with kernelLabel := some (initialKernelLabel cfg loc.kind loc.toolchain),
                      kernelRun := some (initialKernelRun cfg loc.kind),
                      engineRefusals := some (refusalsFor loc.kind loc.toolchain) }
    if cfg.checker == .off then
      out := { out with checkLabel := some "check: off", checkRun := some .off }
    else if loc.kind == .external then
      out := { out with checkLabel := some (Engine.External.Limits.checkLabel loc.toolchain),
                        checkRun := some (externalCheckRun loc.toolchain) }
    else out := { out with checkLabel := some "check: -", checkRun := some .none }
    -- a document back on its kept engine shows its labels as they were
    if let some k := loc.lastKernelLabel then
      out := { out with kernelLabel := some k,
                        kernelRun := loc.lastKernelRun.orElse (fun _ => out.kernelRun) }
    if let some c := loc.lastCheckLabel then
      out := { out with checkLabel := some c,
                        checkRun := loc.lastCheckRun.orElse (fun _ => out.checkRun) }
  if err != loc.shownError then
    -- recovered: drop the stale "engine error" message
    if err.isNone && s.message.startsWith "engine error" then
      out := { out with message := some "" }
    loc := { loc with shownError := err }
    if let some e := err then
      -- a dead worker or `lean --server` restarts once by itself; an embedded error does not
      let auto := loc.kind != .embedded && loc.armed && loc.restartAt.isNone
      if auto then
        loc := { loc with armed := false, restartAt := some (now + cfg.autoRestartDelayMs) }
        -- what the document showed before the worker stopped stays until its replacement is idle
        if loc.kind == .supervised then loc := { loc with staleUntilIdle := true }
      -- a worker that stops again after its restart says so: the restart message before it
      -- must not read as if a worker were running
      let again := if loc.kind != .embedded && !loc.armed && loc.restartAt.isNone then
        stoppedAgainNote else ""
      let hint := if auto then " (restarting in 1 s)"
        else s!" ({again}{KeyMap.keyName cfg.gui .restartEngine} restarts)"
      -- the goals will not be updated by this engine: no `(updating…)`
      out :=
        { out with message := some s!"engine error: {firstLine e}{hint}", infoStale := some false }
  -- a document whose worker stopped is not checked: its goals are dropped, none are asked
  let stopped := err.isNone && !busy && (st?.any (·.stopped))
  if stopped && !loc.stopped then
    out := { out with goals := some ({ note? := some stoppedGoalsNote }, s.buf.cur),
                      infoStale := some false }
  loc := { loc with stopped }
  -- checked: the engine stated so, and confirmed its inputs at this op epoch (`takeInputs`)
  let confirmed := loc.inputsEpoch? == some (← br.sh.opEpoch.get)
  -- and its setup is the file's own: an engine started from the project record runs with the
  -- options Lake gave another file until Lake's answer for this one arrives
  -- (`ProjectInfo.check?`), and is still checking until then
  let project? ← br.sh.project.get
  let awaiting := !switching && project?.any (·.check?.isSome)
  let ready := stated && !busy && !stopped && confirmed && !awaiting
  -- the idle mark is a word, never a tick: the item says what the engine does, not that the
  -- file has no problems
  let mark := if err.isSome || stopped then "✗" else if ready then idleMark
    else if eng?.isNone && !busy then "-" else "⟳"
  -- `embedded ⟳ L42` while busy with a known progress line (1-based)
  let progress? := if busy && !switching then st?.bind (·.progressLine) else none
  let progressTag := progressTagOf progress? err.isSome
  -- the worker's pid and RSS after the label (`View.statusText` drops them when the bar
  -- is narrow)
  let (loc', workers?) ← poolMemory br loc now
  loc := loc'
  if workers?.isSome then out := { out with workers := workers? }
  let detail := if loc.kind == .supervised then
    poolDetail ((st?.map fun st => supervisedDetail st.label).getD "") loc.workersSent.size
      (Engine.Pool.totalMb loc.workersSent)
    else ""
  -- a supervised engine that is still being created after `stallMs` (Lake's lookup of the file
  -- runs then), or a worker that never said `hello` (its own note says why, `Supervised.status`):
  -- `supervised ○ (…)`, and the lookup's message once
  let creatingStalled := loc.kind == .supervised && opBusy && eng?.isNone &&
    now ≥ (← br.sh.opSinceMs.get) + stallMs
  let stalled := err.isNone && supervisedStalled loc.kind (st?.map (·.label)) creatingStalled
  let stallNote := if creatingStalled then lookupWaitNote else Engine.Supervised.noAnswerNote
  let (mark, detail) := if stalled then ("○", s!" ({stallNote})")
    else (mark, (detail.splitOn Engine.Supervised.noAnswerTag).head!)
  if creatingStalled && !loc.stallShown && out.message.isNone then
    out := { out with message := some (lookupWaitMessage stallMs) }
  loc := { loc with stallShown := creatingStalled }
  -- the replacement of a worker that stopped is idle: its diagnostics are read (step 4)
  if loc.staleUntilIdle && !busy && err.isNone then
    loc := { loc with staleUntilIdle := false }
    -- the restart message has done its job: the message line shows the cursor's diagnostic again
    if s.message == workerRestartedMessage && out.message.isNone then
      out := { out with message := some "" }
  let staleTag := if loc.staleUntilIdle then " stale" else if stopped then " stopped" else ""
  -- Lake gave no answer for this file (its lookup took too long, was stopped, failed, or named
  -- imports that are not built): the engine elaborated it without the project's settings, so its
  -- finished check is said as that and never as `ready` (read here, before the report, so no
  -- poll states `ready` first; while a switch runs the record is the previous document's)
  let projectWhy? := if switching then none else project?.bind (·.warning?)
  let finished := ready && !stalled && !loc.staleUntilIdle
  -- the engine finished and only Lake's own answer is missing: what it found is shown as found
  -- without the project's settings (no dash, no tick anywhere) until the answer arrives
  let awaitingOnly := awaiting && stated && !busy && !stopped && confirmed && err.isNone &&
    !stalled && !loc.staleUntilIdle
  let projectTag := if finished && projectWhy?.isSome then noProjectTag
    else if awaitingOnly then awaitingLakeTag else ""
  let label :=
    s!"{loc.kind.name} {mark}{progressTag}{staleTag}{projectTag}{loc.toolchainTag}{detail}"
  if label != loc.label then
    loc := { loc with label }
    -- the same facts as data: the tabs and the status bar's colours read these
    let run : EngineRun := if err.isSome || stopped then .stopped
      else if finished then
        match projectWhy? with
        | some why => .noProject why
        | none => .ready
      else if awaitingOnly then .noProject awaitingLakeWhy
      else if eng?.isNone && !busy then .none else .busy
    out := { out with engineLabel := some label, engineRun := some run }
  -- the next round of questions about the inputs (the active engine only once it finished)
  loc ← askInputs br loc now
    (if stated && !busy && !stopped && !switching then eng? else none)
  -- 4. diagnostics: on every idle transition, then on change
  if let some eng := (if switching then none else eng?) then
    let finished := (loc.wasBusy || missed) && !busy
    -- one automatic restart is allowed again only once the engine stated a finished check:
    -- never by a worker that went silent
    if finished && stated then loc := { loc with armed := true }
    let due := if busy then now - loc.busySinceMs ≥ cfg.progressiveAfterMs
      else finished || now - loc.lastDiagPollMs ≥ cfg.idlePollMs
    -- a replaced worker's document keeps its last diagnostics until the new worker is idle
    if due && !loc.staleUntilIdle then
      let ds ← eng.diagnostics
      loc := { loc with lastDiagPollMs := now }
      if finished || ds != loc.lastDiags then
        loc := { loc with lastDiags := ds }
        out := { out with diagnostics := some ((ds ++ loc.kernelDiags).map convertDiag) }
    -- 4a. semantic tokens: on the idle transition and every `progressiveAfterMs` while
    -- busy; only when the engine holds `sentLines` (no op in flight), single-flight.
    -- On a big file the progressive refreshes (each a full token / status list over the
    -- worker's JSON, then a highlight rebuild) come less often: every `progressiveAfterMs` per
    -- 5000 lines (10 s on a 50 000-line file); the idle transition still refreshes at once
    let every := cfg.progressiveAfterMs * max 1 (loc.sentLines.size / 5000)
    -- (the tokens of a finished text stay wanted while another request is in flight, as the
    -- statuses below)
    if finished then loc := { loc with semWanted := true }
    let semDue := loc.semWanted || (busy && now - loc.lastSemMs ≥ every)
    if semDue && err.isNone && !opBusy && !(← br.sh.semBusy.get) then
      loc := { loc with lastSemMs := now, semWanted := false }
      startSemTokens br eng (← br.sh.opEpoch.get) loc.sentLines
    -- 4a'. declaration status: the same schedule as the semantic tokens
    -- (the statuses of a finished text stay wanted while another request is in flight: a
    -- request of the tab shown before, a progressive one)
    if finished then loc := { loc with declWanted := true }
    let declDue := loc.declWanted || (busy && now - loc.lastDeclMs ≥ every)
    if declDue && err.isNone && !opBusy && loc.kind != .external && !(← br.sh.declBusy.get) then
      let ep ← br.sh.opEpoch.get
      loc := { loc with lastDeclMs := now, declWanted := false, declRunGen? := loc.sentGen,
                        declRunRun? := some ep }
      startDeclStatus br eng ep loc.sentLines
    -- 4b. kernel checks: embedded and supervised (through `kernelCheck` / `verify`)
    if finished && err.isNone && loc.kind != .external then
      if !loc.openCheckDone then
        let clean := !loc.lastDiags.any (·.severity == .error)
        loc := { loc with openCheckDone := true,
                          checkWanted := loc.checkWanted || (clean && cfg.checker != .off) }
      if cfg.kernel == .lean4lean then loc := { loc with routeWanted := true }
    -- a check / replay lost to a worker respawn runs again (twice at most)
    if ← br.sh.checkLost.swap false then
      if loc.kernelRetries < 2 then
        loc := { loc with checkWanted := true, kernelRetries := loc.kernelRetries + 1 }
        out := { out with checkLabel := some "check: pending", checkRun := some .pending }
      else out := { out with checkLabel := some s!"check: n/a ({loc.kind.name})",
                             checkRun := some (.unavailable loc.kind.name) }
    if ← br.sh.routeLost.swap false then
      if loc.kernelRetries < 2 then
        loc := { loc with routeWanted := true, kernelRetries := loc.kernelRetries + 1 }
    let quiet := !busy && err.isNone && !loc.pending
    if quiet && loc.checkWanted && !(← br.sh.checkBusy.get) then
      loc := { loc with checkWanted := false }
      out := { out with checkLabel := some "check: running", checkRun := some .running }
      let ep ← br.sh.opEpoch.get
      loc := { loc with checkRunEpoch? := some ep, checkRunGen? := loc.sentGen }
      startCheck br eng ep
    if quiet && loc.routeWanted && !(← br.sh.routeBusy.get) then
      let ep ← br.sh.opEpoch.get
      loc := { loc with routeWanted := false, routeRunEpoch? := some ep,
                        routeRunGen? := loc.sentGen }
      startRoute br eng ep
  if let some (epoch, lines, toks?) ← br.sh.semAnswer.swap none then
    -- an answer from before the latest op (edit, restart, switch) is dropped
    if epoch == (← br.sh.opEpoch.get) && !switching then
      if let some toks := toks? then
        out := { out with semTokens := some (semLinesOf toks lines) }
  if let some (p, ep, label, run) ← br.sh.checkAnswer.swap none then
    -- a check of the previous tab's document finishing after a switch is dropped; one of an
    -- older version of this document (an edit, a restart or a return since it started) is not
    -- its verdict: the item says the check is still to come (a save asked for it again) or that
    -- none was made of this version. It is this version's only when the engine still holds the
    -- text it held when the check started: no op has ended since (the epoch), none is in flight
    -- (an op in flight has moved `sentGen` to the text on its way, and the epoch moves only at its
    -- end), no edit waits to be sent, and the generation the report will name (`sentGen`) is the
    -- one the check started at
    if p == loc.path then
      if ep == (← br.sh.opEpoch.get) && !loc.pending && !opBusy && !switching &&
          loc.checkRunGen? == loc.sentGen then
        out := { out with checkLabel := some label, checkRun := some run }
      else if loc.checkWanted then
        out := { out with checkLabel := some "check: pending", checkRun := some .pending }
      else out := { out with checkLabel := some "check: -", checkRun := some .none }
  -- declaration statuses and kernel results, merged and re-sent when either changes
  let mut declChanged := false
  if let some v ← br.sh.verdictAnswer.swap none then
    loc := { loc with lastVerdict? := some v }
    declChanged := true
  if let some (epoch, o) ← br.sh.routeAnswer.swap none then
    loc := { loc with lastRoute? := some (epoch, o) }
    declChanged := true
    -- (`busy` holds while an op is in flight; the generation as for the re-check's answer)
    if epoch == (← br.sh.opEpoch.get) && !busy && loc.routeRunGen? == loc.sentGen then
      loc := { loc with kernelDiags := o.errors.map kernelDiag }
      out := { out with kernelLabel := some o.label, kernelRun := some (routeRun o),
                        diagnostics := some ((loc.lastDiags ++ loc.kernelDiags).map convertDiag) }
  let curEpoch ← br.sh.opEpoch.get
  if let some (epoch, lines, ds?) ← br.sh.declAnswer.swap none then
    -- the statuses are the present run's, of the text the engine holds, only when no op has ended
    -- and the engine has not replaced its worker since they were asked for (the epoch, which
    -- both move), and no op is in flight (an op in flight has not moved the epoch yet: a restart
    -- on its way would let the statuses of the run before it through)
    let current := epoch == curEpoch && !switching && loc.declRunRun? == some curEpoch
    match ds? with
    | some ds =>
      if current && !opBusy then
        loc := { loc with lastDecl? := some (epoch, lines, ds),
                          lastDeclGen? := if loc.declRunGen? == loc.sentGen then loc.sentGen
                            else none,
                          lastDeclRun? := loc.declRunRun? }
        declChanged := true
      -- dropped for an op in flight that may leave the epoch (a hidden tab's hand-over): the
      -- statuses are asked for again once it has ended
      else if current then loc := { loc with declWanted := true }
    | none => pure ()
  let kernelRunning := ((← br.sh.routeBusy.get) && loc.routeRunEpoch? == some curEpoch) ||
    ((← br.sh.checkBusy.get) && loc.checkRunEpoch? == some curEpoch)
  if kernelRunning != loc.kernelRunning then
    loc := { loc with kernelRunning }
    declChanged := true
  if declChanged && !switching then
    if let some (epoch, lines, ds) := loc.lastDecl? then
      if epoch == curEpoch then
        let merged := mergeKernel ds loc.lastRoute? loc.lastVerdict? epoch kernelRunning
        out :=
          { out with declStatus :=
                       some (uiDeclStatusesOf (demoteDependentSorry merged loc.lastDiags) lines
                         loc.lastDeclGen? loc.lastDeclRun?) }
  -- progress line, sent when it changes (`none` while idle)
  if !switching && loc.lastProgress != some progress? then
    loc := { loc with lastProgress := some progress? }
    out := { out with progressLine := some progress? }
  loc := { loc with wasBusy := busy }
  -- 4c. Lake project: warning, toolchain tag, build output; read once the switch op is done
  -- (until then the project record is the previous document's)
  if !loc.projectShown && !switching then
    if let some info ← br.sh.project.get then
      let tc := info.toolchainTag?.getD ""
      let route := (info.route?.map (·.name)).getD ""
      loc := { loc with projectShown := true, projectWarning := info.warning?.isSome,
                        toolchain := tc, toolchainTag := Engine.External.Limits.routeTag route tc }
      -- the external engine's labels and refusals name the project's toolchain
      -- (the external engine's kernel and check items never change after this)
      if loc.kind == .external then
        out := { out with engineRefusals := some (refusalsFor loc.kind tc),
                          kernelLabel := some (Engine.External.Limits.kernelLabel tc),
                          kernelRun := some .inline }
        if cfg.checker != .off then
          out := { out with checkLabel := some (Engine.External.Limits.checkLabel tc),
                            checkRun := some (externalCheckRun tc) }
      if let some w := info.warning? then
        if out.message.isNone then
          out := { out with
            message := some (projectWarningMessage w (KeyMap.keyName cfg.gui .restartEngine)) }
      else if let some b := Engine.External.Limits.banner route tc
          ((info.ws?.map (·.elanReason)).getD "") then
        -- once per project and run
        let key := (info.ws?.map (·.root.toString)).getD ""
        if out.message.isNone && !(← br.sh.bannerShown.get).contains key then
          br.sh.bannerShown.modify (·.push key)
          out := { out with message := some b }
  if let some r ← br.sh.build.get then
    -- `pollBuild` is shared with the no-engine path
    let (loc', d?, firstDone) ← pollBuild br s loc
    loc := loc'
    if let some d := d? then
      out := { out with build := some d }
      if firstDone then
        if out.message.isNone then out := { out with message := some s!"Build: {d.summary}" }
        Project.invalidate r.root
        loc := afterBuild loc
        if needsRestartAfterBuild loc && eng?.isSome && loc.restartAt.isNone then
          loc := { loc with projectWarning := false, restartAt := some now }
        markRestartAfterBuild br r.root (← docKey br loc.path).toString
  -- the blueprint mirror
  let (loc', bp?) ← pollBlueprint br s loc
  loc := loc'
  if bp?.isSome then out := { out with blueprint := bp? }
  -- 5. goals: accept a fresh answer, then ask again if the key moved (`goalsStep`, which
  -- `pollGoals` also runs on every tick between the polls); while the engine elaborates, the
  -- goals of the lines it has passed
  -- (the engine's progress counts only from a poll where it holds the current text: without a
  -- status, or with an op in flight, an unsent edit or a switch, it is not known, so `pollGoals`
  -- waits for the next poll rather than trust a status of the text before)
  let stale := opBusy || switching || loc.pending
  let elaborating := stale || (st?.map (·.busy)).getD true
  let progressAt := if stale then none else st?.bind (·.progressLine)
  -- a request made while elaborating is made again once the engine is idle
  let again := loc.goalsWhileBusy && !elaborating && !busy
  loc := { loc with elaborating, progressAt,
                    goalsKey := if again then none else loc.goalsKey,
                    goalsWhileBusy := loc.goalsWhileBusy && !again }
  let (loc', goals?, waiting) ←
    goalsStep br s loc stale elaborating progressAt (err <|> stoppedErr loc) eng? now
  loc := loc'
  if goals?.isSome then out := { out with goals := goals? }
  if waiting && out.infoStale.isNone then out := { out with infoStale := some true }
  let gwidth := max 28 s.infoWidth
  -- the references request's waiting message
  let mut navOut0 : Array EngineUpdate := #[]
  -- 6. navigation requests: start the latest one once the engine holds the current text
  -- (completion 150 ms after it first appeared); every engine gets them (the external engine
  -- says itself what its server does not answer)
  if let some r := s.navReq? then
    if r.id != loc.navSeen then
      if r.path != loc.path || switching then
        if r.path != loc.path then loc := { loc with navSeen := r.id }
      else
        let first := match loc.navFirstSeen with
          | some (i, t) => if i == r.id then t else now
          | none => now
        loc := { loc with navFirstSeen := some (r.id, first) }
        let waited := r.kind != .completion || now ≥ first + 150
        let ready := waited && !(← br.sh.opBusy.get) && !loc.pending && err.isNone
        if r.kind == .references && busy then
          -- references wait until the file is checked: the engine's answer covers only the
          -- finished prefix until then, and an empty one would read as "no references"; the
          -- request is kept here, as automatic requests take the slot meanwhile
          loc := { loc with navSeen := r.id, refsWaiting := some r }
          if !r.auto then navOut0 := navOut0.push { message := some refsWaitMessage }
        else if ready && !(← br.sh.navBusy.get).contains r.kind.tag then
          if let some eng := eng? then
            loc := { loc with navSeen := r.id }
            startNav br eng r (← br.sh.opEpoch.get) loc.sentLines busy (goalWidth := gwidth)
  -- 6b. the references request kept while the file was checked starts once it is (dropped when
  -- the tab changed)
  if let some r := loc.refsWaiting then
    if r.path != loc.path then loc := { loc with refsWaiting := none }
    else if !busy && err.isNone && !(← br.sh.navBusy.get).contains r.kind.tag then
      if let some eng := eng? then
        loc := { loc with refsWaiting := none }
        startNav br eng r (← br.sh.opEpoch.get) loc.sentLines false (goalWidth := gwidth)
  let mut navOut : Array EngineUpdate := navOut0.map ({ · with path := some loc.path })
  for (epoch, u) in ← br.sh.navAnswers.swap #[] do
    -- rename edits are positions in the text they were computed for
    if u.renameEdits.isSome && (epoch != (← br.sh.opEpoch.get) || loc.pending) then
      navOut := navOut.push { path := u.path, message := some "Rename cancelled: the file changed" }
    else navOut := navOut.push u
  -- the labels this document shows, kept with it for a return (`restoreDoc`)
  if let some k := out.kernelLabel then
    loc := { loc with lastKernelLabel := some k, lastKernelRun := out.kernelRun }
  if let some c := out.checkLabel then
    loc := { loc with lastCheckLabel := some c, lastCheckRun := out.checkRun }
  br.loc.set loc
  let empty := out.engineLabel.isNone && out.workers.isNone && out.diagnostics.isNone &&
    out.goalsText.isNone && out.goals.isNone && out.infoStale.isNone &&
    out.message.isNone && out.kernelLabel.isNone && out.checkLabel.isNone && out.build.isNone &&
    out.semTokens.isNone && out.symbols.isNone &&
    out.declStatus.isNone && out.progressLine.isNone && out.audit.isNone &&
    out.blueprint.isNone
  -- the document these answers are for: the reducer drops doc-level fields for another tab
  -- with the generation of the text the engine holds: what its items are about
  -- and the engine run they are of: the op epoch (every op on the document's engine ends by
  -- moving it, and so does a worker the engine replaced by itself)
  let run ← br.sh.opEpoch.get
  return (if empty then #[]
    else #[{ out with path := some loc.path, gen := loc.sentGen, run := some run }]) ++
    inputUps ++ navOut

/-- What keeps the bridge from being at rest for state `s`, as of its last `poll` (`none`: it is
at rest): something it owes the marks is pending, in flight or queued. An op runs or is wanted (a
switch, a restart, an edit not sent, a hidden tab whose kept engine does not hold its text, a kept
engine no tab holds); the tabs are to be held against the kept engines, or one of them is to be
told that no engine serves it (`holdTabs`); the shown document's engine was busy at the last
poll, or its inputs are not confirmed at the present op epoch (unless it is stopped); a
re-check, replay or declaration-status request is running, or wanted of an engine that is not
stopped (a stopped one is asked nothing until its restart), or one of their answers waits to be
taken; Lake's own answer for the file is still to come. The periodic question about the inputs goes
on at rest
and is no part of this: `Shared.inputsRounds` counts its rounds. Nor are the requests that feed no
mark (goals, tokens, navigation). What the world changed without telling the bridge (a file, an
import, a worker's death) is found by a later poll or round, so a reader lets those pass before it
asks. -/
def unrest? (br : Bridge) (s : State) : IO (Option String) := do
  let loc ← br.loc.get
  let sh := br.sh
  let epoch ← sh.opEpoch.get
  if ← sh.opBusy.get then return some "an op is in flight"
  if loc.switchWanted || epoch < loc.switchEpoch then return some "a tab switch is under way"
  if loc.inputsSweep then return some "the engines are to be asked about their inputs"
  if ← sh.audit.get then return some "the tabs are to be held against the kept engines"
  if !(← tabsToTell br s loc false).1.isEmpty then
    return some "a tab is to be told that no engine serves it"
  if ← sh.checkBusy.get then return some "a re-check runs"
  if ← sh.routeBusy.get then return some "a replay runs"
  if ← sh.declBusy.get then return some "the declaration statuses are being asked for"
  if (← sh.checkAnswer.get).isSome || (← sh.verdictAnswer.get).isSome then
    return some "a re-check's answer waits"
  if (← sh.routeAnswer.get).isSome then return some "a replay's answer waits"
  if (← sh.declAnswer.get).isSome then return some "declaration statuses wait"
  if (← sh.checkLost.get) || (← sh.routeLost.get) then return some "a lost check is to run again"
  if !loc.noEngine then
    -- (a restart asked for on a tab without an engine starts nothing and is dropped at the next
    -- switch)
    if loc.restartAt.isSome then return some "a restart is scheduled"
    if loc.pending then return some "an edit is not sent"
    if loc.wasBusy then return some "the engine is busy"
    -- an engine that is stopped or failed is asked nothing (`poll` starts no re-check, replay or
    -- status request on it): what is still wanted of it waits for its restart, which is not due
    let halted := loc.stopped || loc.shownError.isSome
    if !halted then
      if loc.checkWanted then return some "a re-check is wanted"
      if loc.routeWanted then return some "a replay is wanted"
      if loc.declWanted then return some "the declaration statuses are wanted"
    if !halted && loc.inputsEpoch? != some epoch then return some "the inputs are not confirmed"
    if (← sh.project.get).any (·.check?.isSome) then return some "Lake's answer is to come"
  -- the pool against the open tabs (`poolUpkeep`)
  let pool ← sh.pool.get
  let (held, _) ← openEngineDocs br s
  if !(pool.unheld held).isEmpty then return some "a kept engine no tab holds is to be closed"
  let focus ← if loc.noEngine then pure none else pure (some (← docKey br loc.path).toString)
  for d in s.allDocs do
    if !needsEngine d then continue
    let k := (← docKey br d.doc.path).toString
    if focus == some k then continue
    let some m := pool.find? k | continue
    if m.state.gen != some d.editGen && m.state.snap.isSome then
      return some "a hidden tab's text is to be handed to its engine"
  return none

/-- Whether the bridge is at rest for state `s` (`unrest?` names nothing). -/
def quiescent (br : Bridge) (s : State) : IO Bool := return (← unrest? br s).isNone

end EngineBridge

end Ideil.UI
