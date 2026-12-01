/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.Pty
import Ideil.UI.State.Cmd
import Ideil.UI.State.Record

/-!
# Shell types

The types the two shells (the terminal's `run`, the GUI's `IdeilGui.Loop`) share: `Hooks`, the
engine integration's extension points (`Ideil.UI.EngineBridge` implements them); `Platform`, the
effects the two shells implement differently (clipboard, title, crash recovery, font size, file
dialogs, web tabs); `Shell`, the loop's state around the pure `State`; `TermConn`, the
terminal panel's running shell. Also the small helpers on `Shell`: the zoom's pane widths
(`zoomPanes`), the double-click interval and `pushEvent`.

The bottom of the `App` modules: it needs none of the others.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-- Extension points for the engine integration (see `Ideil.UI.EngineBridge`).
None of them may block: long work goes to background tasks. -/
structure Hooks where
  /-- Called once with the freshly loaded state, before the first frame. -/
  onOpen : State → IO Unit := fun _ => pure ()
  /-- Called once per tick (about every 100 ms) with the current state (so the
  bridge can see cursor moves). Return engine updates to merge into the state. -/
  poll : State → IO (Array EngineUpdate) := fun _ => pure #[]
  /-- Called on every tick, after `poll` (when it ran), with the current state: the goals at
  the cursor are asked for and their answer shown between the polls. Cheap; returns updates
  to merge into the state. -/
  pollGoals : State → IO (Array EngineUpdate) := fun _ => pure #[]
  /-- Called on every tick, after `pollGoals`, with the current state: a workspace symbol query
  starts in the tick of its key and its answer is shown in the first tick after it came. Cheap;
  returns updates to merge into the state. -/
  pollSymbols : State → IO (Array EngineUpdate) := fun _ => pure #[]
  /-- Called after a tick's keys were processed if the buffer text changed. -/
  onDocChanged : State → IO Unit := fun _ => pure ()
  /-- Called after a successful save. Returns updates to merge (e.g. a pending
  check label). -/
  onSaved : State → IO (Array EngineUpdate) := fun _ => pure #[]
  /-- Ctrl-R: restart the engine (`Cmd.restartEngine`). -/
  onRestart : State → IO Unit := fun _ => pure ()
  /-- Start `lake build`. Output arrives through `poll`. -/
  onBuild : State → IO Unit := fun _ => pure ()
  /-- A blueprint operation (`Cmd.blueprint`): `vbp build` into the build slot,
  `vbp build --serve`, stop the server, cancel the running build. State comes back through
  `poll` (`EngineUpdate.build` / `.blueprint`). -/
  onBlueprint : State → BlueprintOp → IO Unit := fun _ _ => pure ()
  /-- The active document changed (a tab switch, close or open; `Cmd.docSwitched`). -/
  onDocSwitched : State → IO Unit := fun _ => pure ()
  /-- Called once on quit, in the `finally` after the terminal was restored.
  May block briefly (engine shutdown). -/
  onQuit : IO Unit := pure ()

/-- Effects the two shells implement differently (terminal: OSC sequences and the
crash-recovery shim; GUI: the window system). Defaults do nothing. -/
structure Platform where
  /-- Put text on the system clipboard (the terminal: OSC 52). -/
  setClipboard : String → IO Unit := fun _ => pure ()
  /-- The system clipboard (`none` where it cannot be read, as in the terminal). -/
  getClipboard : IO (Option String) := pure none
  /-- Set the window or terminal title. -/
  setTitle : String → IO Unit := fun _ => pure ()
  /-- TUI only: crash-recovery copy of a dirty buffer (`"" ""` clears it), written by the
  signal handler. Both shells also write the file themselves (`Shell.recoverDue`). -/
  setRecovery : (path text : String) → IO Unit := fun _ _ => pure ()
  /-- The platform has that signal handler (`setRecovery` keeps the text): the terminal. Without
  it the shell never serializes the buffer for it. -/
  keepsCrashText : Bool := false
  /-- GUI only: reload the font at `px` points; the new grid `(cols, rows)`, `none`
  when the platform has no font (the terminal). -/
  setFontSize : (px : Nat) → IO (Option (Nat × Nat)) := fun _ => pure none
  /-- A native Open Folder / Open File dialog starting in the directory; `.unsupported`
  (the default, the terminal): the reducer shows the path prompt instead. -/
  pickPath : PickKind → System.FilePath → IO PickResult := fun _ _ => pure .unsupported
  /-- Web tab `id`: `back` / `forward` / `reload` / `front` (`AppJob.webTabGo`); the
  terminal has none. -/
  webTabGo : Option (Nat → String → IO Unit) := none
  /-- Run a script in a web tab's page (id, tag, script); none in the terminal. -/
  webTabEval : Option (Nat → String → String → IO Unit) := none

