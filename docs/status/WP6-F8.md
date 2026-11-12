# WP6-F8 status: two gate fixes (round 6)

Branch `wt-f8` (worktree `/Users/eric/Github/IDEIL-wt-f8`), cut from `d01289be`.

1. Brand gate: `docs/NIGHT-REPORT-6.md` and `docs/status/WP6-R.md` named the round-5 bundle in capitals;
   both lines now say "an app bundle named in capitals" (no allow-list change, the gate is untouched).
   `bash scripts/brand-check.sh` passes.
2. doc-check "IdeilGui/Main.lean: not built": a clean tree and a lakefile edit do not reproduce it (a
   build of `ideil-gui` rebuilds a deleted `Main.olean`, with or without its trace); the only place the
   `.olean` of `IdeilGui.Main` comes from is that executable's build. The stale or missing `.olean` was
   seen only in cloned `.lake` directories. Defence at the right place: `IdeilGui.Main` is now named as a
   module target in `scripts/qa.sh` (the prebuild and the doc-check stage's own `lake build`) and in
   `scripts/accept.sh`'s build step, so the `.olean` doc-check reads is always built by the step before it
   (a module target is what writes the `.olean`; building the executable only guarantees the object).
