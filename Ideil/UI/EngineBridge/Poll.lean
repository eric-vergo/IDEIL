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

**A tab's marks are what an engine says of it now.** No tab keeps a verdict. Each engine has its
record (`Guard.lean`), in which the bridge writes what it says of the followed document on every
poll that reads it (`Guard.say`: for which tab, which generation of its text, in which run), and
which every hand-over of a text and every shutdown empties before the engine sees the call.
`publish` builds the board the tabs read (`EngineUpdate.board`) from those records alone: the
followed tab's row from this poll's reading, and for every other tab the statement its file's
engine holds (the engine found through the file's identity, read from the disk again on that
round), held against the engine itself (`liveVerdict`: it runs, in the same run, and states the
same version finished). A tab whose engine is gone, was handed another text, began another run,
or holds another tab's text of the same file has no statement, however that came about.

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

/-- The status detail while the followed document's engine states a finished check and gave no
answer about its inputs (its worker is stopped or hangs): `supervised ○ (not answering)`. -/
def notAnsweringNote : String := "not answering"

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
`docKey`), and those shown in a group (each group's active tab). -/
def openEngineDocs (br : Bridge) (s : State) : IO (Array String × Array String) := do
  let groups := #[(s.docs, s.active)] ++ (s.other?.map fun g => #[(g.docs, g.active)]).getD #[]
  let mut held := #[]
  let mut shown := #[]
  for (docs, active) in groups do
    for h : i in [0:docs.size] do
      let d := docs[i]
      if needsEngine d then
        let k := (← docKey br d.doc.path).toString
        held := held.push k
        if i == active then shown := shown.push k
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
    -- of several tabs that name one file, the one whose text the engine was handed
    if m.state.uid != 0 && m.state.uid != d.uid then continue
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
imported are the ones on disk (`Engine.inputs`), and while the project's settings are the ones
the engine was created for (`settingsToken`). The bridge asks the active engine once per op epoch
before it reports `EngineRun.ready`, then every `Config.inputsPollMs`; and every engine at once
when a build ends. The kept engines of the other tabs are asked at no other time: such a tab
shows no positive mark, and its engine is asked when its tab is shown. Every round also compares the
settings of every engine's project. An answer of
`changed` restarts the active document's engine and takes back what a hidden document's engine
said (`Guard.qualify`), with a restart for when its tab is shown; changed settings open the
active document anew with its project looked up again, and take back what the other engines of
that project said.

**A record never says more than the bridge knows.** An engine's record holds a statement that
claims a finished check only while the last thing the bridge learned from or about that engine
was a confirmation. Whatever else it learns takes the statement back in the record at that
moment (`Guard.qualify`), for the engine in front and for a kept one alike, so no later reader
has to notice: no answer about its inputs (`noAnswerWhy`), an answer `changed`, changed settings,
a path that leads to another file, another run, and a status that shows an error, a stop or
another finished version (`liveVerdict`, written back by `publish`; the status step says
`stopped` of the followed document itself). The followed tab's row is made from that same record
while its engine is not confirmed (`takenBack?`). -/

/-- The message when the active document is checked again because an import was rebuilt. -/
def inputsChangedMessage (what : String) : String :=
  s!"Checking again: {what} was rebuilt since this file was checked"

/-- Why a document's check is not confirmed once its project's `lean-toolchain` or lakefile is
not the one its engine was created for. -/
def settingsWhy : String :=
  "its project's toolchain or lakefile changed since this file was checked"

/-- Why a document's check is not confirmed once its path leads to another file than the one its
engine opened (a symbolic link on it was given another target). -/
def identityWhy : String := "its path leads to another file than the one that was checked"

/-- Why a document's check is not confirmed when its engine gave no answer about its inputs. -/
def noAnswerWhy : String := "its engine does not answer"

/-- Why the followed document is opened anew when no engine is kept for the file its path leads
to. -/
def noEngineWhy : String := "no engine was kept for the file its path leads to"

/-- Why a document's check is not confirmed once its project was built and its engine does not
list what it imported. -/
def builtWhy : String := "the project was built since this file was checked"

/-- Why a hidden document's check is no longer confirmed after `i`, its engine's answer about its
inputs (`afterBuild`: the round followed a build; `tracks`: the engine lists its imports), and
whether its engine restarts when the tab is shown; `none`: still confirmed. -/
def unconfirmedWhy (i : Engine.InputsState) (afterBuild tracks : Bool) :
    Option (String × Bool) :=
  match i with
  | .changed what => some (s!"{what} was rebuilt since this file was checked", true)
  | .unchanged _ => none
  | .untracked =>
    if afterBuild then some (builtWhy, true)
    else if tracks then some ("its engine has not reported a finished check", false)
    else none

/-- One engine to ask in a round (`startInputs`): its key (`InputsAnswer.key`), whether it is
asked as the engine in front and at which op epoch, the engine and its record. -/
structure InputsAsk where
  /-- The engine's pool key (`""` outside the pool). -/
  key : String
  /-- Asked as the engine in front. -/
  front : Bool
  /-- The op epoch at the question (`0` when not in front). -/
  epoch : Nat
  /-- The engine. -/
  engine : Engine.Engine
  /-- Its record, when it has one. -/
  guard? : Option (IO.Ref Guard)

/-- Asks engines about their inputs on one background task (single-flight): the engines of `asks`
(the engine in front with the op epoch, and kept engines). The answers are left in
`Shared.inputsAnswers`; an engine that throws, or that has not answered when the wait for the
answers ends, gave none. On the same task the settings of each project in `tokens` (pool key,
`""` for the engine in front; a path of its project; the number the engine was created for) are read
again (`settingsToken`), and the keys whose number is another now are left in
`Shared.settingsChanged` with the number compared. -/
def startInputs (br : Bridge) (asks : Array InputsAsk) (afterBuild : Bool)
    (tokens : Array (String × System.FilePath × UInt64) := #[]) : IO Unit := do
  br.sh.inputsBusy.set true
  let _ ← IO.asTask (prio := .dedicated) do
    try
      -- one reading per folder in a round
      let mut seen : Array (Option System.FilePath × UInt64) := #[]
      for (k, p, t) in tokens do
        let now ← match seen.find? (·.1 == p.parent) with
          | some (_, n) => pure n
          | none => do
            let n ← try settingsToken p catch _ => pure t
            seen := seen.push (p.parent, n)
            pure n
        if now != t then br.sh.settingsChanged.modify (·.push (k, t))
      -- every engine is asked on a task of its own, and the round waits for the answers only
      -- `Config.inputsAnswerMs`: an engine that has not answered by then (its worker is stopped
      -- or hangs) counts as one that cannot say (`untracked`), is not asked again while that
      -- question is still out (`Shared.inputsSilent`), and holds up no other engine's answer
      -- (each question with a cell its task fills when the engine has answered, before the task
      -- takes the engine off the list of silent ones: the round reads the cell, so an engine
      -- that the round puts on that list is always taken off it by its own task afterwards)
      let mut waiting : Array (InputsAsk × IO.Ref (Option (Option Engine.InputsState))) := #[]
      for a in asks do
        let k := a.key
        let e := a.engine
        let cell ← IO.mkRef (none : Option (Option Engine.InputsState))
        let _ ← IO.asTask (prio := .dedicated) do
          -- (an engine that throws gave no answer)
          let i ← try some <$> e.inputs catch _ => pure none
          cell.set (some i)
          br.sh.inputsSilent.modify (·.filter (· != k))
        waiting := waiting.push (a, cell)
      let deadline := (← IO.monoMsNow) + br.cfg.inputsAnswerMs
      while !(← waiting.allM fun (_, c) => return (← c.get).isSome) &&
          (← IO.monoMsNow) < deadline do
        IO.sleep 5
      for (a, cell) in waiting do
        let answer (i : Option Engine.InputsState) : InputsAnswer :=
          { key := a.key, front := a.front, epoch := a.epoch, afterBuild, guard? := a.guard?,
            answer := i }
        match ← cell.get with
        | some i => br.sh.inputsAnswers.modify (·.push (answer i))
        | none =>
          -- an answer that comes after this is read by nobody: the engine is asked again once
          -- its question has returned
          br.sh.inputsSilent.modify fun ks => if ks.contains a.key then ks else ks.push a.key
          -- (answered meanwhile: its task may have taken it off the list before it was put
          -- there, so it is taken off here; a task that answers after this takes it off itself)
          if (← cell.get).isSome then br.sh.inputsSilent.modify (·.filter (· != a.key))
          br.sh.inputsAnswers.modify (·.push (answer none))
      br.sh.inputsRounds.modify (· + 1)
    finally
      br.sh.inputsBusy.set false

/-- The pool key of the engine whose document is the shown tab's: the active engine's
(`Shared.activeKey`), and none while the shown tab has no engine (a Markdown tab, a restricted
one): the engine that was active before it is then a hidden tab's, asked as the others are. -/
def shownKey (br : Bridge) (loc : Local) : IO (Option String) := do
  if loc.noEngine then return none
  br.sh.activeKey.get

/-- Why a document's check is not confirmed once `what`, which it imported, was rebuilt. -/
def rebuiltWhy (what : String) : String := s!"{what} was rebuilt since this file was checked"

/-- The key the engine in front is asked and kept silent under (`InputsAnswer.key`): its pool key,
`""` for an engine outside the pool. -/
def frontKey (br : Bridge) : IO String := return (← br.sh.activeKey.get).getD ""

/-- Gives up the re-check in flight when the engine it was asked of gave no answer about its
inputs (its key is among the silent ones, or what its record holds was taken back with
`noAnswerWhy`) and its document is not the one `loc` follows: that answer would not be taken (a tab
left while its re-check runs owes it, and it runs again when the tab is shown), and the re-check of
the tab shown is not held up behind a worker that is stopped or hangs. The re-check given up leaves
no answer when it ends (`Shared.checkOwner`). -/
def dropSilentCheck (br : Bridge) (loc : Local) : IO Unit := do
  if !(← br.sh.checkBusy.get) then return
  let some (_, g?, path, key) ← br.sh.checkOwner.get | return
  if path == loc.path then return
  let silentKey := (← br.sh.inputsSilent.get).contains key
  let takenBack ← match g? with
    | some g => do
      match ← Guard.saidOf g (← docKey br path).toString with
      | some sd => pure (sd.verdict.engine.any fun (e, _) => e == .unconfirmed noAnswerWhy)
      | none => pure false
    | none => pure false
  if silentKey || takenBack then
    br.sh.checkOwner.set none
    br.sh.checkBusy.set false

/-- Takes the answers about the engines' inputs and their projects' settings (`startInputs`).
**No answer** (the engine threw, or stayed silent past `Config.inputsAnswerMs`: its worker ended,
is stopped or hangs): what the engine said is taken back in its record (`Guard.qualify`,
`noAnswerWhy`), whether it is in front or kept, and the followed document is not confirmed. The
engine in front, at the current op epoch: `changed` takes back what it said, schedules its
restart now and says why; anything else confirms the epoch (`Local.inputsEpoch?`). An answer of
the engine in front that comes at another epoch confirms nothing, and `changed` in it still takes
back what the engine said. A hidden tab's engine: when its check is no longer confirmed
(`unconfirmedWhy`), what it said is taken back in its record, with a restart for when its tab is
shown. Changed settings: what the engine said is taken back; the followed document is to be opened
anew (`Local.reopen?`); another tab's engine is not used again (`DocMember.stale`; an engine
shared by a project's documents is closed). -/
def takeInputs (br : Bridge) (_s : State) (loc : Local) (now : Nat) :
    IO (Local × Array EngineUpdate) := do
  let mut loc := loc
  let mut ups : Array EngineUpdate := #[]
  let activeKey ← shownKey br loc
  -- the projects' settings
  for (key, token) in ← br.sh.settingsChanged.swap #[] do
    if key.isEmpty then
      -- (still the engine that was asked about: not one created since)
      let g? ← br.sh.guard.get
      let same ← match g? with
        | some g => pure ((← Guard.tokenOf g) == token)
        | none => pure false
      if same && !loc.noEngine && loc.reopen?.isNone then
        if let some g := g? then Guard.qualify g settingsWhy
        loc := { loc with reopen? := some settingsWhy }
    else
      if activeKey == some key then continue
      let some m := (← br.sh.pool.get).find? key | continue
      if (← Guard.tokenOf m.state.guard) != token || m.state.stale then continue
      Guard.qualify m.state.guard settingsWhy
      if poolSharing m.state.kind == some Engine.Sharing.perProject then closeMember br key
      else br.sh.pool.modify (·.modifyState key fun st => { st with stale := true })
  let answers ← br.sh.inputsAnswers.swap #[]
  if answers.isEmpty then return (loc, ups)
  let epoch ← br.sh.opEpoch.get
  -- a kept engine whose tab is hidden is checked again when the tab is shown
  let restartWhenShown (key : String) : IO Unit := do
    if key.isEmpty || activeKey == some key then return
    br.sh.pool.modify (·.modifyState key fun st =>
      { st with snap := st.snap.map fun sn => { sn with restartAt := some 0 } })
  for a in answers do
    -- asked as the engine in front, and still the question of this epoch (every op on the engine
    -- in front and every switch moves it)
    let front := a.front && a.epoch == epoch && !loc.noEngine
    -- no answer: nothing the engine said is confirmed, wherever the engine is now
    let some i := a.answer
      | if let some g := a.guard? then Guard.qualify g noAnswerWhy
        if front then loc := { loc with inputsEpoch? := none }
        continue
    if a.front then
      if !front then
        -- an answer about another epoch confirms nothing; that an import was rebuilt is true of
        -- the engine whatever happened since
        if let .changed what := i then
          if let some g := a.guard? then Guard.qualify g (rebuiltWhy what)
          restartWhenShown a.key
        continue
      match i with
      | .changed what =>
        if let some g := a.guard? then Guard.qualify g (rebuiltWhy what)
        if loc.restartAt.isNone then
          loc := { loc with restartAt := some now, inputsEpoch? := none }
          ups := ups.push { path := some loc.path, message := some (inputsChangedMessage what) }
      | .untracked =>
        -- an engine that lists no imports: its documents are checked again after a build
        if a.afterBuild && loc.kind == .external && loc.restartAt.isNone then
          if let some g := a.guard? then Guard.qualify g builtWhy
          loc := { loc with restartAt := some now, inputsEpoch? := none }
        else loc := { loc with inputsEpoch? := some a.epoch }
      | .unchanged _ => loc := { loc with inputsEpoch? := some a.epoch }
    else
      if activeKey == some a.key then continue
      let some m := (← br.sh.pool.get).find? a.key | continue
      let some (why, restart) := unconfirmedWhy i a.afterBuild (m.state.kind != .external)
        | continue
      -- what the engine said of its documents is taken back, in its own record
      Guard.qualify m.state.guard why
      if restart then restartWhenShown a.key
  return (loc, ups)

/-- Starts the next round of questions about the engines' inputs when one is due and none is in
flight: the active engine (`active?`, given only while it states its check finished) at once
while its epoch is not confirmed, else every `Config.inputsPollMs`; and, after a build
(`Local.inputsSweep`), every kept engine of another tab that claims a finished check
(`Guard.claims`). A kept engine is asked at no other time: its tab shows no positive mark
(`State.verdictOf`), and the engine is asked before anything is said of it once its tab is the
followed one. Every periodic round also compares the settings of every kept engine's project,
and of the followed document's (`startInputs`). -/
def askInputs (br : Bridge) (loc : Local) (now : Nat) (active? : Option Engine.Engine) :
    IO Local := do
  if ← br.sh.inputsBusy.get then return loc
  let epoch ← br.sh.opEpoch.get
  let unconfirmed := active?.isSome && loc.inputsEpoch? != some epoch
  if !unconfirmed && !loc.inputsSweep && now < loc.lastInputsMs + br.cfg.inputsPollMs then
    return loc
  let activeKey ← shownKey br loc
  -- (an engine whose last question is still out is not asked another; the engine in front is
  -- kept under its own key, so one that left the front silent holds up nothing of the next)
  let silent ← br.sh.inputsSilent.get
  let fk ← frontKey br
  let guard? ← br.sh.guard.get
  let front? : Option InputsAsk := match active? with
    | some e =>
      if silent.contains fk then none
      else some { key := fk, front := true, epoch, engine := e, guard? }
    | none => none
  let others := (← br.sh.pool.get).members.filter fun m =>
    some m.key != activeKey && !silent.contains m.key
  let hidden ← others.filterM fun m => Guard.claims m.state.guard
  -- an unconfirmed epoch asks the active engine alone, so its answer is not kept waiting
  let periodic := loc.inputsSweep || now ≥ loc.lastInputsMs + br.cfg.inputsPollMs
  -- the kept engines of the other tabs are asked only when a build ends: such a tab shows no
  -- positive mark, and its engine is asked before anything is said of it once it is shown
  let picked : Array (Engine.Pool.Member DocMember) := if loc.inputsSweep then hidden else #[]
  -- the settings of every project an engine was created for
  let mut tokens : Array (String × System.FilePath × UInt64) := #[]
  if periodic then
    for m in others do
      if m.state.stale || m.state.shown.isEmpty then continue
      tokens := tokens.push (m.key, m.state.shown, ← Guard.tokenOf m.state.guard)
    if !loc.noEngine && !loc.switchWanted && epoch ≥ loc.switchEpoch && loc.reopen?.isNone &&
        !(← br.sh.opBusy.get) then
      if let some g ← br.sh.guard.get then tokens := tokens.push ("", loc.path, ← Guard.tokenOf g)
  if front?.isNone && picked.isEmpty && tokens.isEmpty then
    -- a round with no engine to ask is answered in full at once
    br.sh.inputsRounds.modify (· + 1)
    return { loc with inputsSweep := false, lastInputsMs := if periodic then now else
      loc.lastInputsMs }
  let (afterBuild, lastInputsMs) :=
    (loc.inputsSweep, if periodic then now else loc.lastInputsMs)
  let asks := front?.toArray ++ picked.map fun m =>
    ({ key := m.key, front := false, epoch := 0, engine := m.engine,
       guard? := some m.state.guard } : InputsAsk)
  startInputs br asks afterBuild tokens
  return { loc with inputsSweep := false, lastInputsMs }

/-- A build of a workspace ended: nothing counts as confirmed until the engines were asked again
(`askInputs`, every engine at once). -/
def afterBuild (loc : Local) : Local :=
  { loc with inputsSweep := true, inputsEpoch? := none }

/-- `loc` with nothing of its engine's kernel and re-check results: the labels are sent afresh
(`check: -`), the results and the items recorded on this visit (`Local.said`) go, and the check
after open runs again. For an engine that starts
over (a restart, a new engine with the file's own setup, a worker the engine replaced by
itself): what the run before it found was found against the imports of that run. The caller
also sends the tab empty declaration statuses (`forgotStatuses`), so no mark of the run before
stays in the gutter. -/
def forgetCheck (loc : Local) : Local :=
  { loc with openCheckDone := false, checkWanted := false, routeWanted := false,
             kernelLabelSent := false, lastKernelLabel := none, lastCheckLabel := none,
             lastKernelRun := none, lastCheckRun := none, lastVerdict? := none,
             lastRoute? := none, kernelDiags := #[], lastDecl? := none, lastDeclGen? := none,
             lastDeclRun? := none, declWanted := false, kernelRetries := 0, said := {} }

/-- The declaration statuses a tab gets when its engine starts another run (`forgetCheck`): none,
of no text, so the marks of the run before leave the gutter until the new run's arrive. -/
def forgotStatuses : UIDeclStatuses := {}

/-- Why a tab's check is not confirmed when its kept engine began another run by itself (its
worker was replaced: its memory limit, a loop that did not stop). -/
def newRunWhy : String := "its engine started again since this file was checked"

/-- Why a tab's check is not confirmed when its engine, asked now, does not state the finished
check it stated before (its worker ended, does not answer, or is busy again). -/
def notStatedWhy : String := "its engine does not state a finished check"

/-- Why a tab's check is not confirmed when its re-check or replay had not ended when another
tab was shown: the answer is not taken then, and the check runs when the tab is shown again. -/
def pendingWhy : String := "its second check had not ended when its tab was hidden"

/-- Why a tab that was being checked when it was hidden says nothing once its engine is no longer
busy: what the engine found is read when the tab is shown. -/
def hiddenBusyWhy : String :=
  "it was being checked when its tab was hidden; the result is read when the tab is shown"

/-- Why a tab's check is not confirmed when the engine of its file holds the text of another tab
that names the same file. -/
def otherTabWhy : String := "its file is open in another tab, whose text its engine holds"

/-- **What a statement is worth now, by the engine's own word.** `sd` is what the record of
engine `e` holds of a document that is not the followed one; `e`'s status is read here (not
blocking), and `lines` is the text its tab holds now. A statement that claims a finished check
stands only while the tab's text is the text it was made of (`Said.lines`: the same lines, by
object or by content, whatever the version tags say), the engine is in the run the statement was
made in, has no error and is not stopped, and (for an engine that holds one
document, `single`) states that same version finished and is not busy; and only without a
re-check or replay still pending behind it. A statement that the document is being checked
stands only while the engine says it is busy, in that run. Anything else is `unconfirmed`, with
why. Also the note of the status read, which is given once, and why the statement is to be taken
back in the record (`none`: it is not): the engine itself no longer stands behind a statement
that claimed something of a check (another run, an error, a stop, another finished version, no
longer busy), which no later reading of it can make good again. -/
def liveVerdict (e : Engine.Engine) (sd : Said) (single : Bool) (lines : Array String) :
    IO (DocVerdict × Option String × Option String) := do
  let st ← e.status
  let v := sd.verdict
  let un (why : String) : DocVerdict :=
    { v with engine := v.engine.map fun (_, n) => (EngineRun.unconfirmed why, n) }
  let halted := st.lastError.isSome || st.stopped
  let (v', back?) := match v.engine with
    | some (.ready, n) | some (.noProject _, n) =>
      -- the tab's text is the text the statement is of: the same lines, whatever its version
      -- tag says (a text changed since is changed since its last check)
      if !sameLines sd.lines lines then ({ v with engine := some (EngineRun.unread, n) }, none)
      else if st.run != sd.run then (un newRunWhy, some newRunWhy)
      else if halted then (un notStatedWhy, some notStatedWhy)
      else if single && (st.busy || st.finished.isNone || st.finished != sd.version) then
        (un notStatedWhy, some notStatedWhy)
      else if v.check.any (·.1.isPending) || v.kernel.any (·.1.isPending) then
        (un pendingWhy, some pendingWhy)
      else (v, none)
    | some (.busy, _) =>
      if single && st.busy && st.run == sd.run && !halted then (v, none)
      else (un hiddenBusyWhy, some hiddenBusyWhy)
    | _ => (v, none)
  return (v', st.note?, back?)

/-- How often (ms) the rows of the tabs that are not the followed one are read again from their
engines whatever happened: four times `Config.holdMs` (one second). Such a tab shows no positive
mark, so this reading only moves it between the states that are none (`·`, `?`, `⟳`, `Δ`). -/
def hiddenHoldMs (cfg : Config) : Nat := 4 * cfg.holdMs

/-- **The one place where what the tabs show is made** (`EngineUpdate.board`): the rows of the
board from the engines' records, and nothing else. `active?` is the followed tab's row, this
poll's reading of its engine (or what a tab without an engine says). The rows of the other tabs
that would use an engine are read again when a record changed (`Shared.rev`), when trust may have
changed (`Shared.trustDue`), and every `hiddenHoldMs` whatever happened. None of them is published
as `ready` (`DocVerdict.notFollowed`): only the followed tab's row, read from its engine on this
poll, can be:

* the identity of every open tab's file is read from the disk (`rekey`);
* with trust due, workspace trust is asked for every such tab (kept in `Local.refused`); a tab of
  a refused folder says `restricted`;
* a tab that names the file the followed tab names (two tabs of one file) says so
  (`otherTabWhy`): the file's engine holds the followed tab's text, or is being handed it by an
  op that is still in flight;
* a tab's statement is the one the record of the engine kept for its file's identity holds
  (`Guard.saidOf`), as far as the engine itself stands behind it now (`liveVerdict`); what the
  engine no longer stands behind is taken back in the record too (`Guard.qualify`); when the
  statement is of another tab, the tab says so too;
* a tab whose file's engine says nothing of it (its text was handed over while it was hidden)
  is `EngineRun.unread`: changed since its last check;
* a tab for whose file no engine is kept has no row.

The board is returned only when its rows are not the ones last sent. (That the followed
document's engine is pointed at the file its path leads to now is the status step's to check,
before it makes that tab's row: `Local.reopen?`, `identityWhy`.) -/
def publish (br : Bridge) (s : State) (loc : Local) (now : Nat) (active? : Option Board.Row) :
    IO (Local × Option Board) := do
  let mut loc := loc
  let rev ← br.sh.rev.get
  let trust ← br.sh.trustDue.swap false
  if trust || loc.boardRev != some rev || now ≥ loc.lastHoldMs + hiddenHoldMs br.cfg then
    -- every tab's file, as its path leads to it now
    let mut keys : Std.HashMap String System.FilePath := {}
    for d in s.allDocs do
      if !needsEngine d then continue
      let abs ← Project.absolutize d.doc.path
      keys := keys.insert abs.toString ⟨← docIdentity abs⟩
    br.sh.keys.set keys
    if trust then
      let mut refused : Array String := #[]
      for d in s.allDocs do
        if needsEngine d && !(← engineAllowed d.doc.path) then
          refused := refused.push d.doc.path.toString
      loc := { loc with refused }
    let pool ← br.sh.pool.get
    let followed ← if loc.noEngine then pure none
      else pure (some (← docKey br loc.path).toString)
    let mut rows : Array Board.Row := #[]
    for d in s.allDocs do
      if !needsEngine d || d.doc.path == loc.path then continue
      let path := d.doc.path.toString
      if rows.any (·.path == path) then continue
      if loc.refused.contains path then
        rows := rows.push
          { path, uid := d.uid, verdict := { engine := some (.restricted, d.editGen) } }
        continue
      let key := (← docKey br d.doc.path).toString
      -- a second tab of the file the followed tab names: the file's engine holds, or is being
      -- handed, the followed tab's text, whatever its record still says of this one
      if followed == some key then
        rows := rows.push
          { path, uid := d.uid,
            verdict := { engine := some (.unconfirmed otherTabWhy, d.editGen) } }
        continue
      let some m := pool.members.find? fun m => m.key == key || m.state.docs.contains key
        | continue
      let single := poolSharing m.state.kind != some Engine.Sharing.perProject
      let some sd ← Guard.saidOf m.state.guard key
        | -- an engine is kept for the file and says nothing of it: it was handed the tab's text
          -- while the tab was hidden (a reload from the disk, Replace in Files), or was left
          -- before anything was said: not checked in this version until the tab is shown
          if m.state.uid != 0 && m.state.uid != d.uid then
            rows := rows.push
              { path, uid := d.uid,
                verdict := { engine := some (.unconfirmed otherTabWhy, d.editGen) } }
          else
            rows := rows.push
              { path, uid := d.uid, verdict := { engine := some (.unread, d.editGen) } }
          continue
      if sd.uid != d.uid then
        rows := rows.push
          { path, uid := d.uid,
            verdict := { engine := some (.unconfirmed otherTabWhy, d.editGen) } }
        continue
      let (v, note?, back?) ← liveVerdict m.engine sd single d.buf.lines
      if note?.isSome then
        br.sh.pool.modify (·.modifyState m.key fun st => { st with note? })
      -- what the engine no longer stands behind is taken back in its record, not only in this
      -- reading of it: the record never says more than the bridge knows
      if let some why := back? then Guard.qualify m.state.guard why (some key)
      -- not the followed tab: a finished check its engine still stands behind is published as
      -- seen when the tab was last followed, never as `ready`, which is the followed tab's alone
      rows := rows.push { path, uid := sd.uid, verdict := v.notFollowed }
    loc := { loc with hiddenRows := rows, boardRev := some rev, lastHoldMs := now }
  let rows := loc.hiddenRows ++ active?.toArray
  if loc.boardSent == some rows then return (loc, none)
  return ({ loc with boardSent := some rows }, some (Board.ofRows rows))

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
    -- what the tasks of the document followed before still answer is of a tab that is no longer
    -- followed: nothing of it is shown here, and its re-check stays owed to it (`onDocSwitched`),
    -- so the answers are dropped as they come and none waits for a tab with an engine
    discard <| br.sh.declAnswer.swap none
    discard <| br.sh.semAnswer.swap none
    discard <| br.sh.checkAnswer.swap none
    discard <| br.sh.verdictAnswer.swap none
    discard <| br.sh.routeAnswer.swap none
    discard <| br.sh.checkLost.swap false
    discard <| br.sh.routeLost.swap false
    -- the hidden tabs' engines are still asked about their inputs
    let (locI, inputUps) ← takeInputs br s loc now
    br.loc.set (← poolUpkeep br s locI now)
    let base ← pollNoEngine br s (← br.loc.get)
    -- the Build panel and the blueprint mirror also for tabs without an engine
    let loc0 ← br.loc.get
    let (loc1, d?, firstDone) ← pollBuild br s loc0
    let (loc2, bp?) ← pollBlueprint br s loc1
    let loc2 := if firstDone then afterBuild loc2 else loc2
    let loc3 ← askInputs br loc2 now none
    if firstDone then
      if let some r ← br.sh.build.get then
        Project.invalidate r.root
        markRestartAfterBuild br r.root (← docKey br loc1.path).toString
    -- what the tabs show: the followed tab has no engine and says so (restricted, or nothing);
    -- the others as their engines' records say
    let gen := s.cur.editGen
    let v : DocVerdict :=
      { engine := some (if loc3.restricted then .restricted else .none, gen),
        kernel := some (.unknown, gen), check := some (.none, gen) }
    let row? : Option Board.Row :=
      if s.cur.kind == .text then
        some { path := loc3.path.toString, uid := s.cur.uid, verdict := v }
      else none
    let (loc4, board?) ← publish br s { loc3 with said := v } now row?
    br.loc.set loc4
    let msg? := if firstDone then d?.map fun d => s!"Build: {d.summary}" else none
    return base ++ inputUps ++
      (if d?.isSome || bp?.isSome || board?.isSome then
        #[{ build := d?, blueprint := bp?, message := msg?, board := board? }] else #[])
  let mut out : EngineUpdate := {}
  -- the engines' answers about their inputs, first: a changed import restarts the engine in
  -- this same poll (step 1), so the document is never reported ready in between
  let (locI, inputUps) ← takeInputs br s loc now
  loc := locI
  -- the followed document has no engine and nothing under way will give it one: its engine was
  -- closed as the engine of a file no tab names any more (the pool's upkeep, after a link on the
  -- tab's path was given another target, before this step saw it). It is opened anew too
  if loc.reopen?.isNone && !loc.switchWanted && loc.restartAt.isNone &&
      (← br.sh.engine.get).isNone && !(← br.sh.opBusy.get) && (← br.sh.opError.get).isNone &&
      (← br.sh.opEpoch.get) ≥ loc.switchEpoch then
    loc := { loc with reopen? := some noEngineWhy }
  -- the followed document is to be opened anew (its path leads to another file than its engine
  -- holds, or its project's settings are not the ones its engine was created for): its engine
  -- goes, its project is looked up again, and the switch to it is made as for a tab just shown
  if let some why := loc.reopen? then
    if !(← br.sh.opBusy.get) then
      if let some ws ← (try Project.engineWorkspace? loc.path (toolchain := false)
          catch _ => pure none) then
        Project.invalidate ws.root
        Project.invalidate (← realOr ws.root)
      match ← br.sh.activeKey.get with
      | some k => closeMember br k
      | none =>
        if let some e ← br.sh.engine.get then
          detach br
          release br e
      br.loc.set { loc with reopen? := none, switchWanted := true }
      onDocSwitched br s
      loc ← br.loc.get
      -- (no mark of the engine that went stays beside a declaration)
      if loc.noEngine then
        -- (no engine may start for it as things are now: the next poll says so)
        return inputUps.push { path := some loc.path, message := some s!"Checking again: {why}",
                               declStatus := some forgotStatuses }
      out := { out with message := some s!"Checking again: {why}",
                        declStatus := some forgotStatuses }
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
    let key ← rekey br loc.path
    -- a kept engine created for other settings than its project has now is not used again
    if let some m := (poolKey loc.kind key none).bind (← br.sh.pool.get).find? then
      if m.state.stale then
        if let some r := m.state.root then Project.invalidate r
        closeMember br m.key
    let pool ← br.sh.pool.get
    let kept? := (poolKey loc.kind key none).bind pool.find?
    let kept? := kept?.filter (·.state.kind == loc.kind)
    let text := stateText s
    let gen := some s.cur.editGen
    let uid := s.cur.uid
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
    -- the statuses the tab kept are of an earlier visit: no dash or mark of them stays beside a
    -- declaration while this visit's engine has confirmed nothing (they are asked for again once
    -- it has, below)
    out := { out with declStatus := some forgotStatuses }
    runOp br (switchOp br loc.kind loc.path text (version := loc.version) (gen := gen)
      (uid := uid))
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
      -- (nothing its engine said stands from here on: no confirmation of this visit either)
      loc := { loc with restartAt := none, relookup := false, pending := false, noEngine := true,
                        noEngineShown := false, restricted := true, said := {} }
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
      let uid := s.cur.uid
      -- a restart imports again: no kernel or re-check verdict of the run before it stays
      let fresh := forgetCheck loc
      out := { out with declStatus := some forgotStatuses }
      -- Restart Engine asks Lake again, whatever was cached for the file: the answers kept for
      -- its workspace are forgotten first. (Not for the external engine: its server asks Lake
      -- itself when it starts again.)
      let asked := loc.relookup && loc.kind != .external
      if asked then
        if let some ws ← (try Project.engineWorkspace? loc.path (toolchain := false)
            catch _ => pure none) then
          Project.invalidate ws.root
          Project.invalidate (← realOr ws.root)
      loc := { fresh with
                        restartAt := none, relookup := false, pending := false, version := v,
                        sentLines := s.buf.lines,
                        sentGen := gen, staleUntilIdle := loc.staleUntilIdle || died }
      -- the text made in the op's task (`stateTextLater`)
      let later := stateTextLater s
      -- after a lookup Lake gave no answer to (too long, stopped, failed, imports not built), and
      -- whenever the user asked for the restart, the file is looked up again: a new engine (a
      -- pooled one replaces the document's member, which is shut down)
      let relookup := asked || (← br.sh.project.get).any (·.warning?.isSome)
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
            openOp br loc.kind loc.path text gen uid none
          else
            e.restart
            if edited then
              e.update v text
              noteActive br text gen uid
        | none => openOp br loc.kind loc.path text gen uid none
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
          let uid := s.cur.uid
          runOp br fun eng? => do
            if let some e := eng? then release br e (background := false)
            br.sh.engine.set none
            br.sh.guard.set none
            openOp br loc.kind loc.path (← later) gen uid none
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
        let uid := s.cur.uid
        runOp br fun _ => do
          let text ← later
          eng.update v text
          -- what the engine holds now, for a return to this tab
          noteActive br text gen uid
  -- the supervised engine could not be started; this tab runs embedded
  if let some (some m) ← br.sh.supervisedFailed.get then
    br.sh.supervisedFailed.set (some none)
    if loc.kind == .supervised then loc := { loc with kind := .embedded, label := "" }
    out := { out with message := some m }
  -- 3. status, errors, label
  let opBusy ← br.sh.opBusy.get
  -- the record's serial number before the engine is read: what is said below is recorded only
  -- if nothing was handed to the engine since (`Guard.say`)
  let guard? ← br.sh.guard.get
  let serial? ← guard?.mapM Guard.serialOf
  let st? ← eng?.mapM (·.status)
  -- a note the engine gave while its tab was not the followed one (`publish` reads its status)
  let st? ← match st?, ← br.sh.activeKey.get with
    | some st, some k =>
      match ((← br.sh.pool.get).find? k).bind (·.state.note?) with
      | some n =>
        br.sh.pool.modify (·.modifyState k fun m => { m with note? := none })
        pure (some (if st.note?.isSome then st else { st with note? := some n }))
      | none => pure (some st)
    | st?, _ => pure st?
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
        -- (what the run before said is taken back in the engine's record too)
        if let some g := guard? then Guard.qualify g newRunWhy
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
  -- the engine states a finished check that is not confirmed at this epoch, and what it said of
  -- this tab was taken back in its record (it gave no answer about its inputs, an import was
  -- rebuilt, its settings changed): the tab's row says that, from the same record a hidden tab's
  -- row is read from, and not that the file is being checked
  let takenBack? : Option String ←
    if stated && !busy && !stopped && err.isNone && !confirmed && !switching && !opBusy then
      match guard? with
      | some g => do
        match ← Guard.saidOf g (← docKey br loc.path).toString with
        | some sd =>
          match sd.verdict.engine with
          | some (.unconfirmed why, _) => pure (if sd.uid == s.cur.uid then some why else none)
          | _ => pure none
        | none => pure none
      | none => pure none
    else pure none
  let silent := takenBack? == some noAnswerWhy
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
    else if silent then ("○", s!" ({notAnsweringNote})")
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
  -- the same facts as data, read on every poll: the followed tab's row and its engine's record
  -- say this (below), and the status bar's colours read it when the label changes
  let item : EngineRun := if err.isSome || stopped then .stopped
    else if finished then
      match projectWhy? with
      | some why => .noProject why
      | none => .ready
    else if awaitingOnly then .noProject awaitingLakeWhy
    else if let some why := takenBack? then .unconfirmed why
    else if eng?.isNone && !busy then .none else .busy
  if label != loc.label then
    loc := { loc with label }
    out := { out with engineLabel := some label, engineRun := some item }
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
    -- (of an engine that is not busy only once its inputs are confirmed at this epoch: what it
    -- finished against other inputs, or says while it gives no answer about them, puts no mark
    -- beside a declaration)
    let confirmedNow := loc.inputsEpoch? == some (← br.sh.opEpoch.get)
    let declDue := (loc.declWanted && (busy || confirmedNow)) ||
      (busy && now - loc.lastDeclMs ≥ every)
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
    -- (a re-check of another tab's engine that gave no answer holds this one up no longer)
    if quiet && loc.checkWanted then dropSilentCheck br loc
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
  -- what the bridge says of the followed document now: this poll's engine item, and the kernel
  -- and re-check items as they were reported on this visit, each with the generation of the text
  -- the engine holds (`DocVerdict.record`; a finished check of no known generation is none)
  let epochNow ← br.sh.opEpoch.get
  -- a finished check is of the text the engine was handed: the tab's lines must be those lines
  -- (`sameLines`: the same object, or equal), whatever its version tag says; a tab whose text
  -- is another is still being checked. (An equal copy takes the handed lines' place, so the
  -- next poll compares one pointer.)
  let claimsText := match item with
    | .ready | .noProject _ => true
    | _ => false
  let sameText := !claimsText || sameLines loc.sentLines s.buf.lines
  if claimsText && sameText && !samePtr loc.sentLines s.buf.lines then
    loc := { loc with sentLines := s.buf.lines }
  let item := if !sameText || (loc.sentGen.isNone && item == .ready) then EngineRun.busy else item
  -- and of the file the tab's path leads to now: read from the disk again every
  -- `Config.holdMs`. An engine pointed at another file (a link on the path was
  -- given another target) says nothing of this one, and the document is opened anew
  let settledNow := !switching && !(← br.sh.opBusy.get) && !opBusy
  let mut item := item
  if settledNow && loc.reopen?.isNone then
    if let some g := guard? then
      let due := now ≥ loc.lastKeyMs + br.cfg.holdMs
      let key ← if due then rekey br loc.path else docKey br loc.path
      if due then loc := { loc with lastKeyMs := now }
      if !(← Guard.pointsAt g key.toString) then
        -- (what the engine said is of the file it holds, not of the one the path leads to now)
        Guard.qualify g identityWhy
        loc := { loc with reopen? := some identityWhy,
                          said := { loc.said with confirmed := none } }
        item := .busy
  let v := loc.said.record loc.sentGen s.cur.editGen (some item) out.kernelRun out.checkRun
    (some epochNow)
  loc := { loc with said := v }
  -- written into the engine's own record, for when another tab is followed: while the engine
  -- itself stands behind it (it states a finished check that the bridge confirmed, it stopped,
  -- or it is busy); a finished engine the bridge has not confirmed yet on this visit leaves the
  -- record as it was. Never while a switch runs or an op is in flight (the engine read may be
  -- another document's, or about to be handed another text)
  let settled := settledNow
  if settled then
    if let (some g, some serial, some st) := (guard?, serial?, st?) then
      let claims := match item with
        | .ready | .noProject _ | .stopped => true
        | _ => false
      if claims || st.busy || !stated then
        let key := (← docKey br loc.path).toString
        discard <| Guard.say g key serial
          { uid := s.cur.uid, verdict := v, run := st.run, version := st.finished,
            lines := loc.sentLines }
        -- the tab whose text the engine holds (of several that name the file)
        if let some k ← br.sh.activeKey.get then
          if ((← br.sh.pool.get).find? k).any (·.state.uid != s.cur.uid) then
            br.sh.pool.modify (·.modifyState k fun m => { m with uid := s.cur.uid })
  -- what the tabs show: the followed tab's row from this poll, the others from their engines'
  -- records
  let (locB, board?) ← publish br s loc now
    (some { path := loc.path.toString, uid := s.cur.uid, verdict := v })
  loc := locB
  if board?.isSome then out := { out with board := board? }
  br.loc.set loc
  let empty := out.board.isNone &&
    out.engineLabel.isNone && out.workers.isNone && out.diagnostics.isNone &&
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
engine no tab holds, a document to be opened anew); what the engines say is to be published
again (`publish`: a record changed, or trust is to be asked); the shown document's engine was
busy at the last
poll, or its inputs are not confirmed at the present op epoch (unless it is stopped, or gave no
answer and its question is still out); a
re-check, replay or declaration-status request is running, or wanted of an engine that is not
stopped (a stopped one is asked nothing until its restart; nor is one waited for that gave no
answer about its inputs while that question is out), or one of their answers waits to be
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
  if ← sh.trustDue.get then return some "trust is to be asked again for the tabs"
  if loc.boardRev != some (← sh.rev.get) then
    return some "what the engines say is to be published"
  if loc.reopen?.isSome then return some "the document is to be opened anew"
  if !(← sh.settingsChanged.get).isEmpty then
    return some "a project's changed settings are to be acted on"
  -- the engine in front gave no answer about its inputs and that question is still out: what it
  -- said was taken back, it is asked again when the question returns, and nothing that is still
  -- out with it (a re-check, a replay, its declaration statuses) is waited for
  let silent := !loc.noEngine && (← sh.inputsSilent.get).contains (← frontKey br)
  if !silent then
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
    if !halted && !silent then
      if loc.checkWanted then return some "a re-check is wanted"
      if loc.routeWanted then return some "a replay is wanted"
      if loc.declWanted then return some "the declaration statuses are wanted"
    if !halted && !silent && loc.inputsEpoch? != some epoch then
      return some "the inputs are not confirmed"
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
    if m.state.uid != 0 && m.state.uid != d.uid then continue
    if m.state.gen != some d.editGen && m.state.snap.isSome then
      return some "a hidden tab's text is to be handed to its engine"
  return none

/-- Whether the bridge is at rest for state `s` (`unrest?` names nothing). -/
def quiescent (br : Bridge) (s : State) : IO Bool := return (← unrest? br s).isNone

end EngineBridge

end Ideil.UI
