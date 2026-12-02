# The native view

The AppKit window, view and input that take the place of GLFW's (bundled in raylib), and the Metal
backend of the drawing interface `c/ideil_r.h` that draws into the view's layer. Two executables
share all of the GUI's Lean code: `ideil-gui` (raylib and GLFW, the product today) and
`ideil-gui-metal` (the native view and Metal, built and tested beside it). The test program
`ideil-native-test` checks the view alone.

Where it lives: `c/ideil_native_window.m` (the window, its delegate, the event poll),
`c/ideil_native_view.m` (the view: layer, size, mouse, wheel), `c/ideil_native_keys.m` (keys and
`NSTextInputClient`), `c/ideil_native_queue.c` (the packing into words, the arrival stamps),
`c/ideil_native_lean.m` (the calls from Lean), `c/ideil_native_image.m` (ImageIO), `c/ideil_native.h`,
`IdeilGui/NativeKeys.lean` (the key map), `IdeilGui/NativeView.lean` (the bindings). The GUI on it:
`c/ideil_gui_nwin.m` (the window, keys, poll, close), `c/ideil_gui_ninput.m` (mouse, clipboard,
pointer), `c/ideil_r_metal*` (the Metal backend), `IdeilGui/MetalMain.lean` (the root). Tests:
`LeanTests/NativeKeys.lean` (stub suite), `LeanTests/NativeView.lean` with `c/ideil_native_inject.m`
and `c/ideil_native_alone.c` (the program `ideil-native-test`, run by `tests/gui/native_view.sh`), and
every GUI suite on `ideil-gui-metal` with `IDEIL_GUI_EXE=metal`.

## What the view does today

- **Window.** An `NSWindow` (titled, closable, miniaturizable, resizable), content minimum 400 × 300
  points, a title. The close button asks and does not close (`windowShouldClose:` records it, as
  GLFW's `WindowShouldClose`); the key window's changes are the focus; a live resize is recorded from
  its start to its end. The event poll takes every queued event and dispatches it (`sendEvent:`), as
  GLFW's poll does, so the GUI's loop keeps its shape: a poll at the start of each step, then the drains.
  A lost focus also forgets the modifier keys held, and a close forgets the window's state and the
  view's queued input, so a window opened again starts clean.
- **View.** The window's content view: layer-backed, flipped (top-left origin, the GUI's points),
  opaque, first responder, and a press on a window that is not key acts (`acceptsFirstMouse:`, as GLFW's
  view). Its size in device pixels is its bounds through `convertRectToBacking:`; a size change
  (`setFrameSize:`) or a scale change (`viewDidChangeBackingProperties`, which also sets the layer's
  `contentsScale`) calls one hook, `ideil_native_set_resized`. In the GUI that hook is the live frame
  of `docs/design/live-resize.md` (on raylib, `c/ideil_gui.c` hangs the same frame on GLFW's size and
  content-scale callbacks). The backend's layer maker is set before the window opens: the view makes
  its layer when it is made.
- **Hosting.** Web views, the title bar's controls and the menu stay as they are: the web views' hosts
  are subviews of the content view and AppKit's hit test gives them their own clicks (checked: a
  subview over the view takes its click and the view gets none). The files that find the editor window
  by its view (`c/ideil_gui_webview.m`, `c/ideil_gui_webview3.m`, `c/ideil_gui_watch.m`) ask
  `ideil_gui_editor_view` (`c/ideil_gui_mac.h`: GLFW's view class or `IdeilView`), and `IDEIL_NSWINDOW()`
  is the window of the executable's own window file (`ideil_gui_nswindow`: GLFW's or
  `ideil_native_window()`).
