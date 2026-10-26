# WP3-T1: pty + poll shim, `Ideil.Rt.Pty`, key encoder, GUI Cmd bit, TUI poll read

## Decision

- **`c/ideil_pty.c` (76 lines)**: `ideil_pty_spawn`, `ideil_pty_resize`, `ideil_pty_poll`, exactly
  the steps of `docs/plan3/terminal.md` §2.1 (openpt → CLOEXEC → grantpt/unlockpt/ptsname_r → open
  slave → TIOCSWINSZ → IUTF8 + VERASE 0x7f → fork; child: setsid, TIOCSCTTY, dup2 0/1/2, close,
  empty signal mask, SIG_DFL for HUP INT QUIT TERM PIPE CHLD TSTP TTIN TTOU, chdir, execve,
  `_exit(127)`). Lake target `ideil_pty_o`, linked into `libideil_c`.
- **Deviation: the master is `O_NONBLOCK`.** The plan said "no non-blocking fd mode anywhere:
  `sysWrite` on a ready fd returns immediately". That holds for reads, but not for writes: on
  macOS the master reports POLLOUT while the slave's input queue holds fewer than
  `TTYHOG - 2` = 1022 bytes, and a *blocking* write of more than the free space sleeps until the
  child reads. Measured with a Python probe on `pty.openpty()` and no reader: 1-byte writes stop at
  1022 bytes with POLLOUT cleared; 64-, 256- and 512-byte writes after a POLLOUT **block** (at 960,
  768, 512 bytes). A paste into a program that is not reading would freeze the UI. So the
  master is non-blocking (one `fcntl` in the shim). Readiness still comes only from `poll`:
  `readAvailable` polls before reading, so a read never sees EAGAIN, and `flush` polls before each
  write; a short write or an error (EAGAIN when full, EIO when the child is gone) ends the round
  with the remaining bytes kept in `outQ`. EOF is reported by `readAvailable` (empty read or EIO).
- **`Ideil.Rt.poll`** packs `fd | events << 32` (1 POLLIN, 2 POLLOUT) and unpacks the mask into
  `Array Bool`; POLLHUP/POLLERR/POLLNVAL count as ready so readers see the EOF; EINTR is "nothing
  ready". `poll #[] t` sleeps `t` ms (used by the tests).
- **`Pty`** reuses `Ideil.Rt.IO.Child` (no pipes) for `tryWait/wait/kill`; `close graceMs` closes
  the master (the kernel sends SIGHUP to the session), polls `tryWait` every 5 ms for `graceMs`,
  then SIGKILL + `wait`. `/bin/sh -c 'stty size; cat'` closed this way exits 129 (SIGHUP).
  `resolveProgram` takes a name with `/` as is when it is a regular file, else searches `PATH`
  (default `/usr/bin:/bin:/usr/sbin:/sbin`); it does not check the execute bit (a failing
  `execve` exits 127, which T3 reports as `[process exited 127]`).
- **`Ideil/Term/Encode.lean`** imports `Ideil.Term.Vt` and reuses its `TermModes`. Table as §2.3.
  Pinned details: `.char c` with Ctrl encodes the control byte when `ctrlByte c` has one (letters,
  Space, `[ \ ] ^ / _`), else the character; `.esc` with Alt is `ESC ESC`; Shift-Tab is `CSI Z`
  whatever the other modifiers; `.ctrlHome/.ctrlEnd` OR `ctrl` into the given modifiers
  (`CSI 1;5H` unmodified); `.fn n` outside 1..12 and `.ctrl c` without a C0 byte encode to empty;
  `Mods.cmd` is ignored. **Bracketed paste strips any `CSI 201~` inside the text** so a paste cannot
  end itself and inject keys (xterm.js does the same); unbracketed, `\r\n` and `\n` become `\r`.
- **Decoder (additive)**: `Key.insert`, `CSI 2~` (and `CSI 2;m~`) → `.insert`, 0x1c → `.ctrl '\\'`,
  0x1e → `.ctrl '^'`, `Mods.cmd : Bool := false`. Nothing else in the decoder changed.
- **GUI**: `cmdBit = 0x8000000` (bit 27); `c/ideil_gui.c` gains one line OR-ing bit 27 when a Super
  key is down (bit 24 still covers Ctrl or Cmd, so the key map is unchanged); `decodeEvents` sets
  `Mods.cmd`. `ofKeyCode` gains an `alt` parameter (default `false`): 260 → `.insert`,
  KEY_BACKSLASH + Ctrl → `.ctrl '\\'`, KEY_GRAVE + Ctrl or Alt → `.char '`'` (Option-` is a dead
  key on macOS, so no character event competes with it).
- **TUI `readInput`**: `Shell.wakeFds : Array Fd := #[]`; `poll` over stdin + `wakeFds`, 100 ms;
  stdin is read only when ready. The decoder ref is `(Decoder × lastStdinMs)`; a non-empty chunk
  updates `lastStdinMs`; an empty chunk is fed (flushing a pending bare Esc or an unterminated
  paste) only when `now ≥ lastStdinMs + 50`. With no wake fds this is the old behaviour: the poll
  times out after 100 ms of silence, so the flush still comes one tick after the Esc. Resize check
  unchanged.
- **Tests**: `EncodeT` (CSI keys × all 8 Shift/Alt/Ctrl combinations, chars, Ctrl keys, Enter/Tab/
  Backspace/Esc, F-keys, appCursor via SS3, bracketed paste through the decoder's end-marker
  search, plain paste, the lossy cases explicitly) and `PtyT` (resolveProgram, `/bin/echo hi`,
  `stty size` at 80x25 + echo, resize, close reaps, `poll #[]` timing, 200 KB write). `PtyT` runs
  **last** in `ideil-test`: after `fork()` the parent's pages stay copy-on-write until touched, and
  running it before the 50k-line highlight test pushed that test's first frame from ~85 ms to
  ~102 ms (limit 100 ms).

## Lossy round trips (documented, tested as such)

- `.ctrl c` with `ctrl := true` decodes with `ctrl := false` (the decoder never sets it).
- Ctrl-H/I/J/M are 0x08/0x09/0x0a/0x0d: Backspace, Tab, Enter, Enter. `.ctrl '['` is 0x1b (Esc),
  `.ctrl '_'` is 0x1f (decodes as `.ctrl '/'`).
- Ctrl-Backspace (0x08) decodes as plain Backspace.
- `.ctrlHome/.ctrlEnd` decode as `.home/.endKey {ctrl}` (equal through `Event.toKey?`).
- Alt + a key without a CSI form whose byte is not printable ASCII (Alt-Tab, Alt-Ctrl-x, Alt-é)
  decodes as Esc followed by the key.

## Notes for T3

- The 200 KB write test reads ~345 KB, not the ~404 KB of echo + `cat` output: when the slave's
  output queue is full the line discipline drops echo characters (ordinary tty behaviour, the
  same with a blocking writer). Content from `cat` is not the thing checked.
- `fork()` of a large process copies its page tables: in the IDE with a big environment loaded,
  `Pty.spawn` may take tens of ms. `posix_spawn` cannot set the controlling tty portably; an
  alternative is a tiny `exec` helper, out of scope here.
