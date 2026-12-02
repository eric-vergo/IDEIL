# The native view

The AppKit window, view and input that are to take the place of GLFW's (bundled in raylib), built and
tested beside the app. The app still runs on raylib and GLFW; only the test program `ideil-native-test`
links the native view today. A Metal drawing backend attaches to the view's layer, and the GUI's poll
and live-resize hooks switch to it, in later changes.

Where it lives: `c/ideil_native_window.m` (the window, its delegate, the event poll),
`c/ideil_native_view.m` (the view: layer, size, mouse, wheel), `c/ideil_native_keys.m` (keys and
`NSTextInputClient`), `c/ideil_native_queue.c` (the packing into words, the arrival stamps),
`c/ideil_native_lean.m` (the calls from Lean), `c/ideil_native_image.m` (ImageIO), `c/ideil_native.h`,
`IdeilGui/NativeKeys.lean` (the key map), `IdeilGui/NativeView.lean` (the bindings). Tests:
`LeanTests/NativeKeys.lean` (stub suite), `LeanTests/NativeView.lean` with `c/ideil_native_inject.m`
and `c/ideil_native_alone.c` (the program `ideil-native-test`, run by `tests/gui/native_view.sh`).

## What the view does today

- **Window.** An `NSWindow` (titled, closable, miniaturizable, resizable), content minimum 400 × 300
  points, a title. The close button asks and does not close (`windowShouldClose:` records it, as
  GLFW's `WindowShouldClose`); the key window's changes are the focus; a live resize is recorded from
  its start to its end. The event poll takes every queued event and dispatches it (`sendEvent:`), as
  GLFW's poll does, so the GUI's loop keeps its shape: a poll at the start of each step, then the drains.
- **View.** The window's content view: layer-backed, flipped (top-left origin, the GUI's points),
  opaque, first responder, and a press on a window that is not key acts (`acceptsFirstMouse:`, as GLFW's
  view). Its size in device pixels is its bounds through `convertRectToBacking:`; a size change
  (`setFrameSize:`) or a scale change (`viewDidChangeBackingProperties`, which also sets the layer's
  `contentsScale`) calls one hook, `ideil_native_set_resized`. In the GUI that hook is the live frame
  of `docs/design/live-resize.md` (today `c/ideil_gui_live.m` hangs it on GLFW's size and content-scale
  callbacks).
