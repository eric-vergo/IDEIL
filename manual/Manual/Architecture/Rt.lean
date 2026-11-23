/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.Project.Build
import Ideil.Engine.Types
import Ideil.Rt.IO
import Ideil.Rt.CheckedWrite
import Ideil.Rt.Pty
import Ideil.Rt.Net
import Ideil.Rt.Proc
import Ideil.Rt.Interp
import Ideil.Rt.Signal
import Ideil.Rt.Sysroot
import Ideil.Rt.Qos
import Ideil.Rt.SharedRuntime
import Ideil.Rt.BuildHash

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "The Runtime Layer" =>
%%%
tag := "arch-rt"
htmlSplit := .never
%%%

`Ideil.Rt` is IDEiL's own runtime library: files and directories, processes and pipes, the clock
and the environment, pseudo-terminals, loopback sockets, process sampling — and, separately, an
interpreter for Lean's intermediate representation. It exists because IDEiL aims to be Lean as far
down as is reasonable. Instead of the toolchain's `IO.FS` and `IO.Process` (which sit on libuv and
C++), every operating-system call goes through a handful of C files of one-syscall wrappers, each
under a hundred lines, and every piece of *policy* — buffering, whole-file reads, UTF-8
validation, `mkdir -p`, recursive removal, environment merging, timeouts, line splitting, the
pty's write queue and close sequence — is Lean in this directory.

The rule is enforced, not hoped for: {file}`scripts/purity-check.sh` fails when any module under
{file}`Ideil/Rt/` names `IO.FS`, `IO.Process` or `Std.Internal`, and when any other module does so
without a row on the allow list of {file}`docs/PURITY.md`; the same gate keeps every C file under a
hundred lines and documented. See {ref "arch-overview-io"}[Where IO Happens].

# What Stays on the Lean Runtime
%%%
tag := "arch-rt-runtime"
%%%

Some things are the Lean runtime's on purpose, and the layer says so rather than pretending
otherwise:

* *Objects and allocation* — `ByteArray`, `String`, `Array` and their reference counting.
* *UTF-8 validation* — `String.fromUTF8?`, the runtime's own validator; IDEiL's
  {name}`Ideil.Rt.IO.firstInvalidUtf8` only finds the offending byte for the error message.
* *Errors* — the C side turns `errno` into an `IO.Error` with the runtime's own decoder, so
  messages read exactly like the toolchain's (`no such file or directory (error code: 2)`).
* *Tasks* — concurrent readers are `IO.asTask` threads with `prio := .dedicated` (a blocking
  `read` on a thread of its own), and the runtime's thread pool and `IO.sleep` stay.
* *Paths* — `System.FilePath` is plain Lean data.

# Files and Directories
%%%
tag := "arch-rt-files"
%%%

{name}`Ideil.Rt.IO.Fd` is an owned file descriptor with `openRead`, `openWrite` (truncating or
appending), `readSome`, `readToEnd`, `writeAll` (looping over short writes), `seek`, `stat` and
`close`; {name}`Ideil.Rt.IO.withFd` closes it whatever happens. On top of it:

: Whole files

  {name}`Ideil.Rt.IO.readFile` reads in one `read` of the file's size where it can and decodes
  UTF-8, failing with the byte offset of the first invalid byte;
  {name}`Ideil.Rt.IO.readBytes` returns the bytes; {name}`Ideil.Rt.IO.writeFile` and
  `writeBytes` truncate and write.

: Metadata

  {name}`Ideil.Rt.IO.stat` (kind, size, modification time to the nanosecond),
  {name}`Ideil.Rt.IO.mtime?`, `fileExists`, `isDir` — the last three answer rather than throw, so
  "does it exist" never needs a `try`.

: Directories

  {name}`Ideil.Rt.IO.listDir`, `mkdir`, {name}`Ideil.Rt.IO.mkdirAll`, `remove`,
  {name}`Ideil.Rt.IO.removeAll`, `rename`, and {name}`Ideil.Rt.IO.createTempDir` (a fresh
  directory under `$TMPDIR`).

