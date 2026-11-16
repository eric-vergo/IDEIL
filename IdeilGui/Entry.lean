/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil
import Ideil.UI.EngineBridge
import Ideil.UI.Launch
import IdeilGui.Loop
import IdeilGui.Raylib
import IdeilGui.Script
import Ideil.Rt.TestHooks
import Ideil.UI.WebPolicy

/-!
# The `ideil-gui` executable

The editor in a raylib window: `IdeilGui.Loop` over `IdeilGui.Raylib.backend`, wrapped by
`IdeilGui.Script` for scripted runs, with the same engine bridge hooks as the terminal `ideil`.
Engine, kernel and checker come from `IDEIL_ENGINE` / `IDEIL_KERNEL` / `IDEIL_CHECKER` (or
`--engine`), as in the terminal; the editor font from `IDEIL_GUI_FONT` (a `.ttf` / `.ttc`). With
`--viewer <url>` it is instead the terminal editor's blueprint viewer (`viewerMain`).

The process starts at the C trampoline of `c/ideil_gui_main.c`, which keeps the main thread for
Cocoa and runs the root's `main` on a second thread (`IdeilGui.Raylib`, "Threads"). Two roots call
`IdeilGui.Entry.main`: `IdeilGui/ProductMain.lean` (the product, `ideil-gui-product`, shipped as
`IDEiL.app`) and `IdeilGui/Main.lean` (the test build `ideil-gui`, which honours the test hooks of
`Ideil.Rt.TestHooks`: scripts, shots, a timed close, and ` — test mode` in the window title while
one is set).
-/

namespace IdeilGui.Entry

open Ideil.UI Ideil.Term IdeilGui

/-- The usage message, with the environment variables `ideil-gui` reads; the test build's root
adds the lines of its hooks (`extra`). -/
def usage (extra : String := "") : String :=
  s!"IDEiL {Ideil.version} (GUI)\nusage: ideil-gui \
     [--engine embedded|supervised|external|off] [folder] [file.lean...]\n\
     env: IDEIL_ENGINE, IDEIL_KERNEL, IDEIL_CHECKER, IDEIL_DEBOUNCE_MS, \
     IDEIL_EVAL_GUARD (warn|external|off, default warn), IDEIL_EMBEDDED_MAX_LINES (as for ideil), \
     IDEIL_GUI_FONT (.ttf/.ttc path, default Menlo), IDEIL_PX_CHROME=off (cell status bar), \
     IDEIL_CODICONS (icon font or off), IDEIL_LOGO (Welcome mark PNG or off), \
     IDEIL_GUI_SIZE (COLSxROWS, default 140x40),\n\
     IDEIL_GUI_STDERR=log (stderr to ideil-gui-stderr-<pid>.log in $TMPDIR, else the per-user \
     temporary folder; unset: stderr as inherited)\
     {if extra.isEmpty then "" else "\n" ++ extra}"

/-- `[--engine e] [<folder>] <path>...`: the engine asked for and the paths, one tab per path; no
path at all is the Welcome tab (no usage message). `none` for an unknown `--` option. -/
def parseArgs : List String → Option (Option String × List String)
  | "--engine" :: e :: paths =>
    if paths.any (·.startsWith "--") then none else some (some e, paths)
  | paths => if paths.any (·.startsWith "--") then none else some (none, paths)

/-- `ideil-gui --viewer <url>` (`-`: the address is the first line of the standard input, as the
terminal starts it): the terminal `ideil`'s blueprint viewer. No editor and no raylib
window: one native window with the page (`webViewDetach` of tab 1, the same window a detached web
tab gets: `◀ ▶ ⟳ Lean`), a menu bar with Quit and Close. Its events go to stdout as
`kind\tid\targ` lines (`jump` from a `lean:` link or the `Lean` button, `closed`), read by the
terminal (`Project.Viewer`); it exits when its window closes. A `lean:` link's jump goes out only
after a press in the page (`focus`), as in a web tab (`Ideil.UI.WebGate`), with the page shown and
the page a navigation is going to after it (`jump\t1\t<link>\t<page>\t<next>`): the terminal
decides whether a link of those pages may act (`Ideil.UI.WebSource`). -/
def viewerMain (url : String) : IO UInt32 := do
  Raylib.rlWvPump 0  -- NSApp, a regular app
  Raylib.rlMenuBuild #["IDEiL Viewer\tQuit IDEiL Viewer\t1q\tterminate:",
    "Window\tClose Window\t1w\tperformClose:", "Window\tMinimize\t1m\tperformMiniaturize:"]
  Raylib.rlWvDetach 1 "Blueprint" url
  let out ← IO.getStdout
  let mut gate : Ideil.UI.WebGate := {}
  -- the page shown (`done`) and the page a navigation is going to (`nav`, until `done`)
  let mut page := url
  let mut navTo := ""
  repeat
    Raylib.rlWvPump 50
    let mut closed := false
    for l in ← Raylib.rlWvPoll do
      let (k, arg) := match l.splitOn "\t" with
        | k :: _ :: rest => (k, "\t".intercalate rest)
        | ws => (ws.headD "", "")
      let now ← IO.monoMsNow
      if k == "focus" then gate := gate.press now
      if k == "done" then page := arg; navTo := ""
      if k == "nav" && Ideil.UI.WebTab.pageOf arg != Ideil.UI.WebTab.pageOf page then navTo := arg
      let mut line? : Option String := if k == "closed" then some l else none
      if k == "jump" then
        if Ideil.UI.WebGate.pageLink arg then
          let (v, g) := gate.admit .jump now
          gate := g
          if v == .allow then line? := some s!"jump\t1\t{arg}\t{page}\t{navTo}"
        else line? := some l
      if let some line := line? then
        out.putStrLn line
        out.flush
      if k == "closed" then closed := true
    if closed then break
  return 0

