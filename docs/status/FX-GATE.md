# FX-GATE: status

Worktree `/Users/eric/Github/IDEIL-wt-r8-fxgate`, branch `wt-r8-fxgate`, from main `793102d0`.
Decision record: `docs/decisions/FX-GATE-gate-after-elaboration.md`.

Gate: started 2026-11-16 19:29 EST; result below when it ends.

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

To resume: the batch is complete on the branch; what remains is the gate, the suites the brief names
(the whole engine suite, the pty suite, the hostile and trust flows hidden, the manual build) and the landing.
