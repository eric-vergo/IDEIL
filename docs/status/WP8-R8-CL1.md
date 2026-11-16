# R8-CL1: import narrowing and test renames

Seat: one Sonnet agent, alone and last. Worktree `/Users/eric/Github/IDEIL-wt-r8-cl1`, branch `wt-r8-cl1`, from
main `314bc393`. Scratch `/tmp/r8-cl1*` (`/tmp/r8-cl1/` holds the analysis tool, the rename map and the plans).
Decision: `docs/decisions/WP8-CL1-imports-and-test-names.md`.

| step | state |
|---|---|
| the manual figures contact sheet committed | done (`7ed6c565`) |
| baseline check counts (unmodified tree, `qa.sh --quick --no-docs`) | done: unit 1088 + 7 timing, stub 2022 + 2802 + 1057 + 616 + 83 timing, engine 683, pty 339 tests |
| 71 test files renamed with units, references, FEATURES prefixes, ledgers | done (`ccfb8bb1`) |
| umbrella imports narrowed (the proofs not touched) | done (`17f8d364`) |
| full gate | passed on `f40fcda9`+: `qa.sh --quick` (all stages ok; gui-3 ok on retry under load), proofs-check PASS (186 theorems), whole manual docs-build PASS (539 pages), gui-regress PASS (goldens 0 px), gui-smoke PASS (101 flows, `t1b_library` passed on its retry alone), fuzz, art-sync, spawn, walk, open, gui-flow, merge-marker ok |
| check counts before / after | unit 1088 + 7 timing / same; stub 6497 untimed + 83 timing / same; engine 683 / same; pty 339 tests / same |
| merge main, land under the lock | in progress |

Resume: read `git log`, then the gate logs in `/tmp/R8-CL1-gate/`.
