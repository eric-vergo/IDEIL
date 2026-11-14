# WP7-FX-TX2 status: what looking at a formula may cost

Branch `wt-fx-tx2` in `/Users/eric/Github/IDEIL-wt-fx-tx2`, from main `31a5740b`. Model: Opus.
Spec: the task brief (the findings AB1-AB13 of the review RV-TX, `/tmp/ideil-review/RV-TX-*`),
`docs/PLAN-7.md` sections 1, 2, 4.2, 5, 6. Scratch `/tmp/fx-tx2-*`. Preconditions FX-TX, TX8,
FX-FE2 merged (markers present).

## Steps

- [x] 0. Worktree, symlinks, build directories cloned (`.lake`, `manual/.lake`, `proofs/.lake`;
      LeAnTeX at the pinned `c2a35fa` in all three); baseline build green.
- [x] 1. Reproduced on the baseline: AB1 (the reviewer's driver over lines 12-28 of
      `c/ideil_gui_imgmem.c`: scenarios 1, 2, 3, 5, 8 never return), AB2 (`masks.lean`: one
      3,388,028 x 36 mask, two of 30 x 6,775,971; through the reducer a 2,904,024 x 31 mask).
- [ ] 2. AB1, AB11: the C mask store (eviction, per-mask cap, bytes counted, an index; the
      pool's length check); its statistics; the GUI flow that drives the real store.
- [ ] 3. AB2: LeAnTeX `maxSize`; formula limits; masks clipped to the visible part; caps; fill
      off the frame path; coverage without boxing.
- [ ] 4. AB3, AB5: pane rows capped; the hover's formula budget.
- [ ] 5. AB4, AB6, AB7, AB8, AB10, AB12: per-frame and quadratic work.
- [ ] 6. AB9, AB13: the cache property test, `math_parity.sh`'s output folder.
- [ ] 7. Measurements, records, gate, main merged.

## Evidence

(filled in as the steps land)

## Docs to write

(filled in at the end)
