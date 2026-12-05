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

The side of the bridge for Go to Symbol in Workspace. `pollWsSymbols` starts the newest
`State.wsSymReq?` one time (`Local.wsSeen`) when no search runs, on a background task
(`startWsSymbols`). It gives back the answers that finished. A burst of queries when one search runs
gets one answer, for the newest query.

It runs on each tick of the UI thread (`Hooks.pollSymbols`, `pollWsTick`), not only in the engine
poll. Thus a query starts in the tick of its key. A finished search wakes the frame loop
(`answerWake`) after the loop is free for the next query. Thus its rows are drawn in the next frame.

The search uses the index of the language server itself where the engine has one
(`Engine.workspaceSymbols`). This is the `workspace/symbol` of the external engine, on the two
external routes. Else it uses the `.ilean` files of the built modules
(`Ideil.Project.WorkspaceSymbols`). These are read one time for each workspace and examined again
when the picker opens. The live outlines of the open documents replace the declarations of their
files. An engine whose server does not have the request answers with its message
(`Engine.External.Limits.unavailable`), shown in the note row of the picker.

With `IDEIL_GUI_TRACE=1`, each answer logs a `wsy` line on stderr. It gives the load of the index
(modules, declarations, ms) when this request read it, and the time and hits of the query.

## Implementation notes

`Local.wsSeen` is updated in the `Local` that the caller passes and returns. It is not written back
here, because `poll` writes its own copy of `Local` at the end of the tick.
-/

namespace Ideil.UI

open Ideil.Core

namespace EngineBridge

/-- `IDEIL_GUI_TRACE=1`: the workspace symbol searches log `wsy` lines on stderr. -/
builtin_initialize wsTraceOn : Bool ← return (← IO.getEnv "IDEIL_GUI_TRACE") == some "1"

/-- `p` as the row shows it: below `root`, relative to it, else with the home directory as `~`. This
is as VS Code labels a file in the workspace relative, and shows the full path in other cases. -/
def wsDetail (root p : System.FilePath) (home : String) : String :=
  let r := root.toString
  let s := p.toString
  if s.startsWith (r ++ "/") then (s.drop (r.length + 1)).toString
  else if !home.isEmpty && s.startsWith (home ++ "/") then "~" ++ (s.drop home.length).toString
  else s

/-- The declarations of the live outline of `l` as the query of the index takes them, with the
canonical spelling of the document (`ConfigDir.canonicalPath`). The files of the index are compared
with this spelling. -/
def wsLiveDoc (l : WsLive) : IO Project.WorkspaceSymbols.LiveDoc := do
  return { path := l.path, decls := l.decls, key := ← Project.ConfigDir.canonicalPath l.path }

/-- The canonical spellings of the index files that the hits `hs` come from, and that were edited
after their build. The source is newer than its `.ilean` file, or it is open with unsaved changes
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

/-- Runs search `r` on a background task (`eng?`: the engine of the active tab, for the index of its
server). The answer goes to `Shared.wsAnswers`. Then the search is marked finished, and the idle
wait of the frame loop ends (`answerWake`). -/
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

/-- Starts the newest workspace symbol search when none runs (`loc.wsSeen` marks it started), and
takes the answers that finished. -/
def pollWsSymbols (br : Bridge) (s : State) (loc : Local) (eng? : Option Engine.Engine) :
    IO (Local × Array WsAnswer) := do
  let mut loc := loc
  if let some r := s.wsSymReq? then
    if r.id > loc.wsSeen && !(← br.sh.wsBusy.get) then
      loc := { loc with wsSeen := r.id }
      startWsSymbols br eng? r
  return (loc, ← br.sh.wsAnswers.swap #[])

/-- `Hooks.pollSymbols`: the workspace symbol step (`pollWsSymbols`) on each tick, with the engine
of the active tab. For a tab without an engine there is none, and the index of the built modules
answers. -/
def pollWsTick (br : Bridge) (s : State) : IO (Array EngineUpdate) := do
  let loc ← br.loc.get
  let eng? ← if loc.noEngine then pure none else br.sh.engine.get
  let (loc', ws) ← pollWsSymbols br s loc eng?
  if loc'.wsSeen != loc.wsSeen then br.loc.set loc'
  return ws.map fun a => { wsSymbols := some a }

end EngineBridge

end Ideil.UI
