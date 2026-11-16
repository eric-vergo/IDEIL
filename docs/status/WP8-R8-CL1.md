# R8-CL1: import narrowing and test renames

Seat: one Sonnet agent, alone and last. Worktree `/Users/eric/Github/IDEIL-wt-r8-cl1`, branch `wt-r8-cl1`, from
main `314bc393`. Scratch `/tmp/r8-cl1*` (`/tmp/r8-cl1/` holds the analysis tool, the rename map and the plans).
Decision: `docs/decisions/WP8-CL1-imports-and-test-names.md`.

| step | state |
|---|---|
| the manual figures contact sheet committed | done (`7ed6c565`) |
| baseline check counts (unmodified tree, `qa.sh --quick --no-docs`) | done: unit 1088 + 7 timing, stub 2022 + 2802 + 1057 + 616 + 83 timing, engine 683, pty 339 tests |
| 71 test files renamed with units, references, FEATURES prefixes, ledgers | done (`ccfb8bb1`) |
| umbrella imports narrowed, three unused proof imports removed | done (`17f8d364`) |
| full gate (`qa.sh --quick`, whole manual, goldens, GUI smoke, fuzz, proofs, spawn, art) | see the end of this file |
| merge main, land under the lock | see the end of this file |

Resume: read `git log`, then the gate logs in `/tmp/R8-CL1-gate/`.
