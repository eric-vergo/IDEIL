# WP8-R8-I5 status: speed, the misses against VS Code

Seat O2, branch `wt-r8-i5`, worktree `/Users/eric/Github/IDEIL-wt-r8-i5`. Sentinel run 2 (Sonnet subagent) on
main in `/Users/eric/Github/IDEIL-wt-r8-sentinel2`.

## Steps

- [x] 0. Sentinel run 2 dispatched.
- [x] 1a. The named-targets file only for a scripted run (`Backend.wantsTargets`); `TargetsFile.run` (planted
      fault: the loop calling `setTargets` unconditionally gives 5 calls in five product frames).
- [x] 1b. Key frame re-measured: inside the 8 ms budget at both scales (table below); no further cost removed.
- [x] 4. Idle: the frame trace's `why` field and `fi` lines; a background frame showing what is shown is not
      drawn (`IdleFrames.run`, planted fault: 2 frames instead of 1); the watchdog's sample in process
      (`c/ideil_procinfo.c`). Decision: `docs/decisions/WP8-R8-I5-idle.md`.
- [ ] 2. Long lines: not built (see "Not done").
- [ ] 3. Undo step: not built (see "Not done").
- [ ] 5-7. Engine rows: measured by the subagent (parity runner `--only rok,m10,m11`).

## Measurements (probe `/tmp/r8-i5-probe/run.sh`: hidden test-build GUI, 1500 x 900 pt, chrome on, engine off,
401-line file, 20 Down, 20 Up, Go to Line 50, 20 letters, 60 ms apart; medians / p95 of the frames with input)

Display 60 Hz, scale 2 (the hidden instance's scale is `IDEIL_GUI_SCALE`). "work" is the step's start to the end
of the drawing work before the swap (`ftc.w - ft.t0`), "Lean" the Lean side (`ft.tl - ft.t0`).

| Build | Scale, status bar | Load | Lean ms | work ms |
|---|---|---|---|---|
| main 16be7c69 | 1, on | 29-24 | 2.13 / 2.77, 2.11 / 2.75 | 4.19 / 5.39, 4.13 / 5.02 |
| main 16be7c69 | 2, on | 27-23 | 2.11 / 2.64, 2.25 / 2.70 | 3.14 / 4.12, 3.40 / 4.36 |
| main 16be7c69 | 1, off | 26-22 | 1.68 / 2.00, 1.73 / 2.07 | 3.60 / 4.80, 3.73 / 5.12 |

## Feel runner (`docs/qa/round8/feel-baseline/run.sh type taps-long idle idle-web idle-step idle-none`, scale 1,
status bar on as in the suites)

| Figure | main 16be7c69 (load 33-19) | branch (load 9-5) | VS Code |
|---|---|---|---|
| M3 scripted key step to swap, median / p95 | 6.06 / 9.38 ms | 5.65 / 8.34 ms | key to swap 5.3 / 10.9 ms |
| M3 frame work of the key frames, median / p95 | 3.71 / 5.73 ms | 3.41 / 4.77 ms | - |
| woken input to swap, median / p95 (n) | 5.89 / 8.00 ms (51) | 5.09 / 6.46 ms (54) | - (gate 12) |
| M9 idle CPU, ok.lean checked, 10 s | 1.30 % (13 frames in the run) | 0.50 % (8 frames) | 1.7 % (PartialSums), 1 % gate |
| idle with a web tab (Help > Documentation) | 1.20 % | 0.50 % | - |
| idle inside an `idle` step / no steps | 1.10 % / 0.70 % | 0.50 % / 0.60 % | - |

The two columns ran at different loads (other agents' work); the CPU figures have the 10 ms resolution of
`ps`. The figures need a quiet-machine re-run for a gate.

## Not done

- 2. Typing on a very long line: no new line storage was built. The edit still splits the line as a list.
- 3. The first key of an undo step on 500,001 lines: not re-measured, not changed.

## Engine rows (parity runner `--only rok,m10,m11`, one run, load 8-17, the batch gate running beside it)

| Figure | IDEiL | VS Code | Verdict |
|---|---|---|---|
| M5 text, Go to File Enter to text | 49.0 ms | 38 ms | missed (load) |
| M5 elaboration of PartialSums, first open | 16.3 s | 16.0 s first open; 7.8 s later opens | first open at parity; the runner compares a first open with VS Code's warm figure |
| M7 goals after a cursor move | 49.2 ms (p95 91.9) | 91 ms | pass |
| M8 memory | 3,523 MB | 5,158 MB | pass |
| M9 idle CPU, the file checked | 0.5 % | 1.7 % | pass |
| M10 goals beside 24 burners / idle | 1.26 × | not measured validly | missed by 0.06 (load rose during the phase) |
| M10 key p95 beside burners / without | 0.9 × | 13.0 -> 15.8 ms | pass |
| M11 ZetaConj, against `lean` with the server's options | 1.14 × | - | pass (1.36 × before) |
| M12 re-elaborations after switches | 0 of 4 | 0 of 10 | pass |

M5's IDEiL span starts when the Go to File overlay shows, before the path is typed, and ends at the frame whose
progress indicator is idle. VS Code's starts at Enter and ends at the server's empty `fileProgress`. The runner
opens the file once on a cold worker, so a warm-open figure needs a second open after the tab closes. That is
not built.