: Control files

  A file IDEiL must read before a folder is trusted — a {file}`lean-toolchain`, a lakefile probe,
  elan's settings, a settings file — is read with {name}`Ideil.Rt.IO.readControl` (bytes, a
  {name}`Ideil.Rt.IO.ControlRead`: absent, refused with the reason, or the bytes) or
  {name}`Ideil.Rt.IO.readControlText`: only a regular file is read, decided without following a
  link and again on the open descriptor, opened without blocking
  ({name}`Ideil.Rt.IO.Fd.openNoFollow`, `O_NONBLOCK | O_NOFOLLOW`, open kind 4 of
  {file}`c/ideil_sys.c`), and at most a cap ({name}`Ideil.Rt.IO.controlFileMax`, 4 KiB, by default),
  so
  a FIFO, a device, a link or a huge file cannot stall the editor.
  {name Ideil.Rt.IO.Fd.readToEnd}`Fd.readToEnd` keeps a file
  read whole in one read as it is, without a copy.

Settings files are written whole to a temporary file of their own, flushed to the disk and renamed
over the target (see {ref "arch-project-config"}[Settings Files]); that policy lives with the
settings code, built from {name Ideil.Rt.IO.writeDurable}`Rt.IO.writeDurable` (a temporary name of
its own, created exclusively). Editor documents are written by
{name}`Ideil.Rt.IO.writeChecked` ({file}`c/ideil_save.c`): created exclusively where nothing is, or
written beside the recorded file and swapped with it in one step, the swap undone when the file it
moved aside is another one ({ref "arch-core-document"}[Files on Disk]).

# Processes
%%%
tag := "arch-rt-proc"
%%%

Both primitives are *ungated*: they ask no workspace trust, and are used directly only for
IDEiL's own tools and the user's own programs. A program that runs a folder's code starts through
{name}`Ideil.Rt.Permit.spawn` and {name}`Ideil.Rt.Permit.run`, which take the proof that workspace
trust allowed it ({api}`Ideil.Rt.Permit`; {ref "arch-project-trust"}[Workspace Trust]).

{name}`Ideil.Rt.IO.spawnUngated` starts a program from {name}`Ideil.Rt.IO.SpawnArgs`: the command
(looked up on `PATH` when it has no `/`), arguments, working directory, environment overrides
(`(k, some v)` sets a variable, `(k, none)` removes it) and, per standard stream, `null`,
`inherit` or `piped`. The {name}`Ideil.Rt.IO.Child` holds the parent's ends of the pipes and a
reference that records the exit status once the child is reaped, so
{name}`Ideil.Rt.IO.Child.kill` can never signal a recycled process id.
{name}`Ideil.Rt.IO.Child.tryWait` never blocks; `wait` does.

A child gets exactly the descriptors 0, 1 and 2 that its `SpawnArgs` name: every other descriptor
is close-on-exec, {name Ideil.Rt.IO.Stdio.inherit}`Stdio.inherit` hands on the parent's stream as
itself, every signal is at its
default action and none is blocked, and `spawn` closes every descriptor it opened when any step
fails. With {name Ideil.Rt.IO.SpawnArgs.ownGroup}`SpawnArgs.ownGroup` (builds and the resident
blueprint session) the child runs in a
process group of its own, led by a stopped `/bin/sleep` placeholder
({name Ideil.Rt.IO.Child.guard?}`Child.guard?`): when the
editor ends in any way, the group is orphaned with a stopped member, and the system sends it SIGHUP
and SIGCONT, which ends the child and everything it started; the placeholder is killed when the
child is reaped.

