# WP7-BP4 status: a generated blueprint site for any built project

Worktree `../IDEIL-wt-bp4`, branch `wt-bp4` (from `c9475d43`). Fork work: verso-blueprint
`feat/code-site` off `sbs` (`2aabae89`), worktree
`/Users/eric/Github/verso-blueprint/.worktrees/code-site` (the fork's `blueprint_harness
create-worktree`, reference sync skipped). Fork tooling: `/tmp/bp8-env.sh`.

Preconditions: BP3, FU1, BP13 in `/tmp/ideil-merged/`.

## Steps

1. Read the brief, AGENT-RULES, PLAN-7, AUTO-BLUEPRINT §3–§8, the BP2/BP3/BP9/BP11/BP13/BP16/TR7
   records. Worktrees created.
2. Decision: the generator lives in the fork (`vbp code-site`, fed with a fork-defined JSON
   schema `verso-blueprint-code-1`); IDEiL converts BP3's data to it and runs the generator. Fork
   commits on `feat/code-site`: `43eb3ed8` (`vbp build --no-stats-page` handed on), `a0ecf295`
   (pure summary), `0dae313c` (graph `initialView`), `ba566623` (plain declaration render),
   `f3cb76a7` (the generator), `98118c2c` (Lean test `BlueprintCodeSite`), `aa53070f` (MANUAL,
   schema). Spike on the copies: Rokicki 87 declarations generated in 4.3 s; PNT 2,866
   declarations (104 built modules, 130 unbuilt).
