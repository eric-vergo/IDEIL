# FX-GATE: status

Worktree `/Users/eric/Github/IDEIL-wt-r8-fxgate`, branch `wt-r8-fxgate`, from main `793102d0`.
Decision record: `docs/decisions/FX-GATE-gate-after-elaboration.md`.

Gate: `BATCH GATE PASS` on `c6444f6a` (main `12bdf7db` merged in), 2026-11-16 20:33 EST, with `--manual --proofs`;
not run (qa.sh --quick stages): auto-blueprint crashdump dmg-build fuzz gui-<k> gui-timing provenance unit
unit-timing. Two earlier runs: one failed on the brand, purity and trust-suites steps (ledger rows and an
exemption for the new files, fixed), one passed before the re-check's fixes.

Also run on the branch: the whole engine suite (470 passed), the engine unit tests (683 passed), the terminal
suite (354 tests; three verdict-currency tests failed on the pinned checker and were moved to the engine's test
build, then the file passed, 14 tests; the whole suite was not run again after that), `tests/gui/t1b.sh`
`trust` and `hostile` hidden (pass; `hostile` also once under an artificial load of 14 to 35),
`product-check.sh names` and `static` on the three product programs, `proofs-check.sh` (186 theorems), the
manual build (in the gate). A non-author re-check (Sonnet) tried 50 Lean files and C tricks against the gate;
its findings are fixed and recorded in the decision file.

Not run: `qa.sh`, `accept.sh`, a bundle (so `product-check.sh static` on an app, and `launch`), the GUI smoke
flows touched by the pid change in `gui-smoke.sh`, the parity run, the unit and stub suites as wholes, fuzz.

| Item | State |
|---|---|
| B-1 the start gate after elaboration | done: `lake exe ideil-reach` (`LeanTests/Reach.lean`, `LeanTests/Reach/`); the three text scripts removed |
| B-2 the read and listing gate | done: classes `read` and `list` of the same gate |
| B-3 fault variables behind the test hooks | done: hooks `fault`, `faultHangMs`, `workerRssFake`; `ideil-engine-hooks`; `product-check.sh names` |
| B-4 `IDEIL_HOME` and the trust store | done: the wording (module, theorem docstring, environment page, SECURITY); behaviour unchanged |
| B-5 `LEAN_SYSROOT` and the second checker | done: the checker programs pinned by size and SHA-256 at build time |
| B-6 hostile flow's detectors | done: waiting flows for engine, lake, git; the blueprint gate's unit check; the manual corrected |
| B-7 `SECURITY.md` | done: top-level `SECURITY.md`, `docs/SECURITY.md` |
| B-8 `TMPDIR` missing | done |
| 9 small script items | done (not launched: the smoke flows, the parity run) |

To resume: the batch is complete; what remains is the landing under the merge lock.
