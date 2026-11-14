# Go to Symbol in Workspace on PrimeNumberTheoremAnd

Evidence for `docs/decisions/WP7-FE16-workspace-symbols.md` (SCALE-PNT-10), on an APFS copy of `/tmp/pnt7`
(PrimeNumberTheoremAnd at `938912b`, toolchain 4.35.0), with this branch's test build of `ideil-gui` on hidden
background instances (`docs/qa/round7/tools/qa2_run.sh`, `IDEIL_GUI_TRACE=1` for the `wsy` lines) and the index
probe `ideil-engine-test --workspace-symbols`. Shared machine: the load average is given with each number.

## The scripts

    QA2=/tmp/fe16-qa ENV=IDEIL_GUI_TRACE=1 BIN=.lake/build/bin/ideil-gui \
      bash docs/qa/round7/tools/qa2_run.sh never docs/qa/round8/workspace-symbols/steps/never-opened.txt <copy>/README.md
    QA2=/tmp/fe16-qa ENV=IDEIL_GUI_TRACE=1 BIN=.lake/build/bin/ideil-gui \
      bash docs/qa/round7/tools/qa2_run.sh engine docs/qa/round8/workspace-symbols/steps/with-engine.txt \
      <copy>/PrimeNumberTheoremAnd/Auxiliary.lean

| Script | Result (load 4-17) |
|---|---|
| `steps/never-opened.txt` (README.md open, no engine): Cmd-T, `Complex.weierstrassFactor`, Enter; Cmd-T, `riemannZeta`, Enter | 8 of 8 expects: `WeierstrassFactor.lean` (never opened) at 52:5, the name; Mathlib's `RiemannZeta.lean` at 121:5, read-only |
| `steps/with-engine.txt` (a Lean file open, its supervised worker running): Go ▸ Go to Symbol in Workspace…, `zeta`, the row `104 modules not built: their symbols are missing`, Esc (cursor still 1:1), Cmd-T, `RectangleBorder`, Enter | 7 of 7 expects: `Rectangle.lean` at 40:5, `def RectangleBorder (z w : ℂ) : Set ℂ :=` |

## Times

The index: 11,805 built modules (the project's, its packages', the toolchain's), 361,860 declarations.

| What | Measured |
|---|---|
| Load, first read of the `.ilean` files (cold page cache) | 3.4 s (load 8), 5.4 s (load 13) |
| Load, warm page cache, under the timing lock | 1.36, 1.63, 1.70 s (load 5.6-6.4) |
| Load in the GUI (`wsy ev=load`) | 0.94-3.8 s (load 4-17) |
| A refresh that finds nothing changed (11,805 stats) | 157-280 ms |
| Queries, under the timing lock, 3 runs each (`a`, `z`, `ze`, `zeta`, `riemannZeta`, `weierstrass`, `Complex.weierstrassFactor`, `Nat.add_comm`, `tendsto`, `IsBigO`, `sum_`, `HolomorphicOn`) | 6-108 ms; worst `a` (one letter, 1,000 hits) 86-108 ms; every other query at most 54 ms (load 5.6-6.4) |
| Queries in the GUI (`wsy ev=query`) | 5-19 ms (load 4-17) |
| The answer's row on screen after the answer (gui.log stamps) | 57-110 ms (frame pacing of a hidden instance) |

## The missing-modules row

`/tmp/pnt7` has the default target built: 130 of the project's source modules have no `.ilean` file, and the row
said `130 modules not built`. They are the 104 of `docs/research/round7/s1/unbuilt-modules.txt` (the modules that do
not build on the pinned Mathlib) plus 26 that build but are outside the default target. With those 26 built on the
copy (`lake build` of the 26 names, 6 minutes), the row says `104 modules not built: their symbols are missing`, and
the list of modules behind it (`ideil-engine-test --workspace-symbols <copy> --unbuilt`) is identical to the file's.
