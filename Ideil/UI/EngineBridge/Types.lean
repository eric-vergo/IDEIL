/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.BlueprintCache
import Ideil.Project.Build
import Ideil.UI.EngineBridge.Config
import Ideil.UI.State.Doc

/-!
# Bridge state

The engine bridge's state: `Shared`, the refs the background tasks write and the UI thread reads
(the engine, the single-flight flags and the answers the tasks leave), `Local`, the state only
the UI thread touches (the document the engine follows, its versions and the schedule of
requests), `BpRun`, a blueprint build as the bridge started it, and `Bridge`, the configuration
with both.
-/

namespace Ideil.UI

open Ideil.Core

namespace EngineBridge

/-- Round 5 B9: a blueprint build as the bridge started it: the fingerprint of the inputs it
builds from (recorded when it exits 0) and the site's page hashes before it (to report the pages
it changed). `run? = none`: no `vbp` ran (Blueprint: Build found the site up to date). -/
structure BpRun where
  seq : Nat
  run? : Option Project.Run
  ws : Project.Workspace
  info? : Option Project.BlueprintInfo
  fp? : Option Project.BlueprintCache.Fingerprint
  flags : Array String
  pages : Array (String × UInt64)
  /-- Reported to the reducer (`BlueprintUpdate.finished?`). -/
  reported : Bool := false
  /-- The report, once made. -/
  finished? : Option BlueprintFinished := none

/-- Refs written by background tasks (and read by the UI thread). -/
structure Shared where
  engine : IO.Ref (Option Engine.Engine)
  /-- Kind and Lake workspace root the current engine was created for (WP2-C): a tab switch
  re-points it with `openDoc` when both match, else recreates it. -/
  engineTag : IO.Ref (Option (EngineKind × Option System.FilePath))
  /-- Final fix round (QA7-405): the absolute path of the document the current engine has open
  (its last `openDoc`); `none` with no engine. -/
  engineDoc : IO.Ref (Option System.FilePath)
  opBusy : IO.Ref Bool
  /-- F-4 (QA6-102): when the op in flight started (ms). -/
  opSinceMs : IO.Ref Nat
  /-- Exception thrown by the last op (e.g. the engine could not be created). -/
  opError : IO.Ref (Option String)
  /-- Incremented after every op; part of the goals key so goals refresh after
  each new version or restart. -/
  opEpoch : IO.Ref Nat
  goalsBusy : IO.Ref Bool
  /-- Last goals answer, already converted for the infoview (P5), with its request id. -/
  goalsAnswer : IO.Ref (Option (Nat × UIGoals))
  checkBusy : IO.Ref Bool
  /-- Label of the last finished check, taken by `poll`, with the path of the document it
  checked (F-A, QA6-A06). -/
  checkAnswer : IO.Ref (Option (System.FilePath × String))
  routeBusy : IO.Ref Bool
  /-- F-2 (QA6-202): the supervised worker was replaced while a check / lean4lean replay ran
  (the request failed): `poll` runs it again on the new worker. -/
  checkLost : IO.Ref Bool
  routeLost : IO.Ref Bool
  /-- Last finished lean4lean replay, with the op epoch it ran at. -/
  routeAnswer : IO.Ref (Option (Nat × Kernel.Route.Outcome))
  /-- Set by `createEngine` (WP-05). -/
  project : IO.Ref (Option Project.ProjectInfo)
  /-- Current or last `lake build` (WP-05). -/
  build : IO.Ref (Option Project.Run)
  -- P3 begin
  /-- A `semanticTokens` request is in flight (single-flight, like `goalsBusy`). -/
  semBusy : IO.Ref Bool
  /-- Last answer: the op epoch and the line texts it was asked for, and the tokens. -/
  semAnswer : IO.Ref (Option (Nat × Array String × Option Engine.Tokens))
  -- P3 end
  -- P7 begin
  /-- Navigation request kinds in flight (`NavKind.tag`; single-flight per kind). -/
  navBusy : IO.Ref (Array Nat)
  /-- Finished navigation answers with the op epoch they were asked at. -/
  navAnswers : IO.Ref (Array (Nat × EngineUpdate))
  -- P7 end
  -- E1b begin
  /-- A `declStatus` request is in flight (single-flight, like `semBusy`). -/
  declBusy : IO.Ref Bool
  /-- Last answer: the op epoch and the line texts it was asked for, and the statuses. -/
  declAnswer : IO.Ref (Option (Nat × Array String × Option Engine.DeclStatuses))
  /-- Last finished checker verdict, with the op epoch it ran at (`checkAnswer` is its label). -/
  verdictAnswer : IO.Ref (Option (Nat × Kernel.Verify.Verdict))
  -- E1b end
  /-- E4b: the supervised engine could not be started (`some msg` until `poll` shows it, then
  `some none`); later tabs asking for it get the embedded engine (`effKind`). -/
  supervisedFailed : IO.Ref (Option (Option String))
  -- round 4 B1 begin
  /-- The blueprint detected for `blueprintRoot` (`none`: not looked up yet; `some none`: none). -/
  blueprintInfo : IO.Ref (Option (Option Project.BlueprintInfo))
  /-- The workspace root `blueprintInfo` was computed for (a root switch re-detects). -/
  blueprintRoot : IO.Ref (Option String)
  /-- The running (or last) `vbp build --serve`; it also sits in `build` while nothing else builds. -/
  serve : IO.Ref (Option Project.Run)
  -- round 4 B1 end
  -- round 5 B9 begin
  /-- The blueprint builds started (`BlueprintFinished.seq` counts them). -/
  bpSeq : IO.Ref Nat
  /-- The last blueprint build: what was known when it started (`BpRun`). -/
  bpRun : IO.Ref (Option BpRun)
  -- round 5 B9 end

