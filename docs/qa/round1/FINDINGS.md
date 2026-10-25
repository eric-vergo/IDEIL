# QA round 1 findings (WP-06)

Written up by the orchestrator from the QA agent's report; the agent's environment did not allow it to write this file. Repro detail, evidence paths and severities are in `docs/qa/BUGS.md`; regression scenarios for every reproducible bug are in `tests/scenarios/pending/` (all 11 fail today, by design). Text dumps of every screenshot are in `docs/qa/round1/shots/`; repro scripts in `docs/qa/round1/tools/`.

Build under test: merge of WP-01..WP-04 (editor, engines, UI integration, harness), before WP-07.

| # | Scenario | Verdict | Notes |
|---|---|---|---|
| 1 | type_error.lean markers and message line | PASS | both errors marked, message follows the cursor line |
| 2 | fix error, add new error | PASS | new error appears in 0.14-0.6 s |
| 3 | goals pane follows the proof; narrow terminal | PASS | both engines; below 57 columns Ctrl-G gives no feedback (QA1-15, P2) |
| 4 | theorem from scratch, `by` then `simp` | PASS | |
| 5 | typing at 5 ms per key, undo/redo | PASS | byte-identical; redo cursor position off (QA1-16, P3) |
| 6 | 200-line bracketed paste | PASS | |
| 7 | save with error, reopen | PASS | byte-identical |
| 8 | quit paths | PASS | terminal fully restored |
| 9 | faults, external engine | FAIL | crashed `lean --worker` never reported, status stuck at `external ⟳`, Ctrl-R does not help (QA1-05, P1) |
| 10 | faults, embedded engine | FAIL | `deep_recursion.lean` aborts the IDE (exit 134, 17.7 MB stack trace), unsaved edits lost, terminal left raw (QA1-01, P0); runaway `#eval` cannot be stopped, each Ctrl-R adds a 100% CPU thread and ~400 MB (QA1-06, P1) |
| 11 | large files | FAIL | big5k fine; a 50,000-declaration file in embedded mode grows ~130 MB/s and is OOM-killed at 12.6 GB after ~100 s, where plain `lean` needs 3 GB (QA1-02, P0); horizontal scroll not reset on grow (QA1-11) |
| 12 | unicode | FAIL | Greek and arrows fine; CJK and emoji garbled with misplaced cursor (QA1-12, P2); no `\to`-style input method |
| 13 | resize storm | FAIL | shrink+grow within one tick is missed (known from WP-04); status bar labels hidden at 80 columns with an ordinary project path (QA1-08, P2) |
| 14 | help overlay | PASS | legend missing for E/W/I, ✓/⟳/✗, kernel/check; one misleading row; help unusable in a small terminal (QA1-17) |
| 15 | monkey soak, seeds 7 and 8 | PASS | ~8,500 keys each, no exits, RSS flat around 480 MB in embedded mode |

Extra checks that failed: `SIGTERM`/`SIGHUP` to the app leaves the terminal raw and loses a dirty buffer (QA1-03, P1); CRLF files get mixed line endings after editing at End (QA1-04, P1); Ctrl-S silently overwrites a file changed on disk (QA1-07, P1); opening a directory or invalid UTF-8 (QA1-14); empty-file round trip (QA1-18).

Totals: 10 pass, 5 fail, 18 bugs (2 P0, 5 P1, 8 P2, 3 P3).

Note for later rounds: the 50k-declaration test uses ~13 GB; do not run it on a shared machine. Long absolute paths hide the engine label, so run from short paths.
