/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.UI.EngineBridge.Requests
import IdeilGui.Loop
import IdeilGui.Raylib
import IdeilGui.Stub

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "The GUI Shell" =>
%%%
tag := "arch-gui"
htmlSplit := .never
%%%

{api}`IdeilGui` is the macOS app's shell: the window, its frames, its input, its menus, dialogs and
web views. It is a second front end to the same editor — the reducer, the views and the pixel chrome
of the {ref "arch-ui"}[user interface] chapters — and it runs the same loop as the terminal editor
({ref "arch-ui-shell-loop"}[The Loop]); what it adds is a *backend* that can draw cells and points
and report a window's events, and a frame loop that draws only when something changed. This chapter
describes the backend interface, the threads, the frame loop and the launch; the chapters after it
take rendering and input, the web views and the other native parts, and testing.

```
  IdeilGui.Main ─▶ Script.wrap ─▶ Loop.run ─▶ tickOnce
                        │              │       (Ideil.UI.App)
                        ▼              ▼
                    Backend:  Raylib (the app: C, Objective-C)
                              Stub   (the tests: a log of calls)
```

# The Backend Interface
%%%
tag := "arch-gui-backend"
%%%

{name}`IdeilGui.Backend` is a record of `IO` functions, the only way the shell touches a window:

: Cells and frames

  `init`, `beginFrame` (which says whether the canvas was lost and must be repainted), `drawRun`
  (a run of text in one style at a cell), `drawCursor`, `endFrame`, `size`, the font's metrics and
  size, the backing scale.

: The stored layers

  The decorations, the images, the pixel chrome's operations, the tiles and the cursor's point.
  Each is replaced as a whole — a clear, then the frame's items — and the backend replays them over
  every frame it composes.

: Input and the window

  Keys and characters, mouse events, the close button, the pointer and whether it left the window,
  the clipboard, the title, the pointer's shape, the window's appearance, its size in points, the
  title bar's inset and its draggable regions, focus.

: The native parts

  The menu bar and its choices, the Open dialogs, documents sent to the running app, the web views
  (show, hide, holes, load, navigate, detach, dock, snapshot, run a script, their events), the
  directory of KaTeX's fonts that formulas are drawn in, and the palette.

: Waiting and live frames

  `frameWanted`, `idle` (wait up to some milliseconds for input), `gatherInput` (the window
  system's event poll, the first call of every step), `drawOnly` and `setLiveHook` (frames drawn
  from inside a window resize).

Every field but the core ones has a default that does what a backend without the feature does: no
clipboard, no menu bar, no pixel chrome, no web views, no math. The canvas is *persistent*: cells
not redrawn in a frame keep their content, so the renderer sends only what changed; when the
backend loses the canvas — a resize, a zoom, new fallback fonts — `beginFrame` says so and the
renderer repaints everything. The units are cells for the grid, the cursor and the decorations,
window points for the pixel chrome, the web views and the title bar (the backend applies the
backing scale), and `0xRRGGBBAA` for colours.

Two backends implement the record. {name}`IdeilGui.Raylib.backend` is the app's window: Lean
bindings (`@[extern]`) to the C and Objective-C files under {file}`c/`, each documented with its
exports
in {ref "non-lean-surface"}[Non-Lean Surface]. {name}`IdeilGui.Stub.backend` is the tests': no
window and no native code, every drawing call appended to a log as a line of text, every input
call reading what the test put in its refs ({ref "arch-gui-testing"}[Testing the GUI]). Only the
app links the native objects, so nothing native runs under test, and the tests run the same loop
as the app.

# Threads
%%%
tag := "arch-gui-threads"
%%%

Cocoa, and so raylib and GLFW, must run on the process's main thread, while Lean's runtime runs the
Lean `main` on a thread of its own. The app is linked with a C entry point
({file}`c/ideil_gui_main.c`) that starts Lean's `main` on a second thread and keeps the main thread
to
serve *jobs*: every binding is called from the Lean thread, and a C function that touches raylib
or AppKit runs that part as a job on the main thread and waits for it, so the calls stay in
program order and the window system is only ever touched where it allows. A hand-off costs about
10 µs, and a frame sends hundreds of text runs and chrome operations, so those two are not jobs:
a run is copied into a queue that the main thread draws before the next job it runs for the Lean
thread (in the order sent, before any later call), and a chrome operation goes into the store that
only the frame's composition, itself a job, reads. A few other calls touch only C
state and run on the calling thread (polling the queued menu choices, documents and web events,
the pointer, the pending fallback fonts).

