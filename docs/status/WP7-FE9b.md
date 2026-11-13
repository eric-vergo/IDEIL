# WP7-FE9b status: embeds in `PxFrame.screen`

Branch `wt-fe9b` (worktree `/Users/eric/Github/IDEIL-wt-fe9b`), cut from main `980cc6b8` (FE9 merged).
Spec: the theme designer's architecture record, sections 4.4, 7.1 and 11 (package FE9b).

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | (this commit) | worktree set up; status file |
| 1 | `ed1d42f1` | `Embed`, the `embeds` parameter of `PxFrame.screen` (cut, splice, clip per run, tiles); `LeanTests/PxEmbed.lean` (13 checks) wired into `ideil-gui-test` |
| 2 | `07a879a3` | decision file, the architecture chapter (Pixel Chrome), API pages |

| 3 | `a3317dc6` | main `a8f42d91` merged |
| 4 | (this commit) | status: QA PASS on the merged head |

## Verification

- `ideil-gui-test` on step 1: 3697 passed, 0 failed (13 embed checks; the 33 `R6B5a` hit and frame digests
  unchanged, file not re-baselined).
- Planted faults (reverted): no tile cut and the over-tile run after the host's ops: 6 embed checks fail.
- On the parent commit `LeanTests/PxEmbed.lean` does not compile (`Embed` does not exist).

- First `qa.sh --quick` on `07a879a3`: every stage ok but `engine-unit` (timed out twice at load 33 to 43, B6
  `evalScratch` "file still elaborating"); alone after the merge it passes 423 / 0.
- Main `a8f42d91` (TH3) merged at `a3317dc6` (clean; generated pages unchanged by a re-run). On the merged head:
  `lake build --wfail` and the test executables built; `ideil-gui-test` 3736 / 0 (13 embed checks, 33 digests);
  `qa.sh --quick`: QA PASS (quick, 302s).

## State

Done; handed back for landing.
