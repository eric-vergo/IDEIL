# WP7-TH3 status: rules, recipe, derive and Fit

Branch `wt-th3` in `../IDEIL-wt-th3`, from `2ed307db`. Model: Opus.

## Plan

1. `Ideil/UI/ThemeRules.lean`: modes, seeds, ladder steps, contrast tiers and their targets, the rule
   language and the 188-row rule table (fg rule, bg rule, flags per slot); declared pairs and the
   per-page count of contrast problems.
2. `Ideil/UI/ThemeRecipe.lean`: the recipe (seeds, controls, overrides per mode, pins, links), `derive`
   (both modes), `fit` (any spec to seeds plus the fewest overrides, exact), link inference, `feeds`,
   `fixPair`, the pair re-solve for the other mode, the `#@` line printer and parser, and the
   recipe-native presets IDEiL Dark and IDEiL Light (added to `ThemeSpec.presets` and the Color Theme
   pick; the default stays Dark 2026).
3. `LeanTests/ThRecipe.lean` (in `ideil-gui-test`): every slot has a rule; no link cycles; Fit then
   derive reproduces every preset exactly; derive then Fit returns the recipe; `#@` round trip;
   every derived pair of the IDEiL presets meets its target in both modes (worst cases listed);
   changing one seed changes exactly the slots it feeds; `fixPair`; fidelity report against Dark 2026
   and Light 2026 (report only). A fuzz target for the `#@` parser.
4. Docs: FEATURES row, THEMES.md, themes chapter, decision file, API pages.
5. Gate: build `--wfail`, own tests, `qa.sh --quick`; main merged.

## Steps

- [x] 1. Rules module (`Ideil/UI/ThemeRules.lean`)
- [x] 2. Recipe module (`Ideil/UI/ThemeRecipe.lean`); commands `themeIdeilDark`, `themeIdeilLight`
      (Color Theme pick, palette, View menu); `ThemeSpec.presets` moved to the recipe module
- [x] 3. Tests: `LeanTests/ThRecipe.lean`, 23 checks; `ideil-gui-test` 3675 passed, 0 failed;
      fuzz target `settings-recipe` (a planted bug is found and shrunk; 462,500 inputs in a 60 s
      long run, FUZZ PASS)
- [x] 4. Docs: guide and architecture chapter, THEMES.md, FEATURES rows, coverage map, decision
      file, BUGS row QA10-TH3-01, API pages
- [x] 5. Gate and merge. Before the merge: `qa.sh --quick` with every stage ok but `docs` (the
      generated command reference was stale; regenerated, `docs-build.sh` alone: PASS). Main
      (`f9f78c30`+) merged: conflicts in `Commands.lean`, `BUGS.md`, `coverage.tsv` (both sides
      kept); purity chapter, API pages and command reference regenerated. `qa.sh --quick` on the
      merged branch: every stage ok except `engine-unit` (timeout 124 under load, the failing check
      EN6's "pool bridge: the first file's worker is kept"); `ideil-engine-test` alone: 423 passed,
      0 failed.
- [x] 6. Landing round 1: main (`980cc6b8`, FE9) merged; the conflicts in `docs/qa/BUGS.md` and
      `manual/coverage.tsv` were two blocks appended at the same place (TH3, FE9): both kept.
      Purity chapter and API pages regenerated (unchanged). Build `--wfail` with every test
      executable: ok; `ideil-gui-test` 3723 passed, 0 failed; `qa.sh --quick` on the merge: QA PASS (669 s; `engine-unit` passed on its retry, the first run failing B6 evalScratch under load).

## Measurements (load average 12 to 40, not under the timing lock)

- `derive` of 188 slots: 6 to 8 ms (compiled); `fit` of a preset: 126 to 166 ms.
- Fit of the presets: Dark 2026 112 overrides and 49 links, Dark Modern 119/38, Dark+ 140/34,
  Dark (16 colours) 134/42, Light+ 127/45, Light 2026 110/51, the terminal's Dark 2026 144/29,
  IDEiL Dark 0/0, IDEiL Light (fitted in the light mode) 53/10.
- Fidelity of the default seeds (report only): IDEiL Dark against Dark 2026 mean ΔE OK 0.08 (104 of
  224 colours within 0.02); IDEiL Light against Light 2026 mean 0.14 (44 within 0.02).