```
  main thread (Cocoa, raylib)       Lean thread (the editor)
  ───────────────────────────       ────────────────────────
  runs jobs as they come  ◀──job──  rlBeginFrame, drawRun, …
  AppKit's event loop               (waits for each job)
  GLFW callbacks: keys, chars,      polls the queues: keys,
  buttons → ring buffers  ───────▶  mouse, menus, documents
```

The one exception to "Lean asks, the main thread answers" is a live window resize, below, and it
is arranged so that Lean objects still never leave the Lean thread.

# The Frame Loop
%%%
tag := "arch-gui-loop"
%%%

{name}`IdeilGui.run` sets the state up for the GUI (the file tree shown, the GUI's key names,
the command bar and the chrome, the theme, KaTeX's fonts as glyph faces), opens the window, sends
the menu bar, installs the live-resize hook and repeats {name}`IdeilGui.step`, one iteration of
the shared loop per frame:

* the window system's event poll ({name IdeilGui.Backend.gatherInput}`Backend.gatherInput`, raylib's
  `PollInputEvents` in
  {file}`c/ideil_gui_pace.c`): GLFW's callbacks fill the input queues, AppKit dispatches every
  queued
  event (a web page's scroll goes to its view here) and a window resize draws live frames
  ({ref "arch-gui-resize"}[Live Resize]); the poll comes first so that the input that woke the
  idle wait is read, and drawn, in this step (after an idle wait that timed out the queue was
  empty, and the step skips the poll);
* the shell's own events: a restored session's window size, once;
* {name}`IdeilGui.readInput`: the geometry first (the window and cell sizes into the state,
  and the grid that the composed layout fits, which may be a resize), then the mouse events with
  their points turned into cells through the frame's hit map
  ({ref "arch-ui-chrome-hit"}[The Hit Map]), the keys, scripted steps, the pointer for the
  chrome's hover states, the menu-bar choices, documents sent to the app, web events and the close
  button;
* {name}`IdeilGui.zoomEvents`: the zoom keys and menu items are the GUI's own — they reload the
  font and become a resize — except in an image tab, whose zoom is the reducer's;
* the shared `tickOnce`, with the engine polled every 100 ms, the terminal editor's tick, and the
  goals at the caret on every tick;
* {name}`IdeilGui.present`.

`present` draws a frame only when something changed (a state change, a timed change due such as a
toast expiring or a tooltip's delay, or the backend asking: {name}`IdeilGui.tickPlan`, a pure
function); otherwise it waits in {name IdeilGui.Backend.idle}`Backend.idle` — on the main thread,
for a Cocoa event or a
timeout — so an idle editor uses no CPU. The wait is 16 ms while input is recent and 200 ms
otherwise; input ends it at once, and the next step's poll takes the event: a frame follows only if
the event changed something, so a web page's scroll or a wake-up draws nothing. An open web
tab changes nothing: the wait itself runs the main run loop, where WebKit does its work, and every
event a page sends (a navigation, a title, a click) ends the wait, so an idle page costs what an
idle editor costs. Frames that only follow background work, such as the
engine's progress, come at most twice a second once the user has not typed for 300 ms, so a long
elaboration does not keep the app drawing at the display's rate; and such a frame whose screen is
the one shown ({name}`IdeilGui.sameShown`, {name}`IdeilGui.sameScreen`: an engine update that only
the hidden status bar would show) is not drawn at all, so an idle window with a checked file draws
no frames. A frame that work outside the screen comparison asked for is always drawn: a formula's
mask filled in the background is stored by the frame that draws it
({name Ideil.UI.Shell.framePending}`Shell.framePending`,
{name IdeilGui.TickIn.pending}`TickIn.pending`); every other producer of a later frame either
changes the state the screen is
made from or forgets the shown frame. An engine answer that brings new
goals or workspace symbols is never held by that pacing: the bridge wakes the loop when it marks
the answer finished ({name Ideil.UI.EngineBridge.answerWake}`EngineBridge.answerWake`, `answerWoke`;
{name IdeilGui.Raylib.rlWake}`Raylib.rlWake`, through
{cfun}`ideil_gui_wake_loop`), and the frame that shows it is an answer's frame
({name Ideil.UI.Shell.answerFrame}`Shell.answerFrame`,
{name IdeilGui.TickIn.answer}`TickIn.answer`). Before a frame, `present` sends
what changed of the window's title, appearance (light or dark, from the theme), palette and pointer
shape; it builds the frame's hit map, composes the screen ({name}`IdeilGui.screenOf`, the
window's pure frame {name Ideil.UI.Draw.frame}`Draw.frame`: the cells, the pixel chrome with the
theme designer's preview
embedded, a tooltip), draws it, records it for the scripted runs' probes (in the test build only:
{api}`IdeilGui.Probe`
keeps presented frames only when {name IdeilGui.Probe.wanted}`Probe.wanted`; the product keeps
none), and makes the native web
views follow ({ref "arch-gui-web"}[Web Tabs]).

