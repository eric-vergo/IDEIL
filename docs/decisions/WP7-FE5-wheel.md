# WP7-FE5: one size-aware wheel path

The owner's complaint: "scroll wheel behavior is jumpy/misses clicks (noticeable when scrolling pages)".
Spec: `docs/PLAN-7.md` §3.1 FE5, decisions 5 and 23. Status, consumer list and figures:
`docs/status/WP7-FE5.md`; traces: `docs/qa/round8/wheel/`.

## 1. Where the clicks were lost, and the fix

Two losses, both in IDEiL's own code (the trace of FE1 and the before runs here show them):

1. **The C hook summed a frame's scroll events** into one event per direction (`c/ideil_gui_mbtn.c`), and
2. **every consumer moved a fixed step per event** (3 lines, 3 rows, 1 row), whatever its size.

Five notches inside one frame therefore scrolled 3 lines, not five notches' worth (before: 20 notches in
four one-frame bursts travelled 216 points, 10.8 a notch); a trackpad delta of one point scrolled 54 points
(before: a hundred 1-point deltas travelled 5,400 points).

Now each OS scroll event reaches the reducer with its own size: the hook queues every callback (a full
queue of 128 adds to its last entry, so nothing is ever dropped), `ideil_gui_mouse` emits one word per axis
per event, the decoder makes one `Mouse` per OS event (an event over both axes on its larger axis, the other
in `Mouse.cross`), and every surface takes the event through one helper, `State.wheelRows` →
`WheelState.take` (`Ideil/UI/Wheel.lean`).

## 2. Distance: VS Code's constants, applied in rows with the remainder carried

