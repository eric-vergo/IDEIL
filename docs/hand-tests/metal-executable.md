# Checks by hand on the app drawn with Metal

What a person checks by hand on the product build of the GUI, `ideil-gui-product`, which draws with
the Metal backend in AppKit's native view (`docs/design/native-view.md`) and links no library outside
the macOS SDK. For comparison, the installed `IDEiL.app` (an older build, drawn with raylib and
OpenGL) can run beside it. The scripted suites cover the pixels of the shots and the event words;
these checks cover what only eyes and real hands see.

## Set-up

1. In a terminal, in the IDEiL checkout on this branch (`cd` into it), build the product:
   `lake build ideil-gui-product`.
2. Make a scratch copy to work on, so that nothing in the checkout changes:
   `rm -rf /tmp/ideil-hand && cp -R tests/fixtures/review /tmp/ideil-hand && cp tests/fixtures/big5k.lean /tmp/ideil-hand/`.
3. Start it on that copy, from the checkout:
   `.lake/build/bin/ideil-gui-product /tmp/ideil-hand /tmp/ideil-hand/Review/Basic.lean`. Quit with
   Command-Q. For the side-by-side checks (1 and 9), open the same copy in the installed app as well:
   `open -a /Applications/IDEiL.app /tmp/ideil-hand`.

The product build reads and writes your usual IDEiL settings, as the installed app does. Each check
says what to do, what to look for, and what "pass" means. Answer by number.

## The checks

1. **Retina text.** Put the two windows side by side on the Retina display at the same zoom. Look at
   the editor text, the side bar and the status bar up close (a screen magnifier helps). Pass: the
   glyph edges are as sharp in the new build as in the installed app, with no blur, double edges or
   shimmer. Shapes and sharpness must be the same.
2. **Tab drags.** Open three files of the side bar (`Basic.lean`, `Algebra.lean`, `Order.lean`) and
   drag a tab to another place in the strip, then into a split. Pass: the tab follows the pointer
   without a jump or a lag behind it, and drops where shown.
3. **Splitter drags.** Drag the edge between the side bar and the editor, and the edge above the
   panel, slowly and fast. Pass: the edge follows the pointer, the content reflows each frame, no
   flicker and no stale strip.
4. **Live resize.** Drag the window's right edge, bottom edge and a corner, slowly and fast, then
   choose Window > Zoom twice. Pass: the content follows the new size during the drag (no stretched
   or squeezed frame, no black or empty band at an edge, the text never jumps).
5. **Zoom.** Press Command-= three times and Command-- three times, then Command-0. Pass: the text
   grows and shrinks in steps, stays sharp at every step, and the layout fits the window.
6. **Committed text with an accent.** In the editor, press Option-E, then E. Pass: `é` appears once.
   Then Option-` and A: `à`.
7. **Another input method.** If a Japanese (or other) input method is installed, switch to it and
   type `nihon`, then press Return to commit (skip this check if none is installed). Pass: the
   committed text appears in the editor. The text being composed is not drawn (the candidate window
   may sit at the window's top-left corner): that is expected in this build.
8. **Scrolling at 120 Hz.** Open the long file `big5k.lean` from the side bar and scroll with the
   trackpad, slowly, fast and with a flick. Pass: the motion is smooth and follows the fingers, with
   no stutter and no tearing.
9. **Colour.** Compare a coloured element (a keyword, the status bar, a selection) in both windows.
   Pass: the colours are the same in both: the Metal layer is untagged, so macOS shows the theme's
   values as they are, as on the OpenGL surface of the installed app
   (`docs/measurements/metal-colour.md`).
10. **Dark and light appearance.** With the theme following the system, switch System Settings >
    Appearance between Light and Dark while the window is open. Pass: the window changes theme at
    once, every part redrawn, no part left in the old colours.
11. **Close and reopen.** Close the window with the red button (answer the question if one comes),
    start the program again, type a few letters and use Shift with each hand. Pass: the window
    opens at a normal size and place, keys and both Shift keys work at once, the pointer shape
    changes over text (I-beam) and over the edges (resize arrows).
12. **Focus.** Type a letter in `Basic.lean` (its tab shows the unsaved mark), press Command-Tab to
    another app and back, then press Command-S. Pass: the unsaved mark goes away at once (the first
    Command press after the switch is not lost).
