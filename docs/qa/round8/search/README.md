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
| `queries.log`, `goto.log`, `first-hit.log` | the runs' probe, expect and trace lines |

## Results

| Check | Before (SCALE-PNT) | After |
|---|---|---|
| `\chapter` (inputs take the text as typed) | `χapter`, 0 hits | `\chapter`, 10 hits (truth 10 in 1 file) |
| `^theorem\s` (regular expression) | 2,000 (the cap) | 3,954 (truth 3,954 in 195 files) |
| `\$[^$]+\$`, `simp`, `zeta` | 2,000 each | 6,808, 9,636, 3,606 (= truth) |
| the other queries of `search.txt` | riemannZeta 1,341, ζ 729, ‖·‖ 6, term 389, the zeta regex 265 | unchanged (= truth) |
| Go to File, query and Enter in one frame | the picker closed, nothing opened | 10 of 10 files opened in each of 10 runs |

The load average during these runs was 65 to 127 (15 to 20 agents on the machine); the counts do not
depend on it. The first-hit timing is in the next section.

## The first `simp` hit against a tenth of the files

See `first-hit.log`.
