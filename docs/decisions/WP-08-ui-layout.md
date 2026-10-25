# WP-08: message wrapping, status bar and help layout (QA1-08, QA1-09, QA1-15, QA1-17, usability 6/7/9)

## What
* **Message wrapping (QA1-09).** A message or diagnostic longer than the width wraps (at spaces,
  continuation lines indented 4) onto up to 3 rows. The extra rows grow **upwards over the
  bottom editor rows**, so the last row of the message is still the message line (row -2). They
  never cover the cursor's row: with the cursor on the last visible line, the message stays on
  one row. The editor layout (`State.editorRows`, paging, scrolling) is unchanged.
* **Status bar (QA1-08).** `statusText` computes the room left after `Ln, Col` and the
  engine/kernel/check labels, and shortens the path from the left with `…`, preferring a `/`
  boundary (`…/Analysis/Normed.lean`). `| F1 help` (usability 6) is appended only when it fits.
* **Help (QA1-17, usability 7).** The full help gets a legend for `E/W/I`, `✓/⟳/✗` and
  `kernel`/`check`, and `Enter` and `Tab` have separate rows. When the full help does not fit
  (height minus the status bar, or width), a compact 8-row help is shown instead. Its title says
  `Esc closes`. The overlay no longer covers the status bar.
* **Goals in narrow windows (QA1-15).** Ctrl-G below 57 columns says
  `Goals pane needs a window at least 57 columns wide (now N)`.
* **Colour (usability 9).** Error text on the message line uses bright red. Underlines keep the
  normal red.
* **Horizontal scroll (QA1-11).** A resize recomputes `scrollCol` from 0.

## Why upward overlay instead of shrinking the editor
Shrinking the editor while a message is shown would move every row of text each time a
diagnostic appears or disappears (the cursor moves between lines), and the reducer would need the
message height to page and scroll. The overlay keeps the layout stable and the cursor visible.

## Consequences
* With a long message, the first part of the message is on row -3 or -4, not row -2. The
  engine UI test now reads the whole message area (`msg_area`).
* Tests: scenarios `QA1-08_statusbar_labels_visible`, `QA1-11_hscroll_reset_on_grow`,
  `QA1-15_goals_narrow_feedback`, `QA1-17_help_small_terminal`, `09_message_wrap` (new).
