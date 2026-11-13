# WP7-TH12 status: drawing the slots nothing painted

Branch `wt-th12` in `../IDEIL-wt-th12`, from main `146882ba` (TH2, TH13, TH14, TH15, TH6, FE13, FE13b
merged). Model: Opus. Spec: the task brief and the theme designer's architecture record (sections 5 to 9,
12 "TH12"). Decision file: `docs/decisions/WP7-TH12-undrawn-slots.md`.

## Plan

1. Classify the 41 slots: VS Code key and default behaviour; group (a) drawn, group (b) waits for a feature.
2. Draw group (a) area by area (editor, file tree, status and title bars, widgets, diff, terminal panel),
   each with its `drawnIn`, docstring, THEMES.md list and scene region in the same commit.
3. Tests: the reach partition and provenance checks green; one owner-probe check per drawn slot (a click
   on it names it); a hidden GUI run clicking five of them.
4. Contrast of IDEiL Dark and Light with the new elements; timing of the keystroke frame and scrolling.
5. Goldens and digests re-baselined once, in their own commit.
6. Docs: decision file, THEMES.md, the themes chapter, FEATURES, BUGS, API pages.
7. Gate (light), main merged.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake`, `manual/.lake`, `proofs/.lake`); build clean.
- [x] 1. Classification: 24 slots drawn (group (a)), 17 wait for a feature (group (b)); VS Code's
      behaviour read from the test copy's bundle (`/tmp/ideil-vscode`, CSS and theme rules).
- [x] 2. Drawn: editor (current line outline, active guide, bracket outline, selection highlight,
      inactive selection, whitespace in the selection, hover word), diff text, terminal panel,
      tree git colours, section headers, status item kinds, scroll shadow, menu separators,
      picker group labels (`00c8180a`, `37c8b950`).
- [x] 3. `LeanTests/ThDraw.lean` (`IDEIL_TH12_ONLY=1`): a click per slot, the presets' look,
      IDEiL Dark / Light contrast, group (b); reach partition green; pairs skip ink drawn in its
      own surface's colour.
