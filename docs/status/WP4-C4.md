# WP4-C4 status: split editor

Branch `worktree-agent-af73aba8b9396488a` (from `911a180`; main merged at `5e257ae` (W2) and
`acff9ae`). Decisions: `docs/decisions/WP4-C4-split.md`.

## Acceptance (2026-10-27, macOS, worktree, on the tree merged with main)

| Check | Tail |
|---|---|
| `lake build --wfail` | Build completed successfully |
| `lake exe ideil-test` | unit: 1071 passed, 0 failed (U2 tab-menu expectations gain the two C4 items) |
| `lake exe ideil-gui-test` | gui stub: 783 passed, 0 failed (C4 checks in `LeanTests/SplitEditor.lean`) |
| `lake exe ideil-engine-test` | engine-unit: 269 passed, 0 failed |
| `scripts/purity-check.sh` | purity-check: PASS |
| `home-leak-check.sh` ideil-test / ideil-gui-test / ideil-engine-test | nothing written under HOME (exit 0), all three |
| pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 182 tests … OK (incl. `85_split_editor`) |
| `scripts/gui-smoke.sh` | gui-smoke: PASS (… split_mouse_split, _tabmenu, _side, _focus_left, _border, _tabdrag, _moved, _closed_a, split_mouse) |
| `scripts/gui-regress.sh` | gui-regress: PASS |
| `scripts/bundle-app.sh --test` | bundle-app: OK dist/IDEIL.app |
| `scripts/mac-menu-check.sh` | mac-menu-check: PASS |

`tests/gui/split_mouse.txt` shots read: the split (left a/b/c, right blank tab, hint, G2); the
tab menu over b.lean; b.lean moved right; the border 10 cells left; the drag of a.lean with the
accent line on the right tab bar and `Move a.lean to the other group (release)`; a.lean moved;
the group closed on its last `×` (joined, c.lean).

## Real-input check (dist/IDEIL.app, `open -n`, IDEIL_CONFIG/RECENT/THEME/SESSION=off, files in /tmp)

- View > Split Editor Right: right group with `untitled-1.lean` (Plain Text, no engine), G2, hint.
- Border drag with the real pointer: 14 cells left, both groups redraw.
- Tab drag of b.lean from the unfocused left group into the right group's text: moved, focused
  (fixed during the check: the re-dispatched press now also starts the tab drag).
- Cmd-1: G1; Ctrl-\ (real Control): "already split" message; Cmd-\: not seen by the app with
  synthetic input (open issue in the decision file).
- Infoview follows the focused group: `b.lean:1:8` in the right group, `a.lean:2:9 Goals
  accomplished` after clicking the left group; a preview tab focused hides it.
- Markdown `View > Open Preview to the Side` from notes.md in the left group: the preview opens in
  the right group, rendered; the inactive preview draws without the cursor-row highlight.
