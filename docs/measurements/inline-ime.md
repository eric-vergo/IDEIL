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
its last column), measured before the change on another day, at a load that file does not record. No
run of the build without the change was made in the same stretch: the free disk was at the limit
under which work stops, and a second build tree would have taken it below.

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
the difference is the change or the load. A run of both builds in one quiet stretch settles it; it was
not made (see Set-up).
