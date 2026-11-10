# WP5-V7 status: the last visual / interaction leftovers (VS Code 1.145.2, Dark 2026)

Branch `wt-v7` (worktree `/Users/eric/Github/IDEIL-wt-v7`, cut from main `39a9e0a`). Rows:
`docs/qa/round6/VISUAL.md` VIS-080…; before (left) / after (right) images `docs/qa/round6/v7/`.
Decisions: `docs/decisions/WP5-V7-*.md`. Stub checks: `LeanTests/V7Polish.lean`. GUI scripts:
`tests/gui/v7_*.txt` (gui-smoke, V7 section, with expects). Not merged, not pushed.

## Items of the brief

| # | Item | State |
|---|---|---|
| 1 | Inline tree input | done (VIS-080, `WP5-V7-tree.md`, `v7/01_tree_input.png`; `v7_tree.txt`) |
| 2 | Split point-exact | done (VIS-081, `WP5-V7-split.md`, `v7/02_split_zoom.png`; `v7_split.txt`: the sash at 840 pt at zoom 0, +2, −1, a drag survives a zoom, a double click evens; IDEIL has two groups, no three-way split) |
| 3 | Image viewer | done (VIS-082, `WP5-V7-image.md`, `v7/03_image.png`; `v7_image.txt` + a gui-smoke probe of the grid): the transparency grid, pixelated from 300 %, the zoom / dimensions / file size as status items |
| 4 | Infoview rows, search results | partial (VIS-083, `WP5-V7-lists.md`, `v7/04_search.png`): search / references file rows collapse with their twisties (`panel.twistie:<name>`), match rows without line numbers (on the hovered / selected row only); the infoview's `<summary>` / goal margins and the hypotheses' wrapping not changed (reason in the decision: the body rows are the reducer's uniform rows, shared with the terminal) |
| 5 | Theme sample on the pixel layer | done (VIS-084, `WP5-V7-sample.md`, `v7/05_theme_sample.png`; `v7_theme.txt`): the mini infoview is the pane's drawing (`PxInfoBody.rowOps`, the GUI styles), rules as 1 point lines, the status strip in the UI font |
| 6 | Build / scratchpad output | partial (VIS-085, `WP5-V7-output.md`): `file:line:col` links in the link colour, underlined under the pointer; padding was V6's; no ANSI (Lake runs `--no-ansi`); no lock-scroll / clear features exist (not invented); word wrap not done (the rows are the reducer's) |
| 7 | Web tab find bar | done (VIS-086, `WP5-V7-output.md`, `v7/06_webfind.png`: old / new, dark / light, rendered headless): the editor find widget's look, previous / next / close buttons, theme colours; 77 lines |
| 8 | Consistency pass | done: `tests/gui/v7_sweep.sh` (29 surfaces: V6's list, each after an `expect`) at 1440 × 900 and 1024 × 700 at 2x and 1440 × 900 at 1x, Dark 2026 and Light 2026: 174 shots; one fix (VIS-087: two focus rings while the inline input is open); the rest consistent (22 point rows in the tree / lists / picks / menus, the 1 point borders, UI font 13 / 12, 16 point icons, focus outlines on the focused list only). Sheets `v7/contact-dark.png`, `contact-light.png` (+ `-1024`, `-1x`), shots `v7/sweep-dark/`, `v7/sweep-light/` (1440 wide, each ≤ 144 KB) |

## Tests changed
- `LeanTests/V6Pages.lean` "V6 image": the scale and the info row are status items now (item 3); the check reads `Chrome.statusRightParts`.
- `scripts/gui-smoke.sh`: the V7 section (v7_tree, v7_split, v7_image with a grid probe, v7_theme).

- `tests/gui/targets_mouse.txt`: comment only (its press after New Folder… now commits the inline input by blur; the steps are unchanged and pass).

## Goldens

`tests/gui/golden.sh` twice on this state: the two runs pixel-identical (0 px differ in all 7 states).
Changed against the goldens, all by item 2 (the split's border at its point, the right group right
after its 1 point border, its strip reaching the card's edge): `v3_2_split_tabs`, `v3_3_problems`,
`v3_4_palette`, `v3_5_tab_menu`, `v3_6_find` (each a split state); regenerated with
`--update-goldens`. `v3_0_empty`, `v3_1_project` pixel-identical (unchanged).

## Remaining differences from VS Code (most noticeable first)

1. The infoview's body rows are uniform 18 point cell rows: no `<summary>` / goal margins (8 / 16 px),
   long hypothesis types wrap with IDEIL's hanging indent (VS Code: plain `pre-wrap`).
2. Build output lines are cut at the panel's edge (VS Code's Output view wraps).
3. Rename preselects the whole name (VS Code: the base name before the extension); a new file's
   input starts with `new-file.lean` selected (VS Code: empty) — the mouse-only path.
4. The gear opens IDEIL's `≡` menu at the top (VS Code's Manage menu pops up above the gear).
5. Menus opened by a press show the first item selected and the hovered one (VS Code: only the hover).
6. The image's transparent pixels blend with black at the edges under bilinear fit (texture filter of
   non-premultiplied alpha).
