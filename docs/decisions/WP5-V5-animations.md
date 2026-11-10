# WP5-V5: the bounded animations (VIS-025)

- Done: the scrollbar slider fade-out (VS Code: `.invisible.fade { transition: opacity .8s linear }`).
  When the pointer leaves a pane whose slider was shown, `State.sliderFades` records the pane and the
  time; `PxScroll.ops` draws the slider with its alpha falling from 133 to 0 over 800 ms; the shell
  draws frames only while a fade runs (`Loop.present`: `needFrame` while any fade is live, the list
  cleared when the last one ends), so idle CPU is 0 again 800 ms after the pointer stopped.
- Not done, by the brief: the quick pick and menus appear instantly (VS Code's 100–250 ms
  fade/scale-in is barely visible); the cursor does not blink smoothly; the hover's `fadein .1s`, the
  find widget's slide and the tab strip scrollbar's fade are left out (each would be bounded in the
  same way; they were judged not worth the frames).
