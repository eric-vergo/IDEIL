/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Test hooks, honoured by the test build only

IDEiL's suites drive the real app through environment variables: a step script for the GUI, a file
of injected input, a program that receives the URLs IDEiL opens, the terminal panel's shell, a
screenshot and a timed close, the programs IDEiL runs as its engine worker, its viewer window, its
blueprint site generator and its kernel checkers, the checkers of a generated site's kernel
replay, the trust store (a file that may trust every folder, or trust switched off), the native
file dialogs, and the web tab's test page, its handling of other sites, the documentation site
Open in Docs links to, and a delay of the infoview's goals answer. In a shipped app those same
variables would let any process of the user that can set the environment of a later launch
(`launchctl setenv`) run a program of its choice whenever IDEiL opens a link or a Lean file, or
drive the UI from a file. So IDEiL is built in two flavours from one tree:

* the **product** (`ideil-product`, `ideil-gui-product`, and `ideil-engine`, the engine
  program every build starts as its worker; what `scripts/bundle-app.sh` ships) honours none of
  them: every `get` below is `none`, `trustOffAllowed` is false, the trust records are the
  settings folder's own, and the variables' names are not even in the binary;
* the **test build** (`ideil`, `ideil-gui`: the executables every suite and harness runs, and
  `ideil-engine-hooks`, the engine program for the tests of its own faults) has
  its root module call `Ideil.Rt.TestBuild.install` before anything else, which fills `table`
  with the reads of the real variables. Its window and terminal titles then say "test mode"
  whenever one of them is set (`titleMark`).

A hook is a constructor of `Hook`; the variable it stands for is named in `Ideil.Rt.TestBuild`
only, so a new hook is one constructor here and one line there, and exists in the test build
only. The C side of the same split is the link: the product links `c/ideil_gui_nohooks.c` in
place of the injection, background and page-query objects (`lakefile.lean`).

## References

* `docs/design/product-build.md`: the two flavours and the alternatives.
* `docs/SECURITY.md`, S-12.
-/

namespace Ideil.Rt.TestHooks

