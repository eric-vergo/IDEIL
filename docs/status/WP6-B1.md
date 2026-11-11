# WP6-B1 status: code review for duplication and refactoring

2026-11-11, Opus agent; one Sonnet subagent did the raw sweep of tests, `lakefile.lean`, `c/` and `scripts/`
(`docs/review/raw/sweep-tests-lakefile-c.md`). I re-counted its headline numbers and they are all confirmed.
Branch `wt-b1` (worktree `/Users/eric/Github/IDEIL-wt-b1`), cut from `2536560`. The changes are docs only:
no product or test code was edited and nothing was built.

## Outcome

`docs/review/ROUND6-REVIEW.md` covers:

- **Duplication:** 29 clusters (the plan's 13, re-verified, and 16 more found in the code), about 1,300 sites
  with file:line. Each cluster lists its differences, its home module with signatures, its package, its risk
  and the tests that pin it.
- **Dead code:** the script `docs/review/tools/leandefs.py` found 99 candidates, which I checked by hand:
  - 31 to delete;
  - 14 to keep, each with a reason;
  - 54 used only by tests.
- **Large files:** 16 hand-written files are over 600 lines; 9 of them get a proposed split.
- **API rules:** 10 consistency rules.
- **B5:** the refined twin table, plus a correction to the VM contract (§5.1).
- **Work lists:** ordered and sized lists for B2, B3, B4 and B5a…j, with what can run in parallel.
- **Plan corrections:** 12 points where PLAN-6 is wrong (§8).
- **Open questions:** 9 for the owner (§9).

The expected reduction is about 2,400 lines.

## What was run

| Check | Result |
|---|---|
| `python3 -I docs/review/tools/leandefs.py dead` | 99 candidates; output in `docs/review/tools/dead-candidates-2536560.txt` |
| `… dupbodies` / `dupnames` / `clones 5` | 44 identical-body groups; 297 short names defined in more than one file; 33 clone groups |
| Hand confirmation of the dead candidates | `git grep -w` on each name, all 99 checked. Two names I first marked dead are live: `Git.«show»` and `View.severityName` |
| Re-count of the Sonnet sweep's numbers | all confirmed |

## Not run

- `lake build` and the test suites: the package is docs only and no code changed.
- No dead-code candidate was deleted locally to confirm it. The confirmation is grep-based: a name that Lean resolves in a way the grep cannot see (macros, `open … in`) could still be live. B2's `lake build --wfail` after deleting is the final check.

## Notes

- `wt-x1` and `wt-d2` were read, not touched. `wt-x1` changes only `scripts/`, and the review's script
  section (§2.4) is to run after it lands.
- The review needs the overseer's read before B2 starts. Q1 (the shape of the B5 VM) and Q9 (deprecated
  aliases, so that B2 and B4 can run in parallel) decide the order.
