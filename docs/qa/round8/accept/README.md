# Round 7: the acceptance runs

`bash scripts/accept.sh` on main, run by an agent of its own while packages were still landing (the owner's
decisions 42 and 94: the full acceptance runs as a batch on main, not per package). Each check that failed was
run once more alone and classified; the classification and the fix package are below. The tables are the
script's own output; the paths in them name the run's scratch folders, which are gone.

| Run | Head | Result | Failed checks |
|---|---|---|---|
| [run 1](run1-table.txt) | `f5a895b5` | `ACCEPT FAIL (5 of 16 checks failed: qa engine docs-bundle th-provenance elan-default)` | `qa`: stub checks TH14 and TH15 (the recorded frame digests not re-recorded after the cursor line's outline became four edges) and U10a (a cursor-line edge at `default` under `Theme.gui`); `engine`: one stale check; `docs-bundle`: the documentation coverage (rows and chapters owed by the fix packages); `th-provenance`: the same digests; `elan-default`: through `qa` and `engine`. Fixed by FX-ACC (digests re-recorded, the edge's colour resolved, the checks brought up to date) and the documentation passes |
| [run 1b](run1b-table.txt) ([result](run1b-result.json)) | `94a73b00` | `ACCEPT FAIL (2 of 12 checks failed: bundle-test mac-locked)` | the bundle checks run 1 could not reach, with the documentation coverage off: `bundle-test` (the books flow still expected Open in Scratchpad's earlier focus and Enter, QA10-QABN-01) and `mac-locked` (its gui-smoke row: the `mailto` flow's fixture kept its script in the page's body, which the served pages' content policy no longer runs). Fixed by FX-BN (the fixture's script moved into its head; the flow gate now refuses a served page's body script) and FX-ACC (the books flow brought up to date). Passed: `product-static`, `provenance`, `verify-build`, `product-launch`, `menu-check`, `idle-cpu`, the crash-dump check and the home guard |

Since these runs `accept.sh` reports a check it cannot make as a `SKIPPED` row with its reason, and its last
line counts such rows as not passed (`ACCEPT FAIL (N of M checks not passed: F failed (…), S skipped (…))`);
`bash scripts/accept.sh --selftest` checks that on made-up rows.

| [run 2](run2-table.txt) ([result](run2-result.json)) | `b15e8c45` | `ACCEPT FAIL (2 of 24 checks not passed: 2 failed (gui-smoke mac-locked), 0 skipped)` | the final run, on a quiet machine, both builds. Both failures are one stale fixture: the GUI flow `ownsrc` (`tests/gui/d4_source.txt`, page `tests/fixtures/web/d4-source.html`) linked to `Ideil/Core/Buffer.lean` line 23, and a later change (an import line added at the top) moved `structure Pos` to line 24; `mac-locked` fails only through its `gui-smoke` row. Failed the same way in parallel, in `gui-smoke`'s own alone retry and in two alone runs of `accept.sh --only`. Fixed by CL2 (the flow computes the line from the copied file; the flow gate refuses a pinned line of IDEiL's own source, CL2-01); CL2's full hidden `gui-smoke` run on its branch then passed |

Since these runs `accept.sh` reports a check it cannot make as a `SKIPPED` row with its reason, and its last
line counts such rows as not passed (`ACCEPT FAIL (N of M checks not passed: F failed (…), S skipped (…))`);
`bash scripts/accept.sh --selftest` checks that on made-up rows.

## Run 2, the final run

