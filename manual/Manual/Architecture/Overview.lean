/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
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
%%%

This chapter is the map: the programs IDEiL consists of and the processes they start, the layers of
its code, the one rule its user interface is built around, the threads, and where — and how
little — it talks to the operating system outside Lean.

# Three Programs
%%%
tag := "arch-overview-programs"
%%%

IDEiL is one Lake package that builds three programs from one code base:

: `ideil` — the terminal editor (`Main.lean`)

  Runs in any terminal: raw mode, escape sequences out, key and mouse sequences in.

: `ideil-gui` — the macOS app (`IdeilGui/Main.lean`)

  The same editor in a native window, drawn with raylib and AppKit, with the pixel chrome, web
  views for blueprints and the manual, and rendered math. The app bundle `IDEiL.app` is this
  program. Started as `ideil-gui --viewer <url>` it is only a web view, which the terminal editor
  uses to show a site ({ref "arch-sites-viewer"}[The Viewer for the Terminal Editor]).

: `ideil-engine` — the engine worker and tool (`EngineMain.lean`)

  With `--serve`, the process in which the default engine elaborates Lean; otherwise a
  command-line tool that runs one engine query on a file, which the engine tests use
  ({ref "arch-engine-tool"}[The `ideil-engine` Tool]).

Around them, the editor starts and supervises other programs, each only through IDEiL's own
process layer ({ref "arch-rt-proc"}[Processes]) and never on the UI thread:

```
  ideil / ideil-gui ──┬── ideil-engine --serve      the supervised engine's worker
   (one process,      ├── lean --server             the external engine
    one UI thread)    ├── lake …                    setup-file, env, build, exe vbp build [--resident]
                      ├── git …                     status, diff, show, commit
                      ├── $SHELL on a pty           the terminal panel
                      ├── con-leche, leanchecker    the verified re-check after a save
                      ├── ps, sysctl, pgrep         watchdog samples, process trees
                      └── ideil-gui --viewer        (terminal editor only) a site in a window
```

and serves sites over loopback HTTP from inside its own process
({ref "arch-project-serve"}[Serving Sites]).

# The Layers
%%%
tag := "arch-overview-layers"
%%%

The code is a stack of Lean libraries, by directory:

: `Ideil.Core`, `Ideil.Edit`

  The text buffer, undo, files, small shared helpers, the regular-expression engine; editing
  operations, Unicode abbreviations, the line diff.
  {ref "arch-core"}[The Text Core], {ref "arch-regex"}[Regular Expressions],
  {ref "arch-edit"}[Editing Operations].

: `Ideil.Lang`

  Languages, the Lean lexer and six others, declaration heads, the math scanner, TeX as Unicode.
  {ref "arch-lang"}[Languages and Lexers].

: `Ideil.Term`

  The screen model and its GUI layers, display width, terminal output and input, the terminal
  emulator. {ref "arch-term"}[The Terminal Layer].

: `Ideil.Rt`

  IDEiL's own runtime calls over small C shims, and the IR interpreter.
  {ref "arch-rt"}[The Runtime Layer].

: `Ideil.Engine`, `Ideil.Kernel`

  The engine interface and its three implementations; the kernel route and the verified re-check.
  {ref "arch-engine"}[The Engines], {ref "arch-kernel"}[Kernel Checks].

: `Ideil.Project`

  Workspaces and Lake, builds, files and search, git, settings; blueprints, the site server, the
  viewer. {ref "arch-project"}[Project Services], {ref "arch-sites"}[Blueprints, Sites and the
  Viewer].

: `Ideil.UI`

  The editor: its state, the reducer, commands and key maps, the views and the pixel chrome, and the
  shell loop the terminal and the GUI share. {ref "arch-ui"}[The User Interface].

: `IdeilGui`

  The macOS shell: the backend over raylib and AppKit, the frame loop, menus, web views.
  {ref "arch-gui"}[The GUI Shell].

