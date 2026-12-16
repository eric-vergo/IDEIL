/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Rt.TestHooks
import Ideil.Term.Raw
import Ideil.UI.App.Shell
import Ideil.UI.App.Files
import Ideil.UI.App.Terminal
import Ideil.UI.App.Jobs
import Ideil.UI.App.Commands
import Ideil.UI.App.Loop
import Ideil.UI.Panel

/-!
# Main loop

The IO shell around the pure reducer. It does these steps: raw mode and alt screen, read events,
`update`, render, diff, write. Each tick polls stdin and the pty of the terminal panel (the wake
fds) for at most 100 ms. Then it makes one `read(2)` of the data that stdin has. The shell checks
the window size and `Hooks.poll` one time for each tick. A lone Esc is sent on after 50 ms with no
stdin input, so that a split `ESC [ A` is not cut. A `finally` restores the terminal.

When raw mode is on, the shell asks the terminal for its colors (`Ideil.Term.ColorQuery`). Nothing
is sent unless both ends are a terminal and no multiplexer is between them. Start-up does not wait
for the answers. The input decoder takes them out of the input stream when they arrive. The colors
go to the state as `AppMsg.termColors` when the attributes answer of the terminal arrives or when
the time limit passes. If the user quits while answers are outstanding, the shell reads them (for
the rest of the time limit at most). It does this before the terminal goes back to cooked mode,
because cooked mode echoes them to the shell.

These parts are shared with the GUI shell (`IdeilGui.Loop`):

* the command dispatch (`runCmds`);
* the event feed (`applyEvents`);
* the engine work of each tick (`afterTick`);
* the loop (`runWith`).

A `Platform` holds what is different between the two shells.

## Modules

The shared shell is split by responsibility. An import of this module imports all of it, and each
name stays in the namespace `Ideil.UI`. The lowest module is first:

* `App/Shell.lean`: `Hooks`, `Platform`, `Shell`, `TermConn`.
* `App/Files.lean`: crash-recovery copies, the disk check, open messages, `openUrl`.
* `App/Terminal.lean`: the shell process of the terminal panel.
* `App/Jobs.lean`: `runJob`, the asynchronous jobs of `Cmd.io`.
* `App/Commands.lean`: `runCmds`, the commands of the reducer.
* `App/Loop.lean`: `applyEvents`, `afterTick`, `drainJobs`, `tickOnce`, `runWith`.

This module is the terminal front end on top of them: `tuiPlatform`, `initialState` (shared
with the GUI) and `run`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

private def termSize : IO (Nat × Nat) := do
  let (c, r) ← Raw.winSize
  let c := if c == 0 then 80 else c.toNat
  let r := if r == 0 then 24 else r.toNat
  return (c, r)

/-- The platform of the terminal. It has these parts:

* OSC 52 clipboard writes;
* the OSC 2 title, followed by `mark` (the ` — test mode` of the test build,
  `Ideil.Rt.TestHooks.titleMark`);
* the recovery shim.

The platform never reads the clipboard, because a paste arrives as bracketed paste. -/
def tuiPlatform (out : IO.FS.Stream) (mark : String := "") : Platform where
  setClipboard t := Ansi.write out (Ansi.osc52 t)
  setTitle t := Ansi.write out (Ansi.osc2 (t ++ mark))
  setRecovery p t := Raw.setRecovery p t
  keepsCrashText := true

/-- Reads the outstanding answers of the terminal to the color query before cooked mode. It reads
for the rest of the query window at most, and stops early at the attributes answer
(`ColorQuery.Window.exitWaitMs`). The data that it reads goes through the decoder and is discarded.
-/
private def drainAnswers (dec : IO.Ref (Input.Decoder × Nat)) (win : ColorQuery.Window) :
    IO Unit := do
  -- each round waits at most 50 ms or reads a chunk; the time limit ends the loop before the
  -- bound unless stdin delivers input on every round
  for _ in [0:ColorQuery.limitMs / 10 + 1] do
    let (d, _) ← dec.get
    let wait := win.exitWaitMs (← Ideil.Rt.IO.monoMs) d.answered
    if wait == 0 then return
    let ready ← Ideil.Rt.poll #[(⟨0⟩, .input)] (min wait 50)
    if ready[0]! then
      let chunk ← Ideil.Rt.IO.Fd.readSome ⟨0⟩ 4096
      if chunk.isEmpty then return
      dec.modify fun (d, l) => ((d.feedEvents chunk).1, l)

