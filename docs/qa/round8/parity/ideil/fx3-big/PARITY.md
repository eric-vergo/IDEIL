# IDEiL parity run

Commit `db43afa8`, binary `/Users/eric/Github/IDEIL-wt-fx3/.lake/build/bin/ideil-gui`, 2026-11-13 18:20. Load averages (1 min): start 10.79, launch-big 10.79, launch-big-end 12.60, end 12.60.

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
| M5 | text: Go to File Enter to the text drawn | —  | — | — | report | probe missing: no project copy (parity.sh --rok) |
| M5 | elaboration: Enter to the end | —  | — | — | report | probe missing: no project copy (parity.sh --rok) |
| M7 | goals: cursor move to the goals drawn, median | —  | — | — | report | not run (no project: parity.sh --rok or --only m7) |
| M8 | memory: GUI and workers | —  | — | — | report | probe missing: no project copy (parity.sh --rok) |
| M9 | idle CPU with the file checked | —  | — | — | report | probe missing: no project copy (parity.sh --rok) |
| M6 | open: Go to File Enter to the text drawn | 61.81 ms | 113 | <= 1000 | pass (report) |  |
| M6 | key work: step start to the frame handed to the backend, p95 | 4.59 ms | — | <= 8 | pass (report) | n 31; VS Code key to swap p95 11.6 ms |
| M6 | far jump, C-End: the slowest frame's work | 2.71 ms | 12 | <= 8.3 | pass (report) | its input to swap 4.7 ms; VS Code: input to the first frame showing the lines |
| M6 | far jump, Go to Line: the slowest frame's work | 2.88 ms | 9 | <= 8.3 | pass (report) | its input to swap 5.9 ms; VS Code: input to the first frame showing the lines |
| M6 | far jump, scroll-bar thumb to the end: the slowest frame's work | 4.09 ms | — | <= 8.3 | pass (report) | its input to swap 7.6 ms; VS Code: input to the first frame showing the lines |
| M9 | idle CPU inside an idle step (ok.lean) | —  | 7.1 | <= 1 | report | no script None %; inside a plain wait None % |
| M9 | harness: idle step minus no script, absolute | —  | — | <= 0.2 | report | the scripted instance idles as a script-less one |
| M10 | goals: median goal latency beside 24 burners / idle | —  | — | <= 1.2 | report | probe missing: no m10/goals.txt |
| M10 | keys: keystroke p95 beside 24 burners / without | —  | — | <= 1.2 | report |  |
| M11 | elaboration / lean -DElab.inServer | —  | — | — | report | probe missing: parity.sh --pnt |
| M12 | return: switches that re-elaborated | —  | 0 | <= 0 | report | probe missing: no project copy (parity.sh --rok) |
| M12 | switch: Go to File Enter to the tab drawn, max | —  | — | <= 1000 | report |  |
