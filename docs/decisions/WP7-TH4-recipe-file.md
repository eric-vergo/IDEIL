# WP7-TH4: the recipe in theme.conf

2026-11-13, TH4. The theme designer's recipe (seeds, controls, overrides, pins, links, the light
and dark pair) is kept in `theme.conf` as `#@` lines after the written-out slot lines (the owner's
decision; the sidecar `theme.design.conf` was the alternative he did not take). This package adds
the file-level reader and writer in `Ideil/Project/ThemeFile.lean` over TH3's line format
(`ThemeRecipe.toLines`, `ThemeRecipe.ofLines`).

## The slot lines win, and the recipe is made to agree with them

- **Chosen: on load, every slot whose line differs from what the recipe derives in its shown mode
  becomes an override** (`ThemeRecipe.exactify r sp m false`: seeds and the other mode kept, no
  link inferred), and the slot is listed in `Contents.editedOutside`. The shown mode's name and the
  radius come from the `name` and `radius` lines. Older builds read only the slot lines, so a file
  edited by hand or by an older build must keep meaning what its slot lines say.
- *Re-fit the whole recipe* (`ThemeRecipe.fit`): moves the seeds and controls when one line was
  edited, and costs a grid search. Rejected.
- *Drop the recipe when a line disagrees*: loses the design for one edited colour. Rejected.
- An override of a surface can move a slot solved on it, so `reconcile` repeats `exactify` (at most
  four passes) until the recipe derives the slot lines exactly; slots that follow an edited slot
  by a link get overrides of their own lines' values (editing `token.keyword` gives overrides for
  `token.keyword`, `token.hashCommand` and `token.interp`), and only the edited one is listed.
- **Save reconciles too** (`toText`), so a file written by IDEiL never has a slot line and a recipe
  that disagree.

## Hostile lines are rejected before the recipe reader sees them

- **Chosen: a filter in the file reader** (`recipeOf`): a trimmed `#@` line longer than 512
  characters, holding a `hostileChar` (C0, DEL, C1, U+2028/2029, the bidirectional and invisible
  characters of `Ideil.Core.Invisible`) or past the first 4096 `#@` lines is set aside and reported
  by number, merged with the lines `ThemeRecipe.ofLines` does not understand.
- *Filter inside `ThemeRecipe.ofLines`*: the recipe module is the UI core's pure line format and
  TH3's; the limits are a property of reading a file someone else may have written. Kept here.
- Names are cleaned on read and on write (`cleanName`: those characters removed, at most 256
  characters, trimmed), so that a name typed in the designer reads back the same and print then
  parse stays the identity.
- Without the `#@ recipe 1` header the file has no recipe and no `#@` line is reported, so a file of
  today (or one with hand-written `#@` comments) reads and reports exactly as before.

## The fuzz targets

- `settings-recipe` now also runs the file-level line reader with hostile lines (oversized,
  control, separator, bidirectional and invisible characters, truncated keys and values) and
  checks that each is reported and that print then parse is the identity.
- `settings-theme-file` reads, writes and reads whole files. Reading a file with a recipe derives
  it (about 36 ms for a random recipe under load), so the full round trip runs on one input in
  eight, chosen by the input's hash, and the rest are only scanned: about 2.2 s at the stage's
  count instead of 18 s.

## Defaults taken, pending the owner's review

1. The limits: a `#@` line of at most 512 characters, at most 4096 `#@` lines, names of at most 256
   characters.
2. Bidirectional and invisible characters are removed from theme names (as control characters
   are), not shown with a marker.
3. "Edited outside" is reported by the loader for the designer to show; it is not itself written to
   the file (after the next Save the slot is an ordinary override).
4. `ThemeFile.save` (Preferences: Save Theme, the theme editor of today) still writes no recipe;
   only `ThemeFile.saveRecipe` (for the designer) writes one. Replaced since: Save Theme outside the
   designer writes the designer's recipe (`ThemeFile.saveRecipeFor`; the FX-THb decision file).
