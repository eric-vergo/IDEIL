# Checks by hand on the display-link pace

What a person checks by hand on the frame pace of the GUI: the display link of the window's view paces
the frames (`docs/design/frame-pacing.md`, "The pace"), with a timer behind one switch
(`IDEIL_GUI_PACE=timer`) where there is no link. The scripted check (`tests/gui/pace_check.sh`) runs on a
hidden instance, which the main display's link paces; it measures when frames are scheduled and when
their present calls return, and a hidden window acquires no drawable, so it shows nothing of what reaches
the screen. These checks cover what only a visible window, real displays and real hands show:
smoothness on screen, a window moved between displays, the fan and the CPU of an idle window, and the
typing latency of a visible window (check 7), the only latency figure of the Metal build that may be
set beside the GL build's.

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
   then prints the figures (`link`: the source, the ticks, the share of frames scheduled on tick;
   `drawable`: how many frames acquired a drawable and queued its present; `presented`: how many the
   screen reports it showed, and when).

In checks 1 to 6 the product build reads and writes your usual IDEiL settings, as the installed app
does; check 7 runs on a scratch home and writes none of them. Each check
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
7. **Measured on a visible window: typing latency with the screen's answer.** This is the measurement
   that the hidden runs cannot make; until it is made, the typing latencies of
   `docs/measurements/display-link.md` are not comparable with the GL build's. The trace keeps three
   fields apart for each frame: *scheduled* (when its wait ended and its present call returned),
   *acquired* (the present took a drawable and queued it) and *presented* (the screen's own answer: the
   frame reached the screen, and when). This check runs the test build on a scratch home of its own,
   not the product with your settings: you see no trust prompt (the scratch home's trust file trusts
   `/tmp`), and nothing is written to your real IDEiL settings, recent files or recovery copies; the
   scratch home is removed when the command ends. Use the same build and machine for every run, close
   other heavy work first, and note the one-minute load average (`uptime`) before and after each run.
   1. Build the test build and make the scratch copy (set-up step 2): `lake build ideil-gui`.
   2. Start a traced run on that copy, from the checkout, in one command:
      `bash -c 'source scripts/home-isolate.sh >/dev/null && IDEIL_GUI_TRACE=1 IDEIL_RECOVERY=off IDEIL_RECENT=off IDEIL_SESSION=off .lake/build/bin/ideil-gui /tmp/ideil-hand /tmp/ideil-hand/big5k.lean 2>/tmp/ideil-hand/visible.log'`.
      The window opens in front with `big5k.lean`; no dialog asks about trust.
   3. Leave the window in front, fully visible, on the display you measure (note which display and its
      refresh rate). Wait until the status bar shows the engine is idle.
   4. Click at the end of the last line and press Return. Type `theorem t : 1 = 1 := rfl` at a steady,
      moderate pace, then wait one second, then type the same line again. Do not scroll or move the
      window while typing.
   5. Quit with Command-Q and do not save, then run
      `python3 -I scripts/trace-stats.py /tmp/ideil-hand/visible.log > /tmp/ideil-hand/visible.json`.
   6. Read in `visible.json`:
      - `drawable`: `acquired` and `frames` (the frames that took a drawable);
      - `presented`: `shown`, `frames` and `call_to_screen` (median and p95, in ms: from the return of the
        present call to the screen's answer);
      - `latency.input_to_swap_woken` and `latency.input_to_swap_lower` (median and p95, in ms: from the
        key's arrival to the return of the present call; add `presented.call_to_screen` for the key to
        the screen);
      - `link.source` (`link`) and `main_pacing.rate`.
   7. Repeat steps 2 to 6 three times, and once more with `IDEIL_GUI_PACE=timer` added after
      `IDEIL_GUI_TRACE=1` in step 2.
   Pass: in every run, `drawable.acquired` is at least `drawable.frames` less 2, and `presented.shown`
   is at least 95 % of `presented.frames`. A run below either number was not on a visible window and
   does not count. Report the medians and p95s of the three link runs and the timer run, the display
   and its rate, and the loads. Only these figures, not the hidden runs', may be set beside the GL
   build's typing figures.
