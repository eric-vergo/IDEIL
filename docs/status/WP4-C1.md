# WP4-C1 status: per-type language handling

Branch `worktree-agent-a1b9da7676b0c9723` (from `182a8d2`). Design and deviations:
`docs/decisions/WP4-C1-languages.md`.

## Acceptance

| Check | Result |
|---|---|
| `lake build --wfail` | Build completed successfully |
| `lake exe ideil-test` | unit: 1071 passed, 0 failed |
| `lake exe ideil-gui-test` | gui stub: 553 passed, 0 failed (incl. `LeanTests/PerTypeLanguages.lean`) |
| `lake exe ideil-engine-test` | engine-unit: 269 passed, 0 failed |
| `scripts/purity-check.sh` | purity-check: PASS |
| `home-leak-check.sh` ideil-test / ideil-gui-test / ideil-engine-test | nothing written under HOME (exit 0), all three |
| pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 177 tests … OK (incl. `79_language_modes`). A first run, made while the GUI scripts ran in parallel, had one failure (output not kept); the rerun was clean. |
| `scripts/gui-smoke.sh` | gui-smoke: PASS (… `lang_mouse_pick.png`, `lang_mouse.png`) |
| `scripts/gui-regress.sh` | gui-regress: PASS |
| `scripts/bundle-app.sh --test` | bundle-app: OK dist/IDEIL.app |

Shots (read with the Read tool): `lang_mouse_pick.png` shows the language pick under the bar with
`Markdown  current` after a click on the status bar's `{} Markdown`; `lang_mouse.png` shows the
file re-highlighted as TOML, status `{} TOML`, message `Language: TOML`, OUTLINE `(no symbols)`.

## Real-input check (dist/IDEIL.app)

`open -n dist/IDEIL.app --env IDEIL_CONFIG=off --env IDEIL_RECENT=off --env IDEIL_THEME=off --env
IDEIL_SESSION=off --args /tmp/rok4/README.md`, pid pinned (`IDEIL_PID`), `scripts/mac-drive.sh`:

- `README.md`: Markdown highlighting (headings, links, bold, code spans, the ```` ```lean ```` block
  Lean-lexed), OUTLINE lists the headings, status `engine: – | kernel: – | check: –  …  {} Markdown`,
  `pgrep -P <pid>`: no child (no `ideil-engine`). Tree: `lean-toolchain`, `LICENSE`, dotfiles dim;
  `.md/.toml/.json/.lean` rows not.
- Tree click on `lakefile.toml`: TOML highlighting (tables keyword, keys property, strings, booleans,
  comments), OUTLINE the tables, status `{} TOML`, `engine: –`, still no child process.
- Second instance (`--args /tmp/rok4/lakefile.toml`): View > `Change Language Mode…` opens the pick
  (`TOML current`); a click on `JSON` re-highlights as JSON (`{} JSON`, `Language: JSON`); a click on
  the status bar's `{} JSON` opens the pick again (`JSON current`).
- Every instance started here was closed with `kill`; nothing under `~/Documents` was opened and
  `~/.config/ideil/` was not touched. See the decision file's open issues for the first instance's
  unexplained exit and a stopped Finder AppleScript query.
