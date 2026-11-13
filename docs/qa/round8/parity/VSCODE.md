# The VS Code column of the parity metrics

The reference numbers FE2 gates IDEiL on (`docs/PLAN-7.md` §3.1, metrics M1–M12), measured on the pinned VS Code
1.145.3 (commit `dcd3ad6e`) with the lean4 extension 0.0.241 and Lean 4.35.0 (elan), by the harness of
`tests/parity/vscode/` (`docs/decisions/WP7-FE3-vscode-harness.md`). Raw results, one JSON per session, are in
[`vscode/`](vscode/); each holds every sample, its median / p90 / p95 / min / max, and per metric the method and what
it can and cannot see.

**Setup.** Apple M2 Ultra (24 cores, 64 GB); display AW2726DM, 2560 × 1440 at 1× (1 CSS px = 1 point = 1 pixel),
120 Hz; window 1440 × 900 points, visible on the display (not frontmost: the page is told it has focus through
CDP's focus emulation); theme Default Dark Modern; secondary side bar hidden; the lean4 infoview open beside the
editor (its default). Each session runs on a fresh clone of a prepared profile, inside the harness's seatbelt
fence (Chromium's own sandbox off). Five runs per figure unless said; figures are the median with the range
`[min–max]` over runs, and within a run the median and p95 over its samples. The machine was shared with other
agents' builds and suites (the load average is in each JSON); the distances and layout figures do not depend on
it, the latency and CPU figures do.

**Comparing with IDEiL.** FE1's trace gives IDEiL's *input → swap* (`ftc.s` minus the input's arrival); the
VS Code figure to set beside it is **key → swap** below (Chromium's `EventLatency` from the event's creation to
the end of the swap, `LatchToSwapEnd`). VS Code's *key → presentation* (to the presentation feedback, one to two
refreshes later on macOS) has no IDEiL counterpart in the trace. Both inputs are injected at the application
level (IDEiL: its own event queue; VS Code: CDP), so the OS input path is outside both.

RESULTS
