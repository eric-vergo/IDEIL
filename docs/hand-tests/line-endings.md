# Checks by hand on line endings

What a person checks by hand on the end-of-line sequence (Guide ▸ Files ▸ Line Endings,
`docs/design/editor-buffer.md`). The scripted suites cover the same steps in hidden windows and in a
pseudo-terminal (`tests/gui/line_endings.txt`, `tests/pty/test_line_endings.py`); this list is for a
look at the real window.

## Set-up

1. In a terminal, in the IDEiL checkout, build the test GUI: `lake build ideil-gui`.
2. Make three files outside the checkout:

   ```
   rm -rf /tmp/ideil-eol-hand && mkdir -p /tmp/ideil-eol-hand && cd /tmp/ideil-eol-hand
   printf 'def a := 1\r\ndef b := 2\r\n' > crlf.lean
   printf -- '-- one\n-- two\r\n-- three\r\n' > mixed.lean
   printf 'def c := 3\n' > lf.lean
   cp mixed.lean mixed.orig
   ```

3. From the checkout, start the GUI on the folder: `.lake/build/bin/ideil-gui /tmp/ideil-eol-hand`.

The test build reads and writes your usual IDEiL settings, as the installed app does. Each check says
what to do and what "pass" means. Answer by number.

## The checks

1. **The status item.** Open `crlf.lean`. Pass: the status bar shows `CRLF` between `UTF-8` and
   `{} Lean 4`. Open `lf.lean`. Pass: it shows `LF`.
2. **The pick.** On `lf.lean`, click `LF` in the status bar. Pass: a list opens at the top with `LF`
   (marked `current`, selected) and `CRLF`, titled "Select End of Line Sequence". Choose `CRLF`. Pass:
   the bar shows `CRLF`, the tab shows its unsaved dot, the lines look the same.
3. **Back again.** Click `CRLF` and choose `LF`. Pass: the unsaved dot goes away.
4. **The command.** Press F1, type `End of Line`, choose Change End of Line Sequence. Pass:
   the same list opens.
5. **A CRLF file round trip.** On `crlf.lean`, type `x` at the end of the first line, press Cmd-S. In
   the terminal run `od -c /tmp/ideil-eol-hand/crlf.lean | head`. Pass: both lines end in `\r \n`.
6. **A mixed file is left alone until saved.** Open `mixed.lean` and close its tab without an edit.
   Run `cmp /tmp/ideil-eol-hand/mixed.lean /tmp/ideil-eol-hand/mixed.orig`. Pass: no output (the file
   is unchanged). Open it again: the bar shows `CRLF` (two of its three line ends are CRLF).
7. **A mixed file is normalized on save.** Type `x` in `mixed.lean` and press Cmd-S. Run
   `od -c /tmp/ideil-eol-hand/mixed.lean`. Pass: all three lines end in `\r \n`.

When done: `rm -rf /tmp/ideil-eol-hand`.
