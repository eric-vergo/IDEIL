# WP7-FE15 status: search box and pickers at scale

Branch `wt-fe15` (worktree `../IDEIL-wt-fe15`), cut from `e5c2be6d`. Model: Opus.
Spec: `docs/PLAN-7.md` §3.1 FE15 (SCALE-PNT-7, -10, -11), decision 34.

## Plan

1. Decision 34: search and picker inputs take the text as typed (no abbreviations in the quick
   pick); tests first (failing on the parent).
2. Go to File: a query and Enter in one frame open the top match (the race with the workspace
   scan); a stub test that fails on the parent.
3. Streamed Find in Files: batches per frame while the search runs, the tab counter grows, the cap
   20,000 with a "results cut at 20,000" row; stub tests.
4. Measurements on `/tmp/pnt7-fe15`: `\chapter`, `^theorem\s`, the first `simp` hit against a tenth
   of the files, Go to File 10 runs of 10, the other queries of `search.txt`.
5. Docs (guide, architecture, FEATURES, BUGS), decision file, gate, main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | `689772c4` | worktree, status file |
| 1 | `1a1b09ff` | tests for inputs as typed and Go to File (40 fail on the parent) |
| 2 | `b5e5d735` | inputs as typed (decision 34); Go to File's Enter waits for the scan |
| 3 | `f3c1c93f` | streamed Find in Files, cap 20,000, cut row, one-pass list grouping |
| 4 | `946f345a`…`c1b1f7c8` | guide, architecture, FEATURES, API pages, decision, BUGS, evidence |
| 5 | merge of main `09c5a012` | clean merge; generated files unchanged; `--wfail` build and test executables OK |
| 6 | (pending) | quick gate after the merge; first-hit timing under the timing lock |
