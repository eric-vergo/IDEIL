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

- [ ] 1. Rules module
- [ ] 2. Recipe module
- [ ] 3. Tests and fuzz target
- [ ] 4. Docs
- [ ] 5. Gate and merge
