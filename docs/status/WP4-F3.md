# WP4-F3 status: fix pass for QA-3 of round 4

Done (solo, main checkout, branch `claude/ideil-research-scope-az6yia`; fixes + tests `fbdaaa2`,
docs in the following commit). Decision file: `docs/decisions/WP4-F3-fixes.md`. Rows:
`docs/qa/BUGS.md` "Round 4: QA pass 3 (QA7-3)", all 11 updated.

## Rows

| Row | Result |
|---|---|
| QA7-301 (P3) | fixed: `EditorDoc.isUntitled` (the Close Tab placeholder has no directory): the workspace rule leaves it writable after Open Folder |
| QA7-302 (P3) | fixed: context menus taller than their box scroll (`ContextMenu.scroll`; `▲ N more` / `▼ N more` rows, Up/Down past the edge, Home/End, the wheel, a press on the indicators); every item kept |
| QA7-303 (P3) | fixed (decision): with the command bar hidden the status bar's right-press menu gains `Menu ▸`, opening the `≡` two-level tree above the bar; unchanged with the bar |
| QA7-304 (P3) | fixed: `.input` prompts get accept rows — `[Search]`, `[Replace]` ×2, `[Rename]`, `[Commit]`, `[Save]` (`State.withInputRow`); Go to Line's row was clickable (pinned) |
| QA7-305 (P3) | fixed (decision): `[Save]` on the Close Tab dialog closes the tab once saved (`EditorDoc.closeAfterSave`, `State.closeAfterSaved` on the shell's save answer; Esc / Cancel / Revert drop it) |
| QA7-306 (P3) | fixed: the placeholder's breadcrumb is the bare `untitled.lean` (`isUntitled` in `Chrome.breadcrumbParts`) |
| QA7-307 (P3) | fixed: `State.panelTooSmallMsg` says 13 rows when the command bar takes one (the 12-rows-under-the-bar threshold is unchanged) |
| QA7-308 (P3) | fixed (decision): the scratchpad's refusal on a non-Lean tab is the hint `… open a writable .lean tab first`; the split placeholder is Lean 4 |
| QA7-309 (P3) | fixed: Quick Fix… answers `No code actions (engine off)` / `(no engine for this tab)` at once |
| QA7-310 (P3) | not reproduced: the prompt starts at the root (folder and file arguments, menu and palette routes, pty harness); the cwd is only reached with no root and a non-text tab, or the placeholder (now untitled for `pickStartDir`); pinned |
| QA7-311 (P3) | fixed (decision): `Supervised.evalScratch` polls the worker's RSS every 500 ms and replaces it when it grew by more than `IDEIL_SCRATCH_RSS_MB` (8192; `off`) over its RSS at the start, row `✗ scratch evaluation stopped: the worker exceeded N MB of growth (RSS M MB) and was restarted`; follow-up done: the split's other group has its own scrollbar (`ScrollPane.editor2`) |

Tests: `LeanTests/PlaceholderMenuRegressions.lean` (lib `F3R4Tests`, run by `ideil-gui-test`, 7 parts, 86 checks incl.
the script pins), `scratchRssCapTests` in `LeanTests/Engine.lean` (9), `tests/pty/test_f3r4.py` (4,
real SGR mouse input), `tests/gui/input_picks_mouse.txt` (gui-smoke r21). M3's "120×12 clip" and
"80×24 status menu" checks updated to the new behaviour; the three E3 Alt-Enter unit checks set an
engine label (QA7-309 answers at once on the default `engine: off`). No C change; `docs/PURITY.md`
unchanged (the RSS sampling is the watchdog's `Supervised.sample` through `Rt.IO.run`).
Docs: `docs/MAC-APP.md` (scratch cap), `docs/status/WP4-B6.md`, `docs/decisions/WP4-B6-scratchpad.md`,
`WP4-M1` (deviation 3 superseded), `WP4-M2-mouse-targets` (deviation 5 done), `WP4-M3` (open items).

## Acceptance

On `fbdaaa2` (the fix commit; the docs commit changes no code):

| Check | Tail |
|---|---|
| `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash scripts/qa.sh` | `QA PASS (full, 452s): build=ok unit-build=ok unit=ok gui-test-build=ok gui-test=ok gui-test-home=ok purity=ok engine-unit-build=ok engine-unit=ok abbrev-sync=ok pty=ok` |
| `lake build --wfail` | `Build completed successfully (368 jobs)` |
| `lake build --wfail ideil-test ideil-gui-test ideil-engine-test` | ok (436 / 439 jobs) |
| `lake exe ideil-test` | `unit: 1073 passed, 0 failed` |
| `lake exe ideil-gui-test` | `gui stub: 1703 passed, 0 failed` (+86 F-3 checks) |
| `lake exe ideil-engine-test` | `engine-unit: 298 passed, 0 failed` (+9 QA7-311 checks) |
| `bash scripts/purity-check.sh` | `purity-check: PASS` |
| `home-leak-check.sh` ideil-test / ideil-gui-test / ideil-engine-test | `nothing written under HOME by …` (exit 0) ×3 |
| `bash tests/engine/run.sh` | `engine tests: 289 passed, 0 failed` (the shell suite; the engine-unit binary above holds the new checks) |
| pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`, in qa.sh) | `Ran 202 tests in 418.778s` / `OK (skipped=3)` (incl. `test_f3r4` ×4) |
| `bash scripts/gui-smoke.sh` | `gui-smoke: PASS` (incl. r21 `input_picks_mouse.txt`: 4 shots) |
| `bash scripts/gui-regress.sh` | `idle-cpu: ideil-gui used 20 ms of CPU in 10 s idle (0 %)`, `gui-regress: PASS` |
| `bash scripts/bundle-app.sh --test` | `document: PASS`, `argv: PASS`, `worker: PASS`, `bundle-app: OK …/dist/IDEIL.app` (not installed) |
| `bash scripts/mac-menu-check.sh` | **blocked**: macOS Automation not granted (QA-3: `timeout 8 osascript … System Events` exit 124) |

## Real re-checks

- QA7-311 on `/tmp/ideil-preflight-mathlib` (TUI pty harness, 120×40, `IDEIL_ENGINE=supervised`,
  `IDEIL_SCRATCH_RSS_MB=2048`, `IDEIL_CONFIG=/tmp/f3/config`): `supervised ✓` 2.6 s after launch
  (cached), worker 27114 idle at 815 MB; `#eval (List.range 100000000000).length` Enter → 0.8 s later
  the row `✗ scratch evaluation stopped: the worker exceeded 2048 MB of growth (RSS 3532 MB) and was
  restarted` and the message `worker restarted (a scratch evaluation exceeded 2048 MB of growth)`;
  the sampler's own 0.5 s poll saw 820 MB then the worker gone; new worker 27153 at 813 MB,
  `supervised ✓`, `#eval 1+1` → `✓ 2`; Ctrl-Q exit, no `ideil-engine` left. The overshoot above the
  cap is one poll of allocation (≈ 2.5 GB/s here); with the default 8192 MB cap the peak is ≈ 10 GB
  instead of QA's 44 GB.
- QA7-301 / 302 / 303 / 305 / 310 in the terminal through `tests/pty/test_f3r4.py` (real SGR presses
  on `≡`, the menu rows, the `▲`/`▼` rows by wheel, the status bar's right press at 80×24, the
  dialog's `[Save]`): all four pass in 13 s.
- QA7-304 in the GUI through `tests/gui/input_picks_mouse.txt` (`gui-drive.sh`, chrome on, embedded
  engine): `input_picks_rename.png` shows `> theorem` with the row `[Rename]        theorem` under the
  title; the press closes the prompt; `input_picks_search.png` / `_searched.png` the `[Search]` row and
  `Nothing to search for`.
- QA7-310 could not be reproduced (folder and file arguments, `≡ ▸ File ▸ Open Folder…` and the
  palette, cwd = this repository): the prompt read `> /tmp/f3/ws/` every time.
- macOS Automation: `timeout 8 osascript … System Events` not retried (QA-3 saw exit 124 twice);
  `mac-menu-check.sh` blocked, no real-pointer GUI check.
- `~/.config/ideil/` untouched (all runs with `IDEIL_CONFIG=/tmp/f3/config` or the harness
  defaults). Leftover processes: none.
