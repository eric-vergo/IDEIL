# WP5-O1 status: the Lean outline everywhere

Branch `wt-o1`. Code commit `c5a129a`; docs commit after it. Design:
`docs/decisions/WP5-O1-outline.md`. Bug row: `USR5-O1` in `docs/qa/BUGS.md`.

## Done

1. **External engine symbols.** `Ideil/Engine/External.lean`: `symbols` sends
   `textDocument/documentSymbol`; `symbolsOfJson` accepts hierarchical `DocumentSymbol[]` and flat
   `SymbolInformation[]`, kinds and depths as `Embedded.flattenSymbols`. The external answer for
   `tests/engine/fixtures/features.lean` equals the embedded `features.symbols.expected`.
   `EngineBridge` routes `.symbols` to the external engine (other refusals unchanged) and answers
   "none yet" while the engine is busy; `RunChrome.kick` no longer skips `external`;
   `ideil-engine --engine external --symbols` prints the outline (was `unavailable`).
2. **Syntactic Lean outline.** `Ideil/UI/OutlineLean.lean` (`Outline.symbols .lean`): namespaces,
   named / anonymous sections, `end` matching (multi-component, `mutual`), declarations with doc
   comments, attributes and modifiers, comment / string / raw-string / char-literal / doc-comment
   aware; kinds and names as the server's. 39–42 ms on 50k lines (M2 Ultra). Shown at once for
   every Lean tab (read-only, `engine: off`, external) via `RunChrome.synKick` without setting
   `symbolsGot`; a non-empty engine answer replaces it, an empty one keeps it; above 10000 lines
   re-scanned at most every 250 ms. Ctrl-T opens with it. OUTLINE says `(symbols unavailable)`
   only for a never-scanned read-only / engine-off tab.
3. **Space and apostrophe in the project path.** Checked end to end (4.34.1 server: diagnostics,
   goals, symbols, an import of the package via `lake setup-file`) in `…/ideil o1's proj/`:
   works, no fix needed (`pathToUri` escapes to `%20` / `%27`). Now covered by `run.sh` and
   `gui-smoke.sh`.
4. **Tests.** `LeanTests/LeanOutline.lean` (28 checks, in `ideil-gui-test`; lib `O1Tests` appended
   to the lakefile, call appended to `LeanTests/Gui.lean`); `C1Lang` and `F2Fixes` assertions
   updated; `tests/fixtures/oldtc` (no dependencies, `lean-toolchain` 4.34.1, installed here: a
   true toolchain mismatch); `tests/engine/run.sh`: `features.symbols [external]`, the oldtc
   checks (copied into `ideil o1's proj`), `--symbols` removed from the external-unavailable
   loop; scenario `95_outline_external` (new) and `45_nav_external` (Ctrl-T lists symbols);
   GUI script `tests/gui/outline_external_mouse.txt` appended to `scripts/gui-smoke.sh`
   (variables `wO1 pO1 rO1`; skipped when 4.34.1 is not installed).
5. **Docs.** This file, the decision, `docs/MAC-APP.md` (OUTLINE availability), the bug row.

## Other external-engine nav features

Not implemented; see the table in the decision (hover, definition, references: small; semantic
tokens, completion, rename: medium; code actions: medium–large; structured goals / goal hover /
audit / scratchpad: large, need `$/lean/rpc` or have no LSP equivalent).

## Test results (worktree, `c5a129a`)

- `lake build --wfail` (default targets) and `ideil-test`, `ideil-gui-test`, `ideil-engine-test`,
  `ideil-engine`: built (inside `scripts/qa.sh`).
- `scripts/qa.sh`:
  ```
  unit: 1073 passed, 0 failed
  gui stub: 1791 passed, 0 failed
  engine-unit: 303 passed, 0 failed
  Ran 209 tests in 436.776s
  OK (skipped=4)
  QA PASS (full, 473s): build=ok unit-build=ok unit=ok gui-test-build=ok gui-test=ok gui-test-home=ok purity=ok engine-unit-build=ok engine-unit=ok abbrev-sync=ok pty=ok
  ```
- `tests/engine/run.sh`: `engine tests: 292 passed, 0 failed` (`SKIP mathlib --def
  (IDEIL_MATHLIB_DIR not set)`, as before).
- `scripts/home-leak-check.sh ./.lake/build/bin/ideil-gui-test`: `nothing written under HOME by
  ./.lake/build/bin/ideil-gui-test (exit 0)`; same for `ideil-test`.
- `scripts/gui-smoke.sh`: `gui-smoke: PASS (exit 0; window shots …)`, 110 shots including
  `outline_external_syntactic.png` (busy: `{} Slow`, `ƒ even`, `ƒ odd`, `ƒ after`) and
  `outline_external_engine.png` (idle: `{} Slow`, `ƒ after`), no SKIP.
- `scripts/gui-regress.sh`: `idle-cpu: PASS`, `gui-regress: PASS` (exit 0).
- Timing line: `O1 syntactic Lean outline: 50k lines, 25000 symbols in 42 ms`.

## Open

- Lean's server lists no declarations inside `mutual` and not Mathlib's `lemma`; the scanner
  does, so they vanish when the engine answer replaces the syntactic outline (pre-existing engine
  gap, now visible). Merging scanner-only declarations into the engine answer would fix it;
  left for the overseer to decide (the spec says "replaced"). **Done in WP5-O1b** (overseer:
  merge): `docs/status/WP5-O1b.md`, decision 9 of `docs/decisions/WP5-O1-outline.md`.
