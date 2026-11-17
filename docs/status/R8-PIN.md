# R8-PIN: IDEiL on the reviewed heads of PILean and LeAnTeX

Worktree `/Users/eric/Github/IDEIL-wt-r8-pin`, branch `wt-r8-pin`, from main `12bdf7db`. Started
2026-11-16 19:42 EST (read from `date`).

## Steps

1. PILean's Mathlib package: the axiom check walks the package's modules. Done and pushed to PILean
   `main`: `3b6ae17c` (on top of `6fa972f`). Core `lake build` and `lake test` pass; the Mathlib
   package's `lake build` and `lake test` pass (15 of 15); a planted bare axiom in
   `PILeanMathlib/Interpolation.lean` fails the build, a stray file below `PILeanMathlib/` fails
   `lake test`.
2. Pins moved: PILean `3b6ae17c` (root, `manual/`, `proofs/`, `pilean-verso-manual`), LeAnTeX
   `1a4a3d93` (root, `manual/`, `proofs/`, `generator/`). Package folders moved by local fetch.
   In progress: the build.
3. The seven figure theorems restated. Pending.
4. Re-recordings. Pending.
5. The bundle route. Pending.
6. Docs, the batch gate, landing. Pending.