The frame ends in {file}`c/ideil_gui_trace.c`, which does raylib's `EndDrawing` in its steps, less
the
event poll (the next step's first call): flush the GL batch, swap, then wait to the display's pace
({file}`c/ideil_gui_pace.c`). Frames that follow each other end on a grid one refresh interval
apart: the
interval is the refresh rate of the display the window is on, from GLFW (120 Hz on a 120 Hz or
ProMotion display, 60 on a 60 Hz one), asked again on the first frame half a second after the last
query, so a window moved to another display takes its rate; `IDEIL_GUI_REFRESH=<hz>` fixes it for
tests. The wait is a one-shot kqueue timer marked critical, which the kernel does not coalesce (a
plain sleep woke more than a millisecond late in an app that is not frontmost, enough to miss a
refresh at 120 Hz); a frame that took longer than its slot waits for the next one, and after a pause
the grid starts again at the next frame, which therefore never waits. So a moving view (a scroll, a
drag, a fade) draws at the display's rate and a still one draws nothing. Taking the call apart also
lets the frame trace stamp the end of the frame's work and the swap. With `IDEIL_GUI_TRACE=1` every
drawn frame logs an `ft` line ({name}`IdeilGui.FrameTrace.line`: its step's start, the idle wait's
wake, the Lean side's end and the backend's, the layout as drawn, the wheel events, the editor's
scroll position `sp`, the scrolled pane's `lp` (the panes and lists that scroll by points, the
OUTLINE section, the Key Reference and the scratchpad included; for a panel list, display rows,
{name Ideil.UI.PxScroll.listWindow}`PxScroll.listWindow`), the editor groups' width `gw` in points
and `why`, what asked for the
frame: the pacing flags and the causes the loop noted with {name}`Ideil.UI.noteCause`, an event's
kind or the fields an engine update set), an `fi` line per idle wait (whether an event ended it or
it timed out, so a trace counts the loop's wakes while it draws nothing) and the C side an `ftc`
line (the work's end, the swap, the step's poll and the one before it, the arrival of the frame's
first input at its GLFW callback, the pace) and an `fwh` line per scroll event; C and Lean read the
same monotonic clock. {file}`scripts/trace-stats.py` turns such a log into frame rates, input to
swap,
scroll distances, the layout's movement during a resize and the editor groups' width when the side
bar first changes, the figures the Feel gates read (the line format is in the module docstring of
{api}`IdeilGui.FrameTrace`).

Scroll events reach the reducer one by one, each with its own size: {file}`c/ideil_gui_mbtn.c`
queues
every GLFW scroll callback with its offsets (in hundredths, `hund`, whose Lean model is
{name}`IdeilGui.Mouse.wheelHund`: a NaN offset is no step), {name}`IdeilGui.Mouse.decode` makes one
mouse event
of each
(an event over both axes on its larger axis, the other kept as
{name Ideil.Term.Mouse.cross}`Mouse.cross`), `Ideil.UI.update`
gives it to the wheel's notch-or-trackpad classifier first, and every scrollable surface turns it
into rows through {name Ideil.UI.State.wheelRows}`State.wheelRows` ({api}`Ideil.UI.Wheel`: VS Code's
50 points a notch, a
trackpad delta at 1.25 points a point, Option × 5, the remainder carried to the next event; a
text tab by whole points, {ref "arch-ui-pixel-scroll"}[Pixel Scrolling]). A
wheel over the editor group without the focus is handled on the swapped groups
({name Ideil.UI.State.swapped}`State.swapped`) and the groups swap back, so that group scrolls while
the focus, the popups and
the focused group's caret and selection stay. The test hook
{file}`c/ideil_gui_wheelinj.c` feeds {env}`IDEIL_GUI_INJECT`'s `wheel` lines into GLFW's own scroll
input, so
hidden instances exercise the same path.

# Live Resize
%%%
tag := "arch-gui-resize"
%%%

While the user drags a window's edge, AppKit runs its own event loop inside the backend's event
poll, the first call of a step (`gatherInput`) — on the main thread, inside a job the Lean thread
is waiting for.
No Lean frame would be drawn until the drag ends, and the window would show the last frame
stretched. Instead, GLFW's resize callback (chained after raylib's, so raylib's sizes are already
updated) asks for a frame at the new size: it sets a request and waits; the Lean thread, which is
waiting in the job queue anyway, sees the request and runs the stored closure,
{name}`IdeilGui.liveResize`; that closure's raylib calls come back to the main thread through
a second job slot, which the main thread serves from inside the callback. Lean objects stay on the
Lean thread and raylib calls on the main thread, as everywhere else.