From Code-OSS `scrollableElement.ts` (checked against the minified 1.145.3 workbench in FE3's scratch copy):
a wheel unit scrolls `SCROLL_WHEEL_SENSITIVITY` = 50 pixels, Alt (Option) multiplies by
`fastScrollSensitivity` = 5, only the predominant axis scrolls (`scrollPredominantAxis`), smooth scrolling is
off in the editor by default, and each event's pixels are rounded away from zero. A Chromium notch is one
unit, so a notch is 50 points; FE3's harness measured 50 pixels a notch for 1, 3, 5 and 10 notches in VS Code
(its synthetic events are notches, so they give no trackpad figure).

**Precise deltas are applied at their own points** (GLFW's 0.1 undone: a hundredth of a step is 0.1 point),
as the plan says. VS Code's units for a Chromium pixel delta are `deltaY / 40`, which at 50 per unit would be
1.25 pixels per trackpad pixel; that factor is inferred from the source, not measured (see question 2 in the
status file).

Until the surfaces scroll by points (FE12, FE13), the distance is applied **in whole rows of the surface's
own row height** (the editor's cell height, 22-point tree, panel and pick rows, 24-point menu and Welcome
rows; three rows a notch in the terminal UI, as before), and **the remainder is carried** to the next event
of the same surface and axis. So N notches travel N × 50 points to within one row, and a stream of small
trackpad deltas travels exactly its sum. VS Code's "round away from zero" becomes: an event in the
direction of travel that would move no row moves one, and the overshoot is carried as a negative remainder,
so a slow swipe answers at once and never travels further than its points (`Wheel.advance`;
`advance_total` is the bookkeeping theorem, TR13 can build on it).

**Units.** The accumulator counts 1/300 of a point: a notch (15,000), a terminal row (5,000, three a notch)
and a terminal column (3,750, four a notch) are all whole numbers, so the terminal UI keeps exactly three
rows a notch with no drift (with hundredths of a point, 5000 / 3 is not whole and a notch down then up
came back one row short).

**One remainder, keyed by the surface.** The reducer keeps one remainder and the surface (and axis) it
belongs to; an event on another surface starts from zero. Lost: a remainder of under one row on a surface
the pointer left. Nothing else needs a remainder per surface, since only one surface takes an event.

## 3. Notch or trackpad without the event's flags

GLFW drops `hasPreciseScrollingDeltas`, `phase` and `momentumPhase`; getting them needs new Objective-C
(decision 23: none). So the kind is inferred by a port of VS Code's `MouseWheelClassifier`: the last five
events, each scored (both axes → trackpad; a non-integer size → +¼; a multiple of the previous size →
−½), averaged with weights ½, ¼, ⅛, 1/16, 1/16, at most ½ → a physical wheel. Scores are kept in integer
quarters and sizes in hundredths of a GLFW step, so the arithmetic is exact. The classifier sees each OS
event once, in `State.update`, before any surface takes it (a press or wheel in the other editor group is
re-dispatched, which would otherwise count it twice).

**One deviation.** In VS Code the verdict only picks a smooth or an immediate scroll; here it picks the
distance (a step is 50 points or 10), so a wrong verdict moves five times too far. Taken as written, the
"multiple of the previous" rule fires when a trackpad delta of a multiple of 10 points (a whole 3.0 steps)
follows a small one (the minimum is clamped to one step, so every whole size is a "multiple" of a sub-step
one), and a momentum tail then jumped (found by the trackpad table in `LeanTests/Wheel.lean`). The rule now
counts only between two events of whole steps, which a wheel's deltas always are. Physical wheels classify as
before; trackpad streams no longer flip.

**What is lost without the flags** (as PLAN-7 §3.1 says):

- *Misclassification stays possible*: a lone first precise delta of exactly one step (10 points) reads as a
  notch (pinned by a test); a run of four or more trackpad deltas that are all multiples of 10 points and
  multiples of each other could flip to "wheel" mid-gesture; a free-spinning or high-resolution mouse that
  delivers fractional line deltas reads as a trackpad (its deltas are then applied at a tenth of their
  size). The owner's hand check and the FE1 log (`fwh` lines) are how to see either.
- *Momentum is applied by magnitude*: the tail arrives as ordinary shrinking deltas and each is scrolled
  by its size, which is what VS Code's editor does in effect (inertia off). Lost: the "gesture ended" and
  "momentum began" signals, so no rubber-band or snap at the end of a fling, no explicit cancel of momentum
  on a click (macOS stops sending momentum on a touch anyway), and no way to tell a momentum tail from a
  slow swipe.
- *No event timestamps*: GLFW passes none, so the classifier cannot use time between events (VS Code
  stores them but does not use them either).

## 4. The wheel scrolls the view, never the selection

Panel lists (`PanelState.scrollList`, and `listWheel` so the pixel lists stop pulling their window back to
the selection), the quick pick (`QuickPickState.scrollBy`), the completion popup, context menus
(`ContextMenu.scrollBy`) and the Welcome page (`State.welcomeTop?`, kept while the selected item stays the
same or stays in view) now move only their view; a key that moves the selection brings it back into view, as
in VS Code. The colour picker and image tabs are not views: there the wheel is a spinner (one value step or
one zoom step per notch's worth of travel, Option not multiplied).

## 5. Exercising GLFW's scroll path without new Objective-C

Real wheel events cannot be posted into a hidden instance without new Objective-C (an `NSEvent` of type
scroll wheel has no C constructor; a `CGEvent` posted to the process goes through the window server, is
routed by pointer location to on-screen windows and is real input). The least invasive hook is in plain C:
`c/ideil_gui_wheelinj.c` follows `IDEIL_GUI_INJECT` for `wheel` lines and, on the main thread, calls
`_glfwInputCursorPos` and `_glfwInputScroll` — the exported internal call that GLFW's
`-[GLFWContentView scrollWheel:]` ends in (read from the disassembly of Homebrew raylib 6.2's
`cocoa_window.m.o`: `scrollingDeltaX/Y`, × 0.1 when `hasPreciseScrollingDeltas`, skip both zero, then
`_glfwInputScroll`). Precise lines are multiplied by 0.1 the same way. From there IDEiL's own callback, the
queue, the words, the decoder and the reducer run exactly as for an OS event; `ms 0` delivers a line's events
in one main-thread job, so they reach one frame. Not covered: AppKit's routing of the event to the view and
`scrollWheel:`'s reading of the `NSEvent` (the owner's hand check).

## 6. Web tabs

A wheel over a web tab never reaches IDEiL's wheel path: the WKWebView sits in its host view
(`c/ideil_gui_webview3.m`) above the GL view, AppKit sends the scroll to the view under the pointer, the page
scrolls it natively, and what the page leaves (at its top or bottom) is swallowed by the host's empty
`scrollWheel:`. Only the overlay holes (popups over the page) and the toolbar route to the GL view, and the
reducer now leaves a web tab's text area alone. So IDEiL does not intercept or re-post web-tab wheel events.

What IDEiL does do is **pump the event queue at its own pace**: an event that arrives while the loop idles is
only peeked by the idle wait (`c/ideil_gui_idle.m`, `dequeue:NO`); the loop then draws a whole GL frame, waits
to the 60 Hz pace and only then polls, which is when AppKit dispatches the scroll to the web view. Every
web-tab scroll event therefore costs a GL frame and reaches WebKit up to a frame late, and a 120 Hz stream of
trackpad deltas reaches it in pairs at 60 Hz — the shape of "jumpy when scrolling pages". The fix is FE6's
(display-rate pacing and input polled at the start of the frame, `IdeilGui/Loop.lean`, `c/ideil_gui.c`), not
this package's; the hand check in the status file measures it.
