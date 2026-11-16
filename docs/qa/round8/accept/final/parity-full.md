# IDEiL parity run

Commit `c63d67de`, binary `/Users/eric/Github/IDEIL-wt-accept8/.lake/build/bin/ideil-gui`, 2026-11-16 12:11. Load averages (1 min): start 2.36, feel 1.52, launch-big 1.52, launch-big-end 2.50, rok 2.50, rok-end 2.64, m10-idle 2.64, m10-burners 4.28, m10-end 9.09, m11 9.09, m11-end 5.57, end 5.57.

| Metric | Figure | IDEiL | VS Code | Target | Result | Note |
|---|---|---|---|---|---|---|
| M1 | rate: live frames/s, caret c5 | 122 /s | 117.4 | >= 45 | pass (report) | floor three quarters of the display's 60 Hz (VS Code's rate, at 120 Hz, is the goal) |
| M1 | one refresh: live frames one refresh apart, caret c5 | 100 % | 97.8 | >= 70 | pass (report) | floor 70 % |
| M1 | text x: document column 0 moves while the side bar keeps its width, caret c5 | 0 pt | 0 | <= 0 | PASS |  |
| M1 | side bar: editor groups' width when the side bar first changes, caret c5 | —  | 220 | <= 220 | pass (report) | none: it never changed (met) |
| M1 | rate: live frames/s, caret c200 | 122.7 /s | 117.4 | >= 45 | pass (report) | floor three quarters of the display's 60 Hz (VS Code's rate, at 120 Hz, is the goal) |
| M1 | one refresh: live frames one refresh apart, caret c200 | 100 % | 97.8 | >= 70 | pass (report) | floor 70 % |
| M1 | text x: document column 0 moves while the side bar keeps its width, caret c200 | 0 pt | 0 | <= 0 | PASS |  |
| M1 | side bar: editor groups' width when the side bar first changes, caret c200 | —  | 220 | <= 220 | pass (report) | none: it never changed (met) |
| M2 | notch: points per notch, 40 notches 30 ms apart | 50 pt | 50 | — | PASS |  |
| M2 | burst: points per notch, 4 x 5 notches in one frame | 50 pt | 50 | — | PASS |  |
| M2 | precise: points per GLFW step (0.1 a point; 12.5 = 1.25 a point) | 12.5 pt | 12.8 | — | PASS | owner decision 48: trackpad factor 1.25 |
| M2 | posted: every GLFW scroll event reaches the reducer | yes  | yes | == yes | PASS |  |
| M2 | monotone: offsets monotone per gesture | yes  | — | == yes | PASS |  |
| M2 | trace: a trackpad trace at 60 Hz against 120 Hz, distance off by | 0 % | — | <= 5 | PASS |  |
| M2 | rate: frames/s while a 120 Hz notch stream scrolls | 59.8 /s | 120 | >= 55 | pass (report) | floor 11/12 of the display's 60 Hz |
| M2 | latency: wheel event to swap (woken frames), median | —  | 15.8 | — | report | reported only |
| M3 | keys p95: keystroke to swap | 9.19 ms | 10.9 | <= 12 | pass (report) | 40 keys 60 ms apart (a scripted key: step start to swap); n 42 |
| M3 | keys median: keystroke to swap | 7.99 ms | 5.3 | <= 5.3 | miss (report) |  |
| M3 | p95: input to swap, exact (the input woke the idle loop) | 12.72 ms | 10.9 | <= 12 | miss (report) | n 39 |
| M3 | median: input to swap, exact | 10.88 ms | 5.3 | <= 5.3 | miss (report) |  |
| M4 | launch: exec to the first frame's swap, median | —  | 800 | <= 800 | report | hidden instance; VS Code: process start to first contentful paint |
| M5 | text: Go to File Enter to the text drawn | 15.87 ms | 38 | <= 38 | pass (report) |  |
| M5 | elaboration, the first open: Enter to the end of elaboration (no progress line) | 16072.45 ms | 16000 | <= 17600 | pass (report) | within 10 % of VS Code's first open |
| M5 | elaboration, a later open (the tab closed between): Enter to the end of elaboration | 3815.18 ms | 7800 | <= 8580 | pass (report) | within 10 % of VS Code's later opens |
| M7 | goals: cursor move to the goals drawn, median | 48.54 ms | 91 | <= 91 | PASS | n 10, p95 73.35; move to request 0.2-50.2 ms, engine median 4.6 ms, answer to swap median 18.4 ms |
| M8 | memory: GUI and workers, PartialSums.lean checked, infoview open (RSS sum) | 3525 MB | 5158 | <= 5158 | pass (report) | ideil-engine-rt 3278; ideil-gui 247 |
| M9 | idle CPU with the file checked (GUI and workers) | 3 % | 1.7 | <= 1 | miss (report) | inside an idle step |
| M6 | open: Go to File Enter to the text drawn | 91.22 ms | 113 | <= 1000 | pass (report) |  |
| M6 | key work: step start to the frame handed to the backend, p95 | 5.89 ms | — | <= 8 | pass (report) | n 31; VS Code key to swap p95 11.6 ms |
| M6 | far jump, C-End: the slowest frame's work | 2.72 ms | 12 | <= 8.3 | pass (report) | its input to swap 5.0 ms; VS Code: input to the first frame showing the lines |
| M6 | far jump, Go to Line: the slowest frame's work | 2.96 ms | 9 | <= 8.3 | pass (report) | its input to swap 5.2 ms; VS Code: input to the first frame showing the lines |
| M6 | far jump, scroll-bar thumb to the end: the slowest frame's work | 4.48 ms | — | <= 8.3 | pass (report) | its input to swap 6.2 ms; VS Code: input to the first frame showing the lines |
| M6 | declarations, key work at the start: p95 | 8.84 ms | — | <= 8 | miss (report) | n 15; median 5.79 ms; recovery copies on |
| M6 | declarations, key work at the middle: p95 | 7.16 ms | — | <= 8 | pass (report) | n 15; median 5.47 ms; recovery copies on |
| M6 | declarations, key work at the end: p95 | 6.55 ms | — | <= 8 | pass (report) | n 15; median 4.58 ms; recovery copies on |
| M6 | declarations, far jump, Go to Line: the slowest frame's work | 2.34 ms | 9 | <= 8.3 | pass (report) | its input to swap 7.3 ms |
| M9 | idle CPU inside an idle step (ok.lean) | 1.9 % | 7.1 | <= 1 | miss (report) | no script 2.0 %; inside a plain wait 28.7 % |
| M9 | harness: idle step minus no script, absolute | 0.1 % of a core | — | <= 0.2 | pass (report) | the scripted instance idles as a script-less one |
| M10 | goals: median goal latency beside 24 burners / idle | 1.1 x | — | <= 1.2 | pass (report) | idle 1.88 s, burners 2.06 s (n 5, 5) |
| M10 | keys: keystroke p95 beside 24 burners / without | 0.69 x | — | <= 1.2 | pass (report) | p95 10.32 -> 7.15 ms (scripted key, step start to swap) |
| M11 | elaboration: ZetaConj.lean, engine / lean with the server's options | 0.79 x | — | <= 1.2 | pass (report) | plain lean: 1.26 x; diagnostics same |
| M12 | return: switches that re-elaborated | 0  | 0 | <= 0 | pass (report) | of 4 switches (a progress line within 3 s) |
| M12 | switch: Go to File Enter to the tab drawn, max | 19.61 ms | — | <= 1000 | pass (report) | median 13.55 |
