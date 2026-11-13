# WP7-TH9 status: the light and dark pair, and following the macOS appearance

Branch `wt-th9` in `../IDEIL-wt-th9`, from main `05226d45` (TH15, TH6, TH5b, TH5, TH3, TH4, FE6
merged). Model: Opus. Spec: the task brief (no block in `docs/PLAN-7.md`), the theme designer's
architecture record (the Pair view, "changes to planned packages" for TH9), the notes of TH3, TH6,
TH15 and FE6, decision 81 (no colour-blindness view).

## Plan

1. Recipe: both modes kept (the edited mode and the other mode's overrides), generation of the
   other mode (`ThemeRecipe.pair`), the `#@` format extended compatibly; fuzz targets.
2. Designer: Mode Dark|Light switch, Follow macOS control, Pair `P` (cells and pixels).
3. Pair view: two previews of the same scene, one per mode, each resolved with its own palette
   (GUI: two embeds; terminal: two cell copies).
4. Following the macOS appearance: read the system appearance in plain C (no Objective-C), apply
   the matching mode live, web tabs in step; a simulated flip for tests.
5. Tests: contrast of the generated mode, Pair view, appearance flip (hidden GUI script), file
   round trip; pty scenario; timing under the lock.
6. Docs: FEATURES rows, guide, themes chapter, decision file, BUGS rows, API pages.
7. Gate: build `--wfail`, own tests, `qa.sh --quick`; main merged.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake`, `manual/.lake`; leantex for `proofs/`
      cloned from the main checkout at the pinned revision); build current.
- [x] 1. Recipe: `paired`, `follow`, `pairUp` (re-solve, then a lightness fix pass so every met
      target stays met), `#@ pair = on`, `#@ follow = on`; fuzz keys; the theme file's pair
      (`designerRecipe` takes the other mode); `ThPair` checks (a planted fault, no fix pass,
      fails 10 of them).
- [x] 2. Designer: `m` / Mode switch (generates the other mode the first time), `o` generate again,
      `M` / Follow macOS, `P` / Pair control; header parts and controls in cells and pixels;
      targets `theme.mode:<m>`, `theme.follow`, `theme.pair`, `theme.preview.other`.
- [x] 3. Pair view: `Regions.other`, `ThemePreview.otherStep` (the other mode derived again where
      the recipe changed, `ThemeEditor.otherSpec`), `drawOther`, `Draw.designerEmbeds` (two).
- [x] 4. Following: `ThemeFollow` / `ThemeChoice`, `State.followSystem`, `followMacCmd`, the pick's
      entry and title, a hand pick while following (VS Code), `AppMsg.appearance`,
      `c/ideil_gui_appear.c`, `Backend.systemLight`, `Loop.appearanceEvents`, the script step
      `appearance light|dark`, probe keys `theme`, `follow`, `appearance`, `themepair`; launch
      from the file's `#@ follow = on`.
- [x] 5a. Stub checks (`IDEIL_TH9_ONLY=1`: 72 / 0).

## Resume notes

- Next: GUI checks and timing in `ThPair.runAll` / `runTiming`; the hidden GUI script
  (`tests/gui/th9_pair_follow.txt`); the pty scenario; docs; gate.
