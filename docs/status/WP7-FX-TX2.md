# WP7-FX-TX2 status: what looking at a formula may cost

Branch `wt-fx-tx2` in `/Users/eric/Github/IDEIL-wt-fx-tx2`, from main `31a5740b`. Model: Opus.
Spec: the task brief (the findings AB1-AB13 of the review RV-TX, `/tmp/ideil-review/RV-TX-*`),
`docs/PLAN-7.md` sections 1, 2, 4.2, 5, 6. Scratch `/tmp/fx-tx2-*`. Preconditions FX-TX, TX8,
FX-FE2 merged (markers present). Decision file: `docs/decisions/WP7-FX-TX2-formula-cost.md`.
LeAnTeX: `856cb93` (two commits on its main, pushed to its private origin; visibility checked
PRIVATE before and after each push); the pin moved in `lakefile.lean` and the root, `manual/` and
`proofs/` manifests together.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned (`.lake`, `manual/.lake`, `proofs/.lake`);
      baseline build green.
- [x] 1. Reproduced on the baseline: AB1 (the reviewer's driver over lines 12-28 of
      `c/ideil_gui_imgmem.c`: scenarios 1, 2, 3, 5, 8 never return), AB2 (`masks.lean`), AB3, AB4,
      AB5, AB6 (terminal: 25 s to the first frame on 15,000 nested `\sqrt[`; no stack overflow even
      at a 150,000-deep `\sqrt` chain), AB7, AB8, AB12 (the reviewer's probes, `before.log`).
- [x] 2. AB1, AB11: the C mask store (eviction of masks in use only, per-mask cap, bytes counted
      only while pixels or a texture exist, a hash index, `ideil_gui_image_mem_stats`); the op
      pool's length check; `IdeilGui.MaskStore` (the Lean model, the stub's store);
      `Render.masksShown` trusted only while the store evicted nothing; the script step `masks`
      and the probe `masks`; the smoke flow `math_masks` on the real store.
- [x] 3. AB2: LeAnTeX `maxSize` (100 em) and `maxTokens` (20,000); `TexMath` limits (10,000
      source characters, 1,000 em, 10,000 items) with IDEiL's reason; `TexMath.fitShown` (masks
      over 262,144 px cut to what is shown, ops wholly outside left out); a frame's fill bounded
      (262,144 px itself, masks over 65,536 px in a background task, half the store a frame);
      the coverage unboxed.
- [x] 4. AB3 (`State.mathRowsMax`, 200 rows, cut at them), AB5 (`PxHover.opsMax`, hover formulas
      laid out once into the cache).
