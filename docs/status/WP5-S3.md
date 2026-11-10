# WP5-S3 status: verso-blueprint side-by-side blueprint

In progress (2026-11-09), Opus agent, in `/Users/eric/Github/verso-blueprint` (fork `eric-vergo/verso-blueprint`).
Decision files: `docs/decisions/WP5-S3-*.md`. Resume: read this file, then `git -C
/Users/eric/Github/verso-blueprint branch -vv` and `git worktree list` there.

Local tooling notes: the repo's `scripts/lean-low-priority` wrapper needs bash ≥ 4 and GNU `chmod --`;
on this Mac run it with `PATH=/opt/homebrew/bin:$HOME/.elan/bin:$PATH` and
`LAKE_CACHE_DIR=<clone>/.worktrees/_lake-artifact-cache/leanprover--lean4---v4.35.0` exported (that
skips the failing `chmod --`). Helper: `/tmp/s3-logs/env.sh`. Linked worktrees (harness
`create-worktree`): `.worktrees/sbs-proj` (path override for `/tmp/noper5`), `.worktrees/sbs-rok` (for
`/tmp/rok5`; one worktree per test project: two projects building the same path package at once
corrupt its `.lake`), `.worktrees/dark-theme`.

| Branch | Base | Head | Pushed | In `sbs` |
|---|---|---|---|---|
| `feat/lean-source-anchors` | `4943d33` | `3e68db05` | yes | yes (`7dbb4854`) |
| `feat/reproducible-output` | `4943d33` | `5d38ff01` | yes | yes (`c2c98662`) |
| `feat/side-by-side-nodes` | `feat/lean-source-anchors` (stacked) | `e32a6e11` (+ `48cca7e7` subverso pin) | pending | pending |
| `feat/dark-theme` | `4943d33` | in progress | | |
| `feat/sidebar` | | not started | | |
| `feat/work-queue-page` | | not started | | |

## Test baseline (upstream base `4943d33` on this Mac)

`generate-test-blueprints.sh && validate-test-blueprints.sh`: `[blueprint-panel-regression] FAIL:
missing GitHub source links` (expects `github.com/leanprover/...` links; fork links name `eric-vergo`)
and browser tests `6 failed, 65 passed, 65 skipped`. Pre-existing; every S3 branch is held to "no new
failures". Log `/tmp/s3-logs/base-tb.log`.

## Per-branch results

- anchors `3e68db05`: `lake test` exit 0; test blueprints = baseline; Noperthedron Cayley page 9 roots.
- reproducible `5d38ff01`: `lake test` exit 0 (incl. byte-identical double build); test blueprints =
  baseline; `/tmp/noper5` and `/tmp/rok5` built twice with `--reproducible`: `diff -r` empty.
- side-by-side `e32a6e11`: new unit/render tests green; full suite running.

## Timings (no-op `lake exe vbp build`, before = `sbs` without the layout)

Noperthedron 15.4 s, Rokicki 11.9 s (before). After: pending.
