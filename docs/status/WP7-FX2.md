# WP7-FX2 status: keystroke cost at the end of very large files (QA10-FE203), large-file open

Branch `wt-fx2` (worktree `/Users/eric/Github/IDEIL-wt-fx2`), cut from main `38eb1ff6`. Model: Opus. Spec: the task
brief (no PLAN-7 block). Bug row: QA10-FE203.

## Plan

1. Measure: `scripts/parity.sh --only big` with `sample` on the hidden instance; a phase benchmark of the keystroke
   frame (`LeanTests/LargeFileKeys.lean`, `FX2_BENCH=1 ideil-gui-test`).
2. Fix each cause the measurements implicate, each with a test that fails on the parent and passes here.
3. Recovery copies of a huge file off the main thread (or within budget), stated what is at risk.
4. Open time; FE6's 50k first-frame lead (before TX9 and on main, same minutes).
5. Before/after M6 table; BUGS, decision file, manual; gate; main merged.

## Findings (measured)

| Cause | Where | Cost at 500k lines (end) |
|---|---|---|
| scrollbar sums block rows over every scanned line, four times a frame | `State.mathRowsBefore` (`Scrollbar.lean`), from `scrollThumbs` in the screen and in the targets | about 24 ms per key |
| syntactic outline of the whole file every 250 ms while typing | `RunChrome.synKick` -> `Outline.leanSymbols` | about 90-120 ms on every fifth key |
| math cache copies its arrays when it truncates after an edit | `MathScan.Cache.ensure` (`extract`) | a few ms per key |

## Step log

| Step | Commit | What |
|---|---|---|
| 1 | (this commit) | benchmark module; baseline: bench 32 ms median, 120 ms every fifth key (load 31); parity M6 36 ms median, open 272 ms (load 21) |
| 2 | (this commit) | math cache: `display` index, in-place truncation; `mathRowsBefore`/`lineAtRow` sparse: bench 8.2 ms median (load 14), spike still 100 ms |

## Resume notes

- Scratch: `/tmp/fx2-prof/` (scripts `run.sh` parity+sample, `locked.sh` timing lock, `bsample.sh`, `keys.py`).
