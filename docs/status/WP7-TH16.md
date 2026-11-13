# WP7-TH16 status: ask the terminal for its colours

Branch `wt-th16` in `../IDEIL-wt-th16`, from main `f15bfe2b` (TH14, TH5 merged). Model: Opus.
Spec: the theme designer's architecture record ("TH16", section 6.4), the owner's decisions 81
(no colour-blindness view) and 82 ("Ask the terminal"). Decision file:
`docs/decisions/WP7-TH16-terminal-colours.md`.

## Plan

1. `Ideil/Term/ColorQuery.lean` (pure): the query bytes (OSC 10, 11, 4;0..15 and a DA1 sentinel),
   the strict reply parser, the 18-entry store, the query window.
2. The input decoder's OSC arm: `ESC ] <digit>` starts an OSC string, consumed up to BEL / ST, a
   control or the length bound; colour replies stored in the decoder, everything else dropped; a
   DA1 reply (`CSI ? … c`) noted and dropped; partial replies held across the timeout flush.
3. The terminal shell: send after raw mode (terminal on both ends, not in tmux / screen, not
   `IDEIL_TERM_COLORS=off`); close the window at the DA1 answer or the time limit and hand the
   colours to the state (`AppMsg.termColors`); at exit wait for the outstanding answers (bounded)
   and drain before cooked mode.
4. Scoring: `State.termColors?` into `Kick.score` and the probe line; the marker
   "measured against your terminal's colours" on the card, the probe line and the toolbar.
5. Tests: `LeanTests/ThTermColors.lean` (parser, decoder in every split, dark16 measured), pty
   `tests/pty/test_th16.py` (fake terminal answering / silent / late / split; editor, dialog, find,
   terminal panel; nothing left after exit; start-up time), fuzz target.
6. Docs: themes chapter, guide, FEATURES row, decision file, BUGS row, API pages, ledger.
7. Gate, main merged.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake` and `manual/.lake`).
- [x] Evidence: GNU screen 4.00.03 (the system's) neither forwards nor answers OSC 10 / 11 / 4
      queries and answers DA1 itself (`ESC [ ? 1 ; 2 c`); tmux is not installed here.
- [x] 1-4. `ColorQuery`, the decoder's OSC arm (held prefixes, the virtual `ESC` after a flushed
      Esc, the held partial attributes answer), the shell's query / window / exit drain,
      `State.termColors?` / `AppMsg.termColors`, scoring and the marks.
- [x] 5. Tests: `LeanTests/ThTermColors.lean` (stub suite 4264 / 0; `IDEIL_TH_ONLY` 108 / 0 with
      the dark16 checks), `tests/pty/test_th16.py` 8 / 8; on the parent `f15bfe2b` (throw-away
      worktree `../IDEIL-wt-th16-base`) the never-typed tests fail (answer text in the editor);
      the exit test fails with the drain removed (`LEFT[1b5d3130…]`). Fuzz targets `color-reply`
      (against a reference reading) and `input-answers`: 100,000 inputs each, pass.
- [x] 6. Docs: guide (Themes, Environment), architecture (Term "Input Decoding", themes
      "Paint Provenance"), FEATURES rows, decision file, BUGS rows QA10-TH16-01/02, ledger row.
- [x] 7. Gate: `qa.sh --quick` before the merge failed on `docs` / `proofs` (the `leantex`
      package of the cloned `manual/.lake` and `proofs/.lake` was empty and its fetch needs
      credentials: filled by an APFS copy of the main checkout's), then on `gui-test-home`
      (timed out under load; passed alone). Main (`374c30a0`, TH15, BP4) merged at `6a3b7253`
      (conflicts in `Kick.lean`, `lakefile.lean`, `manual/coverage.tsv`; both sides kept, the
      cache's new live-resize path carries `termMeasured`); build `--wfail` and the test
      executables; `ideil-gui-test` 4291 / 0, `IDEIL_TH_ONLY` 137 / 0, `test_th16.py` 8 / 8, the
      fuzz targets pass; `qa.sh --quick` QA PASS (1028 s; gui-test, gui-test-home and
      th-provenance's timing checks passed on their retry).

## Measurements

- First screen (pty, medians of 3, load average 8.1 / 17.6 / 26.1): query off 0.293 s, silent
  terminal 0.286 s, answering terminal 0.244 s. Under the timing lock on the merged head (load
  20.7): off 0.371 s, silent 0.331 s, answering 0.313 s.

Not run (end-of-round batch): `accept.sh`, the goldens, the GUI scripts, a hand test in a real
terminal (Terminal.app, iTerm2), tmux (not installed).
