# WP6-R status: final regression, round report and installation (round 6)

Branch `wt-r` (worktree `/Users/eric/Github/IDEIL-wt-r`), cut from main `7c1e432a` (F-6's last commit). Model:
Opus; one Sonnet subagent (read-only) collected the numbers of the status files for the report. Machine: M2 Ultra,
display 2560 × 1440 at 1×, phone hotspot. Written as the work goes (the overseer's instruction after the
restart): each section is committed when it is done.

## Timeline

- 2026-11-12 08:28 start; acceptance pass 1, gates, fork suites, the first part of the journey.
- ≈ 09:00 a network drop cut the agent off; ≈ 09:14 the owner restarted the machine himself ("something
  wasn't stable"). `/tmp` was wiped (test projects, fork copies, journey captures). The worktree, its
  `.lake/accept/20261112-082859` logs and `dist/` survived. Results below that were measured before the
  restart are marked **(before the restart)**; their raw logs under `/tmp` are gone, the numbers are as they
  were read from them at the time.
- 09:17 resumed: test projects recreated (below), then the rest of step 1.

## Step 1a: acceptance pass 1 (`bash scripts/accept.sh --force`, worktree `7c1e432a`, 08:28:59, before the restart)

Logs: `.lake/accept/20261112-082859/`.

| check | result | seconds | dumps | summary |
|---|---|---|---|---|
| build | PASS | 82 | 0 | Build completed successfully (574 jobs). Build completed successfully (816 jobs). |
| qa | PASS | 284 | 0 | QA PASS (full, 284s): every stage ok (unit 1073/0, gui stub 3052/0, engine-unit 354/0; purity, brand, style, doc-check, layer, api, feature-coverage, theme-sync, home-guard-selftest …); pty and docs run as their own rows |
| pty | PASS | 188 | 0 | Ran 241 tests in 188.261s OK |
| engine | PASS | 366 | 0 | engine tests: 309 passed, 0 failed (`feat:refs` retried alone: its first run failed `features.refs@19:8 [embedded]` under load, passed alone) |
| docs-bundle | PASS | 334 | 0 | docs-build: PASS (362 pages, 107M) bundle-app: OK |
| gui-smoke | PASS | 326 | 0 | gui-smoke: PASS |
| gui-regress | PASS | 202 | 0 | golden: PASS gui-regress: PASS |
| mac-free | PASS | 201 | 0 | MAC SMOKE PASS |
| bundle-test | PASS | 36 | 0 | document: PASS argv: PASS worker: PASS |
| menu-check | PASS | 11 | 0 | mac-menu-check: PASS |
| mac-locked | PASS | 14 | 0 | MAC SMOKE PASS |
| idle-cpu | PASS | 51 | 0 | 10 ms of CPU in 10 s idle, editor (0 %); 10 ms, web tab in front (0 %) |
| crashdump | PASS | 5 | 0 | 0 new crash dumps from this checkout (0 from elsewhere; 13 before) |
| home-guard | PASS | 1 | 0 | home-guard: PASS (no change to 602 paths: ~/.config/ideil and ~/Library/*/*ideil* under /Users/eric) |

`accept: wall 576 s; GUI lock held 113 s, waited 0 s for it; IDEIL_TEST_JOBS=8` — `ACCEPT PASS (14 checks)`.

## Step 1b: gates one by one (worktree `7c1e432a`, before the restart)

| gate | result |
|---|---|
| `lake build --wfail` (default targets; then `ideil-test ideil-gui-test ideil-engine-test ideil-gui ideil-engine ideil ideil-doc-check`) | Build completed successfully (574 jobs), (807 jobs); 0 warnings; `linter.missingDocs` on in both libraries (`lakefile.lean` lines 189, 236) |
| `scripts/style-check.sh --enforce` | 0 violations in 0 of 713 files; PASS (every Lean file enforced: `scripts/style-enforced.txt` covers them) |
| `lake exe ideil-doc-check --enforce` | 0 undocumented in 361 modules, 0 not built or stale; PASS (9 s) |
| `scripts/api-coverage.sh --strict` | 279 modules, 7,215 public declarations (3,989 declaration blocks), 12 layer pages; allow-list empty; PASS (5 s) |
| `scripts/layer-check.sh` | 279 modules in 12 layers, 787 imports between them, 0 exceptions, UI core of 190 modules; PASS |
| `scripts/purity-check.sh` | PASS (ledger, self-tests, `manual/Manual/NonLean.lean` matches the ledger) |
| `scripts/brand-check.sh` | PASS (2,488 tracked files) |
| `scripts/feature-coverage.sh` | PASS: 717 rows, 679 covered, 0 none, 38 n.a., 0 pending |
| `scripts/docs-build.sh` | PASS (362 pages, 80M; fresh fingerprint); docs-coverage: FEATURES 717/717, `IDEIL_*` 91/91, modules 279/279; 0 warnings |
| generators `--check` | `scripts/docs-reference.sh --check` (Key and Command References) current; `purity-doc.py chapter --check` (Non-Lean Surface) current; `gen-theme-vscode.py --check` OK (1.146.0 snapshot) |

## Step 1c: forks (`sbs` heads verso `ea2e2ab3`, subverso `7202fb62`, verso-blueprint `01221494`; before the restart)

APFS copies under `/tmp/r6-forks/` (the clones in `~/Github` were only read; `.DS_Store` files deleted in the copy's
`static-web`). Nothing pushed anywhere.

| repo | check | result | baseline |
|---|---|---|---|
| verso | `lake build` | Build completed successfully (842 jobs) | 840 jobs (F-3) |
| verso | `lake test` | **770 passed, 0 failed, 0 errors**; interactive 17 / 17 (5 min 42 s for build + test) | 770 / 0 (F-5) |
| subverso | `lake build` (v4.29.0-rc7) | Build completed successfully (55 jobs) | 55 |
| subverso | `lake exe subverso-tests` (full) | fails at the first demo build, as in round 5: dyld refuses the Lean 4.8.0 `subverso-extract-mod` ("__DATA_CONST segment missing SG_READ_ONLY flag", exit 134) | same (round 5 R) |
| subverso | the harness without the demo sections (copy only) | induction / cases alts OK, async auxiliary names OK, **Declaration sources OK** | same |
| verso-blueprint | `lake build`; `scripts/lean-low-priority lake test` | 1,109 jobs; exit 0 | exit 0 |
| verso-blueprint | `generate-test-blueprints.sh` + `validate-test-blueprints.sh` | browser **6 failed, 93 passed, 95 skipped** — the same six (slides static shell, 2 graph layout, docstring markdown, proof-uses panel, grouped uses alignment) | 6 / 93 / 95 (F-3) |

## Step 1d: test projects recreated after the restart (09:20–)

Offline-friendly recipe of `docs/PLAN-6.md` "Test projects" (package checkouts from the Rokicki checkout's
`.lake/packages`, read and APFS-cloned only; forks from the local clones; oleans from `~/.cache/mathlib`), each
network step under a byte guard on `en1`.

| step | received | time | result |
|---|---|---|---|
| `/tmp/rok5`: `git clone --reference … -b lean-4.35` | (in the next row's total) | | `f160ed7` |
| `/tmp/rok5`: `lake update VersoBlueprint verso subverso` (after `git checkout -f origin/sbs` in the three `--no-checkout` fork clones: Lake refused them as "local changes") | 2,661 KiB | 122 s | manifest: mathlib `56a00585`, VersoBlueprint `01221494`, verso `ea2e2ab3`, subverso `7202fb62`; `cache get`: No files to download |
| `/tmp/rok5`: `lake build` | 150 KiB | 18 s | 9,056 jobs |
| `/tmp/noper5`: `git clone` + `git submodule update --init --recursive` | 387 KiB + 18,098 KiB | | `3071cda` |
| `/tmp/ideil-preflight-mathlib`: `lake update` + `lake build` | 543 KiB + 13 KiB | 22 s | 128 jobs |
| `/tmp/noper5`: packages = APFS clone of `/tmp/rok5`'s; `lake update VersoBlueprint verso subverso` | 198 KiB | 28 s | same fork pins |
| `/tmp/noper5`: `lake build`; `lake exe vbp build --output _out/site --reproducible` | 280 KiB; 66 KiB | 101 s; 75 s | 6,149 jobs; site exit 0 |
| `/tmp/rok5`: `lake exe vbp build --output _out/site --reproducible` | 19,598 KiB (the counter is the whole interface's: other traffic of the machine included; the build log shows no download) | 196 s | site exit 0 |

Local-only edits as in PLAN-6: the three fork `require`s in place of upstream VersoBlueprint; `(sideBySide := true)` and
the sidebar links in `BlueprintMain.lean` / `Main.lean`; `{blueprint_work_queue}` before `{blueprint_graph}`.
In all about 42 MiB received (18 MiB of it Noperthedron's submodules).

## Step 1e: the sites built from the forks, and the manual: offline and links (`docs/qa/round7/tools/qa3_site.mjs`)

| site | pages | offline (every non-local request refused) | link crawl |
|---|---|---|---|
| Rokicki (`/tmp/rok5/_out/site`) | 25 | 25 / 25 loaded, 1,307 requests, **0 remote**, 0 errors | 2,202 links, **0 broken anchors**; browser sample 1,473 hrefs, 0 broken |
| Noperthedron (`/tmp/noper5/_out/site`) | 16 | 16 / 16, 832 requests, **0 remote**, 0 errors | 2,400 links, **0 broken anchors**; browser sample 1,705 hrefs, 0 broken |
| the manual (`manual/_out/html-multi`, the bundled copy) | 362 | 362 / 362, 10,873 requests, **0 remote**, 0 errors (242 s) | 84,238 links (79,891 internal), **0 broken anchors**; browser sample 8,499 hrefs, 0 broken |

Each crawl's static parse names one "broken file", `find/index.html -> ${x[`: a template literal inside Verso's
search page script, not a link (the false positive F-5 noted); the browser samples find nothing broken.

## Step 1f: acceptance pass 2 (`bash scripts/accept.sh --force`, worktree `34012656` = `7c1e432a` + this status file, 09:31, after the restart)

Logs: `.lake/accept/20261112-093129/`.

| check | result | seconds | dumps | summary |
|---|---|---|---|---|
| build | PASS | 1 | 0 | Build completed successfully (574 jobs). Build completed successfully (816 jobs). (nothing to rebuild) |
| qa | PASS | 158 | 0 | QA PASS (full, 158s): every stage ok (unit 1073/0, gui stub 3052/0, engine-unit 354/0, …) |
| pty | PASS | 142 | 0 | Ran 241 tests in 142.634s OK (skipped=3) |
| engine | PASS | 189 | 0 | engine tests: 309 passed, 0 failed (nothing retried) |
| docs-bundle | PASS | 45 | 0 | docs-build: fresh (fingerprint unchanged since pass 1's build) PASS (362 pages, 80M); bundle-app: OK |
| gui-smoke | PASS | 193 | 0 | gui-smoke: PASS |
| gui-regress | PASS | 54 | 0 | golden: PASS gui-regress: PASS |
| mac-free | PASS | 99 | 0 | MAC SMOKE PASS |
| bundle-test | PASS | 35 | 0 | document: PASS argv: PASS worker: PASS |
| menu-check | PASS | 11 | 0 | mac-menu-check: PASS |
| mac-locked | PASS | 14 | 0 | MAC SMOKE PASS |
| idle-cpu | PASS | 51 | 0 | 70 ms of CPU in 10 s idle, editor (0 %); 60 ms, web tab in front (0 %) |
| crashdump | PASS | 5 | 0 | 0 new crash dumps from this checkout (0 from elsewhere; 20 before) |
| home-guard | PASS | 1 | 0 | home-guard: PASS (no change to 602 paths: ~/.config/ideil and ~/Library/*/*ideil* under /Users/eric) |

`accept: wall 321 s; GUI lock held 112 s, waited 0 s for it; IDEIL_TEST_JOBS=8` — `ACCEPT PASS (14 checks)`.

Crash dumps: the 7 between the passes ("13 before" → "20 before", `~/Library/Application Support/Code/Crashpad/completed`,
08:39–08:41, 16–98 KB each, 1.8 MB in all) are from R's fork suites, which ran in this VS Code terminal without
`scripts/crashpad_off.py` (subverso's refused 4.8.0 demo binary, verso's test runner). Listed for the overseer; not
deleted. Memory during the runs: `memory_pressure` 96–97 % free, 0 pages in the compressor.
