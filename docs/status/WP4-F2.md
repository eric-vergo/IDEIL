# WP4-F2 status: fix pass for QA-2 of round 4

Done (solo, main checkout, branch `claude/ideil-research-scope-az6yia`; fixes + tests `6d3a0cf`, the
scratch restart's shutdown guard + PURITY rows `ab07cc9`, docs in the following commit). Decision file: `docs/decisions/WP4-F2-fixes.md`. Rows:
`docs/qa/BUGS.md` "Round 4: QA pass 2 (QA7-2)", all 8 updated.

## Rows

| Row | Result |
|---|---|
| QA7-201 (P2) | fixed: `Blueprint.respellUnder` in `readSite` (manifest paths under the root's real path respelled under the root); `App.sameOpenFile` (one tab per file across `/tmp` / `/private/tmp` spellings) |
| QA7-202 (P2) | fixed: `Supervised.evalScratch` replaces the worker when the answer is the timeout row (or none): `… (a runaway #eval?); the worker was restarted`, note `worker restarted (a scratch evaluation did not stop)`; the embedded engine keeps B6's documented behaviour |
| QA7-203 (P3) | fixed: a blueprint run's Problems entries are only files that exist under the root (the replayed `src/VersoBlueprint/Data.lean` lint warnings were the entries, 2 per build / 4 per serve); `parseOutputFor` drops progress lines |
| QA7-204 (P3) | fixed: `BlueprintPage.webView` from `State.isGui`; the terminal's row is `[Rebuild]  [Open in Browser]` |
| QA7-205 (P3) | fixed: `Panel.draw reserveRight` + `Panel.fitHint` (whole / `…` / dropped under 8 cells) before ` [⟳] ⤢ ×` |
| QA7-206 (P3) | not reproduced: the brackets are in the span; a real SGR press on the `[` (0-based col 65) and the `]` both start the server; QA's col 64 was the gap. Pinned by tests |
| QA7-207 (P3) | fixed: an untitled tab's breadcrumb is its bare name (`Chrome.breadcrumbParts`) |
| QA7-208 (P3) | fixed: `Html.isAtomTag` separates form controls (`View Full Graph`) |

Tests: `LeanTests/SameFileRegressions.lean` (lib `F2R4Tests`, run by `ideil-gui-test`, 30 checks),
`scratchRunawayTests` in `LeanTests/Engine.lean` (6), `tests/pty/test_f2r4.py` (2), scenario 88
updated (`expect_not Open in Web View`). Ledger: `docs/PURITY.md` rows for `Ideil/UI/App.lean`
(1 → 2: `IO.FS.realPath`) and `Ideil/Project/Blueprint.lean` (new, 1). No C change.
`docs/MAC-APP.md` (scratch timeout line), `docs/status/WP4-B6.md`, `docs/decisions/WP4-B6-scratchpad.md`
(F-2 supersedes the supervised wording).

## Acceptance

On `ab07cc9` (second full run; the first run on `6d3a0cf` was identical except `purity=FAIL(1)`: the two
new `IO.FS.realPath` sites were not on the ledger yet):

| Check | Tail |
|---|---|
| `bash scripts/qa.sh` | `QA PASS (full, 434s): build=ok unit-build=ok unit=ok gui-test-build=ok gui-test=ok gui-test-home=ok purity=ok engine-unit-build=ok engine-unit=ok abbrev-sync=ok pty=ok` |
| `lake build --wfail` | `Build completed successfully (368 jobs)` |
| `lake build --wfail ideil-test ideil-gui-test ideil-engine-test` | ok (257 / 434 / 356 jobs) |
| `lake exe ideil-test` | `unit: 1073 passed, 0 failed` |
| `lake exe ideil-gui-test` | `gui stub: 1617 passed, 0 failed` (+30 F-2 checks) |
| `lake exe ideil-engine-test` | `engine-unit: 289 passed, 0 failed` (+6 QA7-202 checks) |
| `bash scripts/purity-check.sh` | `purity-check: PASS` |
| `home-leak-check.sh` ideil-test / ideil-gui-test / ideil-engine-test | `nothing written under HOME by …` (exit 0) ×3 |
| `bash tests/engine/run.sh` | `engine tests: 289 passed, 0 failed` |
| pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`, in qa.sh) | `Ran 198 tests in 405.740s` / `OK (skipped=3)` (incl. `test_f2r4` ×2 and scenario 88) |
| `bash scripts/gui-smoke.sh` | `gui-smoke: PASS` |
| `bash scripts/gui-regress.sh` | `idle-cpu: … 20 ms of CPU in 10 s idle (0 %)`, `gui-regress: PASS` |
| `bash scripts/bundle-app.sh --test` | `document: PASS`, `argv: PASS`, `worker: PASS`, `bundle-app: OK …/dist/IDEIL.app` |
| `bash scripts/mac-menu-check.sh` | **blocked**: `timeout 8 osascript … System Events` exit 124 (Automation not granted) |

## Real re-checks (TUI pty harness `tests/harness`, 120 × 40, `IDEIL_CONFIG=/tmp/f2/config IDEIL_RECENT=off IDEIL_THEME=off IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off IDEIL_CHROME=on`)

- QA7-201 on `/tmp/rok4` (external engine, 4.34.1): `Blueprint: Open` → Chapter 3 (click) → SGR press on
  `Lean: Function.EventuallyPeriodic` → tab `BinaryExpansion.lean`, breadcrumbs
  `RokickiConstant › BinaryExpansion.lean`, `Ln 50, Col 1`; Ctrl-P `BinaryExpansion` (the row tagged
  `open`) Enter → the tab bar still `Welcome ×  Blueprint ×  BinaryExpansion.lean ×`; Ctrl-Q exit 0,
  no `lean --server` left.
- QA7-204 / 206 on `/tmp/rok4`: the contents row reads `[Rebuild]  [Open in Browser]`; before the fix
  (same session type) a press on the `[` of `[Open in Browser]` (SGR `\e[<0;66;7M`) and on its `]`
  both started the server (`Building and serving the blueprint …`, `▤ blueprint :8000`), stopped by
  Ctrl-Q with nothing left (`pgrep vbp|http.server` empty).
- QA7-202 on `/tmp/ideil-preflight-mathlib` (supervised): worker pid 85449 at 834 MB idle;
  `#eval (List.range 100000000000).length` → 22.9 GB RSS at 4 s → at 10 s the row
  `✗ scratch evaluation did not finish in 10000 ms (a runaway #eval?); the worker was restarted`,
  message `worker restarted (a scratch evaluation did not stop)`, worker pid 85725 at 832 MB,
  status `supervised ✓`; `#eval 1+1` → `✓ 2` without Ctrl-R; Ctrl-Q exit 0, no `ideil-engine` left.
- QA7-205 in the same session (120 cols): header `[Scratchpad]  (Enter runs, Up/Down history,… ⤢ ×`.
- macOS Automation: `timeout 8 osascript … System Events` still times out (exit 124) →
  `mac-menu-check.sh` blocked, no GUI real-input check (the GUI paths are covered by the stub frames
  at 100 / 140 cols and `gui-smoke`).
- Side effect repaired: a hand-run `lake exe vbp build` in `/tmp/rok4` with the 4.35.0 `lake` on PATH
  started rebuilding Verso with the wrong toolchain; `~/.elan/bin/lake exe vbp build --verbose`
  (4.34.1) rebuilt it and the site (1:14, exit 0). `~/.config/ideil/` untouched. No leftover pids.
