# WP7-DOC4 status

Design records for the added features and the plan brought up to date. Documentation only; nothing was
built (no build folders cloned into the worktree).

- `docs/research/round7/THEME-DESIGNER.md`: an unnumbered preface (the request, the three models, the three
  layouts with the judges' ranking and the owner's pick, his answers to the record's questions incl.
  decisions 81 and 82, where the code departs from TH13, TH14, TH5, TH5b, TH6, the packages' state), then
  the architecture record byte for byte (checked with `diff`), section numbers unchanged. The chosen
  mock-up beside it: `docs/research/round7/theme-designer/preview-first-mockup.html` (the fragment as
  it was, with a one-line comment).
- `docs/research/round7/STATS-PAGE.md`, `docs/research/round7/DMG-WINDOW.md`.
- `docs/PLAN-7.md`: decisions 50–93 (rows 2, 6, 8, 28, 48, 49 rewritten to today's meaning); the
  out-of-round list; the blocks changed by decisions (FE9, FE12, FE13, TR6, TR7, TR13, EN2–EN5, EN7,
  TX3/TX4/TX6/TX8, LB2 and the licence table, PV3, the LeAnTeX publication); section 3.12 for every added
  package; the QA table; the graph (4.1); the hot files (4.2); scheduling with the cap of six (4.3, 4.4);
  the round rules (section 5); what is merged and measured per track (section 6); risks; open points;
  the state of the inputs.
- Decision file `docs/decisions/WP7-DOC4-design-records.md`.
- Gate: `bash scripts/brand-check.sh` PASS; `bash scripts/style-check.sh` PASS (enforced 0 violations; the
  15 reported ones are in research files, unchanged); `python3 -I scripts/purity-doc.py ledger` 0
  problems. Not run: `qa.sh --quick` and the docs stage (no Lean file and nothing under `manual/` changed).
- Main (`985659ae`) merged: already up to date.
