# WP4-W3 status: recently used commands in the command palette

Done (worktree branch `worktree-agent-a65d54e38d6839eed`, main merged up to `423e0d2` incl. W1).
Decision file: `docs/decisions/WP4-W3-palette-mru.md`.

## Acceptance (2026-10-27, on this branch after the W1 merge)

- `lake build --wfail`: Build completed successfully (312 jobs)
- `lake exe ideil-test`: unit: 1071 passed, 0 failed
- `lake exe ideil-gui-test`: gui stub: 637 passed, 0 failed (+30 W3 checks in `LeanTests/CommandMru.lean`)
- `lake exe ideil-engine-test`: engine-unit: 269 passed, 0 failed
- `bash scripts/purity-check.sh`: PASS
- `home-leak-check.sh` ideil-test / ideil-gui-test / ideil-engine-test: nothing written under HOME
- pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`): 179 tests; `78_quickpick_mouse` needed
  its wheel expectation updated (the palette run earlier in the scenario is now first, recently
  used: `Undo` instead of `Redo` on the first row after the wheel); re-run OK. New `82_palette_mru` OK.
- `bash scripts/gui-smoke.sh`: PASS (incl. `palette_mru_mouse.txt`, 4 shots; `palette_mru_recent.png`
  and `palette_mru_menu.png`, `palette_mru_cleared.png` read)
- `bash scripts/gui-regress.sh`: PASS
- `bash scripts/bundle-app.sh --test`: bundle-app: OK

## Real-input check

`dist/IDEIL.app` copied to `/tmp/w3/IDEIL.app`, `/tmp/w3/ok.lean`; `open -n -a … --env
IDEIL_CONFIG=/tmp/w3/config --env IDEIL_RECENT=off --env IDEIL_THEME=off --env IDEIL_SESSION=off --env
IDEIL_RECOVERY=off`. Cmd-Shift-P → `Redraw Screen` → Enter; menu bar File ▸ Save; View ▸ Toggle Sidebar
(`mac-drive.sh menu`). `/tmp/w3/commands` = `toggleSidebar save redraw`. Cmd-Q, relaunch with the same
env, Cmd-Shift-P: shot `/tmp/w3/relaunch_palette.png` (read) shows `View: Toggle Sidebar`, `File:
Save`, `Redraw Screen` first with `recently used ×`, then `Quit … other commands`. App killed; no
permission prompt; `~/.config/ideil/` unchanged (no `commands` file).

## Open

- In the TUI at 80 columns a recently used row whose keys are long (`Toggle Line Comment`) drops its
  whole detail (the existing "detail only when it fits" rule), so the `recently used` label is not
  shown on that row; the `×` still is.
