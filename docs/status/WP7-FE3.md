# WP7-FE3 status: the VS Code side-by-side harness

Branch `wt-fe3` (worktree `/Users/eric/Github/IDEIL-wt-fe3`), cut from `ae46c73d`. Model: Opus, role `ideil-qa`.
Spec: `docs/PLAN-7.md` §3.1 FE3. Decision file: `docs/decisions/WP7-FE3-vscode-harness.md`.

## Pins and scratch folder

- VS Code 1.145.3 (`dcd3ad6e`), darwin-arm64 zip from Microsoft's host, 356,157,412 bytes, SHA-256 in
  `tests/parity/vscode/pins.txt`; lean4 extension 0.0.241 from Open VSX, 5,571,991 bytes.
- Scratch folder `/Users/eric/ideil-scratch/vscode/` (outside every checkout and `/Applications`; kept across reboots;
  `.metadata_never_index`). Re-fetch: `bash tests/parity/vscode/fetch.sh`.

## Step log

| Step | Commit | What |
|---|---|---|
| 1 | — | worktree; pins; fetch.sh, isolate.sh, vscode_guard.py (self-test PASS), drive.mjs, metrics.mjs, run.sh drafted; guard baseline taken before any launch (`guard/baseline0.json`) |
