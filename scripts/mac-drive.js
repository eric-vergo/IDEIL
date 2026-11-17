// Released under Apache 2.0 license as described in the file LICENSE.
// Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
// Helper for scripts/mac-drive.sh (JXA: `osascript -l JavaScript mac-drive.js <cmd> ...`): window
// queries and real mouse and keyboard events for the IDEiL app. JXA because it reaches Quartz
// (CGEvent, CGWindowList) through the Objective-C bridge, which neither the system Python (it has
// no Quartz module) nor AppleScript offers (it cannot right-click or drag).
//   window <pid>,<pid>...        -> "id x y w h" of the largest on-screen window of those pids
//   webwindow <pid>,<pid>...     -> the same for the web window: the window titled
//                                   Web View / Blueprint / Documentation, else the smallest other one
//   frontpid                     -> the frontmost application's pid
//   display                      -> the displays now, one per line: "x y w h (points) scale hz"
//   screens                      -> each screen's frame, one "x y w h" line, in pointer coordinates
//   visible                      -> the main screen's frame without the menu bar and the Dock, likewise
//   click <x> <y> [right] [n]    -> mouse down/up at screen point (n = click count, default 1)
//   tap <x> <y> [ms]             -> left down/up `ms` apart (default 8), no motion first
//   drag <x1> <y1> <x2> <y2>     -> left down at 1, moves in 10 steps, up at 2
//   move <x> <y>                 -> pointer motion (hover)
//   wheel <x> <y> <n> [shift]    -> n line notches (positive: down)
//   key <keycode> [ctrl] [shift] [alt] [cmd]
//                                -> modifier keys pressed (and held for 60 ms), the key, released:
//                                   raylib reads Ctrl/Shift/Alt as key state at frame time, so a
//                                   System Events `keystroke ... using {control down}` (all in a
//                                   few microseconds) reaches the app without its modifier
//   type <text>                  -> the text as Unicode key events (no System Events)
//   edgedrag <x0> <y0> <profile> <step ms> <x1> <y1> [<x2> <y2> ...]
//                                -> a left press at (x0, y0) (the topmost window there is the pid's:
//                                   its resize margin), drags along the waypoints at the profile's
//                                   speed (speedFn: constant, ramps, steps, stop-and-go, sine, a
//                                   seeded random walk), one
//                                   event every step, and the release at the last one, through the
//                                   HID event stream (the one verb that does: AppKit resizes only for
//                                   a press from the window server), the pointer put back after;
//                                   mouse events only, the release posted on every exit path; at
//                                   most 10 s and 1500 points from the press; stopped (released)
//                                   when the displays' configuration changes (mac-drive.sh edgedrag)
//   release <x> <y>              -> a left release at (x, y) into the HID event stream, without the
//                                   frontmost check (the exit path of an interrupted edgedrag)
// Coordinates are screen points. Environment: IDEIL_DRIVE_PID (the pinned pid, required for
// events), IDEIL_DRIVE_POST=hid, IDEIL_DRIVE_DRYRUN=1 and IDEIL_DRIVE_DRYFRAME="x y w h" (see
// below; `window`: a dry run that reads the real windows); IDEIL_DRIVE_DRYSTOP=<n> stops a dry-run edgedrag after n drags (its release path).
// Exit status: 0; 3 when an event is refused (nothing posted).
//
// SAFETY (docs/QA-GUI.md "Safety"): every event
// goes through `emit`, which
//   - is only ever given LeftMouseDown/Up/Dragged, RightMouseDown/Up, OtherMouseDown/Up,
//     MouseMoved, ScrollWheel and KeyDown/KeyUp events (no system-defined / NX events, no taps);
//   - posts to the pinned pid (IDEIL_DRIVE_PID) with CGEventPostToPid, never to the HID tap unless
//     IDEIL_DRIVE_POST=hid (then still guarded); the one exception is edgedrag (postDrag, release),
//     guarded by the GUI lock, the frontmost check per event, guardTop at the press and its bounds;
//   - refuses (exit 3, nothing posted) when the pinned pid is not the frontmost application, when a
//     pointer event's point is outside the pid's on-screen windows, for a key code off the
//     allow-list, and for the dangerous chords (Ctrl+Option+Cmd together, Cmd-Q with Shift / Option /
//     Ctrl, Cmd-Option-Esc, Cmd-Tab, Cmd-Space, Ctrl-Space, Ctrl-arrows);
//   - with IDEIL_DRIVE_DRYRUN=1 prints each event instead of posting it (`mac-drive.sh selftest`).
ObjC.import('CoreGraphics');
ObjC.import('Foundation');
ObjC.import('AppKit');
ObjC.import('stdlib');
ObjC.import('QuartzCore');

