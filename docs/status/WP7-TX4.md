# WP7-TX4 status: LeAnTeX back end for the editor and the Markdown preview

Branch `wt-tx4` (worktree `/Users/eric/Github/IDEIL-wt-tx4`), cut from main `7667bfd4` (TX5, FE11, FE12, FE13
merged). Model: Opus. Spec: `docs/PLAN-7.md` §3.5 "TX4 - Editor back end (stage 3)" and the task brief.
LeAnTeX: `/Users/eric/Github/LeAnTeX` at `370b7f8` (its pushed `main`), required by git at that revision.

## Plan

1. Dependency: `require leantex from git … @ 370b7f8…` in `lakefile.lean`; the three manifests (root, `manual/`,
   `proofs/`); offline: the package directories pre-populated from the local clone.
2. Path rasteriser in Lean (`Ideil/Core/PathFill.lean`): SVG path data, the viewport rules, an anti-aliased
   signed-area scanline fill at device pixels; measured against a plain C version of the same algorithm.
3. The LeAnTeX back end (`Ideil/UI/TexMath.lean`): layout, the bounded cache by source and display with the ops
   at a size, display-list items to `ChromeOp`s (glyphs, rules, paths as keyed bitmaps), CSS colours,
   `IDEIL_MATH_ENGINE=lean|katex|auto`.
4. Drawing: `ChromeOp.bitmap` (a stored mask tinted at draw time, in op order at a sub-point origin), backend
   and C; the formulas of the editor and the preview as `Screen.formulas`, placed by `PxFrame.screen`; path
   bitmaps uploaded by the loop; the twenty KaTeX faces registered.
5. `prepareFrame` lays out the formulas on screen synchronously; the bitmap path keeps a formula's previous
   picture while the one for a new colour is on its way.
6. QA10-TR10-03: the TeX approximation's quadratic case.
7. Tests (stub: ops, cache, engines, recolouring, prepareFrame cost; the rasteriser; GUI: pixel comparison with
   KaTeX in WebKit at 1x and 2x on every path kind), timings, goldens re-baselined once.
8. Docs: decision file, FEATURES rows, architecture chapter, BUGS rows, PURITY/ledger rows, build manifest.
9. Gate; main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | | worktree set up; status file; dependency pinned |

## Resume notes

- `.lake/packages/leantex`, `manual/.lake/packages/leantex`, `proofs/.lake/packages/leantex`: clones of the local
  LeAnTeX checkout at `370b7f8` with `origin` set to the GitHub URL, build directories APFS-cloned from the
  LeAnTeX checkout (no network needed).
- Scratch: `/tmp/tx4-*` (bench package `/tmp/tx4-bench`).
