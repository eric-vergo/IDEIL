# IDEiL's column of the parity metrics

`bash scripts/parity.sh` on branch `wt-fe2` (main `2c631493` plus this package), hidden background instances,
every stretch under the machine-wide timing lock, the machine shared with other package agents. VS Code's numbers:
[`../VSCODE.md`](../VSCODE.md). How the figures are taken: `docs/decisions/WP7-FE2-parity.md`; the aggregator's
docstring (`tests/parity/ideil/parity.py`).

- `quick-1` … `quick-5`: the quick set (`--only feel,launch,big`), five runs in a row, 1-minute load averages 8–18
  during the measured stretches (each run's `meta.json`). `series.txt`: every row over the five runs (`+` met the
  target, `-` missed it, `?` no figure).
- `full-1`: `--rok /tmp/rok5-fe2 --pfm /tmp/pfm-fe2 --pnt /tmp/pnt7-fe2` (M5, M7, M8, M9 with a checked file,
  M10, M11), load averages **45–65**: its latency and elaboration figures are the load's, not IDEiL's.
- `rok-2`: `--only rok` after main was merged (EN6's kept workers included), load averages **8–9**: M5, M7, M8, M9
  with a checked file, M12.
- `fx3-before`, `fx3-after-1` (`--only rok`) and `fx3-m7-2` … `fx3-m7-5` (`--only m7`): M7 before and after the goals
  are asked for on every tick (FX3, `docs/decisions/WP7-FX3-goal-request.md`), 1-minute load averages 9–13 before,
  3–12 after. `--only m7` runs only these moves, so its `--gate` also reports the quick set's failing rows as
  missing; read the M7 row.
- `m9-pairs`: idle CPU of the GUI process over 30 s inside an `idle` step and with no script, three pairs.

M11's baseline is `lean` run as the language server runs it (owner's decision 55): `scripts/elab-parity.sh` gives
`lake env lean` the server's options (`-Dinternal.cmdlineSnapshots=false -DElab.inServer=true`) and the project's
own options from `lake setup-file`, and reports plain `lean` beside it (`docs/decisions/WP7-EN7-worker-memory.md`).
The `ZetaConj.lean` row was taken before the project's options joined the baseline.

## The figures