/-- The terminal panel's running shell (`State.term.id` names it). -/
structure TermConn where
  /-- The shell's id (`AppJob.spawnShell`); a job for another id is ignored. -/
  id : Nat
  /-- Its pty. -/
  pty : Ideil.Rt.Pty
  /-- Last `Pty.busy` sent to the reducer (a command runs in the shell, so quitting asks). -/
  busy : Bool := false

/-- Loop state shared by the terminal and the GUI shell. -/
structure Shell where
  /-- The editor state. -/
  st : State
  /-- Last frame presented; `none` forces a full repaint. -/
  prev : Option Screen := none
  /-- A `.docChanged` was seen this tick. -/
  changed : Bool := false
  /-- `Cmd.quit` ran: the loop ends. -/
  quit : Bool := false
  /-- Last press: (ms, col, row, clicks), for double/triple clicks. -/
  lastClick : Option (Nat × Nat × Nat × Nat) := none
  /-- Something may have changed on screen since the last frame. -/
  needFrame : Bool := true
  /-- GUI: until when (ms) idle waits are short (16 ms) after the last frame drawn. -/
  activeUntil : Nat := 0
  /-- GUI: when the last input event arrived (ms): frames that only follow background work (the
  engine's progress) come at most every `bgFrameMs` after the last frame. -/
  inputAt : Nat := 0
  /-- GUI: when the last frame was drawn (ms). -/
  frameAt : Nat := 0
  /-- GUI: the goals an engine answer brought changed what the infoview shows, or a workspace
  symbol search answered: the next frame is drawn at once, as for input, not paced as background
  work. -/
  answerFrame : Bool := false
  /-- GUI: the last frame left work that only a drawn frame finishes (a formula's mask filled in the
  background is stored by the frame that draws it, `IdeilGui.fillMasks`): the next frame is drawn
  even when its screen equals the one shown (`IdeilGui.sameShown`). -/
  framePending : Bool := false
  /-- GUI: when Alt-` (the grave dead key) was last pressed (ms). -/
  deadGraveAt : Option Nat := none
  /-- When `Hooks.poll` last ran (ms). -/
  lastPoll : Nat := 0
  /-- Running `Cmd.io` jobs; each answers with one event, fed back by `tickOnce`. -/
  jobs : Array (Task (Except IO.Error Event)) := #[]
  /-- Record opened files in the recent list (the real shells; off in the stub tests). -/
  recentOn : Bool := false
  /-- Write the recovery copies at this time (ms), `recoveryMs` after the last change of an
  unsaved buffer, at most `recoveryMaxMs` after the first one not copied yet; `none` when nothing
  is pending. -/
  recoverDue : Option Nat := none
  /-- How long after the last change of an unsaved buffer its copy is written (ms). -/
  recoveryMs : Nat := 1000
  /-- The longest a change waits for its copy while changes keep coming (ms). -/
  recoveryMaxMs : Nat := 3000
  /-- When the first change not copied yet came (ms). -/
  recoverSince : Option Nat := none
  /-- Recovery files this shell wrote (or restored) and has not removed yet. -/
  recoverWritten : Array System.FilePath := #[]
  /-- What each copy of `recoverWritten` was last written from (`Files.WantedCopy.sig`): a copy
  is written again only when that changed. -/
  recoverSigs : Array (System.FilePath × UInt64) := #[]
  /-- The unsaved buffers as of the last tick (`Files.unsavedKey`): a change (a tab saved, closed,
  reverted, the scratchpad's input edited) schedules the copies. -/
  recoverKey : UInt64 := 0
  /-- TUI: a large tab's text for the crash handler being serialized in a task
  (`Loop.handCrashText`), with the recovery path it is for. -/
  crashText : Option (Task (Except IO.Error String) × String) := none
  /-- TUI: the crash handler's text is older than the tab's (an edit came while `crashText` ran);
  the next is serialized once that one is handed over. -/
  crashTextStale : Bool := false
  /-- The quit came from a signal (`Loop.signalQuit`): the recovery copies stay. -/
  sigQuit : Bool := false
  /-- What the message line already said about recovery copies that could not be written
  (`Files.noteCopyResults`): `""` for the recovery folder, else a tab's name (each said once; the
  folder's again after a write succeeded). -/
  copyWarned : Array String := #[]
  /-- GUI: the editor font size in points (`Platform.setFontSize`); 12 is Menlo 12, the
  backend's default (`IdeilGui.Backend.editorFontPt`). -/
  fontPx : Nat := 12
  /-- GUI: the window title shown. -/
  shownTitle : String := ""
  /-- GUI: the window appearance last set (`some true`: light). -/
  shownLight : Option Bool := none
  /-- GUI: the pointer shape code shown. -/
  pointerShape : Nat := 0
  /-- GUI: the cell of the last pointer motion delivered to the reducer. -/
  lastMotion : Option (Nat × Nat) := none
  /-- GUI: pane widths at a reference font size, `(px, sidebar, info)`, and the
  widths zoom last set, so zooming back and forth does not drift by rounding. -/
  zoomBase : Option ((Nat × Nat × Nat) × (Nat × Nat)) := none
  /-- Terminal shell: descriptors that end the stdin wait early when readable (the terminal
  panel's pty master), so their output is drained without waiting for the 100 ms read
  timeout. -/
  wakeFds : Array Ideil.Rt.IO.Fd := #[]
  /-- The terminal panel's shell, while it runs. -/
  term? : Option TermConn := none
  /-- When the open tabs were last compared with the disk (ms). -/
  diskCheckAt : Nat := 0
  /-- Every open tab is compared with the disk this often (ms): `RunDisk.pollMs`. -/
  diskPollMs : Nat := 2000
  /-- Which tab (index, path) was last compared with the disk. -/
  diskCheckFor : Nat × String := (0, "")
  /-- GUI: what the native web views were last told (`IdeilGui.WebSync`). -/
  webSync : WebSync := {}
  /-- GUI: the palette last given to the backend (`IdeilGui.Palette.ofTheme`). -/
  shownPalette : Array UInt32 := #[]

/-- `w` columns at `fromPx` points, in columns at `toPx` (same pixel width, rounded). -/
def scaleCols (w fromPx toPx : Nat) : Nat := (2 * w * fromPx + toPx) / (2 * max toPx 1)

/-- The side panes keep their pixel width across a zoom from `sh.fontPx` to `px`
(fewer columns when the font grows), clamped like a user drag; the resize that follows
lays everything out again. Scaled from `zoomBase` while the widths are still the ones zoom
set, so zooming in and back out returns the same widths. -/
def zoomPanes (sh : Shell) (px : Nat) : Shell :=
  let p := sh.st.prefs
  let (bpx, bsw, biw) := match sh.zoomBase with
    | some (base, (lsw, liw)) => if lsw == p.sidebarWidth && liw == p.infoWidth then base
      else (sh.fontPx, p.sidebarWidth, p.infoWidth)
    | none => (sh.fontPx, p.sidebarWidth, p.infoWidth)
  let sw := max Layout.minSidebarWidth (scaleCols bsw bpx px)
  let iw := max Layout.minInfoWidth (scaleCols biw bpx px)
  { sh with st := { sh.st with prefs := { p with sidebarWidth := sw, infoWidth := iw } },
            zoomBase := some ((bpx, bsw, biw), (sw, iw)) }

/-- Clicks within this many ms on the same cell count as a double/triple click. -/
def multiClickMs : Nat := 350

/-- An answer for the reducer, delivered by the next `drainJobs`. -/
def pushEvent (sh : Shell) (e : Event) : Shell :=
  let t : Task (Except IO.Error Event) := .pure (.ok e)
  { sh with jobs := sh.jobs.push t }

/-- Answers a running job hands on before it ends (a search's batches), delivered by the next
`drainJobs` ahead of the job's own answer. -/
initialize streamed : IO.Ref (Array Event) ← IO.mkRef #[]

/-- Hand on `e` from a running job's thread (`streamed`). -/
def pushStreamed (e : Event) : IO Unit := streamed.modify (·.push e)

/-- How many times the loop has collected the jobs' answers (`drainJobs`, once per iteration). -/
initialize drains : IO.Ref Nat ← IO.mkRef 0

/-- Hand on `e` (`pushStreamed`) and wait until the loop has collected it and drawn the frame
after it: two more `drainJobs` (the second starts the iteration after the one whose frame shows
`e`), at most `maxMs`. A search's first hit uses it, so the hit is on screen before the search goes
on. -/
def pushStreamedShown (e : Event) (maxMs : Nat := 100) : IO Unit := do
  let g ← drains.get
  pushStreamed e
  let t0 ← IO.monoMsNow
  repeat
    if (← drains.get) ≥ g + 2 || (← IO.monoMsNow) ≥ t0 + maxMs then break
    IO.sleep 1

end Ideil.UI
