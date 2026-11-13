# WP7-DM2 status: the Blueprint disk-image art (generator and reference)

Branch `wt-dm2` in `/Users/eric/Github/IDEIL-wt-dm2`, from main `74fa5f68`. Model: Opus. Spec: the task brief
(no PLAN-7 block); discovery `/tmp/doc4-input/dmg-discovery.json`, variant `blueprint`. Scratch `/tmp/dm2-*`,
variants `/tmp/dm2-variants/`. Evidence `docs/qa/round8/dm/`.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned.
- [x] 1. Reference pictures copied to `docs/qa/round8/dm/reference-blueprint-*.png`.
- [x] 2. `scripts/dmg-art.py`: drafting sheet from parameters, font-free stroke lettering, 1x and 2x.
- [x] 3. Committed default `mac/dmg-background.png`, `@2x`; `--check` drift test; contrast print and assertion.
- [x] 4. Window mock-ups (light, dark) for the stroke lettering and the font alternative; evidence and /tmp.
- [x] 5. Ledger (PURITY) and NonLean chapter, qa stage `dmg-art-sync` beside icon-sync, Testing chapter, MAC-APP.md,
      decision `docs/decisions/WP7-DM2-blueprint-art.md`. No FEATURES row: nothing user-visible until the build
      places the art (DM3 adds the row).
- [ ] 6. Light gate; main merged; rebuilt; status.