/-- Loads `paths` into tabs, with the first tab active and the open message of the first path.
`root?` is a folder argument (`Launch.splitArgs`), and the workspace root is its Lake workspace
(`Tree.rootOfDir`). With no paths, the tab is the Welcome page and the root is the working
directory. The exception is `/` (a Finder launch), which gives no folder until the user opens one.
-/
def initialState (paths : Array System.FilePath) (startMsg : String) (cols rows : Nat)
    (root? : Option System.FilePath := none) : IO State := do
  -- the file tree's root (Lake workspace, else the first file's directory), recent files
  let cwd ← IO.currentDir
  let root : System.FilePath ← match root? with
    | some d => Ideil.Project.Tree.rootOfDir d
    | none =>
      if !paths.isEmpty then Ideil.Project.Tree.rootFor paths[0]?
      else pure (if cwd.toString == "/" then "" else cwd)
  -- the root's unsaved buffers kept as recovery copies (`State.applyBackups`, below); a quit
  -- keeps them without asking only while copies can be written (`backupsOn`; the shell keeps it
  -- current as copies are written)
  let rdir ← if ← recoveryOff then pure none else Ideil.Project.Recovery.dir
  let recoveryOn := rdir.isSome
  let probeWhy ← match rdir with
    | some d => Ideil.Project.Recovery.probe d
    | none => pure none
  let backupsOn := recoveryOn && probeWhy.isNone
  let canonRoot ←
    if root.toString.isEmpty then pure "" else Ideil.Project.ConfigDir.canonical root.toString
  let (backups, badCopies) ← if !recoveryOn then pure (#[], #[]) else
    try Ideil.Project.Recovery.loadFor canonRoot catch _ => pure (#[], #[])
  let restoring := backups.map (·.copy)
  -- the root's session (missing files dropped)
  let sessionOn := (← Ideil.Project.Session.dir).isSome
  let (sess?, missing) ← if sessionOn && !root.toString.isEmpty then
      (try Ideil.Project.Session.loadPruned root catch _ => pure (none, 0)) else pure (none, 0)
  let mut docs : Array EditorDoc := #[]
  let mut message := ""
  -- one file, one tab: a path that leads to a file an earlier one opened (through a linked
  -- folder, as `/tmp/…` and `/private/tmp/…`, in another letter case on a volume that ignores it)
  -- opens no second tab; the first spelling names the tab
  let sameFile (a b : System.FilePath) : IO Bool := do
    if Path.absOf a cwd == Path.absOf b cwd then return true
    let real := Ideil.Project.ConfigDir.canonicalPath
    return (← real a) == (← real b)
  for p in paths do
    -- an image tab that waits for its probe, a task the loop starts (`syncImageProbes`): an
    -- unreadable header closes it and says why
    if Image.isImagePath p then
      unless docs.any (·.doc.path == p) do
        docs := docs.push (State.checkingImageDoc p (← nextImageProbe)
          (Document.relativeName (← IO.currentDir) p))
      continue
    let opened ← readEditorDoc p
    let doc := opened.doc
    if docs.isEmpty then message ← openMessage doc startMsg restoring
    if docs.isEmpty && p.toString.toLower.endsWith ".svg" && doc.loadError.isNone then
      message := if message.isEmpty then "SVG preview is not supported" else
        s!"{message}; SVG preview is not supported"
    unless ← docs.anyM (sameFile ·.doc.path doc.path) do
      docs :=
        docs.push opened.withLang
  -- the session's tabs first (cursor, scroll), then the given files not among them;
  -- the first given file is active, else the session's active tab
  let mut active := 0
  let mut restored : Array EditorDoc := #[]
  let mut rightPaths : Array System.FilePath := #[]  -- the right group's tabs
  if let some sess := sess? then
    let mut restoredActive := 0
    for i in [0:sess.tabs.size] do
      let t := sess.tabs[i]!
      let opened ← readEditorDoc t.path
      let doc := opened.doc
      if doc.loadError.isSome || State.isBinaryLoad doc then continue
      -- (a session's tab of a file an earlier tab of it has)
      if ← restored.anyM (sameFile ·.doc.path doc.path) then continue
      if i ≤ sess.active then restoredActive := restored.size
      let buf := opened.buf.setCursor ⟨t.line, t.col⟩
      restored :=
        restored.push
          { opened with buf, scrollLine := min t.scrollLine (buf.lines.size - 1) }.withLang
      if t.group == 1 then rightPaths := rightPaths.push doc.path
    -- (a given file the session has a tab of, under whatever spelling, is that tab)
    let given := docs
    let mut fresh : Array EditorDoc := #[]
    for g in given do
      unless ← restored.anyM (sameFile ·.doc.path g.doc.path) do fresh := fresh.push g
    docs := restored ++ fresh
    active ← match given[0]? with
      | some g => do
        let mut at_ := 0
        for i in [0:docs.size] do
          if ← sameFile docs[i]!.doc.path g.doc.path then
            at_ := i
            break
        pure at_
      | none => pure (min restoredActive (docs.size - min docs.size 1))
    if paths.isEmpty then
      if let some d := docs[active]? then message ← openMessage d.doc startMsg restoring
    let m := State.missingMessage missing
    unless m.isEmpty do message := if message.isEmpty then m else s!"{message}; {m}"
  if docs.isEmpty then docs := #[{}]
  -- a session file that was not used says why
  let why ← Ideil.Project.Session.takeIgnored
  unless why.isEmpty do
    message := (if message.isEmpty then "" else s!"{message}; ") ++ s!"session file ignored: {why}"
  let mut recent ← Ideil.Project.Tree.readRecent
  let mut recentProjects ← Ideil.Project.Tree.readProjects
  unless root.toString.isEmpty || Ideil.Project.Tree.isTempPath (← IO.getEnv "TMPDIR") root do
    recentProjects ← Ideil.Project.Tree.addProject recentProjects root
  for d in docs.reverse do
    if paths.isEmpty || d.doc.loadError.isSome then continue
    recent ← Ideil.Project.Tree.addRecent recent (Path.absOf d.doc.path cwd)
  -- IDEIL_THEME / theme.conf, read once: the start theme, the "Custom" entry, a pair that follows
  -- the macOS appearance (the GUI reads the appearance), and what the launch message says of it
  let theme ← try Ideil.Project.ThemeFile.atLaunch catch _ => pure {}
  let (themeStart?, themeCustom?, themeFollow) := (theme.start?, theme.custom?, theme.follow)
  let errorLens := (← IO.getEnv "IDEIL_ERROR_LENS") != some "off"
  let git : GitState := { enabled := (← IO.getEnv "IDEIL_GIT") != some "off" }
  -- a theme file with bad lines says so once
  if let some m := theme.message? then
    message := if message.isEmpty then m else s!"{message}  ({m})"
  let tree := if root.toString.isEmpty then ({ cwd } : FileTree) else FileTree.ofRoot root cwd
  let st :=
    ({ docs, cols, rows, message, tree, recent, themeStart?, themeCustom?, themeFollow, errorLens,
       git, recentProjects, mathPreview := State.mathPreviewDefault } : State).withConfig
      (← Ideil.Project.Config.load)
  -- the status bar: the setting, else hidden (the test build's suites keep it on by a hook)
  let st := st.withStatusBar (← Ideil.Rt.TestHooks.get .statusBar)
  -- math preview: `IDEIL_MATH_PREVIEW=on|off` overrides the setting for this run
  let st := match (← IO.getEnv "IDEIL_MATH_PREVIEW") with
    | some "on" => { st with mathPreview := true, mathOverride := true }  -- not saved
    | some "off" => { st with mathPreview := false, mathOverride := true }
    | _ => st
  -- the session's layout over the UI config's
  let st := match sess? with
    | some sess =>
      { st.applySessionPrefs sess with
        active, sessionSaved := some sess, sessionRestored? := some sess }
    | none => st
  -- `$HOME` for a `~` in the path prompt; whether deletes can go to the Trash; workspace trust
  -- on or off (`IDEIL_TRUST`), so the reducer checks each new root and Lean file
  let st :=
    { st with
      sessionOn, homeDir := (← Ideil.Rt.IO.homeDir?).getD "",
      settingsNote := (← Ideil.Project.ConfigDir.noDirWhy).getD "",
      trashOn := ← Ideil.Project.Tree.trashAvailable,
      trust := { enabled := (← Ideil.Project.Trust.mode) != .off } }
  -- the session's right group again (the active tab's group focused)
  let st := State.splitRestored st rightPaths
  -- no file: the Welcome tab, and the folder's tree in the sidebar
  let st := if !paths.isEmpty || !restored.isEmpty then st else
    let st := { st with docs := #[Welcome.doc st], active := 0 }
    if root.toString.isEmpty then st else { st with prefs := { st.prefs with sidebar := true } }
  -- the unsaved buffers of the last run, each in its tab with its notice
  let st := { st with backupsOn, recoveryOn }
  let st := if backups.isEmpty && badCopies.isEmpty then st else st.applyBackups backups badCopies
  -- with no size yet (the GUI passes 0 × 0) a one-cell view would scroll a
  -- restored cursor's column (and line) to the edge; the GUI makes it visible at its real size
  let st := if cols == 0 then st else st.ensureVisible
  let st :=
    { st with scratch := { st.scratch with on := (← Ideil.Project.ScratchFile.path).isSome } }
  let st := (st.initTheme {}).withCommandMru (← Ideil.Project.Config.commandsPath).isSome
    (← Ideil.Project.Config.loadCommands)
  -- a settings file that was not read (refused by the bounded reader) says why once
  let notes ← Ideil.Project.ConfigDir.takeNotes
  if notes.isEmpty then return st
  let m := "  ".intercalate notes.toList
  return { st with message := if st.message.isEmpty then m else s!"{st.message}  ({m})" }

/-- Runs the editor on `paths` (one tab for each path) until the user quits. -/
def run (paths : Array System.FilePath) (hooks : Hooks := {}) (startMsg : String := "")
    (root? : Option System.FilePath := none) : IO UInt32 := do
  let noAlt := (← IO.getEnv "IDEIL_NO_ALT_SCREEN") == some "1"
  let mouse := (← IO.getEnv "IDEIL_NO_MOUSE") != some "1"
  let out ← IO.getStdout
  -- colour depth, once: `IDEIL_COLORS`, `COLORTERM`, `TERM` (truecolour `rgb` is quantised below)
  let caps ← Ansi.Caps.detect
  let (cols, rows) ← termSize
  let st ← initialState paths startMsg cols rows root?
  let st := st.withBar (← IO.getEnv "IDEIL_COMMAND_BAR")
  let st := st.withChrome (← IO.getEnv "IDEIL_CHROME")
  -- hand-picked token colours on a 16-colour terminal (quantised Dark+ is mostly grey);
  -- the start theme (`IDEIL_THEME`, theme.conf) quantised for `caps`
  let st := st.initTheme caps
  hooks.onOpen st
  -- whether to ask the terminal for its colours (both ends a terminal, no multiplexer)
  let ask := ColorQuery.wanted (← (← IO.getStdin).isTty) (← out.isTty)
    (← IO.getEnv "IDEIL_TERM_COLORS") (← IO.getEnv "TMUX") (← IO.getEnv "STY") (← IO.getEnv "TERM")
  -- the decoder and when stdin last delivered bytes (ms); the colour query's window
  let dec ← IO.mkRef (({ accept := ask, hold := ask } : Input.Decoder), (0 : Nat))
  let win ← IO.mkRef ({} : ColorQuery.Window)
  Raw.enableRaw
  try
    -- the query after raw mode: in cooked mode the tty would echo the answers
    Ansi.write out ((if noAlt then "" else Ansi.altScreenOn) ++ Ansi.pasteOn ++
      (if mouse then Ansi.mouseOn ++ Ansi.focusOn else "") ++
      (if ask then ColorQuery.query else ""))
    if ask then win.set { sentAt? := some (← Ideil.Rt.IO.monoMs) }
    let readInput (sh : Shell) : IO (Array Event) := do
      let (cols, rows) ← termSize
      let resize := if cols != sh.st.cols || rows != sh.st.rows then #[Event.resize cols rows] else
        #[]
      -- wait up to 100 ms for stdin or any wake fd (the terminal panel's pty master)
      let ready ← Ideil.Rt.poll (#[(⟨0⟩, .input)] ++ sh.wakeFds.map (·, .input)) 100
      -- one read(2) on fd 0, not the stream's fread: fread keeps reading until its buffer is
      -- full or the 100 ms VTIME timeout hits, so every keystroke waited a whole tick
      let chunk ← if ready[0]! then Ideil.Rt.IO.Fd.readSome ⟨0⟩ 4096 else pure .empty
      let now ← Ideil.Rt.IO.monoMs
      let evs ← dec.modifyGet fun (d, last) =>
        if !chunk.isEmpty then let (d', es) := d.feedEvents chunk; (es.map Event.ofInput, (d', now))
        -- a read timeout flushes a pending bare Esc; only after 50 ms of stdin silence, so a
        -- wake fd firing between the two writes of a split `ESC [ A` does not flush it early (a
        -- bracketed paste stays open longer: `Decoder.timeout`)
        else if now ≥ last + 50 then
          let (d', es) := d.timeout (now - last); (es.map Event.ofInput, (d', last))
        else (#[], (d, last))
      -- the colour query's window closes at the attributes answer or the time limit; what was
      -- answered by then goes to the state, later answers are dropped by the decoder
      let w ← win.get
      let (d, _) ← dec.get
      if w.due now d.answered then
        win.set { w with closed := true }
        dec.modify fun (d, l) => ({ d with accept := false }, l)
        if d.colors.known > 0 then
          return resize ++ evs.push (Event.app (.termColors d.colors.words))
      return resize ++ evs
    let present (sh : Shell) : IO Shell := do
      let mut sh := sh
      -- any SIGWINCH forces a full repaint, even when the size ended up unchanged
      if ← Raw.winched then sh := { sh with prev := none }
      if sh.needFrame || sh.prev.isNone then
        let scr := render sh.st sh.st.cols sh.st.rows
        Ansi.write out (Ansi.frame sh.prev scr caps)
        sh := { sh with prev := some scr, needFrame := false }
      return sh
    runWith hooks (tuiPlatform out (← Ideil.Rt.TestHooks.titleMark)) st readInput present
  finally
    drainAnswers dec (← win.get)
    let (_, r) ← termSize
    let tail := if noAlt then Ansi.cup (r - 1) 0 ++ "\r\n" else Ansi.altScreenOff
    Ansi.write out (Ansi.sgr0 ++ (if mouse then Ansi.focusOff ++ Ansi.mouseOff else "") ++
      Ansi.pasteOff ++ Ansi.cursorShow ++ tail)
    Raw.disableRaw
    -- after the terminal is restored: engine shutdown may take a moment
    try hooks.onQuit catch _ => pure ()
  return 0

end Ideil.UI
