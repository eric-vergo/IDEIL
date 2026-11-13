# WP7-FX8 status: small safety and VS Code parity fixes

Branch `wt-fx8` in `/Users/eric/Github/IDEIL-wt-fx8`, from `ccfc7b80`. Model: Opus. Spec: the task
brief (no PLAN-7 block). Preconditions FX5, TR14, FU1, FX1, PV3 merged (`/tmp/ideil-merged/`).
Scratch `/tmp/fx8-*`. Tests: `LeanTests/FX8.lean`, run alone by `IDEIL_FX8_ONLY=1 ideil-gui-test`.

## Plan (one commit per item)

1. Workspace scan follows links whose resolved target stays inside the workspace (decision 84);
   Replace in Files re-checks the real path before it writes.
2. Invisible characters: (a) `WebPolicy` shown path falls back to raw on invisible format
   characters, fuzz oracle updated; (b) one shared marker function for the pixel chrome's
   untrusted texts.
3. Delete dialogs: VS Code wording for the permanent delete, Retry on a failed permanent delete,
   Cancel selected everywhere.
4. `scripts/bootstrap.sh` leaves the default toolchain alone; static check.
5. The raylib pin's message: names the update step.
6. Docs, gate, main merged.

## Steps

- [x] 0. Worktree, symlinks, `.lake` clones (root, manual, proofs).