/-- State only touched by the UI thread. -/
structure Local where
  /-- The document the engine follows: the active tab (WP2-C). -/
  path : System.FilePath := "untitled.lean"
  /-- Its engine (`Config.kind` after the guards). -/
  kind : EngineKind := .embedded
  /-- Read-only or unreadable tab: no engine work at all. -/
  noEngine : Bool := false
  noEngineShown : Bool := false
  /-- F-4 (QA6-102): the "not responding" message was shown for the engine being created. -/
  stallShown : Bool := false
  /-- The active tab changed; the next poll with no op in flight opens it. -/
  switchWanted : Bool := false
  /-- Guard message for the tab being switched to. -/
  switchMsg : String := ""
  /-- Answers (diagnostics, goals) are for the previous document until `opEpoch` reaches
  this: the switch op's epoch. -/
  switchEpoch : Nat := 0
  /-- Edited buffer not sent yet, with the file's final-newline flag. -/
  pending : Option (Buffer × Bool) := none
  lastEditMs : Nat := 0
  /-- Last version handed to `update` (`openDoc` is version 0). -/
  version : Nat := 0
  lastDiags : Array Engine.Diagnostic := #[]
  lastDiagPollMs : Nat := 0
  wasBusy : Bool := true
  busySinceMs : Nat := 0
  label : String := ""
  shownError : Option String := none
  /-- One automatic restart is allowed until the engine next reaches idle cleanly. -/
  armed : Bool := true
  restartAt : Option Nat := none
  goalsReq : Nat := 0
  /-- (position, op epoch, width) of the last goals request (P5: the position is the pinned
  one when the infoview is pinned). -/
  goalsKey : Option (Pos × Nat × Nat) := none
  /-- `IDEIL_INFOVIEW_AUTO=off` disables auto-show (read once; `none` until then). -/
  autoShow? : Option Bool := none
  /-- A check is due on the next idle poll (Ctrl-S, or the one after open). -/
  checkWanted : Bool := false
  /-- The automatic check after open has been decided. -/
  openCheckDone : Bool := false
  /-- F-2: checks / replays re-run after a lost answer (at most 2 for this document). -/
  kernelRetries : Nat := 0
  /-- A lean4lean replay is due on the next idle poll. -/
  routeWanted : Bool := false
  /-- lean4lean errors for the current version, shown with the engine's diagnostics. -/
  kernelDiags : Array Engine.Diagnostic := #[]
  kernelLabelSent : Bool := false
  /-- WP-05: project info shown (warning message, toolchain tag). -/
  projectShown : Bool := false
  toolchainTag : String := ""
  projectWarning : Bool := false
  /-- WP-05: last build output sent (line count, finished, elapsed tenths). -/
  buildSent : Option (Nat × Bool × Nat) := none
  -- P3 begin
  /-- Lines of the text last handed to the engine (`openDoc` / `update` / restart): the text
  semantic tokens describe, kept with them for the per-line stale check. -/
  sentLines : Array String := #[]
  /-- When the last semantic-tokens request went out (ms). -/
  lastSemMs : Nat := 0
  -- P3 end
  -- P7 begin
  /-- The last `State.navReq?` id started (or answered without the engine). -/
  navSeen : Nat := 0
  /-- When the bridge first saw the pending request (id, ms): completion waits 150 ms. -/
  navFirstSeen : Option (Nat × Nat) := none
  -- P7 end
  -- E1b begin
  /-- When the last `declStatus` request went out (ms). -/
  lastDeclMs : Nat := 0
  /-- Last declaration statuses (op epoch, line texts) before the kernel merge. -/
  lastDecl? : Option (Nat × Array String × Engine.DeclStatuses) := none
  /-- Last lean4lean route outcome and checker verdict, with their op epochs. -/
  lastRoute? : Option (Nat × Kernel.Route.Outcome) := none
  lastVerdict? : Option (Nat × Kernel.Verify.Verdict) := none
  /-- Op epochs of the route / check runs last started. -/
  routeRunEpoch? : Option Nat := none
  checkRunEpoch? : Option Nat := none
  /-- A kernel run for the current epoch was in flight at the last poll. -/
  kernelRunning : Bool := false
  /-- Last progress line sent (`none`: nothing sent yet for this document). -/
  lastProgress : Option (Option Nat) := none
  -- E1b end
  -- round 4 B1 begin
  /-- The last blueprint mirror sent: (detected, outDir, url?, serving, building, exit?, outExists). -/
  bpSent : Option (Bool × String × Option String × Bool × Bool × Option UInt32 × Bool) := none
  /-- `<outDir>/index.html` exists (checked on detection and when a blueprint run ends). -/
  bpOutExists : Bool := false
  /-- The build slot's blueprint run was seen building (to refresh `bpOutExists` when it ends). -/
  bpWasBuilding : Bool := false
  -- round 4 B1 end
  /-- Round 5 B9: the `seq` of the last finished blueprint build sent. -/
  bpFinSent : Nat := 0

structure Bridge where
  cfg : Config
  sh : Shared
  loc : IO.Ref Local

end EngineBridge

end Ideil.UI