/-- A test hook: an environment variable that only the test build reads. -/
inductive Hook where
  /-- A file of GUI steps (`IdeilGui.Script`). -/
  | guiScript
  /-- The built-in demonstration script (`1`). -/
  | guiDemo
  /-- One window PNG, written after `guiShotMs`. -/
  | guiShot
  /-- The delay of `guiShot` in milliseconds. -/
  | guiShotMs
  /-- The folder for a script's relative `shot` paths. -/
  | guiShotDir
  /-- `1`: shots hold the drawn canvas only. -/
  | guiShotCanvas
  /-- Close the window after this many milliseconds. -/
  | guiQuitMs
  /-- `1`: a scripted run's window is drawn inactive. -/
  | guiUnfocused
  /-- A file of input lines the app replays as its own events (read by the C side). -/
  | guiInject
  /-- `1` or `watch`: a never-active test instance (read by the C side). -/
  | guiBackground
  /-- The program that receives the URLs IDEiL opens, in place of the system's opener. -/
  | openUrl
  /-- The terminal panel's program. -/
  | shell
  /-- The terminal panel's arguments. -/
  | shellArgs
  /-- `dx,dy` in hundredths of a point: every canvas tile drawn that far off its place (the
  sub-point golden). -/
  | guiTileShift
  /-- `1`: a sample of the sub-point ops in every frame's chrome (`IdeilGui.subPointSample`). -/
  | guiSubptSample
  /-- A Library catalogue file read in place of the one shipped with IDEiL (its items can then
  name a local `file://` source). -/
  | libraryCatalogue
  /-- The program run as the supervised engine's worker, in place of the one beside IDEiL. -/
  | workerExe
  /-- The terminal editor's viewer window program, in place of the one beside it or the installed
  app. -/
  | guiBin
  /-- The blueprint site generator, in place of the one in the app or the project's own (`off`:
  none). -/
  | blueprintGenerator
  /-- The program a generated site's kernel replay runs as `con-leche`, in place of the one in the
  project's Lean installation (a stand-in checker for the replay flows). -/
  | siteConLeche
  /-- The program a generated site's kernel replay runs as `con-ron`, likewise. -/
  | siteConRon
  /-- The value of the generator's switch of its kernel replay (`off`, or another value, which the
  generator refuses with a reason). -/
  | siteKernelChecker
  /-- The workspace trust store: a file of trust records in place of the settings folder's, or
  `off` (trust switched off). -/
  | trust
  /-- A toolchain folder whose `bin/` holds the kernel checkers IDEiL runs, in place of IDEiL's own
  toolchain's (a checker's answer is shown as a verified check). -/
  | toolchain
  /-- `1`: no native file dialog; the path prompt instead (a scripted run cannot answer one). -/
  | guiNoDialogs
  /-- What the GUI's Open URL in Web View prompt starts with. -/
  | webTestUrl
  /-- `tab`: other sites open in a web tab instead of the browser. -/
  | webExternal
  /-- The documentation site Open in Docs links to, in place of Mathlib's online docs. -/
  | docsBase
  /-- Milliseconds the infoview's goals answer is held back after the engine gave it (a slow
  answer, for the frame loop's pacing tests). -/
  | goalsDelayMs
  /-- `on` or `off`: whether the status bar shows when the settings file does not say (the
  product hides it; the suites keep it on, so their frames keep the bar). -/
  | statusBar
  /-- `1`: the children this process starts keep a crash handler they would inherit (a test's own,
  which answers a crash it causes on purpose: no report, no dialog), instead of having it reset as
  under a terminal's crash reporter (`Ideil.Rt.IO.spawn`). -/
  | keepCrashPorts
  /-- The name of one trust gate to leave open (`engine`, `lake`, `git`, `blueprint`, `tex`,
  `image`, `symbols`): the trust suites run the hostile project once per gate with that gate alone
  open and require their detectors to fire, so a detector that cannot fire is found. -/
  | trustHole
  /-- A file that gets one line per process IDEiL starts (the program as started and its working
  directory), whatever `PATH` holds: the trust suites' record of every start. -/
  | spawnLog
  /-- A fault to inject: `worker-hang-hello` (the engine's worker sleeps before it starts),
  `worker-exit-on-goals` (it exits on the first goals request), `blueprint-throws` (the blueprint
  command throws, for the loop's guard). -/
  | fault
  /-- How long `worker-hang-hello` sleeps, in milliseconds (default 60000). -/
  | faultHangMs
  /-- A file whose number the supervised engine's watchdog reads as its worker's memory in MB. -/
  | workerRssFake
deriving BEq, Inhabited

/-- Every hook, in declaration order. -/
def Hook.all : Array Hook :=
  #[.guiScript, .guiDemo, .guiShot, .guiShotMs, .guiShotDir, .guiShotCanvas, .guiQuitMs,
    .guiUnfocused, .guiInject, .guiBackground, .openUrl, .shell, .shellArgs, .guiTileShift,
    .guiSubptSample, .libraryCatalogue, .workerExe, .guiBin, .blueprintGenerator,
    .siteConLeche, .siteConRon, .siteKernelChecker, .trust, .toolchain, .guiNoDialogs,
    .webTestUrl, .webExternal, .docsBase,
    .goalsDelayMs, .statusBar, .keepCrashPorts, .trustHole, .spawnLog, .fault,
    .faultHangMs, .workerRssFake]

/-- What a build reads its hooks through: the value of each hook and the variable names to keep
out of the terminal panel's environment. -/
structure Table where
  /-- The hook's value; `none` when it is not set. -/
  read : Hook → IO (Option String)
  /-- The variables of the hooks, which the terminal panel's shell does not inherit. -/
  names : Array String

/-- The table of this process: `none` in the product (no hook is read); set once, before
anything else runs, by the test build's root (`Ideil.Rt.TestBuild.install`). -/
initialize table : IO.Ref (Option Table) ← IO.mkRef none

/-- Whether this process is the test build (a table is installed). -/
def isTestBuild : IO Bool := return (← table.get).isSome

/-- The value of hook `h`: always `none` in the product. -/
def get (h : Hook) : IO (Option String) := do
  match ← table.get with
  | some t => t.read h
  | none => return none

/-- Whether the test build's `trustHole` hook names `gate`: that one trust gate is then left open,
so the trust suites can show that their detectors fire when a gate is missing. Always `false` in
the product, which reads no hook. -/
def holeOpen (gate : String) : IO Bool := return (← get .trustHole) == some gate

/-- Whether hook `h` is `1`. -/
def flag (h : Hook) : IO Bool := return (← get h) == some "1"

/-- Hook `h` as a number, else `default` (unset, not a number, or the product). -/
def nat (h : Hook) (default : Nat) : IO Nat := return ((← get h).bind String.toNat?).getD default

/-- A unit test's stand-in for the steps of `Ideil.Rt.IO.writeDurable`: called with the step's
name (`"data"`, `"rename"`, `"dir"`) before it runs, it may throw to stand for a failure or a power
cut there. Set by the unit tests only (it is no environment variable); `none` in the apps. -/
initialize durableStandIn : IO.Ref (Option (String → IO Unit)) ← IO.mkRef none

/-- A unit test's stand-in for another program at the steps of `Ideil.Rt.IO.writeChecked`: called
with the step's name (`"found"`: the path was looked at, `"swap"`: the new text is written beside
it and about to take its name, `"inPlace"`: the file is open to be written in place) and the path,
it may create, change or remove files to stand for a program that writes at that moment. Set by
the unit tests only (it is no environment variable); `none` in the apps. -/
initialize saveStandIn : IO.Ref (Option (String → System.FilePath → IO Unit)) ← IO.mkRef none

/-- Whether the trust hook's `off` (workspace trust switched off, every folder runs everything) is
honoured: in the test build only. The product reads no trust hook at all: the records in the
settings folder decide. -/
def trustOffAllowed : IO Bool := isTestBuild

/-- The variables the terminal panel's shell must not inherit (none in the product, which reads
none of them). -/
def names : IO (Array String) := return ((← table.get).map (·.names)).getD #[]

/-- Whether a test build has a hook set, or trust switched off: the run is a test, not a user's.
The trust hook counts only when it is `off` (every suite names a trust file); the status bar's
does not count (every suite sets it). -/
def active : IO Bool := do
  unless ← isTestBuild do return false
  if (← get .trust) == some "off" then return true
  Hook.all.anyM fun h => if h == .trust || h == .statusBar then pure false else
    return (← get h).isSome

/-- What a test build's window and terminal titles end with while `active`: ` — test mode`
(else nothing). -/
def titleMark : IO String := return if ← active then " — test mode" else ""

end Ideil.Rt.TestHooks
