/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.UI.App
import Ideil.UI.EngineBridge

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "The Shell Loop and the Engine Bridge" =>
%%%
tag := "arch-ui-shell"
htmlSplit := .never
%%%

Everything so far was pure. This chapter is about the modules where the effects happen: the loop
that both front ends run, which reads input, feeds the reducer, carries out its commands and
presents frames; the jobs that run the reducer's requests on other threads; the terminal front
end; and the *engine bridge*, which connects the editor to an engine without letting the reducer,
or the thread it runs on, wait for one. They sit in their own layer above the project services
({ref "arch-overview-layers"}[The Layers]), and the reducer cannot import them.

# The Loop
%%%
tag := "arch-ui-shell-loop"
%%%

A {name}`Ideil.UI.Shell` is the loop's state around the pure state: the last frame presented
(`none` forces a full repaint), whether something may have changed since, the running jobs, the
last press for counting double clicks, the pending recovery-copy writes, the terminal panel's
running shell, and the GUI's own bookkeeping (the title shown, the pointer's shape, the font size).
One iteration is {name}`Ideil.UI.tickOnce`:

```
  readInput               the front end's events
  drainJobs               answers of finished jobs
  drainTerminal           the terminal panel's output
  applyEvents             the tick, then each event through
                          update, and runCmds on its commands
  (quit?)                 end the panel's shell, write the
                          recovery copies (hot exit) or
                          remove them (Discard), stop
  afterTick               tell the engine about an edit,
                          schedule the recovery copy, compare
                          the active tab with the disk, poll
                          the engine hooks
  prepareFrame, present   the caches; the front end draws
```

{name}`Ideil.UI.runWith` repeats it until quit, as a loop rather than a recursion, so a long
session does not grow the stack. Everything the two front ends share is here; what differs is a
{name}`Ideil.UI.Platform` — the clipboard, the title, the crash-recovery hook, the font size, the
native dialogs, the web tabs — and the two functions passed in to read input and present a frame.

The clock tick goes first in every iteration, so that the reducer sees the time before the events
of that time. Mouse presses are stamped with their click count on the way in
({name}`Ideil.UI.stampClicks`): presses on the same cell within 350 ms count up to three, which
is how the reducer knows a double or triple click without a clock of its own.

```lean (name := uiClicksEx)
open Ideil.Core Ideil.Term Ideil.UI in
#eval
  let sh : Shell := { st := State.ofDoc {} }
  let m : Mouse := { kind := .press, button := .left,
                     col := 5, row := 2 }
  let presses := [(1000, m), (1200, m), (1400, m),
    (1500, m), (2500, m), (2600, { m with col := 6 })]
  let step := fun ((sh, out) : Shell × List Nat) (t, m) =>
    let (sh, m) := stampClicks sh t m
    (sh, out ++ [m.clicks])
  (presses.foldl step (sh, [])).2
```

```leanOutput uiClicksEx
[1, 2, 3, 1, 1, 1]
```

# Commands and Jobs
%%%
tag := "arch-ui-shell-jobs"
%%%

