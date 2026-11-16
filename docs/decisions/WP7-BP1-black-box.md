# WP7-BP1: the black box at the bottom right of a blueprint page

Eric (hand test of the installed build, Rokicki blueprint, 2560 × 1440 at 1×): "At the bottom right of
the dependency graph there is a black box". He opened the graph directly, not from site search, so the
search-highlight bar of the research (`docs/research/round7/AUTO-BLUEPRINT.md` §7) was ruled out.

## What it was

A **stale hole in the web view's mask**, not anything on the page. With pixel chrome a docked page gets
a hole (`c/ideil_gui_webview4.m`, a `CAShapeLayer` mask) wherever a pixel overlay is, so a toast over the
page shows. The sequence that left one behind:

1. a toast comes over the page (any message: "Color theme: …", a build or engine message), so the
   page's mask gets a hole at the toast's box, at the bottom right above the status bar;
2. the page is hidden while the toast is up: a tab switch (a `lean:` jump to the source, Ctrl-1), or a
   mode that hides pages;
3. the toast goes while the page is hidden (Esc, a dialog closing, a new message);
4. the page is shown again: `IdeilGui.WebSync` compared the new holes (none) with its record, but its
   record held only the views *shown* the frame before, so the hidden view's entry was gone; "none
   against none" sent nothing, and the host kept its old mask.

The window under the page (the editor's background, `rgb(18, 19, 20)` in Dark 2026) then shows through
the hole: an empty dark rounded box, 450 points wide and the toast's height, at the bottom right of the
page, until another toast comes over that page. In a light theme the box is the light editor colour and
hard to see, which matches a report about a black box.

Reproduced on the real screen (a `GUI_FOREGROUND=1` instance under the GUI lock, `screencapture -l` of
its window, Rokicki's `Dependency-Graph/` page at 2560 points wide, 1×, Dark 2026):
`docs/qa/round8/bp1/screen-before-toast.png`, `screen-before-box.png`, and after the fix
`screen-after.png`.

## Ruled out on the way

- The canvas's `resize: vertical` grip: WebKit draws it as two small diagonal lines (visible in every
  capture just above "Blueprint Summary →"), not a box.
- Scroll corners: no scrollbar takes room on the page at these sizes (`innerWidth - clientWidth = 0`
  and the same for the height), so there is no corner to draw.
- Any element of the page: no visible element meets the 200 × 150 point bottom-right corner of the
  viewport other than the large graph containers (an in-page probe, four of the states).
- The web view's frame against the tab's rect: the page ends 8 points inside the window edge, as the
  layout says, at 2560 × 1315, 2560 × 1380 and 1440 × 900, side bar and panel open and closed, Dark 2026
  and Light 2026, on Rokicki and Noperthedron (`docs/qa/round8/bp1/noper-states-after.png`).

## The fix

`IdeilGui.WebSync`: a hidden docked view keeps its last non-empty holes in the record, so the view shown
again is compared with the mask it really has and gets an empty one. A view being detached gets an
empty mask first (the host takes its mask into its own window otherwise). No Objective-C changed.

## The test

- `LeanTests/WebTabs.lean` `holesPart` (the stub backend's call log): show, a toast's hole, a tab switch,
  shown again → `webview holes 1 #[] false`; detached with a hole → holes cleared before the detach.
  Three of its checks fail without the fix.
- `tests/gui/t1b_web_holes.txt` (`tests/gui/t1b.sh holes`, part of `gui-smoke.sh`): the same sequence in
  a hidden instance on the fixture site; the toast's box in the shot after must be the page's colour
  (`png_probe.py samept`, ≥ 950 ‰). Without the fix: 0 ‰ (`docs/qa/round8/bp1/shot-before.png`); with
  it: 1000 ‰ (`shot-after.png`).
- For that, scripted shots now composite a page with its holes: `IdeilGui.Raylib` remembers the holes
  each view was last given and puts the window shot back there after drawing the page snapshot
  (`ideil_gui_shot_overlay`'s `same` mode). Before, a shot pasted the whole page over the rect, so it
  could not show a toast over a page nor a hole without one; the screen always could.
