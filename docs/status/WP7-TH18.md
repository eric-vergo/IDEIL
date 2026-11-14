# WP7-TH18 status: the theme designer inside its budgets, its header at narrow widths, Filter and Contrast

Branch `wt-th18` in `../IDEIL-wt-th18`, from main `b6ed1fc7` (TH7, TH8, TH9, TH12, TH15, TH5b merged).
Model: Opus. Spec: the task brief (no block in `docs/PLAN-7.md`), the theme designer's record
(`docs/research/round7/THEME-DESIGNER.md` sections 3, 9, 10), the mock-up
`docs/research/round7/theme-designer/preview-first-mockup.html`, the status files of TH5b, TH7, TH9,
TH15, FX12.

## Plan

1. Part 1, performance: measure the colour edit, probes, reach, live resize and pointer-move ops at
   1440 x 900 and 2560 x 1440 by component; remove the causes; a timing unit over every budget at both
   sizes; the existing designer tests green; the designer golden unchanged.
2. Part 2, the header at narrow widths: a defined order of degradation (shorten, then drop), never a
   word cut; `tests/pty/test_th16.py` back to 140 columns; a test over the widths (terminal 80+, GUI
   to its narrowest window).
3. Part 3, Filter `/` and the Contrast control: keys, clicks, every front end; stub checks, a terminal
   scenario, a hidden GUI flow.
4. Light gate; main merged.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake` and `manual/.lake`); test build current.
