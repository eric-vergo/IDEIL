# WP7-TH18 status: the theme designer inside its budgets, its header at narrow widths, Filter and Contrast

Branch `wt-th18` in `../IDEIL-wt-th18`, from main `b6ed1fc7` (TH7, TH8, TH9, TH12, TH15, TH5b merged).
Model: Opus. Spec: the task brief (no block in `docs/PLAN-7.md`), the theme designer's record
(`docs/research/round7/THEME-DESIGNER.md` sections 3, 9, 10), the mock-up
`docs/research/round7/theme-designer/preview-first-mockup.html`, the status files of TH5b, TH7, TH9,
TH15, FX12. Decision file: `docs/decisions/WP7-TH18-budgets-header.md`.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake` and `manual/.lake`); test build current.
- [x] 1. Part 1, performance. Breakdown probe (`IDEIL_TH18_ONLY=1 IDEIL_TH18_BREAKDOWN=1`); causes
      and fixes in the decision file (one-pass `Theme.ofSpec`, palette words in place, `resolve`
      keeps `.rgb` cells, the colour core's luminance table and solver paths, the memo of solves and
      four tasks in a derive, the environment's tints in `bgCh`, parked scenes, the reach job, the
      failing pairs once per step). Timing unit `ThBudget.timing` (every budget a check, both sizes).
- [x] 2. Part 2, the header: `ThemeEditor.squeezes` (fixed order, whole words), parts measured in the
      UI font in the GUI, the import line by whole summary items, the narrow pill with its counts;
      `tests/pty/test_th16.py` back at 140 columns.
- [x] 3. Part 3: Filter (`/`, the field, `×`, Esc) and the Contrast control (`C`, the control; the
      recipe's level; counts, Check, `f`, `a`, card and probe line judge against it; `F` keeps it).
- [x] 4. Tests: `LeanTests/ThHeader.lean` (30 checks), `LeanTests/ThBudget.lean` (timing),
      `tests/scenarios/TH18_theme_header.txt`, `tests/gui/th18_header.txt` (hidden run passes; in
      `scripts/gui-smoke.sh`). Golden `theme_designer` re-baselined in its own commit (`f4e6d78a`:
      the header only); hit digest row `theme-editor` in its own commit (`f3f97270`).
- [x] 5. Gate (light); main `6588a273` merged at `d0fb80ab` (conflicts only in `LeanTests/Gui.lean`
      and `lakefile.lean`, both sides kept). TR13's proofs of `solveL` came with main: the solver's
      own loop is back to its written form (the luminance table, the gamut mapping's trig and the
      derive's memo stay), `proofs-check` PASS. On the merged head: `lake build --wfail` of `Ideil`,
      `IdeilGui`, `ideil`, `ideil-gui`, `ideil-test`, `ideil-gui-test`, `ideil-engine-test`,
      `ideil-fuzz`, `ideil-product`, `ideil-gui-product`; `IDEIL_TH_ONLY=1` 228 / 1 and the related
      units 952 / 1 (the one failure each: the `key-reference` scene's recorded digests, which main
      changed with FE16's key map and did not re-record; it passed on this branch before the merge);
      `ThBudget.timing` every budget met at load 13.8; unit 1078 / 0; fuzz PASS; theme scenarios 9 / 9;
      `test_th16.py` 8 / 8; hidden `th18_header`, `theme_mouse`, `check_mouse` pass; goldens PASS;
      style, brand, purity, layer, local headers, trust-suites, proofs PASS.

## Measurements (compiled, timing lock; median / p95 ms)

Before (main `b6ed1fc7`, the packages' own harnesses, load 15 to 17): TH15 at 2560 × 1440 seed nudge
5.78 p95, probes 21.5, reach 6.83, live 5.33 (TH15's figures); TH9 Pair nudge 7.2 / 12.9, light
background about 15; TH7 pixels f 13.9 / 14.3, ↓ 10.3 / 11.0; breakdown at load 17.7: `setTheme` 0.34,
resolve 2.14 (2560), derive of everything 10.

After (`ThBudget.timing`, load 4.1):

| Row | 1440 × 900 | 2560 × 1440 | Budget |
|---|---|---|---|
| seed nudge, one preview | 0.83 / 0.89 | 1.62 / 1.70 | 4 |
| seed nudge, Pair view | 1.70 / 1.91 | 2.14 / 2.27 | 4 |
| light background, one preview | 1.81 / 2.04 | 2.56 / 2.96 | 4 |
| light background, Pair view | 1.86 / 1.91 | 2.56 / 2.90 | 4 |
| probes on a value-key change | 2.49 / 2.60 | 5.27 / 5.74 | 10 |
| reach | 0.95 / 1.35 | 1.97 / 2.00 | 4 |
| live resize, one preview | 1.05 / 1.32 | 1.71 / 1.87 | 4 |
| live resize, Pair view | 1.80 / 1.88 | 2.16 / 2.23 | 4 |
| embed added to a pointer move (median) | 0.10 | 0.36 | 0.5 |
| Check ↓ to a scene shown before | 0.57 / 0.71 | 1.22 / 1.48 | 4 |
| Check f in a scene shown before | 1.52 / 1.72 | 2.26 / 2.40 | 4 |
| Check ↓ to a scene not shown yet | 2.07 / 2.29 | 4.22 / 4.45 | 10 |

The packages' own harnesses on the same build at load 4.1: TH5b every key and click ≤ 1.7 ms p95
(`a` on the Terminal page 2.8); TH15 window frame 1.09 / 1.48 ms at 1440 × 900 (2.34 before);
TH7 pixels f 2.97 / 3.32, ↓ 2.05 / 2.32 (at 1440 × 900, its first visits included), `a` (every failure
as one edit, its own 50 ms budget) 11.6 / 12.3. Not measured on a quiet machine: the end batch.

## Tests and what each would catch

- `ThHeader` "header: from 80 to 200 columns every toolbar item is drawn whole": an item cut at the
  row's edge (FX12's 140-column cut) or overlapping another.
- "a wider terminal never shows less": a squeeze step taken out of order.
- "at 140 columns the note … is whole": the FX12 regression itself.
- "header (GUI): … every part is drawn whole": a part wider in the UI font than its cells, an
  ellipsised header text, from 640 × 420 to 2560 points.
- "filter: …" (7 checks): typed text not narrowing, pills not following, Esc not clearing, the
  field or `×` not acting by a press (cells and pixels).
- "contrast: …" (7 checks): `C` or a press not setting the level, targets not following it, the `#@`
  line missing, `f` not reaching the High target, `F` losing the level.
