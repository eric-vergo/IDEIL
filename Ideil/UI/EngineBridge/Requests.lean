/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.DocsUrl
import Ideil.UI.EngineBridge.Convert
import Ideil.UI.EngineBridge.Kernel
import Ideil.UI.FileTree
import Ideil.Project.IleanRefs
import Ideil.Engine.External.Limits
import Ideil.Rt.TestHooks

/-!
# Engine requests

The single-flight requests that `poll` starts on background tasks:

* the goals at the cursor (`startGoals`);
* the semantic tokens of the finished prefix (`startSemTokens`);
* the navigation requests (`startNav`: hover, definition, completion, references, symbols, rename,
  goal hover, code actions, and other kinds). References add the uses of the other built modules
  through `Ideil.Project.IleanRefs`. On the external engine, they take the uses of all files from
  the language server (`serverRefsOf`).

This module also has the location helpers that their answers use (`isUnder`, `readOnlyTarget`,
`uiLocation`). A request that the engine cannot answer throws `Engine.External.Limits.unavailable`.
For the external engine, this is a feature that its server does not have, or a feature that only the
engine of IDEiL itself has. Its message is shown instead of an error, and an automatic request shows
none.

## Implementation notes

Each request runs in its own dedicated task, and it always leaves an answer, an empty one when the
engine threw. Thus the request of the reducer never waits indefinitely. The busy flag (or, for
navigation, the tag of the kind in `Shared.navBusy`) is cleared in `finally`.
-/

namespace Ideil.UI

open Ideil.Core

namespace EngineBridge

/-- Ends the idle wait of the frame loop from any thread. The GUI installs its wake
(`IdeilGui.Native.rlWake`). The terminal, whose loop reads its input with a short timeout, and the
tests leave it a no-op. -/
initialize answerWake : IO.Ref (IO Unit) ← IO.mkRef (pure ())

/-- The goals of the last answer that woke the frame loop (`startGoals`). -/
initialize answerWoke : IO.Ref (Option UIGoals) ← IO.mkRef none

/-- Goals at `p` for the infoview: `goalsStructuredAt` at `width`. If that answers `none` (external
engine, or nothing at the position), the plain `goalsAt` text is used. After the answer is left in
`Shared.goalsAnswer`, an answer whose goals are different from the last goals wakes the frame loop
(`answerWake`). Thus it is shown in the next frame also when the loop was idle. Then `onAnswer` runs
on the task. -/
def startGoals (br : Bridge) (eng : Engine.Engine) (id : Nat) (p : Pos) (width : Nat)
    (onAnswer : IO Unit := pure ()) : IO Unit := do
  br.sh.goalsBusy.set true
  let delay ← Ideil.Rt.TestHooks.nat .goalsDelayMs 0  -- a slow answer (the test build only)
  let _ ← IO.asTask (prio := .dedicated) do
    try
      if delay > 0 then IO.sleep delay.toUInt32
      let ep : Engine.Pos := ⟨p.line, p.col⟩
      let g ← match ← eng.goalsStructuredAt ep width (spans := true) with
        | some g => pure (uiGoalsOf g)
        | none => do pure (plainGoalsOf (← eng.goalsAt ep))
      br.sh.goalsAnswer.set (some (id, g))
      if (← answerWoke.swap (some g)) != some g then (← answerWake.get)
    catch _ =>
      br.sh.goalsAnswer.set (some (id, plainGoalsOf none))
    finally
      br.sh.goalsBusy.set false
      try onAnswer catch _ => pure ()

/-- Asks for the semantic tokens of the finished prefix in a background task (single-flight). -/
def startSemTokens (br : Bridge) (eng : Engine.Engine) (epoch : Nat)
    (lines : Array String) : IO Unit := do
  br.sh.semBusy.set true
  let _ ← IO.asTask (prio := .dedicated) do
    try
      br.sh.semAnswer.set (some (epoch, lines, ← eng.semanticTokens))
    catch _ =>
      br.sh.semAnswer.set (some (epoch, lines, none))
    finally
      br.sh.semBusy.set false

/-- True if `p` is `root` or below it (both spellings: as given and after `realPath`). -/
def isUnder (root p : System.FilePath) : IO Bool := do
  let under (r q : System.FilePath) := q == r || q.toString.startsWith (r.toString ++ "/")
  return under root p || under (← realOr root) (← realOr p)

