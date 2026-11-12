# R7-S1 status (scale test on PrimeNumberTheoremAnd)

Worktree `../IDEIL-wt-r7s1`, branch `wt-r7s1`, from main `5e60bf79`.

## Stage 1: project (done)

- `/tmp/pnt7` (pristine, built; keep): shallow clone of `AlexKontorovich/PrimeNumberTheoremAnd` at `938912b`
  (13 MB on disk, `.git` 2.5 MB). Toolchain `v4.35.0`.
- `.lake/packages`: 9 APFS clones from `/tmp/ideil-preflight-mathlib/.lake/packages` (mathlib `56a00585`,
  plausible, LeanSearchClient, importGraph, proofwidgets, aesop, Qq, batteries, Cli), checkdecls from
  `/tmp/noper5` (`3d425859`), 3 shallow fetches of one commit each: PrimeCert `916ee9c3` (540 KB), leancert
  `d3e7f686` (8.7 MB), LeanArchitect `9f3bb539` (432 KB). Remote URLs set to the manifest's.
- `lake build` (default target): OK, 169 s wall, 4178 jobs, peak RSS 4.3 GB; 103 project modules.
- `lake build <the other 130 modules>`: 369 s, peak RSS 11.8 GB; 26 more build, 104 of 233 do not
  (`build2-failures.txt`, `unbuilt-modules.txt`): the project's own breakage on Mathlib `v4.35.0`.
- Runs on the APFS clone `/tmp/pnt7-run`.

## Stage 2: campaign (in progress)

- Reference timings (`ref.txt`): done. Engine 1.3-3.4x `lean` on large files; cause Elab.async off (measured).
- Search correctness vs `search_truth.py` (`search.txt`): done, correct; `\chapter` -> `χapter` (abbreviations in the box).
- Idle CPU (qa2_cpu.sh, script ended): 0.25-0.45 %. Scripted runs draw every frame while steps remain (harness).
- open_za, open_ch2, nav_za, jump (project jump + Back = full re-elaboration), bare_za: done (`runs/`).
- type_za, build_bp, many, soak, restart, TUI, rok5 comparison: done.

## Stage 3: write-up (done)

- `docs/research/round7/SCALE-PNT.md`; ledger rows in `docs/PURITY.md`; main merged; qa.sh at the end.
