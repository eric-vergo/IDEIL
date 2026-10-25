# Usability priorities after QA round 1

In priority order, from the QA agent's observations of the real screens.

1. The message line truncates diagnostics at the terminal width, so the expected type or a panic's text is never visible. Add wrapping (2-3 lines) or an expand key.
2. There is no Lean input method (`\to`, `\alpha`), so a user cannot type `→` or `α` without a system-level input method.
3. The status bar overflows at 80 columns with an ordinary project path; shorten the path (ellipsis in the middle) rather than cutting the labels.
4. A crashed or stuck engine needs a visible message and an automatic restart, and the stale "engine error" must clear after recovery.
5. Keystroke echo takes one tick (~110 ms), which is noticeable when typing fast; the error marker takes ~420 ms. A blocking read with a short timeout, or a reader thread, would halve the echo latency.
6. Ctrl-G and Ctrl-R are only discoverable through F1, and nothing on screen says "F1 help". Put `F1 help` in the status bar.
7. The help overlay has no legend for E/W/I, ✓/⟳/✗ or the `kernel`/`check` labels, and the "Enter, Tab → newline, two spaces" row is misleading.
8. CJK and emoji text renders garbled with a misplaced cursor (cell width is assumed 1).
9. Red on the dark background is about 3.2:1 contrast, and the whole message line uses it. Use a brighter red for text and reserve the dim red for underlines.
10. Ctrl-G below 57 columns gives no feedback. Also missing for daily use: search, word movement, selection.
