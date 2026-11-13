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
| 0 | `793a2c95` | worktree set up; status file; LeAnTeX required by git at `370b7f8` (three manifests) |
| 1 | `1a237fe3` | path fill, CSS colours, `TexMath` (display list to ops), `ChromeOp.bitmap`, the mask store in C |
| 2 | (next) | `prepareTexGroup`, `Screen.formulas`, `PxFrame.formulaOps`, `fillMasks`, faces registered, `IDEIL_MATH_ENGINE`; the old picture kept on the bitmap path |
| 3 | (…) | IO shims fixed (a crash on the first frame), exact non-zero fill, snapped viewports, quarter-pixel TeX glyphs, `tests/gui/math_parity.sh` |
| 4 | (…) | `LeanTests/TexBackend.lean`; the approximation bounded (QA10-TR10-03); goldens re-baselined (own commit) |
| 5 | (…) | probe, m1 flow on the KaTeX engine, docs, ledgers, decision file, `math_parity` flow in `gui-regress.sh`, build manifest |

## Evidence

- `ideil-gui-test`: 4171 passed, 0 failed (TexBackend's checks among them).
- `tests/gui/math_parity.sh`: PASS (`docs/qa/round8/tx4-math-parity.txt`); planted fault (paths not drawn): FAIL on
  every fixture.
- Goldens (`gui-regress.sh --flow golden`): the nine non-math ones at 0 px; the two math ones re-baselined.
- Timings: `docs/decisions/WP7-TX4-lean-math.md` section 4.

## Gate

- Merged head (main `985659ae`, FX7 and TH5b/TH6/EN9 in): `lake build --wfail` of `Ideil`, `IdeilGui`, `ideil-gui`,
  `ideil-gui-product`, `ideil-gui-test`, `ideil-test`, `ideil-engine-test`, `ideil-engine`; `ideil-gui-test` 4211
  passed, 0 failed; `math_parity.sh` PASS; `qa.sh --quick`: `QA PASS (quick, 805s)`, retried alone and passed:
  `gui-test`, `gui-test-home` (time cap under load), `engine-unit` (B6 `evalScratch`). Load average 20 to 37.
- Not run (end batch): `scripts/accept.sh`, the full `gui-smoke.sh` and `gui-regress.sh` (run here: the golden flow,
  `math_parity`, and the smoke flows `m1_math`, `m2_math`, `m2_markdown`, `m2_verso`, `m2_error`, `markdown`).

## Resume notes

- `.lake/packages/leantex`, `manual/.lake/packages/leantex`, `proofs/.lake/packages/leantex`: clones of the local
  LeAnTeX checkout at `370b7f8` with `origin` set to the GitHub URL, build directories APFS-cloned from the
  LeAnTeX checkout (no network needed).
- Scratch: `/tmp/tx4-*` (bench package `/tmp/tx4-bench`).
