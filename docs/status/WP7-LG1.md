# WP7-LG1 status: the tuned logo (gold gradient turnstile, larger and thicker mark)

Branch `wt-lg1` (worktree `../IDEIL-wt-lg1`), cut from `701e1033`. Model: Opus.
Spec: the task brief (no PLAN-7 block); the owner's values in the main checkout's untracked
`logo_values.txt`, tuned in the logo-tuner page.

## Plan

1. `scripts/mac-icon.py`: the `ideil` variant gets the turnstile gradient with its own angle (198),
   extent 512, stroke 77; the settings as importable plain data.
2. Comparison against a throw-away re-implementation of the tuner's SVG drawing (`/tmp/lg1-...`).
3. Regenerate `mac/IDEiL.icns`, `mac/logo.png`; a drift check (`mac-icon.py --check`, a `qa.sh` stage).
4. Goldens: re-baseline `v3_0_empty` (the mark) in one commit; changed pixels inside the mark's rectangle.
5. Evidence `docs/qa/round8/logo/`: contact sheet old/new at 16..1024 on light and dark; Welcome before
   and after; contrast along the outline.
6. Docs: MAC-APP, the decision file `docs/decisions/WP7-LG1-logo.md`, this file.
7. Gate: build + tests, own checks, `qa.sh --quick`; merge main; rebuild.

## State

- Done: script `mac-icon.py` (tuned `ideil`, `IDEIL_BACKGROUND` / `IDEIL_TURNSTILE`, `--check`, `--sizes`);
  regenerated `mac/IDEiL.icns`, `mac/logo.png`, `icon-sync` qa stage (`897d0fec`); golden `v3_0_empty`
  re-baselined in one commit (`b87f3d12`; golden.sh then 9/9 at 0 px); evidence in `docs/qa/round8/logo/`,
  decision `docs/decisions/WP7-LG1-logo.md`, MAC-APP, PURITY + NonLean chapter.
- Comparison with the tuner (1024 px, inside the tile, outline excluded): 1 level vs Chromium's render of the
  tuner's SVG and vs a Python re-implementation; outline max 45 / 22.
- Contrast: weakest 2.6 : 1 (render) / 2.5 : 1 (analytic) at the top of the stem; before 4.6 / 4.5.
- Drift check: `--check` FAILs with the new script on the old files, PASSes after regenerating.
- Next: `qa.sh --quick` (gate slot), merge main, rebuild, own checks.
