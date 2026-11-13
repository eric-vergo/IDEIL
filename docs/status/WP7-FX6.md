# WP7-FX6 status: gate robustness

Branch `wt-fx6` in `/Users/eric/Github/IDEIL-wt-fx6`. Decision: `docs/decisions/WP7-FX6-stage-limits.md`.

- [x] 1. Limits: measured (table in the decision), `gui-test` and `gui-test-home` 300 s, `engine-unit` 360 s,
      `th-provenance` 600 s. Before: 120 s, passed on retry only. After: ten runs of the three stages at
      once, none retried, 84-109 s each at load 9-34.
- [x] 2. `112_bidi_markers` renumbered `113_bidi_markers`; `test_numbers_unique` and a planted-duplicate
      test; fails on the parent tree (two files numbered 112).
- [x] 3. `LeanTests/DocumentPool.lean`: the parked check polls the bridge while it waits (the bridge parks a
      worker only in its polls); same assertion. Ten runs beside a gate: see the hand-back.
- [x] 4. Prebuild and `doc-check` build the product executables; a scratch copy with no product outputs
      (`/tmp/fx6-fresh`) ran `doc-check=ok`.
- [x] Main merged, build `--wfail` with the test executables.
