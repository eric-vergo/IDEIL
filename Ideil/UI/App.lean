import Ideil.UI.Update
import Ideil.UI.View
import Ideil.Term.Raw
import Ideil.Term.Ansi
import Ideil.Rt.IO
import Ideil.Rt.Pty
import Ideil.Project.Tree
import Ideil.Project.ThemeFile
import Ideil.Project.Config
import Ideil.Project.ScratchFile  -- round 4 B6
import Ideil.Project.Session
import Ideil.Project.Search
import Ideil.Project.Serve  -- round 5 B8
import Ideil.Project.Docs  -- D1
import Ideil.Project.BlueprintAnchors  -- round 5 B8
import Ideil.Project.Viewer  -- round 5 B8
import Ideil.Project.BlueprintCache  -- round 5 B9
import Ideil.Project.Git
import Ideil.Project.Document

/-!
# Main loop

The IO shell around the pure reducer: raw mode + alt screen, read events,
`update`, render, diff, write. Each stdin read returns within 100 ms
(`VTIME=1`), which is the tick: the window size and `Hooks.poll` are checked
once per tick. The terminal is restored in a `finally`.

The command dispatch (`runCmds`), the event feed (`applyEvents`), the per-tick
engine work (`afterTick`) and the loop (`runWith`) are shared with the GUI shell
(`IdeilGui.Loop`); what differs between the two is a `Platform`.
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

private def termSize : IO (Nat × Nat) := do
  let (c, r) ← Raw.winSize
  let c := if c == 0 then 80 else c.toNat
  let r := if r == 0 then 24 else r.toNat
  return (c, r)

/-- Where a dirty buffer is written if IDEiL dies from a signal (QA1-01/03). -/
def recoveryPath (p : System.FilePath) : System.FilePath := p.toString ++ ".ideil-recover"

/-- The bytes a save would write. -/
def diskText (s : State) : String :=
  Document.fromLf s.doc.crlf (Document.serialize s.buf s.doc.finalNewline)

/-- Round 4 C3: an image file's header (`Image.probe?` over its first `Image.probeBytes`) and its
size on disk; `(none, 0)` when it cannot be read. `Ideil.Rt.IO` only. -/
def probeImage (path : System.FilePath) : IO (Option ImageInfo × Nat) := do
  try
    let size := (← Ideil.Rt.IO.stat path).size
    let head ← Ideil.Rt.IO.withFd (Ideil.Rt.IO.Fd.openRead path) fun f => do
      let mut acc := ByteArray.empty
      for _ in [0:64] do
        if acc.size ≥ Image.probeBytes then break
        let chunk ← f.readSome (Image.probeBytes - acc.size)
        if chunk.isEmpty then break
        acc := acc ++ chunk
      return acc
    return ((Image.probe? head).map fun (w, h, format) => { w, h, format, bytes := size }, size)
  catch _ => return (none, 0)