// env(k): the value of the environment variable k as a JS string, '' when unset.
function env(k) { var v = $.NSProcessInfo.processInfo.environment.objectForKey(k); return v.isNil() ? '' : v.js; }
var DRY = env('IDEIL_DRIVE_DRYRUN') === '1';
// the made-up frame of a dry run ('' when none is given, or `window`: the real windows are read)
var DRYFRAME = env('IDEIL_DRIVE_DRYFRAME') === 'window' ? '' : env('IDEIL_DRIVE_DRYFRAME');
var PID = Number(env('IDEIL_DRIVE_PID') || 0);
var HID = env('IDEIL_DRIVE_POST') === 'hid';
var OUT = [];
// sleepMs(ms): pause for ms milliseconds; does nothing in a dry run.
function sleepMs(ms) { if (!DRY) $.NSThread.sleepForTimeInterval(ms / 1000); }
// refuse(why): abort the command with the error `REFUSED: <why>`; run turns it into exit status 3
// with nothing posted.
function refuse(why) { throw new Error('REFUSED: ' + why); }

var MOUSE = {};  // the only pointer event types ever created
[$.kCGEventLeftMouseDown, $.kCGEventLeftMouseUp, $.kCGEventLeftMouseDragged, $.kCGEventRightMouseDown,
 $.kCGEventRightMouseUp, $.kCGEventOtherMouseDown, $.kCGEventOtherMouseUp, $.kCGEventMouseMoved].forEach(function (t) { MOUSE[t] = 1; });
// ordinary keys: letters, digits, punctuation (0-50), Backspace 51, Esc 53, F1-F12, Home End PgUp
// PgDn Delete, arrows; modifiers 55 Cmd, 56 Shift, 58 Option, 59 Control (nothing else)
var KEYS = {};
for (var c = 0; c <= 50; c++) KEYS[c] = 1;
[51, 53, 96, 97, 98, 99, 100, 101, 103, 109, 111, 118, 120, 122, 115, 116, 117, 119, 121, 123, 124, 125, 126]
  .forEach(function (k) { KEYS[k] = 1; });
var MODS = { 55: 1, 56: 1, 58: 1, 59: 1 };

