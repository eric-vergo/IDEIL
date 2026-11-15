# WP8-R8-I5 status: speed, the misses against VS Code

Seat O2, branch `wt-r8-i5`, worktree `/Users/eric/Github/IDEIL-wt-r8-i5`. Sentinel run 2 (Sonnet subagent) on
main in `/Users/eric/Github/IDEIL-wt-r8-sentinel2`.

## Steps

- [x] 0. Sentinel run 2 dispatched.
- [x] 1a. The named-targets file only for a scripted run (`Backend.wantsTargets`); `TargetsFile.run` (planted
      fault: the loop calling `setTargets` unconditionally gives 5 calls in five product frames).
- [ ] 1b. Key frame profile and the next costs.
- [ ] 4. Idle wakes.
- [ ] 2. Long lines. 3. Undo step. 5-7. Engine and small rows.

## Measurements (probe `/tmp/r8-i5-probe/run.sh`: hidden test-build GUI, 1500 x 900 pt, chrome on, engine off,
401-line file, 20 Down, 20 Up, Go to Line 50, 20 letters, 60 ms apart; medians / p95 of the frames with input)

Display 60 Hz, scale 2 (the hidden instance's scale is `IDEIL_GUI_SCALE`). "work" is the step's start to the end
of the drawing work before the swap (`ftc.w - ft.t0`), "Lean" the Lean side (`ft.tl - ft.t0`).

| Build | Scale, status bar | Load | Lean ms | work ms |
|---|---|---|---|---|
| main 16be7c69 | 1, on | 29-24 | 2.13 / 2.77, 2.11 / 2.75 | 4.19 / 5.39, 4.13 / 5.02 |
| main 16be7c69 | 2, on | 27-23 | 2.11 / 2.64, 2.25 / 2.70 | 3.14 / 4.12, 3.40 / 4.36 |
| main 16be7c69 | 1, off | 26-22 | 1.68 / 2.00, 1.73 / 2.07 | 3.60 / 4.80, 3.73 / 5.12 |
