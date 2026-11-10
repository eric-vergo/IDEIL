// QA-0 helper for scripts/mac-drive.sh (JXA: `osascript -l JavaScript mac-drive.js <cmd> ...`).
// Quartz through the Objective-C bridge, because the system Python has no Quartz module and
// AppleScript cannot right-click or drag. No new C.
//   window <pid>,<pid>...        -> "id x y w h" of the largest on-screen window of those pids
//   webwindow <pid>,<pid>...     -> the same for the web window (round 4 B3): the window titled
//                                   Web View / Blueprint / Documentation, else the smallest other one
//   frontpid                     -> the frontmost application's pid
//   click <x> <y> [right] [n]    -> mouse down/up at screen point (n = click count, default 1)
//   tap <x> <y> [ms]             -> left down/up `ms` apart (default 8), no motion first (F-3, QA8-302)
//   drag <x1> <y1> <x2> <y2>     -> left down at 1, moves in 10 steps, up at 2
//   move <x> <y>                 -> pointer motion (hover)
//   wheel <x> <y> <n> [shift]    -> n line notches (positive: down)
//   key <keycode> [ctrl] [shift] [alt] [cmd]
//                                -> modifier keys pressed (and held for 60 ms), the key, released:
//                                   raylib reads Ctrl/Shift/Alt as key state at frame time, so a
//                                   System Events `keystroke ... using {control down}` (all in a
//                                   few microseconds) reaches the app without its modifier
//   type <text>                  -> the text as Unicode key events (no System Events)
//
// F-3 SAFETY (docs/decisions/WP5-F3-shutdown-incident.md, docs/QA-GUI.md "Safety"): every event
// goes through `emit`, which
//   - is only ever given LeftMouseDown/Up/Dragged, RightMouseDown/Up, OtherMouseDown/Up,
//     MouseMoved, ScrollWheel and KeyDown/KeyUp events (no system-defined / NX events, no taps);
//   - posts to the pinned pid (IDEIL_DRIVE_PID) with CGEventPostToPid, never to the HID tap unless
//     IDEIL_DRIVE_POST=hid (then still guarded);
//   - refuses (exit 3, nothing posted) when the pinned pid is not the frontmost application, when a
//     pointer event's point is outside the pid's on-screen windows, for a key code off the
//     allow-list, and for the dangerous chords (Ctrl+Option+Cmd together, Cmd-Q with Shift / Option /
//     Ctrl, Cmd-Option-Esc, Cmd-Tab, Cmd-Space, Ctrl-Space, Ctrl-arrows);
//   - with IDEIL_DRIVE_DRYRUN=1 prints each event instead of posting it (`mac-drive.sh selftest`).
ObjC.import('CoreGraphics');
ObjC.import('Foundation');
ObjC.import('AppKit');
ObjC.import('stdlib');

function env(k) { var v = $.NSProcessInfo.processInfo.environment.objectForKey(k); return v.isNil() ? '' : v.js; }
var DRY = env('IDEIL_DRIVE_DRYRUN') === '1';
var PID = Number(env('IDEIL_DRIVE_PID') || 0);
var HID = env('IDEIL_DRIVE_POST') === 'hid';
var OUT = [];
function sleepMs(ms) { if (!DRY) $.NSThread.sleepForTimeInterval(ms / 1000); }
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

function allWindows() {
  return ObjC.deepUnwrap(ObjC.castRefToObject(
    $.CGWindowListCopyWindowInfo($.kCGWindowListOptionOnScreenOnly | $.kCGWindowListExcludeDesktopElements, 0)));
}
function frames() {
  if (DRY && env('IDEIL_DRIVE_DRYFRAME')) {
    var f = env('IDEIL_DRIVE_DRYFRAME').split(' ').map(Number);
    return [{ X: f[0], Y: f[1], Width: f[2], Height: f[3] }];
  }
  return allWindows().filter(function (w) { return w.kCGWindowOwnerPID === PID && w.kCGWindowLayer === 0; })
    .map(function (w) { return w.kCGWindowBounds; });
}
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
  if (DRY && env('IDEIL_DRIVE_DRYFRAME')) {
    var f = frames()[0];
    if (x >= f.X && y >= f.Y && x < f.X + f.Width && y < f.Y + f.Height) return 1;
    refuse('point ' + x + ' ' + y + ' is outside the windows of pid ' + PID);
  }
  var hit = allWindows().find(function (w) { var b = w.kCGWindowBounds;  // front to back
    return w.kCGWindowLayer === 0 && x >= b.X && y >= b.Y && x < b.X + b.Width && y < b.Y + b.Height; });
  if (!hit || hit.kCGWindowOwnerPID !== PID) refuse('point ' + x + ' ' + y + ' is not on a window of pid ' + PID);
  return hit.kCGWindowNumber;
}
function emit(e, what) {
  if (DRY) { OUT.push(what); return; }
  if (HID) $.CGEventPost($.kCGHIDEventTap, e); else $.CGEventPostToPid(PID, e);
}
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
function scroll(x, y, dir, shift) {
  guardFront(); var win = guardPt(x, y);
  var e = $.CGEventCreateScrollWheelEvent2($(), $.kCGScrollEventUnitLine, 1, dir, 0, 0);
  $.CGEventSetLocation(e, $.CGPointMake(x, y));
  $.CGEventSetFlags(e, shift ? $.kCGEventFlagMaskShift : 0);
  $.CGEventSetIntegerValueField(e, 91, win); $.CGEventSetIntegerValueField(e, 92, win);
  emit(e, 'scroll x=' + x + ' y=' + y + ' lines=' + dir + (shift ? ' shift' : ''));
}
function keyEv(code, down, flags) {
  if (!KEYS[code] && !MODS[code]) refuse('key code ' + code + ' is not on the allow-list');
  guardFront();
  var e = $.CGEventCreateKeyboardEvent($(), code, down);
  $.CGEventSetFlags(e, flags);
  emit(e, 'key code=' + code + (down ? ' down' : ' up') + ' flags=0x' + flags.toString(16));
}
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

function run(argv) {
  try { var r = main(argv); return DRY ? [r].concat(OUT).join('\n') : r; }
  catch (err) {
    if (String(err.message).indexOf('REFUSED') !== 0) throw err;
    $.NSFileHandle.fileHandleWithStandardError.writeData($('mac-drive: ' + err.message + '\n').dataUsingEncoding($.NSUTF8StringEncoding));
    $.exit(3);
  }
}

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
  if (cmd === 'webwindow') {  // round 4 B3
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
  if (cmd === 'tap') {  // F-3 (QA8-302): down and up `ms` apart (default 8) with no motion event first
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
  if (cmd === 'move') { post($.kCGEventMouseMoved, n[1], n[2], $.kCGMouseButtonLeft, 0); return 'ok'; }
  if (cmd === 'wheel') {
    // WP4-W5: n[3] line notches (positive: down), one event each; `shift` holds Shift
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