// allWindows(): the on-screen windows of all applications, front to back, as CGWindowList info
// dictionaries (desktop elements excluded).
function allWindows() {
  return ObjC.deepUnwrap(ObjC.castRefToObject(
    $.CGWindowListCopyWindowInfo($.kCGWindowListOptionOnScreenOnly | $.kCGWindowListExcludeDesktopElements, 0)));
}
// frames(): the bounds {X, Y, Width, Height} (screen points) of the pinned pid's normal-layer
// on-screen windows; in a dry run with IDEIL_DRIVE_DRYFRAME, that one frame.
function frames() {
  if (DRY && DRYFRAME) {
    var f = DRYFRAME.split(' ').map(Number);
    return [{ X: f[0], Y: f[1], Width: f[2], Height: f[3] }];
  }
  return allWindows().filter(function (w) { return w.kCGWindowOwnerPID === PID && w.kCGWindowLayer === 0; })
    .map(function (w) { return w.kCGWindowBounds; });
}
// guardFront(): refuse unless a pid is pinned and (outside a dry run) it is the frontmost
// application.
function guardFront() {
  if (!PID) refuse('no pinned pid (IDEIL_DRIVE_PID)');
  if (DRY) return;
  var f = $.NSWorkspace.sharedWorkspace.frontmostApplication;
  if (f.isNil() || f.processIdentifier !== PID) refuse('pid ' + PID + ' is not the frontmost application');
}
// the pinned pid's window under (x, y) (its window number: AppKit routes a pid-posted mouse event
// by it), else a refusal
function guardPt(x, y) {
  if (!(isFinite(x) && isFinite(y))) refuse('bad point ' + x + ' ' + y);
  if (DRY && DRYFRAME) {
    var f = frames()[0];
    if (x >= f.X && y >= f.Y && x < f.X + f.Width && y < f.Y + f.Height) return 1;
    refuse('point ' + x + ' ' + y + ' is outside the windows of pid ' + PID);
  }
  var hit = allWindows().find(function (w) { var b = w.kCGWindowBounds;  // front to back
    return w.kCGWindowLayer === 0 && x >= b.X && y >= b.Y && x < b.X + b.Width && y < b.Y + b.Height; });
  if (!hit || hit.kCGWindowOwnerPID !== PID) refuse('point ' + x + ' ' + y + ' is not on a window of pid ' + PID);
  return hit.kCGWindowNumber;
}
// emit(e, what): the one place an event leaves this helper: post the CGEvent e to the pinned pid
// (CGEventPostToPid), or to the HID tap with IDEIL_DRIVE_POST=hid; in a dry run record the text
// `what` in the output instead and post nothing.
function emit(e, what) {
  if (DRY) { OUT.push(what); return; }
  if (HID) $.CGEventPost($.kCGHIDEventTap, e); else $.CGEventPostToPid(PID, e);
}
// post(type, x, y, button, clicks): post one mouse event of an allowed type at the screen point (x,
// y) (points) after guardFront and guardPt; clicks is the click count carried in the event (0 for
// pure motion). The number of the window under the point is stamped into the event so AppKit routes
// it.
function post(type, x, y, button, clicks) {
  if (!MOUSE[type]) refuse('mouse event type ' + type);
  guardFront(); var win = guardPt(x, y);
  var e = $.CGEventCreateMouseEvent($(), type, $.CGPointMake(x, y), button);
  $.CGEventSetIntegerValueField(e, $.kCGMouseEventClickState, clicks || 0);
  $.CGEventSetIntegerValueField(e, 91, win);  // kCGMouseEventWindowUnderMousePointer
  $.CGEventSetIntegerValueField(e, 92, win);  // ... ThatCanHandleThisEvent
  $.CGEventSetFlags(e, 0);
  emit(e, 'mouse type=' + type + ' x=' + x + ' y=' + y + ' button=' + button + ' clicks=' + (clicks || 0));
}
// displaySig(): the displays' configuration as text (each screen's frame in points, backing scale and
// refresh rate), read fresh each time.
function displaySig() {
  var out = [], ss = $.NSScreen.screens;
  for (var i = 0; i < ss.count; i++) {
    var sc = ss.objectAtIndex(i), f = sc.frame;
    out.push([f.origin.x, f.origin.y, f.size.width, f.size.height, sc.backingScaleFactor,
      sc.respondsToSelector('maximumFramesPerSecond') ? sc.maximumFramesPerSecond : 0].join(' '));
  }
  return out.join('\n');
}
// screenRects(visible): one "x y w h" line per screen, in the global coordinates pointer events and
// window frames use (points, the origin at the main screen's top-left corner, y downwards): each
// screen's whole frame, or with `visible` the main screen's frame without the menu bar and the Dock.
function screenRects(visible) {
  var out = [], ss = $.NSScreen.screens;
  if (ss.count === 0) return '';
  var mainH = ss.objectAtIndex(0).frame.size.height;
  for (var i = 0; i < (visible ? 1 : ss.count); i++) {
    var sc = ss.objectAtIndex(i), f = visible ? sc.visibleFrame : sc.frame;
    out.push([Math.round(f.origin.x), Math.round(mainH - (f.origin.y + f.size.height)),
      Math.round(f.size.width), Math.round(f.size.height)].join(' '));
  }
  return out.join('\n');
}
var DRAG_SIG = null;  // edgeDrag's display configuration at its start

