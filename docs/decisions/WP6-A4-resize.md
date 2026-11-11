# WP6-A4: live resize (QA8-308)

Decision: **draw a live frame from GLFW's resize callbacks, on the main thread, with the Lean side run
by the Lean thread that is already waiting for the poll's job** (the primary approach of `docs/PLAN-6.md`
"A4"). The fallback (redraw the last composed frame unscaled) was not needed. Status and numbers:
`docs/status/WP6-A4.md`.

## The spike's answers

Machine: M2 Ultra, macOS 26 (Darwin 25.6), one 5K display at 2x; Homebrew raylib **6.2** linked
statically (`/opt/homebrew/opt/raylib/lib/libraylib.a`, GLFW 3.4 inside).

1. **Which callback fires during AppKit's live-resize loop.** GLFW's window delegate `windowDidResize:` runs
   for every size AppKit sets and calls the framebuffer-size callback, then the window-size callback.
   In raylib 6.2 `FramebufferSizeCallback` does the work (viewport, `CORE.Window` screen / render sizes)
   and `WindowSizeCallback` is an empty function (`nm`: 4 bytes, a `ret`). A display with another scale
   (`viewDidChangeBackingProperties`) calls the framebuffer-size and then the content-scale callback.
   `glfwSetWindowSizeCallback` / `glfwSetWindowContentScaleCallback` return the previous callback, so the
   hook (`c/ideil_gui_live.m`) chains: raylib's first (its bookkeeping stays intact), then ours. The
   window-size callback is last in `windowDidResize:`, so raylib has the new size when ours runs. GLFW
   also `update`s the NSOpenGLContext in `windowDidResize:` before the callbacks.
2. **A frame without polling.** Yes: `ideil_gui_end` is now `ideil_gui_compose` (EndTextureMode,
   BeginDrawing, the canvas and stored layers) + `EndDrawing`; the live frame ends in
   `ideil_gui_present_only` = `ideil_gui_compose` + `rlDrawRenderBatchActive` + `SwapScreenBuffer`
   (raylib's custom-frame-control API, exported by 6.2): no `PollInputEvents`, no frame-time wait.
3. **Re-entrancy.** The resize callback runs on the main thread inside the job that runs `EndDrawing`
   for the Lean thread; that Lean thread is blocked in `ideil_gui_on_main` (`c/ideil_gui_main.c`) waiting
   for the job. Calling Lean from the main thread would put Lean objects of the (non-thread-safe) Lean
   thread on another thread and need `lean_initialize_thread`; instead the **Lean thread itself** draws
   the live frame: the main thread sets a request and waits (`ideil_gui_live_serve`); the Lean thread,
   waiting in `ideil_gui_on_main`, sees it (`take_live`) and runs the stored closure (`Backend.setLiveHook`
   → `Loop.liveResize`); its raylib calls come back to the main thread through a second job slot
   (`g_inner`), which the main thread runs from inside the callback, and the closure returns. Lean objects
   stay on the Lean thread, raylib calls on the main thread, as everywhere else. The outer frame has
   finished drawing (its `EndDrawing` already swapped; the callback is inside its poll), so the GL state
   is between frames. The live frame:
   - polls nothing (`drawOnly`), reads no input (`pollInput` / `pollMouse` are not called: a queued key
     stays queued, `R6A4Resize`), runs no reducer step, no command, no engine poll, no math request;
   - lays the shown state out at the new size exactly as the resize event will (`pxSync`, `fitGrid`, the
     reducer's pure `closeMenu.resize`, `prepareFrame`, `syncTabScroll`, the same `screenOf` as
     `present`), draws it whole and moves the web views (`webSync`);
   - keeps nothing but the web views' positions (`liveAfter`): the loop's next frame repaints everything
     (`ideil_gui_live_taken` in `ideil_gui_begin`, `prev := none`) and handles the real resize event once.
   The shown state is published in `liveShown` only for the duration of `frame` (so the state is not
   shared, and copied, on the next update). A resize outside the poll (the idle wait, `SetWindowSize` from
   a script, an AX size change) only wakes the loop (`ideil_gui_wake`), whose next frame draws it. A
   nested resize during a live frame is ignored (`g_drawing`); the request times out (100 ms) if the Lean
   thread does not take it (it always waits in `ideil_gui_on_main` while `EndDrawing` runs, so this is a
   guard only).
4. **Cost.** Lean side + compose up to the swap: mean 4.0–6.0 ms, max 7.5–17.6 ms at 980–1500 points
   wide (one Lean file, sidebar, outline); full screen 2560 × 1440 points: 12–17 ms. The whole live frame
   including the vsync wait in the swap: 16–19 ms. The cheaper partial path was not needed.
5. **Capture method.** An in-process injected drag (`drag` line of `IDEIL_GUI_INJECT`,
   `c/ideil_gui_inject3.m`: a left press **just inside** the window's bottom-right corner, drags, a
   release, posted into the app's own queue) **does enter AppKit's live-resize loop**
   (`NSWindow.inLiveResize` = 1 in every live frame's log line). A press just outside the frame does not
   (posted events are routed by window number and location; the window server's resize border is not
   involved). `zoom` (the green button's `zoom:`, animated) also reports `inLiveResize` 1;
   `toggleFullScreen:` resizes once at the end of its animation. AX size changes (`mac-drive.sh axsize`)
   arrive outside the poll (the wake path). Captures: `screencapture -l <window id> -o -x` in a loop
   (passive), checked by a size probe (`IDEIL_GUI_LIVE_MARK=1`: the canvas size drawn as cells at the
   bottom left; `tests/gui/a4_probe.py` compares it with the capture's pixel size).

## What is left to the window server

A capture can catch the window and its frame one resize step apart: the new frame's swap and the
window's new size reach the screen separately, so for one compositor frame the frame is shown at the
size of the step before or after (7 of 204 drag captures, 4–6 pixels; counted apart by the probe as "one
resize step apart"; one of 108 zoom captures showed a larger mismatch, probably the same with zoom's
larger steps). The old behaviour scaled the frame by up to the whole drag.

## Rejected

- Calling the Lean closure directly on the main thread (Lean objects across threads, `lean_initialize_thread`
  on the main thread, the closure's state shared with a blocked thread): unnecessary given the hand-off.
- `NSWindowDidResizeNotification` as the hook: its order against GLFW's delegate (which updates raylib's
  sizes) is not specified; the chained GLFW callbacks are ordered.
- The fallback (the last frame unscaled): kept in reserve, not needed. `IDEIL_GUI_LIVE=off` restores the
  old behaviour (no hook) and is the test baseline.

## Not verified here

Moving the window to a display with another scale (one display on this machine): the content-scale
callback path is the same code (it was not exercised). A physical drag with a real mouse (global input is
banned for agents): the in-process drag goes through AppKit's own live-resize loop, so only the window
server's handling of the pointer at the edge differs. Recipe for Eric in `docs/status/WP6-A4.md`.
