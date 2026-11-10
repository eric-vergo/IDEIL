// QA-0 helper for scripts/mac-drive.sh (JXA: `osascript -l JavaScript mac-drive.js <cmd> ...`).
// Quartz through the Objective-C bridge, because the system Python has no Quartz module and
// AppleScript cannot right-click or drag. No new C.
//   window <pid>,<pid>...        -> "id x y w h" of the largest on-screen window of those pids
//   webwindow <pid>,<pid>...     -> the same for the web window (round 4 B3): the window titled
//                                   Web View / Blueprint / Documentation, else the smallest other one
//   click <x> <y> [right] [n]    -> mouse down/up at screen point (n = click count, default 1)
//   tap <x> <y> [ms]             -> left down/up `ms` apart (default 8), no motion first (F-3, QA8-302)
//   drag <x1> <y1> <x2> <y2>     -> left down at 1, moves in 10 steps, up at 2
//   move <x> <y>                 -> pointer motion (hover)
//   key <keycode> [ctrl] [shift] [alt] [cmd]
//                                -> modifier keys pressed (and held for 60 ms), the key, released:
//                                   raylib reads Ctrl/Shift/Alt as key state at frame time, so a
//                                   System Events `keystroke ... using {control down}` (all in a
//                                   few microseconds) reaches the app without its modifier
ObjC.import('CoreGraphics');
ObjC.import('Foundation');

function sleepMs(ms) { $.NSThread.sleepForTimeInterval(ms / 1000); }

function post(type, x, y, button, clicks) {
  var e = $.CGEventCreateMouseEvent($(), type, $.CGPointMake(x, y), button);
  if (clicks) $.CGEventSetIntegerValueField(e, $.kCGMouseEventClickState, clicks);
  $.CGEventPost($.kCGHIDEventTap, e);
}

function run(argv) {
  var cmd = argv[0];
  if (cmd === 'window') {
    var pids = argv[1].split(',').map(Number);
    var list = ObjC.deepUnwrap(ObjC.castRefToObject(
      $.CGWindowListCopyWindowInfo($.kCGWindowListOptionOnScreenOnly | $.kCGWindowListExcludeDesktopElements, 0)));
    var best = null;
    for (var w of list) {
      if (pids.indexOf(w.kCGWindowOwnerPID) < 0 || w.kCGWindowLayer !== 0) continue;
      var b = w.kCGWindowBounds;
      if (!best || b.Width * b.Height > best.b.Width * best.b.Height) best = { id: w.kCGWindowNumber, b: b };
    }
    if (!best) return 'none';
    return [best.id, best.b.X, best.b.Y, best.b.Width, best.b.Height].join(' ');
  }
  if (cmd === 'webwindow') {  // round 4 B3
    var pids2 = argv[1].split(',').map(Number);
    var ws = ObjC.deepUnwrap(ObjC.castRefToObject(
      $.CGWindowListCopyWindowInfo($.kCGWindowListOptionOnScreenOnly | $.kCGWindowListExcludeDesktopElements, 0)))
      .filter(function (w) { return pids2.indexOf(w.kCGWindowOwnerPID) >= 0 && w.kCGWindowLayer === 0; })
      .sort(function (a, b) { return a.kCGWindowBounds.Width * a.kCGWindowBounds.Height - b.kCGWindowBounds.Width * b.kCGWindowBounds.Height; });
    var named = ws.filter(function (w) { return ['Web View', 'Blueprint', 'Documentation'].indexOf(w.kCGWindowName) >= 0; });
    var pick = named.length ? named[0] : (ws.length > 1 ? ws[0] : null);
    if (!pick) return 'none';
    var wb = pick.kCGWindowBounds;
    return [pick.kCGWindowNumber, wb.X, wb.Y, wb.Width, wb.Height].join(' ');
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
    var flags = 0;
    function kev(code, down) {
      var e = $.CGEventCreateKeyboardEvent($(), code, down);
      $.CGEventSetFlags(e, flags);
      $.CGEventPost($.kCGHIDEventTap, e);
    }
    for (var m of held) { flags |= mods[m][1]; kev(mods[m][0], true); sleepMs(20); }
    sleepMs(held.length ? 60 : 0);
    kev(n[1], true); sleepMs(40); kev(n[1], false);
    sleepMs(held.length ? 60 : 0);
    for (var m2 of held.reverse()) { flags &= ~mods[m2][1]; kev(mods[m2][0], false); sleepMs(20); }
    return 'ok';
  }
  if (cmd === 'move') { post($.kCGEventMouseMoved, n[1], n[2], $.kCGMouseButtonLeft, 0); return 'ok'; }
  if (cmd === 'wheel') {
    // WP4-W5: n[3] line notches (positive: down), one event each; `shift` holds Shift
    post($.kCGEventMouseMoved, n[1], n[2], $.kCGMouseButtonLeft, 0); sleepMs(50);
    var count = Math.abs(n[3] || 1), dir = (n[3] || 1) < 0 ? 1 : -1;
    var shiftHeld = argv[4] === 'shift';
    function kev(down) {
      var k = $.CGEventCreateKeyboardEvent($(), 56, down);
      $.CGEventSetFlags(k, down ? $.kCGEventFlagMaskShift : 0);
      $.CGEventPost($.kCGHIDEventTap, k);
    }
    if (shiftHeld) { kev(true); sleepMs(60); }
    for (var w = 0; w < count; w++) {
      var e = $.CGEventCreateScrollWheelEvent2($(), $.kCGScrollEventUnitLine, 1, dir, 0, 0);
      $.CGEventSetLocation(e, $.CGPointMake(n[1], n[2]));
      if (shiftHeld) $.CGEventSetFlags(e, $.kCGEventFlagMaskShift);
      $.CGEventPost($.kCGHIDEventTap, e);
      sleepMs(80);
    }
    if (shiftHeld) { sleepMs(60); kev(false); }
    return 'ok';
  }
  return 'unknown command ' + cmd;
}
