# Search box and pickers at scale: evidence

Hidden background instances of the branch's `ideil-gui` on an APFS copy of `/tmp/pnt7`
(PrimeNumberTheoremAnd at `938912b`, 281 files in the search's walk), launched through
`docs/research/round7/s1/gui.sh` (isolated home and settings, stderr stamped in ms since launch,
`IDEIL_GUI_TRACE=1`), with `README.md` open (no Lean worker). Ground truth:
`python3 -I docs/research/round7/s1/search_truth.py` on the same copy (`truth.txt`).

| File | What |
|---|---|
| `steps/queries.txt` | the scale test's ten Find in Files queries, typed as in `docs/research/round7/s1/search.txt` |
| `steps/goto.txt` | Go to File: ten files, each query and Enter in one frame; before every open but the first, F5 in the picker rescans, so each Enter races the workspace scan |
| `steps/first_hit.txt` | a whole-project `simp` search, the first frame with a hit against the job's `fts` trace lines |
| `queries.log`, `goto.log`, `first-hit.log`, `truth.txt` | the runs' probe, expect and trace lines; the ground truth |

## Results

| Check | Before (SCALE-PNT) | After |
|---|---|---|
| `\chapter` (inputs take the text as typed) | `χapter`, 0 hits | `\chapter`, 10 hits (truth 10 in 1 file) |
| `^theorem\s` (regular expression) | 2,000 (the cap) | 3,954 (truth 3,954 in 195 files) |
| `\$[^$]+\$`, `simp`, `zeta` | 2,000 each | 6,808, 9,636, 3,606 (= truth) |
| the other queries of `search.txt` | riemannZeta 1,341, ζ 729, ‖·‖ 6, term 389, the zeta regex 265 | unchanged (= truth) |
| Go to File, query and Enter in one frame | the picker closed, nothing opened | 10 of 10 files opened in each of 10 runs |

The load average during these runs was 65 to 127 (15 to 20 agents on the machine); the counts do not
depend on it. The Go to File runs show that each file opened; they do not show whether a given Enter
came before the scan's answer (the stub test `SearchScale` "FE15 query, Enter and scan in one frame"
fixes that order and fails on the parent).

## The first `simp` hit against a tenth of the files

Five runs of `steps/first_hit.txt` under the machine-wide timing lock (load average 35 to 40 from
other agents). The `ft` lines (the frame trace) and the job's `fts` lines read the same clock; the
first frame with a hit is the last `ft` line before `expect ok: search !~ simp 0` (the probe reads
the state of the frame drawn last). `first-hit.log` has the lines and each run's figures.

| Run | first batch | first hit drawn | a tenth (29 of 281 files) searched | search done | frames while streaming |
|---|---|---|---|---|---|
| 11 | file 17, 0 ms | 24.9 ms, at 17 files | 47.7 ms | 691 ms | 41, median 16.8 ms, max 22.8 |
| 12 | file 17, 0 ms | 25.1 ms, at 17 files | 47.7 ms | 687 ms | 40, median 16.8 ms, max 20.9 |
| 13 | file 17, 0 ms | 26.6 ms, at 17 files | 49.6 ms | 663 ms | 39, median 16.8 ms, max 20.4 |
| 14 | file 17, 0 ms | 26.3 ms, at 17 files | 48.8 ms | 666 ms | 38, median 16.8 ms, max 28.1 |
| 15 | file 17, 0 ms | 29.3 ms, at 17 files | 50.9 ms | 663 ms | 39, median 16.8 ms, max 22.6 |

The first hit is in the 17th file of the walk (`PULL_REQUEST_STYLE.md`), so a tenth (29 files) leaves
a margin of twelve files. The first batch waits (at most 100 ms) until the loop has drawn the frame
after it (`pushStreamedShown`): without that wait, three earlier runs (load 68) drew the first hit
at 21, 21 and 31 files, one of them after the tenth, since the loop picks the batch up only at its
next wake. The wait costs the search about one frame. The search job alone (a temporary benchmark,
not kept) took the same time with and without batches: 3.3 / 3.4, 3.0 / 3.6, 3.2 / 2.5 s at load 67.
