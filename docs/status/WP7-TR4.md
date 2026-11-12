# WP7-TR4 status: logs, recovery copies, input caps, C1 controls (SECURITY S-8, S-11, S-13, S-14; HARDENING H2)

Branch `wt-tr4` in `../IDEIL-wt-tr4`, from `bfbf3a99`. Model: Opus.

## Plan

1. Recovery copies under `<settings dir>/recover/` (0700 directory, 0600 files, never through a link), found
   again by a name derived from the file's canonical path; nothing written beside the user's file (S-11).
2. Stderr logs: one plain C helper opens `$TMPDIR` or the per-user temp dir (never `/tmp`), `O_NOFOLLOW`,
   0600, a regular file owned by the user (S-8); the GUI entry and the terminal tty layer use it.
3. `LineReader`: a maximum line (16 MiB, then a truncation marker, the rest of the line dropped) and a
   linear append; LSP `Content-Length` capped at 256 MiB in `readLspBody` (H2).
4. C1 controls shown as U+FFFD by `Screen.putStr` (S-14).
5. `-ffile-prefix-map` for the toolchain path in `cObj` (S-13).
6. Tests failing on `bfbf3a99`, passing on the branch; crash recovery end to end in a hidden instance.
7. Docs, ledgers, gates; main merged; `qa.sh --quick`.

## Steps

- [ ] 1.