/-- `p` named under `root` as `root` is spelled, when `p` is `root` or below it after `realPath`
of both (`/private/tmp/w/F` with the root `/tmp/w` gives `/tmp/w/F`); else `p` as given. The
engine names files by the paths of its search path, and the tree names the root as it was opened,
so a pure test of one path against the other (`DocsUrl.moduleOfBuildProduct?`) needs one spelling.
-/
def inRootSpelling (root p : System.FilePath) : IO System.FilePath := do
  if Ideil.Core.Path.within root.toString p.toString then return p
  let realRoot ← realOr root
  let realP ← realOr p
  if realP == realRoot then return root
  match Ideil.Core.Path.relTo? realP realRoot with
  | some rel => return root / rel
  | none => return p

/-- True if the definition target `p` opens read-only (no engine, no recovery copy, no edits). This
occurs in these cases:

* it is outside the workspace root `root`;
* it is below a `.lake` directory in the root (Lake dependencies such as Mathlib in
  `.lake/packages`, build outputs).

Library sources are not the code of the user. This is a plain path test. `uiLocation` also tries the
`realPath` spellings. -/
def readOnlyTarget (root p : System.FilePath) : Bool :=
  FileTree.readOnlyUnder root p

/-- A definition target for the UI. For this file, it is the path of the document itself, so that
the reducer compares tab paths directly. It is read-only when it is outside the workspace root
(`Project.find?`, else the directory of the document), or in one of its `.lake` directories
(`readOnlyTarget`). A build product named when the source was not found is named under that root
as the root is spelled (`inRootSpelling`). -/
def uiLocation (docPath : System.FilePath) (l : Engine.Location) : IO UILocation := do
  let module? := l.module?.map toString
  let selection := uiRange l.selection
  let me ← Project.absolutize docPath
  let root ← match ← Project.find? docPath with
    | some ws => pure ws.root
    | none => pure (me.parent.getD ".")
  if l.path.toString.isEmpty then
    -- (named as the root is, so the docs lookup sees the project's own build by its folder)
    let buildProduct ← match l.buildProduct? with
      | some p => pure (← inRootSpelling root p).toString
      | none => pure ""
    return { path := "", selection, module?, buildProduct }
  if l.path == me || l.path == docPath || (← realOr l.path) == (← realOr me) then
    return { path := docPath, selection, module? }
  -- writable when either spelling (as given, after `realPath`) is in the root and not in `.lake`
  let ro := readOnlyTarget root l.path && readOnlyTarget (← realOr root) (← realOr l.path)
  return { path := l.path, selection, module?, readOnly := ro }

/-- The References rows of the answer `locs` of the language server outside the document `docPath`
(the `projectReferencesAt` of the external engine). They are grouped by file (files sorted by path),
each by position, with the text of the line. They are read-only, as the targets of Go to Definition
are (`readOnlyTarget`). `name` is the identifier as the message line names it. -/
def serverRefsOf (docPath : System.FilePath) (name : String) (locs : Array Engine.Location) :
    IO UIProjectRefs := do
  let me ← realOr (← Project.absolutize docPath)
  let root ← match ← Project.find? docPath with
    | some ws => pure ws.root
    | none => pure (me.parent.getD ".")
  let mut byFile : Array (System.FilePath × Array Engine.Location) := #[]
  for l in locs do
    if l.path.toString.isEmpty then continue
    let p := l.path
    if (← realOr p) == me then continue
    match byFile.findIdx? (·.1 == p) with
    | some k => byFile := byFile.modify k fun (f, ls) => (f, ls.push l)
    | none => byFile := byFile.push (p, #[l])
  let mut rows := #[]
  for (p, ls) in byFile.qsort (·.1.toString < ·.1.toString) do
    let lines ← Ideil.Project.IleanRefs.readLines p
    let ro := readOnlyTarget root p && readOnlyTarget (← realOr root) (← realOr p)
    let sorted := ls.qsort fun a b => compare a.range.start b.range.start == .lt
    let mut seen : Array Engine.Pos := #[]
    for l in sorted do
      if seen.contains l.range.start then continue
      seen := seen.push l.range.start
      rows := rows.push ({ path := p, pos := uiPos l.range.start,
                           text := lines[l.range.start.line]?.getD "", readOnly := ro } : UIRefRow)
  return { indexed := true, name, rows }

/-- The answer to `r` when the engine cannot run it (`Engine.External.Limits.unavailable`). It is
`empty` with `why` on the message line (none for an automatic request). For the scratchpad, it is
the answer of the scratchpad with `why` as its message. -/
def unavailableUpdate (r : NavRequest) (empty : EngineUpdate) (why : String) : EngineUpdate :=
  let u := { empty with message := if r.auto then none else some why }
  if r.kind.tag == 10 then
    { u with scratch := some (r.id, #[convertDiag (Engine.scratchError why)]) } else u

/-- Runs request `r` on the engine in a background task (single-flight for each kind). The answer
goes to `navAnswers` with the op epoch that it was asked at. `poll` reads `lines` and `busy` on the
UI thread when it starts the request:

* `lines` is the text that the engine holds (`Local.sentLines`);
* `busy` tells if the engine elaborated at that time;
* `saved?` is the text of the tab when it has no unsaved changes: the audit judges a fresh
  elaboration of exactly it (`Engine.auditDecls`).

The task reads no state of the UI thread. It asks the engine nothing that takes the one-shot note of
its status (`EngineStatus.note?`), because that note belongs to `poll`. -/
def startNav (br : Bridge) (eng : Engine.Engine) (r : NavRequest) (epoch : Nat)
    (lines : Array String) (busy : Bool) (goalWidth : Nat := 120)
    (saved? : Option (IO String) := none) : IO Unit := do
  let guard? ← if r.kind == .audit then br.sh.guard.get else pure none
  let tag := r.kind.tag
  br.sh.navBusy.modify (·.push tag)
  let docPath := r.path
  let _ ← IO.asTask (prio := .dedicated) do
    let empty : EngineUpdate := match r.kind with
      | .hover => { hover := some (r.id, none) }
      | .definition => { definitions := some (r.id, #[]) }
      | .completion => { completions := some (r.id, #[]) }
      | .references => { references := some (r.id, #[]) }
      | .symbols => { symbols := some (r.id, #[]) }
      | .rename _ => { renameEdits := some (r.id, some #[]) }
      | .audit => { audit := some (r.id, #[]), auditReady := some false }
      | .goalHover .. => { goalHover := some (r.id, none) }
      | .codeActions _ => { codeActions := some (r.id, #[]) }
      | .docs => { docs := some (r.id, none, "") }
      | .scratch _ => { scratch := some (r.id, #[]) }
    try
      let ep : Engine.Pos := ⟨r.pos.line, r.pos.col⟩
      let u : EngineUpdate ← match r.kind with
        | .hover => do
          let h ← eng.hoverAt ep
          pure { hover := some (r.id, h.map fun h => { signature := h.signature, doc := h.doc }) }
        | .definition => do
          let ls ← eng.definitionAt ep
          pure { definitions := some (r.id, ← ls.mapM (uiLocation docPath)) }
        | .completion => do
          let c ← eng.completionsAt ep Completion.maxItems 20
          pure { completions := some (r.id, ((c.map (·.items)).getD #[]).map uiCompletion) }
        | .references => do
          match ← eng.projectReferencesAt ep with
          | some locs =>
            -- the language server's answer covers every file it knows (external engine)
            let me ← realOr (← Project.absolutize docPath)
            let rs ← (← locs.filterM fun l => return (← realOr l.path) == me).mapM
              (pure ·.range)
            let rs := (rs.qsort fun a b => compare a b == .lt).toList.eraseDups.toArray
            let name := match rs[0]? with
              | some a => if a.start.line == a.stop.line then
                  String.ofList (((lines[a.start.line]?.getD "").toList.drop a.start.col).take
                    (a.stop.col - min a.stop.col a.start.col)) else ""
              | none => ""
            let others ← try serverRefsOf docPath name locs catch _ => pure {}
            pure { references := some (r.id, rs.map uiRange),
                   referencesElsewhere := some (r.id, others) }
          | none =>
          let rs ← eng.referencesAt ep
          -- the other built modules' uses, from their `.ilean` files, through the definition
          let others ← if rs.isEmpty then pure {} else do
            let loc? := (← eng.definitionAt ep)[0]?
            try Ideil.Project.IleanRefs.find docPath lines loc? rs catch _ => pure {}
          pure { references := some (r.id, rs.map uiRange),
                 referencesElsewhere := some (r.id, others) }
        | .symbols => do
          -- while the engine elaborates its outline is partial (embedded: the finished
          -- prefix) or not there (external: the server waits for the whole file); answer
          -- "none yet" (asked again in `RunChrome.retryMs`) and keep the syntactic outline
          let ss ← if busy then pure #[] else eng.symbols
          pure { symbols := some (r.id, ss.map fun x =>
            { name := x.name, kind := symbolKindName x.kind, selection := uiRange x.selection,
              depth := x.depth, range := uiRange x.range }) }
        | .rename n => do
          let es ← eng.renameAt ep n
          pure { renameEdits := some (r.id, es.map (·.map fun e =>
            { start := uiPos e.range.start, stop := uiPos e.range.stop, newText := e.newText })) }
        | .audit => do
          -- a fresh elaboration of the saved text, never the engine's own run (which may have
          -- taken results from an earlier text); a tab with unsaved changes is not audited
          let run ← eng.runs
          let ds? ← match saved? with
            | some t => eng.auditDecls (some (← t))
            | none => pure none
          -- An answer needs the same worker, settings and imported files.
          let current ← match guard? with
            | some g => do
              let (token, gap?) ← settingsReading docPath
              let inputs ← eng.inputs .all
              pure (gap?.isNone && (← Guard.settingsGapOf g).isNone &&
                token == (← Guard.tokenOf g) && (inputs matches .unchanged _) &&
                run == (← eng.runs))
            | none => pure false
          let ds? := if current then ds? else none
          -- `none` (not fully elaborated yet) is not "no declarations"
          pure { audit := some (r.id, ((ds?.map Prod.fst).getD #[]).map uiAuditOf),
                 auditReady := some ds?.isSome, auditErrors := ds?.map Prod.snd }
        -- the same width as the goals request
        | .goalHover g part line col _ => do
          let h? ← eng.hoverGoalTerm ep g (uiGoalPartOf part) line col goalWidth
          let h? ← h?.mapM fun h => do
            let defOf? ← h.defOf?.mapM (uiLocation docPath)
            pure ({ kind := h.kind, name? := h.name?, typeText := h.typeText, doc? := h.doc?,
                    defOf? } : UIGoalTermHover)
          pure { goalHover := some (r.id, h?) }
        -- the whole line up to the request's position (its end)
        | .codeActions line => do
          -- a point request (`Try exact? here` chosen) asks the empty range
          let cas ← eng.codeActionsAt (if r.point then ⟨ep, ep⟩ else ⟨⟨line, 0⟩, ep⟩)
          pure { codeActions := some (r.id, cas.map uiCodeActionOf) }
        -- the definition's file (its module page) and the hover's full name
        | .docs => do
          let ls ← eng.definitionAt ep
          let loc? ← ls[0]?.mapM (uiLocation docPath)
          let h? ← eng.hoverAt ep
          pure { docs := some (r.id, loc?,
            (h?.map fun h => DocsUrl.fullNameOfSignature h.signature).getD "") }
        -- the commands, run after the file's last command
        | .scratch t => do
          pure { scratch := some (r.id, (← eng.evalScratch t).map convertDiag) }
      br.sh.navAnswers.modify (·.push (epoch, { u with path := some docPath }))
    catch e =>
      let u : EngineUpdate := match Engine.External.Limits.unavailableText? e with
        | some why => unavailableUpdate r empty why
        | none =>
          let msg := s!"engine error: {e}"
          -- the scratchpad shows the error as the commands' message
          let empty := if r.kind.tag == 10 then
            { empty with scratch := some (r.id, #[convertDiag (Engine.scratchError msg)]) }
            else empty
          { empty with message := some msg }
      br.sh.navAnswers.modify (·.push (epoch, { u with path := some docPath }))
    finally
      br.sh.navBusy.modify (·.filter (· != tag))

end EngineBridge

end Ideil.UI
