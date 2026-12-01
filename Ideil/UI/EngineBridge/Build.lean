/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge.Types
import Ideil.UI.State.Layout

/-!
# Lake build and blueprint

The workspace jobs the bridge runs beside the engine: `lake build` (`onBuild`, `buildData`,
`pollBuild`: its output as the Build panel's data) and the Verso blueprint (`onBlueprint`,
`startBlueprintBuild`, `bpFinished`, `pollBlueprint`: build, serve, stop, cancel and the mirror
the reducer reads).

## Implementation notes

`lake build` and a blueprint build share one slot, `Shared.build`, which the Build panel shows;
only one runs at a time. A `vbp build --serve` run has a slot of its own, `Shared.serve`, and
also sits in the build slot while nothing else builds, so its output shows in the panel. Each
poll sends the panel's data or the blueprint mirror only when it changed (`Local.buildSent`,
`Local.bpSent`), so an idle tick sends nothing.

Workspace trust: `onBuild` and `onBlueprint` check `Ideil.UI.allowed` for their command against
the trust of the workspace's root (`Project.Trust.levelOf`) before anything starts; a refused run
puts `Trust.refusal` in the Build panel instead (`refuse`).
-/

namespace Ideil.UI

open Ideil.Core

namespace EngineBridge

/-- A run refused by workspace trust: its reason, as a finished run in the build slot (the Build
panel shows it). -/
def refuse (br : Bridge) (root : System.FilePath) (c : Cmd) (kind : Project.BuildKind) :
    IO Unit := do
  br.sh.build.set (some (← Project.Run.message root #[Trust.refusal c.effect] kind))
  br.loc.modify fun l => { l with buildSent := none }

/-- F7: start `lake build` in the workspace root. Only spawns the
process; output is collected by background tasks and read in `poll`. Refused in restricted
mode (`refuse`). -/
def onBuild (br : Bridge) (s : State) : IO Unit := do
  if let some r ← br.sh.build.get then
    if ← r.running then return
  let path := s.doc.path
  -- the workspace of the file's package
  match ← Project.engineWorkspace? path with
  | none =>
    br.sh.build.set none
    br.loc.modify fun l => { l with buildSent := none }
    -- a one-line explanation through the panel itself
    let r ← Project.Run.message (← Project.fileDir path)
      #[s!"{s.doc.displayName} is not in a Lake project (no lakefile.lean/lakefile.toml above it)"]
    br.sh.build.set (some r)
  | some ws =>
    unless ← Project.Trust.lets (← Project.Trust.levelOf ws.root) Cmd.build.effect do
      return ← refuse br ws.root .build .lake
    -- the proof that Lake may run this workspace's lakefile: no build starts without it
    let some permit ← (try some <$> Ideil.Rt.Permit.ask .lake ws.root catch _ => pure none)
      | return ← refuse br ws.root .build .lake
    let r ← Project.start permit ws
    if s.dirty then
      let save := KeyMap.keyName br.cfg.gui .save
      r.lines.modify (·.push s!"(unsaved changes in the editor are not built; {save} first)")
    br.sh.build.set (some r)
    br.loc.modify fun l => { l with buildSent := none }

/-- The Lake workspace a blueprint operation runs in: the open folder's, else the
active document's. -/
def blueprintWs (s : State) : IO (Option Project.Workspace) := do
  if !s.tree.root.toString.isEmpty then
    if let some ws ← Project.find? s.tree.root then return some ws
  Project.find? s.doc.path

/-- Start a blueprint build in the build slot (`onBlueprint` runs it on a thread of its own, so
the UI loop never waits for it). The fingerprint of the inputs is taken first
(`BlueprintCache.compute`: an mtime + size prefilter, nothing read when nothing changed; on a first
build every input is read and hashed); when the site is up to date with it and `force` is off, no
`vbp` runs: the
Build panel says so (a finished run, exit 0, `skipped`). Otherwise `lake exe vbp build --verbose`
(+ the generic `--reproducible` when the project's VersoBlueprint has it) runs; the fingerprint
and the site's page hashes are kept in `bpRun` for `pollBlueprint`. `byHand`: the user started it
(the normal priority, `Project.buildQos`). -/
def startBlueprintBuild (br : Bridge) (permit : Ideil.Rt.Permit .blueprint)
    (ws : Project.Workspace) (force : Bool)
    (byHand : Bool := true) : IO Unit := do
  let t0 ← Ideil.Rt.IO.monoMs
  let info? ← try ws.blueprint? catch _ => pure none
  let flags ← try Project.BlueprintCache.generatorFlags ws catch _ => pure #[]
  let rec? ← try Project.BlueprintCache.load ws.root catch _ => pure none
  let fp? ← match info? with
    | some info => try some <$>
      Project.BlueprintCache.compute ws info flags ((rec?.map (·.files)).getD #[]) catch _ =>
      pure none
    | none => pure none
  let stamp? ← match info? with
    | some info => Project.BlueprintCache.siteStamp info.outDir
    | none => pure none
  let seq ← br.sh.bpSeq.modifyGet fun n => (n + 1, n + 1)
  let fresh := match fp?.map (Project.BlueprintCache.verdict · stamp? rec?) with
    | some (.fresh _) => true
    | _ => false
  if fresh && !force then
    let r ←
      Project.Run.message ws.root
      #[s!"$ lake {" ".intercalate (Project.vbpArgs .blueprint ++ flags).toList}",
      s!"The blueprint is up to date: its sources, packages and flags are \
        those of the last build (fingerprint {(fp?.map (·.total)).getD ""}); \
        nothing to build.",
      "Blueprint: Rebuild (force) builds anyway."] .blueprint 0
    br.sh.build.set (some r)
    br.sh.bpRun.set (some { seq, run? := none, ws, info?, fp?, flags, pages := #[] })
    Project.BlueprintCache.trace
      s!"build {seq} skipped: fresh (no vbp) in {(← Ideil.Rt.IO.monoMs) - t0} ms"
  else
    let pages ← match info? with
      | some info => try Project.BlueprintCache.pageHashes info.outDir catch _ => pure #[]
      | none => pure #[]
    let resident ← try Project.BlueprintCache.residentAvailable ws catch _ => pure false
    let (r, mode) ← Project.startBlueprint permit ws flags resident (full := force) byHand
    br.sh.build.set (some r)
    br.sh.bpRun.set (some { seq, run? := some r, ws, info?, fp?, flags, pages })
    Project.BlueprintCache.trace
      s!"build {seq} start{if force then " (force)" else ""}: lake \
        {" ".intercalate (Project.vbpArgs .blueprint ++ flags).toList} \
        ({(← Ideil.Rt.IO.monoMs) - t0} ms before the spawn, {pages.size} pages) \
        mode {mode}"

/-- The last blueprint build's report once it ended (computed once: the commit of its
fingerprint on exit 0, the pages whose bytes changed). -/
def bpFinished (br : Bridge) : IO (Option BlueprintFinished) := do
  let some b ← br.sh.bpRun.get | return none
  if let some f := b.finished? then return some f
  let exit? ← match b.run? with
    | none => pure (some 0)
    | some r => r.exitCode.get
  let some code := exit? | return none
  let mut f : BlueprintFinished := { seq := b.seq, exit := code, skipped := b.run?.isNone }
  if b.run?.isSome && code == 0 then
    if let (some info, some fp) := (b.info?, b.fp?) then
      let committed ← try Project.BlueprintCache.commit b.ws info fp b.flags catch _ => pure false
      let after ← try Project.BlueprintCache.pageHashes info.outDir catch _ => pure #[]
      f := { f with committed, pages := Project.BlueprintCache.changedPages b.pages after }
  Project.BlueprintCache.trace
    s!"build {b.seq} ended: exit {code}, {f.pages.size} pages changed\
      {if f.committed then ", recorded" else ""}"
  br.sh.bpRun.set (some { b with finished? := some f })
  return some f

/-- `Cmd.blueprint op`. A build takes the lake build slot (single-flight with `lake
build`; a serve run sitting in the slot is replaced, it keeps running in `serve`); a serve run
has its own slot and also shows in the Build panel while nothing else builds; stop cancels the
server, cancel the build slot's run (descendants included, `Project.Run.cancel`).
The test build's `fault` hook set to `blueprint-throws` makes it throw (a test of the loop's
guard, `reportFault`). -/
def onBlueprint (br : Bridge) (s : State) (op : BlueprintOp) : IO Unit := do
  -- a test of the loop's guard: the hook throws as an unforeseen failure would
  if (← Ideil.Rt.TestHooks.get .fault) == some "blueprint-throws" then
    throw (IO.userError "the test fault blueprint-throws")
  -- workspace trust: a build, a serve run or a file sent to a build session runs the folder's code
  if (Cmd.blueprint op).effect.runsFolderCode then
    if let some ws ← blueprintWs s then
      unless ← Project.Trust.lets (← Project.Trust.levelOf ws.root) (Cmd.blueprint op).effect do
        -- a file for a build session is sent on every switch: refused without a word
        if op matches .prepare _ then return
        return ← refuse br ws.root (.blueprint op)
          (if op == .serve then .blueprintServe else .blueprint)
  let noProject (kind : Project.BuildKind) : IO Unit := do
    let r ← Project.Run.message (← Project.fileDir s.doc.path)
      #["no Lake project: open a folder with a lakefile (and a Verso blueprint)"]
        kind
    br.sh.build.set (some r)
    br.loc.modify fun l => { l with buildSent := none }
  -- no `lake exe vbp` without a Verso blueprint (a LaTeX one is recognised, never built)
  let noVerso (ws : Project.Workspace) (kind : Project.BuildKind) : IO Bool := do
    if (← try ws.blueprint? catch _ => pure none).isSome then return false
    let latex := (← try ws.latexBlueprint? catch _ => pure none).isSome
    let r ← Project.Run.message ws.root
      #[if latex then BlueprintState.latexMsg
        else "No Verso blueprint in this workspace (BlueprintMain.lean, VbpMain.lean or \
          VersoBlueprint in lake-manifest.json): nothing to build"] kind
    br.sh.build.set (some r)
    br.loc.modify fun l => { l with buildSent := none }
    return true
  match op with
  | .build | .buildForce | .buildAuto =>
    if let some r ← br.sh.build.get then
      if (← r.running) && r.kind != .blueprintServe then return
    match ← blueprintWs s with
    | none => noProject .blueprint
    | some ws =>
      if ← noVerso ws .blueprint then return
      -- the fingerprint reads and hashes the project's files: off the UI loop, one at a time
      if ← br.sh.bpStarting.modifyGet fun b => (b, true) then return
      -- the poll that sees the start finished sends the new run (`Local.bpWasStarting`)
      br.loc.modify fun l => { l with bpWasStarting := true }
      discard <| IO.asTask (prio := .dedicated) do
        try
          -- the proof that the generator may run in this workspace, asked as the build starts
          let permit ← Ideil.Rt.Permit.ask .blueprint ws.root
          startBlueprintBuild br permit ws (force := op == .buildForce)
            (byHand := op != .buildAuto)
        catch e => Project.BlueprintCache.trace s!"build start failed: {e}"
        finally br.sh.bpStarting.set false
  | .serve =>
    if let some r ← br.sh.serve.get then
      if ← r.running then return
    match ← blueprintWs s with
    | none => noProject .blueprintServe
    | some ws =>
      if ← noVerso ws .blueprintServe then return
      let some permit ←
          (try some <$> Ideil.Rt.Permit.ask .blueprint ws.root catch _ => pure none)
        | return ← refuse br ws.root (.blueprint op) .blueprintServe
      let r ← Project.startWith permit ws .blueprintServe (Project.vbpArgs .blueprintServe)
      br.sh.serve.set (some r)
      let free ← match ← br.sh.build.get with
        | some b => do pure !(← b.running)
        | none => pure true
      if free then
        br.sh.build.set (some r)
        br.loc.modify fun l => { l with buildSent := none }
  | .stop => if let some r ← br.sh.serve.get then r.cancel
  | .cancelBuild => if let some r ← br.sh.build.get then r.cancel
  | .prepare path =>
    if let some ws ← blueprintWs s then
      let sent ← Project.prepareResident ws.root path
      if sent then Project.BlueprintCache.trace s!"prepare {path}: sent to the resident session"

private def sameFile (a b : System.FilePath) : IO Bool := do
  let ra ← realOr a
  let rb ← realOr b
  if ra == rb then return true
  -- macOS file systems are usually case-insensitive (tests/ vs Tests/)
  return System.Platform.isOSX && ra.toString.toLower == rb.toString.toLower

/-- Build output as panel data, entries resolved against every open tab: `file` is
the tab's exact `doc.path` when the file is open, else its absolute path; `inOpenFile`
says it is the active tab. -/
def buildData (s : State) (r : Project.Run) (snap : Project.Snapshot) : IO BuildData := do
  let me ← Project.absolutize s.doc.path
  let mut entries := #[]
  -- the problems of the output (not its progress lines)
  for e in Project.parseOutputFor r.kind snap.lines do
    let f : System.FilePath := e.file
    let f := if f.isAbsolute then f else r.root / f
    -- `lake exe vbp` replays the lint warnings of the Lake packages it builds
    -- (`src/VersoBlueprint/Data.lean:443:0`, a path relative to that package, twice per run):
    -- not this project's problems. A blueprint run only reports files that exist under the root.
    if r.kind != .lake && !(← Ideil.Rt.IO.fileExists f) then continue
    let mut file := f.toString
    -- both editor groups' tabs
    for d in s.allDocs do
      if ← sameFile f (← Project.absolutize d.doc.path) then
        file := d.doc.path.toString
        break
    entries := entries.push {
      label := s!"{e.file}:{e.line}:{e.col}", line := e.line, col := e.col,
      isError := e.isError, inOpenFile := ← sameFile f me, outLine := e.outLine, file : BuildEntry }
  let secs (ms : Nat) : String := s!"{ms / 1000}.{(ms % 1000) / 100} s"
  let nErr := (entries.filter (·.isError)).size
  -- `vbp build: …` / `vbp serve: …`; a serving run says `serving :<port>`
  let (kind, pfx) : BuildKind × String := match r.kind with
    | .lake => (.lake, "") | .blueprint => (.blueprint, "vbp build: ") | .blueprintServe =>
      (.blueprintServe, "vbp serve: ")
  let summary := match snap.exitCode? with
    | none => match r.kind, snap.url? with
      | .blueprintServe, some u => s!"{pfx}serving :{(Project.previewPort? u).getD 0}"
      | _, _ => s!"{pfx}running {secs snap.elapsedMs}"
    | some c => pfx ++ Project.finishedSummary c (secs snap.elapsedMs) nErr snap.lines
  return { lines := snap.lines, entries, running := snap.exitCode?.isNone, summary, kind }

/-- The build slot's output as panel data when it changed since the last poll
(`buildSent`); `firstDone` on the poll that sees the run end. A serving run with its URL known
no longer changes with the clock (no repaint every tick). -/
def pollBuild (br : Bridge) (s : State) (loc : Local) : IO (Local × Option BuildData × Bool) := do
  -- a blueprint build started off the UI loop since the last poll: its run is sent afresh
  let starting ← br.sh.bpStarting.get
  let loc := if loc.bpWasStarting && !starting then { loc with buildSent := none } else loc
  let loc := { loc with bpWasStarting := starting }
  let some r ← br.sh.build.get | return (loc, none, false)
  let snap ← r.snapshot
  let done := snap.exitCode?.isSome
  let clock := if r.kind == .blueprintServe && snap.url?.isSome then 0 else snap.elapsedMs / 100
  let key := (snap.lines.size, done, clock)
  if loc.buildSent == some key then return (loc, none, false)
  let firstDone := done && !((loc.buildSent.map (·.2.1)).getD false)
  let d ← buildData s r snap
  return ({ loc with buildSent := some key }, some d, firstDone)

/-- The blueprint mirror (`EngineUpdate.blueprint`): detection once per workspace
root (`Workspace.blueprint?`), the serve run's URL and life, the build slot's blueprint run,
the site's existence; sent when anything changed. -/
def pollBlueprint (br : Bridge) (s : State) (loc : Local) : IO (Local × Option BlueprintUpdate) :=
  do
  let mut loc := loc
  let rootKey := if s.tree.root.toString.isEmpty then none else some s.tree.root.toString
  if (← br.sh.blueprintRoot.get) != rootKey || (← br.sh.blueprintInfo.get).isNone then
    br.sh.blueprintRoot.set rootKey
    let ws? ← match rootKey with
      | some r => try Project.find? (System.FilePath.mk r) catch _ => pure none
      | none => pure none
    let info? ← match ws? with
      | some ws => try ws.blueprint? catch _ => pure none
      | none => pure none
    br.sh.blueprintInfo.set (some info?)
    -- a LaTeX blueprint (leanblueprint) is recognised, never built
    let latex ← match ws?, info? with
      | some ws, none => (·.isSome) <$> (try ws.latexBlueprint? catch _ => pure none)
      | _, _ => pure false
    loc := { loc with bpLatex := latex, bpOutExists := ← match info? with
      | some i => Ideil.Rt.IO.fileExists (i.outDir / "index.html")
      | none => pure false }
  let info? := (← br.sh.blueprintInfo.get).getD none
  let (serving, url?) ← match ← br.sh.serve.get with
    | some r => do
      let snap ← r.snapshot
      pure (if snap.exitCode?.isNone then (true, snap.url?) else (false, none))
    | none => pure (false, none)
  -- a build being started off the UI loop (`bpStarting`, read before the slot: the start sets the
  -- slot first and clears the flag last) counts as building
  let starting ← br.sh.bpStarting.get
  let (building, exit?) ← if starting then pure (true, none) else match ← br.sh.build.get with
    | some r =>
      if r.kind == .lake then pure (false, none) else do
        let snap ← r.snapshot
        pure (match snap.exitCode? with
          | none => (r.kind == .blueprint || snap.url?.isNone, none)
          | some c => (false, some c))
    | none => pure (false, none)
  -- the site may have appeared: a build ended, or the server printed its URL
  if (loc.bpWasBuilding && !building) ||
    (url?.isSome && (loc.bpSent.map (·.2.2.1)).getD none != url?) then
    if let some i := info? then
      loc :=
        { loc with bpOutExists := ← Ideil.Rt.IO.fileExists (i.outDir / "index.html") }
  loc := { loc with bpWasBuilding := building }
  let outDir := (info?.map (·.outDir.toString)).getD ""
  let fin? ← if building then pure none else bpFinished br
  let key := (info?.isSome, outDir, url?, serving, building, exit?, loc.bpOutExists, loc.bpLatex)
  let finSeq := (fin?.map (·.seq)).getD 0
  if loc.bpSent == some key && loc.bpFinSent == finSeq then return (loc, none)
  loc := { loc with bpSent := some key, bpFinSent := finSeq }
  return (loc,
    some { detected? := some info?.isSome, outDir? := some outDir, url? := some url?,
           serving? := some serving, building? := some building, exit? := some exit?,
           outExists? := some loc.bpOutExists, finished? := fin?, latex? := some loc.bpLatex })

end EngineBridge

end Ideil.UI
