# WP7-FX-TX2: what looking at a formula may cost

Spec: the task brief (the findings AB1 to AB13 of the review RV-TX of the math preview). Status:
`docs/status/WP7-FX-TX2.md`. Tests: `LeanTests/MathCost.lean` (`IDEIL_MATH_COST_ONLY=1`), the smoke flow
`math_masks` (`tests/gui/math_masks_mouse.txt`, fixture `tests/fixtures/math/Cost.lean`), scenario
`130_math_nested_tui`, the fuzz extremes, LeAnTeX's `LeAnTeXTest/DisplayChecks.lean`. Builds on
`WP7-TX4-lean-math.md`, `WP7-TX6-pane-math.md`, `WP7-FX-TX-math-edges.md`, `WP7-TX8-web-math-removed.md`.

A formula comes from any file the user opens and from the docstrings of dependencies shown in hovers and the
infoview. The principle: merely looking at one costs a bounded amount of time and memory, never a hang and never
gigabytes. No single bound gives that, so there is one at every level.

## 1. The mask store

The eviction loop now evicts only masks in use and stops when none is left; a mask over 16 MiB is refused before
it is copied; bytes are counted only while pixels or a texture exist (a failed upload gives its bytes back); keys
are found through a hash index (linear probing over 4,096 slots, deletion by moving the run back), not a linear
`strcmp` scan on every draw.

How it is tested: **both** a Lean model of the store (`IdeilGui.MaskStore`, read off the C source, its sizes checked
against the C `#define`s; the stub backend keeps its masks in it) and the real store in a hidden GUI run (the script
step `masks <n> <w> <h>` puts blank masks through `Backend.memPut`; the probe `masks` reads `memStats`).
Alternatives: the model alone (it cannot catch a C slip), a C test program (new non-Lean code and a harness for
it). The model gives exactly the counts the C store's own `put` gave on the review's nine scenarios, so the two
agree; the flow runs the same scenarios on the real store under the flow's timeout.

`Render.masksShown` no longer assumes that the last frame's masks are stored: it is trusted only while the store's
eviction count is unchanged, and a frame takes at most half the store (`frameMaskBytes`, `frameMasks`), so its own
puts evict older masks, never its own.

## 2. Bounding a formula

| Level | Bound | Chosen value | Alternatives |
|---|---|---|---|
| a size the formula writes | LeAnTeX `Settings.maxSize` (KaTeX's own setting) | 100 em | a few hundred em; none |
| what macros expand to | LeAnTeX `Settings.maxTokens` (LeAnTeX's own; KaTeX has none) | 20,000 tokens | only `maxItems` (the whole layout is paid first: 1.5 s for the review's 462-character docstring) |
| the source | `TexMath.maxSourceChars` | 10,000 characters | none (a formula's layout is linear in its source, but paid in the frame) |
| width, height | `TexMath.maxExtentEm` | 1,000 em each | — |
| items | `TexMath.maxItems` | 10,000 | — |
| a mask | cut to what is shown past `maskClipPx`; none filled past `maskMaxPx` or `maskMaxSide` | 262,144 px; 4,194,304 px (16 MiB, the C store's `MASKMAX`); 8,192 px | clipping every mask (scrolling would fill masks again) |
| a frame's fill | `fillFramePx` itself, masks over `fillSyncPx` in a background task (`fillTasksMax`) | 262,144 px; 65,536 px; 2 tasks | everything in tasks (every formula would show without its paths for a frame) |
| pane and block rows | `State.mathRowsMax`, the formula cut at them | 200 rows | the formula's own height |
| a hover's formula ops | `PxHover.opsMax`, formulas past it show their source | 32,768 ops | giving way in `formulaRun` as the editor's formulas do (a hover is overlay chrome) |

A formula past a limit is rejected as LeAnTeX rejects one: it shows its source with the rejected-formula marking,
and the message starts with `IDEiL: ` (`TexMath.tooLarge`), which the hover and the block row show as it is
(KaTeX's own messages are shown after `KaTeX: `). The layout of one formula then costs time linear in at most
`maxSourceChars + maxTokens` tokens, once (the formula cache; hover formulas are now laid out into it too).

A mask cut to what is shown gets its edges moved out to a 256-pixel grid measured from the mask's own top-left, so
a small scroll keeps its key and does not fill it again. A mask not filled yet (a large one while its task runs,
or one past the frame's fill) draws nothing for that frame: the formula's glyphs and rules show, and the frame asks
for the next one, which draws it. No frame waits for a large fill.

## 3. Per-frame and per-key work

The panes' formulas on screen are laid out before each frame (`State.texEnsureRows`), from the preview's last
render and the infoview's kept layout, so neither the formula cache starting over nor a preview of more than half
of `texKeep` formulas leaves a frame laying them out. A kept infoview layout that fits only by value takes the new
arrays (`Infoview.Lay.refresh?`). `Laid.extent` stacks line heights without making ops. The missing-advance
bookkeeping uses sets. The pane wrap reads an array by index. The terminal's approximation counts a root's index and
a command as an argument as nesting levels (cut at `maxDepth`).

## Defaults taken, pending the owner's review

1. The values in the table of section 2 (100 em, 20,000 tokens, 10,000 characters, 1,000 em, 10,000 items, 200
   rows, 32,768 hover ops, the mask caps). KaTeX's own default for `maxSize` is no limit; real formulas stay far
   below every one of them.
2. The reason text: `IDEiL: formula too large to draw (1,100 em wide; at most 1,000)` (likewise `… high`,
   `… parts`, `… characters`, `its macros expand past 20,000 tokens`), in the hover and on the editor's block row.
3. A display formula taller than 200 rows is cut at them in the editor's block rows and in the panes (as a wide
   one is cut at the pane); its lower part cannot be seen.
4. A hover's formulas past 32,768 ops show their source (plain text, as a formula LeAnTeX rejects shows in a
   hover).
5. A large mask (over 65,536 pixels) appears one frame or more after its formula: for that time the formula's
   glyphs and rules show without its stretched delimiters or surd.
