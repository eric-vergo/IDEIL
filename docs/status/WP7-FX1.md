# WP7-FX1 status: the fuzz stage's `web-location` check against the decided decoding

Branch `wt-fx1` (worktree `../IDEIL-wt-fx1`), cut from `01766ef6`. Model: Opus.
Spec: the hot-fix brief (no PLAN-7 block). Preconditions TR10 and FU1 merged (`/tmp/ideil-merged/`).

## Steps

- [x] 0. Worktree, status file; failure reproduced on the parent:
      `ideil-fuzz --seed 7 --count 2000 --target web-location` fails with
      `shown "/Ð%2F" for the site path "/%c3%90%2F"`; the shrunk input stored as
      `tests/fixtures/fuzz/web-location/d1a1b855c333ce7e.bin`
- [ ] 1. Oracle: an independent reference decoder of the decided rule, plus the safety check
- [ ] 2. Runs: seed 7, ten other seeds at a larger count, the stored cases, the self-test
- [ ] 3. BUGS row, Testing chapter if it describes the old check
- [ ] 4. Gate (build, fuzz stage, ideil-test, ideil-gui-test, style, doc-check, purity, layer)
- [ ] 5. Main merged, rebuilt, own tests re-run
