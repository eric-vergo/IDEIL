/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.UI.App

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "The Overall Picture" =>
%%%
tag := "arch-overview"
htmlSplit := .never
%%%

This chapter is the map: the programs IDEiL consists of and the processes they start, the layers of
its code, the one rule its user interface is built around, the threads, and where — and how
little — it talks to the operating system outside Lean.

# Three Programs
%%%
tag := "arch-overview-programs"
%%%

IDEiL is one Lake package that builds three programs from one code base:

: `ideil` — the terminal editor ({file}`Main.lean`; its body is {api}`Ideil.Cli`)

  Runs in any terminal: raw mode, escape sequences out, key and mouse sequences in.

: `ideil-gui` — the macOS app ({file}`IdeilGui/Main.lean`)

  The same editor in a native window, drawn with raylib and AppKit, with the pixel chrome, web
  views for blueprints and the manual, and rendered math. The app bundle `IDEiL.app` is this
  program. Started as `ideil-gui --viewer <url>` it is only a web view, which the terminal editor
  uses to show a site ({ref "arch-sites-viewer"}[The Viewer for the Terminal Editor]).

: `ideil-engine` — the engine worker and tool ({file}`EngineMain.lean`)

  With `--serve`, the process in which the default engine elaborates Lean; otherwise a
  command-line tool that runs one engine query on a file, which the engine tests use
  ({ref "arch-engine-tool"}[The `ideil-engine` Tool]).

The terminal editor and the app are each built twice from the same modules: as the *product*
(`ideil-product`, `ideil-gui-product`; roots {file}`ProductMain.lean`,
{file}`IdeilGui/ProductMain.lean`), which
is what the bundle ships, and as the *test build* (`ideil`, `ideil-gui`; the roots above), which
also honours the test hooks the suites drive it with: step scripts, injected input, a URL program,
the terminal panel's shell, shots and background instances. The product reads none of them and
does not contain their names ({ref "arch-gui-launch"}[Launch and the Bundle]).

Around them, the editor starts and supervises other programs, each only through IDEiL's own
process layer ({ref "arch-rt-proc"}[Processes]) and never on the UI thread:

```
  ideil / ideil-gui ─┬─ ideil-engine --serve  engine worker
  (one process,      ├─ lean --server         external engine
   one UI thread)    ├─ lake …                setup, builds, vbp
                     ├─ git …                 status, diff, commit
                     ├─ $SHELL on a pty       terminal panel
                     ├─ con-leche, …          re-check on save
                     ├─ ps, sysctl, pgrep     watchdog, trees
                     └─ ideil-gui --viewer    sites (terminal)
```

and serves sites over loopback HTTP from inside its own process
({ref "arch-project-serve"}[Serving Sites]).

# The Layers
%%%
tag := "arch-overview-layers"
%%%

