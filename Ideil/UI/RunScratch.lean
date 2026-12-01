/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunCore
import Ideil.UI.RunTerminal
import Ideil.UI.Panel

/-!
# Scratchpad: reducer

`Lean: Scratchpad` (`Command.scratchpad`; the palette, the Blueprint menu) shows the panel's
Scratchpad tab (`PanelTab.scratch`, body drawn by `ScratchState.draw`) and gives it the focus;
chosen again while it has the keys, it hides the panel (as the terminal's toggle does). While
the tab has the focus (`scratchCaptures`) the keys edit the input line (`scratchKey`, hooked in
`Update.dispatchKey` after the terminal's `termKey`, with the terminal's pass-through set plus
every other Ctrl chord the input does not use, so Ctrl-R still restarts the engine):

* Enter / `[Run]` (`Command.scratchRun`): the input becomes a `›` row and a `NavKind.scratch`
  request (tag 10); the bridge answers `EngineUpdate.scratch (id, diags)` →
  `RunNav.handleAnswer` → `State.scratchAnswer` → `✓` / `✗` rows (`ScratchState.answer`);
* Up / Down browse the history, Ctrl-L / `[Clear]` clears the rows, Esc gives the keys back to
  the editor, PgUp / PgDn and the wheel scroll the rows (with pixel chrome the wheel by points,
  `ScratchState.scrollByHund`; PgUp / PgDn by whole rows);
* `[History]` (`Command.scratchHistory`) opens a quick pick of the past commands, newest first;
  a row (`Command.scratchFill t`) fills the input; a click on an output row runs its command
  again; a click on the input row focuses the panel.

The engine must hold the active file: with no engine (`IDEIL_ENGINE=off`) or a tab without one
(read-only, not Lean) the run is refused with a message; the external engine runs the commands
through lean-beam's `runAt` and, on a server without Beam, answers what it needs. The engine's own
answers for a file still elaborating (`scratchNotReadyMsg`) or a runaway `#eval`
(`scratchTimeoutMsg`: the task keeps running; the supervised worker's stuck rule or Ctrl-R end
it) arrive as `✗` rows.

History: `~/.config/ideil/scratch` (`Ideil/Project/ScratchFile.lean`; `IDEIL_SCRATCH_HISTORY=
path|off`), read once when the tab first opens (`AppJob.loadScratchHistory`) and written after
every run (`AppJob.saveScratchHistory`), last 200 commands.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunScratch

/-- The refusal with the engine off (`IDEIL_ENGINE=off`). -/
def engineOffMsg : String :=
    "The engine is off: the scratchpad needs the embedded or supervised engine"
/-- The refusal on a tab without an engine (read-only, not Lean). -/
def needsLeanTabMsg : String :=
    "The scratchpad evaluates in the active Lean file: open a writable .lean tab first"
/-- The message of a Run with an empty input. -/
def emptyMsg : String := "Type a command first (#eval 2 + 2, #check Nat.add_comm)"
/-- The message of `[History]` with no past commands. -/
def noHistoryMsg : String := "No scratchpad history yet"
/-- The history pick's title. -/
def historyTitle : String := "Scratchpad history (Enter fills the input, Esc closes)"
/-- The message of `[Clear]` / Ctrl-L. -/
def clearedMsg : String := "Scratchpad cleared"
/-- The answer to Enter on code a page put into the input (`ScratchState.fromPage`). -/
def pageEnterMsg : String :=
  "This code came from a page: press Run in the Scratchpad to run it (or edit it first)"

/-- Body rows of the panel the scratchpad gets (under the header and its button row). -/
def bodyRect (s : State) : Rect :=
  ScratchState.bodyRect (layout s).panel (Panel.buttonRows .scratch)

end RunScratch

namespace State

/-- The Scratchpad tab is on screen. -/
def scratchVisible (s : State) : Bool :=
  s.build.visible && s.panel.tab == .scratch && (layout s).panel.h > 1

/-- Keys go to the scratchpad's input. -/
def scratchCaptures (s : State) : Bool :=
  s.mode == .normal && s.overlay.isNone && s.focus == .panel && s.scratchVisible

/-- Why a run is refused (`none`: the engine holds the active Lean file). `label`: the status
bar's engine label speaks for the active tab (not just after a switch of group, before the
bridge's next poll). -/
def scratchBlocked? (s : State) (label : Bool := true) : Option String :=
  -- a tab without an engine (TOML, Markdown, read-only…) shows `engine: -`
  -- although the project's worker may be alive: the hint is to switch tabs, not "engine off"
  if s.readOnly || s.cur.kind != .text || !s.cur.lang.hasEngine || s.doc.loadError.isSome then
    some RunScratch.needsLeanTabMsg
  else if label && s.engineLabel.startsWith "engine:" then some RunScratch.engineOffMsg
  else none

/-- Show the Scratchpad tab without moving the focus; the history file is read the first time. -/
def showScratchPanel (s : State) : State × Array Cmd :=
  let s := { s with build := { s.build with visible := true },
                    panel := { s.panel with tab := .scratch, scratchUsed := true } }
  let load : Array Cmd := if s.scratch.on && !s.scratch.loaded then
    #[.io .loadScratchHistory] else #[]
  if (layout s).panel.h ≤ 1 then (s.withMessage s.panelTooSmallMsg, load) else (s, load)

/-- Show the Scratchpad tab and give it the focus; the history file is read the first time. -/
def showScratch (s : State) : State × Array Cmd :=
  let (s, load) := s.showScratchPanel
  if (layout s).panel.h ≤ 1 then (s, load) else ({ s with focus := .panel }, load)

/-- `Lean: Scratchpad`: show and focus the tab; hide the panel when it already has the keys. -/
def toggleScratch (s : State) : State × Array Cmd :=
  if s.scratchCaptures then
    ({ s with build := { s.build with visible := false } }.normalizeFocus, #[])
  else s.showScratch

/-- The history file write after a run (none while the file is off). -/
def scratchSave (s : State) : Array Cmd :=
  if s.scratch.on then #[.io (.saveScratchHistory s.scratch.history)] else #[]

/-- Enter / `[Run]`: the input becomes a request for the engine. With two groups and a web tab
active (a book's code beside a Lean file), the other group's file is the one it runs in, and that
group gets the focus. -/
def scratchRun (s : State) : State × Array Cmd :=
  let (s, c0, switched) :=
    if s.isSplit && s.cur.kind.isWeb then
      let (s, c) := s.focusGroup (1 - s.activeGroup); (s, c, true)
    else (s, #[], false)
  let (s, cs) := s.showScratch
  let cs := c0 ++ cs
  let cmd := s.scratch.input.trimAscii.toString
  if cmd.isEmpty then (s.withMessage RunScratch.emptyMsg, cs) else
  match s.scratchBlocked? (label := !switched) with
  | some msg => (s.withMessage msg, cs)
  | none =>
    let id := s.navNextId
    let s := { s with scratch := s.scratch.submit id, navNextId := id + 1, message := "",
                      navReq? := some
                        { id, kind := .scratch cmd, pos := s.buf.cur, path := s.doc.path } }
    (s, cs ++ s.scratchSave)

/-- The engine's answer (`NavAnswer.scratch`; a stale id is dropped by `ScratchState.answer`). -/
def scratchAnswer (s : State) (id : Nat) (diags : Array Diag) : State × Array Cmd :=
  ({ s with scratch := s.scratch.answer id diags }, #[])

/-- `[Clear]` / Ctrl-L. -/
def scratchClear (s : State) : State × Array Cmd :=
  let (s, cs) := s.showScratch
  ({ s with scratch := s.scratch.clear, message := RunScratch.clearedMsg }, cs)

/-- `[History]`: a quick pick of the past commands, newest first; a row fills the input. -/
def scratchHistoryPick (s : State) : State × Array Cmd :=
  let (s, cs) := s.showScratch
  if s.scratch.history.isEmpty then (s.withMessage RunScratch.noHistoryMsg, cs) else
  let items : Array PickItem := s.scratch.history.reverse.map fun c =>
    { label := c, action := .command (.scratchFill c) }
  let q := ({ mode := .symbols, symbols := items, gui := s.isGui,
              titleOverride? := some RunScratch.historyTitle } : QuickPickState).refresh
  ({ s with overlay := some (.quickPick q), hover? := none, completion? := none, chord? := none },
    cs)

/-- The history pick's accept: `t` in the input, the cursor at its end. -/
def scratchFill (s : State) (t : String) : State × Array Cmd :=
  let (s, cs) := s.showScratch
  ({ s with scratch := s.scratch.setInput t, message := "" }, cs)

/-- A page's `lean:scratch/` link (already allowed: `WebSource.allows`): code `t` in the input,
shown from its start (`ScratchState.setPageInput`), the Scratchpad tab shown; the focus stays where
it is and nothing runs. -/
def scratchFillFromPage (s : State) (t : String) : State × Array Cmd :=
  let (s, cs) := s.showScratchPanel
  ({ s with scratch := s.scratch.setPageInput t }, cs)

/-- Keys while the scratchpad has the focus (`none`: the pass-through set, and keys the input
does not use, which act as usual). Enter does not run code a page put there (`fromPage`). -/
def scratchKey (s : State) (k : Key) (m : Mods) : Option (State × Array Cmd) :=
  if !s.scratchCaptures || s.termPassThrough k m then none else
  let st := s.scratch
  -- an edit makes a page's code the user's
  let put (st' : ScratchState) : Option (State × Array Cmd) :=
    some ({ s with scratch := st.edited st' }, #[])
  let body := (RunScratch.bodyRect s).h - 1
  match k with
  | .char c => if m.ctrl || m.alt then none else put (st.insert c)
  | .enter => some (if st.fromPage then s.say RunScratch.pageEnterMsg else s.scratchRun)
  | .backspace => put (if m.alt || m.ctrl then st.deleteWordLeft else st.backspace)
  | .delete => put st.delete
  | .left => put st.left
  | .right => put st.right
  | .home => put st.home
  | .endKey => put st.end
  | .up => put st.histUp
  | .down => put st.histDown
  | .pageUp => put (st.scrollBy 3 body)
  | .pageDown => put (st.scrollBy (-3) body)
  | .esc => some ({ s with focus := .editor }, #[])
  | .ctrl 'l' => some s.scratchClear
  | .ctrl 'a' => put st.home
  | .ctrl 'e' => put st.end
  | .ctrl 'u' => put (st.setInput "")
  | .ctrl 'w' => put st.deleteWordLeft
  | .ctrl 'v' => some (s, #[.requestPaste])
  -- the platform clipboard (`Cmd.requestPaste`) or a bracketed paste: one command line
  | .paste t =>
    put
      (t.toList.foldl
        (fun (st : ScratchState) c => st.insert
          (if c == '\n' || c == '\r' || c == '\t' then ' ' else c)) st)
  | .tab => some (s, #[])
  | _ => none

/-- A click on an output row: its command runs again. -/
def scratchRerun (s : State) (i : Nat) : State × Array Cmd :=
  match s.scratch.commandAt i with
  | some c => { s with scratch := s.scratch.setInput c }.scratchRun
  | none => ({ s with focus := .panel }, #[])

/-- Mouse in the scratchpad's body (the button row is `RunChrome.mouse`'s): the wheel scrolls the
rows, a left press on the input row focuses the panel, on an output row runs its command again. -/
def scratchMouse (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  if s.mode != .normal || s.overlay.isSome || !s.scratchVisible then none else
  let b := RunScratch.bodyRect s
  if !b.contains m.col m.row then none else
  let body := b.h - 1
  match m.kind with
  | .wheelUp | .wheelDown =>
    -- `scroll` counts rows up from the newest; with pixel chrome by points over rows of the cell
    -- height (as the build output, VS Code's Output view), in the terminal by rows
    if s.pxGeom.isSome then
      let (d, s) := s.wheelRows .scratch m Wheel.unitsPerPt
      some ({ s with scratch := s.scratch.scrollByHund (-d * 100) body s.rowHund }, #[])
    else
    let (d, s) := s.wheelRows .scratch m s.wheelUnit
    some ({ s with scratch := s.scratch.scrollBy (-d) body }, #[])
  | .press =>
    if m.button != .left then none else
    -- the drawn row (the window's last row shown in part over the input line: `Mouse.nextRow`)
    match s.scratch.rowAt (layout s).panel (Panel.buttonRows .scratch) m.row m.nextRow with
    | some none => some ({ s with focus := .panel }, #[])
    | some (some i) =>
      if m.clicks ≤ 1 then some (s.scratchRerun i) else some ({ s with focus := .panel }, #[])
    | none => some ({ s with focus := .panel }, #[])
  | _ => none

/-- The GUI pointer: a hand over an output row that has a command, and over the input line. -/
def scratchClickable (s : State) (col row : Nat) : Bool :=
  s.scratchVisible && (RunScratch.bodyRect s).contains col row &&
  match s.scratch.rowAt (layout s).panel (Panel.buttonRows .scratch) row with
  | some none => true
  | some (some i) => (s.scratch.commandAt i).isSome
  | none => false

/-- Shell answers: the history file read / written. -/
def scratchMsg (s : State) (msg : AppMsg) : Option (State × Array Cmd) :=
  match msg with
  | .scratchHistoryLoaded lines => some ({ s with scratch := s.scratch.mergeHistory lines }, #[])
  | .scratchHistorySaved ok =>
    some (if ok then s else s.withMessage "Could not write the scratchpad history file", #[])
  | _ => none

end State

namespace RunScratch

/-- The scratchpad's commands (Lean: Scratchpad, Run, Clear, History, the history pick's fill);
`none` for the rest. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .scratchpad => some s.toggleScratch
  | .scratchRun => some s.scratchRun
  | .scratchClear => some s.scratchClear
  | .scratchHistory => some s.scratchHistoryPick
  | .scratchFill t => some (s.scratchFill t)
  | .paste => if s.scratchCaptures then some (s, #[.requestPaste]) else none
  | _ => none

end RunScratch

end Ideil.UI
