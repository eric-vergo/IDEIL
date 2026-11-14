# IDEiL parity run

Commit `9e5ab6b3`, binary `/Users/eric/Github/IDEIL-wt-qa2/.lake/build/bin/ideil-gui`, 2026-11-14 06:43. Load averages (1 min): start 15.43, feel 9.62, end 9.62.

| Metric | Figure | IDEiL | VS Code | Target | Result | Note |
|---|---|---|---|---|---|---|
| M1 | rate: live frames/s, caret c5 | 117.8 /s | 117.4 | >= 90 | pass (report) | floor 90 (VS Code's rate is the goal) |
| M1 | one refresh: live frames one refresh apart, caret c5 | 75.3 % | 97.8 | >= 70 | pass (report) | floor 70 % |
| M1 | text x: document column 0 moves while the side bar keeps its width, caret c5 | 0 pt | 0 | <= 0 | PASS |  |
| M1 | side bar: editor groups' width when the side bar first changes, caret c5 | —  | 220 | <= 220 | pass (report) | none: it never changed (met) |
| M1 | rate: live frames/s, caret c200 | 113.1 /s | 117.4 | >= 90 | pass (report) | floor 90 (VS Code's rate is the goal) |
| M1 | one refresh: live frames one refresh apart, caret c200 | 79.8 % | 97.8 | >= 70 | pass (report) | floor 70 % |
| M1 | text x: document column 0 moves while the side bar keeps its width, caret c200 | 0 pt | 0 | <= 0 | PASS |  |
| M1 | side bar: editor groups' width when the side bar first changes, caret c200 | —  | 220 | <= 220 | pass (report) | none: it never changed (met) |
| M2 | notch: points per notch, 40 notches 30 ms apart | 50 pt | 50 | — | PASS |  |
| M2 | burst: points per notch, 4 x 5 notches in one frame | 50 pt | 50 | — | PASS |  |
| M2 | precise: points per GLFW step (0.1 a point; 12.5 = 1.25 a point) | 12.5 pt | 12.8 | — | PASS | owner decision 48: trackpad factor 1.25 |
| M2 | posted: every GLFW scroll event reaches the reducer | yes  | yes | == yes | PASS |  |
| M2 | monotone: offsets monotone per gesture | yes  | — | == yes | PASS |  |
| M2 | trace: a trackpad trace at 60 Hz against 120 Hz, distance off by | 0 % | — | <= 5 | PASS |  |
| M2 | rate: frames/s while a 120 Hz notch stream scrolls | 116 /s | 120 | >= 110 | pass (report) |  |
| M2 | latency: wheel event to swap (woken frames), median | 4.94 ms | 15.8 | — | report | reported only |
| M3 | p95: input to swap, exact (the input woke the idle loop) | 10.74 ms | 10.9 | <= 12 | pass (report) | n 53 |
| M3 | median: input to swap, exact | 5.97 ms | 5.3 | <= 5.3 | miss (report) |  |
| M4 | launch: exec to the first frame's swap, median | —  | 800 | <= 800 | not run | not run (part launch not selected) |
| M5 | text: Go to File Enter to the text drawn | —  | — | — | not run | not run (part rok not selected) |
| M5 | elaboration: Enter to the end | —  | — | — | not run | not run (part rok not selected) |
| M7 | goals: cursor move to the goals drawn, median | —  | — | — | not run | not run (part rok or m7 not selected) |
| M8 | memory: GUI and workers | —  | — | — | not run | not run (part rok not selected) |
| M9 | idle CPU with the file checked | —  | — | — | not run | not run (part rok not selected) |
| M6 | open: Go to File Enter to the text drawn | —  | — | — | not run | not run (part big not selected) |
| M6 | key work: step start to the work's end, p95 | —  | — | — | not run | not run (part big not selected) |
| M9 | idle CPU inside an idle step (ok.lean) | 0.5 % | 7.1 | <= 1 | pass (report) | no script 0.6 %; inside a plain wait 31.7 % |
| M9 | harness: idle step minus no script, absolute | 0.1 % of a core | — | <= 0.2 | pass (report) | the scripted instance idles as a script-less one |
| M10 | goals: median goal latency beside 24 burners / idle | —  | — | <= 1.2 | not run | not run (part m10 not selected) |
| M10 | keys: keystroke p95 beside 24 burners / without | —  | — | <= 1.2 | not run | not run (part m10 not selected) |
| M11 | elaboration / lean -DElab.inServer | —  | — | — | not run | not run (part m11 not selected) |
| M12 | return: switches that re-elaborated | —  | 0 | <= 0 | not run | not run (part rok not selected) |
| M12 | switch: Go to File Enter to the tab drawn, max | —  | — | <= 1000 | not run | not run (part rok not selected) |
