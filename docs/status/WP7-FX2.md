# WP7-FX2 status: keystroke cost at the end of very large files (QA10-FE203), large-file open

Branch `wt-fx2` (worktree `/Users/eric/Github/IDEIL-wt-fx2`), cut from main `38eb1ff6`. Model: Opus. Spec: the task
brief (no PLAN-7 block). Bug row: QA10-FE203 (closed). Decision file: `docs/decisions/WP7-FX2-large-file-keystroke.md`.

## Outcome

M6 from `scripts/parity.sh --only big` (hidden instance, the harness's recovery off), the parent build and this
branch in the same minutes:

| M6 | parent `38eb1ff6` (2 runs, load 14) | branch (3 runs, load 14–15) | VS Code |
|---|---|---|---|
| open: Go to File Enter to the text drawn | 264.3, 264.8 ms | 114.7, 115.0, 94.9 ms | 113 ms |
| key work, median (step start to the frame handed to the backend) | 36.0, 34.2 ms | 5.0, 5.1, 4.9 ms | 5.0 ms key to swap |
| key work, p95 | 132.7, 130.7 ms | 6.8, 6.3, 6.9 ms | 11.6 ms key to swap |
| key work, max | 140.8, 133.9 ms | 6.9, 6.4, 6.9 ms | — |

The same scenario with 60 keys and `IDEIL_RECOVERY=on` (as every user runs; no sampler attached, load 8–10): end
5.3 ms median / max 7.1, start 6.2 / 8.4, middle 5.5 / 6.8. Before the recovery fix, at the end: 22.9 ms median,
max 41 (load 20).

The phase benchmark (`IDEIL_LARGE_FILE_BENCH=1 ideil-gui-test`, load 19): 500,001 lines end 3.0 ms, start 4.1 ms,
middle 3.6 ms; 5,001 lines 1.8 ms (the parent: 32 ms with 120 ms every fifth key at the end).

## Causes found and fixed (each with a check that fails on the parent and passes here)

| Cause | Fix | Check (`LeanTests/LargeFileKeys.lean` unless named) |
|---|---|---|
| The scrollbar summed math block rows over every scanned line, 4× a frame (~24 ms) | `MathScan.Cache.display`, sparse `mathRowsBefore` / `lineAtRow` | "the screen and targets (the scrollbar's block rows) at most 4 × the small file's" |
| The syntactic outline of the whole file in the frame every 250 ms (the fifth-key spike) | `AppJob.leanOutline` task, `RunChrome.outlineAnswer` | "no keystroke frame in 500,001 lines over 8 × a 5,001-line one"; O1Outline's task checks; "the outline task scans in the task" |
| Per-cache full-line comparisons; math truncation copies; writes copying shared arrays; `Array ==` from the end | `LineDiff`/`LineLog`, `setIfChanged`, write-if-changed, front-to-back `sameLines` | "prepareFrame (the per-line caches) under a whole 5,001-line frame"; "a keystroke frame … at most 4 ×" |
| GUI serialized the buffer per edit for a crash handler it has not (recovery on) | `Platform.keepsCrashText`; terminal large tabs in a task | "after an edit the GUI shell does not serialize the buffer for a crash handler"; "the terminal's crash-handler text of a large tab comes from a task" |
| The recovery copy of a large tab written in the frame (~12 ms) | `writeRecoveryLater` chain, waits before removals | "its recovery copy is written by a task, with the tab's text"; "a removal of the copy waits for its write" |
| Open: `detectCrlf` split the whole text; `splitOn` list; the engine guard split it again | first-line scan, `Buffer.splitLines`, `Buffer.newlines` | "Document.load and the engine guard cost at most 4 × reading the file" |
| Lexer cache: convergence at a splice's first line after an earlier edit (wrong colours, QA10-FX201) | `invalidateFrom` bound | fuzz `edit-caches`, case `tests/fixtures/fuzz/edit-caches/4bb3b9fcb1cc326a.bin` |

Parent run of the checks (`/tmp/fx2-parent`, the parent with this module ported: the task checks have no API there),
load 13: all seven fail (`a keystroke frame…`, `no keystroke frame…`, `the screen and targets…`, `prepareFrame…`,
`after an edit the GUI shell…`, `its recovery copy…`, `Document.load and the engine guard…`); e.g. end: 35.9 ms
median, max 148.5 ms vs 6.6 ms; load 136 ms and guard 76 ms vs read 18.6 ms. The fuzz case fails on the parent
("lexer state of line 3: blockComment vs normal") and passes here.

FE6's lead (the 50k first frame after TX9), alternating runs under the timing lock, load 13–14: before TX9
(`09c5a012`) 125–132 ms wall (130 CPU), main 135–138 (130–140), branch 132–137 (130–140). About 4 %, TX9's attribute
comments; not fixed. The unit check failed twice in the suite under load (170 and 310 ms CPU) and passed alone each
time (130–140 ms).

## Step log

| Step | Commit | What |
|---|---|---|
| 1 | `16307457` | benchmark; math display index, sparse scrollbar sums |
| 2 | `82a48e36`, `fa83cccc` | outline task (and the scan inside the task) |
| 3 | `e94c6043` | line diffs and the version log; caches updated unshared |
| 4 | `90c87879` | GUI never serializes for a crash handler; recovery copies and crash text of large tabs from tasks |
| 5 | `7971aad3` | write-if-changed caches; the lexer cache's splice bound; fuzz target `edit-caches` |
| 6 | `b0e40bbf` | pointer checks from the first line; one-pass suffix |
| 7 | `92ac8226` | open: CRLF check, one-pass split, the guard's line count |
| 8 | `07b19af2`, `f32087ae` | acceptance checks, one per cause |
| 9 | `d276c012` | docs: decision, BUGS, manual chapters, API pages, style |
| 10 | `6bfacd06`, `ea11116a` | main merged twice (the Library's and the theme designer's jobs kept beside the outline task's) |
| 11 | (log) | checks robust under load: each place positioned once, slow frames counted against the small file's; quick gate QA PASS on the merged head |

## Resume notes

- Done: main merged a third time; quick gate on that head: every stage ok but `engine-unit` (timeout 124 at load ~38; alone 483 passed, 0 failed in 81 s). The head before it passed QA PASS in full.
- Scratch: `/tmp/fx2-prof/` (scripts `run.sh` parity+sample, `many.sh` typing N keys, `open.sh`, `locked.sh` the
  timing lock, `keys.py`/`keys2.py` per-key numbers, `prof.py` sample profiles), `/tmp/fx2-fuzz/`.
- Worktrees for the before measurements: `/tmp/fx2-parent` (main `38eb1ff6` plus the ported checks, untracked),
  `/tmp/fx2-pretx9` (`09c5a012`). Remove both with `git worktree remove --force` at the end.
- `sample` attached to a GUI stalls it for up to ~700 ms at attach: measure keystrokes without a sampler.
