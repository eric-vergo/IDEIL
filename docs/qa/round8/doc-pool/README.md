# A worker per open tab: measurements on PrimeNumberTheoremAnd

The document pool (`docs/decisions/WP7-EN6-document-pool.md`) measured on an APFS copy of the
scale fixture (`/tmp/pnt7`: PrimeNumberTheoremAnd at `938912b`, Lean 4.35.0, built), with hidden
background instances of this branch's `ideil-gui` started by `docs/research/round7/s1/gui.sh`
(isolation, stamped stderr, the app's process tree sampled every second into `ps.txt`). Every run
held the machine-wide timing lock; the machine (24 cores, 64 GB) was shared with other agents'
builds, and the one-minute load average is given with each run. The end-of-round batch re-measures
on a quiet machine with the same step scripts.

Step scripts: `steps/jump.txt`, `steps/switch.txt`, `steps/memory.txt`, `steps/restart.txt`. The
logs of the runs (the `expect` and `probe` lines, in milliseconds since the launch) are in `runs/`.
The engine label names the worker's process id, so a probe shows which worker answers.

Recipe (from the checkout, with a copy at `/tmp/pnt7-<pkg>`):

```
QA2=/tmp/pnt7-<pkg> bash docs/research/round7/s1/gui.sh <name> docs/qa/round8/doc-pool/steps/jump.txt \
  /tmp/pnt7-<pkg>/PrimeNumberTheoremAnd/IEANTN/ZetaAppendix.lean
```

`memory.txt` starts on `PrimeNumberTheoremAnd/Rectangle.lean`; for `restart.txt` the worker is
killed from outside (`kill -9` of the app's `ideil-engine` child) 20 s after the log shows
`probe cursor`.

## M12: return to a checked file

| Scenario | Before (SCALE-PNT, one engine per app) | With the pool | Load |
|---|---|---|---|
| ZetaAppendix.lean checked, Go to Definition into ZetaBounds.lean, checked, Back | 60 s: a new worker elaborated ZetaAppendix again | ZetaAppendix's own worker (same pid) shows ✓ with its 25 diagnostics at the first probe, 0.3 s after the tab changed; ✓ with the same pid at 1 s and 5 s (`runs/jump-1.txt`) | 8.9–11.4 |
| Forward to ZetaBounds.lean, then 10 tab switches between the two | each a full elaboration | every switch reaches the other kept worker, ✓ (`runs/jump-1.txt`) | 8.9–11.4 |
| Ten switches between two checked tabs, the label probed every 50 ms (`steps/switch.txt`) | a full elaboration each | the target's worker shows ✓ 150–220 ms after the switch (the old label for one frame, `⟳` for at most 100 ms while the switch runs); no progress line (`⟳ L…`) after any switch, 0 re-elaborations in 10 switches (`runs/switch.txt`) | 13–15 |
| Split: ZetaBounds in the first group, Wiener.lean in the second, 10 focus changes | focus back to the first group ended Wiener's worker | both workers kept; each focus change shows the other group's worker ✓ (`runs/jump-1.txt`) | 8.9–11.4 |

VS Code's reference (`docs/qa/round8/parity/VSCODE.md`): 0 re-elaborations in 10 tab switches.

## The 20-file script and memory

`steps/memory.txt`: SCALE-PNT's 20 files opened in turn (Go to File, 2 s apart), then
`Rectangle.lean` again. Distinct worker processes over the whole run (`ps.txt`): **20, one per
file, none replaced** (`runs/memory-20-worker-pids.txt`); Rectangle.lean again reused its worker.
At each mark the shown file was checked and the others had a minute; the status bar's list
(`probe workers`, the watchdogs' samples) against `ps` taken by the runner at the same moment
(`runs/memory-20*.txt`):

| Open tabs | Workers (status bar) | Total, status bar | Total, `ps` | Difference | Per worker, largest difference | Load |
|---|---|---|---|---|---|---|
| 2 | 2 | 3,038 MB | 3,038 MB | 0 % | 0 MB | 40.8 |
| 5 | 5 | 7,307 MB | 7,307 MB | 0 % | 0 MB | 35.4 |
| 10 | 10 | 14,088 MB | 14,088 MB | 0 % | 0 MB | 35.5 |
| 20 | 20 | 29,690 MB | 29,690 MB | 0 % | 0 MB | 17.4 |

Per worker, the files of this script took 1.0–1.8 GB each once checked (they import parts of
Mathlib); ZetaAppendix.lean took 3.9–4.0 GB and Wiener.lean 3.2 GB (`runs/jump-1.txt`). An earlier
10-tab run gave the same figures (`runs/memory-10*.txt`).

## A worker killed during a re-elaboration (SCALE-PNT-9)

`steps/restart.txt` (`runs/restart.txt`, `runs/restart-kill.txt`), load 15.7: ZetaAppendix.lean
checked (25 diagnostics), a space typed at 79:26, and the worker killed 20 s into the
re-elaboration (at line 746). Lean reports a re-elaboration progressively, so at that moment the
document showed the diagnostics of the part checked again so far (1).

| | Before (SCALE-PNT) | With the pool |
|---|---|---|
| Diagnostics after the kill | 0 / 0 until the new worker finished | the 1 shown before the kill, kept; the label says `supervised ✗ stale`, then `⟳ stale` |
| Message | none (the error message was cleared) | `engine error: worker exited (exit code 137) (restarting in 1 s)`, then `Engine worker stopped and was restarted: the diagnostics shown are from before, until the file is checked again` |
| New worker | 1.4 s | 1.25 s (kill to the new process) |
| Unsaved edit | kept | kept (the tab dirty, the new worker elaborates the edited text) |
| End | checked | ✓ 21 s after the restart with 24 diagnostics (25 before the edit) |