A live frame lays out the state last drawn at the new size, exactly as the resize event will (the
composed grid, the reducer's pure resize, `prepareFrame`), draws it whole and moves the web views;
it reads no input, runs no reducer step, no command and no engine poll, and keeps nothing but the
web views' positions, so the same step, once the poll returns, handles the real resize and draws
its frame at the new size, repainting everything. A nested resize during a live frame is ignored.
The same path serves AppKit's other resizes: the zoom animation (Window > Zoom, the title row's
double click, the green button) and entering and leaving full screen. A menu item chosen through
Accessibility, as the menu bar's own items can be, is performed where the run loop next runs,
mostly in the idle wait ({name IdeilGui.Backend.idle}`Backend.idle`), so the idle wait serves live
frames as the poll does,
with the state last drawn. `IDEIL_GUI_LIVE=off` restores the old behaviour.

A live frame is not swapped. A swap of the GL view's surface reaches the screen at once, while
AppKit shows the window's new size with its Core Animation transaction one to three refreshes later,
and the GL view's layer scales whatever does not fit: that was the resize flicker (text that jumped,
stretched and sharpened, pane edges that jittered, in four frames of five). Instead
{file}`c/ideil_gui_livelayer.m` copies the composed frame into an IOSurface and makes it the
contents of a
layer over the GL view's own contents and under the web views, inside the transaction that carries
the window's new size, so the frame and the size reach the screen together; the layer is pinned to
the top-left, so a mismatch could only crop, never scale. The window server shows a surface's pixels
as they are when it composes, and a commit can take several refreshes to get there, so every live
frame gets a new surface of its size that is never drawn again. The surface's alpha is set to 1
after the copy: blending leaves it below 1 at anti-aliased edges, and the window server composites a
layer's contents as premultiplied over what lies below, which drew text and icons bolder while the
layer was shown; the GL surface itself is opaque. Once the loop has swapped a frame
after the resize and it is on screen, the layer and its surfaces go and the GL view shows the loop's
frames again. `IDEIL_GUI_LIVE=swap` swaps each live frame at once instead (the control the
flicker check compares with). The measurements are in
{file}`docs/measurements/live-resize-flicker.md`.

AppKit sets the next size only when the live frame returns, so the frame's cost is the resize's
pace: to follow the pointer at the display's refresh (16.7 ms at 60 Hz, 8.3 ms at 120 Hz) a live
frame must fit in it. At about 2200 × 1100 points with two editor groups, a web tab and the panel,
it takes about 1.5 ms of layout, 1.5 ms of composition and a swap (`IDEIL_GUI_LIVE_LOG=1` prints
each part), and the window follows the pointer at the display's refresh in nine intervals of ten.
Three costs were removed for that: every cell write of the layout copied its whole row (a shared
array; now {name}`Ideil.Term.Screen.set` writes in place), each text run and chrome operation was a
hand-off (above), and raylib's single vertex buffer made the GPU wait at every rounded shape
({ref "arch-gui-render"}[Rendering]).

# Launch and the Bundle
%%%
tag := "arch-gui-launch"
%%%

{api}`IdeilGui.Entry` is the executable's body: the engine, kernel route and checker chosen as in
the terminal editor, the editor font from {env}`IDEIL_GUI_FONT`, the loop over the raylib backend
wrapped
by the script runner. Two roots run it. {api}`IdeilGui.ProductMain` is the product, the app as
shipped (`ideil-gui-product`): it honours no test hook and links none of the C test objects, but
{file}`c/ideil_gui_nohooks.c` in their place. {api}`IdeilGui.Main` is the test build the suites run
(`ideil-gui`): it installs the test hooks first (`install` of {api}`Ideil.Rt.TestBuild`), so step
scripts, injected input, shots, a timed close and background instances work, and its title ends
with "test mode" while one is set. Every hook is read through {name}`Ideil.Rt.TestHooks.get`,
whose table only the test build fills, and only that module names the variables,
so the product's binary does not contain them. Started as `ideil-gui --viewer <url>` it is only a
web view, which the terminal editor uses to show a site
({ref "arch-sites-viewer"}[The Viewer for the Terminal Editor]).

