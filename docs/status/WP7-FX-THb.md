# WP7-FX-THb: theme files and terminal input

Package FX-THb (round 7, fix package of the theme track after RV-TH and QA-TH). Worktree
`/Users/eric/Github/IDEIL-wt-fx-thb`, branch `wt-fx-thb`, from main `c57e26bf`.

Preconditions on main: TH4, TH8, TH16, FX-ENa (markers in `/tmp/ideil-merged/`).

## Items and state

| # | Item | State |
|---|---|---|
| 1 | String control sequences (OSC, DCS, APC, PM, SOS) never typed as keys (RV-TH AB1) | started |
| 2 | One bounded reader for the settings folder (RV-TH AB6, QA10-QATH-07) | open |
| 3 | A safe writer for the settings folder (RV-TH AB5) | open |
| 4 | Export for VS Code over existing files and links; the path prompt (AB4, QATH-04, QATH-05) | open |
| 5 | Save Theme outside the designer writes the recipe (AB8) | open |
| 6 | Hand-edited recipe lines: the slot digest (QATH-09) | open |

## Log

- Worktree set up (symlinks, APFS clones of `.lake`, `manual/.lake`, `proofs/.lake`).
