/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import IdeilGui.Script
import IdeilGui.Probe
import IdeilGui.Stub
import IdeilGui.WebTest
import IdeilGui.Raylib

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "Testing the GUI" =>
%%%
tag := "arch-gui-testing"
htmlSplit := .never
%%%

A GUI is hard to test when its behaviour lives in callbacks and its output is pixels. IDEiL's GUI
is built so that neither is true: the behaviour is the pure reducer, the frame is a `Screen` and a
list of backend calls, and the window is one implementation of an interface. This chapter
describes the three pieces that make the GUI testable at every level — the stub backend, scripted
runs of the real window, and the probes that let a script assert on behaviour rather than on
pixels — and how many such runs share one machine. {ref "arch-testing-gui"}[Scripted GUI Runs]
describes the suites that use them.

# The Stub Backend
%%%
tag := "arch-gui-testing-stub"
%%%

{name}`IdeilGui.Stub.backend` implements {name}`IdeilGui.Backend` with no window and no native
code. Every drawing call is appended to a log as a line of text — a run with its cell, text and
style, a decoration, a pixel operation, a web view shown at a rectangle — and every input call
reads what the test put into the record's refs ({name}`IdeilGui.Stub.Rec`: keys, events, mouse
words, the clipboard, the window size, the close button, menu choices, dialog answers, documents,
web events, the pointer). A test runs the real frame loop on it, feeds events, and asserts on the
log, on the state, or on both; the stub's cell is a fixed fraction of the font size, so the
geometry is deterministic. The GUI test executable runs about three thousand such checks, among
them the hit-digest golden ({ref "arch-ui-chrome-tests"}[Testing] of the pixel chrome).

# Scripted Runs
%%%
tag := "arch-gui-testing-scripts"
%%%

A script is a list of steps, one per line ({name}`IdeilGui.Script.parse`, pure): wait, a key, typed
text, a mouse action at a cell or at a named target, a pointer move, a menu choice by its titles, a
resize, a screenshot, quit, and the assertions `expect` and `probe`. The same parser serves the stub
tests and the real app, so a script is checked before any window opens.

```lean (name := guiScriptEx)
open Ideil.Term IdeilGui in
#eval do
  let text := "wait 500\nkey C-s\ntype ab\n\
    mouse click @status:gotoLine\n\
    expect 2000 cursor = 3:1\nshot a.png\nquit"
  let .ok steps := Script.parse text | return
  for (s : Script.Step) in steps do
    match s with
    | .input evs =>
      let one : Event → String
        | .key k _ => reprStr k
        | .mouse m => s!"{reprStr m.kind} @{m.target}"
        | _ => "other"
      IO.println s!"input {evs.map one}"
    | s => IO.println (reprStr s)
```

```leanOutput guiScriptEx
IdeilGui.Script.Step.wait 500
input #[Ideil.Term.Key.ctrl 's']
input #[Ideil.Term.Key.char 'a', Ideil.Term.Key.char 'b']
input #[Ideil.Term.MouseKind.press @status:gotoLine, Ideil.Term.MouseKind.release @status:gotoLine]
IdeilGui.Script.Step.expect 2000 "cursor" "=" "3:1"
IdeilGui.Script.Step.shot "a.png"
IdeilGui.Script.Step.quit
```

{name}`IdeilGui.Script.wrap` turns a backend into one that injects the steps' events at frame
boundaries: each frame runs steps until a `wait` that has not elapsed, a screenshot, a resize or a
quit, and the injected events join whatever real input arrived. A screenshot waits for a frame in
which no script event was injected, so the picture shows the effect of the steps before it. A
mouse step at a *named target* is resolved, in the frame it runs, to the centre of the target's
rectangle ({ref "arch-ui-chrome-targets"}[Named Targets]) and sent as a point event, so the point
travels the same path through the hit map as a real click; a script naming a target the frame does
not have fails the run, so a script cannot silently click nothing. `@text:` and `@chrome:` targets
name the first cell or chrome label showing a text. While steps remain the wrapper asks the loop for
a frame on every tick, so the frames follow each other at the display's rate; an `idle <ms>` step
waits without asking, so the loop idles exactly as it does without a script, and idle CPU is
measured inside such a step or after the last one. The driver of the real window
({name}`IdeilGui.Raylib.driver`) saves the screenshots, performs the resizes and writes the
geometry and targets files a test with real input reads.