// postDrag(type, x, y, clicks): post one event of an edge drag into the HID event stream after
// guardFront: AppKit starts a window resize only for a press that comes through the window server
// (a pid-posted press on the frame does nothing), so this verb, unlike the others, moves the real
// pointer. The press point was checked by guardTop; the drag's points lie on its own bounded path.
function postDrag(type, x, y, clicks) {
  if (!MOUSE[type]) refuse('mouse event type ' + type);
  guardFront();
  if (DRAG_SIG !== null && !DRY && displaySig() !== DRAG_SIG) refuse('the display configuration changed during the drag');
  var e = $.CGEventCreateMouseEvent($(), type, $.CGPointMake(x, y), $.kCGMouseButtonLeft);
  $.CGEventSetIntegerValueField(e, $.kCGMouseEventClickState, clicks);
  $.CGEventSetFlags(e, 0);
  if (DRY) { OUT.push('mouse type=' + type + ' x=' + Math.round(x) + ' y=' + Math.round(y) + ' button=0 clicks=' + clicks + ' hid'); return; }
  $.CGEventPost($.kCGHIDEventTap, e);
}
// passive(w): a window that never takes a press: fully transparent, the pointer's own window, or the
// Dock's window over the whole desktop (its click-through backdrop at layer 20).
function passive(w) {
  var b = w.kCGWindowBounds, f = $.NSScreen.mainScreen.frame;
  return w.kCGWindowAlpha === 0 || (w.kCGWindowOwnerName === 'Window Server' && w.kCGWindowName === 'Cursor') ||
    (w.kCGWindowOwnerName === 'Dock' && b.X === 0 && b.Y === 0 && b.Width >= f.size.width && b.Height >= f.size.height);
}
// guardTop(x, y): refuse unless the frontmost on-screen window at (x, y), of any layer (a banner, a
// panel or a menu of another app included; passive windows skipped), belongs to the pinned pid, so
// that a press through the window server lands on IDEiL's window.
function guardTop(x, y) {
  if (!(isFinite(x) && isFinite(y))) refuse('bad point ' + x + ' ' + y);
  if (DRY) { guardPt(x, y); return; }
  var hit = allWindows().find(function (w) { var b = w.kCGWindowBounds;
    return !passive(w) && x >= b.X && y >= b.Y && x < b.X + b.Width && y < b.Y + b.Height; });
  if (!hit || hit.kCGWindowOwnerPID !== PID)
    refuse('the window at ' + x + ' ' + y + ' is not one of pid ' + PID + (hit ? ' (' + hit.kCGWindowOwnerName + ')' : ''));
}
// release(x, y): a left release at (x, y) into the HID event stream, without the frontmost check: it
// ends a drag that was cut short and is harmless when no button is down.
function release(x, y) {
  if (!PID) refuse('no pinned pid (IDEIL_DRIVE_PID)');
  if (!(isFinite(x) && isFinite(y))) refuse('bad point ' + x + ' ' + y);
  var e = $.CGEventCreateMouseEvent($(), $.kCGEventLeftMouseUp, $.CGPointMake(x, y), $.kCGMouseButtonLeft);
  $.CGEventSetIntegerValueField(e, $.kCGMouseEventClickState, 1);
  $.CGEventSetFlags(e, 0);
  if (DRY) { OUT.push('mouse type=' + $.kCGEventLeftMouseUp + ' x=' + Math.round(x) + ' y=' + Math.round(y) + ' button=0 clicks=1 hid'); return; }
  $.CGEventPost($.kCGHIDEventTap, e);
}
// speedFn(spec, len): the pointer's speed (points a second) as a function of the time since the motion
// started (t, s) and the distance already covered (s, points), from a profile: `N` (constant),
// `ramp/A/B` (from A to B linearly over the path), `step/A/B` (A for the first half, then B),
// `stopgo/V/MS` (V for MS ms, still for MS ms, and again), `sine/M/A/HZ` (M + A sin(2 pi HZ t), at
// least 20), `human/SEED/M` (a seeded random walk of the speed around M: a new acceleration of up to
// 8000 points/s^2 every 40 ms, the speed kept within 30 .. 3 M). Refuses anything else.
function speedFn(spec, len) {
  var p = String(spec).split('/'), v = p.slice(1).map(Number);
  var ok = function (x) { return isFinite(x) && x >= 10 && x <= 10000; };
  if (p.length === 1 && ok(Number(p[0]))) { var c = Number(p[0]); return function () { return c; }; }
  if (p[0] === 'ramp' && ok(v[0]) && ok(v[1])) return function (t, s) { return v[0] + (v[1] - v[0]) * Math.min(1, s / len); };
  if (p[0] === 'step' && ok(v[0]) && ok(v[1])) return function (t, s) { return s < len / 2 ? v[0] : v[1]; };
  if (p[0] === 'stopgo' && ok(v[0]) && v[1] >= 20 && v[1] <= 2000)
    return function (t) { return Math.floor(t * 1000 / v[1]) % 2 === 0 ? v[0] : 0; };
  if (p[0] === 'sine' && ok(v[0]) && v[1] >= 0 && v[1] <= 10000 && v[2] > 0 && v[2] <= 20)
    return function (t) { return Math.max(20, v[0] + v[1] * Math.sin(2 * Math.PI * v[2] * t)); };
  if (p[0] === 'human' && isFinite(v[0]) && ok(v[1])) {
    var seed = v[0] >>> 0, speed = v[1], acc = 0, next = 0;
    var rnd = function () {  // mulberry32: the same seed, the same profile
      seed = (seed + 0x6D2B79F5) >>> 0; var x = seed;
      x = Math.imul(x ^ (x >>> 15), x | 1); x ^= x + Math.imul(x ^ (x >>> 7), x | 61);
      return ((x ^ (x >>> 14)) >>> 0) / 4294967296; };
    var last = 0;
    return function (t) {
      while (next <= t) { acc = (rnd() * 2 - 1) * 8000; next += 0.04; }
      speed = Math.min(3 * v[1], Math.max(30, speed + acc * (t - last))); last = t;
      return speed; };
  }
  refuse('speed profile ' + spec + ' (N, ramp/A/B, step/A/B, stopgo/V/MS, sine/M/A/HZ, human/SEED/M)');
}
// edgeDrag(argv): the edgedrag verb (x0 y0 profile step x1 y1 ...): plans the whole path first, one
// point every step along the waypoints at the profile's speed, and refuses before posting anything
// when a waypoint is more than 1500 points from the press, the path takes more than 10 s, the profile
// is unknown or the step is outside 1..100 ms; then the press, the drags on a fixed schedule (each
// event at its planned time, so a slow post does not stretch the path) and the release, which a
// finally block posts when anything stops the drag on the way. With IDEIL_DRIVE_LOG=<file> every
// posted event is written there afterwards: `<seconds on the CACurrentMediaTime clock> <type> <x>
// <y>`, the same clock wincap's frame times and the app's live-frame log use.
function edgeDrag(argv) {
  var x0 = Number(argv[0]), y0 = Number(argv[1]), spec = argv[2], step = Number(argv[3]), a = argv.slice(4).map(Number);
  if (!(step >= 1 && step <= 100)) refuse('step ' + step + ' (1..100 ms)');
  if (a.length < 2 || a.length % 2) refuse('edgedrag needs waypoints');
  var pts = [], len = 0;
  for (var i = 0; i < a.length; i += 2) {
    if (!(isFinite(a[i]) && isFinite(a[i + 1]))) refuse('bad waypoint');
    if (Math.abs(a[i] - x0) > 1500 || Math.abs(a[i + 1] - y0) > 1500) refuse('waypoint more than 1500 points from the press');
    pts.push([a[i], a[i + 1]]);
  }
  var path = [[x0, y0]].concat(pts), seg = [];
  for (var j = 1; j < path.length; j++) {
    var d = Math.hypot(path[j][0] - path[j - 1][0], path[j][1] - path[j - 1][1]); seg.push(d); len += d;
  }
  // the plan: the distance covered at each step, by the profile, until the path's end
  var v = speedFn(spec, len), plan = [], s = 0, t = 0, dt = step / 1000;
  while (s < len) {
    s = Math.min(len, s + v(t, s) * dt); t += dt; plan.push(s);
    if (t > 10) refuse('the path takes more than 10000 ms');
  }
  var at = function (s) {  // the point at arc length s along the path
    var q = 1;
    while (q < path.length - 1 && s > seg[q - 1]) { s -= seg[q - 1]; q++; }
    var f = seg[q - 1] > 0 ? Math.min(1, s / seg[q - 1]) : 1;
    return [path[q - 1][0] + (path[q][0] - path[q - 1][0]) * f, path[q - 1][1] + (path[q][1] - path[q - 1][1]) * f];
  };
  guardFront(); guardTop(x0, y0);
  DRAG_SIG = displaySig();  // a monitor change mid-drag stops it (released in the finally)
  var home = DRY ? null : $.CGEventGetLocation($.CGEventCreate($()));  // the pointer, put back after
  var last = [x0, y0], down = false, posted = 0, log = [], logf = env('IDEIL_DRIVE_LOG');
  var note = function (type, p) { if (logf) log.push(($.CACurrentMediaTime()).toFixed(6) + ' ' + type + ' ' + p[0].toFixed(2) + ' ' + p[1].toFixed(2)); };
  try {
    postDrag($.kCGEventMouseMoved, x0, y0, 0); sleepMs(50);
    guardTop(x0, y0);
    postDrag($.kCGEventLeftMouseDown, x0, y0, 1); down = true; note('down', last); sleepMs(60);
    var t0 = Date.now();
    for (var k = 0; k < plan.length; k++) {
      last = at(plan[k]);
      if (!DRY) { var wait = t0 + (k + 1) * step - Date.now(); if (wait > 0) sleepMs(wait); }
      postDrag($.kCGEventLeftMouseDragged, last[0], last[1], 1); posted++; note('drag', last);
      if (DRY && posted === Number(env('IDEIL_DRIVE_DRYSTOP'))) refuse('dry run stopped after ' + posted + ' drags');
    }
    sleepMs(30);
    postDrag($.kCGEventLeftMouseUp, last[0], last[1], 1); down = false; note('up', last);
  } finally {
    if (down) { release(last[0], last[1]); note('release', last); }
    if (home) { var mv = $.CGEventCreateMouseEvent($(), $.kCGEventMouseMoved, home, $.kCGMouseButtonLeft); $.CGEventPost($.kCGHIDEventTap, mv); }
    if (logf) $(log.join('\n') + '\n').writeToFileAtomicallyEncodingError(logf, true, $.NSUTF8StringEncoding, null);
  }
  return 'ok ' + posted + ' drags in ' + Math.round(plan.length * step) + ' ms';
}