The direction of dependency is, by and large, down this list: the core knows nothing of terminals,
the lexers nothing of engines, the engines nothing of the user interface. The exceptions are few
and worth knowing if you reuse a part. The decoder's `Event` type in `Ideil.Term.Input` carries the
user interface's message type, so it imports `Ideil.UI.AppMsg`, and with it `Ideil.Edit.Abbrev`,
which uses its `Key`. `Ideil.Edit.Run` is a command handler and imports the reducer's state.
`Ideil.Core.Document` reads and writes files through `Ideil.Rt.IO`. Several modules of
`Ideil.Project` read and write files whose formats are user-interface data types (`UIConfig`,
`Session`, `ThemeSpec`, the file tree's entries). `Ideil.Engine` and `Ideil.Kernel` refer to each
other's types (`Ideil.Kernel.Types` exists so that the engine can name the kernel's results without
a cycle). The chapters point these out where they matter.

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
event ({name}`Ideil.UI.AppMsg` inside `Event.app`), and so does everything else the outside world
has to say.

```
           ┌────────────────────────── shell (IO) ──────────────────────────┐
  input ──▶│ events ──▶ update ──▶ commands ──▶ run them ──▶ jobs (tasks)    │
  (keys,   │   ▲         (pure)                                │            │
   mouse,  │   └──────────── answers (Event.app) ◀─────────────┘            │
   ticks)  │ state ──▶ view (pure) ──▶ Screen ──▶ ANSI │ pixels ──▶ output   │
           └─────────────────────────────────────────────────────────────────┘
```

The terminal editor and the macOS app are two shells around the same reducer and the same views,
sharing the loop itself (`Ideil.UI.App`: {name}`Ideil.UI.runWith`, {name}`Ideil.UI.tickOnce`,
{name}`Ideil.UI.runCmds`). What differs is a {name}`Ideil.UI.Platform` — the clipboard, the
window title, the font size, the native file dialogs, the web views — and how input is read and a
frame is drawn.

```lean (name := overviewReducerEx)
open Ideil.Core Ideil.Term Ideil.UI in
#eval
  let s := State.ofDoc
    { buf := Buffer.ofString "def x := 1" }
  let (s, c1) := s.update (.key .endKey)
  let (s, c2) := s.update (.key (.char '0'))
  let (_, c3) := s.update (.key (.ctrl 's'))
  (s.buf.toString, c1.map reprStr, c2.map reprStr,
   c3.map reprStr)
```

```leanOutput overviewReducerEx (whitespace := Lean.Elab.Tactic.GuardMsgs.WhitespaceMode.lax)
("def x := 10", #[],
 #["Ideil.UI.Cmd.docChanged", "Ideil.UI.Cmd.setTitle \"IDEiL - untitled.lean*\""],
 #["Ideil.UI.Cmd.save"])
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
* the site server runs an accept loop and one task per connection.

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
  import closure is the core library, `Std`, and IDEiL's own pure modules. (This rule is kept by
  the structure of the code — the user interface has its own copies of a few small types, such as
  diagnostic severities, so that it does not need the engine's — rather than by a gate.)
* *File, process, socket and pty calls* go through `Ideil.Rt` and its three C files of one-syscall
  wrappers (with a fourth, `c/ideil_term.c`, for the terminal's raw mode and signals) ({ref "arch-rt"}[The Runtime Layer]); the policy is Lean.
* The toolchain's own IO (`IO.FS`, `IO.Process`, `Std.Internal`) appears in a handful of named
  places, each with its reason, on the allow list of `docs/PURITY.md`: the external engine's pipes
  to `lean --server` (whose LSP framing the toolchain types on its streams), the terminal's output
  stream, `realpath(3)`, and capturing a library's printed output.
* The *GUI's native layer* — raylib, AppKit, WebKit — is C and Objective-C behind Lean bindings, in
  files kept under a hundred lines each.

`scripts/purity-check.sh` enforces all of it: no runtime IO under `Ideil/Rt/`, no use elsewhere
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
The user-interface and GUI-shell chapters are being rewritten together with that code and are
placeholders for now.