# Probes and Page Actions
%%%
tag := "arch-gui-testing-probes"
%%%

After every presented frame the loop leaves the state and the composed screen in two references
({name}`IdeilGui.Probe.record`; two writes, no work). A script's `expect <key> <op> <pattern>`
reads a value from them ({name}`IdeilGui.Probe.value`) and waits, up to a limit, until it contains,
equals or differs from the pattern; a run whose condition never holds exits with an error. The keys
cover the behaviour a feature is about: the active tab and its path, the cursor, the dirty flag,
the tabs of both groups, the focus, the overlay, the message, the panel, the infoview's pin and
goals, the web tabs, the blueprint's freshness, the screen's text, the named targets and their
rectangles, the hover's text, the formulas' counts (`math`: laid out, rejected, drawn), the find
bar and the Search view, the site server's URL. Waiting for a condition instead of sleeping for a
fixed time is what keeps the scripts both fast and stable on a loaded machine.

Web pages are tested the same way: `web <id> <verb> [arg]` acts inside a tab's page — click an
element or a link by its text, type into a field, press a key, scroll, evaluate an expression, open
the page's find bar, press a detached window's buttons — and `expect page <id> <query>` asserts on
the page's URL, title, scroll position, an element's text or count. Each verb is a JavaScript
expression built by pure Lean ({name}`IdeilGui.WebTest.action`, {name}`IdeilGui.WebTest.query`) and
evaluated in the tab's view; a click made this way counts as the user's, so a test can follow the
`lean:` links that a page's own script may not ({ref "arch-gui-web-links"}[Links in the Pages]).

# Many Runs on One Machine
%%%
tag := "arch-gui-testing-parallel"
%%%

Scripts, injected input and background instances are test hooks: the test build the suites run
honours them, the product does not ({ref "arch-gui-launch"}[Launch and the Bundle]).

A scripted run does not need the screen: with `IDEIL_GUI_BACKGROUND=1` the app never becomes the
active application and none of its windows is ever on a screen, while it still draws, composes and
takes screenshots. Such *background instances* run side by side, and beside a run that does need
the screen. Only what activates an app, posts real input or needs the visible frontmost window —
the menu-bar check, the first-click and live-resize checks, real input through
{file}`scripts/mac-drive.sh` — takes the GUI lock (`/tmp/ideil-gui.lock`, through {file}`scripts/gui-lock.sh`),
so those runs never compete for the screen. Pointer presses that must go through AppKit's own
event path are injected *inside* the process ({env}`IDEIL_GUI_INJECT`), never posted to the system, so a
test cannot click into another application. On a display without Retina density the scripted
launchers set the 2× offscreen frame ({ref "arch-gui-render-2x"}[The 2× Offscreen Frame]), so the
golden images compare at the scale they were recorded at.

# Recording a Real Resize
%%%
tag := "arch-gui-testing-flicker"
%%%

