/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.BlueprintCache
import Ideil.Project.Build
import Ideil.UI.EngineBridge.Config
import Ideil.UI.EngineBridge.GoalsPace
import Ideil.UI.EngineBridge.Guard
import Ideil.UI.State.Doc
import Std.Data.HashMap
import Ideil.Engine.Pool

/-!
# Bridge state

The engine bridge's state: `Shared`, the refs the background tasks write and the UI thread reads
(the engine, the document pool, the single-flight flags and the answers the tasks leave), `Local`,
the state only the UI thread touches (the document the engine follows, its versions and the
schedule of requests), `DocMember`, what the pool keeps beside each document's engine, `BpRun`, a
blueprint build as the bridge started it, and `Bridge`, the configuration with both.

## Implementation notes

Every background task (an op, a goals, tokens, status, navigation or kernel request) runs with a
`…Busy` flag set, so at most one of each kind is in flight, and leaves its answer in a `…Answer`
ref with the op epoch (`Shared.opEpoch`) it was asked at. `poll` takes the answer and drops one
that describes the text by position (semantic tokens, declaration status, lean4lean errors,
goals, rename edits) when the epoch moved on, that is when an edit, a restart or a tab switch
happened since, so it is not applied to a text it was not computed for.
-/

namespace Ideil.UI

open Ideil.Core

namespace EngineBridge

/-- A blueprint build as the bridge started it: the fingerprint of the inputs it
builds from (recorded when it exits 0) and the site's page hashes before it (to report the pages
it changed). `run? = none`: no `vbp` ran (Blueprint: Build found the site up to date). -/
structure BpRun where
  /-- The build's number (`Shared.bpSeq` when it started; `BlueprintFinished.seq`). -/
  seq : Nat
  /-- The `vbp` process (`none`: none ran). -/
  run? : Option Project.Run
  /-- The workspace built. -/
  ws : Project.Workspace
  /-- Its blueprint, as detected. -/
  info? : Option Project.BlueprintInfo
  /-- The fingerprint of the inputs when the build started. -/
  fp? : Option Project.BlueprintCache.Fingerprint
  /-- The generator's flags (part of what the fingerprint records). -/
  flags : Array String
  /-- The site's pages and their hashes before the build (relative path, hash). -/
  pages : Array (String × UInt64)
  /-- Reported to the reducer (`BlueprintUpdate.finished?`). -/
  reported : Bool := false
  /-- The report, once made. -/
  finished? : Option BlueprintFinished := none

