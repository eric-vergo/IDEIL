/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge.Requests
import Ideil.Project.WorkspaceSymbols
import Ideil.UI.State.Engine
import Ideil.UI.Panel

/-!
# Workspace symbols

The bridge's side of Go to Symbol in Workspace: `pollWsSymbols` starts the newest
`State.wsSymReq?` once (`Local.wsSeen`) when no search is running, on a background task
(`startWsSymbols`), and hands back the answers that finished. A burst of queries while one search
runs is answered once, for the newest query. It runs on every tick of the UI thread
(`Hooks.pollSymbols`, `pollWsTick`), not only in the engine poll, so a query starts in the tick of
its key; a finished search wakes the frame loop (`answerWake`) once it is free for the next query,
so its rows are drawn in the next frame.

The search takes the language server's own index where the engine has one
(`Engine.workspaceSymbols`: the external engine's `workspace/symbol`, on both external routes), and
otherwise the built modules' `.ilean` files (`Ideil.Project.WorkspaceSymbols`, read once per
workspace and looked at again when the picker opens), with the open documents' live outlines in
place of their files' declarations. An engine whose server lacks the request answers with its
message (`Engine.External.Limits.unavailable`), shown in the picker's note row.

With `IDEIL_GUI_TRACE=1` each answer logs a `wsy` line on stderr: the index's load (modules,
declarations, ms) when this request read it, and the query's time and hits.

## Implementation notes

`Local.wsSeen` is updated in the `Local` the caller passes and returns, not written back here:
`poll` writes its own copy of `Local` at the end of the tick.
-/

namespace Ideil.UI

open Ideil.Core

namespace EngineBridge

/-- `IDEIL_GUI_TRACE=1`: the workspace symbol searches log `wsy` lines on stderr. -/
initialize wsTraceOn : Bool ← return (← IO.getEnv "IDEIL_GUI_TRACE") == some "1"