- "exact: …" (4 checks): a faster path giving another luminance, solve, theme or palette word.
- "reach: …", "parked: …" (5 checks): the reach not pending or drawn for another selection, a parked
  scene shown stale or with the wrong map.
- `ThBudget.timing`: any budget missed at either size.
- `tests/scenarios/TH18_theme_header.txt`, `tests/gui/th18_header.txt`: the same by keys and presses
  in the real binaries.

## Docs to write

- Guide, themes chapter (`manual/Manual/Guide/Themes.lean`): the header's filter (`/`, typed text,
  Enter / arrows end typing, Esc or `×` clears; matches slot key, heading, group, VS Code key; a seed's
  name or group; a failure's ink, surface or place; the pills count what it keeps, the toolbar total
  stays the theme's) and the Contrast control (`Contrast ◂ Normal ▸`, key `C`, a press toggles; Normal =
  WCAG AA text 4.5, large text and marks 3; High = text 7, large text and marks 4.5; saved as
  `#@ contrast = high`; the rules solve for it, and the counts, the Check page, `f`, `a`, `F` follow it).
- Guide, themes chapter: the header at narrow widths (the order of
  `docs/decisions/WP7-TH18-budgets-header.md` section 2.6; nothing is cut in half; Undo, Redo, Cancel,
  Follow macOS and Contrast keep their keys `z`, `Z`, `M`, `C` when they go).
- Key reference (`manual/Manual/Guide/KeyReference.lean`): designer keys `/` (filter) and `C`
  (contrast level).
- Architecture chapter of the designer: the reach job (`AppJob.themeReach`, `AppMsg.themeReach`,
  `ThemePreview.runReach`, `reachMsg`: drawn in place unless the step drew the frame again, pending
  until the job answers); parked scenes (`ThemeEditorState.parked`, `ThemePreview.park`); the failing
  pairs once per step (`ThemeEditorState.failsMemo`, `ThemeEditor.failuresKey`); the derive's memo of
  solves and its tasks (`ThemeRecipe.memoOf`, `memoTasks`), `bgCh` reading `Env.tints`;
  `Theme.ofSpec` in one pass; `ThemePalette.wordIn` in place; `Screen.resolve`'s optional `f?`;
  `Color.decodeTable`, `gamutMapWith`, `Rgb.ofOkLchWith`; `ThemeRecipe.fit (keepContrast)`,
  `ThemeSpec.designRecipe contrast?`, `AppJob.themeRecipe`'s fourth field; the budgets table above.
- FEATURES rows: the designer's filter (test `LeanTests/ThHeader.lean` "TH18 filter: …",
  `tests/scenarios/TH18_theme_header.txt`); the Contrast control (`ThHeader` "TH18 contrast: …",
  `tests/gui/th18_header.txt`); the header at narrow widths (`ThHeader` "TH18 header: …");
  the designer's budgets (`LeanTests/ThBudget.lean` `timing`).
- Manual text made wrong: wherever the themes chapter or `CommandReference.lean` /
  `KeyReference.lean` quote the toolbar as "Undo, Redo, Cancel, Save … N seeds · N overrides · N ✗"
  with "below 100 columns" rules (now the squeeze order), and the pills row (now starts with the
  filter field); the designer screenshot (`theme-editor`) is stale (filter field and Contrast control).
- QA-GUI / smoke list: the new flow `tests/gui/th18_header.txt` (in `scripts/gui-smoke.sh`'s theme block).
