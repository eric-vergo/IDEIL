# IDEiL parity run

Commit `375ade78+`, binary `/Users/eric/Github/IDEIL-wt-fx3/.lake/build/bin/ideil-gui`, 2026-11-13 18:00. Load averages (1 min): start 10.90, rok 10.90, rok-end 11.68, end 11.68.

| Metric | Figure | IDEiL | VS Code | Target | Result | Note |
|---|---|---|---|---|---|---|
| M1 | rate: live frames/s, caret c5 | —  | 117.4 | >= 90 | report | floor 90 (VS Code's rate is the goal) |
| M1 | one refresh: live frames one refresh apart, caret c5 | —  | 97.8 | >= 70 | report | floor 70 % |
| M1 | text x: document column 0 moves while the side bar keeps its width, caret c5 | —  | 0 | <= 0 | FAIL |  |
| M1 | side bar: editor width when the side bar first changes, caret c5 | —  | 220 | <= 220 | report |  |
| M1 | rate: live frames/s, caret c200 | —  | 117.4 | >= 90 | report | floor 90 (VS Code's rate is the goal) |
| M1 | one refresh: live frames one refresh apart, caret c200 | —  | 97.8 | >= 70 | report | floor 70 % |
| M1 | text x: document column 0 moves while the side bar keeps its width, caret c200 | —  | 0 | <= 0 | FAIL |  |
| M1 | side bar: editor width when the side bar first changes, caret c200 | —  | 220 | <= 220 | report |  |
| M2 | notch: points per notch, 40 notches 30 ms apart | —  | 50 | — | FAIL |  |
| M2 | burst: points per notch, 4 x 5 notches in one frame | —  | 50 | — | FAIL |  |
| M2 | precise: points per GLFW step (0.1 a point; 12.5 = 1.25 a point) | —  | 12.8 | — | FAIL | owner decision 48: trackpad factor 1.25 |
| M2 | posted: every GLFW scroll event reaches the reducer | —  | yes | == yes | FAIL |  |
| M2 | monotone: offsets monotone per gesture | —  | — | == yes | FAIL |  |
| M2 | trace: a trackpad trace at 60 Hz against 120 Hz, distance off by | —  | — | <= 5 | FAIL |  |
| M2 | rate: frames/s while a 120 Hz notch stream scrolls | —  | 120 | >= 110 | report |  |
| M2 | latency: wheel event to swap (woken frames), median | —  | 15.8 | — | report | reported only |
| M3 | p95: input to swap, exact (the input woke the idle loop) | —  | 10.9 | <= 12 | report |  |
| M3 | median: input to swap, exact | —  | 5.3 | <= 5.3 | report |  |
| M4 | launch: exec to the first frame's swap, median | —  | 800 | <= 800 | report | hidden instance; VS Code: process start to first contentful paint |
| M5 | text: Go to File Enter to the text drawn | 45.95 ms | 38 | <= 38 | miss (report) |  |
| M5 | elaboration: Enter to the end of elaboration (no progress line) | 15285.46 ms | 7800 | <= 8580 | miss (report) | within 10 % of VS Code |
| M7 | goals: cursor move to the goals drawn, median | 39.91 ms | 91 | <= 91 | PASS | n 10, p95 73.15; move to request 0.2-50.3 ms, engine median 4.7 ms, answer to swap median 10.0 ms |
| M8 | memory: GUI and workers, PartialSums.lean checked, infoview open (RSS sum) | 3526 MB | 5158 | <= 5158 | pass (report) | ideil-engine-rt 3279; ideil-gui 246 |
| M9 | idle CPU with the file checked (GUI and workers) | 0.7 % | 1.7 | <= 1 | pass (report) | inside an idle step |
| M6 | open: Go to File Enter to the text drawn | —  | — | — | report | probe missing: no big/big.log |
| M6 | key work: step start to the work's end, p95 | —  | — | — | report | probe missing: no big/big.log |
| M9 | idle CPU inside an idle step (ok.lean) | —  | 7.1 | <= 1 | report | no script None %; inside a plain wait None % |
| M9 | harness: idle step minus no script, absolute | —  | — | <= 0.2 | report | the scripted instance idles as a script-less one |
| M10 | goals: median goal latency beside 24 burners / idle | —  | — | <= 1.2 | report | probe missing: no m10/goals.txt |
| M10 | keys: keystroke p95 beside 24 burners / without | —  | — | <= 1.2 | report |  |
| M11 | elaboration / lean -DElab.inServer | —  | — | — | report | probe missing: parity.sh --pnt |
| M12 | return: switches that re-elaborated | 0  | 0 | <= 0 | pass (report) | of 4 switches (a progress line within 3 s) |
| M12 | switch: Go to File Enter to the tab drawn, max | 12.33 ms | — | <= 1000 | pass (report) | median 10.07 |
