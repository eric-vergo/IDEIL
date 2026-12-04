# Checks by hand on the display-link pace

What a person checks by hand on the frame pace of the GUI: the display link of the window's view paces
the frames (`docs/design/frame-pacing.md`, "The pace"), with a timer behind one switch
(`IDEIL_GUI_PACE=timer`) where there is no link. The scripted check (`tests/gui/pace_check.sh`) runs on a
hidden instance, which the main display's link paces; these checks cover what only a visible window,
real displays and real hands show: smoothness on screen, a window moved between displays, the fan and
the CPU of an idle window.

## Set-up

1. In a terminal, in the IDEiL checkout on this branch (`cd` into it), build the product:
   `lake build ideil-gui-product`.
2. Make a scratch copy to work on, so that nothing in the checkout changes:
   `rm -rf /tmp/ideil-hand && cp -R tests/fixtures/review /tmp/ideil-hand && cp tests/fixtures/big5k.lean /tmp/ideil-hand/`.
3. Start it on that copy, from the checkout:
   `.lake/build/bin/ideil-gui-product /tmp/ideil-hand /tmp/ideil-hand/big5k.lean`. Quit with Command-Q.
4. For the comparison in checks 1 and 2, start a second copy paced by the timer, the fall-back
   pace: `IDEIL_GUI_PACE=timer .lake/build/bin/ideil-gui-product /tmp/ideil-hand /tmp/ideil-hand/big5k.lean`.
5. To see which pace runs and how frames land, start either one with `IDEIL_GUI_TRACE=1` in front and
   `2>/tmp/ideil-hand/trace.log` at the end; `python3 -I scripts/trace-stats.py /tmp/ideil-hand/trace.log`
   then prints the figures (`link`: the source, the ticks, the share of frames on refresh).

The product build reads and writes your usual IDEiL settings, as the installed app does. Each check
says what to do, what to look for, and what "pass" means. Answer by number.

## The checks

1. **Smooth scroll on the built-in 120 Hz display.** With the window on a ProMotion (120 Hz) display,
   scroll `big5k.lean` with the trackpad, slowly and in a fast fling, then with the mouse wheel if
   there is one. Turn the `smoothScrolling` setting on and scroll again. Pass: the text moves without a
   stutter, a jump or a tear, as smoothly as the timer-paced copy or more so, and a fling's tail ends
   without a hitch. If no 120 Hz display is there, say so and skip.
2. **Smooth scroll on an external 60 Hz display.** Move the window to a 60 Hz display (if one is
   connected) and do the same scrolls. Pass: as in check 1, at the 60 Hz display's own smoothness.
   Skip if no second display is there.
3. **Drag the window between displays.** With two displays, drag the window from one to the other
   while the text scrolls (a fling just before the drag), and also let it rest half on each display.
   Then scroll again on the display it ended on. Pass: scrolling stays smooth on the new display at
   that display's rate (a 120 Hz display looks as smooth as in check 1, a 60 Hz one as in check 2), and
   nothing freezes, flickers or goes black during or after the move. With the trace on, the `ftk` lines'
   `p=` change from about 8333333 to 16666666 (or back) at the move.
4. **Idle fan and CPU.** Leave the window still, with `big5k.lean` open and the pointer outside the
   window, for one minute. Open Activity Monitor (Applications > Utilities), CPU tab, and find
   `ideil-gui-product`. Pass: its % CPU stays at about 2 % or below after the engine settled, the same
   as the timer-paced copy, and the fan does not speed up. Then scroll once and stop: the CPU goes up
   while it scrolls and comes back down within a second or two.
5. **Typing while a long file scrolls.** In `big5k.lean`, start a fast trackpad fling, and while the
   text is still moving, click into the text and type a line quickly (`theorem t : 1 = 1 := rfl`).
   Pass: every key shows up at once and in order, none is lost or doubled, the scroll stops where you
   clicked, and the caret never lags a visible step behind the typing.
6. **Minimised and covered windows.** Minimise the window to the Dock while a file scrolls, wait a few
   seconds, and bring it back; then cover it fully with another window and uncover it. Pass: the window
   comes back with its current content at once, scrolling works as before, and the app's CPU in
   Activity Monitor stays low while it is minimised or covered.
