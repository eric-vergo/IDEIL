/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Layout

/-!
# Applying engine updates

How the engine bridge's `EngineUpdate`s reach the state: the active document's infoview
(`infoWidth`, `infoBodyRows`, `infoState`, `setInfo`, `applyInfoUpdate`), the queued navigation
answers (`queueNavAnswers`) and `applyEngineUpdate`; and the diagnostics helpers (`diagsOnLine`,
`mapPos`, `shiftDiags`) that keep stale diagnostics aligned while the engine catches up.

## Implementation notes

Navigation answers cannot be handled inside `applyEngineUpdate`, which returns a `State` and no
commands, while an answer may need one (`Cmd.openFile` for a definition): they are queued in
`State.navInbox` and handled on the next `Event.tick`.
-/

namespace Ideil.UI

open Ideil.Core

namespace State

/-! ### The infoview -/

/-- Text width of the infoview (its rectangle minus the border column); the pref when hidden. -/
def infoWidth (s : State) : Nat :=
  let w := (layout s).infoview.w
  (if w == 0 then s.prefs.infoWidth else w) - 1

/-- Body rows of the infoview (below its title row). -/
def infoBodyRows (s : State) : Nat := (layout s).infoview.h - 1

/-- The line whose messages the infoview shows: the pinned one, else the cursor's. -/
def infoLine (s : State) : Nat := (s.cur.info.pinned.map (·.line)).getD s.buf.cur.line

/-- The active document's infoview with the message sections for `infoLine`, the focus flag, the
title's fields and the formulas' drawing: what `render`, `rowToggles` and the pane keys see. -/
def infoState (s : State) : Infoview.InfoviewState :=
  let st := s.cur.info
  let l := s.infoLine
  -- a read-only tab has no engine to answer, so its title follows the cursor
  let pos := if s.readOnly then st.pinned.getD s.buf.cur else st.pos
  -- the messages as the last layout took them while the diagnostics and the line are the same (the
  -- same arrays, so the layout fits by pointer: `Infoview.LayKey.fits`)
  let st := match st.lay? with
    | some c =>
      if c.line == l && Ideil.Core.sameOrEq c.diags s.diagnostics then
        { st with messagesAt := c.key.messagesAt, allMessages := c.key.allMessages }
      else st.withDiags s.diagnostics l
    | none => st.withDiags s.diagnostics l
  let st := { st with focused := s.focus == Focus.infoview, pos }
  -- the restart button only where there is an engine to restart; the pixel GUI's colours
  { st with buttons := s.prefs.chrome.infoButtons, file := s.cur.tabName,
            restart := !s.readOnly && s.cur.lang.hasEngine,
            gui := s.pxGeom.isSome, look? := if s.pxGeom.isSome then s.mathLook? else none,
            mathSig := s.mathSig }

/-- Goal requests are allowed (not while the infoview is paused with `‖`). -/
def goalsAllowed (s : State) : Bool := !s.cur.info.paused

/-- `s` with the active document's infoview state `st` (the focus flag and the formulas' drawing
are not stored: `infoState` derives them from the state). -/
def setInfo (s : State) (st : Infoview.InfoviewState) : State :=
  -- the formulas' drawing is the frame's (`infoState`), never kept: it holds the state it came from
  s.modifyDoc fun d => { d with info := { st with focused := false, look? := none } }