/-- State only touched by the UI thread. -/
structure Local where
  /-- The document the engine follows: the active tab. -/
  path : System.FilePath := "untitled.lean"
  /-- Its engine (`Config.kind` after the guards). -/
  kind : EngineKind := .embedded
  /-- Read-only or unreadable tab, or one in restricted mode: no engine work at all. -/
  noEngine : Bool := false
  /-- The tab has no engine because its folder is in restricted mode (`engineAllowed`). -/
  restricted : Bool := false
  /-- The tab has no engine because its project names no toolchain and elan gives none, or one
  that is not installed (`toolchainRefusal?`): the message. -/
  noToolchain : Option String := none
  /-- The no-engine labels were sent for this tab (`pollNoEngine` sends them once). -/
  noEngineShown : Bool := false
  /-- The "not responding" message was shown for the engine being created. -/
  stallShown : Bool := false
  /-- The active tab changed; the next poll with no op in flight opens it. -/
  switchWanted : Bool := false
  /-- Guard message for the tab being switched to. -/
  switchMsg : String := ""
  /-- Answers (diagnostics, goals) are for the previous document until `opEpoch` reaches
  this: the switch op's epoch. -/
  switchEpoch : Nat := 0
  /-- The text was edited and not sent yet: `poll` sends the state's text (`stateText`) once
  the edits stopped for `Config.debounceMs`. Only the mark is kept, not the buffer, so an edit
  never shares the tab's lines with this record (the next edit would copy the whole array). -/
  pending : Bool := false
  /-- When the last edit came (ms): `pending` goes out `Config.debounceMs` after it. -/
  lastEditMs : Nat := 0
  /-- Last version handed to `update` (`openDoc` is version 0). -/
  version : Nat := 0
  /-- The engine's diagnostics at the last poll (without the lean4lean ones). -/
  lastDiags : Array Engine.Diagnostic := #[]
  /-- When the diagnostics were last read (ms). -/
  lastDiagPollMs : Nat := 0
  /-- The engine was busy at the last poll (a busy-to-idle transition reads the diagnostics). -/
  wasBusy : Bool := true
  /-- The op epoch at the last poll that found the engine not busy. A poll that is not busy at
  another epoch, with no busy poll in between (`wasBusy`), still ends a "busy": an op started and
  ended, and the engine finished its text, between two reads of the status (`poll`, step 4). -/
  idleEpoch? : Option Nat := none
  /-- When the engine last went busy (ms). -/
  busySinceMs : Nat := 0
  /-- The engine label last sent (`supervised idle`, …). -/
  label : String := ""
  /-- The engine error last announced (an error is announced once). -/
  shownError : Option String := none
  /-- The engine reported the document's worker stopped at the last poll
  (`Engine.EngineStatus.stopped`): the label says so, no goals are asked. -/
  stopped : Bool := false
  /-- One automatic restart is allowed until the engine next reaches idle cleanly. -/
  armed : Bool := true
  /-- When the scheduled restart runs (ms; `none`: none scheduled). -/
  restartAt : Option Nat := none
  /-- The id of the last goals request. -/
  goalsReq : Nat := 0
  /-- (position, op epoch, width) of the last goals request (the position is the pinned
  one when the infoview is pinned). -/
  goalsKey : Option (Pos × Nat × Nat) := none
  /-- When the next goals request may go out (`GoalsPace`: at once from rest, else after the
  cursor rested). -/
  goalsPace : GoalsPace := {}
  /-- The engine was elaborating at the last poll (its own status, `Engine.EngineStatus.busy`,
  not an op in flight or an unsent edit): the goals of a position it has passed are asked for
  meanwhile (`EngineBridge.goalsReached`). Until the first poll it counts as elaborating with no
  progress known, so no goals are asked before the engine's status has been read. -/
  elaborating : Bool := true
  /-- The line the engine was elaborating at the last poll (`Engine.EngineStatus.progressLine`,
  0-based): the lines above it are elaborated. -/
  progressAt : Option Nat := none
  /-- The last goals request went out while the engine was elaborating: asked again once it is
  idle (the answer stays as it was; a mark added at the end, such as "goals accomplished", then
  shows). -/
  goalsWhileBusy : Bool := false
  /-- The goals key last marked as waiting (`(updating…)`: its position not elaborated yet, or the
  engine not holding the current text), so the mark is sent once per key. -/
  goalsWaitKey : Option (Pos × Nat × Nat) := none
  /-- The goals key whose position the check had not reached when last seen: the infoview was
  sent `EngineBridge.waitingGoalsNote` for it, once per key. -/
  goalsNoteKey : Option (Pos × Nat × Nat) := none
  /-- `IDEIL_INFOVIEW_AUTO=off` disables auto-show (read once; `none` until then). -/
  autoShow? : Option Bool := none
  /-- A check is due on the next idle poll (Ctrl-S, or the one after open). -/
  checkWanted : Bool := false
  /-- The automatic check after open has been decided. -/
  openCheckDone : Bool := false
  /-- Checks / replays re-run after a lost answer (at most 2 for this document). -/
  kernelRetries : Nat := 0
  /-- A lean4lean replay is due on the next idle poll. -/
  routeWanted : Bool := false
  /-- lean4lean errors for the current version, shown with the engine's diagnostics. -/
  kernelDiags : Array Engine.Diagnostic := #[]
  /-- The first kernel and check labels were sent. -/
  kernelLabelSent : Bool := false
  /-- The project info was shown (warning message, toolchain tag). -/
  projectShown : Bool := false
  /-- The tag after the engine label when the project is on another toolchain than IDEiL's: the
  toolchain and the route (`Engine.External.Limits.routeTag`: ` [v4.34.1 · Lean server]`); `""`
  otherwise. -/
  toolchainTag : String := ""
  /-- The project's toolchain when it is not IDEiL's (`Workspace.shortToolchain`: `v4.34.1`); `""`
  otherwise. The external engine's labels and refusals name it. -/
  toolchain : String := ""
  /-- The project's setup had a warning (a failed setup, missing dependencies): the next finished
  build restarts the engine, as an import error on line 1 does. -/
  projectWarning : Bool := false
  /-- Last build output sent (line count, finished, elapsed tenths of a second). -/
  buildSent : Option (Nat × Bool × Nat) := none
  /-- Lines of the text last handed to the engine (`openDoc` / `update` / restart): the text
  semantic tokens describe, kept with them for the per-line stale check. -/
  sentLines : Array String := #[]
  /-- When the last semantic-tokens request went out (ms). -/
  lastSemMs : Nat := 0
  /-- The semantic tokens of the text the engine finished are still to be asked for: set at the end
  of a busy stretch and kept while another request is in flight or an answer was dropped as out of
  date, so the tokens of a finished text are always fetched (as `declWanted` for the statuses). -/
  semWanted : Bool := false
  /-- The last `State.navReq?` id started (or answered without the engine). -/
  navSeen : Nat := 0
  /-- When the bridge first saw the pending request (id, ms): completion waits 150 ms. -/
  navFirstSeen : Option (Nat × Nat) := none
  /-- A references request taken while the file was being checked: it starts once the file is
  checked (automatic requests may take `State.navReq?` meanwhile). -/
  refsWaiting : Option NavRequest := none
  /-- The last `State.wsSymReq?` id started. -/
  wsSeen : Nat := 0
  /-- When the last `declStatus` request went out (ms). -/
  lastDeclMs : Nat := 0
  /-- Last declaration statuses (op epoch, line texts) before the kernel merge. -/
  lastDecl? : Option (Nat × Array String × Engine.DeclStatuses) := none
  /-- The text generation the engine held (`sentGen`) when the statuses in `lastDecl?` were asked
  for (`UIDeclStatuses.gen?`). -/
  lastDeclGen? : Option Nat := none
  /-- The run number of the document's engine at the last read of its status
  (`Engine.EngineStatus.run`; `none`: not read yet for this document). A status that names another
  run was made by another process than everything kept here: the engine replaced its worker by
  itself, also while the tab was hidden (the number is kept beside the document's kept engine,
  `DocMember.run`, and brought back when its tab is shown). `poll` then forgets what the run
  before said and moves the op epoch, as an op on the engine does. -/
  runSeen : Option Nat := none
  /-- The text generation the engine held (`sentGen`) when the declaration statuses were last
  asked for. -/
  declRunGen? : Option Nat := none
  /-- The engine run (`EngineUpdate.run`: the op epoch) the declaration statuses were last asked
  in. -/
  declRunRun? : Option Nat := none
  /-- The engine run the statuses in `lastDecl?` were asked in (`UIDeclStatuses.run?`). -/
  lastDeclRun? : Option Nat := none
  /-- The declaration statuses of the text the engine finished are still to be asked for: set at
  the end of a busy stretch and kept while another request is in flight, so the statuses of a
  finished text are always fetched. -/
  declWanted : Bool := false
  /-- Last lean4lean route outcome, with its op epoch. -/
  lastRoute? : Option (Nat × Kernel.Route.Outcome) := none
  /-- Last checker verdict, with its op epoch. -/
  lastVerdict? : Option (Nat × Kernel.Verify.Verdict) := none
  /-- Op epoch of the lean4lean replay last started. -/
  routeRunEpoch? : Option Nat := none
  /-- Op epoch of the check last started. -/
  checkRunEpoch? : Option Nat := none
  /-- The text generation the engine held (`sentGen`) when the check last started: its answer is
  a verdict on that generation only. -/
  checkRunGen? : Option Nat := none
  /-- The text generation the engine held (`sentGen`) when the lean4lean replay last started. -/
  routeRunGen? : Option Nat := none
  /-- A kernel run for the current epoch was in flight at the last poll. -/
  kernelRunning : Bool := false
  /-- Last progress line sent (`none`: nothing sent yet for this document). -/
  lastProgress : Option (Option Nat) := none
  /-- The last blueprint mirror sent: (detected, outDir, url?, serving, building, exit?,
  outExists, latex). -/
  bpSent : Option (Bool × String × Option String × Bool × Bool × Option UInt32 × Bool × Bool) :=
    none
  /-- `<outDir>/index.html` exists (checked on detection and when a blueprint run ends). -/
  bpOutExists : Bool := false
  /-- The workspace has a LaTeX blueprint and no Verso one (checked on detection). -/
  bpLatex : Bool := false
  /-- The build slot's blueprint run was seen building (to refresh `bpOutExists` when it
  ends). -/
  bpWasBuilding : Bool := false
  /-- A blueprint build was being started off the UI loop (`Shared.bpStarting`) at the last poll,
  or was just asked for: the poll that sees the start finished sends the build slot's run afresh
  (`buildSent` reset on the UI thread, never by the starting thread). -/
  bpWasStarting : Bool := false
  /-- The `seq` of the last finished blueprint build sent. -/
  bpFinSent : Nat := 0
  /-- The worker of this document was replaced after it died: its last diagnostics stay (the
  label says `stale`) until the new worker has checked the file. -/
  staleUntilIdle : Bool := false
  /-- The kernel label last sent for this document (restored with it on a return). -/
  lastKernelLabel : Option String := none
  /-- The check label last sent for this document (restored with it on a return). -/
  lastCheckLabel : Option String := none
  /-- `lastKernelLabel` as data. -/
  lastKernelRun : Option KernelRun := none
  /-- `lastCheckLabel` as data. -/
  lastCheckRun : Option CheckRun := none
  /-- When the pool's memory was last read (ms). -/
  lastMemMs : Nat := 0
  /-- The pool's memory as last sent (`EngineUpdate.workers`). -/
  workersSent : Array Engine.Pool.Usage := #[]
  /-- When the pool's members were last checked against the open tabs (ms). -/
  lastUpkeepMs : Nat := 0
  /-- When the statements of the tabs that are not the followed one were last read from their
  engines and the tabs' paths last resolved (ms; `publish`). -/
  lastHoldMs : Nat := 0
  /-- When the followed tab's path was last resolved again (ms; the status step of `poll`, every
  `Config.holdMs`). -/
  lastKeyMs : Nat := 0
  /-- The bridge's version counter (`Shared.rev`) when those statements were last read (`none`:
  never): another value means a record changed since. -/
  boardRev : Option Nat := none
  /-- The rows of the tabs that are not the followed one, as last read (`publish`). -/
  hiddenRows : Array Board.Row := #[]
  /-- The rows last sent to the reducer (`EngineUpdate.board`). -/
  boardSent : Option (Array Board.Row) := none
  /-- The paths of the open tabs whose folder workspace trust refuses, as last asked
  (`Shared.trustDue`). -/
  refused : Array String := #[]
  /-- The followed document's engine, kernel and re-check items as the bridge recorded them on
  this visit, each with the generation of the text it was said of (`DocVerdict.record`, as every
  report is made): what its row says, and what is written into its engine's record (`Guard.say`)
  when the engine itself stands behind it. -/
  said : DocVerdict := {}
  /-- The followed document is to be opened anew, with its project looked up again (why, for the
  message line): its path leads to another file than its engine holds, or the project's settings
  are not the ones its engine was created for. Done by the next poll with no op in flight. -/
  reopen? : Option String := none
  /-- The restart that is scheduled was asked for by the user (Restart Engine): Lake is asked
  about the file again, whatever answer is cached for it, and a new engine is created with what
  it says. -/
  relookup : Bool := false
  /-- The `EditorDoc.editGen` of the text last handed to the engine (`openDoc`, `update`, a
  restart, a return): the generation the engine's statements are about (`EngineUpdate.gen`). -/
  sentGen : Option Nat := none
  /-- The op epoch at which the active engine last answered that the build products its check
  imported are the ones on disk (or that it does not track them): the document is `ready` only
  while this is the current epoch. Cleared when a build ends. -/
  inputsEpoch? : Option Nat := none
  /-- When the engines were last asked about their inputs (ms). -/
  lastInputsMs : Nat := 0
  /-- A build ended: every kept engine is asked about its inputs at once, and the documents of an
  engine that does not track them count as changed. -/
  inputsSweep : Bool := false