| Metric | Figure | IDEiL (five quick runs, or `full-1`) | VS Code | Gate |
|---|---|---|---|---|
| M1 | live frames per second, caret at 5 / 200 | 109–120 / 111–120 | 117.4 | report (FE9) |
| M1 | live frames one refresh apart | 74–91 % | 97.8 % | report (FE9) |
| M1 | document column 0 moves while the side bar keeps its width | 0 pt in every run | 0 pt | report (FE9) |
| M1 | editor width when the side bar first changes | 508 pt in every run (hidden at once) | 220 pt | report (FE9) |
| M2 | points per notch (single; five in one frame) | 50.0 / 50.0 in every run | 50 | **failing** |
| M2 | points per precise GLFW step | 12.5 in every run | 12.8 | **failing** |
| M2 | GLFW events reaching the reducer; monotone offsets | all; yes | all; — | **failing** |
| M2 | frames per second while a 120 Hz notch stream scrolls | 119.5, 118.4, 73.1, 93.0, 70.4 | 120 | report (load) |
| M3 | input to swap, exact, p95 (n 40–50) | 6.6, 14.9, 19.1, 27.4, 7.7 ms | 10.9 ms | report (load) |
| M3 | input to swap, exact, median | 4.1, 5.5, 4.9, 8.0, 4.6 ms | 5.3 ms | report (load) |
| M4 | exec to the first swap (hidden), median of 3 | 324–536 ms | 800 ms (to first paint) | report |
| M6 | Go to File Enter to the 500,001-line file drawn | 251–291 ms | 113 ms | report |
| M6 | keystroke work at its end, p95 (median about 34 ms) | 129–132 ms | — (budget 8 ms) | report; QA10-FE203 |
| M9 | idle CPU inside an `idle` step / no script, 30 s, pairs | 0.57 / 0.73, 1.13 / 3.50, 3.30 / 2.97 % (load 10–48) | 7.1 % (tree) | report (load) |
| M9 | the same inside a plain `wait` (before the `idle` step) | 25.3–30.3 % | — | — |
| M5 | Go to File Enter to the text (`PartialSums.lean`) | 42.5 ms (`rok-2`); 99 ms at load ≈ 50; from the Enter: 51.6 ms, 11.0 ms with the glyph warm-up (R8-I5b, load 9–12.5) | 38 ms | report |
| M5 | Enter to the end of elaboration | 13.0 s (`rok-2`); 112 s at load 48–64; the runner now splits it (below) | 7.8 s (warm opens) | report (load) |
| M5 | Enter to the end of elaboration, the first open / a later open, the tab closed between (R8-I5b, from the Enter, load 9–12.5) | 16.0 s on a new project copy, 7.2–7.7 s after an app restart / 4.1–4.6 s | 16.0 s / 7.8 s | report |
| M7 | cursor move to the goals drawn, median (n 10) | 197 ms, p95 198 (`rok-2`); 254 ms at load ≈ 60; since FX3: 39.9, 39.8, 51.7, 39.2, 39.7 ms, p95 64–74 | 91 ms | **failing** (with a project) |
| M8 | GUI and workers, infoview open | 3,495 MB with `PartialSums.lean` and `Chi4.lean` checked (two kept workers, `rok-2`); 1,891 MB with one file | 5,158 MB (one file) | report |
| M9 | idle CPU of the tree with the file checked | 0.9 % (`rok-2`), 0.6 % | 1.7 % | report |
| M10 | goal latency beside 24 burners / idle | 0.21 (idle 41.2 s, burners 8.7 s; load 45–65) | not measured validly | report (not readable) |
| M10 | scripted-key p95 beside 24 burners / without | 0.64 (19.0 → 12.2 ms) | 13.0 → 15.8 ms | report |
| M11 | `ZetaConj.lean`: engine / lean with the server's options; / plain lean | 1.46; 2.00 (diagnostics the same) | — | report (load) |
| M11 | the large files (EN7, `/tmp/pnt7-en7`, load 13–45): engine / lean with the server's and the project's options, wall; RSS | Wiener 1.05, 1.00; Erdos392 0.88, 1.00; ZetaAppendix 0.78, 1.00 (diagnostics the same) | — | report (load) |
| M12 | switches that re-elaborated (a progress line within 3 s); Enter to the tab drawn | 0 of 4; 9.3 ms median, 10.9 max (`rok-2`) | 0 of 10 | report |

**Reading.** The distance rows of M2 do not depend on the load and held in all five runs: they fail the gate from
now on. Every row that measures time moved with the other agents' load in these runs (M2's rate fell from 119 to
70 frames a second between runs at similar load averages; M3's p95 ranged from 6.6 to 27 ms), so each stays
report-only and is re-measured by the end-of-round batch on a quiet machine. M10's "idle" phase was slower than the
burner phase, as in FE7's runs: the machine was oversubscribed in both phases, so the ratio says nothing yet.
M7 came out at 197 ms in all ten moves at load 8, nearly constant: the goals were asked for and taken only at the
100 ms engine poll (QA10-FX301). Since FX3 they are asked for and shown on every tick: a move from rest takes about
15 ms (0.2 to the request, 4.6 in the engine, 10 to the swap), a move within 50 ms of the previous one (the script's
alternate moves) about 65 ms, the rest time VS Code's infoview waits too; the row fails the gate above VS Code's
91 ms in a run that opens the project.

**How the runner measures now** (`scripts/parity.sh`; the figures above are the record of their runs and
are not re-stated). M3's rows are the keystroke scenario `type` (40 keys 60 ms apart, from the step's
start to the swap), with the taps as second rows. M1's text-x row needs at least five samples before the
side bar changes, and its side-bar row a side bar that changes only at 220 points. M6 has rows on a file
of 500,001 declarations (keys at the start, the middle and the end, a Go to Line far jump), reported like
M6's other rows, and M6's runs keep recovery copies on (`docs/decisions/WP7-FX-FE2c-large-files.md` says
which rows should follow the product's defaults). M10 is refused at a raised nice level
(`out/m10/refused.txt`; `meta.json` records the level), since the burners would then measure the shell's
class; `parity.sh --burners N SECS` runs N burners alone (their own test,
`tests/parity/ideil/test_burners.sh`). Rows of parts that did not run are reported `not run`, never
failed, and `meta.json` lists the parts that ran (`parts`). The VS Code harness has a `quitdialog`
session for the quit key with a dialog open.
