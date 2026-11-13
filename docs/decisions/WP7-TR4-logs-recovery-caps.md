# WP7-TR4: stderr logs, recovery copies, input caps, control characters, the build's paths

2026-11-12, TR4. Findings from `docs/research/round7/SECURITY.md` (S-8, S-11, S-13, S-14) and
`HARDENING.md` (the unbounded reads from subprocesses, called H2 in the plan).

## Recovery copies (S-11)

**Where.** In the settings folder: `<settings folder>/recover/`, where the settings folder is the one
every other per-user file follows (`IDEIL_HOME`, else `IDEIL_CONFIG`'s folder, else
`~/.config/ideil`; `docs/decisions/WP6-F6-home-isolation.md`). The folder is created with mode 0700,
each copy written with mode 0600 through `Rt.IO.writePrivate` (`open` with `O_NOFOLLOW`, so a link
planted at a copy's name makes the write fail rather than write through it). The terminal's
signal handler already opened its copy with `O_NOFOLLOW` and 0600; it now gets the new path and the
shell creates the folder before handing it over.

Alternatives considered:

- *Beside the file, mode 0600, and a `.gitignore` entry*: still inside the repository (synced
  folders, archives, other tools that do not read `.gitignore`), and it writes into a folder the user
  may not want IDEiL to write to at all. Rejected.
- *The platform cache folder* (`~/Library/Caches/ideil`): the system may empty it, and unsaved work
  is not a cache. Rejected.
- *The per-user temporary folder*: emptied by a restart, which is exactly when a copy is needed.
  Rejected as the place when there is a settings folder.

With no settings folder (`IDEIL_HOME=off`, or no `HOME`) the copies go to the per-user temporary
folder (`<folder>/ideil-recover/`; the owner's decision of 2026-11-12, which replaced "no copies at
all"): a copy that survives a crash but not a restart is better than none. How that folder is found
and checked is in `docs/decisions/WP7-TR4b-recovery-temp-folder.md`.

**How a copy is found again.** By its name alone, computed from the file: the 64-bit FNV-1a hash of
the file's canonical path (absolute, normalised, then its real path) as 16 hex digits, `-`, and the
file's own name with characters outside ASCII letters, digits, `.`, `_`, `-` replaced by `_` (at
most 64). The hash keeps two `Basic.lean` of different projects apart; the readable part is there
for a person looking in the folder. FNV-1a rather than Lean's `String.hash`: its value is fixed by
its definition, so a later IDEiL (another toolchain) still finds the copies an earlier one left, and
the test harness computes the same name in Python (`recovery_path` in `tests/pty/harness_py.py`,
`$RECOVER{…}` in the scenarios). An index file mapping paths to copies was not needed: the name is
the index, and a crash cannot leave the index and the copies out of step.

What the user sees is unchanged except for the texts: on opening a file with a copy, the message
"Recovery copy from a crash: File: Restore from Recovery Copy loads it, a save drops it"; after the
command, "Restored <file> from its recovery copy (…)"; the terminal's crash notice names the copy's
path instead of `<file>.ideil-recover`.

Copies an older IDEiL wrote beside a file (`<file>.ideil-recover`) are no longer read or removed;
the file tree still hides that suffix. Whether to read them once more (an open question for the
owner) is in the hand-back.

The test mains point `Recovery.dirOverride` at a scratch folder (`disableHomeFiles`), so the unit
and stub suites write no copy into a home.

## Stderr logs (S-8)

One plain C helper, `c/ideil_errlog.c`, opens both logs (`ideil-gui-stderr-<pid>.log` of a Finder
launch with `IDEIL_GUI_STDERR=log`, `ideil-stderr-<pid>.log` of the terminal UI while the screen is
raw): in `$TMPDIR` when set, else `confstr(_CS_DARWIN_USER_TEMP_DIR)` (the same per-user folder
launchd gives an app), and never `/tmp` (no folder, no log). `O_WRONLY | O_APPEND | O_CREAT |
O_NOFOLLOW`, mode 0600, and the descriptor is kept only when `fstat` shows a regular file owned by
this user, so a file another user created at the name is not written either. `O_EXCL` was the other
choice; it would also refuse a log of an earlier process of ours with the same pid, for no gain over
the owner check. The GUI's `freopen` became `dup2` onto descriptor 2.

## Input caps (H2)

- `LineReader`: a line of more than `maxLine` bytes (16 MiB by default, `maxLineBytes`) is returned
  as its first 16 MiB followed by ` [line truncated at 16 MiB]`, and the rest of that line up to its
  newline is dropped; the next line is whole. So the reader holds at most 16 MiB and one read. What
  the user sees is that line, cut, with the marker (in the build output, a worker's stray output);
  a worker message that long is not valid JSON once cut and goes to the worker's tail like any other
  stray line. The alternatives (drop the line silently, or end the stream with an error) either hide
  that output was lost or stop a build for one long line.
- The append is linear: the buffer is taken out of its reference (so `++` extends it in place), the
  consumed prefix is dropped only when it is at least half of the buffer, and `LineCut.find` (pure)
  searches each byte once over a line's reads.
- `readLspBody` refuses a `Content-Length` over 256 MiB (`maxLspBodyBytes`) before reading the body;
  the reader loop treats the error as the end of the stream, so the external engine's connection
  ends as when the server exits. The function lives in `Ideil/Engine/Client.lean`; the change there is
  the constant, the parameter `maxBody` and one check (three hunks). The length of a header line is
  not capped (the stream's `getLine`); noted for the engine package.

## Control characters (S-14)

`Screen.safeChar` (C0 and DEL a space, C1 U+FFFD) is used by `Screen.putStr` and by
`Ansi.renderUpdates`, the one place cells become terminal output, so a control written straight into
a cell by any view is not sent either. Only the terminal UI is affected; GUI cells are drawn as
glyphs and do not go through `Ansi`.

## The builder's path (S-13)

`cObj` adds `-ffile-prefix-map=<toolchain sysroot>=/lean`: the one string was the `__FILE__` of an
assertion in `lean/lean.h`, compiled into the C shims that include it. The Lean-generated C did not
contain it.

## A file of another package

`c/ideil_sys.c` belongs to FE7 (never run beside TR4). The change there is in place, no line added:
`ideil_sys_open` kind 3 (private: `O_NOFOLLOW`, mode 0600) and `ideil_sys_mkdir` taking a mode.
