# WP4-W1 status: Welcome tab, Open Folder / File / Recent, workspace switch

Branch `worktree-agent-a4bcd873c0ba8e35d` (merged `claude/ideil-research-scope-az6yia` with C3 at
182a8d2 on the way; conflicts were append spots, both sides kept). Decision file:
`docs/decisions/WP4-W1-welcome-workspace.md`.

## Acceptance (2026-10-27, on the merged tree)

| check | tail |
|---|---|
| `lake build --wfail` | Build completed successfully (288 jobs). |
| `lake exe ideil-test` | unit: 1071 passed, 0 failed |
| `lake exe ideil-gui-test` | gui stub: 555 passed, 0 failed (W1Welcome: 50 checks, U3Menus File pin) |
| `lake exe ideil-engine-test` | engine-unit: 269 passed, 0 failed |
| `scripts/purity-check.sh` | purity-check: PASS (`c/ideil_gui_open.m` 36 lines, `c/ideil_gui_cocoa.m` 82) |
| `scripts/home-leak-check.sh` ×3 | nothing written under HOME (ideil-test, ideil-gui-test, ideil-engine-test) |
| pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 177 tests in 371.666s, OK (incl. `80_welcome_tui`, updated `QA1-14`, `QA2-02`) |
| `scripts/gui-smoke.sh` | gui-smoke: PASS (incl. the 7 `welcome_mouse_*.png` shots) |
| `scripts/gui-regress.sh` | gui-regress: PASS |
| `scripts/bundle-app.sh --test` | document: PASS, argv: PASS, worker: PASS, bundle-app: OK |
| `scripts/mac-menu-check.sh` | menus, frontmost, sidebar, save, quit: PASS; mac-menu-check: PASS |

Mouse-only proof: `tests/gui/welcome_mouse.txt` (Welcome rows, hand, New File, `menu View
Welcome`, Open Folder… → path prompt `..` / `proj/` / `[Open this folder]`, tree file row, tree
root right press → `Open as Workspace`, `menu File Close Folder`, the recent project's `×`),
shots read: the folder opened (tree `proj`, bar `Welcome — proj`), the tree menu with
`Open as Workspace`, Close Folder (Recent projects lists proj), × (gone).

## Real-input checks (scripts/mac-drive.sh, pid pinned, shots read)

1. `open -n --env IDEIL_CONFIG=off --env IDEIL_RECENT=off --env IDEIL_THEME=off --env
   IDEIL_SESSION=off dist/IDEIL.app` (pid 28019): the window shows the Welcome tab, no
   prelaunch alert, empty sidebar (Finder-style cwd `/`: no root).
2. `File > Open Folder…` (real menu bar) → the real NSOpenPanel ("Open a folder as the IDEIL
   workspace", starting at `/`); Cmd-Shift-G `/tmp/rok4` Enter, Open: the panel closes, the window
   repaints, tree `rok4` with git marks (`⑂ main`, `M` on lakefile.toml / lake-manifest.json /
   lean-toolchain, `?` on untracked), bar box `Welcome — rok4`, message `Workspace: rok4`,
   Recent projects `rok4 /private/tmp/rok4 ×`. The Cmd-Shift-G typed in the panel did not reach
   the editor (no command ran, the title stayed).
3. `File > Open Recent…`: the pick lists `/private/tmp/rok4  project ×`. Esc, `IDEIL > Quit IDEIL`.
4. `open -n … -a dist/IDEIL.app /tmp/rok4` (pid 28604): opens with root `rok4` (tree, git), the
   Welcome tab (a temp folder is not recorded as a recent project, by design). Quit.
5. TUI `ideil` with no arguments in `/tmp/rok4` (120×30, pexpect): the Welcome page with the
   `rok4` tree (git marks) beside it, status `Welcome [read-only]`.

`~/.config/ideil/` untouched (no `projects` file; `config` / `recent` dates from before the run).
Nothing under `~/Documents` was opened by a GUI run; no privacy prompt appeared. All processes
started were quit (the IDEIL already running before, pid 22396, was left alone).

## Not done / open

See the decision file's "Open issues" (file pick with no root, empty sidebar without a root).
Finder drag of a folder onto the Dock icon was not exercised (the `public.folder` type and
`open -a … /tmp/rok4` cover the same `application:openFiles:` path).