Before any Lean code, the app's start-up code ({file}`c/ideil_gui_cocoa.m`) receives the documents
macOS
opens it with and puts IDEiL's own toolchain's `bin` on `PATH` when that toolchain is installed (so
the bundled kernel checkers and the tools find their Lean); it runs nothing to find it, and in
particular never runs elan in the opened folder. Documents sent to the running app later
(`open -a IDEiL x`, a drop on the Dock icon, *Open With*) are queued by the native side and arrive
as {name Ideil.UI.AppMsg.openPaths}`AppMsg.openPaths`. With `IDEIL_GUI_TRACE=1` the launch logs its
phases, from `main` to the first
frame.

`IDEiL.app` is assembled by {file}`scripts/bundle-app.sh` (the product by default; `--flavour test`
the
test build, into `dist/test/`): the executable, the icon and the Welcome
page's logo, the Codicons font, the Credits, KaTeX's fonts for the formulas, the built manual for
*Help: Documentation*, and the app's own Lean source with a manifest
({ref "own-source"}[Reading IDEiL's Own Source]). The bundle's identity is stamped into the
Credits and the manual's pages, and the script checks that every resource is in place and that a
product bundle holds no test hook ({file}`scripts/product-check.sh`).

Every bundle carries two build manifests in `Contents/Resources`
({file}`scripts/build-manifest.py`):
`BUILD-INPUTS.json` names what went into the build (the flavour, product or test; the commit,
tree and dirty flag; the hash of the shipped source; the Lean toolchain and hashes of its key
files; the vendored dependencies; raylib; the C compiler, the linkers and the SDK; the build
settings) and the identity line names its hash (`inputs …`); `BUILD-OUTPUTS.json` holds the hash
of every file of the bundle, the executables normalised (the code signature cut off, the identity
slot reset) so that the hashes hold before and after stamping and signing, and the manual as one
tree hash. The script refuses a bundle whose binaries hold a `/Users/` path other than the Lean
toolchain's own, and points the bundled manual's *Source* links at the commit the app was built
from (`main` when the tree had uncommitted changes). The GUI builds only against the raylib that
{file}`lakefile.lean` pins by version and hash (`raylibPin`).

*Help: Verify This Build* ({ref "verify-this-build"}[Verify This Build]) checks the running app
against these manifests in Lean, by the same rules as `scripts/build-manifest.py check`
({api}`Ideil.Project.BuildVerify`): the app is found from the running program (`X.app` around
`Contents/MacOS`, or an `IDEiL.app` beside the terminal editor); the manifests are read with bounds
(size, nesting, whole numbers, entry count) and every path in them must stay inside the app; the app
is walked without following a link, and only walked files are opened, each looked up in the
manifest, so a manifest cannot make the check read outside the app. A program is normalised as the
manifest's writer does (the signature cut off by its load commands, the identity slot reset, the
slot found with the C library's `memmem` and hashed with CommonCrypto through
{file}`c/ideil_rtcheck.c`); the result is grouped (source, build record, programs, other files,
manual, terminal editor, signature) with every problem kept for the printed form. The shell runs it
as a job on its own thread with progress at most every 100 ms and a cancel flag checked between
files ({name Ideil.UI.AppJob.verifyBuild}`AppJob.verifyBuild`, `verifyCancel`); the reducer's side,
a dialog that shows the progress
and then the report, is {api}`Ideil.UI.RunVerify`, and the report's types and text, shared with
`ideil --verify-build`, are {api}`Ideil.UI.VerifyBuild`. The Lean toolchain's runtime libraries are
not in the bundle and not part of this check: the engine checks them when it starts
({ref "arch-engine-shared-runtime"}[The Shared-Runtime Worker]).

# Modules
%%%
tag := "arch-gui-modules"
%%%

: {api}`IdeilGui`, {api}`IdeilGui.Entry`, {api}`IdeilGui.Main`, {api}`IdeilGui.ProductMain`

  The library's root; the executable's body; its roots in the test build (`ideil-gui`) and in the
  product (`ideil-gui-product`).

: {api}`IdeilGui.Backend`

  The interface a window implements, and the editor font's defaults.

: {api}`IdeilGui.Raylib`

  The bindings to the native layer, the backend over them, and the scripted run's driver of the
  real window.

: {api}`IdeilGui.Loop`

  The frame loop: `run`, `step`, `readInput`, `present` and its pace decision `tickPlan`,
  `liveResize`, zoom, the pointer's shape, the window title.

: {api}`IdeilGui.FrameTrace`

  The frame trace's `ft` lines: what a drawn frame gathered, its layout fields, the line.