/-- `p` as the row shows it: below `root` relative to it, else with the home directory as `~`
(VS Code's relative label for a file in the workspace, the full path otherwise). -/
def wsDetail (root p : System.FilePath) (home : String) : String :=
  let r := root.toString
  let s := p.toString
  if s.startsWith (r ++ "/") then (s.drop (r.length + 1)).toString
  else if !home.isEmpty && s.startsWith (home ++ "/") then "~" ++ (s.drop home.length).toString
  else s

/-- The live outline's declarations of `l` as the index's query takes them, with the document's
canonical spelling (`ConfigDir.canonicalPath`), which the index's files are compared with. -/
def wsLiveDoc (l : WsLive) : IO Project.WorkspaceSymbols.LiveDoc := do
  return { path := l.path, decls := l.decls, key := ← Project.ConfigDir.canonicalPath l.path }

/-- The canonical spellings of the index files the hits `hs` come from that were edited since
their build: the source is newer than its `.ilean` file, or it is open with unsaved changes
(`edited`, canonical spellings). -/
def wsStaleFiles (ix : Project.WorkspaceSymbols.Index) (hs : Array Project.WorkspaceSymbols.Hit)
    (edited : Array String) : IO (Std.HashSet String) := do
  let wanted : Std.HashSet String :=
    hs.foldl (init := {}) fun acc h => if h.utf16 then acc.insert h.path.toString else acc
  let mut out : Std.HashSet String := {}
  for f in ix.files do
    let p := f.source.toString
    if !wanted.contains p || out.contains p then continue
    let stale ← if edited.contains f.canon then pure true else
      match ← Project.Ilean.mtimeNs f.source, f.mtime with
      | some src, some built => pure (src > built)
      | _, _ => pure false
    if stale then out := out.insert p
  return out

/-- Run search `r` on a background task (`eng?`: the active tab's engine, for its server's own
index); the answer goes to `Shared.wsAnswers`, then, with the search marked finished, the frame
loop's idle wait ends (`answerWake`). -/
def startWsSymbols (br : Bridge) (eng? : Option Engine.Engine) (r : WsRequest) : IO Unit := do
  br.sh.wsBusy.set true
  let _ ← IO.asTask (prio := .dedicated) do
    try
      let t0 ← IO.monoMsNow
      let home := (← IO.getEnv "HOME").getD ""
      let server ← match eng? with
        | some e => e.workspaceSymbols r.query
        | none => pure none
      let a : WsAnswer ← match server with
        | some syms => do
          let rows := syms.map fun x =>
            ({ name := x.name, path := x.path, detail := wsDetail r.root x.path home,
               line := x.line, col := x.character,
               readOnly := readOnlyTarget r.root x.path } : WsRow)
          pure { id := r.id, rows, queryMs := (← IO.monoMsNow) - t0 }
        | none => do
          let root := ((← Project.find? r.root).map (·.root)).getD r.root
          let (ix, read) ← Project.WorkspaceSymbols.get root (refresh := r.refresh)
          if read && wsTraceOn then
            IO.eprintln s!"wsy v=1 id={r.id} ev=load ms={ix.loadMs} modules={ix.files.size} \
              read={ix.read} symbols={ix.size} skipped={ix.skipped} unbuilt={ix.unbuilt.size}"
          let t1 ← IO.monoMsNow
          let hits := Project.WorkspaceSymbols.query ix r.query (← r.live.mapM wsLiveDoc)
          let hits := hits.filter (!·.path.toString.isEmpty)
          -- the index's rows of a file edited since its build say so: their lines may have moved
          let edited ← r.edited.mapM Project.ConfigDir.canonicalPath
          let stale ← wsStaleFiles ix hits edited
          let rows := hits.map fun h =>
            let detail := wsDetail root h.path home
            ({ name := h.name, path := h.path,
               detail := if stale.contains h.path.toString then s!"{detail} {RefEntry.staleMark}"
                 else detail,
               line := h.line, col := h.col, utf16 := h.utf16,
               readOnly := readOnlyTarget root h.path } : WsRow)
          pure { id := r.id, rows, unbuilt := ix.unbuilt.size, modules := ix.files.size,
                 symbols := ix.size, loadMs? := if read then some ix.loadMs else none,
                 queryMs := (← IO.monoMsNow) - t1 }
      if wsTraceOn then
        IO.eprintln s!"wsy v=1 id={r.id} ev=query ms={a.queryMs} hits={a.rows.size} \
          source={if server.isSome then "server" else "index"}"
      br.sh.wsAnswers.modify (·.push a)
    catch e =>
      let why := (Engine.External.Limits.unavailableText? e).getD s!"workspace symbols: {e}"
      br.sh.wsAnswers.modify (·.push { id := r.id, message? := some why })
    finally
      br.sh.wsBusy.set false
    -- after the search is marked finished, so the tick the wake starts can start a newer query
    try (← answerWake.get) catch _ => pure ()

/-- Start the newest workspace symbol search when none is running (`loc.wsSeen` marks it
started), and take the answers that finished. -/
def pollWsSymbols (br : Bridge) (s : State) (loc : Local) (eng? : Option Engine.Engine) :
    IO (Local × Array WsAnswer) := do
  let mut loc := loc
  if let some r := s.wsSymReq? then
    if r.id > loc.wsSeen && !(← br.sh.wsBusy.get) then
      loc := { loc with wsSeen := r.id }
      startWsSymbols br eng? r
  return (loc, ← br.sh.wsAnswers.swap #[])

/-- `Hooks.pollSymbols`: the workspace symbol step (`pollWsSymbols`) on every tick, with the active
tab's engine (none for a tab without one: the built modules' index answers). -/
def pollWsTick (br : Bridge) (s : State) : IO (Array EngineUpdate) := do
  let loc ← br.loc.get
  let eng? ← if loc.noEngine then pure none else br.sh.engine.get
  let (loc', ws) ← pollWsSymbols br s loc eng?
  if loc'.wsSeen != loc.wsSeen then br.loc.set loc'
  return ws.map fun a => { wsSymbols := some a }

end EngineBridge

end Ideil.UI
