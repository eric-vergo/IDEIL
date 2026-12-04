# The input method's composition: typing cost

Whether showing an input method's marked text (`docs/design/native-view.md`, "Marked text") changed
the cost of a typed key. Without a composition the frame does one more thing than before: the
candidate window's rectangle (`Ideil.UI.Composition.rect?`) is computed for each drawn frame and sent
to the view only when it changed. `Composition.apply` returns at once when no text is marked.

## Set-up

`bash scripts/parity.sh --only feel,big` (the parity runner's M1 to M3 and M6 rows, hidden background
instances, the machine-wide timing lock), on the M2 Ultra, 2 December 2026, the test build at commit
`b3d061784` (the change merged with the switched Metal build). The one-minute load average was 10.4 at
the start and 7.9 at the end: other work ran on the machine.

The comparison is the switched build's figures from the same runner (`docs/measurements/port-parity.md`,
its last column), measured before the change on another day, at a load that file does not record. The
build without the change, measured beside it in one stretch, is in the last section.

## Figures

| Row | Before the change (port-parity.md) | With the change |
|---|---|---|
| M3 keystroke to swap, median / p95 | 2.79 / 3.23 ms | 3.4 / 4.08 ms |
| M3 input to swap, woken from idle, median / p95 | 3.2 / 10.71 ms | 3.85 / 13.7 ms |
| M6 Go to File to the text drawn | 90.6 ms | 69.95 ms |
| M6 key work p95, 500,001 lines | 5.55 ms | 5.05 ms |
| M6 far jumps, slowest frame (C-End, Go to Line) | 2.41, 2.51 ms | 2.68, 2.67 ms |
| M1 live frames/s (caret c5, c200) | 125.4–126.0 /s | 125.4, 125.8 /s |

## Reading

The M6 rows (the large file, where per-frame work linear in the document would show) are within the
earlier figures or better. The M3 rows are 0.6–0.9 ms higher at the median and p95 of keys, at a
load average of 8 to 10; the earlier run's load is not recorded. These figures do not show whether
the difference is the change or the load. The run of both builds in one stretch below settles it.

## Both builds in one stretch

`bash scripts/parity.sh --only feel` on the test build with the change (commit `81a5ddc98`) and on
the build without it (its parent on the switched branch, `1d838d08b`), in turns (with, without,
with, without), on 2 December 2026 from 14:36 to 14:51. The one-minute load average moved from 16.7
to 4.2 and back to 13.4 in the stretch (other work on the machine).

| Row | Without the change, runs 1 and 2 | With the change, runs 1 and 2 |
|---|---|---|
| M3 keystroke to swap, median | 3.17, 3.38 ms | 3.44, 3.32 ms |
| M3 keystroke to swap, p95 | 3.66, 3.86 ms | 3.89, 4.13 ms |
| M3 input to swap, woken from idle, median | 3.63, 3.78 ms | 3.44, 3.65 ms |
| M3 input to swap, woken from idle, p95 | 4.58, 4.41 ms | 4.44, 4.53 ms |
| M1 live frames/s, caret c5 | 125.3, 125.9 /s | 125.8, 125.9 /s |

The two builds differ by less than the runs of one build differ from each other (the median of keys
moves 0.21 ms between the two runs without the change). The figures of the first table that were
higher than the earlier record came from the load: the build without the change gives the same
figures at this load. The change does not measurably change the cost of a typed key.

