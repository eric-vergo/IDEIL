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
dialogs, web tabs); `Shell`, the loop's state around the pure `State`; `TermConn`, the terminal panel's
running shell. Also the small helpers on `Shell`: the zoom's pane widths (`zoomPanes`), the
double-click interval and `pushEvent`.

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
  /-- Called after a tick's keys were processed if the buffer text changed. -/
  onDocChanged : State → IO Unit := fun _ => pure ()
  /-- Called after a successful save. Returns updates to merge (e.g. a pending
  check label). -/
  onSaved : State → IO (Array EngineUpdate) := fun _ => pure #[]
  /-- Ctrl-R. -/
  onRestart : State → IO Unit := fun _ => pure ()
  /-- Ctrl-B: start `lake build` (WP-05). Output arrives through `poll`. -/
  onBuild : State → IO Unit := fun _ => pure ()
  /-- Round 4 B1: a blueprint operation (`Cmd.blueprint`): `vbp build` into the build slot,
  `vbp build --serve`, stop the server, cancel the running build. State comes back through
  `poll` (`EngineUpdate.build` / `.blueprint`). -/
  onBlueprint : State → BlueprintOp → IO Unit := fun _ _ => pure ()
  /-- The active document changed (multi-document, WP-C). -/
  onDocSwitched : State → IO Unit := fun _ => pure ()
  /-- Called once on quit, in the `finally` after the terminal was restored.
  May block briefly (engine shutdown). -/
  onQuit : IO Unit := pure ()

/-- Effects the two shells implement differently (terminal: OSC sequences and the
crash-recovery shim; GUI: the window system). Defaults do nothing. -/
structure Platform where
  setClipboard : String → IO Unit := fun _ => pure ()
  getClipboard : IO (Option String) := pure none
  setTitle : String → IO Unit := fun _ => pure ()
  /-- TUI only: crash-recovery copy of a dirty buffer (`"" ""` clears it), written by the
  signal handler. Both shells also write the file themselves (`Shell.recoverDue`). -/
  setRecovery : (path text : String) → IO Unit := fun _ _ => pure ()
  /-- GUI only (WP2-P8): reload the font at `px` points; the new grid `(cols, rows)`, `none`
  when the platform has no font (the terminal). -/
  setFontSize : (px : Nat) → IO (Option (Nat × Nat)) := fun _ => pure none
  /-- WP4-W1: a native Open Folder / Open File dialog starting in the directory; `.unsupported`
  (the default, the terminal): the reducer shows the path prompt instead. -/
  pickPath : PickKind → System.FilePath → IO PickResult := fun _ _ => pure .unsupported
  /-- Round 5 B8: web tab `id`: `back` / `forward` / `reload` / `front` (`AppJob.webTabGo`); the
  terminal has none. -/
  webTabGo : Option (Nat → String → IO Unit) := none
  /-- Round 5 B9: run a script in a web tab's page (id, tag, script); none in the terminal. -/
  webTabEval : Option (Nat → String → String → IO Unit) := none

/-- WP3-T3: the terminal panel's running shell (`State.term.id` names it). -/
structure TermConn where
  id : Nat
  pty : Ideil.Rt.Pty
  /-- F-1 (QA6-121): last `Pty.busy` sent to the reducer. -/
  busy : Bool := false

/-- Loop state shared by the terminal and the GUI shell. -/
structure Shell where
  st : State
  /-- Last frame presented; `none` forces a full repaint. -/
  prev : Option Screen := none
  /-- A `.docChanged` was seen this tick. -/
  changed : Bool := false
  quit : Bool := false
  /-- Last press: (ms, col, row, clicks), for double/triple clicks. -/
  lastClick : Option (Nat × Nat × Nat × Nat) := none
  /-- Something may have changed on screen since the last frame. -/
  needFrame : Bool := true
  /-- F-2 (GUI): until when (ms) idle waits are short (16 ms) after the last frame drawn. -/
  activeUntil : Nat := 0
  /-- Round 5 F-3 (QA8-318, GUI): when the last input event arrived and the last frame was drawn
  (ms): frames that only follow background work (the engine's progress) come at most every
  `bgFrameMs`. -/
  inputAt : Nat := 0
  frameAt : Nat := 0
  /-- F-2 (GUI, QA6-206): when Alt-` (the grave dead key) was last pressed (ms). -/
  deadGraveAt : Option Nat := none
  /-- When `Hooks.poll` last ran (ms). -/
  lastPoll : Nat := 0
  /-- P6: running `Cmd.io` jobs; each answers with one event, fed back by `tickOnce`. -/
  jobs : Array (Task (Except IO.Error Event)) := #[]
  /-- P6: record opened files in the recent list (the real shells; off in the stub tests). -/
  recentOn : Bool := false
  /-- WP2-P8: write the recovery copies at this time (ms), `recoveryMs` after the last dirty
  edit; `none` when nothing is pending. -/
  recoverDue : Option Nat := none
  recoveryMs : Nat := 2000
  /-- WP2-P8: recovery files this shell wrote and has not removed yet. -/
  recoverWritten : Array System.FilePath := #[]
  /-- WP2-P8, GUI: font size in points (`Platform.setFontSize`), window title shown, pointer
  shape code shown. -/
  fontPx : Nat := 12  -- round 5 V1: Menlo 12 (`IdeilGui.Backend.editorFontPt`)
  shownTitle : String := ""
  /-- F (QA6-112), GUI: the window appearance last set (`some true`: light). -/
  shownLight : Option Bool := none
  pointerShape : Nat := 0
  /-- F1a (QA5-01), GUI: the cell of the last pointer motion delivered to the reducer. -/
  lastMotion : Option (Nat × Nat) := none
  /-- F1a (QA5-15), GUI: pane widths at a reference font size, `(px, sidebar, info)`, and the
  widths zoom last set, so zooming back and forth does not drift by rounding. -/
  zoomBase : Option ((Nat × Nat × Nat) × (Nat × Nat)) := none
  /-- WP3-T1, terminal shell: descriptors that end the stdin wait early when readable (T3: the
  pty master), so their output is drained without waiting for the 100 ms read timeout. -/
  wakeFds : Array Ideil.Rt.IO.Fd := #[]
  /-- WP3-T3: the terminal panel's shell, while it runs. -/
  term? : Option TermConn := none
  /-- F (QA6-502): when the active tab was last compared with the disk (ms), and which tab
  (index, path) that was. -/
  diskCheckAt : Nat := 0
  diskCheckFor : Nat × String := (0, "")
  /-- Round 5 B8 (GUI): what the native web views were last told (`IdeilGui.WebSync`). -/
  webSync : WebSync := {}
  /-- Round 5 V2 (GUI): the palette last given to the backend (`IdeilGui.Palette.ofTheme`). -/
  shownPalette : Array UInt32 := #[]

/-- `w` columns at `fromPx` points, in columns at `toPx` (same pixel width, rounded). -/
def scaleCols (w fromPx toPx : Nat) : Nat := (2 * w * fromPx + toPx) / (2 * max toPx 1)

/-- QA5-15: the side panes keep their pixel width across a zoom from `sh.fontPx` to `px`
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

end Ideil.UI
