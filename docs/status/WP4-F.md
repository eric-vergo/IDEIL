# WP4-F status: final fix round of round 4 (QA7-401..407)

Done (solo, main checkout, branch `claude/ideil-research-scope-az6yia`; fixes + tests `b30ded6`,
docs in the following commit). Decision file: `docs/decisions/WP4-F-fixes.md`. Rows:
`docs/qa/BUGS.md` "Round 4: final QA round (Q)" and the consolidated QA7 table, all 7 updated.

## Rows

| Row | Result |
|---|---|
| QA7-401 (P3) | fixed: `State.runMenuItem` records `≡`-tree command picks (menus with a parent level) through `recordThen`; context-menu rows and `noMru` commands are not recorded |
| QA7-402 (P3) | fixed (decision): `Html.atomClasses` (`bp_summary_label/value/status`) are separate words: `Total entries 58 completed: 58; …`; adjacent plain spans still join |
| QA7-403 (P2) | fixed: Courier New (all 192 of U+1D00–1DBF, monospace; none of the other fonts has `ᵏ ᵢ ᵀ ᵒ ᵈ ᵐ ᵖ`) is the last on-demand fallback (`c/ideil_gui_glyphs.c`); U+2070–209F and U+1D400–1D7FF were already covered (SF Mono / Apple Symbols / SFNS; STIX Two Math 996) |
| QA7-404 (P3) | fixed: `State.resolveTypedDir`: a relative directory resolves against the listed folder, `~/` against `$HOME` (`State.homeDir`); the query becomes the absolute directory; both shells |
| QA7-405 (P3) | fixed (decision): the cause was `switchOp`'s `openDoc` on the way back (a new supervised worker per `openDoc`), not the QA7-116 shutdown; `switchKeepsDoc` + `Shared.engineDoc`: back to the engine's own document sends `update 0`; no grace delay needed |
| QA7-406 (P2) | fixed (decision): untitled tabs (New File, the split placeholder, the Close Tab placeholder) get no engine until Save As (`engine: - (untitled)`); `anyEngineTab` ignores them |
| QA7-407 (P3) | fixed: `renameCmd` requires `identAt` (`Nothing to rename here` on keywords, tactics, numbers, comments, strings); `input_picks_mouse.txt` presses `t` first |

Tests: `LeanTests/PaletteEngineRegressions.lean` (lib `FR4Tests`, run by `ideil-gui-test`, 4 parts, incl.
the script pin), `tests/pty/test_fr4.py` (5: 401 MRU after `≡` pick, 404 `../sB/` + Enter, 405
worker pid unchanged over two Lean → Markdown → Lean trips on a plain file and on
`/tmp/ideil-preflight-mathlib/PreflightMathlib.lean` (the plain-file test fails with
`switchKeepsDoc` disabled), 407 F2 on `theorem`), `tests/gui/qa7_403_modifiers.txt` (gui-regress;
shot: `2ᵏ⁺¹ αᵒᵈ xᵢ Aᵀ fᵐᵒᵖ dₖ 2⁻⁽ᵏ⁺¹⁾ 𝓝 ᴬᴮᶜ` all drawn). F-3's part 7 rename pin follows the
script (query `t`). `docs/PURITY.md`: `c/ideil_gui_glyphs.c` 79 lines (63 code). Docs:
`docs/MAC-APP.md` (glyphs, untitled tabs, the switch).

## Acceptance

On `b30ded6` (the docs commit changes no code):

| Check | Tail |
|---|---|
| `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash scripts/qa.sh` | `QA PASS (full, 466s): build=ok unit-build=ok unit=ok gui-test-build=ok gui-test=ok gui-test-home=ok purity=ok engine-unit-build=ok engine-unit=ok abbrev-sync=ok pty=ok` |
| `lake build --wfail` / test targets | `Build completed successfully (368 jobs)`; 359 / 438 jobs |
| `ideil-test` / `ideil-gui-test` / `ideil-engine-test` | `unit: 1073 passed, 0 failed` / `gui stub: 1743 passed, 0 failed` / `engine-unit: 298 passed, 0 failed` |
| home-leak-check ×3 | `nothing written under HOME by …` (exit 0) for each |
| pty (in qa.sh) | `Ran 207 tests in 448.604s` `OK (skipped=3)` |
| `bash tests/engine/run.sh` | `engine tests: 289 passed, 0 failed` |
| `bash scripts/gui-smoke.sh` | `gui-smoke: PASS (exit 0; …)` (split_mouse: `engine: - (untitled)`, no `lake setup-file`; input_picks_rename: `> t`) |
| `bash scripts/gui-regress.sh` | `idle-cpu: PASS`, `gui-regress: PASS` |
| `bash scripts/bundle-app.sh --test` | `worker: PASS …`, `bundle-app: OK dist/IDEIL.app` |
| `bash scripts/mac-menu-check.sh` | `save: PASS`, `quit: PASS`, `mac-menu-check: PASS` (Automation granted: first pass of this check in round 4) |

## Open

Nothing from the QA7-4 rows. FINDINGS §10's deferred list is untouched (not this pass). A switch to
*another* Lean document still starts a new supervised worker (QA6-514, deferred by design).
