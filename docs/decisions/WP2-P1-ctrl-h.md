# WP2-P1: byte 0x08 is Backspace (supersedes WP-01-ctrl-h.md)

**Problem.** WP-01 decoded 0x08 as `Key.ctrl 'h'` and bound it to the help overlay, because the
brief wanted both "Ctrl-H toggles help" and "Backspace = 0x7f and 0x08". QA2-08 found the cost:
terminals (and terminal settings) that send ^H for Backspace or Ctrl-Backspace opened the help
instead of deleting.

**Chosen.** `Ideil/Term/Input.lean` decodes 0x08 as `.backspace`, like 0x7f. The help is no
longer a key of its own: F1 opens the command palette, whose entry "Help: Key Reference" shows
the old help box (generated from the key map). In the TUI, Ctrl-H is therefore Backspace.

**GUI.** raylib reports Ctrl-H as `KEY_H` with Ctrl held, i.e. `.ctrl 'h'`, which never comes
from the terminal decoder any more; the key map binds it to `findReplace` (VS Code's Ctrl-H),
marked GUI-only. Replace is "Not available yet" until P4.

**Consequences.** Scenario `22_ctrl_h_backspace.txt` types `ab`, sends raw `\x08` and expects
`a`. `04_help_overlay`, `QA1-17` and `tests/pty/test_editor.py` no longer use `C-h`. The
Playwright monkey (`tests/harness/monkey.mjs`) no longer sends `C-h` for help.
