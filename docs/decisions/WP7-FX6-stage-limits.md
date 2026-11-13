# WP7-FX6: the quick gate's time limits and its self-sufficient prebuild

## Context

The stub suite (`ideil-gui-test`), the same suite under `scripts/home-leak-check.sh`, and the engine
suite (`ideil-engine-test`) had 120 s limits. Beside other gates they take two to three times their
quiet time and passed only on the stage's retry.

## Measurements (load average beside each figure; the machine was shared)

| Stage | Alone-ish | Three stages at once, ten runs | Worst seen beside a gate |
|---|---|---|---|
| `gui-test` | 85 s (load 15), 186 s (load 29) | 84-109 s (load 9-34) | 168 s (load 37) |
| `gui-test-home` | 85 s (load 15) | 85-109 s | 153 s |
| `engine-unit` | 68 s (load 15) | 47-78 s | 194 s (load 37) |
| `th-provenance` (`IDEIL_TH_ONLY=1`) | 261 s (load 14-20) | | over 300 s twice in a gate |

## Choices

1. **Larger limits** (taken): `gui-test` and `gui-test-home` 300 s, `engine-unit` 360 s,
   `th-provenance` 600 s: at least 1.5 times the worst figure seen. A hung test is still caught in
   five to ten minutes, and a retry no longer hides a slow stage: `ok(retried)` now means a check
   failed. Alternative: splitting the stub suite into two stages with selectors (`IDEIL_*_ONLY`):
   needs a selector for each half and a check that the halves together equal the suite, and `gui-test-home`
   and `th-provenance` run the same binary besides, so the machine load would not fall; rejected as
   a bigger change for the same effect.
2. **Scenario numbers** are checked in `tests/pty/test_scenarios.py` (`duplicate_numbers`, with a
   planted duplicate). Two older pairs (`12_`, `62_`) are cited by name in history and stay
   (`SHARED_NUMBERS`); `112_bidi_markers` became `113_bidi_markers`.
3. **The prebuild** and the `doc-check` stage build `ideil-product` and `ideil-gui-product`: the
   doc check reads every module's build output, including `IdeilGui/ProductMain.lean`.

## Defaults taken, pending the owner's review

- The two historical duplicate scenario numbers (12, 62) are tolerated rather than renumbered.
- `th-provenance`'s limit was raised too (not named in the brief; same cause).
