# WP6-F3 status: fixes for the test-infrastructure, style and review findings (round 6)

Branch `wt-f3` (worktree `/Users/eric/Github/IDEIL-wt-f3`), cut from main `cd8a64c`; main merged at
`2502f77` (B5j's splits, before any state/bridge edit) and at `d18c977` (C2a, C2d-A, C2d-B). Opus,
no subagent. Rows `QA9-301` … `QA9-315` in `docs/qa/BUGS.md`, one commit per row (three rows got a
follow-up commit after the load runs). Forks: verso-blueprint and verso, branch
`feat/vendor-web-assets` in each, merged into `sbs`, pushed to `origin` only.

## Rows

| Row | Outcome | Test |
|---|---|---|
| QA9-301 check badge after a tab switch | **fixed**: not the badge; the embedded engine started the next file's import while the previous one still imported, and Lean's process-global initializer flag, cleared by the finishing import, failed the new one (`enableInitializersExecution must be run before …`), so the file had an error and no check ran. `startRun` now starts a run only after the previous run's header (its import) was processed (`State.lastImport`). Reproduced deterministically first (3 of 6 rounds, every run) | `Engine` `QA9-301 a tab switch during an import …`; scenario `FA_QA6-A06…` under load |
| QA9-302 stuck-worker watchdog under load | **fixed**: CPU time instead of a share of a core (below; `docs/decisions/WP6-F3-stuck-rule.md`); the lane waits for the runaway `#eval` before the update and measures the new worker once idle | `Engine` `QA9-302 …` (2), the lane `tests/engine/watchdog.sh` 2, `test_crash.py` stuck test |
| QA9-303 big paste, B8 viewer jump, lights-check | **fixed**: paste limit on the app's own CPU time (0.63 s quiet, 0.65 s loaded; wall 106 s under 72 busy processes for the same work); B8's fake viewer jumps / closes when the test says so, and the start wait is 30 s; lights-check polls each attribute on the window found by its role and sets an attribute again until it holds | the three tests, under load (below) |
| QA9-304 `diagRev`, the hello's pid | **fixed**: `diagRev` and the protocol's `rev` removed; the pid is *used*: `Conn.pid` (the child's until `hello`, then the reported one) for the label, the watchdog and the scratch cap, which sampled a wrapper's process before | `Engine` `QA9-304 …` (a `sh` wrapper without `exec`) |
| QA9-305 `Req.restart` | **removed** (wiring it would keep the old imports' memory, the reason the supervised restart replaces the worker) | protocol round trips (two names fewer) |
| QA9-306 unknown-identifier code action | **not offered**: it needs the watchdog's module index, which no in-process engine has; the manual's "Engines and Toolchains" has a table of what each engine provides | `Engine` `QA9-306 …` |
| QA9-307 `EngineMain.usage`, long literals | **fixed**: `--watch`, `--then`, `--export`, `--serve` listed; 8 lines wrapped with string gaps (texts evaluated unchanged); the four files enforced | engine lane misc `usage names …` (8) |
| QA9-308 `findNode`, `statusReport` | **fixed**: `findNode dir name` (and the `Cmd`); `checkWith` on one fingerprint (measured 11 ms, 19 files, on Rokicki) | `B9Fresh` `QA9-308 …`, B7 / B8 checks |
| QA9-309 `fontPt` | **removed** | build |
| QA9-310 `localHeaders` | **fixed**: beside the including header, then beside the source | `tests/build/local_headers.sh` (qa stage `local-headers`; it failed on the old text with the decoy) |
| QA9-311 second module docstring | **fixed**; the `module-doc` rule now reports one | `style-check --selftest` fixture `module-doc-second` |
| QA9-312 historical names | **decision** `docs/decisions/WP6-F3-names.md`: the archive renamed `ideil_gui_extra_a`; test files and libraries left, topic names recommended for new files, the rename's cost measured | build, purity |
| QA9-313 blueprint pages offline | **fixed in the forks** (`docs/decisions/WP6-F3-offline-sites.md`; verso touched too, the CDN `marked` is verso's) | fork browser test; `t1b_web_noper` (svg, no remote resource); Playwright proof |
| QA9-314 `v6_pages` step 41 | **cause found and fixed**: the real-pointer explanation holds. After a scripted `move`, the next frame put the hover back at the backend's last real pointer point (`movedTo <|> known <|> hoverPt`); background instances never get real events, hence 0 of 12. `Backend.setPointerPt` makes the scripted point the known one | `V6Pages` `QA9-314 …` (2; the first failed before the fix) |
| QA9-315 stale doc-check inputs | **fixed**: stale `.olean`s (Lake's recorded source hash ≠ the file's) are named and fail like missing ones, in every mode | `ideil-doc-check --selftest` |

## The stuck-worker rule, before and after (QA9-302)

Before: idle, nothing in flight, **≥ 80 % of a core in each of two consecutive polls**, 5 s after the
update. After: idle, nothing in flight, **≥ 2000 ms of worker CPU time over two or more consecutive
polls**, each poll using ≥ 5 % of its wall time (an idle worker uses ~0), 5 s after the update.

| `ideil-engine --watch`, poll 1 s | worker CPU while stuck | before | after |
|---|---|---|---|
| quiet (load 14) | ≈ 100 % of a core | replaced at 5.3 s | 5.7 s |
| 72 busy processes on 24 cores (load 22) | ≈ 30 % | **never** (20 s) | **7.0 s** |
| false positives, quiet and saturated, after real work and a Mathlib import (30–41 s idle) | 10–20 ms in 30 s | none | none |

## Under load (three copies at once, as X3 did)

Three APFS copies of this tree (`/tmp/f3-c1..3`), each running the pty suite, the engine suite and
`ideil-engine-test` at once (load 25–55, with the fork builds and suites also running), plus
lights-check under the GUI lock during the run.

| run | QA9-301 (`Engine` check; scenario `FA_QA6-A06`) | QA9-302 (unit; engine watchdog lane; pty stuck test) | QA9-303 (big paste; B8; lights-check) |
|---|---|---|---|
| 1st (after `e40603d`) | 3 × pass; 3 × pass | 3 × pass; lane **failed first in 2 copies** (the update came before the `#eval` ran; the new worker's replay counted as "not idle") → `96f321f`; 3 × pass | 3 × pass; **B8 failed in 3 copies** (the fake viewer not started within 10 s, first seconds of the run) → `49fb925`; lights-check 1 of 3 failed (a set during a full-screen transition dropped) → `8eaa48d`, then 3 of 3 pass |
| 2nd (with those fixes) | 3 × pass; 3 × pass | 3 × pass; lane 3 × pass; pty stuck test **failed in 2 copies** (deleted before the loop ran, and the 12 s limit too short for the CPU rule at a starved share) → `27cd427` (wait for `L9`, limit + 10 s) | big paste 3 × pass (0.57 / 0.54 / 0.56 s CPU, 0.72–0.87 s wall); B8 3 × pass |
| 3rd (`test_crash.py` in the three copies at once + 48 busy processes) | — | stuck test 3 × pass (replaced 4.4–5.5 s after the delete) | `test_supervised_runaway_eval_stopped_by_restart` (1 s of CPU in a fixed 2 s, failed 3 ×) → `1da0be4`, then 3 × pass |

Quiet / 72-process checks of the same tests: big paste 0.63 / 0.65 s CPU; B8 8 of 8; stuck pty test
3 of 3 under 72 processes (6.5–6.8 s); lights-check 2 of 2.

## Fork track (QA9-313)

* verso-blueprint: `feat/vendor-web-assets` `25a1113b` + `62ff2137`, `sbs` `01221494` (was `9624b32a`).
  `lake build`, `lake test` exit 0; `validate-test-blueprints.sh`: panel regression OK, browser
  **6 failed / 93 passed / 95 skipped**; baseline 6 / 92 / 94, the same six failures; the +1 passed and
  +1 skipped are the new offline test (Chromium, and its skipped other-browser case).
* verso: `feat/vendor-web-assets` `69f90db7`, `sbs` `af43fa3d` (was `bcdd9406`). `lake build` exit 0 (840 jobs); `lake test` 765 passed / 1 failed: `VersoTests.Interactive` `parse_errors_good_prefix` (an extra parse-error range), which passed twice when run alone (`test_single.sh`), an LSP timing test that the manual-genre change cannot reach; round 5 measured 766 / 0. The test run modified five tracked fixture files (toolchain pins, test-project manifests); restored with `git checkout`.
* Test projects `/tmp/rok5`, `/tmp/noper5`: on the new pins, rebuilt (Noperthedron: build 305 s, site
  46 s; Rokicki: build 9 s, site 245 s, on the clones; the originals the same way, site swapped in).
* Offline proof (Playwright, network refused): 0 remote requests on 6 Noperthedron and 5 Rokicki
  pages, graphs drawn (69, 58 nodes); the old site: `marked` + `d3` requested, no graph in 30 s.

## Check names

Main's lists plus these additions: `QA9-301` (1), `QA9-302` (2), `QA9-304` (1), `QA9-306` (1),
`QA9-308` (1), `QA9-314` (2) and the engine lane's `usage names …` (8); changed: `stuck: idle, hot
twice, 5 s after an update` → `stuck: idle, 2 s of CPU over two polls, 5 s after an update`; removed:
`Req round trip: …Req.restart`, `ReqMsg round trip: …Req.restart` (the request is gone).
`R6B5aHit` digests: identical (gui-test PASS against `tests/b5/hit-digests.txt`); no golden changed.

## Acceptance

`bash scripts/accept.sh` on `1da0be4` (main `e5563c0` merged; main unchanged since), logs
`.lake/accept/20261112-015914/`:

| check | result | seconds | dumps | summary |
|---|---|---:|---:|---|
| build | PASS | 43 | 0 | every target |
| qa | PASS | 309 | 0 | QA PASS (full): unit, gui-test, gui-test-home ok(retried) (their timing checks under load), every other stage ok incl. `local-headers`, `style`, `doc-check`, `api` |
| pty | PASS | 205 | 0 | 225 tests OK |
| engine | PASS | 308 | 0 | 309 passed, 0 failed |
| docs-bundle | PASS | 263 | 0 | docs-build PASS (347 pages) |
| gui-smoke | PASS | 249 | 0 | PASS (t1b `noper` with the svg and no-remote checks) |
| gui-regress | PASS | 112 | 0 | golden PASS |
| mac-free | PASS | 245 | 0 | MAC SMOKE PASS |
| bundle-test | PASS | 48 | 0 | document, argv, worker PASS |
| menu-check | PASS | 15 | 0 | PASS |
| mac-locked | PASS | 13 | 0 | MAC SMOKE PASS (lights-check) |
| idle-cpu | PASS | 25 | 0 | 20 ms CPU in 10 s idle |
| crashdump | PASS | 5 | 0 | 0 new dumps |

```
accept: wall 516 s; GUI lock held 104 s, waited 0 s for it; IDEIL_TEST_JOBS=8
ACCEPT PASS (13 checks)
```

## Left / noticed

* Load flakes not in the brief, seen in the first three-copy run and not changed (each passed
  alone): `test_b1…test_build_cancel_serve_open_stop` (the app's first screen not within 10 s,
  first test of a shard, 3 copies), `test_project…test_build_error_in_other_file` (embedded and
  external, 2 copies), the engine lane `fx:sorryterm` once. One more, the Ctrl-R runaway test, was
  the same kind of rule as QA9-302's and is fixed (`1da0be4`).
* `VersoBlueprint/Widget.lean` (the editor infoview widget) and verso's blog template still load
  libraries from jsDelivr; not blueprint pages.
* The round-6 memory note names the old pins (verso `bcdd9406`, verso-blueprint `9624b32a`).
* Real-input foreground run of `v6_pages` after the QA9-314 fix: not run (the stub test reproduces
  the cause deterministically).
