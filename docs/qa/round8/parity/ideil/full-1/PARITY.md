# IDEiL parity run

Commit `aa02598f`, binary `/Users/eric/Github/IDEIL-wt-fe2/.lake/build/bin/ideil-gui`, 2026-11-13 02:47. Load averages (1 min): start 47.94, rok 47.94, rok-end 64.50, m10-idle 64.46, m10-burners 45.27, m10-end 51.51, m11 51.51, m11-end 25.09, end 25.09.

| Metric | Figure | IDEiL | VS Code | Target | Result | Note |
|---|---|---|---|---|---|---|
| M1 | rate: live frames/s, caret c5 | —  | 117.4 | >= 90 | report | floor 90 (VS Code's rate is the goal) |
| M1 | one refresh: live frames one refresh apart, caret c5 | —  | 97.8 | >= 70 | report | floor 70 % |
| M1 | text x: document column 0 moves while the side bar keeps its width, caret c5 | —  | 0 | <= 0 | report |  |
| M1 | side bar: editor width when the side bar first changes, caret c5 | —  | 220 | <= 220 | report |  |
| M1 | rate: live frames/s, caret c200 | —  | 117.4 | >= 90 | report | floor 90 (VS Code's rate is the goal) |
| M1 | one refresh: live frames one refresh apart, caret c200 | —  | 97.8 | >= 70 | report | floor 70 % |
| M1 | text x: document column 0 moves while the side bar keeps its width, caret c200 | —  | 0 | <= 0 | report |  |
| M1 | side bar: editor width when the side bar first changes, caret c200 | —  | 220 | <= 220 | report |  |
| M2 | notch: points per notch, 40 notches 30 ms apart | —  | 50 | — | FAIL |  |
| M2 | burst: points per notch, 4 x 5 notches in one frame | —  | 50 | — | FAIL |  |
| M2 | precise: points per GLFW step (0.1 a point; 12.5 = 1.25 a point) | —  | 12.8 | — | FAIL | owner decision 48: trackpad factor 1.25 |
| M2 | posted: every GLFW scroll event reaches the reducer | —  | yes | == yes | FAIL |  |
| M2 | monotone: offsets monotone per gesture | —  | — | == yes | FAIL |  |
| M2 | rate: frames/s while a 120 Hz notch stream scrolls | —  | 120 | >= 110 | report |  |
| M2 | latency: wheel event to swap (woken frames), median | —  | 15.8 | — | report | reported only |
| M3 | p95: input to swap, exact (the input woke the idle loop) | —  | 10.9 | <= 12 | report |  |
| M3 | median: input to swap, exact | —  | 5.3 | <= 5.3 | report |  |
| M4 | launch: exec to the first frame's swap, median | —  | 800 | <= 800 | report | hidden instance; VS Code: process start to first contentful paint |
| M5 | text: Go to File Enter to the text drawn | 98.76 ms | 38 | <= 38 | miss (report) |  |
| M5 | elaboration: Enter to the end of elaboration (no progress line) | 111753.59 ms | 7800 | <= 8580 | miss (report) | within 10 % of VS Code |
| M7 | goals: cursor move to the goals drawn, median | 254.06 ms | 91 | <= 91 | miss (report) | n 10, p95 289.16 |
| M8 | memory: GUI and workers, PartialSums.lean checked, infoview open (RSS sum) | 1891 MB | 5158 | <= 5158 | pass (report) | ideil-engine 1672; ideil-gui 218 |
| M9 | idle CPU with the file checked (GUI and workers) | 0.6 % | 1.7 | <= 1 | pass (report) | inside an idle step |
| M6 | open: Go to File Enter to the text drawn | —  | — | — | report | probe missing: no big/big.log |
| M6 | key work: step start to the work's end, p95 | —  | — | — | report | probe missing: no big/big.log |
| M9 | idle CPU inside an idle step (ok.lean) | —  | 7.1 | <= 1 | report | no script None %; inside a plain wait None % |
| M9 | harness: idle step minus no script, absolute | —  | — | <= 0.2 | report | the scripted instance idles as a script-less one |
| M10 | goals: median goal latency beside 24 burners / idle | 0.21 x | — | <= 1.2 | pass (report) | idle 41.18 s, burners 8.65 s (n 5, 5) |
| M10 | keys: keystroke p95 beside 24 burners / without | 0.64 x | — | <= 1.2 | pass (report) | p95 19.0 -> 12.16 ms (scripted key, step start to swap) |
| M11 | elaboration: ZetaConj.lean, engine / lean with the server's options | 1.46 x | — | <= 1.2 | miss (report) | plain lean: 2.0 x; diagnostics same |
| M12 | return: re-elaborations after a tab switch | —  | 0 | <= 0 | report | probe missing: EN6 (kept workers) not merged |