{name}`Ideil.Rt.IO.runUngated` is the common case — run to completion, capture both streams —
with an optional timeout after which the child is killed and reaped. Its readers are dedicated
threads, so
a child that fills one pipe while the parent reads the other cannot deadlock.
{name}`Ideil.Rt.IO.LineReader` splits a pipe into lines as they arrive (the build panel follows
`lake build` with it). A child's output is the project's to choose, so the reader is bounded: a
line longer than its `maxLine` (16 MiB) is returned cut, followed by
{name}`Ideil.Rt.IO.truncationMarker`, and the rest of it is dropped; each read is appended in
place and each byte searched for a newline once ({name}`Ideil.Rt.IO.LineCut.find`), so a long line
costs linear time. {name}`Ideil.Rt.IO.writePrivate` writes a file for this user only (mode 0600,
never through a symbolic link), as the crash-recovery copies need.
{name}`Ideil.Rt.IO.descendants` and {name}`Ideil.Rt.IO.killAll` find and
signal a process tree, which stopping a build or an engine needs: the grandchildren a worker
leaves behind (`lake`, `git`) are collected while they are still ours. Where a child may start
another while it is being ended (the Library's Cancel during a git fetch),
{name}`Ideil.Rt.IO.killTree` stops each process (SIGSTOP) before it lists that process's children
({name}`Ideil.Rt.IO.stopTree`), so the list is the whole tree, and then sends every stopped process
SIGKILL; listing first and signalling after would miss a child started in between.

```lean
open Ideil.Rt.IO in
/-- The current commit of the repository at `root`. -/
def ArchRt.gitHead (permit : Ideil.Rt.Permit .git)
    (root : System.FilePath) : IO (Option String) := do
  let args : SpawnArgs :=
    { cmd := "git", args := #["rev-parse", "HEAD"],
      cwd := some root,
      env := #[("GIT_OPTIONAL_LOCKS", some "0")] }
  let o? ← permit.run args (timeoutMs? := some 5000)
  return o?.bind fun o =>
    if o.exitCode == 0 then
      some o.stdout.trimAscii.toString
    else none
```

This is how IDEiL's git integration calls `git` (see {ref "arch-project-git"}[Git]); the example
is compiled with the manual, but, like every example on this page that touches the system, not run
while the manual is built.

{api}`Ideil.Rt.Signal`: every child {name}`Ideil.Rt.IO.spawnUngated` starts is registered with
{name}`Ideil.Rt.Signal.track`
(and forgotten when reaped): at an exit, and when a quit signal is not handled in time, each one
still running is ended, so no child outlives the app. {name}`Ideil.Rt.Signal.install` turns
SIGTERM, SIGHUP and SIGINT into a flag ({name}`Ideil.Rt.Signal.pending`) that the shells' loop
polls for an orderly quit; the C side is {file}`c/ideil_signal.c`, since a signal handler may run
only
async-signal-safe C.

{api}`Ideil.Rt.Sysroot`: IDEiL's own Lean toolchain is {name}`Ideil.Rt.sysroot`: `LEAN_SYSROOT`,
else elan's directory of the toolchain this binary was built with, else one
`lean --print-prefix` with that toolchain pinned, run in `/` and bounded at two seconds: no
program runs in the current folder, and a missing toolchain is reported, not fetched.

The clock is {name}`Ideil.Rt.IO.monoMs` (monotonic milliseconds; `monoNanos` for nanoseconds),
and {name}`Ideil.Rt.IO.environ` and `getEnv` read the process's own environment.

{name}`Ideil.Rt.Proc.sample` reads a process's resident memory and CPU time from the system's task
information in this process ({file}`c/ideil_procinfo.c`), and {name}`Ideil.Rt.Proc.psSample` from
one
`ps -o rss=,time=` run where that answers nothing. The supervised engine's watchdog samples its
worker every three seconds with the first, so an idle editor starts no process to do it; the
engine test tool reads the same numbers through `ps` in its memory checks.

# Scheduling Classes and Crash Ports
%%%
tag := "arch-rt-qos"
%%%

macOS schedules by quality-of-service class, and under load the higher classes keep the
performance cores. {api}`Ideil.Rt.Qos` gives IDEiL's threads and children the class of what they
do; the system's rules decide how:

: The editor's loop

  The Lean thread that runs the terminal's or the GUI's loop asks for user-interactive
  ({name}`Ideil.Rt.Qos.setSelf`) at start-up. (AppKit already gives the GUI's main thread that
  class.)

: Builds

  A build the user starts (F7, Build, Blueprint: Build, Rebuild (force), Build and Serve) runs at
  the normal priority, as a build typed in a terminal does. The builds IDEiL starts by itself (a
  blueprint rebuild on save or on opening a stale site, the Library's and the code site's builds)
  are spawned with a utility clamp ({name}`Ideil.Rt.IO.SpawnQos`, {name}`Ideil.Project.buildQos`),
  which
  every process they start inherits. A clamp is the only class a spawn can set: it can lower a
  child, never raise it. So the resident blueprint session keeps the class it was started at: a
  build the user starts replaces a session an automatic build started.

: The engine worker

  A thread's class can be set only by the thread itself, the threads the Lean runtime starts for
  tasks (where elaboration runs) begin without one, and a process that is not an application in
  front is capped at the default class. So the worker cannot ask for user-initiated; instead it
  sets every one of its threads to a priority relative to the default class
  ({name}`Ideil.Rt.Qos.threads`, Mach's precedence policy): user-initiated's priority while its
  file is active, utility's while it is parked, re-applied every
  {name}`Ideil.Rt.Qos.periodMs` milliseconds so that the runtime's later threads follow
  ({name}`Ideil.Rt.Qos.keepWorkerClass`). The parent parks and unparks it with SIGUSR1 and SIGUSR2
  ({name}`Ideil.Rt.Qos.parkSignal`; {name Ideil.Engine.Engine.setParked}`Engine.setParked`), which
  reach it at once even while its
  reader thread is busy. The process's main thread, which in a Lean program only waits for the
  thread that runs `main`, is left alone: a waiting thread lends its priority to the one it waits
  for, so the reader thread of a parked worker stays at the default class's priority.

Every child is also started clear of a terminal's crash reporter. A process inside VS Code's
terminal has a task-level `EXC_CRASH` handler (Crashpad), which children inherit across fork and
exec, so a child that aborts — a worker on a runaway recursion — would leave a memory dump of up
to 2 GiB. When {name}`Ideil.Rt.IO.spawnUngated` finds such a handler on its own task
({file}`c/ideil_spawn.c`),
it resets the child's crash, resource and guard exception ports, and the crash falls through to
the system's small report; started from Finder or the Dock there is no such handler and nothing
changes. The test suites do the same for their whole process tree with
{file}`scripts/crashpad_off.py`.

# Pseudo-Terminals
%%%
tag := "arch-rt-pty"
%%%

{name}`Ideil.Rt.Pty` runs a program on a pseudo-terminal for the terminal panel. The C side
({file}`c/ideil_pty.c`) opens the pair, forks a child that becomes a session leader with the slave
as its
controlling terminal — so Ctrl-C in the line discipline is a `SIGINT` to the foreground job, as in
any terminal — and wraps the window-size call and `poll(2)`. Everything else is Lean:

* {name}`Ideil.Rt.Pty.resolveProgram` looks a program up on `PATH`; the child's environment is
  passed whole.
* Writes are queued. The master accepts only about a kilobyte of input at a time, so
  {name}`Ideil.Rt.Pty.write` queues the bytes and writes what the master accepts now, and the shell
  calls {name}`Ideil.Rt.Pty.flush` each tick while bytes are pending. Nothing ever blocks the UI
  thread: the master is non-blocking only so that a write larger than the free space returns short,
  and reads are issued only after `poll` reports the master readable.
* {name}`Ideil.Rt.Pty.readAvailable` answers the bytes ready now, nothing, or end of stream (an
  empty read, or the `EIO` a master reports once the last slave descriptor closes).
* {name}`Ideil.Rt.Pty.busy` says whether a program other than the shell holds the terminal (the
  foreground process group is not the shell's); the editor then asks before quitting.
* {name}`Ideil.Rt.Pty.close` closes the master (a `SIGHUP` to the session), waits a grace period,
  then sends `SIGKILL` and reaps the child.

{name}`Ideil.Rt.poll` itself is general: up to 64 descriptors, each waited on for input or output,
with hang-ups and errors reported as ready so a reader sees the end of the stream.

# Loopback Sockets
%%%
tag := "arch-rt-net"
%%%

{name}`Ideil.Rt.Net.listen` opens a TCP socket on `127.0.0.1` — loopback only, by construction —
at a given port or a free one, and {name}`Ideil.Rt.Net.accept` returns a pending connection or
`none`. A connection is an ordinary {name}`Ideil.Rt.IO.Fd`, read and written with the same calls
as a file; the C side gives it ten-second read and write timeouts, so a stalled client frees its
thread. The in-process web server ({ref "arch-project-serve"}[Serving Sites]) is built on these two
calls.

# The IR Interpreter
%%%
tag := "arch-rt-interp"
%%%

{api}`Ideil.Rt.Interp` is an interpreter for `Lean.IR`, the compiler's intermediate representation,
written in Lean. Given an environment and the name of a declaration, it looks up the IR lazily
({name}`Ideil.Rt.Interp.findDecl?`: the file's own IR and that of the imported modules) and runs
it:

* Values ({name}`Ideil.Rt.Interp.Value`) are immutable: every unsigned scalar, `Bool`, `Char`,
  enumeration tag and `Nat` is a number; constructor objects carry their fields and a scalar area
  laid out with the same offset arithmetic as `lean.h`; closures are partial applications.
  Reference-counting instructions are no-ops, and a destructive update just rebinds the variable,
  which the IR guarantees is unshared.
* A call in tail position does not grow the native stack: the evaluator returns the call and a
  loop performs it. Other calls count against a depth limit, and every step against a *fuel*
  limit ({name}`Ideil.Rt.Interp.Config`), so an interpreted loop always ends.
* Zero-parameter declarations — constants and closed terms — are evaluated once and cached.
* `@[extern]` declarations are implemented by a table of pure functions keyed by the Lean name of
  the declaration ({api}`Ideil.Rt.Interp.Prim`: numbers, strings, arrays, byte arrays and the like);
  anything not in it is reported as unsupported rather than guessed.

{name}`Ideil.Rt.Interp.evalConst` and {name}`Ideil.Rt.Interp.evalString` run a zero-parameter
declaration. Here the interpreter evaluates a definition of this page:

```lean (name := rtInterpEx)
def ArchRt.demo : String :=
  let xs := (List.range 10).map fun x => x * x
  s!"{xs.foldl (· + ·) 0} from {xs.length} squares"

open Lean Elab Command in
#eval show CommandElabM Unit from do
  let env ← getEnv
  match Ideil.Rt.Interp.evalString env ``ArchRt.demo with
  | .ok s => logInfo m!"interp: {s}"
  | .error _ => logInfo "unsupported"
```

```leanOutput rtInterpEx
interp: 285 from 10 squares
```

The embedded engine uses it to show `#eval` results: once a file is fully checked, each `#eval t`
is re-elaborated as a `String`-valued definition and run here, and a result that agrees with Lean's
own output is marked `interp:`. Anything the interpreter does not support — IO, an unknown
primitive, running out of fuel — is skipped silently, so Lean's own answer always stands. The
display is on in the editor (`IDEIL_INTERP=off` turns it off) and off in the command-line engine
tool. The interpreter is the first piece of a longer plan, a Lean-written backend; today its value
is that IDEiL can execute Lean code without the native compiler.

# Testing
%%%
tag := "arch-rt-tests"
%%%

`ideil-rt-test` ({file}`LeanTests/Rt.lean`) exercises the file and process calls against the real
system: `mkdirAll`, reads and writes of small and large files, `stat`, the UTF-8 error with its
offset, `rename`, `listDir`, `removeAll`, the error for a missing file, `run` with a working
directory, an environment, a timeout and a missing program, and line-by-line reading of a child's
output. The unit suite runs real programs on pseudo-terminals (and closes and reaps every one),
and the engine suite tests the `ps` time parser. `ideil-interp-test` ({file}`LeanTests/Interp.lean`)
elaborates the fifty programs of {file}`tests/interp/corpus.lean`, evaluates each with Lean's own
evaluator and with the interpreter, and fails when fewer than 45 agree.
{file}`LeanTests/SpawnClass.lean`
(in the engine suite) reads the priorities of a build, a parked and an active worker and of
clamped children with `ps`; {file}`tests/pty/test_spawn_attrs.py` installs a stand-in crash reporter
and checks that an aborting worker reaches it no more.

# Modules
%%%
tag := "arch-rt-modules"
%%%

: {api}`Ideil.Rt.IO`

  Descriptors, files, directories, metadata, the environment, the clock, processes, pipes, line
  reading, process trees.

: {api}`Ideil.Rt.CheckedWrite`

  The one writer of a user's file: what is at the path ({name}`Ideil.Rt.IO.observe`), and the
  create, the swap and the write in place that follow the save decision
  ({name}`Ideil.Rt.IO.writeChecked`, {file}`c/ideil_save.c`).

: {api}`Ideil.Rt.Pty`

  Pseudo-terminals and `poll(2)`.

: {api}`Ideil.Rt.Qos`

  The threads' scheduling classes and the worker's park signals.

: {api}`Ideil.Rt.Net`, {api}`Ideil.Rt.Proc`

  Loopback listen and accept; a process's memory and CPU time.

: {api}`Ideil.Rt.SharedRuntime`

  The sha256 of a file and the image that holds the Lean runtime, for the shared-runtime worker's
  check ({ref "arch-engine-shared-runtime"}[The Shared-Runtime Worker]).

: {api}`Ideil.Rt.BuildHash`

  The sha256 of the toolchain's files while IDEiL compiles ({name}`Ideil.Rt.BuildHash.sha256Files`),
  behind the build-time pins of the checker programs and the runtime libraries.

: {api}`Ideil.Rt.TestHooks`, {api}`Ideil.Rt.TestBuild`

  The test hooks (step scripts, injected input, the URL program, the terminal panel's shell, shots,
  background instances, trust switched off), read through a table that only the test build's roots
  fill; the one module that names their variables, which the product does not link
  ({ref "arch-gui-launch"}[Launch and the Bundle]).

: {api}`Ideil.Rt.Interp`, {api}`Ideil.Rt.Interp.Env`, {api}`Ideil.Rt.Interp.Eval`,
{api}`Ideil.Rt.Interp.Prim`,
  {api}`Ideil.Rt.Interp.Value`

  The IR interpreter: configuration and declaration lookup, the evaluator, the primitive table,
  run-time values.
