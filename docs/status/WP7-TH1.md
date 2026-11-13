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

- [x] 1. Module (`Ideil/Core/Color.lean`); imports only `Ideil.Core.Hex`
- [x] 2. Tests: `LeanTests/ThColor.lean`, 31 checks, all pass. The `solveL` property over 1000 seeded
      cases: 745 `ok` (each meets its target on its side after hex and back), 255 `unreachable` (each
      one where white / black fails too)
- [x] 3. V2Theme: `rgbOf?` gives `Rgb`, check 5 uses `Ideil.Core.Color.contrast`; its 47 checks pass
- [x] 4. Docs: decision `docs/decisions/WP7-TH1-colour-core.md`, `docs/THIRD-PARTY.md` section
      (OKLab constants public domain; Machado matrices left out: no stated terms), Core chapter,
      API page
- [ ] 5. `qa.sh --quick`, main merged, rebuild, own tests again