- **Hosting.** Web views, the title bar's controls and the menu stay as they are: the web views' hosts
  are subviews of the content view and AppKit's hit test gives them their own clicks (checked: a
  subview over the view takes its click and the view gets none). The files that find the editor window
  by GLFW's view class (`c/ideil_gui_webview.m`, `c/ideil_gui_webview3.m`, `c/ideil_gui_watch.m`) and
  `IDEIL_NSWINDOW()` (raylib's window handle) name the native window instead when the GUI switches; the
  window is `ideil_native_window()`.
- **Events into words.** The view packs each event into the words the GLFW hooks pack
  (`c/ideil_gui_keys.c`, `c/ideil_gui_mbtn.c`, `c/ideil_gui_input.c`), with the same bits, so
  `IdeilGui.Keys.decodeEvents` and `IdeilGui.Mouse.decode` read both and the theorems
  `decode_keyWord`, `decode_charWord`, `decode_header` and `decode_pair` hold for both unchanged.
  - Key press: the GLFW key code from Lean's map (below) and the modifier bits 24-27. A repeat gives a
    word only for a key that repeats (Backspace, Delete, the arrows, Page Up and Down, Return, Tab); a
    held letter repeats as text. A release gives no word (the editor reads presses only, as today). A
    modifier key gives a press when its flag goes on (`flagsChanged:`), as GLFW's press of that key.
  - Text: each code point of committed text with bit 30 and the modifier bits of the event that brought
    it; none with Command, none below 32 or in 127-159, none in AppKit's function-key range
    (`0xF700`-`0xF7FF`): GLFW's filter. GLFW ORs the modifiers in when the frame drains the text; the view
    takes them from the event itself. The bits are the same.
  - Mouse: 3 words per event in `c/ideil_gui_input.c`'s order: the button edges in order (0 left,
    1 right, 2 middle, each with its point and modifiers), a drag word for each held button without an
    edge when the pointer moved, the wheel words, a motion word when the pointer moved. The pointer
    follows motion events only (as GLFW's cursor), and "moved" is a change since the last drain (as
    raylib's mouse delta). Points become canvas pixels by the window's backing scale.
  - Wheel: `scrollingDeltaX/Y`, multiplied by 0.1 for precise deltas (as GLFW's `scrollWheel:`); an event
    with no delta is dropped. The words are today's: one per axis that moved, the vertical first, a
    pair marked with bit 25. The phase (`phase | momentumPhase << 8`) is not in the words; with
    `IDEIL_GUI_TRACE=1` each scroll event prints `fwh` with `ph=` added at the end of the line.
  - Focus and close are state (`IdeilGui.NativeView.state`), not words: no mouse kind is free.
- **The key map in Lean.** `IdeilGui.NativeKeys.table` maps the macOS virtual key code to the GLFW key
  code; `repeats` says which GLFW codes repeat; `encode` packs both into 128 entries of 16 bits (bit 15:
  repeats) that the window takes when it opens. The Objective-C side does one array lookup. The rows
  are exactly the map of the GLFW in raylib's `libraylib.a`, read from it with `glfwGetKeyScancode` for
  every GLFW key (`tests/fixtures/keys/glfw-cocoa-keycodes.txt`, 111 rows, checked row by row by
  `LeanTests/NativeKeys.lean`). The policy stays in Lean: what a GLFW code means is
  `IdeilGui.Keys.ofKeyCode`.
- **Text input.** The view is an `NSTextInputClient`. A key press goes to the queue, then to
  `interpretKeyEvents:`, as in GLFW's view, so the input source composes: Option-` then E is `è`
  (checked through AppKit on a US or ABC layout), and `Keys.undoDeadGrave` turns that into a plain `e`
  after the terminal toggle. Commands (`insertNewline:`, `moveLeft:`) do nothing: the key came as a
  key word. Marked text is kept so an input method sees a consistent client (`hasMarkedText`,
  `markedRange`, `selectedRange`, `attributedSubstringForProposedRange:`), but it is not drawn and sends
  no word; `firstRectForCharacterRange:` is the view's top-left corner.
- **Arrival stamps.** Each event stamps the time of the event itself: `NSEvent.timestamp` is seconds of
  `CLOCK_UPTIME_RAW`, turned into the frame trace's clock (`CLOCK_MONOTONIC_RAW`, `IO.monoNanosNow`) by
  the difference of the two clocks read at the stamp (they differ by the time the machine slept). The
  drain gives the first arrival since the last drain, the number of events and of scroll events: the
  values the `in`, `ni` and `nw` of the `ftc` line (`IdeilGui/FrameTrace.lean`) take when the GUI switches:
  exact where GLFW's are bounds.
- **Images.** `ideil_native_decode` decodes PNG, JPEG, GIF and BMP with ImageIO into RGBA8 with straight
  alpha, the output of `ideil_r_decode` on raylib. It reads the samples as the file holds them (the
  image's data provider): no colour matching, so an embedded profile or a gAMA chunk changes nothing,
  as in stb_image; 16-bit samples keep their high byte (stb_image's conversion); grey is widened to
  (g, g, g); no alpha is 255; a premultiplied layout is made straight. An image whose samples are not 8
  or 16-bit integers in RGB or grey (indexed, CMYK, floating point) is drawn into an sRGB bitmap instead,
  where partly transparent pixels may differ by premultiplication's rounding. The test images of the
  repository that raylib decodes give the same bytes; raylib's build decodes no JPEG at all
  ("Data format not supported"), so the JPEG fixtures are checked against their known mid-grey.

## The hidden window and test input

`ideil-native-test` opens the window hidden: the app is an accessory that never activates, the window is
transparent, ignores the pointer, and is placed at x, y < -20000 (`constrainFrameRect:toScreen:`
returns the frame unchanged for it, and the origin is set again after it is ordered in, since AppKit
places a new window on a screen); the test checks that the window is on no screen. Test input
(`c/ideil_native_inject.m`) posts real `NSEvent`s into the process's own queue (`postEvent:`), so the
poll dispatches them through AppKit as the window server's: key, flags and mouse events from `NSEvent`'s
makers; a middle button through a `CGEvent` copy (only it can set the button number); a scroll event as
a motion event made at the point and turned into a scroll (`NSEvent` has no maker for scroll events,
and one made from a new `CGEvent` gets no point in the window). Nothing leaves the process and the app
is never activated; a line is refused unless the window is the hidden one, so no posted input reaches a
window on a screen (input to a visible window stays with the guarded tools and the GUI lock). A posted key without characters gets its text from the keyboard layout in use,
as a real key does: the key checks compare key words only, and the dead-key check posts the composed
text itself on a layout other than US or ABC.

The test program links the GUI's main-thread loop (`c/ideil_gui_main.c`), its start-up and idle wait, and
`c/ideil_native_alone.c` in place of the cell-run queue and the live-resize flag (the parts that draw);
raylib is linked for its decoder only, to compare.

## What later changes add

- **The Metal backend** sets the layer maker (`ideil_native_set_layer_maker`) to return a
  `CAMetalLayer` before the window opens; the view hands it the drawable size from its pixel size and
  the backing scale, and the resized hook is where the drawable size follows the view. The event code
  does not change. Open points for it: the layer's `contentsScale` (set here), `presentsWithTransaction`
  during a live resize, the pixel format (non-sRGB, so blending stays on encoded values).
- **The switch.** The GUI's poll (`ideil_gui_poll_events`) calls `ideil_native_pump`; the drains of
  `c/ideil_gui_keys.c`, `c/ideil_gui_mbtn.c` and `c/ideil_gui_input.c` become the queue's; the resized
  hook calls `ideil_gui_live_frame`; the trace takes the native stamps; `IDEIL_NSWINDOW()` is the native
  window; the pointer shape (`NSCursor`), the clipboard (`NSPasteboard`), the title and size calls and
  the hover after a window moved under a still pointer (today `c/ideil_gui_pointer.c`) move to AppKit;
  the `tap` and wheel lines of `IDEIL_GUI_INJECT` post through `c/ideil_native_inject.m`.
- **Inline input.** Marked text drawn by Lean at the caret, the candidate window placed there
  (`firstRectForCharacterRange:`), with a test through the app's own event queue.

## Alternatives not taken

- **The key table in C, or the raw macOS key code in the word.** A C table is policy outside Lean; a raw
  code would change the key word, and with it the decoders and their theorems. The map is Lean data
  that C reads once.
- **Lean applying the map to each word.** It would make the native words differ from GLFW's until Lean
  rewrote them, and the C side would still have to know which keys repeat.
- **Injecting scroll events by a `CGEvent` with a window number.** It needs an undocumented field, and
  the event still gets no point in the window.
- **Drawing every image into an sRGB bitmap.** It colour-matches (a profile changes the bytes) and
  rounds partly transparent pixels through premultiplied alpha, so it would not give raylib's bytes.

## Measurements

`docs/measurements/native-view.md`: the time from an event's arrival to the Lean thread's drain on the
test program.
