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
- Goldens (`bash tests/gui/golden.sh`, hidden): `m2_golden_doc` 0 px, `m2_golden_preview` 0 px, `pane_math` 4 px of
  1,255,548 (the same 1 to 4 px the non-math goldens show at the status bar's neighbourhood; the full-size shots of
  `pane_math` and `m2_golden_doc` equal an earlier run on the old pin in every row above the status bar).
- Smoke flows `m1_math`, `math_store`, `math_masks`, `math_scrolled`, `m2_math`: pass.
