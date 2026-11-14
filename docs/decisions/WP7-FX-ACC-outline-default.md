# The cursor line's outline when a background is left default

## Context

The GUI outlines the focused group's cursor line with four 1-point edges (`drawEditorLine`,
`Ideil/UI/View/Editor.lean`) in `editor.currentLineBorder`; a theme that leaves it unset draws each
edge in the colour of the cells under it (the left edge in the gutter's last point, the others on
the line's outer points), so the outline is invisible, as VS Code draws no border without
`editor.lineHighlightBorder`. When the line's or the gutter's background was itself left at
`Color.default`, the edge was made with colour `default`, and the raylib backend paints a
decoration at `default` in the decoration line's colour (`chrome.borderLine`, `#474747` built in):
a visible grey box instead of no outline.

None of the eight built-in presets shows it: the two whose editor background is the terminal's
default (Dark+ and Dark (16 colours)) both set `editor.currentLineBorder`. It shows for the
hand-built themes without slots (`Theme.gui`, `Theme.dark`) and for a theme file that sets neither
the backgrounds nor the border (hidden shots in `docs/status/WP7-FX-ACC.md`).

## Decision

`ThemePalette.solidBg t c` turns a `default` background into the colour the palette draws there
(the theme's `editor.bg`, else the built-in `#1E1E1E`) as `.rgb`; the outline's edges take their
fallback colour through it. A stub check holds every preset, both hand-built themes and a theme
that sets no colour to an outline with no edge at `default`.

## Alternatives

- Let a theme without `currentLineBorder` draw the left edge in the line's background, as the
  other edges are. That would make `Theme.gui` and Dark+ draw alike again (U10a's identity), but
  every preset that gives the line a background and no border (Dark 2026, Light 2026, IDEiL Dark
  and Light) would then show a one-point stub of the line's colour in the gutter. Rejected.
- Give `Theme.gui` Dark+'s slots in U10a, so both themes carry `#282828`. That would hide every
  slot-only colour from the comparison, which is what U10a guards. Rejected.

## Consequence for U10a

`Theme.gui` has no slots, so it cannot know Dark+'s `editor.currentLineBorder` (`#282828`). The
two frames now differ in exactly one decoration, the outline's left edge (`#1E1E1E`, the gutter,
under `Theme.gui`; `#282828` under Dark+), and U10a checks that this is the only difference (its
check names keep their old text as a prefix, which `docs/FEATURES.md` cites).

## Defaults taken, pending the owner's review

- A theme that leaves `editor.currentLineBorder` unset draws no visible outline, also when its
  backgrounds are unset (VS Code draws no border without `editor.lineHighlightBorder`).

## The two books flows

`tests/gui/t1b_books.txt` (a template the runner fills) and `tests/gui/t1b_bundle_books.txt` (the
bundled Reference, with checks of its own) share the Scratchpad step. Generating the shared part
from one template would add a second templating path to `tests/gui/t1b.sh`; instead the flow lint
(`scripts/gui-flow-check.py`) requires, in every flow that puts a page's code into the Scratchpad
and then expects result rows, the check that Enter alone is refused and the press on the
Scratchpad's Run button before them. A flow that drifts back to Enter fails the lint.
