# IDEiL parity run

Commit `b15e8c45`, binary `/Users/eric/Github/IDEIL-wt-accept/.lake/build/bin/ideil-gui`, 2026-11-14 17:06. Load averages (1 min): start 2.14, feel 1.79, launch-big 1.79, launch-big-end 2.71, rok 2.71, rok-end 2.20, m10-idle 2.20, m10-burners 1.87, m10-end 10.58, m11 10.58, m11-end 5.91, end 5.91.

| Metric | Figure | IDEiL | VS Code | Target | Result | Note |
|---|---|---|---|---|---|---|
| M1 | rate: live frames/s, caret c5 | 111 /s | 117.4 | >= 90 | pass (report) | floor 90 (VS Code's rate is the goal) |
| M1 | one refresh: live frames one refresh apart, caret c5 | 76.4 % | 97.8 | >= 70 | pass (report) | floor 70 % |
| M1 | text x: document column 0 moves while the side bar keeps its width, caret c5 | 0 pt | 0 | <= 0 | PASS |  |
| M1 | side bar: editor groups' width when the side bar first changes, caret c5 | —  | 220 | <= 220 | pass (report) | none: it never changed (met) |
| M1 | rate: live frames/s, caret c200 | 116.7 /s | 117.4 | >= 90 | pass (report) | floor 90 (VS Code's rate is the goal) |
| M1 | one refresh: live frames one refresh apart, caret c200 | 77.5 % | 97.8 | >= 70 | pass (report) | floor 70 % |
| M1 | text x: document column 0 moves while the side bar keeps its width, caret c200 | 0 pt | 0 | <= 0 | PASS |  |
| M1 | side bar: editor groups' width when the side bar first changes, caret c200 | —  | 220 | <= 220 | pass (report) | none: it never changed (met) |
| M2 | notch: points per notch, 40 notches 30 ms apart | 50 pt | 50 | — | PASS |  |
| M2 | burst: points per notch, 4 x 5 notches in one frame | 50 pt | 50 | — | PASS |  |
| M2 | precise: points per GLFW step (0.1 a point; 12.5 = 1.25 a point) | 12.5 pt | 12.8 | — | PASS | owner decision 48: trackpad factor 1.25 |
| M2 | posted: every GLFW scroll event reaches the reducer | yes  | yes | == yes | PASS |  |
| M2 | monotone: offsets monotone per gesture | yes  | — | == yes | PASS |  |
| M2 | trace: a trackpad trace at 60 Hz against 120 Hz, distance off by | 0 % | — | <= 5 | PASS |  |
| M2 | rate: frames/s while a 120 Hz notch stream scrolls | 119.8 /s | 120 | >= 110 | pass (report) |  |
| M2 | latency: wheel event to swap (woken frames), median | —  | 15.8 | — | report | reported only |
| M3 | keys p95: keystroke to swap | 8.64 ms | 10.9 | <= 12 | pass (report) | 40 keys 60 ms apart (a scripted key: step start to swap); n 42 |
| M3 | keys median: keystroke to swap | 6.42 ms | 5.3 | <= 5.3 | miss (report) |  |
| M3 | p95: input to swap, exact (the input woke the idle loop) | 12.62 ms | 10.9 | <= 12 | miss (report) | n 41 |
| M3 | median: input to swap, exact | 10.88 ms | 5.3 | <= 5.3 | miss (report) |  |
| M4 | launch: exec to the first frame's swap, median | 282.94 ms | 800 | <= 800 | pass (report) | n 3; hidden instance; VS Code: process start to first contentful paint |
| M5 | text: Go to File Enter to the text drawn | 53.23 ms | 38 | <= 38 | miss (report) |  |
| M5 | elaboration: Enter to the end of elaboration (no progress line) | 16284.34 ms | 7800 | <= 8580 | miss (report) | within 10 % of VS Code |
| M7 | goals: cursor move to the goals drawn, median | 39.73 ms | 91 | <= 91 | PASS | n 10, p95 71.99; move to request 0.1-56.1 ms, engine median 4.6 ms, answer to swap median 10.0 ms |
| M8 | memory: GUI and workers, PartialSums.lean checked, infoview open (RSS sum) | 3518 MB | 5158 | <= 5158 | pass (report) | ideil-engine-rt 3274; ideil-gui 243 |
| M9 | idle CPU with the file checked (GUI and workers) | 2 % | 1.7 | <= 1 | miss (report) | inside an idle step |
| M6 | open: Go to File Enter to the text drawn | 84.6 ms | 113 | <= 1000 | pass (report) |  |
| M6 | key work: step start to the frame handed to the backend, p95 | 5.15 ms | — | <= 8 | pass (report) | n 31; VS Code key to swap p95 11.6 ms |
| M6 | far jump, C-End: the slowest frame's work | 2.52 ms | 12 | <= 8.3 | pass (report) | its input to swap 5.5 ms; VS Code: input to the first frame showing the lines |
| M6 | far jump, Go to Line: the slowest frame's work | 2.98 ms | 9 | <= 8.3 | pass (report) | its input to swap 5.6 ms; VS Code: input to the first frame showing the lines |
| M6 | far jump, scroll-bar thumb to the end: the slowest frame's work | 4.22 ms | — | <= 8.3 | pass (report) | its input to swap 6.4 ms; VS Code: input to the first frame showing the lines |
| M6 | declarations, key work at the start: p95 | 8.51 ms | — | <= 8 | miss (report) | n 15; median 5.71 ms; recovery copies on |
| M6 | declarations, key work at the middle: p95 | 6.78 ms | — | <= 8 | pass (report) | n 15; median 5.13 ms; recovery copies on |
| M6 | declarations, key work at the end: p95 | 6.53 ms | — | <= 8 | pass (report) | n 15; median 4.21 ms; recovery copies on |
| M6 | declarations, far jump, Go to Line: the slowest frame's work | 2.17 ms | 9 | <= 8.3 | pass (report) | its input to swap 5.0 ms |
| M9 | idle CPU inside an idle step (ok.lean) | 1.6 % | 7.1 | <= 1 | miss (report) | no script 1.7 %; inside a plain wait 43.9 % |
| M9 | harness: idle step minus no script, absolute | 0.1 % of a core | — | <= 0.2 | pass (report) | the scripted instance idles as a script-less one |
| M10 | goals: median goal latency beside 24 burners / idle | 1.38 x | — | <= 1.2 | miss (report) | idle 3.02 s, burners 4.16 s (n 5, 5) |
| M10 | keys: keystroke p95 beside 24 burners / without | 1.6 x | — | <= 1.2 | miss (report) | p95 8.7 -> 13.95 ms (scripted key, step start to swap) |
| M11 | elaboration: ZetaConj.lean, engine / lean with the server's options | 1.36 x | — | <= 1.2 | miss (report) | plain lean: 2.39 x; diagnostics same |
| M12 | return: switches that re-elaborated | 0  | 0 | <= 0 | pass (report) | of 4 switches (a progress line within 3 s) |
| M12 | switch: Go to File Enter to the tab drawn, max | 15.28 ms | — | <= 1000 | pass (report) | median 11.71 |