The code is a stack of layers, one directory each (the user interface's directory holds two):

```
                Main · EngineMain · IdeilGui.Main        the executables
                              │
                          IdeilGui                       the macOS shell
                              │
     Ideil.UI.App · Ideil.UI.EngineBridge · …Launch      the shell loop
                              │
                        Ideil.Project                    project services
                ┌─────────────┴────────────┐
          Ideil.UI (core)             Ideil.Engine
                │                          │
           Ideil.Edit                 Ideil.Kernel
           ┌────┴────┐                     │
      Ideil.Lang  Ideil.Term           Ideil.Rt
           └────┬────┘                     │
           Ideil.Core ◀────────────────────┘
```

: `Ideil.Core`

  The text buffer, undo, the document record and its file rules, small shared helpers, the
  regular-expression engine. {ref "arch-core"}[The Text Core], {ref "arch-regex"}[Regular
  Expressions].

: `Ideil.Lang`, `Ideil.Term`

  Languages, the Lean lexer and six others, declaration heads, the math scanner, TeX as Unicode,
  the abbreviation table; the screen model and its GUI layers, display width, terminal output, keys
  and input decoding, the terminal emulator. {ref "arch-lang"}[Languages and Lexers],
  {ref "arch-term"}[The Terminal Layer].

: `Ideil.Edit`

  Editing operations on buffers: Unicode abbreviations, indentation, comments, line and word
  operations, bracket matching, the line diff. {ref "arch-edit"}[Editing Operations].

: `Ideil.UI`, the core

  The editor: its state and events ({ref "arch-ui-state"}[State and Events]), the reducer and its
  command handlers, commands and key maps ({ref "arch-ui-reducer"}[The Reducer and Commands]), the
  features ({ref "arch-ui-editing"}[Editing and Navigation],
  {ref "arch-ui-workspace"}[Around the Editor]), the views
  ({ref "arch-ui-views"}[Layout and Cell Views]), the pixel chrome and hit testing
  ({ref "arch-ui-chrome"}[Pixel Chrome and Hit Testing]), themes and the math preview. Pure.
  {ref "arch-ui"}[The User Interface] is the map.

: `Ideil.Rt`

  IDEiL's own runtime calls over small C shims, and the IR interpreter.
  {ref "arch-rt"}[The Runtime Layer].

: `Ideil.Kernel`, {api}`Ideil.Engine`

  The kernel route and the verified re-check; the engine interface and its three implementations,
  which hand the kernel what they elaborated. {ref "arch-kernel"}[Kernel Checks],
  {ref "arch-engine"}[The Engines].

: `Ideil.Project`

  Workspaces and Lake, builds, files and search, git, settings, sessions and themes on disk;
  blueprints, the site server, the viewer. {ref "arch-project"}[Project Services],
  {ref "arch-sites"}[Blueprints and Sites].

: The shell loop: {api}`Ideil.UI.App`, {api}`Ideil.UI.EngineBridge`, {api}`Ideil.UI.Launch`

  The loop the terminal and the GUI share, which carries out the reducer's commands with the
  project services, and the engine bridge. {ref "arch-ui-shell"}[The Shell Loop and the Engine
  Bridge].

: {api}`IdeilGui`

  The macOS shell: the backend over raylib and AppKit, the threads and the frame loop
  ({ref "arch-gui"}[The GUI Shell]), rendering and input ({ref "arch-gui-render"}[GUI Rendering
  and Input]), menus and web views ({ref "arch-gui-native"}[Web Tabs and Native
  Integration]), and the stub backend and scripted runs ({ref "arch-gui-testing"}[Testing the
  GUI]).

The rule is that a module imports only modules of its own layer and of the layers below it along
the lines of the picture: no import goes upwards, and no two layers import each other. The left
column is pure Lean (the terminal layer's raw mode aside), so the user interface's core can be built
and tested with no runtime, engine or file system in it; the right column is where IDEiL meets the
operating system and the elaborator; the project services may use both, since they read and write
the user interface's own formats (settings, sessions, themes, the search's hits), and the shell
loop on top joins the reducer to them. The table of layers is {file}`scripts/layers.txt` and the
gate is
{file}`scripts/layer-check.sh`, a stage of the QA suite: it fails on an upward import, a cycle
between
layers, a module the table does not place, and an import of the `Lean` library anywhere in the user
interface's core. The table has no exceptions.

Two names do not follow their module, so that their many users did not have to change: the
reducer's {name}`Ideil.Term.Event` is defined in the user interface's {api}`Ideil.UI.Event`, since
one
of its cases carries the user interface's message type (the terminal's decoder produces the
narrower {name}`Ideil.Term.InputEvent`); and {name}`Ideil.Core.Document.load` and `save` are
defined in {api}`Ideil.Project.Document`, since they do IO. The chapters point these out where they
matter.

# The Pure Reducer
%%%
tag := "arch-overview-reducer"
%%%

The user interface never performs an effect. Its whole behaviour is one function,

```
  update : State → Event → State × Array Cmd
```

({name}`Ideil.UI.State.update`). A key press, a mouse event, a resize, a clock tick or the answer
of a background job is an {name}`Ideil.Term.Event`; `update` turns the current
{name}`Ideil.UI.State` and the event into the next state and a list of {name}`Ideil.UI.Cmd`
values — save, quit, put this on the clipboard, open this file, start a build, run this
asynchronous job ({name}`Ideil.UI.AppJob`: list a directory, search the project, run git, serve a
site, load a session, …) — which a thin *shell* carries out. A job's answer comes back as one more
event ({name}`Ideil.UI.AppMsg` inside {name Ideil.Term.Event.app}`Event.app`), and so does
everything else the outside world
has to say.

```
  input ─▶ Event ─▶ update ─▶ State′ + Cmds ─▶ the shell runs
  (keys,     ▲      (pure)                    the Cmds (IO)
   mouse,    │                                     │
   ticks)    └──── Event.app ◀─── jobs (tasks) ◀───┘

  State ─▶ views (pure) ─▶ Screen ─▶ ANSI text, or pixels
```

The terminal editor and the macOS app are two shells around the same reducer and the same views,
sharing the loop itself ({api}`Ideil.UI.App`: {name}`Ideil.UI.runWith`, {name}`Ideil.UI.tickOnce`,
{name}`Ideil.UI.runCmds`). What differs is a {name}`Ideil.UI.Platform` — the clipboard, the
window title, the font size, the native file dialogs, the web views — and how input is read and a
frame is drawn.

```lean (name := overviewReducerEx)
open Ideil.Core Ideil.Term Ideil.UI in
#eval do
  let s := State.ofDoc
    { buf := Buffer.ofString "def x := 1" }
  let (s, c1) := s.update (.key .endKey)
  let (s, c2) := s.update (.key (.char '0'))
  let (_, c3) := s.update (.key (.ctrl 's'))
  IO.println s.buf.toString
  for (k, cs) in [("End", c1), ("0", c2), ("Ctrl-S", c3)] do
    IO.println s!"{k}: {cs.map reprStr}"
```