// scroll(x, y, dir, shift): post one line-unit scroll wheel event at (x, y) (points) with the
// signed line delta dir (wheel passes -1 for a downward notch, +1 for an upward one); shift sets
// the Shift flag.
function scroll(x, y, dir, shift) {
  guardFront(); var win = guardPt(x, y);
  var e = $.CGEventCreateScrollWheelEvent2($(), $.kCGScrollEventUnitLine, 1, dir, 0, 0);
  $.CGEventSetLocation(e, $.CGPointMake(x, y));
  $.CGEventSetFlags(e, shift ? $.kCGEventFlagMaskShift : 0);
  $.CGEventSetIntegerValueField(e, 91, win); $.CGEventSetIntegerValueField(e, 92, win);
  emit(e, 'scroll x=' + x + ' y=' + y + ' lines=' + dir + (shift ? ' shift' : ''));
}
// keyEv(code, down, flags): post one key-down (down true) or key-up event for the virtual key code,
// which must be on the allow-list (ordinary keys or the four modifier keys), with the modifier flag
// mask `flags` set on the event.
function keyEv(code, down, flags) {
  if (!KEYS[code] && !MODS[code]) refuse('key code ' + code + ' is not on the allow-list');
  guardFront();
  var e = $.CGEventCreateKeyboardEvent($(), code, down);
  $.CGEventSetFlags(e, flags);
  emit(e, 'key code=' + code + (down ? ' down' : ' up') + ' flags=0x' + flags.toString(16));
}
// chordOk(code, held): refuse the dangerous chords and any key code off the allow-list; held is the
// array of modifier names (ctrl, shift, alt, cmd) held with the key. Returns nothing when allowed.
function chordOk(code, held) {
  var h = {}; held.forEach(function (m) { h[m] = 1; });
  if (h.ctrl && h.alt && h.cmd) refuse('Ctrl+Option+Cmd chord');
  if (code === 12 && h.cmd && (h.shift || h.alt || h.ctrl)) refuse('Cmd-Q with Shift / Option / Ctrl');
  if (code === 53 && h.cmd && h.alt) refuse('Cmd-Option-Esc');
  if ((code === 48 || code === 49) && h.cmd) refuse('Cmd-Tab / Cmd-Space');
  if (code === 49 && h.ctrl) refuse('Ctrl-Space');
  if (code >= 123 && code <= 126 && h.ctrl) refuse('Ctrl-arrow (Mission Control / Spaces)');
  if (!KEYS[code]) refuse('key code ' + code + ' is not on the allow-list');
}