- **Events into words.** The view packs each event into the words the GLFW hooks pack
  (`c/ideil_gui_keys.c`, `c/ideil_gui_mbtn.c`, `c/ideil_gui_input.c`), with the same bits, so
  `IdeilGui.Keys.decodeEvents` and `IdeilGui.Mouse.decode` read both and the theorems
  `decode_keyWord`, `decode_charWord`, `decode_header` and `decode_pair` hold for both unchanged.
  - Key press: the GLFW key code from Lean's map (below) and the modifier bits 24-27. A repeat gives a
    word only for a key that repeats (Backspace, Delete, the arrows, Page Up and Down, Return, Tab); a
    held letter repeats as text. A release gives no word (the editor reads presses only, as today). A
    modifier key gives a press when it goes down (`flagsChanged:`) by GLFW's rule: its flag is on and
    that key (by its key code, left or right) was not held. So a right Shift pressed while the left is
    held is a press, and the keys held are forgotten when the window loses the focus (the first Command
    after Command-Tab away and back is a press).
  - Text: each code point of committed text with bit 30 and the modifier bits of the event that brought
    it; none with Command, none below 32 or in 127-159, none in AppKit's function-key range
    (`0xF700`-`0xF7FF`): GLFW's filter. GLFW ORs the modifiers in when the frame drains the text; the view
    takes them from the event itself. The bits are the same.
  - Mouse: 3 words per event in `c/ideil_gui_input.c`'s order: the button edges in order (0 left,
    1 right, 2 middle, each with its point and modifiers), a drag word for each held button without an
    edge when the pointer moved, the wheel words, a motion word when the pointer moved. The pointer
    follows motion events only (as GLFW's cursor), and "moved" is a change since the last drain (as
    raylib's mouse delta). Points become canvas pixels by a factor the caller gives: in the GUI the
    canvas's width over the window's (`c/ideil_gui_ninput.m`, as `c/ideil_gui_input.c`: 2 under
    `IDEIL_GUI_SCALE=2` on a 1x display), in the test program the backing scale. After the window
    moved or resized under a still pointer, the GUI adds the pointer's place now as a motion word (not
    under a step script). The words of a scroll event are packed by `c/ideil_gui_words.c`, the
    one copy both input paths use.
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

A hidden window is opened only in a background instance (`IDEIL_GUI_BACKGROUND=1`): `c/ideil_gui_bg.m`
keeps the app an accessory that never activates (its activation calls do nothing), parks every window
transparent, click-through and at x, y < -20000 as it is ordered in, gives the app a private pasteboard
and holds App Nap off. The native window itself only marks the window hidden, which is what lets test
input reach it; the GUI's scripted runs and `ideil-native-test` (which `tests/gui/native_view.sh`
starts as a background instance) share the one mode, and the test checks that the window is on no
screen. Test input (`c/ideil_native_inject.m`, declared in `LeanTests/NativeView.lean`, so no module
of the product holds the hook) posts real `NSEvent`s into the process's own queue (`postEvent:`), so the
poll dispatches them through AppKit as the window server's: key, flags and mouse events from `NSEvent`'s
makers; a middle button through a `CGEvent` copy (only it can set the button number); a scroll event as
a motion event made at the point and turned into a scroll (`NSEvent` has no maker for scroll events,
and one made from a new `CGEvent` gets no point in the window). Nothing leaves the process and the app
is never activated; a line is refused unless the window is the hidden one, so no posted input reaches a
window on a screen (input to a visible window stays with the guarded tools and the GUI lock). A posted
key without characters gets its text from the keyboard layout in use, as a real key does: the key
checks compare key words only, and the dead-key check posts the composed text itself on a layout other
than US or ABC. A `focus` line acts at once; a posted event acts when the poll dispatches it.

In `ideil-gui-metal` the GUI's own test input is the same as on raylib: `IDEIL_GUI_INJECT`'s `tap` and
other lines post to the editor window (`c/ideil_gui_inject*.m`, the visible window under the GUI lock
too, as on raylib), and its `wheel` lines go into the view's queue as `scrollWheel:` hands them over
(`c/ideil_gui_ninput.m`; on raylib, GLFW's `_glfwInputScroll`).

The test program links the GUI's main-thread loop (`c/ideil_gui_main.c`), its start-up and idle wait,
the background instance (`c/ideil_gui_bg.m`, `c/ideil_gui_watch.m`), and `c/ideil_native_alone.c` in
place of the cell-run queue and the live-resize flag (the parts that draw); raylib is linked for its
decoder only, to compare.

## The GUI on the native view: `ideil-gui-metal`

The executable links the same Lean code as `ideil-gui` (`IdeilGui/MetalMain.lean` is `IdeilGui/Main.lean`
under another name: Lake needs one root per executable) and the same C and Objective-C files, except the
window and input files: `c/ideil_gui_nwin.m` and `c/ideil_gui_ninput.m` define the calls that
`c/ideil_gui.c`, `c/ideil_gui_input.c`, `c/ideil_gui_keys.c`, `c/ideil_gui_mbtn.c` and
`c/ideil_gui_pointer.c` define over raylib and GLFW, and the Metal archive takes the raylib archive's
place. So `IdeilGui.Raylib` and `IdeilGui.Loop` are unchanged and the choice is made at the link, not in
Lean (a Lean module cannot be swapped per executable). The window opens with the Metal layer, a minimum
of 640 × 420 points, centred, a backing store of one pixel a point under `IDEIL_GUI_SCALE=1`; the poll
is `ideil_native_pump`; the keys are the queue's words (each with its own event's modifiers); the close
button, the title and the size are the native window's; the refresh rate is `NSScreen`'s
`maximumFramesPerSecond` for the pace (kqueue, as on raylib); the clipboard is `NSPasteboard`, the
pointer shape `NSCursor` (set again when the pointer moves); a size or scale change calls the live
frame. Text input is committed text only.