`b15e8c45`, 2026-11-14 16:10 to 16:46 (wall 2,147 s; the GUI lock held 198 s, waited 0 s), `IDEIL_TEST_JOBS=8`, no
other agent running (the owner's VS Code and an installed IDEiL, untouched, beside it); load 1.74 at the start and
1.77 at the end, peaks of 15 from the acceptance's own parallel phase. 22 of the 24 checks passed, among them the
full `qa.sh` (603 s), the terminal suite, the engine suite (457 / 0), the manual and both bundles (514 pages), the
golden suite (watched), the trust rows, the product build's static check and locked launch, Verify This Build, the
`elan-default` row under a scratch default, the menu check, idle CPU (0 % for the editor and for a web tab in
front), the crash-dump check (0 new dumps) and the home guard (634 paths unchanged).

**Load-bound retries** (both passed alone; no other agent ran): the terminal test
`test_crash.CrashTest.test_supervised_deleted_runaway_eval_respawns` failed in its shard while five checks ran at
once (load 15) and passed on the suite's alone retry; in `gui-smoke`'s first attempt `scratchpad` and
`t1b_library` failed in parallel (92 flows on 8 workers took 485 s there against 91 s alone) and passed on
`gui-smoke`'s alone retry.

**What showed on the display**: the golden flow, watched, by the owner's toggle (16:10:30 to 16:15:04); under the
GUI lock, the locked tail (16:41:32 to 16:45:54: the test bundle's two launches, the product launch, the menu check,
the traffic lights and live resize, twice, idle CPU) and the alone run of `mac-locked` (16:51:08 to 16:57:10: the
traffic lights and live resize, twice). Everything else ran hidden or headless; no `mac-drive.sh`, `osascript`,
`open` of Finder or real input.

**Seen by the run, fixed by CL2**: after a switch to a project file with no worker yet the engine item showed the
left file's `supervised ✓` until the next engine poll (CL2-03; `LeanTests/EngineItemSwitch.lean`).

## Figures of record (quiet machine, `b15e8c45`)

Measured after the table above, hidden instances, each stretch with its load average. *Gate* rows fail the parity
check; *reported* rows are compared with VS Code's recorded figures (`docs/qa/round8/parity/VSCODE.md`) and do not
fail it.

| What | Result | Load (1 min) | Record |
|---|---|---|---|
| Parity, every part at display scale 1 (`scripts/parity.sh`) | `parity: PASS (9 failing rows checked, 33 reported, 0 not run)`: the gates M1 text x (0 pt), M2 notch, burst, precise, posted, monotone and trace, and M7 (goals 39.7 ms median against VS Code's 91) pass | 1.8–10.6 | [run2-parity-full.md](run2-parity-full.md) |
| Parity, the feel part at display scale 2 | `parity: PASS (8 failing rows checked, 14 reported, 16 not run)`; the other parts were not run at scale 2 | 1.8–4.0 | [run2-parity-s2.md](run2-parity-s2.md) |
| Reported rows that miss | M3 keys median 6.42 ms (scale 2: 5.87) against 5.3; woken input p95 12.62 ms (12.53) against 12, median 10.88 ms (10.03) against 5.3; M5 text 53 ms against 38 and elaboration 16.3 s against VS Code's recorded 7.8 s (PartialSums); M6 declarations, key work at the start p95 8.51 ms against 8 (8.44 in another run); M9 idle 2 % with the file checked against 1, 1.6 % (1.7) in an idle step; M10 goals 1.38 × and keys 1.6 × beside 24 burners against 1.2; M11 1.36 × on ZetaConj, a small file, right after M10's burners | as above | the two parity tables |
| Reported rows that pass | M1 rate 111–117 frames/s (scale 2: 104), one refresh apart 76–79 %; M2 rate 119.8 frames/s; M3 keys p95 8.64 ms against 10.9; M4 launch 283 ms against 800; M6 open 84.6 ms against 113, far jumps 2.2–4.2 ms; M8 memory 3,518 MB against 5,158; M12 0 re-elaborations of 4 switches, a switch 15 ms at most | as above | the two parity tables |
| Elaboration parity on the three large files (`scripts/elab-parity.sh --gate`, 5 runs) | `elab-parity: GATE PASS`: wall time against `lean` with the server's options 0.99 × (Wiener), 0.95 × (Erdos392), 0.86 × (ZetaAppendix); memory 1.00 × on all three; diagnostics the same. The 1.1 × target is met | 1.5–11.4 | [run2-elab-parity.log](run2-elab-parity.log) |
| The theme designer's budgets (`ThBudget.timing`, `ThFixes.shellTiming`) | every key and job answer within its budget at 1440 × 900 and 2560 × 1440: the slowest, Check `f` in a scene shown before, 3.26 ms median and 3.45 ms p95 against 4; `z` after `m` 1.94 / 1.99 ms; `s` to a new scene 2.56–2.72 / 2.67–3.24 ms | 2.4–2.8 | [run2-th-timing.log](run2-th-timing.log) |
| Two-folder rebuild of the shipped binaries (`tests/build/rebuild-compare.sh`) | `rebuild-compare: PASS (identical)`: the product GUI and terminal binaries, the engine, its launcher, its library and the blueprint generator | 2.1–4.9 | [run2-rebuild-compare.log](run2-rebuild-compare.log) |

The scale re-measure on PrimeNumberTheoremAnd that followed is `docs/qa/round8/PASS-SC1.md`. The round's report is
`docs/NIGHT-REPORT-7.md`.