// run(argv): the entry point osascript calls with the arguments (argv[0] is the verb): runs main
// and returns its output (in a dry run: that followed by the recorded events, one per line). A
// refusal prints `mac-drive: REFUSED: ...` on stderr (in a dry run after the events recorded before
// it, on stdout) and exits with status 3; other errors propagate.
function run(argv) {
  try { var r = main(argv); return DRY ? [r].concat(OUT).join('\n') : r; }
  catch (err) {
    if (String(err.message).indexOf('REFUSED') !== 0) throw err;
    if (DRY && OUT.length) $.NSFileHandle.fileHandleWithStandardOutput.writeData($(OUT.join('\n') + '\n').dataUsingEncoding($.NSUTF8StringEncoding));
    $.NSFileHandle.fileHandleWithStandardError.writeData($('mac-drive: ' + err.message + '\n').dataUsingEncoding($.NSUTF8StringEncoding));
    $.exit(3);
  }
}

// main(argv): execute one verb (window, webwindow, frontpid, click, tap, drag, key, type, move,
// wheel, edgedrag, release; see the header) and return its output text: window data, the pid, 'ok' after an event
// verb, or `unknown command <verb>`. Coordinates are screen points; pauses are in milliseconds.
function main(argv) {
  var cmd = argv[0];
  if (cmd === 'window') {
    var pids = argv[1].split(',').map(Number);
    var best = null;
    for (var w of allWindows()) {
      if (pids.indexOf(w.kCGWindowOwnerPID) < 0 || w.kCGWindowLayer !== 0) continue;
      var b = w.kCGWindowBounds;
      if (!best || b.Width * b.Height > best.b.Width * best.b.Height) best = { id: w.kCGWindowNumber, b: b };
    }
    if (!best) return 'none';
    return [best.id, best.b.X, best.b.Y, best.b.Width, best.b.Height].join(' ');
  }
  if (cmd === 'webwindow') {
    var pids2 = argv[1].split(',').map(Number);
    var ws = allWindows()
      .filter(function (w) { return pids2.indexOf(w.kCGWindowOwnerPID) >= 0 && w.kCGWindowLayer === 0; })
      .sort(function (a, b) { return a.kCGWindowBounds.Width * a.kCGWindowBounds.Height - b.kCGWindowBounds.Width * b.kCGWindowBounds.Height; });
    var named = ws.filter(function (w) { return ['Web View', 'Blueprint', 'Documentation'].indexOf(w.kCGWindowName) >= 0; });
    var pick = named.length ? named[0] : (ws.length > 1 ? ws[0] : null);
    if (!pick) return 'none';
    var wb = pick.kCGWindowBounds;
    return [pick.kCGWindowNumber, wb.X, wb.Y, wb.Width, wb.Height].join(' ');
  }
  if (cmd === 'display') return displaySig();
  if (cmd === 'screens' || cmd === 'visible') return screenRects(cmd === 'visible');
  if (cmd === 'frontpid') {
    var fa = $.NSWorkspace.sharedWorkspace.frontmostApplication;
    return fa.isNil() ? '0' : String(fa.processIdentifier);
  }
  var n = argv.map(Number);
  if (cmd === 'click') {
    var right = argv[3] === 'right';
    var clicks = argv.length > 4 ? n[4] : (argv[3] && argv[3] !== 'right' && argv[3] !== 'left' ? n[3] : 1);
    var down = right ? $.kCGEventRightMouseDown : $.kCGEventLeftMouseDown;
    var up = right ? $.kCGEventRightMouseUp : $.kCGEventLeftMouseUp;
    var btn = right ? $.kCGMouseButtonRight : $.kCGMouseButtonLeft;
    post($.kCGEventMouseMoved, n[1], n[2], btn, 0);
    sleepMs(50);
    for (var i = 1; i <= clicks; i++) {
      post(down, n[1], n[2], btn, i); sleepMs(30);
      post(up, n[1], n[2], btn, i); sleepMs(30);
    }
    return 'ok';
  }
  if (cmd === 'tap') {  // down and up `ms` apart (default 8) with no motion event first
    var hold = argv.length > 3 ? n[3] : 8;
    post($.kCGEventLeftMouseDown, n[1], n[2], $.kCGMouseButtonLeft, 1); sleepMs(hold);
    post($.kCGEventLeftMouseUp, n[1], n[2], $.kCGMouseButtonLeft, 1);
    return 'ok';
  }
  if (cmd === 'drag') {
    post($.kCGEventMouseMoved, n[1], n[2], $.kCGMouseButtonLeft, 0); sleepMs(50);
    post($.kCGEventLeftMouseDown, n[1], n[2], $.kCGMouseButtonLeft, 1); sleepMs(80);
    for (var s = 1; s <= 10; s++) {
      post($.kCGEventLeftMouseDragged, n[1] + (n[3] - n[1]) * s / 10, n[2] + (n[4] - n[2]) * s / 10,
        $.kCGMouseButtonLeft, 0);
      sleepMs(30);
    }
    post($.kCGEventLeftMouseUp, n[3], n[4], $.kCGMouseButtonLeft, 1);
    return 'ok';
  }
  if (cmd === 'key') {
    var mods = { ctrl: [59, $.kCGEventFlagMaskControl], shift: [56, $.kCGEventFlagMaskShift],
                 alt: [58, $.kCGEventFlagMaskAlternate], cmd: [55, $.kCGEventFlagMaskCommand] };
    var held = argv.slice(2).filter(function (m) { return mods[m]; });
    chordOk(n[1], held);
    var flags = 0;
    for (var m of held) { flags |= mods[m][1]; keyEv(mods[m][0], true, flags); sleepMs(20); }
    sleepMs(held.length ? 60 : 0);
    keyEv(n[1], true, flags); sleepMs(40); keyEv(n[1], false, flags);
    sleepMs(held.length ? 60 : 0);
    for (var m2 of held.reverse()) { flags &= ~mods[m2][1]; keyEv(mods[m2][0], false, flags); sleepMs(20); }
    return 'ok';
  }
  if (cmd === 'type') {  // Unicode key events (key code 0 carries the string), no modifiers
    var text = argv.slice(1).join(' ');
    guardFront();
    for (var ch of text) {
      [true, false].forEach(function (d) {
        var e = $.CGEventCreateKeyboardEvent($(), 0, d);
        $.CGEventSetFlags(e, 0);
        var u = ch.charCodeAt(0);
        $.CGEventKeyboardSetUnicodeString(e, 1, [u]);
        emit(e, 'type ' + JSON.stringify(ch) + (d ? ' down' : ' up'));
      });
      sleepMs(15);
    }
    return 'ok';
  }
  if (cmd === 'edgedrag') return edgeDrag(argv.slice(1));
  if (cmd === 'release') { release(n[1], n[2]); return 'ok'; }
  if (cmd === 'move') { post($.kCGEventMouseMoved, n[1], n[2], $.kCGMouseButtonLeft, 0); return 'ok'; }
  if (cmd === 'wheel') {
    // n[3] line notches (positive: down), one event each; `shift` holds Shift
    post($.kCGEventMouseMoved, n[1], n[2], $.kCGMouseButtonLeft, 0); sleepMs(50);
    var count = Math.abs(n[3] || 1), dir = (n[3] || 1) < 0 ? 1 : -1;
    var shiftHeld = argv[4] === 'shift';
    if (shiftHeld) { keyEv(56, true, $.kCGEventFlagMaskShift); sleepMs(60); }
    for (var w2 = 0; w2 < count; w2++) { scroll(n[1], n[2], dir, shiftHeld); sleepMs(80); }
    if (shiftHeld) { sleepMs(60); keyEv(56, false, 0); }
    return 'ok';
  }
  return 'unknown command ' + cmd;
}