/-- The GUI's entry point: the arguments and the environment as above, the engine bridge, the
raylib backend wrapped for scripted runs (in the test build), then `IdeilGui.run`; exits with its
code (2 for bad arguments). `extraUsage` is the test build's lines of `--help`. -/
def main (args : List String) (extraUsage : String := "") : IO UInt32 := do
  let usage := usage extraUsage
  -- the build identity (`Ideil.versionLine`) and the usage text, on stdout
  if args == ["--version"] then IO.println s!"IDEiL {Ideil.versionLine}"; return 0
  if args == ["--help"] then IO.println usage; return 0
  -- this thread runs the editor's loop: it draws and answers input (`Ideil.Rt.Qos`)
  discard <| Ideil.Rt.Qos.setSelf .userInteractive
  -- the address on the standard input (`-`: never on the command line, `Project.Viewer.launch`)
  if let "--viewer" :: url :: _ := args then
    let url ← if url == "-" then
        pure ((← (← IO.getStdin).getLine).trimAscii.toString) else pure url
    IO.Process.exit (← viewerMain url).toUInt8
  launchTrace "main"  -- the launch's phases with IDEIL_GUI_TRACE=1
  Launch.cleanStale  -- per-process files of killed instances, a day old
  let some (engine?, args) := parseArgs args
    | IO.eprintln usage; return 2
  let (root?, paths) ← Launch.splitArgs args  -- the first existing folder is the root
  let path := paths.headD ""
  -- the same launch rules as the terminal (`Launch.chooseEngine`)
  let (name, startMsg) ← Launch.chooseEngine (← Launch.requested engine?) paths (gui := true)
  let kernelName := (← IO.getEnv "IDEIL_KERNEL").getD "cpp"
  let checkerName := (← IO.getEnv "IDEIL_CHECKER").getD "con-leche"
  let some kernel := Ideil.Kernel.Route.Mode.parse? kernelName
    | IO.eprintln s!"unknown kernel '{kernelName}'"; return 2
  let some checker := Ideil.Kernel.Verify.Checker.parse? checkerName
    | IO.eprintln s!"unknown checker '{checkerName}'"; return 2
  let debounceMs := ((← IO.getEnv "IDEIL_DEBOUNCE_MS").bind String.toNat?).getD 200
  -- `off` keeps the bridge's build and blueprint parts (`offHooks`)
  let hooks ←
    if name == "off" then
    pure (EngineBridge.offHooks
      (← EngineBridge.new { debounceMs, kernel, checker, gui := true } path)) else
    match EngineKind.parse? name with
    | some kind =>
        pure (EngineBridge.hooks
          (← EngineBridge.new { kind, debounceMs, kernel, checker, gui := true } path))
    | none => IO.eprintln s!"unknown engine '{name}'\n{usage}"; return 2
  launchTrace "engine"
  let (cols, rows) := match ((← IO.getEnv "IDEIL_GUI_SIZE").getD "").splitOn "x" with
    | [c, r] => (c.toNat?.getD 140, r.toNat?.getD 40)
    | _ => (140, 40)  -- room for the sidebar (on by default in the GUI)
  -- a font path that is not a file falls back to Menlo and says so
  let fontEnv := (← IO.getEnv "IDEIL_GUI_FONT").getD ""
  let isFile ← if fontEnv.isEmpty then pure false else
    (do let e ← System.FilePath.pathExists fontEnv; let d ← System.FilePath.isDir fontEnv;
        pure (e && !d) : IO Bool)
  let (font, fontMsg) := Launch.guiFont fontEnv isFile
  if !fontMsg.isEmpty then IO.eprintln fontMsg
  let startMsg :=
    if fontMsg.isEmpty then startMsg else if startMsg.isEmpty then fontMsg else
    s!"{fontMsg} · {startMsg}"
  -- Scripted runs (`IdeilGui.Script`), the test build's hooks only (`Ideil.Rt.TestHooks`): steps,
  -- window PNGs, a timed close and its confirmation; nothing of it in the product.
  let shotMs ← Ideil.Rt.TestHooks.nat .guiShotMs 6000
  let b ←
    Script.wrap (Raylib.backend font ((← IO.getEnv "IDEIL_PX_CHROME") != some "off"))
      (← Script.fromEnv) (← Raylib.driver)
      ((← Ideil.Rt.TestHooks.get .guiShot).map (·, shotMs))
      (← Ideil.Rt.TestHooks.nat .guiQuitMs 0)
  -- an engine answer that changes the goals ends the loop's idle wait (`EngineBridge.startGoals`)
  EngineBridge.answerWake.set Raylib.rlWake
  -- a test build with a hook set says so in the window title
  let mark ← Ideil.Rt.TestHooks.titleMark
  let b := if mark.isEmpty then b else { b with setTitle := fun t => b.setTitle (t ++ mark) }
  -- every way out ends the process explicitly: dedicated tasks (the site servers' listeners,
  -- engine readers) would otherwise keep a returned `main` waiting for ever, without a word
  let code ← try
      IdeilGui.run b (paths.toArray.map System.FilePath.mk) hooks startMsg cols rows 10 20 root?
    catch e =>
      IO.eprintln s!"ideil-gui: stopped by an internal error: {e}"
      pure 1
  -- after an orderly quit on a signal, the shell's conventional status 128 + signal
  let sig ← Ideil.Rt.Signal.pending
  Raylib.removeProcessFiles
  IO.Process.exit (if sig != 0 then 128 + sig else code).toUInt8

end IdeilGui.Entry
