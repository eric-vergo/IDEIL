# Elaboration parity with `lean`

How long IDEiL's engine takes to elaborate a file, against `lean` run as the language server runs it
(what VS Code's Lean extension uses), on the large files of a real project. This is the M11 row of
the parity metrics ([`vscode-parity.md`](vscode-parity.md)); the engine's design is
[`docs/design/engine-worker.md`](../design/engine-worker.md).

## Method

`scripts/elab-parity.sh [--runs N] [--gate] PROJECT [FILE ...]` makes, for each file, N rounds
(default 5) of three runs, interleaved, each under `/usr/bin/time -l`, with the load average read
before every run:

| Run | What |
|---|---|
| `leansrv` (the baseline) | `lake env lean` with the language server's options (`-Dinternal.cmdlineSnapshots=false -DElab.inServer=true`) and the project's own options (those `lake setup-file` reports for the file) |
| `plain` | `lake env lean` with the project's options (the command line) |
| `ideil` | `ideil-engine --engine supervised --diags <file>` |

Per file it prints the medians and spread of wall time, user + system time and peak resident memory,
the ratios engine / `leansrv` and engine / plain `lean` (and the median of the ratios of adjacent
runs), and whether the engine reports the same diagnostics at the same positions as `leansrv`.
`--gate` fails unless, against `leansrv`, the three large files are within 1.1 × of its wall time and
of its peak memory, the other files within 1.2 × of its wall time, `ZetaAppendix.lean`'s user + system
time within 1.3 ×, and every file's diagnostics match. Each file's runs hold the machine-wide timing
lock.

## Set-up

- **Machine**: Apple M2 Ultra (`Mac14,14`), 24 cores.
- **Build**: the engine of a build of the tree (`.lake/build/bin/ideil-engine`), kind `supervised`;
  `IDEIL_ELAB_ASYNC` and `LEAN_NUM_THREADS` unset.
- **Project**: an APFS copy of PrimeNumberTheoremAnd at `938912b`, built, Lean 4.35.0; the project's
  options as `lake setup-file` reports them (among them `warn.sorry=false` and Mathlib's linters).
- **Date**: November 2026; one-minute load average 1.5 to 11.4 over the runs.

## Figures

Five rounds per file; medians, the range over the rounds in brackets.

| File | `leansrv` wall | engine wall | engine / `leansrv` (pairs) | user + sys, engine / `leansrv` | peak memory, engine / `leansrv` | plain `lean` wall | engine / plain `lean` | diagnostics |
|---|---|---|---|---|---|---|---|---|
| `PrimeNumberTheoremAnd/Wiener.lean` | 11.37 s [11.30–12.63] | 11.31 s [10.99–12.96] | 0.99 (0.99) | 55.58 / 57.32 s: 0.97 | 3,099 / 3,091 MB: 1.00 | 9.60 s | 1.18 | the same, no errors |
| `PrimeNumberTheoremAnd/IEANTN/Erdos392.lean` | 22.52 s [19.99–27.52] | 21.41 s [20.94–24.77] | 0.95 (0.96) | 135.82 / 160.27 s: 0.85 | 4,576 / 4,584 MB: 1.00 | 20.94 s | 1.02 | the same, no errors |
| `PrimeNumberTheoremAnd/IEANTN/ZetaAppendix.lean` | 24.81 s [24.77–24.99] | 21.37 s [20.89–27.11] | 0.86 (0.86) | 182.82 / 223.30 s: 0.82 | 4,018 / 4,024 MB: 1.00 | 21.60 s | 0.99 | the same, 16 errors |

`elab-parity: GATE PASS`.

Plain `lean` uses less memory than either (2,307, 4,097 and 2,855 MB): the language server's options
keep the per-tactic snapshots that incremental re-elaboration, goals and hover need, and the engine
elaborates with them as the server does.

## What the figures do not show

- The three large files only; `scripts/parity.sh --pnt` runs the same script on a small reference
  file (`ZetaConj.lean`, three runs), whose figures this record does not carry.
- The engine run from the command line (`ideil-engine --diags`), not from the editor: the editor's
  own frame loop and the infoview are not in these figures.
- VS Code's own elaboration time of the same files was recorded at a load average near 80
  (`vscode-parity.md`, M11) and is not set beside these.
