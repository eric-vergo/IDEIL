# Checks by hand on line endings

What a person checks by hand on the end-of-line sequence (Guide ▸ Files ▸ Line Endings,
`docs/design/editor-buffer.md`). The scripted suites cover the same steps in hidden windows and in a
pseudo-terminal (`tests/gui/line_endings.txt`, `tests/gui/lone_carriage_return.txt`,
`tests/pty/test_line_endings.py`, `tests/pty/test_verdict_ground.py`, `tests/pty/test_hot_exit.py`);
this list is for a look at the real window.

## Set-up

1. In a terminal, in the IDEiL checkout, build the test GUI: `lake build ideil-gui`.
2. Make the files outside the checkout:

   ```
   rm -rf /tmp/ideil-eol-hand && mkdir -p /tmp/ideil-eol-hand && cd /tmp/ideil-eol-hand
   printf 'def a := 1\r\ndef b := 2\r\n' > crlf.lean
   printf -- '-- one\n-- two\r\n-- three\r\n' > mixed.lean
   printf 'def c := 3\n' > lf.lean
   printf 'theorem t : 1 = 1 := by\r  rfl\n' > cr.lean
   cp mixed.lean mixed.orig
   cp cr.lean cr.orig
   ```

3. From the checkout, start the GUI on the folder, in one command:
   `bash -c 'source scripts/home-isolate.sh >/dev/null && IDEIL_ENGINE=off IDEIL_RECOVERY=off IDEIL_RECENT=off IDEIL_SESSION=off .lake/build/bin/ideil-gui /tmp/ideil-eol-hand'`.

The command runs the test build on a scratch home of its own, not the product with your settings: you
see no trust prompt (the scratch home's trust file trusts `/tmp`), and nothing is written to your real
IDEiL settings, recent files or recovery copies; the scratch home is removed when the command ends. No
engine runs (the checks are about the files and the tab's state). Each check says what to do and what
"pass" means. Answer by number.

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
8. **The change of the sequence is not an undo step.** On `lf.lean`, choose `CRLF` in the pick, then
   press Cmd-Z. Pass: the bar still shows `CRLF` and the tab keeps its unsaved dot. Choose `LF` again:
   the dot goes away.
9. **A file with a lone carriage return opens modified and says why.** Open `cr.lean` (its `by` is
   followed by a carriage return without a line feed; Lean rejects that file, and reads no line end
   there). Pass: the editor shows two lines (`theorem t : 1 = 1 := by` and `  rfl`); the tab shows its
   unsaved dot although you typed nothing; a notice reads "cr.lean: a carriage return without a line
   feed is shown as a line end, but Lean does not read it as one. The tab has unsaved changes and its
   marks are for the text shown, not for the file, until a save rewrites these line ends". Click `LF`
   in the status bar. Pass: the row `LF` of the list reads `current · modified: the file has a carriage
   return without a line feed, which Lean does not read as a line end`. Press Esc.
10. **It is not written before a save.** Open `lf.lean`, then go back to the tab of `cr.lean`. Pass: the
    notice shows again. Run `cmp /tmp/ideil-eol-hand/cr.lean /tmp/ideil-eol-hand/cr.orig`. Pass: no
    output. Close the tab of `cr.lean`: a question about unsaved changes opens; choose Discard. Run
    the `cmp` again. Pass: no output.
11. **A save writes the line end.** Open `cr.lean` again and press Cmd-S. Pass: the unsaved dot goes
    away. Run `od -c /tmp/ideil-eol-hand/cr.lean`. Pass: both lines end in `\n`, and the file has no
    `\r`.

## Restore of an edited file with a lone carriage return

These checks need recovery copies, which the command above switches off. Quit the GUI of the checks
above first. The command below keeps its settings folder (`/tmp/ideil-eol-hand-home`) between two
starts, so the second start finds the copy of the first.

12. **Set-up.** Run `printf 'theorem t : 1 = 1 := by\r  rfl\n' > /tmp/ideil-eol-hand/restored.lean`. From
    the checkout, start the GUI on that file, in one command:
    `bash -c 'source scripts/home-isolate.sh >/dev/null && IDEIL_HOME=/tmp/ideil-eol-hand-home IDEIL_ENGINE=off IDEIL_RECOVERY=on IDEIL_RECENT=off IDEIL_SESSION=off .lake/build/bin/ideil-gui /tmp/ideil-eol-hand/restored.lean'`.
    Pass: the tab shows its unsaved dot and the notice of check 9.
13. **No copy without an edit.** Wait five seconds, then run
    `find /tmp/ideil-eol-hand-home/recover -type f -name '*-restored.lean' | wc -l` (a recovery copy is
    named after its file). Pass: `0` (or "No such file or directory"): the tab holds nothing that
    the file does not.
14. **An edit is kept through a kill.** Type `-- kept ` at the start of the first line and wait five
    seconds. Run the `find` again. Pass: `1`. Then end the GUI without a quit:
    `kill -9 $(pgrep -n -x ideil-gui)` (check first with `pgrep -l -x ideil-gui` that the one listed
    is the window of this check).
15. **The next start restores it.** Run the command of check 12 again. Pass: the first line reads
    `-- kept theorem t : 1 = 1 := by`; the tab shows `↺` and its unsaved dot; the message line says
    "Restored 1 unsaved buffer from recovery copies" and "Restored unsaved changes from" with a
    time. Press Cmd-Z. Pass: the first line reads `theorem t : 1 = 1 := by` again, and the tab
    keeps its unsaved dot (the file still has its carriage return). Press Shift-Cmd-Z, then Cmd-S,
    and run `od -c /tmp/ideil-eol-hand/restored.lean`. Pass: the file starts with `-- kept`, both lines
    end in `\n`, and it has no `\r`.
16. **A quit keeps nothing for an unedited tab.** Run the `printf` of check 12 again, start the GUI with
    the command of check 12, wait five seconds, and press Cmd-Q. Pass: the GUI quits without a
    question. Run `cmp <(printf 'theorem t : 1 = 1 := by\r  rfl\n') /tmp/ideil-eol-hand/restored.lean` and
    the `find` of check 13. Pass: no output from `cmp`, and `0` from `find`.

When done: `rm -rf /tmp/ideil-eol-hand /tmp/ideil-eol-hand-home`.
