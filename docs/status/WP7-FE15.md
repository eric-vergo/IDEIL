# WP7-FE15 status: search box and pickers at scale

Branch `wt-fe15` (worktree `../IDEIL-wt-fe15`), cut from `e5c2be6d`; main merged twice (last at
`03224891`'s successor, with TX9). Model: Opus. Spec: `docs/PLAN-7.md` §3.1 FE15 (SCALE-PNT-7, -10,
-11), decision 34. Decision file: `docs/decisions/WP7-FE15-search-scale.md`. Evidence:
`docs/qa/round8/search/README.md`.

## What changed

- **Inputs take the text as typed** (decision 34): the quick pick's key path has no Unicode
  abbreviations in any mode (`State.quickPickKey`, `Ideil/UI/Update.lean`); `abbrevAt?`, `typed?`
  (pick and search) and the `.*` rewrite in `RunSearch.searchToggle` are gone. The editor is unchanged.
- **Go to File**: Enter while the workspace scan is running and nothing matches sets
  `QuickPickState.acceptOnScan`; the scan's answer (`State.scanArrived`, `Update.lean`) opens the
  top match (or leaves the picker open when nothing matches). Typing clears it.
- **Streamed Find in Files**: `Project.Search.searchFiles` takes `emit` (batches: the first after the
  first file with a hit, then every 10 ms; `fts` trace lines with `IDEIL_GUI_TRACE=1`); the job arm
  (`App/Jobs.lean`) hands them on through `Ideil.UI.streamed` (`App/Shell.lean`), read by
  `drainJobs` (`App/Loop.lean`) before finished jobs' answers; the first batch waits for a drawn frame
  (`pushStreamedShown`, at most 100 ms). `AppMsg.searchBatch`; `Search.addBatch` (open buffers'
  hits in place of disk hits, in order); the tab's count and the list while running (`Panel.lean`,
  `PxPanelList.lean`).
- **Cap** 20,000 (`Search.cap`, VS Code's `search.maxResults`), row `Results cut at 20,000: refine the
  query to see the rest` (`Search.cutText`). `PxPanelList.drows` groups in one pass (was quadratic).
- Tests: `LeanTests/SearchScale.lean` (in `ideil-gui-test`); QA6-304 (F3Fixes), QA6-310 (F3Fixes),
  QA9-104 (R6F1Fixes) updated to the new rule. Docs: guide (Search, Editing, Files), architecture
  (UiState's job example), FEATURES block, coverage rows, BUGS QA10-FE1501..1504.

## Acceptance (on `/tmp/pnt7-fe15`)

| Check | Result |
|---|---|
| `\chapter` finds 10 hits in 1 file | 10 (truth 10 in 1 file) |
| `^theorem\s` reports 3,954 hits in 195 files, not 2,000 | 3,954 (truth 3,954 / 195) |
| first `simp` hit drawn before a tenth of the files | 5 of 5 runs: drawn ≈ 26 ms after found, at 17 of 281 files; a tenth (29) at ≈ 49 ms (load 35-40) |
| Go to File, query and Enter in one frame, 10 runs of 10 | 100 of 100 opened |
| other queries of `search.txt` unchanged | all equal the truth (riemannZeta 1,341, zeta 3,606, ζ 729, simp 9,636, ‖·‖ 6, term 389, zeta regex 265, `\$[^$]+\$` 6,808) |
| tests failing on the parent | 40 checks of `SearchScale` fail on the parent (inputs, Go to File) |

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | `689772c4` | worktree, status file |
| 1 | `1a1b09ff` | tests for inputs as typed and Go to File (40 fail on the parent) |
| 2 | `b5e5d735` | inputs as typed (decision 34); Go to File's Enter waits for the scan |
| 3 | `f3c1c93f` | streamed Find in Files, cap 20,000, cut row, one-pass list grouping |
| 4 | `946f345a`…`c1b1f7c8` | guide, architecture, FEATURES, API pages, decision, BUGS, evidence |
| 5 | merge of main `09c5a012` | clean merge; generated files unchanged |
| 6 | `03224891` | first batch waits for a drawn frame; first-hit evidence |
| 7 | merge of main (TX9) | ledger conflicts (lakefile, Gui.lean, BUGS) kept both sides |
| 8 | merge of main (FE7, TR6, FE14, TR10, …) | ledger conflicts (FEATURES, BUGS, lakefile, coverage) kept both sides; `--wfail` build, `ideil-gui-test` 3396/0, `ideil-test` 1073/0 |
| 9 | (this) | quick gate on the merged branch: see below |

## Gate

`bash scripts/qa.sh --quick` on the merged branch: `QA FAIL (quick, 1292s)` with every stage ok except
`fuzz` (FAIL: `web-location: shown "/Ð%2F" for the site path "/%c3%90%2F"`, deterministic, in the web
tab's location display and TR10's oracle; this branch changes no web code), `pty` and `engine-unit`
(timeouts at load 45-120). Re-run alone: `ideil-engine-test` 363/0, the pty suite 246 tests OK
(715 s). Earlier runs on this branch: the stub suites' timing checks (R6M1, R6M2, 50k first frame,
2 MB paste) failed only under load and passed on retry or alone.

Not run (the round's batch at the end): `bash scripts/accept.sh` and everything only it runs.