What a user sees while dragging the window's edge is decided by the window server, which composes
the app's GL surface into the window's frame; neither the app's own frame trace nor a capture of the
window's surface shows it. {file}`tests/gui/flicker_run.sh` therefore drags the edge for real and records
the screen: the drag is `mac-drive.sh edgedrag` (under the GUI lock, only while the instance is
frontmost and its window is the topmost one at the press, after two seconds without mouse or
keyboard use, bounded in time and distance, the button released on every exit path, no key), the one
action that posts through the system's input stream, because AppKit starts a resize only for a press
that comes through the window server; the recorder is `tests/tools/wincap`, a test-only
ScreenCaptureKit tool that records the display's region around the window with only the app's
windows drawn, at the display's refresh rate, with the window's bounds and the pointer per frame.
{file}`tests/gui/flicker_measure.py` reads a recording against the app's frame trace of the same drag and
reports, in points on any display, the three things a user notices: text that jumps (patches of side
bar and editor text followed to a tenth of a point, against the movement the layout expects), frames
whose content is a scaled copy drawn for another size (the scale the text patches imply, and their
sharpness), and pane edges that move against the drag or away from where the layout puts them; and
two more that a crop instead of a scale would show: chrome pinned to the window's bottom-left and
top-right corners found away from its corner (a frame drawn for another size), and content lost (an
empty or half-drawn frame); a near-black strip along an edge (a part of the window no frame covers);
and a weight shift (the frame a resize left on screen compared with the ordinary frame of that size
shown after it, over edge and flat pixels: text drawn bolder or a colour converted differently);
each frame is lined up with the live frame the app had last drawn, so a
frame whose window size is not the size the app drew for shows as such. Over many drags
(`--aggregate`) it gives per drag kind the share of drags, frames and display time affected, the
longest burst, the factors the affected frames cluster with, and the number of clean drags a fix
must show. The drag follows a motion profile (constant, ramps, steps, stop-and-go, sine, a seeded
random walk) or is one of AppKit's animated resizes chosen in the menu bar (Window > Zoom, View >
Enter / Exit Full Screen; the frames of full screen's own snapshot animation are counted apart), and
the display's configuration is recorded with every recording; recordings from
different displays are not compared. `tests/tools/layerdump` is a test-only probe, loaded into a
test run with `DYLD_INSERT_LIBRARIES`, that writes the window's view and layer tree with the
properties that decide how it resizes. The baseline and its reading are in
{file}`docs/qa/round8/flicker/BASELINE.md`, the fix and its measurement in
{file}`docs/qa/round8/flicker/RESULT.md`. Two checks keep it: {file}`tests/gui/flicker_check.sh`, in the
acceptance's locked tail, drags the product's window edge eighteen times (one Lean file, then two
editor groups), its left and top edges and other corners five times, and zooms the window out and
back, and requires not one affected frame, with two drags of the old swapped present
(`IDEIL_GUI_LIVE=swap`) that must show the flicker, so a blind instrument cannot pass; without a
display or the Screen Recording permission its row is `SKIPPED` with the reason.
{file}`tests/gui/live_present_check.sh` (the `live_present` flow of gui-smoke, hidden) checks in the app's
log that every live frame of an in-process live resize is presented in the window's transaction and
that the layer goes after the drag, and that a zoom performed from the run loop, as a menu item
chosen through Accessibility is, draws live frames too.

# Measuring Against VS Code
%%%
tag := "arch-gui-testing-parity"
%%%

The Feel track's metrics (live resize, scrolling, input to swap, launch, file open, the 500,001-line
file, the infoview after a cursor move, memory, idle CPU, typing beside a busy machine, elaboration)
are measured on background instances by {file}`scripts/parity.sh` and set beside the numbers the VS Code
harness of {file}`tests/parity/vscode/` took on the same Mac and files. Every figure comes from the app's
own frame trace: a scripted step's input enters at the start of the first frame drawn after its
marker line, and an `expect` is satisfied by the frame drawn before its `expect ok` line, so
latencies are exact to a frame while the script keeps the loop drawing. Memory and CPU are sampled
from outside over the app's process tree, inside an `idle` step. {file}`tests/parity/ideil/parity.py`
writes one JSON and one table per run and gates the rows that are switched to failing; the
acceptance runs its quick set (no test project) under the machine-wide timing lock. The wheel stream
and the taps go through GLFW's own input inside the process ({env}`IDEIL_GUI_INJECT`), the wheel at a
fixed rate on a grid of absolute times.

# Modules
%%%
tag := "arch-gui-testing-modules"
%%%

: {api}`IdeilGui.Stub`

  The recording backend.

: {api}`IdeilGui.Script`

  The step language, its parser, and the backend wrapper that injects the steps.

: {api}`IdeilGui.Probe`

  What `expect` and `probe` read from the last frame.

: {api}`IdeilGui.WebTest`

  Page actions and queries as JavaScript.
