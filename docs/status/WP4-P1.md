# WP4-P1 status: quick pick mouse + mouse-script infrastructure

Done (worktree branch `worktree-agent-aae6e80eea3acd7d5`). Decision file:
`docs/decisions/WP4-P1-pick-mouse.md`.

## Acceptance (2026-10-27, on this branch)

- `lake build --wfail`: Build completed successfully (278 jobs)
- `lake exe ideil-test`: unit: 1071 passed, 0 failed
- `lake exe ideil-gui-test`: gui stub: 462 passed, 0 failed (409 before; +53 P1 checks in `LeanTests/QuickPickMouse.lean`)
- `lake exe ideil-engine-test`: engine-unit: 269 passed, 0 failed
- `bash scripts/purity-check.sh`: purity-check: PASS
- `home-leak-check.sh` ideil-test / ideil-gui-test / ideil-engine-test: nothing written under HOME (exit 0)
- pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`): Ran 175 tests … OK (incl. new `78_quickpick_mouse`)
- `bash scripts/gui-smoke.sh`: PASS (qa_smoke + `quickpick_mouse.txt`, 5 more shots: quick open, palette
  after the wheel, Light+ applied, Dark+ back, `menu` step); shots read: the palette scrolled so that
  `Preferences: Color Theme…` is on row 9, then Light+ applied by the mouse
- lint: a temporary `tests/gui/zz_lintprobe_mouse.txt` with `key F1` →
  `gui-smoke: FAIL (tests/gui/zz_lintprobe_mouse.txt is mouse-only but has: 2:key F1)`, exit 1;
  clean tree exit 0
- `bash scripts/gui-regress.sh`: gui-regress: PASS
- `bash scripts/bundle-app.sh --test`: bundle-app: OK

## Real-input check

`dist/IDEIL.app` (from `bundle-app.sh --test`) copied to `/tmp/ideil-p1/IDEIL.app`, with
`/tmp/ideil-p1/ok.lean` (a copy of `tests/fixtures/ok.lean`); `open -n --env IDEIL_CONFIG=off
--env IDEIL_RECENT=off --env IDEIL_THEME=off --env IDEIL_SESSION=off --env IDEIL_RECOVERY=off`,
`IDEIL_PID=89295`, geometry 140×40. `mac-drive.sh rightclick` on cell (70,0) (the bar box) → bar
menu; `click` on cell (72,1) `Command Palette…` → palette open (shot `/tmp/ideil-p1/real_palette.png`,
read: palette anchored in the bar, `File: Save` selected, `Select All` on row 11); `click` on cell
(70,11) → palette closed, whole buffer selected, status `Ln 8, Col 16` (shot
`/tmp/ideil-p1/real_selectall.png`, read). App killed afterwards; no permission prompt appeared.
