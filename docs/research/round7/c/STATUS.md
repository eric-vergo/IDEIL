# Agent C (robustness) progress

Branch `wt-r7c` from main `fb090bb9`. Research only; nothing outside `docs/research/round7/`.

| Document | State |
|---|---|
| SCALE-TESTING.md | done (scheduling series measured: `sched/run1.txt`, `run2.txt`) |
| PERF-PARITY.md | done (VS Code side design only; IDEiL hidden-instance trace) |
| HARDENING.md | done (fuzz run: `fuzz-run.txt`) |
| SECURITY.md | done (server probes verified) |
| PROVABLE-PROPERTIES.md | done (spike: `proofs/`, 8 theorems) |
| DOCS-CODE-PROVENANCE-BUILDS.md | done (two-folder build: `repro.txt`) |

Evidence here:

- `probe/`: a Lake package requiring IDEiL by path (`lake build` there; its `.lake` is ignored):
  `serve-probe` (the site server on a folder), `fuzz-probe` (random inputs, 14 parsers),
  `osc-probe` (out-of-range indexing behaviour).
- `proofs/`: the proof spike, same arrangement.
- `sched/`: the scheduling scripts and their output.
- Merge note: `sched/*.sh` are shell files under `docs/`; if the purity gate covers `docs/`, they
  need a ledger row or a move before this branch is merged.

Scratch used (all removed): an APFS clone of `/tmp/ideil-preflight-mathlib`, two 2.3 GB build
folders, probe folders. VS Code's Crashpad folder: 1.6 MB before and after.
