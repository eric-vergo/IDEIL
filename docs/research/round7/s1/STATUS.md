# R7-S1 status (scale test on PrimeNumberTheoremAnd)

Worktree `../IDEIL-wt-r7s1`, branch `wt-r7s1`, from main `5e60bf79`.

## Stage 1: project (in progress)

- `/tmp/pnt7`: shallow clone of `AlexKontorovich/PrimeNumberTheoremAnd` at `938912b` (13 MB on disk,
  `.git` 2.5 MB). Toolchain `v4.35.0`.
- `.lake/packages`: 9 APFS clones from `/tmp/ideil-preflight-mathlib/.lake/packages` (mathlib
  `56a00585`, plausible, LeanSearchClient, importGraph, proofwidgets, aesop, Qq, batteries, Cli), checkdecls
  from `/tmp/noper5` (`3d425859`), 3 shallow fetches of one commit each: PrimeCert `916ee9c3` (540 KB),
  leancert `d3e7f686` (8.7 MB), LeanArchitect `9f3bb539` (432 KB). Remote URLs set to the manifest's.
- `lake build` running (log `/tmp/pnt7-build.log`).

## Stage 2: campaign (pending)

## Stage 3: write-up (pending)