## The Metal backend

`c/ideil_r_metal*` implement `c/ideil_r.h` and hold no policy: no snapping, layout or caching.

- **Recording.** Each call becomes vertices in one array (two triangles a quad: DrawTexturePro's
  texture coordinates and mirroring, DrawRectangleRec's white quad, DrawLineEx's quadrilateral, the
  rounded box's four vertices with its shape packed in the vertex as the raylib backend packs it),
  grouped into draws (one texture, sampler and scissor) and passes (one target, cleared first or not).
  `c/ideil_r_metal_rec.c` and `c/ideil_r_metal_prim.c` are plain C. The clip stack, its meet, its cut to
  whole units and its depth of eight are the raylib backend's; the scissor is in device pixels.
- **Flush.** `ideil_r_flush` copies the array into one vertex buffer and encodes every pass into one
  command buffer, which it commits. A readback waits for that command buffer and sees only what was
  flushed. A freed texture is kept until the next commit, after which the command buffer holds it.
- **Shaders.** One fragment shader draws every primitive: the GLSL of `c/ideil_r_raylib_sdf.c` in the
  Metal Shading Language (`c/ideil_r_metal_msl.c`), compiled when the backend starts with safe maths
  (the Command Line Tools have no Metal compiler, so no `.metal` file can be compiled at build time). When the
  shaders do not compile, the backend draws nothing and says so on stderr (a pipeline made of no
  function would abort the process).
  Blending is src × a + dst × (1 − a) on all four channels, in `RGBA8Unorm` targets and a `BGRA8Unorm`
  window: on the encoded values, as GL.
- **Targets and textures.** Rows from the top for every texture and target (no flip); grey and alpha
  texels are `RG8Unorm` read through the swizzle (r, r, r, g); storage shared with the CPU, so an
  update and a readback are copies (an update waits for the last commit first); trilinear sampling
  makes the texture again with its mipmap levels, generated on the GPU. `texture_new` and `target_new`
  give NULL on a failure.
- **The window.** The frame is drawn into a texture of the view's pixel size; `ideil_r_present` copies it
  into the layer's next drawable and presents that. So the window's readback and the live layer's
  copy (`ideil_r_readback_surface`) read a frame that stays, and a window that is not visible takes no
  drawable (a hidden window's `nextDrawable` would wait). The drawable's size follows the texture.
- **Colour.** The layer is `BGRA8Unorm` and tagged sRGB: the theme's colours are colour-matched to the
  display, as a web page's; raylib's GL surface is not matched (its values reach the display as they
  are). `docs/measurements/metal-colour.md` has both, measured.
- **Images.** The decoder is ImageIO (`c/ideil_native_image.m`); the PNG files are still raylib's
  (`c/ideil_r_raylib_png.c`, raylib's image functions on the CPU), so a shot is the same file on either
  executable. Both decoders refuse an image whose header names more than 2^26 pixels.

The goldens are the same bytes on both executables, except the time the status bar's check card
shows, which each run measures and the suite masks (`docs/measurements/metal-goldens.md`).

## What later changes add

- **The switch.** The product links the native files and the Metal archive; raylib, GLFW,
  `c/ideil_gui.c`, `c/ideil_gui_input.c`, `c/ideil_gui_keys.c`, `c/ideil_gui_mbtn.c`,
  `c/ideil_gui_pointer.c` and the raylib backend go; `IdeilGui/Raylib.lean` is renamed; the PNG files
  are written by PILean's writer.
- **Live resize on Metal.** The live frame is copied into the live layer's IOSurface
  (`docs/design/live-resize.md`) as on GL; `presentsWithTransaction` would present the drawable in the
  window's resize transaction instead.
- **Inline input.** Marked text drawn by Lean at the caret, the candidate window placed there
  (`firstRectForCharacterRange:`), with a test through the app's own event queue.
- **The display link.** Pacing by `CADisplayLink` in place of the kqueue timer, measured against it.

## Alternatives not taken

- **The choice of window and backend in Lean** (a `Native.lean` beside `Raylib.lean`, chosen by the
  root). The loop would have to take the module as a parameter; the calls are C symbols, so the link
  chooses them with no Lean change and no cost.
- **Drawing straight into the drawable.** A readback after the present, the live layer's copy and a
  hidden window (whose `nextDrawable` waits for a drawable the window server never frees) all need a
  frame that stays; the copy into the drawable costs one blit a frame.
- **An sRGB pixel format** (`BGRA8Unorm_sRGB`). Blending would be on linear values, unlike GL, and the
  goldens would change; the tag on the layer gives the colour matching without it.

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
