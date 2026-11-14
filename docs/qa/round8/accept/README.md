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

The end-of-round acceptance (both builds, on a quiet machine) is CL2's and is reported in
`docs/NIGHT-REPORT-7.md`.
