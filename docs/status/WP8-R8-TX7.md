# R8-TX7: LeAnTeX pin 856cb93b -> 0b90627a

Worktree `/Users/eric/Github/IDEIL-wt-r8-tx7`, branch `wt-r8-tx7`, from main `424976d6`. Scratch `/tmp/R8-TX7-*`.

## What was done

- The pin moved in `lakefile.lean`, `lake-manifest.json`, `manual/lake-manifest.json` and
  `proofs/lake-manifest.json` (`rev` and `inputRev`) to `0b90627a2a2d8f4660dcfcbc0a3ced93ba161191`; `docs/HANDOFF.md` names `0b90627a`.
- The three LeAnTeX folders are at the new revision (fetched from the local object store of the
  LeAnTeX checkout, nothing from the network; the manual and proofs folders are APFS clones of the root one).
- One adaptation: the new `LeAnTeX.Item.image` constructor (a document's picture) has an arm in
  `Laid.at` of `Ideil/UI/TexMath.lean` that draws nothing; a formula never produces one.
- The build with `--wfail` and `ideil-test`, `ideil-gui-test`, `ideil`, `ideil-gui` is clean.

## Math checks

- Stub units `AttrMath.run`, `MathCost.run`, `MathEdges.run`, `MathEdges.noDrops`, `PaneMath.run`,
  `TexBackend.run`, `R6M2Math.run`, `SubPoint.run`, `R6B2Helpers.run`: 388 passed, 0 failed.
- `bash tests/gui/math_parity.sh`: PASS, every band inside its tolerance (worst unmatched share 0.20 % of 1.5 %
  PathsOnly 2x, 2.08 % of 3 % Paths 2x, 4.84 % of 5 % PathsB 1x, 14.27 % of 18 % Unicode 2x).
- Goldens (`bash tests/gui/golden.sh`, hidden): PASS; `m2_golden_doc` 0 px, `m2_golden_preview` 0 px, `pane_math`
  4 px of 1,255,548 (inside the comparison's tolerance; the non-math shots show 0 to 1 px as well). The full-size
  `pane_math` and `m2_golden_doc` shots equal an earlier run on the old pin in every row except the status bar's
  (rows 1760 to 1783 of 1800), which is masked in the comparison.
- Smoke flows `m1_math`, `math_store`, `math_masks`, `math_scrolled`, `m2_math`: pass.

## Gate

`bash scripts/batch-gate.sh --id R8-TX7 --targets "ideil-test ideil-gui-test" --units <the stub units above> --test
"bash tests/gui/math_parity.sh" --manual`: `BATCH GATE PASS` (proofs and the full manual build ran and passed).

not run (qa.sh --quick stages): auto-blueprint crashdump dmg-build engine-unit engine-unit-build fuzz fuzz-build gui-<k> gui-timing provenance pty unit unit-timing

## The batch (seat O3)

- LeAnTeX `0b90627a` (pushed to its `main`): without TeX metric files `lake test` passes (the
  baselined documents with formulas are reported as not compared); `leantex-render` warns that
  `--tfm` needs `--document`.
- PILean `678c204` (pushed to its `main`): the package `pilean-leantex` in `leantex/` (LaTeX labels
  through LeAnTeX), text engines with an identity covered by the fingerprint, SVG path data with
  smooth curves.
- verso-blueprint: branch `feat/build-time-math` (head `61633124`, pushed to `origin`), pull
  request eric-vergo/verso-blueprint#4 into `v4.35.0`, unmerged; IDEiL's VersoBlueprint pin is
  unchanged.
- The lakefile's comment no longer calls LeAnTeX's repository private.
