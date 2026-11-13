# WP7-FX1 status: the fuzz stage's `web-location` check against the decided decoding

Branch `wt-fx1` (worktree `../IDEIL-wt-fx1`), cut from `01766ef6`. Model: Opus.
Spec: the hot-fix brief (no PLAN-7 block). Preconditions TR10 and FU1 merged (`/tmp/ideil-merged/`).

## Steps

- [x] 0. Worktree, status file; failure reproduced on the parent:
      `ideil-fuzz --seed 7 --count 2000 --target web-location` fails with
      `shown "/Ð%2F" for the site path "/%c3%90%2F"`; the shrunk input stored as
      `tests/fixtures/fuzz/web-location/d1a1b855c333ce7e.bin`
- [x] 1. Oracle: reference decoder `refShown` (+ `refPart`, own hex and unsafe list), safety check
      `noNewUnsafe`; generator starts 3 in 4 addresses on the site; planted mutations of
      `WebPolicy` (no `%25` kept, no U+2028 check, query decoded, no unsafe check, fragment not
      decoded, fallback not raw) each caught at seed 7, count 2000
- [x] 2. Runs: seed 7 stage FUZZ PASS (18 cases, selftest ok); seeds 1-5, 11, 42, 99, 1234, 31337
      at count 50000 for the target, PASS; seed 9 scale 4 count 20000 PASS
- [x] 3. BUGS row QA10-FX101; the Testing chapter does not describe the old check (unchanged)
- [x] 4. Gate: `lake build --wfail` + test executables ok; fuzz FUZZ PASS; ideil-test 1073/0;
      ideil-gui-test 3345/0 (home-leak check clean); style, doc-check, purity, layer, api PASS
- [x] 5. Main merged (`02596354`; no conflicts, generated files unchanged), `--wfail` build and test
      executables rebuilt; fuzz stage PASS, ten seeds PASS, ideil-test 1073/0, ideil-gui-test 3482/0,
      style, purity, layer, doc-check PASS
