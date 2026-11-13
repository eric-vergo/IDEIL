# WP7-TH3: theme rules, recipes, derive and Fit

2026-11-13, TH3. The theme designer's model is seeds and roles: a few seed colours and controls,
and a written rule for every one of the 188 slots, solved for contrast in OKLCH; any slot can be
overridden, pinned, linked or reset; Fit turns any existing theme into a recipe. This package adds
the rule table (`Ideil/UI/ThemeRules.lean`), the recipe with derive, Fit and the edits
(`Ideil/UI/ThemeRecipe.lean`), and IDEiL's recipe-native presets IDEiL Dark and IDEiL Light. The slot
keys, the `key = style` lines, `ThemeSpec`, `Theme.ofSpec`, the generator and the VS Code presets
are unchanged.

## Seeds are 8-bit colours read back from anchor slots

- **Chosen: every seed is an exact `Rgb`, and each has an anchor slot whose rule keeps it as picked
  wherever it meets its target in the recipe's native mode** (`Seed.anchor`: `editor` for the
  background, `chrome.accent`, `diag.error`, …, `semantic.variable`). Fit reads a seed off its
  anchor, so deriving then fitting a recipe gives its seeds back exactly.
- *Seeds as hue and chroma only, every lightness solved*: the 8-bit rounding of the derived colour
  loses the seed's exact hue and chroma (by about a degree at chroma 0.1), so Fit could not give
  the recipe back and the round trip would only hold up to a tolerance. Rejected. A seed's hue and
  chroma are still what the other mode uses.
- **The other mode** keeps each seed's hue and chroma and solves its lightness so that it keeps the
  contrast it had against the native background (and at least the tier's minimum). One recipe
  therefore gives both modes, and a light mode generated from a dark one reaches every target the
  dark one reaches.

## Rules are contrast targets on the surfaces TH2 measured

- **Chosen: the neutral ladder is a list of WCAG ratios from the background** (`Step`, scaled by
  the spread control), and every text or mark rule is solved against *every* surface the slot is
  drawn on (`ThemeSlot.surfaces`, a slot with its own explicit surface on that alone, the editor's
  text on every code surface). Tiers have a design ratio and a minimum, the minimum being WCAG 2.
- *Fixed lightness steps in OKLCH*: easier to read, but a step's contrast would change with the
  background, and the targets are contrast ratios. Rejected.
- **Text on a tinted surface is solved against the tint's ladder step times 1.05**, a neutral at
  least as hard as any tint of that step (a tint lands within an 8-bit step of its ratio). Solved
  against the tint itself, a hue change of the accent moved the selection's luminance by a rounding
  step and with it every syntax colour; with the stand-in, changing a seed changes exactly the slots
  it feeds. The stand-in applies while the surface shows its rule's tint (a value test), so it does
  not depend on how an override or a link produced it.
- **Where a design ratio is out of reach** but white (or black) meets the minimum, the colour is
  solved to 97 % of the extreme's ratio, keeping its hue, rather than jumping to the extreme.
- Text on a solid accent or status fill is white: the fill is solved so that white on it reaches the
  text target, in both modes.

## Overrides, pins and links

- An override is a slot's whole style in one mode and wins over everything. A pin is a slot whose
  present value in both modes is captured as overrides and that Fix never moves (the other mode's
  re-solve copies it). A link makes a slot's colours (the channels it uses) follow another slot's;
  `link?` refuses one that would make a cycle with the recipe's or the table's links. Reset removes
  the override and the pin and may give the default colour.

## Fit

- **Seeds** from the anchors where they are explicit colours, **controls** by a coordinate search
  over a grid (spread, tint, contrast) starting from the defaults, with the base recipe's value kept
  among equals and no link read, so that the search depends only on the seeds and the spec and
  fitting is idempotent. *A full grid search* needs 70 derives against the search's 14;
  *starting from the base recipe's controls* was not idempotent (a second Fit of Dark 2026 moved the
  spread). Rejected.
- **Overrides** backgrounds first, then foregrounds, each in the order of the links, so that a slot
  that follows an overridden slot needs no override of its own; a link to an equal earlier-found
  slot replaces an override where it reproduces the slot exactly (`inferLinks`). The tolerance of the
  import's link inference (ΔE OK 0.02, `ThemeRecipe.inferLinks`) is for TH8; Fit links only on exact
  equality, since its result must reproduce the spec exactly.
- A final pass overrides any slot still different, so `derive (fit sp m) m == sp.complete` holds for
  every spec (tested on all eight presets and the two terminal variants).

## Names and places

- The mode type is `ThemeRules.ThemeMode`, not `Mode`: `Ideil.UI.Mode` (the editor's mode) already
  exists and both namespaces are opened together.
- `ThemeSpec.presets` moved to `ThemeRecipe.lean` (same name), since it now holds the derived
  IDEiL presets and `ThemeSpec.lean` cannot import the recipe.
- `Seeds` fields `attr` and `var` (`attribute` and `variable` are Lean keywords).

## Defaults taken, pending the owner's review

1. IDEiL's seeds are VS Code Dark 2026's hues picked for the dark mode, with the error (`#FF6E69`)
   and the attribute colour (`#70B7F2`) a little lighter so that they keep 4.5:1 on the selection;
   the dark background `#14161A`, the light `#FCFCFD`.
2. In IDEiL Dark and IDEiL Light every line, guide and border reaches 3:1 against its surfaces
   (WCAG 2's non-text target), so they are more visible than VS Code's.
3. IDEiL Dark and IDEiL Light are in the Color Theme pick, the command palette and the View menu,
   after VS Code's presets; the default stays Dark 2026.
4. Fit infers links to equal slots by default (fewer overrides; a later edit of the target moves
   the linked slot too).
5. The git tree's conflict colour takes the warning hue; "modified" takes info (the owner's
   decision), in the gutter and the tree.
6. ANSI black and white swap roles per mode (black a muted grey and white the text colour in the
   dark mode, black near-black and white a muted grey in the light mode), so all sixteen are
   readable on the terminal's background; VS Code's dark black is `#000000`, unreadable there.
7. Shadows stay on the background's own side and are listed, not counted, as contrast failures
   (`docs/qa/BUGS.md` QA10-TH3-01).
