# WP7-FE9b status: embeds in `PxFrame.screen`

Branch `wt-fe9b` (worktree `/Users/eric/Github/IDEIL-wt-fe9b`), cut from main `980cc6b8` (FE9 merged).
Spec: the theme designer's architecture record, sections 4.4, 7.1 and 11 (package FE9b).

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | (this commit) | worktree set up; status file |
| 1 | `ed1d42f1` | `Embed`, the `embeds` parameter of `PxFrame.screen` (cut, splice, clip per run, tiles); `LeanTests/PxEmbed.lean` (13 checks) wired into `ideil-gui-test` |
| 2 | (this commit) | decision file, the architecture chapter (Pixel Chrome), API pages |

## Verification so far

- `ideil-gui-test` on step 1: 3697 passed, 0 failed (13 embed checks; the 33 `R6B5a` hit and frame digests
  unchanged, file not re-baselined).
- Planted faults (reverted): no tile cut and the over-tile run after the host's ops: 6 embed checks fail.
- On the parent commit `LeanTests/PxEmbed.lean` does not compile (`Embed` does not exist).

## Next

`qa.sh --quick` in a gate slot; merge main; rebuild; own tests again; hand back.
