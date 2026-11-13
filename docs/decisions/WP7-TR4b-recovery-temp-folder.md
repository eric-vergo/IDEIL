# WP7-TR4b: recovery copies in the temporary folder when there is no settings folder

2026-11-12, TR4b. The owner's decision of the same day: when IDEiL has no settings folder to write to
(`IDEIL_HOME=off`, or no `HOME`), it still writes crash-recovery copies, into the per-user temporary
folder. With a settings folder nothing changes (`docs/decisions/WP7-TR4-logs-recovery-caps.md`).

## Where

`<per-user temporary folder>/ideil-recover/<name>`, the name as with the settings folder (16 hex digits
of the FNV-1a hash of the file's canonical path, `-`, the file's own name), so the next open finds the
copy and a save or a clean quit removes it with the same code.

**The folder.** `Recovery.userTempDir` (C: `ideil_user_temp_dir` in `c/ideil_errlog.c`, beside the
stderr logs' lookup, sharing its candidates): `$TMPDIR` when set, else `confstr(_CS_DARWIN_USER_TEMP_DIR)`,
each taken only when its real path is a directory owned by this user that neither its group nor others
may write. The logs take `$TMPDIR` as it is; the copies are stricter, because a copy is read back: a
`$TMPDIR` that names the shared `/tmp` (or any folder others can write) gives way to the per-user folder,
so a copy is never put in, or offered from, a place another user controls. The path is the real path, so
no link lies on the way to the directory.

Alternatives considered:

- *`$TMPDIR` as the logs take it*: a user with `TMPDIR=/tmp` would get copies in the shared `/tmp`,
  which the brief rules out. Rejected.
- *Only `confstr`'s folder, ignoring `$TMPDIR`*: the tests could not point the copies at their scratch
  folders without a product switch, and a user who set a private `$TMPDIR` expects it to be used.
  Rejected.
- *A folder named per user (`ideil-recover-<uid>`) in any temporary folder*: unnecessary once the base
  is checked to be this user's alone.

**The directory.** `Recovery.privateDir` (C: `ideil_private_dir`): created with mode 0700 when missing,
then opened with `O_NOFOLLOW | O_DIRECTORY`, kept only when `fstat` shows a directory owned by this user,
and set to 0700 through the descriptor when its mode is wider. `Recovery.tempDir` returns no directory
when something other than such a directory is at the name (a link, a file, another user's directory):
no copy is written and none is offered. `Recovery.ensureDir` makes the check before every write (the
terminal's signal handler only opens the file, so the shell prepares the directory on each edit, as
before). The copies are written with `Rt.IO.writePrivate` (0600, `O_NOFOLLOW`), as in the settings folder.
The settings folder's `recover/` keeps TR4's checks unchanged.

**The message.** The open message now ends with the copy's path, and, in the temporary folder, "in the
temporary folder until a restart", so the user knows where it is and that a restart will remove it.

## Tests that start IDEiL

Every suite runs under a scratch `HOME` (`scripts/home-isolate.sh`, `scripts/home_isolate.py`), so a
launch has a settings folder unless the test removes it; the test executables set
`Recovery.dirOverride`. The places that could reach the temporary folder:

- `tests/pty/harness_py.py` (`App`, the scenario runner): a launch with `IDEIL_HOME=off` or without
  `HOME` gets `TMPDIR=<scratch home>/tmp` (one per run) unless the test names or removes `TMPDIR`;
  `recovery_path` (and `$RECOVER{…}`) compute the same place. `IDEIL_RECOVERY=off` stays the harness's
  default.
- `scripts/gui-drive.sh`: the same for `IDEIL_HOME=off` in `GUI_DRIVE_ENV` or `HOME` in the new
  `GUI_DRIVE_UNSET`; the new `t1b.sh` flows pass their own `TMPDIR`.
- `tests/harness/daemon.mjs` (the Node terminal harness): no caller sets `IDEIL_HOME=off` or removes
  `HOME`, and it defaults to `IDEIL_RECOVERY=off`; left as it is.
- The tests of the shared `/tmp` case (`test_shared_tmp_not_used`, the unit `tempChecks`) write into the
  real per-user folder under a name that only their scratch file has, and remove the copy afterwards.

No product switch was added for the tests; the home guard is unchanged.

## Defaults taken, pending the owner's review

- `$TMPDIR` is used only when it is private to the user; otherwise the per-user folder `confstr` names.
- The open message names the copy's path in both places (settings folder and temporary folder), and
  adds "in the temporary folder until a restart" for the latter.
- `HOME` set to the empty string is not "no home directory": `ConfigDir` then takes the relative
  `.config/ideil` (unchanged; noted for the overseer).
