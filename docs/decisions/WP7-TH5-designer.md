# WP7-TH5: the preview-first theme designer in cells

Spec: the theme designer's architecture record (round 7, design run; to be copied to
`docs/research/round7/THEME-DESIGNER.md`), sections 1 to 6 and 9 to 12, package "TH5"; the owner's
decisions 70 to 74 ("Preview first"); the mock-up's "Preview first" variant. Status:
`docs/status/WP7-TH5.md`. Code: `Ideil/UI/ThemeEditor.lean` and `Ideil/UI/ThemeEditor/*.lean`,
`Ideil/UI/ThemePreview/{Cache,Kick}.lean`, the designer's state in `Ideil/UI/ColorPicker.lean`,
`AppJob.themeOwner` / `themeProbe` and `AppMsg.themeOwner` / `themePairs`. Tests:
`LeanTests/ThDesigner.lean`, the pty scenarios 72, 86 and 129, the rewritten theme checks.

The GUI shows the scene's terminal rendition in its preview until the GUI compositor lands: **the
designer is not releasable in the GUI before then.**

## 1. Where the code differs from the record

1. **Two more modules.** `ThemeEditor/Layout.lean` (the regions, shared by drawing, keys and
   `kick`) and `ThemeEditor/Edit.lean` (the recipe edits and the partial re-derive) join the
   record's seven.
2. **The scene handle is a structure of closures.** `ThemePreview.Port` holds the built scene as
   closures (`frame : ThemeSpec → Screen`, `pal`), so the designer's state names no `State` without
   an unsafe cast or a recursive `State`. It lives in `Cache.lean`, built in `Kick.lean`.
3. **`Selection` instead of `Sum (ThemeSlot × Channel) Nat`** in `ReachKey`: a slot channel or a seed.
4. **The cache keeps the owner column and the scores.** `Cache.owners` (with its owner key and
   shape) lets a value re-decode merge the column again without a job; `Cache.ratios` and
   `Cache.scored` hold the pairs re-scored under the edited theme.
5. **`PxFrame.blitCells` is not used** for the preview: the designer sits below `PxFrame` in the
   import graph, and the copy also underlines the reach; `drawPreview` does both in one loop.
6. **Pointing in the GUI** uses the press's cell (`Mouse.col`, `row`), which the GUI already gives in
   host cells; no hover yet (the probe line follows clicks and `t`).

## 2. Choices between real alternatives

1. **Only the slots an edit reaches are derived again** (`ThemeEditor.rederive`): a seed's users, or
   the edited slot, closed under what a slot is read from (the rule table's links, the recipe's
   links, the surfaces its text is solved on); the ladder is kept for a seed other than the
   background. A whole `derive` costs 6 to 8 ms against the 4 ms of a colour edit. Caching the
   ladder alone would leave the 188 rule evaluations; editing the spec directly would lose the
   links (a keyword edit must move `token.hashCommand` too). A test checks the partial result
   against a whole `derive` for every seed and a set of slot edits.
2. **The recipe is fitted on the first recipe edit**, not on opening: a VS Code preset needs
   `ThemeRecipe.fit` (about 150 ms) to become seeds and overrides; opening the designer only to
   look costs nothing, and the first edit pays it once. The list shows `preset` as the source until
   then. A third background job would have kept it off the main thread; the record lists two.
3. **Undo groups a picker's edits**: the picker's opening pushes the entry its live edits share;
   closing it with the theme unchanged takes the entry back with the name.

## 3. Defaults taken, pending the owner's review

1. The designer opens on the Palette page with the Background seed selected (the mock-up's state).
2. `Enter` opens the card; `Enter` again opens the colour picker on the selection (the cell picker,
   in the list column); `Esc` stops stepping, then closes the card, then closes the tab.
3. `l` links the selected slot to the value `g` would go to, or unlinks it.
4. `i`, `u`, `d`, `D` keep their meanings (italic, underline, foreground / background to the
   default); `b` now switches between the foreground and the background (it opened the background
   picker before).
5. The wide arrangement needs a 60 × 16 preview (the record's); a 120-column terminal with the side
   bar is narrow (`v` shows the preview).
6. The record's open questions take their recommended answers: a narrow window shows the scene as
   the app would at that size (`v` widens it); pairs in the terminal's own colours are "not
   measurable"; a click selects the slot that controls the element (`g` goes to the value it
   follows); `c` says the colour-blindness view is not available yet.
7. The Check page holds a note until the audit lands.
