# Find All References on PrimeNumberTheoremAnd

`run.sh` on an APFS copy of `/tmp/pnt7` (PrimeNumberTheoremAnd at `938912b`, 104 of 234 root modules built),
hidden background instances of `wt-en8`'s `ideil-gui` (supervised engine), load average 90 to 140 from other
agents' builds. Each run opens the declaration's file and asks for Find All References on its name about a
second after the launch, before the file is checked; `steps/*.txt` are the scripts.

| Declaration | File | Waited | Answer after the request | IDEiL rows | `.ilean` count (`scripts/ilean-refs.py`) |
|---|---|---|---|---|---|
| `RectangleBorder` | `Rectangle.lean:40` | "Finding references when the file is checked…" | 211 s | 38 in 4 files | 38 in 4 files; missing 0, extra 0 |
| `Complex.weierstrassFactor` | `Mathlib/Analysis/Complex/WeierstrassFactor.lean:52` | the same | 72 s | 167 in 13 files | 167 in 13 files; missing 0, extra 0 |
| `HolomorphicOn` | `ResidueCalcOnRectangles.lean:139` | the same | 64 s | 59 in 5 files | 59 in 5 files; missing 0, extra 0 |

The waits are the engine's start (Lake's `setup-file` timed out once at that load) and the file's check, not the
search: the `.ilean` part took 74–127 ms for these three declarations on the same copy at load 60–80. The final
message in each run: `N references in K files (Enter jumps); 130 modules not built (their uses are missing)`.
Compared as `<file>:<line>` multisets; `*-refs.txt` are the `probe refs` values, `shots/` the last frames.

Before the package: the request during the check answered "No references found"
(`docs/research/round7/SCALE-PNT.md`, SCALE-PNT-4), and the rows were this file's only.
