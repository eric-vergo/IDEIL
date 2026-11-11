# WP6-A3: the first click on a window that is not key (QA8-303)

QA8-303: with another app in front, the first press on an IDEiL tab only activated the window.

## Reading

- GLFW's content view in the bundled raylib (Homebrew 6.2, `libraylib.a`, linked statically)
  answers YES to `acceptsFirstMouse:` unconditionally: `otool -tV` of the archive's
  `cocoa_window.m.o` shows `-[GLFWContentView acceptsFirstMouse:]` as `mov w0, #0x1; ret`. So AppKit
  passes the activating press on to the view's `mouseDown:`, which calls GLFW's button callback.
- IDEiL's side: `c/ideil_gui_mbtn.c` queues every edge from GLFW's callback with the point of the
  NSEvent being dispatched (F-3's fix: a press with no motion before it had a stale point);
  `c/ideil_gui_input.c` drains them; `IdeilGui/Loop.lean readInput` and the reducer have no test of
  the window's key state (`windowFocused` only picks the inactive title-bar colours;
  `IDEIL_GUI_UNFOCUSED=1` only forces that look). Nothing drops a press that arrives while the window
  is not key. No code change was needed.

## In-process test

`tests/gui/a3_firstclick_check.sh` (GUI lock): an `IDEIL_GUI_INJECT` line `blur`
(`c/ideil_gui_inject2.m`) makes a second, small window of the same process the key window, so the
main window is not key; one in-process tap then lands on the main window (a tree folder, the
Explorer activity item) and must act on that single press. Each tap logs whether the main window was
key when it was posted (`key=0` required). This exercises AppKit's first-mouse rule inside the app
and IDEiL's handling. It does not exercise the window server's click-through from another
*application*, which needs a physical click with another app in front: global input, banned since
2026-11-10 (`docs/decisions/WP5-F3-shutdown-incident.md`). That one check is left to Eric (recipe in
`docs/status/WP6-A3.md`).
