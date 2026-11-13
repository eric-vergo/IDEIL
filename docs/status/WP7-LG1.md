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

- Worktree set up.