{name}`Ideil.UI.runCmds` runs a step's commands in order, stopping at a quit: save through the
project services, open a file (probing an image's header first), tell the engine hooks about a
switch, a change, a save or a restart, set the clipboard and the title, compare the tabs with the
disk, open a URL with the system's handler, and pass {name Ideil.UI.Cmd.io}`Cmd.io` to
{name}`Ideil.UI.runJob`. A paste
is answered at once by feeding the clipboard's text back through the reducer.

`runJob` has one case per {name}`Ideil.UI.AppJob`. A job that can take time runs in a task
(`IO.asTask`, with `prio := .dedicated` for those that block in a process or a long walk of the
file system, so they do not tie up the runtime's thread pool), and the task's result is the one
event that answers the job; the task joins {name Ideil.UI.Shell.jobs}`Shell.jobs`, and `drainJobs`
collects the finished
ones at the start of each iteration. A job that fails answers nothing rather than crash the loop.
The synchronous jobs — the small writes that must be on disk before a quit, the native dialogs —
run before the next command, and their answer is queued the same way. Directory listings, the
workspace scan, searches, git, file operations, sessions, the site server, page queries: all of
them reach the reducer only as events. A job's work is done inside its task: what the task is given
is the state's values, never a computation of them on the main thread, and a large answer is marked
shared in its task (`App.sharedHere`), so a job's starting frame costs what any frame costs.

Some of the jobs, by what they keep off the main thread:

* The find bar in a document of more than {name Ideil.UI.Find.bigLines}`Find.bigLines` (20,000)
  lines: {name Ideil.UI.AppJob.findSearch}`AppJob.findSearch`
  searches {name Ideil.UI.Find.batchLines}`Find.batchLines` lines per answer
  ({name Ideil.UI.AppMsg.findBatch}`AppMsg.findBatch`,
  {name Ideil.UI.Find.searchRange}`Find.searchRange`,
  {name Ideil.UI.Find.literalInLine}`Find.literalInLine`), a newer search stops an older one through
  `findLatest`, and
  {name Ideil.UI.AppJob.findCancel}`AppJob.findCancel` stops it; the find state records what was
  asked and how far it got
  ({name Ideil.UI.FindState.searchWanted}`FindState.searchWanted`, `searchJob`, `searchedTo`,
  `searchNear`, `showWhenFound`,
  `pendingStep`; {name Ideil.UI.State.findTask}`State.findTask`), and an edit during the search
  moves it ({name Ideil.UI.FindState.followEdit}`FindState.followEdit`).
  Replace All replaces every match of the document as one undo step
  ({name Ideil.UI.Find.replaceEvery}`Find.replaceEvery`), not only
  the 10,000 the highlight keeps.
* {name Ideil.UI.AppJob.releaseSymbols}`AppJob.releaseSymbols` frees a replaced large outline on a
  job thread.
* The theme designer's `themeWork` and `themeMap` ({ref "arch-ui-themes"}[Themes]).
* A large file's catch-up lexing and outline merge ({ref "arch-ui-views-caches"}[Frame Caches]).

The shell also does the file work the reducer cannot: the bytes a save writes (line endings and
the final newline as the document recorded them), the recovery copies of every unsaved buffer
(`wantedCopies`: a file's tab, a never-saved tab, the scratchpad's input; written one second after
the last change, at most three seconds after the first change not copied yet, and only when what a
copy is written from changed; kept in the settings folder,
{ref "arch-project-modules"}[{api}`Ideil.Project.Recovery`]), and the
disk check, which stats the open files and feeds the results to the reducer's pure rule
({ref "arch-ui-editing-disk"}[Files Changed on Disk]). The terminal panel's shell is started on a
pseudo-terminal ({ref "arch-rt-pty"}[Pseudo-Terminals]) with the editor's environment, and its
output is read without blocking on every iteration.

*Recovery copies and hot exit.* A copy is never written on the main thread: `writeCopyLater` hands
the buffer to a task, which serializes it, puts the header in front ({name}`Ideil.UI.Backup`) and
writes the copy durably ({name Ideil.Rt.IO.writeDurable}`Rt.IO.writeDurable`: a temporary name,
`fcntl(F_FULLFSYNC)` through
{file}`c/ideil_flush.c`, a rename, the folder's entry flushed). The tasks form one chain, so copies
land
in the order they were made; a removal of a copy, and the read of File ▸ Restore from Recovery Copy,
wait for the chain. The shell removes the copies it owns (it wrote them, or the state restored them:
{name Ideil.UI.State.restoredCopies}`State.restoredCopies`) once no unsaved buffer wants them. Every
write reads its copy back
({name Ideil.Project.Recovery.writeChecked}`Recovery.writeChecked`) and records how it ended
(`Files.copyOutcomes` by the copy's path,
`Files.copyReports` by the tab, each a `CopyResult`).
{name Ideil.UI.State.recoveryOn}`State.recoveryOn` says whether copies are
kept at all (they are restored at the start and on Open Folder);
{name Ideil.UI.State.backupsOn}`State.backupsOn` whether they can
be written now: a probe of the folder at the start
({name Ideil.Project.Recovery.probe}`Recovery.probe`), then the outcome of each
write (`noteCopyResults`), so a folder that becomes unwritable or a full disk turns it off with one
message. A quit that keeps the unsaved buffers ({name Ideil.UI.State.quitKeeps}`State.quitKeeps`:
the quit key with copies kept,
the close button, a quit request from the system, a quit signal) runs `Files.quitKeeping`: it writes
every copy that is not current yet, waits for the chain, and asks `Files.uncopied` which unsaved
tabs have no copy of their current text (a tab that can have none, or whose last write failed),
naming the Scratchpad's input after them when its copy is not current
({name Ideil.UI.State.scratchInputName}`State.scratchInputName`,
{name Ideil.UI.State.scratchUnkept}`State.scratchUnkept`,
{name Ideil.UI.State.quitNames}`State.quitNames`; `quitAsks` asks then even with no unsaved tab).
When
there are none the process ends; otherwise the state's `uncopiedQuit` shows the quit dialog for
those tabs ({name Ideil.UI.State.quitUncopiedAsked}`State.quitUncopiedAsked`), so the close button
and a quit from the system wait on a
dialog only then. A quit through the dialog's {menu}[Discard] removes the copies of the tabs it
names and keeps the others'. At the start, `initialState` reads the copies of the workspace root
({name Ideil.Project.Recovery.loadFor}`Recovery.loadFor`; a copy that does not decode is set aside
as `.bad`) and the pure
{name Ideil.UI.State.applyBackups}`State.applyBackups` puts them in their tabs; an Open Folder asks
for the new root's copies with
{name Ideil.UI.AppJob.loadBackups}`AppJob.loadBackups`.

# The Terminal Front End
%%%
tag := "arch-ui-shell-tui"
%%%

{api}`Ideil.UI.App` is the terminal's side: {name}`Ideil.UI.initialState` (shared with the GUI: the
files and folder from the command line, the restored session, the settings, the recent lists, the
Welcome tab when there is nothing to show) and {name}`Ideil.UI.run`, which turns on raw mode, the
alternate screen, bracketed paste and mouse and focus reporting, and runs the loop with a
terminal's input and output. Input waits at most 100 ms for standard input or the terminal panel's
pty, so a tick comes at least ten times a second and the panel's output is shown as it arrives; the
bytes go through the incremental decoder, and a lone Esc is delivered after 50 ms without more
bytes. A frame is drawn only when something changed, as the difference from the last one
({ref "arch-term-ansi"}[Terminal Output]); a resize signal forces a full repaint. The terminal is
restored in a `finally`, before the engine is shut down, so a slow shutdown never leaves the user
in raw mode.

{api}`Main` parses the command line, picks the engine, the kernel route and the checker (flag, then
environment variable, then default), creates the bridge and runs the editor; {api}`Ideil.UI.Launch`
holds what both executables decide before the bridge exists: the default engine (the supervised
worker, {ref "arch-engine"}[The Engines]), the start message of the first tab, and that a single
unreadable path opens with no engine.

# The Engine Bridge
%%%
tag := "arch-ui-shell-bridge"
%%%

The bridge keeps the engines of the open documents (with the supervised engine, one per document:
{ref "arch-engine-pool"}[A Worker per Open Document]), talks to the active tab's, and implements
the loop's
{name}`Ideil.UI.Hooks`: called on open, on every change, save, switch and restart, on a build or
blueprint command, once per engine tick (every 100 ms, and in the tick of a tab switch, so the frame
after a switch shows the new tab's engine item) to *poll*, and on every tick of the loop for
the goals at the caret (`pollGoals`) and then for the workspace symbol search
({name Ideil.UI.Hooks.pollSymbols}`Hooks.pollSymbols`,
{name Ideil.UI.EngineBridge.pollWsTick}`EngineBridge.pollWsTick`); an answer of either marks the
frame an answer's ({name Ideil.UI.Shell.answerFrame}`Shell.answerFrame`),
so
the background pacing never holds the frame that shows it. Its rule is that no hook blocks. An
engine call that
can wait — opening a document, sending an edit, a restart, asking for goals, any request — runs on a
task of its own, and the hooks only record what is wanted and look at what the tasks have left.

: Operations, serialised

  The calls that change the engine's view of the document (create and open, update, restart) are
  *operations*, at most one in flight, started from `poll` only when the previous one has finished,
  as the engine interface requires ({ref "arch-engine-interface"}[The Interface]). Every operation
  on the shown document or its engine ends by advancing an *operation epoch*, also when it failed;
  the operation that hands the kept engine of a hidden tab its changed text leaves the epoch, so
  what was answered of the shown document stays current. The end of "busy" is what reads
  the diagnostics and starts the checks, and a poll that finds the engine not busy at another
  epoch than the last such poll did counts as such an end even when no poll in between saw it busy
  ({name Ideil.UI.EngineBridge.Local.idleEpoch?}`Local.idleEpoch?`): a text that was handed over
  and finished between two reads of the status is never reported as checked with the diagnostics
  of the text before it.

: Requests, single-flight

  Goals at the caret, semantic tokens, declaration statuses, navigation requests, kernel checks:
  each kind has a busy flag, so at most one of each is in flight, and leaves its answer in a slot
  with the epoch it was asked at. An answer that describes the text by position (tokens, statuses,
  goals, rename edits) is dropped if the epoch moved on — an edit, a restart or a tab switch
  happened since — so it is never applied to text it was not computed for. An answer that is a
  verdict on one version of the text (the re-check's, the replay's) needs more, because the epoch
  moves when an operation ends while the generation every report names
  ({name Ideil.UI.EngineBridge.Local.sentGen}`Local.sentGen`) moves when it starts: it counts only
  with the epoch unchanged, no operation in flight, no edit waiting to be sent, and the generation
  its question started at ({name Ideil.UI.EngineBridge.Local.checkRunGen?}`Local.checkRunGen?`).
  Otherwise the answer about the text before an Undo, arriving while the text after it is on its
  way to the engine, would be recorded as a verdict on that text. Goals are also tagged
  with the caret they were asked for. They are asked for and shown on every tick of the loop, not
  only at the engine poll: a caret that moves from rest is asked for in the frame of its move, and
  the answer is drawn in the first frame after it came. A caret that keeps moving (a held arrow key)
  is asked for once it has rested for 50 ms, VS Code's infoview delay, and only at the position it
  rests at; with one request in flight, a newer position replaces any that waited
  ({name}`Ideil.UI.EngineBridge.GoalsPace`). Goals are asked for while the file is still being
  checked, as soon as the check has passed the caret's line: `goalsStep` takes apart whether the
  bridge holds the current text (`stale`), whether the engine is elaborating, and its progress line
  (`goalsReached`; {name Ideil.UI.EngineBridge.Local.elaborating}`Local.elaborating`,
  {name Ideil.UI.EngineBridge.Local.progressAt}`Local.progressAt`, counted only from a poll that
  holds the
  current text). Before the check passes the line it shows `waitingGoalsNote` ("Waiting for
  Lean…") in place of the old goals, once per key
  ({name Ideil.UI.EngineBridge.Local.goalsNoteKey}`Local.goalsNoteKey`); while the bridge does not
  hold the current text, so the progress is unknown, it keeps the last goals marked `(updating…)`
  ({name Ideil.UI.EngineBridge.Local.goalsWaitKey}`Local.goalsWaitKey`); and it asks once more when
  the check ends ({name Ideil.UI.EngineBridge.Local.goalsWhileBusy}`Local.goalsWhileBusy`). The
  document's text for an update, an open or a restart is made in the operation's task
  ({name Ideil.UI.EngineBridge.stateTextLater}`EngineBridge.stateTextLater`), not on the main
  thread.

: The debounce

  `onDocChanged` only marks the text as edited (it keeps no buffer, so an edit never shares the
  tab's lines with the bridge and the next edit does not copy them); `poll` sends the tab's text
  once 200 ms have passed since the last edit, so typing sends one update per pause, not one per
  key. The engine guards of a tab being opened read the tab's own lines, not the file again.

: Following the active tab

  A tab switch resets the bridge's per-document state and starts a switch operation; until it has
  run, every answer is held back, since the engine still describes the previous tab. With the
  supervised engine the document left keeps its engine and its per-document state in the pool;
  the switch operation makes the new tab's own engine the active one when it has one (nothing is
  elaborated again, its state comes back), else creates it. Every tick also checks the pool
  against the open tabs: the engine of a closed tab is stopped, and an engine whose document is
  not shown is parked. Updates carry the path they are about, and the reducer drops document
  fields meant for another tab ({ref "arch-ui-state-engine"}[Engine Updates]).

`poll` does its steps in a fixed order, numbered in the code: open the active tab, a scheduled
restart, the debounced edit, the status and the engine's label, the diagnostics, tokens,
statuses and kernel checks, the answers the tasks left together with the build's output, the goals
at the caret, the navigation requests. The order is what keeps it correct: the switch and the
restart must see no operation in flight before an edit may start one; the status decides whether
the engine is busy, which the next steps need; goals and requests are asked only when the engine
holds the current text.

The bridge also carries the work that runs beside the engine. *Kernel checks*
({ref "arch-kernel"}[Kernel Checks]): after a save, and once after open when the file has no
errors, an idle poll starts a background export and re-check, and with the lean4lean route each
idle transition replays the file's commands; both are merged purely into the declaration
statuses, and a worker that was replaced mid-check is asked again. *Builds*: F7 starts `lake
build` in the workspace's root; its output becomes the Build panel's data while it changes, and
when a build finishes and the open file had an import error, the engine restarts so that the fresh
`.olean`s are imported. The *blueprint*'s builds and its `vbp` server share the build slot, and
the bridge reports their state as the blueprint mirror. Each of these is sent to the reducer only
when it changed, so an idle tick sends nothing.

Which engine a tab gets is the bridge's decision too ({name}`Ideil.UI.EngineBridge.kindFor`). The
embedded engine runs in the editor's own process, where a runaway `#eval` cannot be stopped, an
imported environment is never freed, and only `.olean`s of the editor's own toolchain can be
imported; so a file that would hit one of these goes to another engine, and a workspace pinned to
another Lean is given the external server. The supervised engine runs the same code in a worker that
a restart replaces, so only the toolchain rule applies to it. The conversions from the engine's
types to the user interface's mirrors are pure ({api}`Ideil.UI.EngineBridge.Convert`), which is how
the reducer stays free of `Lean.*`.

# Testing
%%%
tag := "arch-ui-shell-tests"
%%%

The loop is exercised by every GUI stub test, which runs the GUI shell's frames over it, and by the
pty suite, which runs the terminal editor through a pseudo-terminal
({ref "arch-testing-layers"}[The Test Layers]). The bridge has unit tests with a fake engine for
the scheduling rules (one operation at a time, the epoch, held-back answers during a switch,
the debounce), and the engine suite runs it against the three real engines.

# Modules
%%%
tag := "arch-ui-shell-modules"
%%%

: {api}`Ideil.UI.App`, {api}`Main`, {api}`Ideil`

  The terminal front end, `initialState` and the umbrella of the shell's parts; the `ideil`
  executable; the library's root module, which imports what the executables and tests build on.

: {api}`Ideil.UI.App.Shell`, {api}`Ideil.UI.App.Loop`

  `Hooks`, `Platform`, `Shell`; `applyEvents`, `afterTick`, `drainJobs`, `tickOnce`, `runWith`.

: {api}`Ideil.UI.App.Commands`, {api}`Ideil.UI.App.Jobs`, {api}`Ideil.UI.App.Files`,
  {api}`Ideil.UI.App.Terminal`

  `runCmds`; `runJob`; recovery copies, save bytes, the disk check and opening URLs; the terminal
  panel's process.

: {api}`Ideil.UI.Launch`

  The engine choice and start message both executables share.

: {api}`Ideil.UI.EngineBridge`, {api}`Ideil.UI.EngineBridge.Config`,
  {api}`Ideil.UI.EngineBridge.Types`

  The hooks; the engine kinds, the configuration, the guards and engine creation; the bridge's
  shared and UI-thread state.

: {api}`Ideil.UI.EngineBridge.Ops`, {api}`Ideil.UI.EngineBridge.Requests`,
  {api}`Ideil.UI.EngineBridge.GoalsPace`, {api}`Ideil.UI.EngineBridge.Goals`,
  {api}`Ideil.UI.EngineBridge.Poll`

  The serialised operations and the document hooks; the single-flight requests; when the goals are
  asked for, on every tick; the per-tick poll.

: {api}`Ideil.UI.EngineBridge.Kernel`, {api}`Ideil.UI.EngineBridge.Build`,
  {api}`Ideil.UI.EngineBridge.Convert`

  Kernel checks and declaration statuses; `lake build` and the blueprint; engine data to the user
  interface's mirrors.
