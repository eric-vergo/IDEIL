# WP7-FX-TX status: fixes for the TeX QA pass

Branch `wt-fx-tx` in `/Users/eric/Github/IDEIL-wt-fx-tx`, from main `6588a273` (TX4, TX6 merged). Model: Opus.
Spec: the task brief (the seven findings of QA-TX, `/tmp/ideil-qa/QA-TX-result.json`, and the stored KaTeX
references for `tests/gui/math_parity.sh`), `docs/PLAN-7.md` sections 1, 2, 3.5, 4.2, 5, 6. Scratch `/tmp/fx-tx-*`.
LeAnTeX: `/Users/eric/Github/LeAnTeX` (private; pinned `370b7f8` at the start).

## Plan

1. QA10-QATX-01: the op store never drops chrome for content (remedy chosen by measured op counts); a dropped-op
   count in C, a probe key, a stub-suite guard; stub compositions of `Dense.lean` / `Deep.lean`; a hidden GUI flow;
   keystroke-frame time before and after under the timing lock.
2. QA10-QATX-03, 05, 06: the editor's cut formula, the rejected-formula marking without the web view, the partly
   visible bottom row.
3. QA10-QATX-07: the Markdown preview marks a rejected formula.
4. QA10-QATX-02: a formula wider than its pane in the preview and the infoview drawn once (breaks between LeAnTeX's
   parts where it offers them, else whole and clipped).
5. QA10-QATX-04: glyphs outside KaTeX's metrics at the advance of the font that draws them.
6. `tests/gui/math_parity.sh` against stored KaTeX reference shots (a regenerate mode records the KaTeX version).
7. Records (BUGS rows, decision file), gate, main merged.

## Steps

- [ ] 0. Worktree, symlinks, build directories cloned (`proofs/.lake` too); baseline build green; fixtures.

## Resume notes

- The QA fixtures are committed under `tests/fixtures/math/qa/` (Dense cut to its first lines).

## Docs to write

(filled at the end)
