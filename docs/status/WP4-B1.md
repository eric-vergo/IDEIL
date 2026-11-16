# WP4-B1 status: blueprint build + serve + cancel, panel button row, Blueprint menu

Branch `wt-b1` (worktree `/Users/eric/Github/IDEIL-wt-b1`, from `claude/ideil-research-scope-az6yia` at
b7a844c). Decision file: `docs/decisions/WP4-B1-blueprint-build.md`.

## Acceptance (2026-11-09, on the branch tip merged with `claude/ideil-research-scope-az6yia`)

| Check | Result |
|---|---|
| `lake build --wfail` | Build completed successfully (330 jobs). |
| `lake exe ideil-test` | unit: 1074 passed, 0 failed (+3 B1 parsing checks) |
| `lake exe ideil-gui-test` | gui stub: 954 passed, 0 failed (B1Blueprint: 60 checks; U3Menus bar list updated) |
| `lake exe ideil-engine-test` | engine-unit: 269 passed, 0 failed |
| `bash scripts/purity-check.sh` | purity-check: PASS (no new C, no new runtime-IO hits) |
| `bash scripts/home-leak-check.sh` ×3 | nothing written under HOME by ideil-test, ideil-gui-test, ideil-engine-test (exit 0 ×3) |
| pty (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 187 tests in 373.3 s, OK (skipped=3; incl. `test_b1.py`: 2 tests) |
| `bash scripts/gui-smoke.sh` | gui-smoke: PASS (r12 `blueprint_build_mouse.txt`: 6 shots, `opened.txt` has the served URL, the web trace shows `nav`/`fail` for it, no tagged fake server left after quit) |
| `bash scripts/gui-regress.sh` | gui-regress: PASS (idle-cpu 20 ms in 10 s, 0 %) |
| `bash scripts/bundle-app.sh --test` | document: PASS, argv: PASS, worker: PASS, bundle-app: OK |
| `bash scripts/mac-menu-check.sh` | **blocked**: macOS Automation/Accessibility is not yet granted on the new machine: every `osascript` call to System Events hangs or fails (`Connection is invalid (-609)`, `AppleEvent timed out (-1712)`), so the run printed `sidebar: FAIL`, `cannot activate pid`. Deferred to QA-2 (the `Blueprint` menu is pinned by `U3Menus` and the bundle launched fine in `bundle-app --test`). |

Mouse-only proof: `tests/gui/blueprint_build_mouse.txt` (gui-smoke r12 on the fake toolchain of
`tests/fixtures/blueprint/mkproj.sh`): Blueprint ▸ Build → `[Build: vbp build: running …]` with the
`[Cancel]` row (shot `blueprint_build_running.png`), the click on `[Cancel]` → `cancelled` / `exit 130`
(`…_cancelled.png`), Blueprint ▸ Build and Serve → `▤ blueprint :8123` in the status bar
(`…_serving.png`), Blueprint ▸ Open in Browser → the URL reaches `IDEIL_OPEN_URL` (gui-smoke reads
`opened.txt`), Blueprint ▸ Open in Web View → the web window on the served URL (`…_web.png`; the trace shows
`nav`/`fail` for `http://127.0.0.1:8123/`, nothing listens in the fake), View ▸ Close Web View, the status
item click → Blueprint: Open → `blueprint built: …/_out/site/html-multi` (`…_open.png`), Blueprint ▸ Stop
Server (`…_stopped.png`), View ▸ Cancel Build with nothing running; after `quit` no tagged fake server is
left (gui-smoke `pgrep`). Cells pinned by `LeanTests/BlueprintBuild.lean` (`cancelCell` = (30, 29),
`statusCell` = (22, 39) at 140×40).

## Real input (dist/IDEIL.app on the Rokicki copy `/tmp/rok4`)

**Blocked: macOS Automation permission pending on the new machine (deferred to QA-2).** Prepared and
not run: `/tmp/rok4` is a full copy of `/Users/eric/Github/Rokicki-s-Constant` (GitHub HEAD 77a964d,
`lean-toolchain` left at `leanprover/lean4:v4.34.1`, which is installed in elan, so no bump was needed;
`lake exe cache get` in the copy completed, 8907 cached files), `dist/IDEIL.app` built from this branch
(`bundle-app.sh --test` OK). The app opened on `/tmp/rok4` (pid 41999) but `mac-drive.sh activate` / `menu`
could not reach System Events, and `screencapture -l` of its window failed too; the instance was quit.
QA-2 steps once Automation is granted: `open -n --env IDEIL_CONFIG=/tmp/b1/config --env IDEIL_RECENT=off
--env IDEIL_THEME=off --env IDEIL_SESSION=off --env IDEIL_BUILD_TRACE=1 -a "$PWD/dist/IDEIL.app" /tmp/rok4`,
pin `IDEIL_PID`, the status bar should show `▤ blueprint`; `mac-drive.sh menu Blueprint Build` (first build
compiles Verso: minutes; the Build tab header reads `vbp build: running N s`, then `exit 0 in N s`: record
it), a second Build cancelled mid-way with View ▸ Cancel Build (`cancelled`, `exit 130`, `pgrep -f vbp`
empty), Blueprint ▸ Build and Serve (`▤ blueprint :<port>`), Open in Web View (the site with math and the
graph), Stop Server (`pgrep -f http.server` / python empty), quit (no `lake`/`vbp`/python left). The fake-
toolchain paths were exercised instead (`test_b1.py`, gui-smoke r12 with shots read: `[Cancel]` row,
`cancelled`, `serving :8123`, the web window attempt, `blueprint built: …`, stopped).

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

* The real-input check above (first-build timing on `/tmp/rok4`, cancel mid-build, serve, stop, web view
  of the real site) and `mac-menu-check.sh` (expects `Apple, IDEIL, File, Edit, View, Go, Blueprint,
  Window`).
* Display contention: two agents' GUI checks shared the display and System Events during this run (B4's
  `mac-menu-check` / `IDEIL.app` were up); `mac-drive.sh pid` picks the newest IDEIL process, so a check
  whose own app has quit can drive another agent's app. Run `mac-menu-check.sh` alone.
* `Run.cancel` fork race: fixed with SIGSTOP before listing descendants (9/9 traced cancels clean); one
  untagged `sleep 60` of unknown parent appeared once before the fix. `IDEIL_BUILD_TRACE=1` logs what a
  cancel found if it recurs.
* Plain (TUI) bar at 120 columns with a long check label drops ` | blueprint`; the commands stay in the
  palette.
* `Blueprint: Open` only reports `blueprint built: <outDir>` until B2.