- [x] 5. AB4 (`State.texEnsureRows`), AB6, AB7, AB8, AB10 (`Infoview.Lay.refresh?`), AB12.
- [x] 6. AB9 (the cache property test varies the formulas' drawing; zoom checks), AB13.
- [x] 7. Measurements, records (BUGS rows `QA10-RVTX-AB1` to `AB13`, decision file).
- [x] 8. Main merged (`c838533c`; conflicts in `scripts/gui-smoke.sh`'s flow list,
      `IdeilGui/Script.lean`'s step list and `docs/qa/BUGS.md`, both sides kept), rebuilt with
      `--wfail` (default targets, the test executables, `ideil-product`, `ideil-gui-product`), own
      tests and static checks again: all green.

## Tests and what each would catch

- `LeanTests/MathCost.lean` (`IDEIL_MATH_COST_ONLY=1`, also in the full stub run):
  - `store: the model's sizes are the C store's …`: a C size changed without the model.
  - `store: the review's nine eviction scenarios return …`: an eviction that does not end or
    lets the store pass its caps (the model reproduces the C store's own counts).
  - `shown: after an eviction, the next frame fills the mask it draws again`: `masksShown`
    trusted after an eviction (the formula's surd would never be drawn again).
  - `masks: …` (six checks): `maxSize` not passed, a limit not applied, IDEiL's reason shown after
    `KaTeX: `, `fitShown` filling whole masks or changing keys on a small scroll.
  - `editor/preview/hover/infoview: …`: an unbounded mask, block or pane row in any of the four
    places; a keystroke frame over 25 ms or over 200 MiB of growth through the stub shell.
  - `hover: …` (two checks): the 462-character bomb laid out on the frame path (3 s before) or
    breaking the op store; hover formulas without a budget.
  - `per frame: …` (four checks): the panes' formulas laid out every frame after the cache starts
    over or in a preview of 2,100 formulas; equal diagnostics compared by value every frame;
    `Laid.extent` making ops.
  - `linear: …` (five checks): quadratic missing-advance bookkeeping, pane wrap or root-index
    approximation; the wrap's pieces changed (a reference copy of the old algorithm).
  - `zoom: …` (six checks): stale formula cells in the infoview, hover or preview after a zoom or
    a change of backing scale.
  - `tools: math_parity.sh refuses …`: the script deleting a folder it did not make.
- `LeanTests/PaneMath.lean` `cache: a cached infoview layout equals a fresh one …`: now varies the
  formulas' drawing; a planted fault (`LayKey.fits` ignoring `mathSig`) fails it.
- `LeanTests/MathEdges.lean` store checks: updated (formulas are cut to what is shown, so
  `Deep.lean` no longer passes the store's first size; the shell check uses a frame of 1,600
  formulas).
- Scenario `130_math_nested_tui`: the terminal's approximation quadratic or recursing without bound
  (15,000 nested `\sqrt[`, `\frac` chains and braces on one line).
- Smoke flow `math_masks`: the real C store hanging or passing its caps in the review's scenarios;
  the review's formulas drawn with masks over the caps; the formulas past the limits not rejected.
- Fuzz extremes (5 new): root indices and command chains in the approximation; the review's
  formulas laid out, cut and filled; formulas past the limits rejected.
- LeAnTeX `DisplayChecks` (4 new): `maxSize` cutting rules and spaces, `none`, infinite and
  negative values; `maxTokens` rejecting a bomb past it.

## Evidence

- Measured under the timing lock (load average 10.6-11.4), the reviewer's probes, interpreted
  (`/tmp/fx-tx2-repro/before.log` without the lock, `after.log`): `$$\rule{1pt}{10000em}$$` 8,071
  → 85 preview rows; nested `\sqrt[` 40,001 characters 8,796 → 160 ms; a line of 100,890
  characters wrapped 439 → 83 ms; preview after the cache starts over 0 → 57 of 57 formulas
  cached, 128 → 42 ms a frame; `Laid.extent` 200 calls at another em 10,050 → 623 µs; frame of 60
  shrunk matrices 39 → 24 ms; the mask through the reducer 2,904,024 × 31 → 2,928 × 31 px.
- Compiled (stub suite, same lock): keystroke frames with the review's formulas 1-2 ms in the
  editor, preview, hover and infoview, resident set +0-4 MiB; the hover over the 462-character
  docstring 3,068 → 13 ms to its first frame (LeAnTeX's `maxTokens`); TX4's keystroke frame with
  864 formulas 3,306 µs (3,292 before, unlocked).
- The real C store (`math_masks`): 9,059 evictions and 5 refusals over the scenarios, `within
  caps` throughout; the formulas' masks filled again after them.
- Selections: `IDEIL_MATH_COST_ONLY=1` 168 passed, `IDEIL_MATH_EDGES_ONLY=1` 129, `IDEIL_TX6_ONLY=1`
  138; `ideil-test` 1,081; `ideil-fuzz --seed 7 --count 2000` FUZZ PASS; pty `101_math_tui`,
  `130_math_nested_tui` OK; LeAnTeX `lake test`: parity 12,272/12,272, layout 11,242, display list
  26 of 26.

## Docs to write

- Guide (math preview): a formula too large to draw shows its source with the rejected-formula
  marking (red, underlined) and the reason in its hover and block row: `IDEiL: formula too large to
  draw (1,100 em wide; at most 1,000)`, likewise `… em high`, `… parts`, `… characters`, `its
  macros expand past 20,000 tokens`. Limits: sizes written in a formula cut to 100 em (KaTeX's
  `maxSize`), 10,000 source characters, 1,000 em wide or high, 10,000 items, macros expanding to
  20,000 tokens. A display formula taller than 200 rows is cut at them (editor block rows,
  Markdown preview, infoview). A hover draws at most 32,768 formula ops; the formulas past them show
  their source. A very large path (stretched delimiter, surd) may appear a frame after its formula.
- `manual/Manual/Architecture/UiMath.lean` lines 125-136: "a new formula is drawn in the frame that
  shows it: no pending state, no placeholder, no late re-layout" is no longer true for a mask over
  65,536 px (filled in a background task, drawn from the first frame after); add the limits of the
  decision file's table, the hover's formulas laid out into the cache, and `texEnsureRows` (the
  panes' formulas on screen ensured every frame).
- `UiMath.lean` lines 185-195: the shell fills the masks a frame draws within `fillFramePx`, larger
  ones in the background; a mask over `maskClipPx` is cut to what is shown
  (`TexMath.fitShown`, called from `PxFrame.formulaOps`, which now also returns the masks).
- `UiMath.lean` lines 268-278: add `LeanTests/MathCost.lean` (`IDEIL_MATH_COST_ONLY=1`), the smoke
  flow `math_masks`, and that `math_parity.sh` refuses an output folder it did not make (it marks
  its own with `.math-parity-out`).
- `manual/Manual/Architecture/GuiRender.lean` lines 94-96: the mask store evicts the least recently
  used past 64 MiB or 2,048 masks, refuses one over 16 MiB, finds keys through a hash index, and
  has a Lean model (`IdeilGui.MaskStore`) the stub backend uses.
- `docs/QA-GUI.md` (probes and steps): the probe `masks` (`masks N bytes B evicted E refused R
  within caps`) and the script step `masks <n> <w> <h>`.
- Architecture facts: `IdeilGui.MaskStore` (new module); `Backend.memStats`; `Render.frame` returns
  whether another frame is wanted (masks not filled yet) and the loop asks for it; `TexMath`'s
  limits and `fitShown`, `stackExtent`; `State.mathRowsMax`, `cutRows`, `texEnsureRows`;
  `Infoview.Lay.refresh?`; `PxHover.formulasShown`, `opsMax`, `withinBudget`, `Mark`;
  `Infoview.wrapItems` no longer `partial`; LeAnTeX `Settings.maxSize` and `Settings.maxTokens`.
- FEATURES rows (none existed for these bounds): "a formula costs a bounded amount to look at"
  (`MathCost: editor/preview/hover/infoview: …`, flow `math_masks`); "a formula too large to draw
  shows its source with the reason" (`MathCost: masks: …`).
- Screenshots: none stale (the rejected marking is unchanged; no golden changed by design).
