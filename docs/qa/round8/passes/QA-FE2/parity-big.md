# IDEiL parity run

Commit `f5a895b5`, binary `/Users/eric/Github/IDEIL-wt-qa/.lake/build/bin/ideil-gui`, 2026-11-14 06:06. Load averages (1 min): start 16.22, launch-big 16.22, launch-big-end 15.95, end 15.95.

| Metric | Figure | IDEiL | VS Code | Target | Result | Note |
|---|---|---|---|---|---|---|
| M1 | rate: live frames/s, caret c5 | —  | 117.4 | >= 90 | not run | not run (part feel not selected) |
| M1 | one refresh: live frames one refresh apart, caret c5 | —  | 97.8 | >= 70 | not run | not run (part feel not selected) |
| M1 | text x: document column 0 moves while the side bar keeps its width, caret c5 | —  | 0 | <= 0 | not run | not run (part feel not selected) |
| M1 | side bar: editor groups' width when the side bar first changes, caret c5 | —  | 220 | <= 220 | not run | not run (part feel not selected) |
| M1 | rate: live frames/s, caret c200 | —  | 117.4 | >= 90 | not run | not run (part feel not selected) |
| M1 | one refresh: live frames one refresh apart, caret c200 | —  | 97.8 | >= 70 | not run | not run (part feel not selected) |
| M1 | text x: document column 0 moves while the side bar keeps its width, caret c200 | —  | 0 | <= 0 | not run | not run (part feel not selected) |
| M1 | side bar: editor groups' width when the side bar first changes, caret c200 | —  | 220 | <= 220 | not run | not run (part feel not selected) |
| M2 | notch: points per notch, 40 notches 30 ms apart | —  | 50 | — | not run | not run (part feel not selected) |
| M2 | burst: points per notch, 4 x 5 notches in one frame | —  | 50 | — | not run | not run (part feel not selected) |
| M2 | precise: points per GLFW step (0.1 a point; 12.5 = 1.25 a point) | —  | 12.8 | — | not run | not run (part feel not selected) |
| M2 | posted: every GLFW scroll event reaches the reducer | —  | yes | == yes | not run | not run (part feel not selected) |
| M2 | monotone: offsets monotone per gesture | —  | — | == yes | not run | not run (part feel not selected) |
| M2 | trace: a trackpad trace at 60 Hz against 120 Hz, distance off by | —  | — | <= 5 | not run | not run (part feel not selected) |
| M2 | rate: frames/s while a 120 Hz notch stream scrolls | —  | 120 | >= 110 | not run | not run (part feel not selected) |
| M2 | latency: wheel event to swap (woken frames), median | —  | 15.8 | — | not run | not run (part feel not selected) |
| M3 | p95: input to swap, exact (the input woke the idle loop) | —  | 10.9 | <= 12 | not run | not run (part feel not selected) |
| M3 | median: input to swap, exact | —  | 5.3 | <= 5.3 | not run | not run (part feel not selected) |
| M4 | launch: exec to the first frame's swap, median | —  | 800 | <= 800 | not run | not run (part launch not selected) |
| M5 | text: Go to File Enter to the text drawn | —  | — | — | not run | not run (part rok not selected) |
| M5 | elaboration: Enter to the end | —  | — | — | not run | not run (part rok not selected) |
| M7 | goals: cursor move to the goals drawn, median | —  | — | — | not run | not run (part rok or m7 not selected) |
| M8 | memory: GUI and workers | —  | — | — | not run | not run (part rok not selected) |
| M9 | idle CPU with the file checked | —  | — | — | not run | not run (part rok not selected) |
| M6 | open: Go to File Enter to the text drawn | 68.3 ms | 113 | <= 1000 | pass (report) |  |
| M6 | key work: step start to the frame handed to the backend, p95 | 5.73 ms | — | <= 8 | pass (report) | n 31; VS Code key to swap p95 11.6 ms |
| M6 | far jump, C-End: the slowest frame's work | 3.24 ms | 12 | <= 8.3 | pass (report) | its input to swap 7.0 ms; VS Code: input to the first frame showing the lines |
| M6 | far jump, Go to Line: the slowest frame's work | 3.08 ms | 9 | <= 8.3 | pass (report) | its input to swap 6.1 ms; VS Code: input to the first frame showing the lines |
| M6 | far jump, scroll-bar thumb to the end: the slowest frame's work | 3.98 ms | — | <= 8.3 | pass (report) | its input to swap 8.8 ms; VS Code: input to the first frame showing the lines |
| M9 | idle CPU inside an idle step (ok.lean) | —  | 7.1 | <= 1 | not run | not run (part feel not selected) |
| M9 | harness: idle step minus no script, absolute | —  | — | <= 0.2 | not run | not run (part feel not selected) |
| M10 | goals: median goal latency beside 24 burners / idle | —  | — | <= 1.2 | not run | not run (part m10 not selected) |
| M10 | keys: keystroke p95 beside 24 burners / without | —  | — | <= 1.2 | not run | not run (part m10 not selected) |
| M11 | elaboration / lean -DElab.inServer | —  | — | — | not run | not run (part m11 not selected) |
| M12 | return: switches that re-elaborated | —  | 0 | <= 0 | not run | not run (part rok not selected) |
| M12 | switch: Go to File Enter to the tab drawn, max | —  | — | <= 1000 | not run | not run (part rok not selected) |
