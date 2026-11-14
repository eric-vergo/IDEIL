# SC1: the scale re-measure on PrimeNumberTheoremAnd (in part)

The end-of-round re-measure of `docs/research/round7/SCALE-PNT.md`'s catalogue, run after the final acceptance
(`docs/qa/round8/accept/`, run 2) on main `b15e8c45`, on an APFS copy of `/tmp/pnt7` (PrimeNumberTheoremAnd at
`938912b`, built, Mathlib `56a00585`), with hidden test-build instances and no other agent running. SC1 was not
run as a package (`docs/PLAN-7.md` section 3.13): only the items below were measured. Each figure is given with
the load average of its stretch (1-minute average on 24 cores).

## What was measured

| Catalogue row | Then (SCALE-PNT) | Now | Load | Verdict |
|---|---|---|---|---|
| SCALE-PNT-1: elaboration against `lean` on large files | 3.3–3.4 × (ZetaAppendix 62–69 s against 18–21 s; Wiener 29 s against 9 s) | `scripts/elab-parity.sh --gate`, 5 runs: wall time against `lean` run with the language server's options 0.99 × (Wiener 11.3 s), 0.95 × (Erdos392 21.4 s), 0.86 × (ZetaAppendix 21.4 s); diagnostics the same; `GATE PASS`. In the GUI the first check of ZetaAppendix took 23.5 s from launch | 1.5–11.4 (elab-parity); 5.1–7.1 (GUI) | fixed (EN5, EN7, EN9) |
| SCALE-PNT-2: a switch to another project file elaborates again | Back after Go to Definition: 24 s + 60 s of re-elaboration | jump run (`docs/research/round7/s1/steps/jump.txt`): Go to Definition into `ZetaBounds.lean`, Back to `ZetaAppendix.lean`: checked again 0.25 s after the Back, by the same worker (its pid unchanged); into Mathlib (read-only) and Back: the same; the parity run's M12: 0 re-elaborations in 4 switches | 5.1–7.1 | fixed (EN6) |
| SCALE-PNT-3: worker memory against `lean` | 34–38 % above `lean` (budget 10 %) | elab-parity: 1.00 × on all three files (3,099 / 4,576 / 4,018 MB against 3,091 / 4,584 / 4,024 MB) | 1.5–11.4 | fixed (EN7) |
| Memory with many tabs (decision 33: no budget) | one worker per editor group | 20 project files opened one after the other, each checked: 5 workers 7,312 MB, 10 workers 14,159 MB, 20 workers 29,888 MB resident in total (`Lean: Show Engine Workers`, matching `ps`); the hidden tabs' workers parked | 1.5–5.6 | as decided: memory grows about 1.5 GB per open tab of this project |
| SCALE-PNT-10: workspace symbols | none | Go to Symbol in Workspace on the project (11,805 modules, 361,860 declarations, 130 unbuilt): the index loads in 0.9 s warm and 2.1 s cold; queries 5–93 ms (`a` 87–93 ms with 1,000 hits, `riemannZeta` 6–14 ms with 162) | 6.1–8.9 | fixed (FE16) |

Seen during the jump run and fixed since: after Go to Definition into a file without a worker the status bar
showed the left file's `supervised ✓` in the first frame (so the run's `expect screen ~ supervised ✓` for
`ZetaBounds.lean` passed on the old state, about 3 s before its worker existed); the engine item now shows the
new tab's state in the tick of the switch (`docs/qa/BUGS.md` CL2-03, `LeanTests/EngineItemSwitch.lean`).

## What was not re-measured

The rest of the catalogue was not re-run on the project at the end of the round. Each of these rows was fixed by
its package with its own tests (`docs/PLAN-7.md` section 3.8), but no end-of-round number on PrimeNumberTheoremAnd
exists for it:

- SCALE-PNT-4, Find All References while the file is checked (EN8: the request waits for the checked file; its
  record is `docs/qa/round8/references/README.md`);
- SCALE-PNT-5, the math of docstrings inside attributes (TX9);
- SCALE-PNT-6 and -8, a LaTeX `blueprint/` folder and an import outside the default target (BP7);
- SCALE-PNT-7, abbreviations in the Find in Files query (FE15, decision 34);
- SCALE-PNT-9, a worker killed while it checks (EN6: the diagnostics kept and marked stale);
- SCALE-PNT-11, Go to File's query and Enter in one frame (FE15);
- SCALE-PNT-12 is the project's own breakage (no IDEiL row);
- the interactive budgets of SCALE-PNT §2 and §3 (goals, hover and definition, Find in Files on ten queries,
  frames while typing during elaboration, the ten-minute soak, idle CPU on the project, Blueprint ▸ Build).

These go to round 8 with the other quiet-machine items (`docs/HANDOFF.md`, "Carried to round 8").

## Records

The run's logs were in `/tmp/ideil-accept/` (wiped by a restart; copies in the overseer's keep folder):
`run2/elab-parity.log` (in this repository as `accept/run2-elab-parity.log`), `run2/wsym.log` and
`run2/wsym2.log` (the index, cold then warm), `sc1/runs/jump2/` and `sc1/runs/many20b/` (`gui.log`, `ps.txt`),
`run2/stale-status.txt` (the stale check mark).