/-- What the bridge keeps beside each engine of its document pool (`Shared.pool`): the kind and
workspace it was created for, its project, the text it holds, and the document's view state
(`Local`) as it was when the tab was left, restored on the return. -/
structure DocMember where
  /-- The engine's kind. -/
  kind : EngineKind
  /-- The Lake workspace root of its document (`none`: a loose file). -/
  root : Option System.FilePath
  /-- Its project (`Shared.project` while it is the active engine). -/
  info : Project.ProjectInfo := {}
  /-- The text last handed to the engine: every `openDoc` and `update` records it (`noteActive`,
  the pool's upkeep for a tab that is not the focused one), so a return compares the tab's text
  with what the engine holds. -/
  text : String := ""
  /-- The tab's `EditorDoc.editGen` when `text` was taken from it (`none`: not known), so the pool's
  upkeep reads the text of a tab that is not the focused one only after it changed. -/
  gen : Option Nat := none
  /-- The document's absolute path as its tab names it (the key is the canonical one). -/
  shown : String := ""
  /-- The document's `Local` when its tab was left (`none` before the first switch away). -/
  snap : Option Local := none
  /-- The documents a per-project engine holds open (canonical paths, `docKey`): each is closed
  on the engine (`Engine.closeDoc`) once no tab holds it (`poolUpkeep`). -/
  docs : Array String := #[]
  /-- The engine's record (`Guard.wrap`, which made `Pool.Member.engine`): what it says of its
  documents. It leaves the bridge with the member. -/
  guard : IO.Ref Guard
  /-- The tab whose text `text` is (`EditorDoc.uid`; `0`: not known): of several tabs that name
  the member's file only this one is handed over while hidden (`sendHidden`). -/
  uid : Nat := 0
  /-- The project's settings are no longer the ones the engine was created for
  (`settingsToken`): a new engine takes its place when its tab is shown. -/
  stale : Bool := false
  /-- A note of the engine's status read while its tab was not the followed one
  (`Engine.EngineStatus.note?` is given once): shown when the tab is. -/
  note? : Option String := none
  /-- The engine's run number (`Engine.runs`) at the last read of its status while its document
  was the shown one (`none`: never read). Kept here and not only with the view state
  (`Local.runSeen` of `snap`), so the first read after a return finds a run begun meanwhile. -/
  run : Option Nat := none

/-- One engine's answer to a round of questions about the inputs (`startInputs`). -/
structure InputsAnswer where
  /-- The engine asked: its pool key (`""` for an engine outside the pool, which follows the shown
  tab). -/
  key : String
  /-- It was asked as the engine in front, at op epoch `epoch`: its answer confirms the followed
  document only while that is still the epoch. -/
  front : Bool
  /-- The op epoch at the question (`0` for an engine that was not in front). -/
  epoch : Nat
  /-- The round followed a build. -/
  afterBuild : Bool
  /-- The record of the engine asked (`none`: an engine used without one, which says nothing of
  any document): an engine that gave no answer has what it said taken back there, wherever the
  engine is by the time the round is read. -/
  guard? : Option (IO.Ref Guard)
  /-- The answer (`none`: it gave none in time, or threw). -/
  answer : Option Engine.InputsState

/-- Refs written by background tasks (and read by the UI thread). -/
structure Shared where
  /-- The engine (`none` before the first op created it, and after it was shut down). -/
  engine : IO.Ref (Option Engine.Engine)
  /-- Kind and Lake workspace root the current engine was created for: a tab switch
  re-points it with `openDoc` when both match, else recreates it. -/
  engineTag : IO.Ref (Option (EngineKind × Option System.FilePath))
  /-- The absolute path of the document the current engine has open
  (its last `openDoc`); `none` with no engine. -/
  engineDoc : IO.Ref (Option System.FilePath)
  /-- An op (create and `openDoc`, `update`, `restart`) is in flight; `runOp` starts one only
  when this is clear, which keeps the engine's mutations serialised. -/
  opBusy : IO.Ref Bool
  /-- When the op in flight started (ms). -/
  opSinceMs : IO.Ref Nat
  /-- Exception thrown by the last op (e.g. the engine could not be created). -/
  opError : IO.Ref (Option String)
  /-- Incremented after every op on the active document or its engine (not after the hand-over
  of a hidden tab's text to its kept engine); part of the goals key so goals refresh after each
  new version or restart. -/
  opEpoch : IO.Ref Nat
  /-- A goals request is in flight. -/
  goalsBusy : IO.Ref Bool
  /-- Last goals answer, already converted for the infoview, with its request id. -/
  goalsAnswer : IO.Ref (Option (Nat × UIGoals))
  /-- A verified re-check is in flight. -/
  checkBusy : IO.Ref Bool
  /-- The re-check in flight: its number (`startCheck` counts them in `checkCount`), the record of
  the engine it was asked of, the path of that engine's document and its pool key. A re-check that
  is given up (`dropSilentCheck`: its engine gave no answer about its inputs and another tab is
  shown) leaves no answer, and its end frees nothing. -/
  checkOwner : IO.Ref (Option (Nat × Option (IO.Ref Guard) × System.FilePath × String))
  /-- How many re-checks were started (`checkOwner`). -/
  checkCount : IO.Ref Nat
  /-- Label of the last finished check, taken by `poll`, with the path of the document it
  checked and the op epoch it ran at (a check finishing after a tab switch is dropped; one of an
  older epoch is not the current version's verdict). -/
  checkAnswer : IO.Ref (Option (System.FilePath × Nat × String × CheckRun))
  /-- A lean4lean replay is in flight. -/
  routeBusy : IO.Ref Bool
  /-- Set when the supervised worker was replaced while a check ran (the request failed):
  `poll` runs it again on the new worker. -/
  checkLost : IO.Ref Bool
  /-- The same for a lean4lean replay. -/
  routeLost : IO.Ref Bool
  /-- Last finished lean4lean replay, with the op epoch it ran at. -/
  routeAnswer : IO.Ref (Option (Nat × Kernel.Route.Outcome))
  /-- The Lake project of the current engine's document, set by `createEngine`. -/
  project : IO.Ref (Option Project.ProjectInfo)
  /-- The current or last build run: `lake build`, a blueprint build, or a `vbp --serve` run when
  no build held the slot. -/
  build : IO.Ref (Option Project.Run)
  /-- A `semanticTokens` request is in flight (single-flight, like `goalsBusy`). -/
  semBusy : IO.Ref Bool
  /-- Last answer: the op epoch and the line texts it was asked for, and the tokens. -/
  semAnswer : IO.Ref (Option (Nat × Array String × Option Engine.Tokens))
  /-- Navigation request kinds in flight (`NavKind.tag`; single-flight per kind). -/
  navBusy : IO.Ref (Array Nat)
  /-- Finished navigation answers with the op epoch they were asked at. -/
  navAnswers : IO.Ref (Array (Nat × EngineUpdate))
  /-- A workspace symbol search is running (one at a time; the newest request waits for it). -/
  wsBusy : IO.Ref Bool
  /-- Workspace symbol answers not handed to the reducer yet. -/
  wsAnswers : IO.Ref (Array WsAnswer)
  /-- A `declStatus` request is in flight (single-flight, like `semBusy`). -/
  declBusy : IO.Ref Bool
  /-- Last answer: the op epoch and the line texts it was asked for, and the statuses. -/
  declAnswer : IO.Ref (Option (Nat × Array String × Option Engine.DeclStatuses))
  /-- Last finished checker verdict, with the op epoch it ran at (`checkAnswer` is its label). -/
  verdictAnswer : IO.Ref (Option (Nat × Kernel.Verify.Verdict))
  /-- The supervised engine could not be started (`some msg` until `poll` shows it, then
  `some none`); later tabs asking for it get the embedded engine (`effKind`). -/
  supervisedFailed : IO.Ref (Option (Option String))
  /-- The blueprint detected for `blueprintRoot` (`none`: not looked up yet; `some none`: none). -/
  blueprintInfo : IO.Ref (Option (Option Project.BlueprintInfo))
  /-- The workspace root `blueprintInfo` was computed for (a root switch re-detects). -/
  blueprintRoot : IO.Ref (Option String)
  /-- The running (or last) `vbp build --serve`; it also sits in `build` while nothing else
  builds. -/
  serve : IO.Ref (Option Project.Run)
  /-- The blueprint builds started (`BlueprintFinished.seq` counts them). -/
  bpSeq : IO.Ref Nat
  /-- A blueprint build is being started off the UI loop (`startBlueprintBuild` takes the
  fingerprint of its inputs on a thread of its own); a second request meanwhile is dropped. -/
  bpStarting : IO.Ref Bool
  /-- The last blueprint build: what was known when it started (`BpRun`). -/
  bpRun : IO.Ref (Option BpRun)
  /-- The engines kept for the open documents (`Ideil.Engine.Pool`): one per document for the
  supervised engine. `engine` is the active document's member. -/
  pool : IO.Ref (Engine.Pool DocMember)
  /-- The pool key of the member whose engine is `engine` (`none`: no engine, or one outside the
  pool), stored when the engine becomes the active one and never recomputed, so the member is
  recognised as the active engine (`closeMember`) whatever happens to its file meanwhile. -/
  activeKey : IO.Ref (Option String)
  /-- The document key (`docKey`) of each open tab's absolute path, computed once and kept while a
  tab holds the path, so a member's key stays the same for the life of its tab even when the file
  is deleted, moved or renamed outside IDEiL. -/
  keys : IO.Ref (Std.HashMap String System.FilePath)
  /-- The projects (workspace roots) whose banner (`Engine.External.Limits.banner`) was shown in
  this run: once per project. -/
  bannerShown : IO.Ref (Array String)
  /-- A round of questions about the engines' inputs is in flight (`startInputs`). -/
  inputsBusy : IO.Ref Bool
  /-- The answers of the last round (`InputsAnswer`). -/
  inputsAnswers : IO.Ref (Array InputsAnswer)
  /-- The engines (`InputsAnswer.key`) whose question about their inputs was not answered within
  `Config.inputsAnswerMs` and is still out: counted as unable to say, and not asked again until
  that question returns. Kept by engine, never by place: the engine in front is under its own pool
  key, so a silent engine that leaves the front holds up nothing of the one that takes its
  place. -/
  inputsSilent : IO.Ref (Array String)
  /-- How many rounds of questions about the engines' inputs have been answered in full
  (`startInputs`): the periodic question goes on while the bridge is at rest (`quiescent`), and a
  reader that waits for every engine to have been asked counts the rounds. -/
  inputsRounds : IO.Ref Nat
  /-- The record of the engine in `engine` (`Guard.wrap`): set and cleared with it. -/
  guard : IO.Ref (Option (IO.Ref Guard))
  /-- The version counter of the bridge's records: every guard moves it with every change of what
  its engine holds or says (`Guard.wrap`), and the bridge when the engine in front changes
  (`detach`). `publish` reads the engines' statements again whenever it is not the value it last
  read them at. -/
  rev : IO.Ref Nat
  /-- Workspace trust is to be asked again for every open tab (`publish`): set when trust may have
  changed (`onRestart`, the end of **Stop Trusting**; `onDocSwitched`, the end of **Trust**, and
  the end of every re-pointing of a tab to another path). -/
  trustDue : IO.Ref Bool
  /-- The kept engines (pool keys; `""`: the engine in front) whose project settings were found to
  be other than the ones they were created for, by the last round of questions (`startInputs`),
  each with the number it was created for (`Guard.tokenOf`, so an answer about an engine that was
  replaced meanwhile is told apart). -/
  settingsChanged : IO.Ref (Array (String × UInt64))

/-- The engine bridge: its configuration, the refs it shares with its tasks and its UI-thread
state. `EngineBridge.hooks` turns it into the editor's `Hooks`. -/
structure Bridge where
  /-- The configuration (fixed for the run). -/
  cfg : Config
  /-- The refs the background tasks write. -/
  sh : Shared
  /-- The state only the UI thread touches. -/
  loc : IO.Ref Local

/-- What `Engine.External.Limits.checkLabel` says, as data: no re-check for the external engine. -/
def externalCheckRun (toolchain : String) : CheckRun :=
  .unavailable (if toolchain.isEmpty then "external" else toolchain)

/-- What a checker's verdict (`Kernel.Verify.Verdict.label`) says, as data. -/
def checkRunOf (v : Kernel.Verify.Verdict) : CheckRun :=
  match v.outcome with
  | .accepted => .accepted
  | .declined => .declined v.reason
  | .rejected => .rejected v.reason
  | .error => .failed "error"
  | .timeout => .failed "timeout"
  | .unavailable => if v.checker == .off then .off else .unavailable v.reason

/-- What a lean4lean replay's outcome (`Kernel.Route.Outcome.label`) says, as data. -/
def routeRun (o : Kernel.Route.Outcome) : KernelRun :=
  if o.errors.isEmpty then .replayPassed o.checked else .replayRejected o.errors.size

end EngineBridge

end Ideil.UI
