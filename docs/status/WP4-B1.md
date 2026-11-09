# WP4-B1 status: blueprint build + serve + cancel, panel button row, Blueprint menu

Branch `wt-b1` (worktree `/Users/eric/Github/IDEIL-wt-b1`, from `claude/ideil-research-scope-az6yia` at
b7a844c). Decision file: `docs/decisions/WP4-B1-blueprint-build.md`.

## Acceptance (2026-11-09, on the branch tip merged with `claude/ideil-research-scope-az6yia`)

| Check | Result |
|---|---|
| `lake build --wfail` | ACC_BUILD |
| `lake exe ideil-test` | ACC_UNIT |
| `lake exe ideil-gui-test` | ACC_GUI |
| `lake exe ideil-engine-test` | ACC_ENGINE |
| `bash scripts/purity-check.sh` | ACC_PURITY |
| `bash scripts/home-leak-check.sh` ×3 | ACC_HOME |
| pty (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | ACC_PTY |
| `bash scripts/gui-smoke.sh` | ACC_SMOKE |
| `bash scripts/gui-regress.sh` | ACC_REGRESS |
| `bash scripts/bundle-app.sh --test` | ACC_BUNDLE |
| `bash scripts/mac-menu-check.sh` | ACC_MENU |

Mouse-only proof: `tests/gui/blueprint_build_mouse.txt` (gui-smoke r12 on the fake toolchain of
`tests/fixtures/blueprint/mkproj.sh`): Blueprint ▸ Build → `[Build: vbp build: running …]` with the
`[Cancel]` row (shot `blueprint_build_running.png`), the click on `[Cancel]` → `cancelled` / `exit 130`
(`…_cancelled.png`), Blueprint ▸ Build and Serve → `▤ blueprint :8123` in the status bar
(`…_serving.png`), Blueprint ▸ Open in Browser → the URL reaches `IDEIL_OPEN_URL` (gui-smoke reads
`opened.txt`), Blueprint ▸ Open in Web View → the web window on the served URL (`…_web.png`; the trace shows
`nav`/`fail` for `http://127.0.0.1:8123/`, nothing listens in the fake), View ▸ Close Web View, the status
item click → Blueprint: Open → `blueprint built: …/_out/site/html-multi` (`…_open.png`), Blueprint ▸ Stop
Server (`…_stopped.png`), View ▸ Cancel Build with nothing running; after `quit` no tagged fake server is
left (gui-smoke `pgrep`). Cells pinned by `LeanTests/B1Blueprint.lean` (`cancelCell` = (30, 29),
`statusCell` = (22, 39) at 140×40).

## Real input (dist/IDEIL.app on the Rokicki copy `/tmp/rok4`)

REAL_INPUT

## Notes

* The Blueprint menu holds Build, Build and Serve, Stop Server | Open, Open in Web View, Open in Browser;
  `Work Queue`, `Sorry Tracker`, `Scratchpad` are left for B5/B6 (`U3Menus` pins the bar list
  `IDEIL, File, Edit, View, Go, Blueprint, Window`; `scripts/mac-menu-check.sh` wants `Apple, IDEIL, File,
  Edit, View, Go, Blueprint, Window`).
* The status glyph is `▤` (the GUI font shows `📘` as `?` and it is 2 cells wide); see the decision file.
* `IDEIL_ENGINE=off` builds no engine bridge, hence no build hooks: the pty test runs the embedded engine
  on the fake project (its fake `lake setup-file` fails: a project warning, no search path).
* Hot spots touched (one block each, marked `-- round 4 B1`): `State.lean` (Cmd, EngineUpdate, State, the
  structures before `EngineUpdate`), `Commands.lean`, `Run.lean`, `Update.lean` (`.tick`), `App.lean`
  (`Hooks`, `runCmd`, `openUrl`), `IdeilGui/Menu.lean`, `IdeilGui/Loop.lean` (`shapeAt`),
  `scripts/gui-smoke.sh` (r12), `scripts/mac-menu-check.sh`. `docs/PURITY.md` unchanged (no C, no new
  runtime-IO hits: `Workspace.blueprint?` uses `Ideil.Rt.IO`).

## For B2 (reader tab)

* `State.blueprint : BlueprintState {detected outDir url? serving building lastExit? outExists pendingOpen}`
  is the mirror; `outDir` is `<root>/_out/site/html-multi` as a string, `outExists` says `index.html` is
  there (refreshed on detection, when a blueprint run ends and when the serve URL appears).
* Replace the two `blueprint built: <outDir>` messages in `Ideil/UI/RunBlueprint.lean` (`openBlueprint`,
  `firePending`) with the reader tab; `pendingOpen.tab` is set when `Blueprint: Open` had to build first
  and `firePending` runs on the tick once `!building && (lastExit?.isSome || outExists)`. Add `page?` to
  `BlueprintState` there. F5 rebuild: emit `Cmd.blueprint .build` (`RunBlueprint.startBuild`).
* The web window: `Cmd.io (.webOpen url "Blueprint")` (`RunBlueprint.openServed s true`); `RunWeb.jumpHook`
  is still B3's stub.

## Open items for QA-2

OPEN_ITEMS