```leanOutput overviewReducerEx
def x := 10
End: #[]
0: #[Ideil.UI.Cmd.docChanged, Ideil.UI.Cmd.setTitle "IDEiL - untitled.lean*"]
Ctrl-S: #[Ideil.UI.Cmd.save]
```

Moving the cursor asks for nothing; typing a character asks the shell to tell the engine and to
retitle the window (the document is now modified); Ctrl-S asks it to save. The reducer itself
wrote nothing to disk.

The rule buys three things. *Testability*: the editor's behaviour is tested by feeding events to
`update` and comparing states, commands and frames, with no terminal and no window — the bulk of
IDEiL's tests work this way ({ref "arch-testing"}[The Test System]). *Two shells for the price of
one*: every feature written for the reducer works in the terminal and in the app. *Responsiveness
by construction*: since `update` cannot block, nothing it does can freeze the window; slow work is
a job by definition.

The engines are connected by *hooks* rather than commands ({name}`Ideil.UI.Hooks`): once per tick
the shell hands the state to the engine bridge, which notices edits and cursor moves, talks to the
engine on its own tasks, and returns updates that the shell merges into the state. The bridge
belongs to the user interface's layer and is described with it.

# Threads
%%%
tag := "arch-overview-threads"
%%%

One thread owns the state: the UI thread, which runs the loop. Each iteration reads the input (the
terminal editor waits at most 100 ms on standard input, which is its clock tick; the app runs one
iteration per frame), collects the answers of finished jobs and the terminal panel's output, feeds
everything through `update`, runs the commands, polls the engine hooks, and draws the frame.
Everything that can take time runs elsewhere:

* each asynchronous job is a task that answers with exactly one event, collected by the loop when it
  has finished;
* the engine bridge runs engine mutations one at a time, and goal requests one at a time tagged with
  what they were asked for, so that a late answer for an old cursor position is dropped;
* each engine runs its own tasks — the embedded engine's reporters and requests, the out-of-process
  engines' readers, stderr readers and waiters, the supervised engine's watchdog;
* builds pump their output on two tasks and wait for the exit on a third;
* the site server runs an accept loop and one task per connection, at most 32 at a time.

Tasks that block in a system call (a `read` on a pipe, a `poll`) are created with
`prio := .dedicated`, so they get a thread of their own instead of tying up the runtime's pool.
State shared across threads is an `IO.Ref`, written by one side and read by the other, or held
under a mutex where several write (the engines' write lock). Every wait has a bound: a query to an
engine, a subprocess run, a shutdown.

# Where IO Happens
%%%
tag := "arch-overview-io"
%%%

IDEiL aims to be Lean all the way down to the system calls, and keeps account of where it is not.

* The *reducer and the views* do no IO at all, and import neither `Lean.*` nor the engines: their
  import closure is the core library, `Std`, and IDEiL's own pure modules. The layer gate checks
  it: the user interface's core may import only the pure layers, and nothing it imports,
  transitively, may come from the `Lean` library or from the runtime, kernel, engine and project
  layers. (The user interface has its own copies of a few small types, such as diagnostic
  severities, so that it does not need the engine's.)
* *File, process, socket and pty calls* go through `Ideil.Rt` and its three C files of one-syscall
  wrappers, with a fourth, {file}`c/ideil_term.c`, for the terminal's raw mode and signals
  ({ref "arch-rt"}[The Runtime Layer]); the policy is Lean.
* The toolchain's own IO (`IO.FS`, `IO.Process`, `Std.Internal`) appears in a handful of named
  places, each with its reason, on the allow list of {file}`docs/PURITY.md`: the external engine's
  pipes
  to `lean --server` (whose LSP framing the toolchain types on its streams), the terminal's output
  stream, `realpath(3)`, and capturing a library's printed output.
* The *GUI's native layer* — raylib, AppKit, WebKit — is C and Objective-C behind Lean bindings, in
  files kept under a hundred lines each.

{file}`scripts/purity-check.sh` enforces all of it: no runtime IO under {file}`Ideil/Rt/`, no use
elsewhere
beyond the allow list's count per file, every C file under a hundred lines and in the ledger, every
non-Lean file documented down to its functions. The ledger is published as the
{ref "non-lean-surface"}[Non-Lean Surface] part of this manual.

# The Chapters
%%%
tag := "arch-overview-chapters"
%%%

The chapters that follow go up the stack, one subsystem each. Every chapter says what the subsystem
is for, its data types and their invariants, how control and data flow through it, why it is
designed that way, how to use it from your own code (the examples are compiled, and most are run,
when this manual is built), its limits and how it is tested, and ends with the list of its modules.
The user interface and the GUI shell take several chapters each, each part opening with a map of
its chapters.
