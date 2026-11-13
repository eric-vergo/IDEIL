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
| 0 | (this) | worktree, status file |
