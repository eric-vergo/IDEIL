# WP-01: 0x08 is Ctrl-H (help), not Backspace

The brief asks for both "Backspace = 0x7f and 0x08" and "Ctrl-H toggles help". Both
cannot hold: Ctrl-H sends 0x08. The decoder maps 0x08 to `Key.ctrl 'h'` (help) and
only 0x7f to `Key.backspace`. Common terminal emulators (xterm, iTerm2, Terminal.app,
kitty, pyte) send 0x7f for Backspace by default. If a user's terminal sends ^H for
Backspace, F1 still opens help; a setting can remap ^H later.
