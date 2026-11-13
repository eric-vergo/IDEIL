# WP7-TH1 status: colour core (OKLab/OKLCH, gamut mapping, WCAG contrast, solver, CVD)

Branch `wt-th1` in `../IDEIL-wt-th1`, from `040ddb35`. Model: Opus.

## Plan

1. `Ideil/Core/Color.lean`: `Rgb`, sRGB transfer, OKLab/OKLCH (Ottosson), CSS Color 4 gamut mapping,
   WCAG 2 luminance and ratio, `solveL`, CVD simulation machinery, hex and rounding helpers.
2. `LeanTests/ThColor.lean` (registered in `ideil-gui-test`): reference values, property tests.
3. `LeanTests/V2Theme.lean` uses the product's WCAG functions.
4. Docs: Core chapter section and Modules row, decision file, `api-coverage --update`.
5. Gates: build `--wfail`, own tests, `qa.sh --quick`; main merged.

## Steps

- [ ] 1. Module
- [ ] 2. Tests
- [ ] 3. V2Theme
- [ ] 4. Docs
- [ ] 5. Gates, merge
