# WP6-M1 status: math model (inline LaTeX preview, pure Lean)

Branch `wt-m1` (worktree `/Users/eric/Github/IDEIL-wt-m1`), cut from main `c8d5833`, main (`7ce13d1`, with A2)
merged before the acceptance run. Spike decision: `docs/decisions/WP6-M1-display-map.md` (true virtual rows for
display math, no sign-off needed). Stub checks: `LeanTests/MathPreviewModel.lean` (library `R6M1Tests`, run by
`ideil-gui-test`).

## What is implemented

| Part | Where |
|---|---|
| Span scanner: Lean comments / docstrings / module docs (lexer `comment` / `docComment` spans only), Markdown (outside code spans and fences), Verso text after `#doc … =>` (roles `` $`…` `` / `` $$`…` ``, outside fences and `%%%`); `$ $$ \( \[`, Verso roles also in Lean comments; `\$`; unclosed = no span; display blocks over lines; per-document incremental cache (`MathScan.Cache`, filled by `prepareFrame` from the highlight cache's lexer states) | `Ideil/Lang/MathScan.lean` |
| TeX → Unicode approximation (TeX table, then the Lean abbreviations; scripts; `\frac` `\sqrt` `\mathbb` `\mathcal`; font / text commands; unknown kept) | `Ideil/Lang/TexUnicode.lean` |
| `LineMap` (`text` / `conceal` segments from `scrollCol`, `toDisplay`, `toBuffer` with `frac`), `ViewRows`, `spanRevealed` | `Ideil/UI/DisplayMap.lean` |
| `State.mathActive`, `revealed`, `lineMap(At)`, `viewRows`, `editorCellOff?` (the one cell mapping behind the cursor, `cellOf`, popups, the context menu), `ensureVisible` over block rows and conceals | `Ideil/UI/State.lean` (marked block) |
| Drawing: the char loop over the map's segments, conceal cells with the approximation, display blocks on rows of their own, no gutter marks on block rows | `View.lean`, `PxGutter.lean` |
| Mouse: `placeCursor` / `bufPosAt` / `gutterCell?` through rows and map; a press on a block row puts the caret in its formula | `Reduce.lean`, `RunNav.lean`, `RunMouse.lean`, `RunMenu.lean` |
| Up / down keep a display column (`EditorDoc.goalDisp`, valid for the position it was left at); `Ideil/Core` unchanged | `Reduce.vertMove` |
| Setting `mathPreview` (UI config, default off, written once toggled), command `Lean: Toggle Math Preview` (palette; menu-exempt), `IDEIL_MATH_PREVIEW=on\|off` (run override, test hook) | `Config`, `RunBounds`, `Commands`, `RunCore`, `App` |
| Fixture `tests/fixtures/math/{Doc.lean,Notes.md,Chapter.lean}`; pty `101_math_tui`; GUI `tests/gui/m1_math_mouse.txt` (in `gui-smoke.sh`) | |

Deferred to M2: KaTeX bitmaps (the GUI shows M1's approximation as the placeholder in the same cells), cell
width from the image (`placeholderCells` is the hook), block height from the image (`extraRows` is 1 per span),
the hover showing a concealed span's source / KaTeX's error, the Markdown preview tab, error squiggles.

## Acceptance (merged tree)

Run 2026-11-10/11 on `wt-m1` with main `7ce13d1` merged (merge clean):

| Check | Result |
|---|---|
| `lake build --wfail` (+ test executables) | ok, no warnings |
| `ideil-test` | unit: 1076 passed, 0 failed (= baseline) |
| `ideil-gui-test` | gui stub: 2436 passed, 0 failed (baseline 2310 + 126 `R6M1Math`; every pre-existing check unchanged) |
| `ideil-engine-test` | 303 passed, 0 failed |
| `purity-check.sh` | PASS (28 of 28 C objects -Werror) |
| `home-leak-check.sh` × 3 executables | nothing written under HOME |
| `feature-coverage.sh` | PASS (141 commands, 15 config keys, 76 env vars) |
| pty (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 223, OK (222 unchanged + `101_math_tui`); identity phase before the feature (`e0be516`): Ran 222, OK |
| `brand-check.sh` | **FAIL, not M1's**: 14 lines in `docs/status/WP6-A2.md` / `docs/decisions/WP6-A1-logo.md`, failing identically on main `7ce13d1`; M1's files pass |
| `scripts/qa.sh` (full, 647 s) | everything ok except `brand` (above) |
| `gui-smoke.sh` (GUI lock) | PASS, incl. `m1_math_mouse` (2 shots, T1b `expect screen` assertions) |
| `gui-regress.sh` (GUI lock) | PASS; goldens 0 px diff |

Setting off: stub and pty suites unchanged (identity map), goldens 0 px.

## Real input

None (M1 has no real-input requirement; M2's acceptance types a formula into a Rokicki copy). Scripted GUI:
`docs/qa/round7/m1/m1_math_placeholder.png` (placeholders and block rows in the GUI),
`m1_math_revealed.png` (after a press on `α + β`: its source). Looked at.

## Frame time

`R6M1Math` "keystroke frame" (update + `prepareFrame` + `render`, 200 × 60 cells, a 2000-line Lean file with
~50 formulas on screen, 40 keystrokes averaged, M2 Ultra): **off 1149 µs, on 1249 µs** (+0.1 ms; repeat runs
1141/1243, 1164/1255). The cell frame only: the GUI's pixel composition and M2's bitmaps are not in this number.

## Open notes

- With blocks on screen page up / down move by `editorRows` lines (a page is a little more than a screen) and the
  scrollbar thumb counts lines, not rows (decision §4); for QA-1.
- A line whose only text is a one-line display span shows empty (zero cells) with the block below; down onto it
  lands at the span's end (inside it, so the source shows).
- `brand-check.sh` fails on main already (`docs/status/WP6-A2.md`, `docs/decisions/WP6-A1-logo.md`: 14 lines); not
  M1's files, left for the overseer.
- `IDEIL_MATH_PREVIEW` overrides the setting for the run; a later config save writes the overridden value (only
  when the config is on).
