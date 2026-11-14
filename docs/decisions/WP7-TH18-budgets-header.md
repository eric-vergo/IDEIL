# WP7-TH18: the theme designer inside its budgets, its header at narrow widths, Filter and Contrast

Spec: the task brief; the theme designer's record (`docs/research/round7/THEME-DESIGNER.md`, sections 3,
9 and 10) and its chosen mock-up (`docs/research/round7/theme-designer/preview-first-mockup.html`); the
status files of TH5b, TH7, TH9, TH15 and FX12. Status: `docs/status/WP7-TH18.md`. Code:
`Ideil/Core/Color.lean`, `Ideil/UI/ThemeSpec.lean` (`Theme.ofSpec`), `Ideil/UI/ThemePalette.lean`,
`Ideil/UI/ThemeRecipe.lean` (the memo of solves, `fit` with a kept contrast), `Ideil/UI/ThemePreview/*`
(parked scenes, the reach job), `Ideil/UI/ThemeEditor/{Header,Pages,Keys,Edit}.lean`,
`Ideil/UI/PxThemeEd.lean`. Tests: `LeanTests/ThBudget.lean`, `LeanTests/ThHeader.lean`,
`tests/scenarios/TH18_theme_header.txt`, `tests/gui/th18_header.txt`.

## 1. Where the time went, measured

The compiled breakdown (`IDEIL_TH18_ONLY=1 IDEIL_TH18_BREAKDOWN=1`) on main at load 17 showed that
the misses were not the scene's drawing:

- `Theme.ofSpec` (every `setTheme`) looked each of its 150 slots up with a linear search over the
  188 styles: 0.34 ms, and a step called it four times (the window, the scene, its palette, the
  re-score). One pass over the styles makes it 0.005 ms.
- `ThemePalette.wordIn` copied the 16-colour table (`extract 4 20`) for every colour it resolved:
  twice per cell in `Screen.resolve` (2.1 ms for the 270 × 62 cells at 2560 × 1440) and twice per
  pair in the re-score. Read in place, and with cells that are already `.rgb` kept, resolve is 0.27 ms.
- A derive (an edit of a background seed derives every slot: 10 ms): the solver evaluated WCAG
  luminance with three powers per test (four tests per step, 32 steps), recomputed the hue's cosine
  and sine and the background's luminance on every step, and rebuilt four colour records per step;
  a derive solved the same rule on the same surfaces for many slots, and recomputed every slot's tint
  the environment already held. With a luminance table, the hue's cosine and sine once per gamut
  mapping, a memo of the distinct solves and the environment's tints: about 2.3 ms; with the distinct
  solves shared out over four tasks, about 1.5 ms. `solveL` itself keeps its written form (the
  `proofs` package proves its answers from that loop, TR13); a faster loop inside it (the background's
  luminance once, the in-gamut colour without records) saved a further 0.1 ms of a derive and was
  taken out again so that the proofs stand.
- The Check page's moves to a failure in another scene rebuilt and probed that scene each time.

## 2. Choices between real alternatives

1. **Exact speed-ups first, background work last.** The brief named running the probes in the
   background above a preview size and drawing the Pair view's second preview a step later. With the
   costs above removed, the probes are 5.3 ms at 2560 × 1440 (budget 10) and the Pair view's nudge 2.1
   ms (budget 4), so neither is deferred: the frame after an edit is exact in both previews.
2. **The reach goes to a job only when the step already drew the frame again.** A selection change
   alone draws the reach in place (2 ms at 2560 × 1440). When the same step drew the frame again (another
   scene, a map decoded again, a colour edit with a new value key) the reach is asked of
   `AppJob.themeReach` and the outlines are pending (none drawn) until it answers, so no step pays for
   both, and an answer for another selection, scene or key is dropped: the outlines never name the
   wrong slot.
3. **Parked scenes rather than a probe job.** The scenes shown before at the visible size keep their
   port and cache (`ThemeEditorState.parked`, at most the ten scenes); showing one again draws it under
   the theme of the moment and keeps its map, owners and reach while their keys hold. The Check page's
   moves between failures in different scenes cost 1.2 ms at 2560 × 1440 after the first visit.
4. **Parallel solves.** The distinct solves of a derive are pure and independent; `memoOf` shares
   them over `memoTasks` (4) tasks of the runtime's thread pool. The result is the same; under a heavy
   machine load the tasks wait for threads, so the end batch's quiet machine is the measure.
5. **The failing pairs once per step.** The header now measures its parts to choose its form, and
   every frame read the failing pairs again (the window frame went from 1.1 to 4.5 ms at 1440 × 900);
   `ThemeCheck.kick` keeps them with the digest of their inputs (`failsMemo`).
6. **The header degrades in one fixed order** (`ThemeEditor.squeezes`), each step shortening an
   item or dropping the least important one: the seeds and overrides counts; the terminal note
   shortened; Undo, Redo, Cancel and Follow macOS (the record's "into ⋯" group: there is no ⋯ menu, their
   keys stay); the Contrast control (`C` stays); the word Mode; the terminal note shortened again;
   `● edited` to `●`; the theme's name loses whole units (a parenthesised group is one) with `…`; the
   note; the name. In the GUI each part is measured in the UI font and given at least that many cells,
   so no text is ellipsised or runs into the next item. An imported theme's line loses whole items of
   its summary from the end, then the file, then the name.
7. **The Contrast control is the recipe's** (`ThemeRecipe.contrast`, TH3): the record lists it in the
   toolbar and the mock-up shows `Contrast ◂ Normal ▸`, and the recipe already holds the control with
   its `#@ contrast` line. Normal is WCAG AA (text 4.5, large text and marks 3); High is text 7, large
   text and marks 4.5 (AAA for text; WCAG has no AAA level for marks, and the recipe's High solves marks
   for 4.5). Changing it is an edit of the recipe: the rules solve for its targets (the colours move,
   as the record's control means), and the counts, the Check page, `f`, `a` and the card judge against
   it; `F` fits again with the level it was pressed at kept.

## 3. Defaults taken, pending the owner's review

1. **Filter**: `/` (or a press on the field) takes typing; the list on every page keeps the slots
   whose key, heading, group or VS Code key contains the text, ignoring case (a seed by its name or
   group; a Check failure by its ink, surface or place); headings with nothing under them go; the page
   pills' `●N` and `✗N` count what it keeps; the toolbar's total stays the whole theme's. Enter, Tab or
   an arrow ends the typing (the arrows also move on the kept rows); Esc clears it (while typing, and
   after when no card is open); `×` at the field's end clears it. The preview, pointing and the tray are
   unaffected.
2. **Contrast**: the key is `C` (`c` is the colour-blindness key, which says the view is not
   available); a press on the control toggles Normal and High; the hint row names the targets.
3. **Header at narrow widths**: the order of section 2.6; the filter prompt is `⌕ filter values  /`
   from 110 columns and `⌕ /` below.
4. **The reach while a job prepares it**: no outline is drawn (pending), rather than the previous
   outline.