/-- Doc-level infoview fields of an engine update (already checked to be for the active
document). Auto-show: the first non-empty goals of a document show the hidden pane once,
when the window is wide enough. -/
def applyInfoUpdate (s : State) (u : EngineUpdate) : State :=
  let s := match u.infoStale with
    | some b => s.modifyDoc fun d => { d with info := { d.info with stale := b } }
    | none => s
  match u.goals with
  | none => s
  | some (g, pos) =>
    let s := s.modifyDoc fun d => { d with info := d.info.apply g pos d.diagnostics,
                                           goalsText := g.toLines }
    -- rows that disappeared (fewer goals, "No goals") take `sel` / `scroll` with them
    -- with pixel chrome the position in points is kept (the part of a row too), only clamped
    let (rh, tail) := match s.pxGeom, (layout s).px with
      | some g, some p =>
        (max g.cellH 1, ((p.tiles.find? (·.name == "infoview")).map (·.tail)).getD 0)
      | _, _ => (0, 0)
    let s := s.setInfo (s.infoState.clampRows s.infoWidth s.infoBodyRows rh tail)
    let info := s.cur.info
    if info.autoShown then s
    else if s.showGoals then
      s.modifyDoc fun d => { d with info := { d.info with autoShown := true } }
    -- only when the editor keeps `Layout.autoInfoMinEditor` columns, and never when it would
    -- hide a shown split; a widened infoview that no longer fits shows narrower (`autoInfoWidth`)
    else match (if g.goals.isEmpty then none else Layout.autoInfoWidth s.prefs s.cols) with
    | none => s
    | some w =>
      let s' := { s with prefs := { s.prefs with infoWidth := w } }
      -- nor when it would not show (it yields to the split): it fires later
      let l' := layout (s'.setShowGoals true)
      if (!s'.isSplit || (layout s').splitBorder.isEmpty || !l'.splitBorder.isEmpty) &&
          l'.infoview.w > 0 then
        { (s'.setShowGoals true) with infoAuto := true }.modifyDoc fun d =>
          { d with info := { d.info with autoShown := true } }
      else s

/-! ### Engine updates -/

/-- Queue the navigation answers of an update (for the active document) for the next tick. -/
def queueNavAnswers (s : State) (u : EngineUpdate) : State :=
  let a : Array NavAnswer :=
    (u.hover.map fun (i, h) => NavAnswer.hover i h).toArray ++
    (u.definitions.map fun (i, l) => NavAnswer.definitions i l).toArray ++
    (u.completions.map fun (i, c) => NavAnswer.completions i c).toArray ++
    (u.references.map fun (i, r) =>
      let others := match u.referencesElsewhere with
        | some (j, o) => if j == i then o else {}
        | none => {}
      NavAnswer.references i r others).toArray ++
    (u.renameEdits.map fun (i, e) => NavAnswer.renameEdits i e).toArray ++
    (u.symbols.map fun (i, x) => NavAnswer.symbols i x).toArray ++
    (u.goalHover.map fun (i, h) => NavAnswer.goalHover i h).toArray ++
    (u.codeActions.map fun (i, c) => NavAnswer.codeActions i c).toArray ++
    (u.docs.map fun (i, l, n) => NavAnswer.docs i l n).toArray ++
    (u.scratch.map fun (i, d) => NavAnswer.scratch i d).toArray
  if a.isEmpty then s else { s with navInbox := s.navInbox ++ a }

/-- The message for `feature` when the active engine cannot do it (`engineRefusals`, written by
the engine side: `Ideil.Engine.External.Limits`); `none` when it can. -/
def engineRefusal? (s : State) (feature : String) : Option String :=
  (s.engineRefusals.find? (·.1 == feature)).map (·.2)

/-- Merge an engine update into the state: the labels, the message, the build output and the
blueprint mirror always; the doc-level fields only when the update is for the active document
(`EngineUpdate.path`), with the infoview update and the navigation answers queued. -/
def applyEngineUpdate (s : State) (u : EngineUpdate) : State :=
  -- a new negative verdict after a save replaces "Saved …" with its full text: the status
  -- bar may only have room for `check: declined`. Not otherwise: the message row
  -- also shows the diagnostic under the cursor, which a late verdict must not hide.
  let verdict := match u.checkLabel with
    | some l => if l != s.checkLabel && u.message.isNone && s.message.startsWith "Saved " &&
        ["check: declined", "check: skipped", "check: rejected", "check: invalid"].any
          (fun (p : String) => l.startsWith p) then some l else none
    | none => none
  let s := match verdict with | some l => s.withMessage l | none => s
  -- "Restarting engine" goes once the engine states the file checked
  let finishedRun := match u.engineRun with
    | some .ready | some (.noProject _) => true
    | _ => false
  let s := if s.message == "Restarting engine" && finishedRun then s.clearMessage else s
  -- doc-level fields only for the document they were computed for: a late answer for a tab
  -- that is no longer active is dropped
  let forActive := match u.path with | some p => p == s.doc.path | none => true
  -- the engine, kernel and re-check items are kept with the document they are for, at its text's
  -- generation (`EditorDoc.verdict`): a tab shows its own last verdict, never another tab's
  let about := u.path.getD s.doc.path
  -- (a tab of either group; the generation is the one the report names, `EngineUpdate.gen`)
  -- an engine item other than a finished check (busy again, stopped, no longer confirmed) ends
  -- the run the document's declaration statuses were computed in: they stay on screen, and no
  -- tick or ring is drawn from them until statuses of the next run arrive (`UIDeclStatuses.gen?`)
  let runEnded := match u.engineRun with
    | none | some .ready | some (.noProject _) => false
    | some _ => true
  let s := if u.engineRun.isNone && u.kernelRun.isNone && u.checkRun.isNone then s else
    s.mapAllDocs fun d =>
      if d.doc.path == about && d.kind == .text then
        { d with verdict :=
                   d.verdict.record u.gen d.editGen u.engineRun u.kernelRun u.checkRun
                 declStatus := if runEnded then d.declStatus.map ({ · with gen? := none })
                   else d.declStatus }
      else d
  let s := if forActive then
      (s.modifyDoc fun d => { d with diagnostics := u.diagnostics.getD d.diagnostics,
                                     goalsText := u.goalsText.getD d.goalsText,
                                     semTokens := u.semTokens.orElse fun _ => d.semTokens,
                                     declStatus := u.declStatus.orElse fun _ => d.declStatus,
                                     -- the leading lines the statuses still describe
                                     declFresh := match u.declStatus with
                                       | some ds =>
                                         let m := min ds.text.size d.buf.lines.size
                                         some (LineDiff.preFrom ds.text d.buf.lines m 0)
                                       | none => d.declFresh,
                                     progressLine := u.progressLine.getD d.progressLine,
                                     audit := u.audit.orElse fun _ => d.audit,
                                     auditReady := u.auditReady.getD d.auditReady })
      |>.applyInfoUpdate u |>.queueNavAnswers u
    else s
  { s with
    engineLabel := u.engineLabel.getD s.engineLabel
    engineRefusals := u.engineRefusals.getD s.engineRefusals
    engineWorkers := u.workers.getD s.engineWorkers
    kernelLabel := u.kernelLabel.getD s.kernelLabel
    checkLabel := u.checkLabel.getD s.checkLabel
    -- the status bar's items are the active document's: a report about another tab (a hidden
    -- one whose check is no longer confirmed) changes that tab only
    engineRun := if forActive then u.engineRun.getD s.engineRun else s.engineRun
    kernelRun := if forActive then u.kernelRun.getD s.kernelRun else s.kernelRun
    checkRun := if forActive then u.checkRun.getD s.checkRun else s.checkRun
    message := u.message.getD s.message
    build := match u.build with
      | some d =>
        -- a new run (fewer lines than before) clears the jump selection
        let sel := if d.lines.size < s.build.data.lines.size then none else s.build.sel
        -- a background blueprint rebuild leaves the panel as it was
        { data := d, visible := s.build.visible || !s.bpAuto.background, sel }
      | none => s.build
    blueprint := match u.blueprint with | some b => s.blueprint.apply b | none => s.blueprint
    -- the workspace symbols found, for the open quick pick whatever the tab
    overlay := match u.wsSymbols, s.overlay with
      | some a, some (.quickPick q) => some (.quickPick (q.withWsAnswer a))
      | _, o => o }
  -- build output (the panel opening or growing) keeps the editor's scroll, as a resize does
  -- (`State.resize`): the caret may leave the view
  |> fun s' => if u.build.isSome then s'.clampScroll else s'

/-! ### Diagnostics -/

/-- Last line a diagnostic visibly touches: a range ending at column 0 of a
later line does not cover that line. -/
def _root_.Ideil.UI.Diag.lastLine (d : Diag) : Nat :=
  if d.stop.col == 0 && d.stop.line > d.start.line then d.stop.line - 1 else d.stop.line

/-- Diagnostics touching buffer line `l`, most severe first. -/
def diagsOnLine (s : State) (l : Nat) : Array Diag :=
  let ds := s.diagnostics.filter fun d => d.start.line ≤ l && l ≤ d.lastLine
  let rank : Severity → Nat := fun | .error => 0 | .warning => 1 | .info => 2
  ds.qsort fun a b => rank a.severity < rank b.severity

/--
Keep stale diagnostics aligned while the engine catches up. An edit moved the
cursor from `o` to `n`, changed the line count by `delta` (at most one line is
removed per edit: Backspace/Delete join two lines), and, when `delta = 0`,
changed the length of line `o.line` by `lenDelta`. Positions after the edit
point move with their text.
-/
def mapPos (o n : Pos) (delta lenDelta : Int) (p : Pos) : Pos :=
  let add (x : Nat) (d : Int) : Nat := (Int.ofNat x + d).toNat
  if delta > 0 then
    -- text inserted at `o`; the rest of `o`'s line now ends up on `n.line`
    if p.line == o.line && p.col ≥ o.col then ⟨n.line, p.col - o.col + n.col⟩
    else if p.line > o.line then { p with line := add p.line delta }
    else p
  else if delta < 0 then
    -- line `j` was joined onto the end of line `n.line` (at column `n.col`)
    let j := if n.line < o.line then o.line else o.line + 1
    if p.line == j then ⟨n.line, n.col + p.col - (if j == o.line then o.col else 0)⟩
    else if p.line > j then { p with line := add p.line delta }
    else p
  else if p.line != o.line || lenDelta == 0 then p
  else if lenDelta > 0 then
    if p.col ≥ o.col then { p with col := add p.col lenDelta } else p
  else
    if p.col ≥ n.col + lenDelta.natAbs then { p with col := add p.col lenDelta } else p

/-- `ds` with every position moved by `mapPos` for one edit (see there); unchanged when the edit
changed neither the line count nor the line's length. -/
def shiftDiags (ds : Array Diag) (o n : Pos) (delta lenDelta : Int) : Array Diag :=
  if delta == 0 && lenDelta == 0 then ds else
  let mv := mapPos o n delta lenDelta
  ds.map fun d => { d with start := mv d.start, stop := mv d.stop }

end State

end Ideil.UI
