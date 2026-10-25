# WP-13: policy changes from QA round 2

Per-process stderr log, SIGWINCH repaint, short check verdicts, no engine for unreadable
paths, the `F1 help` hint, one `read(2)` per tick, and an undo line budget.

## What
1. **stderr log.** While the terminal is raw, stderr goes to `$TMPDIR/ideil-stderr-<pid>.log`
   (`/tmp` when `TMPDIR` is unset or empty; no doubled `/` when it ends in one), opened with
   `O_WRONLY|O_CREAT|O_TRUNC|O_NOFOLLOW`, mode 0600. It was a fixed `/tmp/ideil-stderr.log`,
   shared by every instance and followed through a symlink. The log is **removed when it is
   still empty** on a normal exit (`disableRaw`) and on the signal path (`restore_tty`), so a
   normal session leaves nothing behind. A crash notice names the actual file:
   `IDEIL crashed (details: /var/folders/…/T/ideil-stderr-93534.log). Unsaved edits: <file>.ideil-recover`.
   The recovery file `<file>.ideil-recover` is now also opened with `O_NOFOLLOW`.
2. **SIGWINCH.** `c/ideil_term.c` installs a SIGWINCH handler (`SA_RESTART`, sets a flag only).
   `Ideil.Term.Raw.winched` reads and clears it once per tick, and the main loop then repaints
   in full. This closes QA1-12: a shrink and grow back to the same size inside one 100 ms tick
   used to leave the rows the terminal had cut blank (status bar included) until Ctrl-L,
   because the size poll saw no change.
3. **Check verdicts (QA2-01).** When the status bar would overflow, the check label is cut to
   its verdict (`check: declined`, `check: con-leche ✓`, `check: n/a`). A new
   `declined`/`rejected`/`invalid` verdict that arrives while the message line still says
   "Saved …" replaces it with the full text. A verdict at any other time (the automatic check
   after open) stays in the status bar only, because the message row also shows the diagnostic
   under the cursor and a late verdict must not hide it (it did, in a first version, and
   `test_interp.test_interp_line` caught it).
4. **Unreadable paths (QA2-02).** A path that exists but is a directory or not UTF-8 gets the
   `off` engine. Inside a Lake workspace the engine used to run `lake setup-file` on it, and
   that failure message replaced the "Cannot open … Empty buffer; saving is disabled" message.

5. **`F1 help` hint (QA2-03).** When the status bar has no room for `| F1 help`, the message row
   shows a gray `F1 help` at its right end whenever it has nothing else to show (no message,
   no diagnostic on the cursor's line, normal mode).
6. **Input read (QA2-04).** The main loop reads stdin with one `read(2)` on fd 0
   (`Ideil.Rt.IO.Fd.readSome`, up to 4096 bytes) instead of `IO.FS.Stream.read`. The stream is
   `fread`, which keeps calling `read` until its buffer is full or a read returns 0, so with
   `VMIN=0 VTIME=1` every keystroke waited for the 100 ms timeout. A tick now ends as soon as
   input arrives (or after 100 ms without input), so `poll` and the render run once per input
   chunk while typing. Echo went from 106 ms to 3 ms.
7. **Undo budget (QA2-06).** `Undo.record` keeps at most 1000 snapshots *and* at most 2,000,000
   lines summed over them (the newest snapshot is always kept). A snapshot shares its line
   strings but owns its pointer array, so the old count-only limit cost 8 B × lines × 1000.
   Files up to 2,000 lines keep the full 1000 steps; a 5k-line file keeps 400; a 50k-line file
   keeps 40.

## Why
* A per-process name keeps concurrent instances (and the test suite) from truncating each
  other's crash evidence. `O_NOFOLLOW` stops a planted symlink in a shared `/tmp` from turning
  the truncate-and-write into an overwrite of another file of the user's. Removing empty logs
  keeps `$TMPDIR` clean, since every instance now has its own file.
* The SIGWINCH handler only sets a `sig_atomic_t`; no Lean code runs in it, and `SA_RESTART`
  keeps the 100 ms `read` from failing with `EINTR`. It is the smallest change that makes the
  repaint independent of the size poll.
* The C shim stays under 100 lines (99) by joining short statements. There is no second shim
  file, so the lakefile is unchanged (WP-14 edits it in parallel).

## Limits
* A log left by `kill -9` (the handler cannot run) stays; it is empty and named by a dead pid.
* The full check verdict is visible on the message line until the next key. It is not kept
  anywhere else (the help overlay does not show it).
