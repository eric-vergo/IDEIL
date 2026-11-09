# WP4-B4 status: Mathlib docs lookup

Done (worktree branch `wt-b4`, on `b7a844c` = `claude/ideil-research-scope-az6yia`; main did not move
during the package). Decision file: `docs/decisions/WP4-B4-docs-lookup.md`. Entry points: Go ▸ Open
Documentation, Cmd-Shift-D (GUI), palette `Go: Open Documentation`, the text context menu's `Open
Documentation` over an identifier; GUI → B3's web window titled `Documentation`, terminal → the
browser (`Cmd.openUrl`); a project-local name → `No hosted docs for <name> (project-local)`.

## Acceptance (tails, on the merged tree)

| Check | Result |
|---|---|
| `lake build --wfail` | TBD |
| `lake exe ideil-test` | TBD |
| `lake exe ideil-gui-test` | TBD |
| `lake exe ideil-engine-test` | TBD |
| `bash scripts/purity-check.sh` | TBD |
| `bash scripts/home-leak-check.sh` ×3 | TBD |
| pty (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | TBD |
| `bash scripts/gui-smoke.sh` | TBD |
| `bash scripts/gui-regress.sh` | TBD |
| `bash scripts/bundle-app.sh --test` | TBD |
| `bash scripts/mac-menu-check.sh` | TBD |

## Real input

TBD

## Notes

TBD