/-- Round 4 C2: open `url` with the system's handler (`/usr/bin/open` on macOS, `xdg-open`
elsewhere) through `Ideil.Rt.IO`; the child is reaped by a task. -/
def openUrl (url : String) : IO Unit := do
  try
    -- round 4 B1 (tests): `IDEIL_OPEN_URL=<program>` receives the URL instead of the system opener
    let cmd ← match ← IO.getEnv "IDEIL_OPEN_URL" with
      | some c => if c.isEmpty then pure (if System.Platform.isOSX then "/usr/bin/open" else "xdg-open") else pure c
      | none => pure (if System.Platform.isOSX then "/usr/bin/open" else "xdg-open")
    let c ← Ideil.Rt.IO.spawn { cmd, args := #[url], stdout := .null, stderr := .null }
    discard <| IO.asTask (do discard <| c.wait)
  catch _ => pure ()

/-- Message shown on open: load error, leftover recovery copy, then `extra`. -/
def openMessage (doc : Document) (extra : String) : IO String := do
  let mut parts : Array String := #[]
  if let some e := doc.loadError then
    parts := parts.push s!"Cannot open {doc.displayName}: {e}. Empty buffer; saving is disabled"
  let rp := recoveryPath doc.path
  if ← rp.pathExists then
    parts := parts.push s!"Recovery copy from a crash: {rp.fileName.getD rp.toString} (compare, then delete it)"
  unless extra.isEmpty do parts := parts.push extra
  return "; ".intercalate parts.toList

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

/-- The bytes a save of tab `d` would write. -/
def docDiskText (d : EditorDoc) : String :=
  Document.fromLf d.doc.crlf (Document.serialize d.buf d.doc.finalNewline)

/-- WP2-P8: remove the recovery files this shell wrote whose tab is clean now (`all`: every
one, on quit). -/
def clearRecovery (sh : Shell) (all : Bool := false) : IO Shell := do
  if sh.recoverWritten.isEmpty then return sh
  let mut keep := #[]
  for p in sh.recoverWritten do
    let dirty := sh.st.allDocs.any fun d => d.doc.dirty && recoveryPath d.doc.path == p  -- round 4 C4
    if dirty && !all then keep := keep.push p
    else try Ideil.Rt.IO.remove p catch _ => pure ()
  return { sh with recoverWritten := keep }

/-- WP2-P8: when due, write `<file>.ideil-recover` for every dirty tab with a path (both
shells; covers SIGKILL, which the terminal's signal handler cannot), and drop the ones of
tabs that are clean again. -/
def syncRecovery (sh : Shell) (now : Nat) : IO Shell := do
  let some due := sh.recoverDue | return sh
  if now < due then return sh
  let mut sh := { sh with recoverDue := none }
  if (← IO.getEnv "IDEIL_RECOVERY") == some "off" then return sh
  for d in sh.st.allDocs do  -- round 4 C4: both editor groups
    -- F1a (QA5-02): never for a read-only tab (library sources under `.lake/`, outside the root)
    unless d.doc.dirty && !d.readOnly && !d.untitled && !d.doc.path.toString.isEmpty && d.doc.loadError.isNone do continue
    let p := recoveryPath d.doc.path
    try
      Ideil.Rt.IO.writeFile p (docDiskText d)
      unless sh.recoverWritten.contains p do sh := { sh with recoverWritten := sh.recoverWritten.push p }
    catch _ => pure ()
  clearRecovery sh

/-! ## WP3-T3: the terminal panel's shell -/

/-- Variables the child must not inherit (the host terminal's identity, the test knobs). -/
def termEnvDropped (k : String) : Bool :=
  k == "TERM_PROGRAM" || k == "TERM_PROGRAM_VERSION" || k == "TERM_SESSION_ID" ||
    k.startsWith "IDEIL_SHELL" || k == "TERM" || k == "COLORTERM" || k == "IDEIL"

/-- The shell's environment: ours minus `termEnvDropped`, plus `TERM=xterm-256color`,
`COLORTERM=truecolor`, `IDEIL=1`. -/
def termEnv (env : Array (String × String)) : Array (String × String) :=
  env.filter (!termEnvDropped ·.1) ++ #[("TERM", "xterm-256color"), ("COLORTERM", "truecolor"), ("IDEIL", "1")]

/-- Program and arguments: `IDEIL_SHELL`, else `SHELL`, else `/bin/zsh`; `IDEIL_SHELL_ARGS`
split on spaces when set (empty: none), else a login shell (`-l`). -/
def termCommand : IO (String × Array String) := do
  let prog := match ← Ideil.Rt.IO.getEnv "IDEIL_SHELL" with
    | some p => if p.isEmpty then none else some p
    | none => none
  let prog ← match prog with
    | some p => pure p
    | none => pure (((← Ideil.Rt.IO.getEnv "SHELL").filter (!·.isEmpty)).getD "/bin/zsh")
  let args := match ← Ideil.Rt.IO.getEnv "IDEIL_SHELL_ARGS" with
    | some a => ((a.splitOn " ").filter (!·.isEmpty)).toArray
    | none => #["-l"]
  return (prog, args)

/-- Start the shell on a `cols × rows` pty in `cwd` (synchronously: a fork and an exec). -/
def spawnTermPty (cwd : System.FilePath) (cols rows : Nat) : IO Ideil.Rt.Pty := do
  let (prog, args) ← termCommand
  let some exe ← Ideil.Rt.Pty.resolveProgram prog | throw (IO.userError s!"{prog}: not found")
  let cwd : System.FilePath ← if cwd.toString.isEmpty then pure cwd
    else if (← cwd.isDir) then pure cwd else pure ""
  Ideil.Rt.Pty.spawn exe args (termEnv (← Ideil.Rt.IO.environ)) cwd cols rows

/-- Close the running shell (SIGHUP, 100 ms grace, SIGKILL); its id and exit status. -/
def closeTerminal (sh : Shell) : IO (Shell × Option (Nat × UInt32)) := do
  let some tc := sh.term? | return (sh, none)
  let code ← try tc.pty.close 100 catch _ => pure 1
  return ({ sh with term? := none, wakeFds := #[] }, some (tc.id, code))

/-- An answer for the reducer, delivered by the next `drainJobs`. -/
private def pushEvent (sh : Shell) (e : Event) : Shell :=
  let t : Task (Except IO.Error Event) := .pure (.ok e)
  { sh with jobs := sh.jobs.push t }

/-- One tick of the shell's pty (both shells, from `tickOnce`): flush queued input, then read
as one `ptyOutput`; end of stream closes it (`ptyExited`). F-1 (QA6-108): the macOS pty holds
about 1 KB, so a fixed four reads per tick capped output at ~50 KB/s; now the tick keeps reading
while output flows (waiting up to 1 ms for the writer to refill the buffer), for at most
`termReadMs` (8 ms) or 4 MB. -/
def drainTerminal (sh : Shell) (termReadMs : Nat := 8) : IO (Shell × Array Event) := do
  let some tc := sh.term? | return (sh, #[])
  let mut out := ByteArray.empty
  let mut ended := false
  try
    if (← tc.pty.pending) > 0 then tc.pty.flush
    let t0 ← IO.monoMsNow
    repeat
      if out.size ≥ 4 * 1024 * 1024 || (← IO.monoMsNow) ≥ t0 + termReadMs then break
      match ← tc.pty.readAvailable 65536 with
      | some b =>
        if !b.isEmpty then out := out ++ b
        else
          if out.isEmpty then break
          unless ← tc.pty.waitReadable 1 do break
      | none => ended := true; break
  catch _ => ended := true
  let mut evs : Array Event := #[]
  if !out.isEmpty then evs := evs.push (.app (.ptyOutput tc.id ⟨out⟩))
  let mut sh := sh
  -- F-1 (QA6-121): whether a command runs (the quit prompt asks then)
  if !ended then
    let b ← try tc.pty.busy catch _ => pure false
    if b != tc.busy then
      evs := evs.push (.app (.ptyBusy tc.id b))
      sh := { sh with term? := some { tc with busy := b } }
  if ended then
    let (sh', r) ← closeTerminal sh
    sh := sh'
    if let some (id, code) := r then evs := evs.push (.app (.ptyExited id code))
  return (sh, evs)

/-- F (QA6-502): compare the open tabs (`all`) or the active one with their files on disk
(`RunDisk.decide`): reload unmodified tabs whose file changed, show the notice once for a
modified one; `force` reloads the active tab even when modified (Revert File). A reloaded
active tab is sent to the engine at once (so an audit that follows sees the new text). -/
def checkDisk (hooks : Hooks) (sh : Shell) (all force : Bool) : IO Shell := do
  let mut st := sh.st
  let mut changedActive := false
  let mut notices : Array String := #[]
  let mut reloaded : Array String := #[]
  -- round 4 C4: with `all` the other editor group's tabs too (a second pass on the swapped state)
  for pass in [0:(if all && st.isSplit then 2 else 1)] do
   if pass == 1 then st := st.swapped
   for i in [0:st.docs.size] do
    unless all || i == st.active do continue
    let d := st.docs[i]!
    let now ← try Document.mtimeOf d.doc.path catch _ => pure none
    match RunDisk.decide d now (force && i == st.active && pass == 0) with
    | .keep => pure ()
    | .notice =>
      notices := notices.push (RunDisk.noticeText d)
      st := { st with docs := st.docs.set! i { d with diskNoticed := now } }
    | .reload =>
      try
        let (doc, buf) ← Document.load d.doc.path
        if doc.loadError.isNone then
          st := { st with docs := st.docs.set! i (RunDisk.reloadDoc d doc buf) }
          reloaded := reloaded.push d.tabName
          if i == st.active && pass == 0 then changedActive := true
      catch _ => pure ()
   if pass == 1 then st := st.swapped
  if !reloaded.isEmpty then
    st := { (st.setGit fun g => { g with want := true }) with
      message := s!"Reloaded from disk: {", ".intercalate reloaded.toList}" }
  if let some n := notices.back? then st := st.withMessage n
  let now ← IO.monoMsNow
  let sh := { sh with st, needFrame := sh.needFrame || !reloaded.isEmpty || !notices.isEmpty,
                      diskCheckAt := now, diskCheckFor := (st.active, st.doc.path.toString) }
  if changedActive then hooks.onDocChanged sh.st
  return sh

/-- F-2 (QA7-201): the predicate "tab `d` shows `path`": the normalised spellings agree, or
their real paths do (`/tmp/x` and `/private/tmp/x`; a symlinked folder). The real paths are
computed once here (IO), so the reducer's predicate stays pure. -/
def sameOpenFile (cwd : System.FilePath) (st : State) (path : System.FilePath) : IO (EditorDoc → Bool) := do
  let abs := Path.absOf path cwd
  let realOr (p : System.FilePath) : IO System.FilePath := try IO.FS.realPath p catch _ => pure p
  let rp ← realOr abs
  let mut aliases : Array System.FilePath := #[]
  for d in st.allDocs do
    let a := Path.absOf d.doc.path cwd
    if a != abs && (← realOr a) == rp then aliases := aliases.push d.doc.path
  return fun d => Path.absOf d.doc.path cwd == abs || aliases.contains d.doc.path

/-- Run one command, except `requestPaste` (see `runCmds`). -/
private def runCmd (hooks : Hooks) (pf : Platform) (sh : Shell) (cmd : Cmd) : IO Shell := do
  let mut sh := sh
  match cmd with
  | .save =>
    try
      match ← sh.st.doc.save sh.st.buf (force := sh.st.overwriteArmed) with
      | .saved doc =>
        sh := { sh with st := sh.st.markSaved doc }
        pf.setRecovery "" ""
        sh ← clearRecovery sh
        for u in ← hooks.onSaved sh.st do
          sh := { sh with st := sh.st.applyEngineUpdate u }
        -- F-3 (QA7-305): the Close Tab dialog's `[Save]` closes the tab once saved
        let (st, cs) := sh.st.closeAfterSaved
        sh := { sh with st }
        if cs.contains .docSwitched then hooks.onDocSwitched sh.st
      | .changedOnDisk =>
        -- M1: `[Overwrite] [Revert] [Cancel]`
        let st := ({ sh.st with message := State.changedOnDiskMessage sh.st }.setOverwriteArmed true)
        sh := { sh with st := st.openDialog (State.overwriteDialog sh.st.cur.tabName) }
    catch e =>
      sh := { sh with st := { sh.st with message := s!"Save failed: {e}" } }
  | .saveAll =>
    -- every dirty, writable tab, with `.save`'s mtime policy (a file changed on disk is skipped)
    let st := sh.st
    let mut failed : Array String := #[]
    let mut saved := 0
    -- round 4 C4: the other editor group's tabs too (its group first, then the focused one)
    let mut other? := st.other?
    if let some g := st.other? then
      let mut odocs := g.docs
      for i in [0:odocs.size] do
        let d := odocs[i]!
        unless d.doc.dirty && !d.readOnly do continue
        if d.untitled then
          failed := failed.push s!"{d.tabName} (untitled: Save names it)"
          continue
        try
          match ← d.doc.save d.buf with
          | .saved doc => odocs := odocs.set! i { d with doc, overwriteArmed := false }; saved := saved + 1
          | .changedOnDisk => failed := failed.push s!"{d.tabName} (changed on disk)"
        catch e => failed := failed.push s!"{d.tabName} ({e})"
      other? := some { g with docs := odocs }
    let mut docs := st.docs
    for i in [0:docs.size] do
      let d := docs[i]!
      unless d.doc.dirty && !d.readOnly do continue
      if d.untitled then  -- F (QA6-507): Save asks for its path
        failed := failed.push s!"{d.tabName} (untitled: Save names it)"
        continue
      try
        match ← d.doc.save d.buf with
        | .saved doc => docs := docs.set! i { d with doc, overwriteArmed := false }; saved := saved + 1
        | .changedOnDisk => failed := failed.push s!"{d.tabName} (changed on disk)"
      catch e => failed := failed.push s!"{d.tabName} ({e})"
    let message := if failed.isEmpty then s!"Saved {saved} file{if saved == 1 then "" else "s"}"
      else s!"Not saved: {", ".intercalate failed.toList}"
    sh := { sh with st := { st with docs, message, other? } }
    sh ← clearRecovery sh
    if st.dirty && !sh.st.dirty then
      pf.setRecovery "" ""
      for u in ← hooks.onSaved sh.st do
        sh := { sh with st := sh.st.applyEngineUpdate u }
  | .openFile path readOnly goto =>
    let st := sh.st
    let before := st.title
    -- P6: the tree and quick open pass absolute paths; tabs may hold relative ones
    let cwd ← IO.currentDir
    -- F-4 (QA6-418): opening a file (no `goto`: not a jump, which recorded already) is a
    -- place in the back history
    -- F-2 (QA7-201): a tab may hold the same file under another spelling (`/tmp` vs
    -- `/private/tmp`, a symlinked folder): compare real paths when the normalised ones differ
    let same ← sameOpenFile cwd st path
    -- round 4 C4: a file open in the other editor group focuses that group
    let st := (st.toGroupWith same).1
    let st ← match st.docs.findIdx? same with
      | some i => pure (st.switchTab i (record := goto.isNone)).1
      | none => do
        -- round 4 C3: an image opens as an image tab (header probe, no text load)
        if Image.isImagePath path then
          let (info?, bytes) ← probeImage path
          let st0 := if goto.isNone && info?.isSome then st.recordNav else st
          let st := (st0.openImageDoc path info? bytes (Document.relativeName cwd path)).1
          let recent ← if info?.isSome && sh.recentOn then
            Ideil.Project.Tree.addRecent st.recent (Path.absOf path cwd) else pure st.recent
          pure { st with recent }
        else
        let (doc, buf) ← Document.load path
        let extra ← openMessage doc ""
        let st0 := if goto.isNone && !State.isBinaryLoad doc then st.recordNav else st
        let st := st0.openDoc ({ buf, doc, readOnly } : EditorDoc).withLang  -- round 4 C1
        let recent ← if sh.recentOn && doc.loadError.isNone then
            Ideil.Project.Tree.addRecent st.recent (Path.absOf path cwd) else pure st.recent
        let st := { st with recent }
        -- F1b (QA4-01): a binary file got no tab; keep `openDoc`'s message
        -- round 4 C3: an SVG is text here; no preview
        let extra := if path.toString.toLower.endsWith ".svg" && doc.loadError.isNone then
          (if extra.isEmpty then "SVG preview is not supported" else s!"{extra}; SVG preview is not supported") else extra
        pure (if extra.isEmpty || State.isBinaryLoad doc then st else st.withMessage extra)
    let st := match goto with
      | some p => (st.setBuf (st.buf.setCursor p)).setAnchor none
      | none => st
    let st := st.takeSessionScroll (Path.absOf path cwd).toString  -- round 4 W2: a restored tab's scroll
    let st := st.takeSessionGroup (Path.absOf path cwd).toString  -- F-3 (QA8-317): its editor group
    -- F-3 (QA8-313): opened by a single press on its Explorer row: the focus stays in the tree
    let st := if st.treeFocusFor == some (Path.absOf path cwd) then { st with focus := .sidebar, treeFocusFor := none }
      else { st with treeFocusFor := none }
    let st := st.ensureVisible
    sh := { sh with st, needFrame := true }
    hooks.onDocSwitched sh.st
    if sh.st.title != before then pf.setTitle sh.st.title
  | .docSwitched => hooks.onDocSwitched sh.st
  | .checkDisk all force => sh ← checkDisk hooks sh all force
  | .openUrl url => openUrl url  -- round 4 C2: a Markdown preview's http(s)/mailto link
  | .quit =>  -- round 5 B8: the terminal's viewer window and the site server go with the editor
    Ideil.Project.Viewer.stop
    Ideil.Project.Serve.stopAll
    sh := { sh with quit := true }
  | .redraw => sh := { sh with prev := none }
  | .docChanged => sh := { sh with changed := true }
  | .restartEngine => hooks.onRestart sh.st
  | .build => hooks.onBuild sh.st
  | .blueprint op => hooks.onBlueprint sh.st op  -- round 4 B1
  | .setClipboard t => pf.setClipboard t
  | .setTitle t => pf.setTitle t
  | .requestPaste => pure ()
  -- P6: directory listings and the workspace scan run as tasks; `tickOnce` feeds the answers
  | .io (.listDir p) =>
    let t ← IO.asTask do
      return Event.app (.dirLoaded p (← Ideil.Project.Tree.listEntries p))
    sh := { sh with jobs := sh.jobs.push t }
  | .io (.scanWorkspace root) =>
    let t ← IO.asTask (prio := .dedicated) do
      return Event.app (.treeScanned (← Ideil.Project.Tree.walk root (rules := ← Ideil.Project.Tree.quickOpenRules root)))  -- F-3 (QA8-306)
    sh := { sh with jobs := sh.jobs.push t }
  -- WP2-P8: zoom; the answer is a resize on the next frame plus `.fontChanged`
  | .io (.setFontSize px) =>
    if let some (c, r) ← pf.setFontSize px then
      let t : Task (Except IO.Error Event) := .pure (.ok (Event.app (.fontChanged c r)))
      sh := { zoomPanes sh px with fontPx := px, prev := none, needFrame := true, jobs := sh.jobs.push t }
  -- F1b: "File: Restore from Recovery Copy"
  | .io (.readRecovery p) =>
    let rp := recoveryPath p
    let text ← if ← rp.pathExists then (try some <$> Ideil.Rt.IO.readFile rp catch _ => pure none) else pure none
    let t : Task (Except IO.Error Event) := .pure (.ok (Event.app (.recoveryLoaded p text)))
    sh := { sh with jobs := sh.jobs.push t }
  -- WP3-U10a: write the theme file
  | .io (.saveTheme sp) =>
    let t ← IO.asTask do
      let (ok, f) ← Ideil.Project.ThemeFile.save sp  -- F-4 (QA6-407): the path written
      return Event.app (.themeSaved ok f)
    sh := { sh with jobs := sh.jobs.push t }
  -- D1: Help: Documentation: the manual's site served under its own key (beside a blueprint)
  | .io .serveDocs =>
    let ev ← match ← Ideil.Project.Docs.locate with
      | .error why => pure (Event.app (.docsServed none why.message))
      | .ok dir =>
        try
          let srv ← Ideil.Project.Serve.start dir Ideil.Project.Serve.docsKey
          pure (Event.app (.docsServed (some srv.url) ""))
        catch e => pure (Event.app (.docsServed none s!"Could not serve the documentation: {e}"))
    sh := pushEvent sh ev
  -- F-12 (QA8-110): View ▸ Custom Theme reads the theme file again
  | .io .readThemeFile =>
    let t ← IO.asTask do
      match ← Ideil.Project.ThemeFile.path with
      | none => return Event.app (.themeRead none "")
      | some f => return Event.app (.themeRead (← Ideil.Project.ThemeFile.read? f) f.toString)
    sh := { sh with jobs := sh.jobs.push t }
  -- WP3-U10b: the theme editor's Save (the default file even with IDEIL_THEME=off)
  | .io (.saveThemeHome sp) =>
    let t ← IO.asTask do
      let (ok, f) ← Ideil.Project.ThemeFile.saveHome sp
      return Event.app (.themeSaved ok f)
    sh := { sh with jobs := sh.jobs.push t }
  -- WP3-U9: the UI config, written at once (small; the save before a quit must land)
  | .io (.saveConfig c) =>
    let (ok, f) ← Ideil.Project.Config.save c  -- F-4 (QA6-407): the path in use
    sh := pushEvent sh (.app (.configSaved ok f))
  -- WP3-T3: the terminal panel's shell
  | .io (.spawnShell id cwd cols rows) =>
    let (sh', old) ← closeTerminal sh
    sh := sh'
    if let some (oid, _) := old then
      if oid != id then sh := pushEvent sh (.app (.ptyExited oid 0))
    match ← (spawnTermPty cwd cols rows).toBaseIO with
    | .ok pty =>
      sh := pushEvent { sh with term? := some { id, pty }, wakeFds := #[pty.master] } (.app (.ptySpawned id true ""))
    | .error e => sh := pushEvent sh (.app (.ptySpawned id false (toString e)))
  | .io (.ptyInput id b) =>
    if let some tc := sh.term? then
      if tc.id == id then try tc.pty.write b.data catch _ => pure ()
  | .io (.ptyResize id cols rows) =>
    if let some tc := sh.term? then
      if tc.id == id then
        try
          let pty ← tc.pty.resize cols rows
          sh := { sh with term? := some { tc with pty } }
        catch _ => pure ()
  | .io (.ptyKill id) =>
    if (sh.term?.map (·.id)) == some id then
      let (sh', r) ← closeTerminal sh
      sh := sh'
      if let some (i, code) := r then sh := pushEvent sh (.app (.ptyExited i code))
  -- WP3-U5: find / replace in files on a job thread; a newer search stops the older one
  | .io (.searchFiles id root q) =>
    Ideil.Project.Search.latest.set id
    let t ← IO.asTask (prio := .dedicated) do
      let live : IO Bool := return (← Ideil.Project.Search.latest.get) == id
      let (hits, cut) ← Ideil.Project.Search.searchFiles root q (live := live)
      return Event.app (.searchDone id hits cut)
    sh := { sh with jobs := sh.jobs.push t }
  | .io (.countMentions root name excl msg) =>  -- F (QA6-503)
    let t ← IO.asTask (prio := .dedicated) do
      return Event.app (.mentions msg name (← Ideil.Project.Search.filesMentioning root name excl))
    sh := { sh with jobs := sh.jobs.push t }
  | .io (.replaceInFiles id edits r q) =>
    let t ← IO.asTask (prio := .dedicated) do
      let (files, hits) ← Ideil.Project.Search.replaceOnDisk edits r q
      return Event.app (.replacedOnDisk id files hits)
    sh := { sh with jobs := sh.jobs.push t }
  -- WP3-U6: git on job threads (5 s timeout each)
  | .io (.gitStatus id root) =>
    let t ← IO.asTask (prio := .dedicated) do
      let r ← Ideil.Project.Git.status root
      let ans : GitAnswer := match r with
        | some (branch, entries) => { ok := true, branch, entries }
        | none => {}
      return Event.app (.gitStatus id { ans with missing := ← Ideil.Project.Git.missing.get })
    sh := { sh with jobs := sh.jobs.push t }
  | .io (.gitDiff id root p) =>
    let t ← IO.asTask (prio := .dedicated) do
      return Event.app (.gitDiff id p ((← Ideil.Project.Git.diffU0 root p).getD #[]))
    sh := { sh with jobs := sh.jobs.push t }
  | .io (.gitShow root p) =>
    let t ← IO.asTask (prio := .dedicated) do
      return Event.app (.gitShown p (← Ideil.Project.Git.«show» root p))
    sh := { sh with jobs := sh.jobs.push t }
  | .io (.gitRun root args what) =>
    let t ← IO.asTask (prio := .dedicated) do
      let (code, out) := (← Ideil.Project.Git.run root args).getD (1, "git did not answer")
      return Event.app (.gitDone what code out)
    sh := { sh with jobs := sh.jobs.push t }
  -- WP3-U7: a file's text for "Compare: Active File with…"
  | .io (.readFile p) =>
    let t ← IO.asTask (prio := .dedicated) do
      let text? ← try pure (some (← Ideil.Rt.IO.readFile p)) catch _ => pure none
      return Event.app (.fileRead p text?)
    sh := { sh with jobs := sh.jobs.push t }
  -- round 4 B5: the sorry scan (a job thread; `.lake` skipped by `Tree.walk`)
  | .io (.scanSorries root) =>
    let t ← IO.asTask (prio := .dedicated) do
      let hits ← try Ideil.Project.Search.sorryHits root catch _ => pure #[]
      return Event.app (.sorriesScanned root hits)
    sh := { sh with jobs := sh.jobs.push t }
  -- round 4 B2: a jump's declaration
  | .io (.findDecl root name) =>
    let t ← IO.asTask (prio := .dedicated) do
      let loc? ← try Ideil.Project.Search.findDecl root name catch _ => pure none
      return Event.app (.declFound name loc?)
    sh := { sh with jobs := sh.jobs.push t }
  -- WP4-W1: the native dialog (synchronous: the window is modal meanwhile), recent projects
  | .io (.pickPath kind dir) =>
    let r ← try pf.pickPath kind dir catch _ => pure .unsupported
    sh := { sh with prev := none, needFrame := true }
    -- round 4 W2: a file picked with no folder open (a Finder launch) makes its project (or its
    -- folder) the workspace first, so its session is restored; the file then opens active
    if let (.file, .picked p) := (kind, r) then
      if sh.st.tree.root.toString.isEmpty then
        let abs := Path.absOf p (← IO.currentDir)
        let root ← Ideil.Project.Tree.rootOfDir (abs.parent.getD "/")
        sh := pushEvent sh (.app (.pathPicked .folder (.picked root)))
    sh := pushEvent sh (.app (.pathPicked kind r))
  -- F-1 (QA7-103/113): a typed folder must exist; a file with no folder open brings its project
  | .io (.checkPath kind p) =>
    match kind with
    | .folder =>
      let ok ← try p.isDir catch _ => pure false
      sh := pushEvent sh (.app (if ok then .openPaths #[(p, true)] else .pathMissing p))
    | .file =>
      let root ← Ideil.Project.Tree.rootOfDir (p.parent.getD "/")
      sh := pushEvent sh (.app (.openPaths #[(root, true), (p, false)]))
  | .io (.recordProject _) =>
    -- the reducer already put `root` first in `recentProjects`; this writes the list
    let ok ← try Ideil.Project.Tree.writeProjects sh.st.recentProjects; pure true catch _ => pure false
    sh := pushEvent sh (.app (.projectRecorded ok))
  -- round 4 M2: the Explorer's file operations (`RunTreeOps`), through `Ideil.Rt.IO`, as tasks
  | .io (.createFile p) =>
    let t ← IO.asTask do
      let r ← try
          if ← Ideil.Rt.IO.fileExists p then pure (false, "it exists already")
          else do Ideil.Rt.IO.writeFile p ""; pure (true, "")
        catch e => pure (false, toString e)
      return Event.app (.pathCreated p false r.1 r.2)
    sh := { sh with jobs := sh.jobs.push t }
  | .io (.createDir p) =>
    let t ← IO.asTask do
      let r ← try
          if ← Ideil.Rt.IO.fileExists p then pure (false, "it exists already")
          else do Ideil.Rt.IO.mkdir p; pure (true, "")
        catch e => pure (false, toString e)
      return Event.app (.pathCreated p true r.1 r.2)
    sh := { sh with jobs := sh.jobs.push t }
  | .io (.renamePath src dst) =>
    let t ← IO.asTask do
      let r ← try
          if ← Ideil.Rt.IO.fileExists dst then pure (false, s!"{dst.fileName.getD dst.toString} exists already")
          else do Ideil.Rt.IO.rename src dst; pure (true, "")
        catch e => pure (false, toString e)
      return Event.app (.pathRenamed src dst r.1 r.2)
    sh := { sh with jobs := sh.jobs.push t }
  | .io (.deletePath p) =>
    let t ← IO.asTask do
      -- F-3 (QA8-319): to the Trash (`Project.moveToTrash`)
      let r ← try (if ← Ideil.Project.Tree.moveToTrash p then pure (true, "trash") else pure (true, "")) catch e => pure (false, toString e)
      return Event.app (.pathDeleted p r.1 r.2)
    sh := { sh with jobs := sh.jobs.push t }
  | .io (.saveRecent files) => Ideil.Project.Tree.writeRecent files
  | .io (.saveProjects dirs) => Ideil.Project.Tree.writeProjects dirs
  -- the other jobs' handlers arrive with the features that need them (rename)

  -- Round 4 W3: the palette's recently used commands, written at once (tiny; before a quit)
  | .io (.saveCommandMru keys) =>
    sh := pushEvent sh (.app (.commandMruSaved (← Ideil.Project.Config.saveCommands keys)))
  -- round 4 B6: the scratchpad history (tiny; synchronous)
  | .io (.saveScratchHistory lines) =>
    sh := pushEvent sh (.app (.scratchHistorySaved (← Ideil.Project.ScratchFile.save lines)))
  | .io .loadScratchHistory =>
    sh := pushEvent sh (.app (.scratchHistoryLoaded (← Ideil.Project.ScratchFile.load)))
  -- round 4 W2: session files (synchronous: small, and the save before a quit must land)
  | .io (.loadSession root) =>
    let (sess?, n) ← try Ideil.Project.Session.loadPruned root catch _ => pure (none, 0)
    let why ← Ideil.Project.Session.takeIgnored  -- F-1 (QA7-106)
    unless why.isEmpty do sh := pushEvent sh (.app (.sessionIgnored why))
    sh := pushEvent sh (.app (.sessionLoaded root sess? n))
  | .io (.saveSession sess) =>
    let (ok, f) ← Ideil.Project.Session.save sess
    sh := pushEvent sh (.app (.sessionSaved ok f))
  -- B8 begin (round 5: web tabs, the site server, Reveal in Blueprint, the terminal's viewer)
  | .io (.webTabGo id verb) => if let some go := pf.webTabGo then go id verb
  | .io (.serveSite dir) =>
    let ev ← try
        -- D1: keyed by the project root's realpath, beside the manual's server (`serveDocs`)
        let key ← Ideil.Project.Session.canonical sh.st.bpRoot.toString
        let srv ← Ideil.Project.Serve.start dir key
        pure (Event.app (.siteServed dir (some srv.url) ""))
      catch e => pure (Event.app (.siteServed dir none s!"{e}"))
    sh := pushEvent sh ev
  | .io (.findNode root dir name) =>
    let t ← IO.asTask (prio := .dedicated) do
      let r ← try Ideil.Project.BlueprintAnchors.findNode root dir name catch _ => pure none
      return Event.app (.revealFound name r)
    sh := { sh with jobs := sh.jobs.push t }
  | .io (.findReadyPage dir) =>  -- round 5 B7: Blueprint: Ready to Prove
    let t ← IO.asTask (prio := .dedicated) do
      let r ← try Ideil.Project.BlueprintAnchors.readyPage dir catch _ => pure none
      return Event.app (.readyPageFound r)
    sh := { sh with jobs := sh.jobs.push t }
  | .io (.viewerOpen url) =>
    if (← IO.getEnv "IDEIL_VIEWER") == some "off" then  -- F-12 (QA8-105): name the real reason
      sh := pushEvent sh (.app (.webEvent "viewerOff" 0 url))
    else if (← Ideil.Project.Viewer.available) && (← Ideil.Project.Viewer.launch url) then
      sh := pushEvent sh (.app (.webEvent "viewerOpened" 0 url))
    else sh := pushEvent sh (.app (.webEvent "unsupported" 0 url))
  | .io .viewerNext =>
    let t ← IO.asTask (prio := .dedicated) do
      match ← Ideil.Project.Viewer.next with
      | some l =>
        match l.splitOn "\t" with
        | k :: i :: rest => return Event.app (.webEvent ("viewer-" ++ k) (i.toNat?.getD 1) ("\t".intercalate rest))
        | _ => return Event.app (.webEvent "viewer-other" 1 l)
      | none => return Event.app (.webEvent "viewerEnded" 0 "")
    sh := { sh with jobs := sh.jobs.push t }
  | .io .stopSite => Ideil.Project.Serve.stop (← Ideil.Project.Session.canonical sh.st.bpRoot.toString)
  | .io (.pageDecls id dir rel page) =>  -- round 6 F-2: the web toolbar's Lean
    let t ← IO.asTask (prio := .dedicated) do
      let ds ← try Ideil.Project.BlueprintAnchors.pageDecls (dir / rel) catch _ => pure #[]
      return Event.app (.webDecls id page ds)
    sh := { sh with jobs := sh.jobs.push t }
  | .io (.findSource root rel line) =>
    let t ← IO.asTask (prio := .dedicated) do
      let p? ← try Ideil.Project.BlueprintAnchors.resolveSource root rel catch _ => pure none
      return Event.app (.declFound rel (p?.map (·, line - min line 1)))
    sh := { sh with jobs := sh.jobs.push t }
  -- B8 end
  -- B9 begin (round 5: blueprint freshness)
  | .io (.blueprintCheck root why) =>
    let t ← IO.asTask (prio := .dedicated) do
      let v ← try
          match ← Ideil.Project.find? root with
          | none => pure (.failed "not in a Lake project")
          | some ws =>
            match ← ws.blueprint? with
            | none => pure (.failed "no Verso blueprint")
            | some info => Ideil.Project.BlueprintCache.check ws info (← Ideil.Project.BlueprintCache.generatorFlags ws)
        catch e => pure (BlueprintVerdict.failed s!"{e}")
      return Event.app (.blueprintChecked why v)
    sh := { sh with jobs := sh.jobs.push t }
  | .io (.webTabEval id tag js) => if let some ev := pf.webTabEval then ev id tag js
  -- B9 end
  | .io _ => pure ()
  return sh

/-- Run the reducer's commands in order; stops at `.quit`. `requestPaste` reads the
platform clipboard and feeds it back through `update` as a bracketed paste. -/
def runCmds (hooks : Hooks) (pf : Platform) (sh : Shell) (cmds : Array Cmd) : IO Shell := do
  let mut sh := sh
  for cmd in cmds do
    if sh.quit then break
    match cmd with
    | .requestPaste =>
      -- the platform clipboard, else the internal one (the terminal cannot read its clipboard)
      let t? := match ← pf.getClipboard with
        | some t => some t
        | none => if sh.st.clipboard.isEmpty then none else some sh.st.clipboard
      if let some t := t? then
        let (st, cs) := update sh.st (.key (.paste t))
        sh := { sh with st }
        for c in cs do
          unless sh.quit do sh ← runCmd hooks pf sh c
    | c => sh ← runCmd hooks pf sh c
  return sh

/-- Fill in `Mouse.clicks` for a press from the previous press's time and cell. -/
def stampClicks (sh : Shell) (now : Nat) (m : Mouse) : Shell × Mouse :=
  if m.kind != .press then (sh, m) else
  let n := match sh.lastClick with
    | some (t, c, r, k) =>
      if now ≤ t + multiClickMs && c == m.col && r == m.row && k < 3 then k + 1 else 1
    | none => 1
  ({ sh with lastClick := some (now, m.col, m.row, n) }, { m with clicks := n })

/-- Feed one tick's events through the reducer and run their commands: a `.tick` with the
shell clock first, then `evs`. Stops at quit (`sh.quit`). -/
def applyEvents (hooks : Hooks) (pf : Platform) (sh : Shell) (evs : Array Event) : IO Shell := do
  let now ← IO.monoMsNow
  let mut sh := sh
  for e in #[Event.tick now] ++ evs do
    let e ← match e with
      | .mouse m =>
        let (sh', m') := stampClicks sh now m
        sh := sh'
        pure (Event.mouse m')
      | e => pure e
    match e with
    | .tick _ => pure ()
    | .resize .. => sh := { sh with prev := none, needFrame := true }
    | _ => sh := { sh with needFrame := true }
    let (st, cmds) := update sh.st e
    -- round 4 C2: a Markdown preview re-renders on the tick its debounce ends
    if e matches .tick _ && sh.st.allDocs.any (·.md.dueAt.isSome) then sh := { sh with needFrame := true }
    sh ← runCmds hooks pf { sh with st } cmds
    if sh.quit then break
    -- F (QA6-502): the window came back to the front: every tab is compared with the disk
    if e matches .focus true then sh ← checkDisk hooks sh true false
  return sh

/-- After a tick's events: tell the engine about an edit (and refresh the crash-recovery
copy), then poll the hooks, at most every `pollMs` (0 = every tick). -/
def afterTick (hooks : Hooks) (pf : Platform) (sh : Shell) (pollMs : Nat := 0) : IO Shell := do
  let mut sh := sh
  if sh.changed then
    hooks.onDocChanged sh.st
    -- what the crash handler writes if the process dies before the next save
    -- (`IDEIL_RECOVERY=off`: the test harness, which kills apps on repo fixtures)
    if sh.st.dirty && (← IO.getEnv "IDEIL_RECOVERY") != some "off" then
      unless sh.st.readOnly || sh.st.cur.untitled do pf.setRecovery (recoveryPath sh.st.doc.path).toString (diskText sh.st)
      -- WP2-P8: and the shell's own copy, `recoveryMs` after the last dirty edit
      sh := { sh with recoverDue := some ((← IO.monoMsNow) + sh.recoveryMs) }
    sh := { sh with changed := false }
  let now ← IO.monoMsNow
  sh ← syncRecovery sh now
  -- F (QA6-502): the active tab changed, or `RunDisk.pollMs` passed: compare it with the disk
  if sh.diskCheckFor != (sh.st.active, sh.st.doc.path.toString) || now ≥ sh.diskCheckAt + RunDisk.pollMs then
    sh ← checkDisk hooks sh false false
  if pollMs == 0 || now ≥ sh.lastPoll + pollMs then
    sh := { sh with lastPoll := now }
    for u in ← hooks.poll sh.st do
      sh := { sh with st := sh.st.applyEngineUpdate u, needFrame := true }
  return sh

/-- P6: the answers of the finished `Cmd.io` jobs (the shared loop's inbox). -/
def drainJobs (sh : Shell) : IO (Shell × Array Event) := do
  if sh.jobs.isEmpty then return (sh, #[])
  let mut done : Array Event := #[]
  let mut rest := #[]
  for t in sh.jobs do
    if ← IO.hasFinished t then
      match t.get with
      | .ok e => done := done.push e
      | .error _ => pure ()
    else rest := rest.push t
  return ({ sh with jobs := rest }, done)

/-- One iteration of a shell: read, `applyEvents` (input, then finished jobs), `afterTick`,
present. `none` on quit. -/
def tickOnce (hooks : Hooks) (pf : Platform) (readInput : Shell → IO (Array Event))
    (present : Shell → IO Shell) (pollMs : Nat) (sh : Shell) : IO (Option Shell) := do
  let evs ← readInput sh
  let (sh, done) ← drainJobs sh
  let (sh, termEvs) ← drainTerminal sh  -- WP3-T3: shell output, after the jobs' answers
  let sh ← applyEvents hooks pf sh (evs ++ done ++ termEvs)
  if sh.quit then
    -- WP3-T3: the shell ends with the app (SIGHUP, then SIGKILL after 100 ms)
    discard <| closeTerminal sh
    -- WP2-P8: a clean quit leaves no recovery copy behind (the user chose to quit)
    discard <| clearRecovery sh (all := true)
    return none
  let sh ← afterTick hooks pf sh pollMs
  -- P3: lex the visible rows, bracket pair, semantic overlay (the only place that lexes)
  return some (← present { sh with st := sh.st.prepareFrame })

/-- Iterate `tickOnce` until quit. A `repeat` loop, so a long session does not grow the stack. -/
def runWith (hooks : Hooks) (pf : Platform) (initial : State) (readInput : Shell → IO (Array Event))
    (present : Shell → IO Shell) (pollMs : Nat := 0) : IO Unit := do
  let mut sh : Shell := { st := initial, recentOn := true }
  repeat
    match ← tickOnce hooks pf readInput present pollMs sh with
    | some sh' => sh := sh'
    | none => break

/-- The terminal's platform: OSC 52 clipboard writes, OSC 2 title, the recovery shim.
The clipboard is never read: a paste arrives as bracketed paste. -/
def tuiPlatform (out : IO.FS.Stream) : Platform where
  setClipboard t := Ansi.write out (Ansi.osc52 t)
  setTitle t := Ansi.write out (Ansi.osc2 t)
  setRecovery p t := Raw.setRecovery p t

/-- Load `paths` into tabs (the first one active), with the open message of the first.
WP4-W1: `root?` is a folder argument (`Launch.splitArgs`): the workspace root is its Lake
workspace (`Tree.rootOfDir`); with no paths the tab is the Welcome page and the root the working
directory, except `/` (a Finder launch: no folder until one is opened). -/
def initialState (paths : Array System.FilePath) (startMsg : String) (cols rows : Nat)
    (root? : Option System.FilePath := none) : IO State := do
  -- P6: the file tree's root (Lake workspace, else the first file's directory), recent files
  let cwd ← IO.currentDir
  let root : System.FilePath ← match root? with  -- WP4-W1
    | some d => Ideil.Project.Tree.rootOfDir d
    | none =>
      if !paths.isEmpty then Ideil.Project.Tree.rootFor paths[0]?
      else pure (if cwd.toString == "/" then "" else cwd)
  -- round 4 W2: the root's session (missing files dropped)
  let sessionOn := (← Ideil.Project.Session.dir).isSome
  let (sess?, missing) ← if sessionOn && !root.toString.isEmpty then
      (try Ideil.Project.Session.loadPruned root catch _ => pure (none, 0)) else pure (none, 0)
  let mut docs : Array EditorDoc := #[]
  let mut message := ""
  for p in paths do
    if Image.isImagePath p then  -- round 4 C3: an image tab (an unreadable header: no tab)
      let (info?, bytes) ← probeImage p
      let name := p.fileName.getD p.toString
      if docs.isEmpty then
        message := match info? with
          | some i => State.imageMessage p { i with bytes }
          | none => s!"Not opened: {name} is not a readable image"
      if let some i := info? then
        unless docs.any (·.doc.path == p) do
          docs := docs.push (State.imageDoc p { i with bytes } (Document.relativeName (← IO.currentDir) p))
      continue
    let (doc, buf) ← Document.load p
    if docs.isEmpty then message ← openMessage doc startMsg
    if docs.isEmpty && p.toString.toLower.endsWith ".svg" && doc.loadError.isNone then  -- C3
      message := if message.isEmpty then "SVG preview is not supported" else s!"{message}; SVG preview is not supported"
    unless docs.any (·.doc.path == doc.path) do docs := docs.push ({ buf, doc } : EditorDoc).withLang  -- C1
  -- round 4 W2: the session's tabs first (cursor, scroll), then the given files not among them;
  -- the first given file is active, else the session's active tab
  let mut active := 0
  let mut restored : Array EditorDoc := #[]
  let mut rightPaths : Array System.FilePath := #[]  -- F-3 (QA8-317): the right group's tabs
  if let some sess := sess? then
    let mut restoredActive := 0
    for i in [0:sess.tabs.size] do
      let t := sess.tabs[i]!
      let (doc, buf) ← Document.load t.path
      if doc.loadError.isSome || State.isBinaryLoad doc then continue
      if i ≤ sess.active then restoredActive := restored.size
      let buf := buf.setCursor ⟨t.line, t.col⟩
      restored := restored.push ({ buf, doc, scrollLine := min t.scrollLine (buf.lines.size - 1) } : EditorDoc).withLang
      if t.group == 1 then rightPaths := rightPaths.push doc.path
    let absOf (d : EditorDoc) := Path.absOf d.doc.path cwd
    let given := docs
    docs := restored ++ given.filter fun g => !restored.any (absOf · == absOf g)
    active := match given[0]? with
      | some g => (docs.findIdx? (absOf · == absOf g)).getD 0
      | none => min restoredActive (docs.size - min docs.size 1)
    if paths.isEmpty then
      if let some d := docs[active]? then message ← openMessage d.doc startMsg
    let m := State.missingMessage missing
    unless m.isEmpty do message := if message.isEmpty then m else s!"{message}; {m}"
  if docs.isEmpty then docs := #[{}]
  let why ← Ideil.Project.Session.takeIgnored  -- F-1 (QA7-106)
  unless why.isEmpty do
    message := (if message.isEmpty then "" else s!"{message}; ") ++ s!"session file ignored: {why}"
  let mut recent ← Ideil.Project.Tree.readRecent
  let mut recentProjects ← Ideil.Project.Tree.readProjects  -- WP4-W1
  unless root.toString.isEmpty || Ideil.Project.Tree.isTempPath (← IO.getEnv "TMPDIR") root do
    recentProjects ← Ideil.Project.Tree.addProject recentProjects root
  for d in docs.reverse do
    if paths.isEmpty || d.doc.loadError.isSome then continue
    recent ← Ideil.Project.Tree.addRecent recent (Path.absOf d.doc.path cwd)
  let (themeStart?, themeCustom?) ← Ideil.Project.ThemeFile.load  -- WP3-U10a: IDEIL_THEME / theme.conf
  let errorLens := (← IO.getEnv "IDEIL_ERROR_LENS") != some "off"  -- WP3-U4
  let git : GitState := { enabled := (← IO.getEnv "IDEIL_GIT") != some "off" }  -- WP3-U6
  -- F-4 (QA6-413): a theme file with bad lines says so once
  let bad? ← Ideil.Project.ThemeFile.badLinesReport (← Ideil.Project.ThemeFile.themeEnv) (← IO.getEnv "HOME")
  if let some m := bad? then message := if message.isEmpty then m else s!"{message}  ({m})"
  let tree := if root.toString.isEmpty then ({ cwd } : FileTree) else FileTree.ofRoot root cwd
  let st := ({ docs, cols, rows, message, tree, recent, themeStart?, themeCustom?, errorLens, git, recentProjects,
                mathPreview := State.mathPreviewDefault } : State).withConfig (← Ideil.Project.Config.load)  -- WP3-U9
  -- math preview: `IDEIL_MATH_PREVIEW=on|off` overrides the setting for this run
  let st := match (← IO.getEnv "IDEIL_MATH_PREVIEW") with
    | some "on" => { st with mathPreview := true, mathOverride := true }  -- round 6 M2: not saved
    | some "off" => { st with mathPreview := false, mathOverride := true }
    | _ => st
  -- round 4 W2: the session's layout over the UI config's
  let st := match sess? with
    | some sess => { st.applySessionPrefs sess with active, sessionSaved := some sess, sessionRestored? := some sess }
    | none => st
  let st := { st with sessionOn, homeDir := (← IO.getEnv "HOME").getD "", trashOn := ← Ideil.Project.Tree.trashAvailable }  -- F (QA7-404); F-3
  -- F-3 (QA8-317): the session's right group again (the active tab's group focused)
  let st := State.splitRestored st rightPaths
  -- WP4-W1: no file: the Welcome tab, and the folder's tree in the sidebar
  let st := if !paths.isEmpty || !restored.isEmpty then st else
    let st := { st with docs := #[Welcome.doc st], active := 0 }
    if root.toString.isEmpty then st else { st with prefs := { st.prefs with sidebar := true } }
  -- F-1 (QA7-107): with no size yet (the GUI passes 0 × 0) a one-cell view would scroll a
  -- restored cursor's column (and line) to the edge; the GUI makes it visible at its real size
  let st := if cols == 0 then st else st.ensureVisible
  let st := { st with scratch := { st.scratch with on := (← Ideil.Project.ScratchFile.path).isSome } }  -- round 4 B6
  return (st.initTheme {}).withCommandMru (← Ideil.Project.Config.commandsPath).isSome
    (← Ideil.Project.Config.loadCommands)  -- round 4 W3

/-- Run the editor on `paths` (one tab each) until the user quits. -/
def run (paths : Array System.FilePath) (hooks : Hooks := {}) (startMsg : String := "")
    (root? : Option System.FilePath := none) : IO UInt32 := do
  let noAlt := (← IO.getEnv "IDEIL_NO_ALT_SCREEN") == some "1"
  let mouse := (← IO.getEnv "IDEIL_NO_MOUSE") != some "1"
  let out ← IO.getStdout
  -- colour depth, once: `IDEIL_COLORS`, `COLORTERM`, `TERM` (truecolour `rgb` is quantised below)
  let caps ← Ansi.Caps.detect
  let (cols, rows) ← termSize
  let st ← initialState paths startMsg cols rows root?
  let st := st.withBar (← IO.getEnv "IDEIL_COMMAND_BAR") (← IO.getEnv "IDEIL_CHROME")  -- WP3-U9
  let st := st.withChrome (← IO.getEnv "IDEIL_CHROME")  -- WP3-U8
  -- P3: hand-picked token colours on a 16-colour terminal (quantised Dark+ is mostly grey);
  -- WP3-U10a: the start theme (`IDEIL_THEME`, theme.conf) quantised for `caps`
  let st := st.initTheme caps
  hooks.onOpen st
  Raw.enableRaw
  try
    Ansi.write out ((if noAlt then "" else Ansi.altScreenOn) ++ Ansi.pasteOn ++
      (if mouse then Ansi.mouseOn ++ Ansi.focusOn else ""))
    -- the decoder and when stdin last delivered bytes (ms)
    let dec ← IO.mkRef (({} : Input.Decoder), (0 : Nat))
    let readInput (sh : Shell) : IO (Array Event) := do
      let (cols, rows) ← termSize
      let resize := if cols != sh.st.cols || rows != sh.st.rows then #[Event.resize cols rows] else #[]
      -- WP3-T1: wait up to 100 ms for stdin or any wake fd (the terminal panel's pty master)
      let ready ← Ideil.Rt.poll (#[(⟨0⟩, .input)] ++ sh.wakeFds.map (·, .input)) 100
      -- one read(2) on fd 0, not the stream's fread: fread keeps reading until its buffer is
      -- full or the 100 ms VTIME timeout hits, so every keystroke waited a whole tick (QA2-04)
      let chunk ← if ready[0]! then Ideil.Rt.IO.Fd.readSome ⟨0⟩ 4096 else pure .empty
      let now ← Ideil.Rt.IO.monoMs
      let evs ← dec.modifyGet fun (d, last) =>
        if !chunk.isEmpty then let (d', es) := d.feedEvents chunk; (es.map Event.ofInput, (d', now))
        -- an empty chunk flushes a pending bare Esc; only after 50 ms of stdin silence, so a
        -- wake fd firing between the two writes of a split `ESC [ A` does not flush it early
        else if now ≥ last + 50 then let (d', es) := d.feedEvents chunk; (es.map Event.ofInput, (d', last))
        else (#[], (d, last))
      return resize ++ evs
    let present (sh : Shell) : IO Shell := do
      let mut sh := sh
      -- any SIGWINCH forces a full repaint, even when the size ended up unchanged (QA1-12)
      if ← Raw.winched then sh := { sh with prev := none }
      if sh.needFrame || sh.prev.isNone then
        let scr := render sh.st sh.st.cols sh.st.rows
        Ansi.write out (Ansi.frame sh.prev scr caps)
        sh := { sh with prev := some scr, needFrame := false }
      return sh
    runWith hooks (tuiPlatform out) st readInput present
  finally
    let (_, r) ← termSize
    let tail := if noAlt then Ansi.cup (r - 1) 0 ++ "\r\n" else Ansi.altScreenOff
    Ansi.write out (Ansi.sgr0 ++ (if mouse then Ansi.focusOff ++ Ansi.mouseOff else "") ++ Ansi.pasteOff ++ Ansi.cursorShow ++ tail)
    Raw.disableRaw
    -- after the terminal is restored: engine shutdown may take a moment
    try hooks.onQuit catch _ => pure ()
  return 0

end Ideil.UI
