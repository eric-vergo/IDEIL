# IDEiL parity run

Commit `cacd972b`, binary `/Users/eric/Github/IDEIL-wt-fe9/.lake/build/bin/ideil-gui`, 2026-11-13 03:49. Load averages (1 min): start 21.31, feel 30.24, end 30.62.

| Metric | Figure | IDEiL | VS Code | Target | Result | Note |
|---|---|---|---|---|---|---|
| M1 | rate: live frames/s, caret c5 | 116.5 /s | 117.4 | >= 90 | pass (report) | floor 90 (VS Code's rate is the goal) |
| M1 | one refresh: live frames one refresh apart, caret c5 | 76.4 % | 97.8 | >= 70 | pass (report) | floor 70 % |
| M1 | text x: document column 0 moves while the side bar keeps its width, caret c5 | 0 pt | 0 | <= 0 | pass (report) |  |
| M1 | side bar: editor width when the side bar first changes, caret c5 | —  | 220 | <= 220 | report | none: it never changed |
| M1 | rate: live frames/s, caret c200 | 106.8 /s | 117.4 | >= 90 | pass (report) | floor 90 (VS Code's rate is the goal) |
| M1 | one refresh: live frames one refresh apart, caret c200 | 85.4 % | 97.8 | >= 70 | pass (report) | floor 70 % |
| M1 | text x: document column 0 moves while the side bar keeps its width, caret c200 | 0 pt | 0 | <= 0 | pass (report) |  |
| M1 | side bar: editor width when the side bar first changes, caret c200 | —  | 220 | <= 220 | report | none: it never changed |
| M2 | notch: points per notch, 40 notches 30 ms apart | 50 pt | 50 | — | PASS |  |
| M2 | burst: points per notch, 4 x 5 notches in one frame | 50 pt | 50 | — | PASS |  |
| M2 | precise: points per GLFW step (0.1 a point; 12.5 = 1.25 a point) | 12.5 pt | 12.8 | — | PASS | owner decision 48: trackpad factor 1.25 |
| M2 | posted: every GLFW scroll event reaches the reducer | yes  | yes | == yes | PASS |  |
| M2 | monotone: offsets monotone per gesture | yes  | — | == yes | PASS |  |
| M2 | rate: frames/s while a 120 Hz notch stream scrolls | 52 /s | 120 | >= 110 | miss (report) |  |
| M2 | latency: wheel event to swap (woken frames), median | —  | 15.8 | — | report | reported only |
| M3 | p95: input to swap, exact (the input woke the idle loop) | 51.47 ms | 10.9 | <= 12 | miss (report) | n 17 |
| M3 | median: input to swap, exact | 20.96 ms | 5.3 | <= 5.3 | miss (report) |  |
| M4 | launch: exec to the first frame's swap, median | —  | 800 | <= 800 | report | hidden instance; VS Code: process start to first contentful paint |
| M5 | text: Go to File Enter to the text drawn | —  | — | — | report | probe missing: no project copy (parity.sh --rok) |
| M5 | elaboration: Enter to the end | —  | — | — | report | probe missing: no project copy (parity.sh --rok) |
| M7 | goals: cursor move to the goals drawn, median | —  | — | — | report | probe missing: no project copy (parity.sh --rok) |
| M8 | memory: GUI and workers | —  | — | — | report | probe missing: no project copy (parity.sh --rok) |
| M9 | idle CPU with the file checked | —  | — | — | report | probe missing: no project copy (parity.sh --rok) |
| M6 | open: Go to File Enter to the text drawn | —  | — | — | report | probe missing: no big/big.log |
| M6 | key work: step start to the work's end, p95 | —  | — | — | report | probe missing: no big/big.log |
| M9 | idle CPU inside an idle step (ok.lean) | 3.4 % | 7.1 | <= 1 | miss (report) | no script 5.0 %; inside a plain wait 29.6 % |
| M9 | harness: idle step minus no script, absolute | 1.6 % of a core | — | <= 0.2 | miss (report) | the scripted instance idles as a script-less one |
| M10 | goals: median goal latency beside 24 burners / idle | —  | — | <= 1.2 | report | probe missing: no m10/goals.txt |
| M10 | keys: keystroke p95 beside 24 burners / without | —  | — | <= 1.2 | report |  |
| M11 | elaboration / lean -DElab.inServer | —  | — | — | report | probe missing: parity.sh --pnt |
| M12 | return: switches that re-elaborated | —  | 0 | <= 0 | report | probe missing: no project copy (parity.sh --rok) |
| M12 | switch: Go to File Enter to the tab drawn, max | —  | — | <= 1000 | report |  |
