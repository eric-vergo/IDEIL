# RV-TX, reviewer AB: LeAnTeX as the only math engine

Packages TX4, TX6, TX9, FX-TX, TX8 as merged on main at `0e2d422a`. Lenses: behaviour and safety, and
evidence and structure, in one pass. Runs were made against the built copy
`/Users/eric/Github/IDEIL-wt-qa` at `9dc814c1` (26 landings behind `0e2d422a`, all of them FX13: GUI flow
targets and the frame wake; none touches a file of this track), windowless, under scratch HOMEs
(`scripts/home-isolate.sh`, ELAN_HOME kept, the pinned toolchain called by full path), scratch files under
`/tmp/rev-rv-tx-*`. Definitions were evaluated with `lean` on scratch files against the copy's oleans
(interpreted, so absolute times are slower than the app's; ratios and sizes are what the numbers show).
One C function was compiled from its source lines in a scratch harness (raylib stubbed). Nothing was
downloaded, nothing was built in a shared copy, no GUI was started, and no process of mine is left (the
scratch homes I created are removed).

## Verdict: sound with changes

The layout and drawing path is well built and well tested for real formulas: LeAnTeX's display list to
glyph, rule and mask ops, the exact non-zero path fill, the formula placement, the panes' breaking of
wide formulas, the measured advances, and the removal of the web view are all as the status files say;
the stub selections run green (`IDEIL_MATH_EDGES_ONLY=1`: 129 passed, `IDEIL_TX6_ONLY=1`: 138 passed),
TX9's lexer change is correct and well covered, and the notices cover what ships.

What must change: two P1 defects, both shown by running. The mask store's eviction loop in C never ends
once the byte cap binds while a slot is free, so IDEiL hangs for good on the main thread (AB1); it is
reached in a long math-heavy session (64 MiB of masks) and at once from one formula, because nothing
bounds a path mask's size: a formula of 24 characters of TeX makes a 3,388,028 × 36 pixel mask, filled
synchronously before the frame with about 5 GB of working memory (AB2). Two P2 defects follow: a tall
display formula makes the preview and the infoview allocate rows in proportion to its height (AB3), and
pane formulas that are not in the formula cache are laid out from scratch on every frame, which happens
for good after the cache "starts over" and for any preview with more than 2,048 formulas (AB4). Nine P3
items: per-frame or quadratic costs from crafted formulas, a test that cannot fail on one of the inputs
it guards, a C search on every draw, and a test script that deletes its argument.

## Findings, most serious first

### AB1 (P1) The mask store's byte-cap eviction never ends: the main thread spins forever

`c/ideil_gui_imgmem.c:25` (TX4, TX8; the loop dates from round 6's KaTeX bitmap store, which TX4 adopted
for LeAnTeX's path masks and TX8 rewrote).

`put` evicts with `while (g_bytes + n > CAP && g_bytes > 0) drop(lru());`, but `lru()` returns a free slot
(`used == 0`) whenever one exists, and `drop()` of a free slot releases nothing, so the condition never
changes. The loop runs inside `MAIN(...)`, on the main thread, while the Lean thread waits for it.

Scenario: any put that has to evict while a slot is free, or more than one entry. (a) The stored masks
reach 64 MiB with fewer than 2,048 entries: masks are kept for the whole session, keyed by size and
backing scale (each zoom level, the editor, the preview and the hover make their own); at 2x and a 14 pt
editor font a display `\sqrt{x_1^2 + x_2^2 + \cdots + x_n^2}` mask is 75 KB, a 3×3 bracket 11 KB, so
about 900 display-size masks are enough. (b) A single mask larger than what is left, e.g. the mask of
AB2's formula (488 MB) after any other mask, or any mask after it.

Evidence (ran): lines 12-28 of the file compiled verbatim in `/tmp/rev-rv-tx-imgmem/` with raylib
stubbed, each case under a 3 s alarm: the third of three 31.4 MB masks, the 1,678th 40 KB mask (1,677
stored, 67,080,000 bytes), a 31.4 MB mask after 2,048 × 20 KB, and `\sqrt{x}`'s 48 × 36 mask after the
3,388,028 × 36 mask all never return; 5,000 × 20 KB returns. No test covers eviction (the stub
backend's store is a set).

Consequence: IDEiL freezes for good (a core at 100 %, no frame, no input, no recovery copy after that
point); edits since the last recovery copy are lost on force quit.

Direction: evict only used entries (the least recently used *used* one) and stop when none is left;
refuse a mask over a per-mask cap; count bytes only while pixels or a texture exist (a texture that fails
to load, as a mask larger than the GPU's largest texture must, keeps its bytes counted today). Test the eviction (a C
test or a Lean model checked against the C constants). `Render.masksShown` also assumes the last frame's
masks are still stored, which an eviction inside one frame breaks.

### AB2 (P1) Path masks have no size bound: 24 characters of TeX allocate gigabytes on the frame path

`Ideil/UI/TexMath.lean:182` (`pathOp`'s `mw`, `mh`), `:129` (`layout`'s settings),
`Ideil/Core/PathFill.lean:448, 472`, `IdeilGui/Render.lean:210-228` (TX4; callers from TX6 and FX-TX).

`pathOp` makes the mask the path item's whole rectangle in device pixels, cut only by the item's own clip,
whatever part of it is on screen. `TexMath.layout` runs LeAnTeX with KaTeX's default `maxSize` (none), so
`\hspace`, `\kern`, `\rule` and macro expansion make items arbitrarily wide or tall. `fillMasks` fills
every mask of every formula of the frame synchronously before drawing (also those `formulaRun` left out).
`coverage` holds the mask as w·h boxed floats, then an unboxed copy (`FloatArray.mk (Array.replicate …)`),
and boxes every pixel again for the clamp (`cov.data.map`, `FloatArray.data` boxes each element).

Scenario (2x, 14 pt): a Lean docstring or comment, or a Markdown line, with `$\sqrt{\hspace{100000em}}$`
(24 characters of TeX) on screen: one mask of 3,388,028 × 36 px (122M px). `$$\left(\rule{1pt}{100000em}\right)$$`
(33 characters of TeX): two masks of 30 × 6,775,971 px (406M px). A 1,333-character `\sqrt` over a 200-row matrix
with one wide row: 13,601 × 8,180 px. `\widehat`, `\overrightarrow`, `\underbrace`, `\xrightarrow` stretch
the same way. The same through a dependency's docstring in a hover or `$…$` in an infoview message.

Evidence (ran): the dimensions from `TexMath.layout` and `Laid.at` at em 14 × 121, 200 %
(`/tmp/rev-rv-tx-lean/widemask.lean`, `bigmasks.lean`). Filling a 1.22M px and a 4.88M px mask the way
`fillMasks` does: 2.65 s and 18.9 s (interpreted), peak RSS +62 MB and +197 MB over the 551 MB baseline,
about 40-50 bytes a pixel (`fillcost.lean`). Extrapolated: about 5 GB for the 24-character formula and
16 GB for the 33-character one, then a 488 MB copy into C and AB1's hang; a few more zeros and the
allocation fails (Lean aborts) or the machine swaps.

Consequence: viewing a file (or hovering a symbol) whose text holds such a formula freezes IDEiL for
seconds to minutes and then hangs it (AB1) or exhausts memory. Untrusted project content reaches this by
being looked at.

Direction: pass a `maxSize` to LeAnTeX (KaTeX's own setting for exactly this; a few hundred em is far
beyond real formulas); clip each mask to the part inside the formula's on-screen clip rather than its box;
cap a mask's pixels and fill off the frame path; build the coverage `FloatArray` directly and clamp in place
(`byte` already clamps).

### AB3 (P2) A tall display formula makes the preview and the infoview allocate rows by its height

`Ideil/UI/State/Math.lean:180-181` (`mathLook?`'s rows), used by `Markdown.render` and
`Infoview.messageLines` (TX6, FX-TX; TX4's unbounded layout).

A display formula gets `cellsOfPt100 (l.extent em) cellH` rows, unbounded, and the panes emit that many
rows of cells.

Scenario: `$$\rule{1pt}{10000em}$$` (19 characters of TeX) in a Markdown file with its preview open: 8,071 rows,
1,000,804 cells (100 em: 85 rows; 1,000 em: 811 rows: linear). At `100000em` about 10M cells, at
`10000000em` (22 characters of TeX) about 1G cells, on every render (each edit after the debounce, each resize
or theme change); the same for a message holding the formula in the infoview.

Evidence: ran for 100, 1,000 and 10,000 em (`/tmp/rev-rv-tx-lean/rows.lean`); the larger sizes
extrapolated (not run: they would take gigabytes on a shared machine).

Consequence: one short formula in a Markdown file or an `#eval` output makes the pane slow and, at larger
sizes, exhausts memory.

Direction: the same `maxSize`, and a cap on a pane formula's rows (cut at the cap, as a wide one is cut at
the pane).

### AB4 (P2) Pane formulas missing from the formula cache are laid out from scratch on every frame

`Ideil/UI/State/Frame.lean:208, 219`, `Ideil/UI/State/Math.lean:82-83, 157-158, 218` (TX6; TX4's
`texKeep`).

`mathOverRow`, which draws the preview's and the infoview's rows every frame, asks `texSized?` → `texLook`,
which lays the formula out afresh and makes its ops when it is not in `texCache`. Pane formulas enter the
cache only through `prepareTexGroup`'s warm-up (skipped for a preview with more than 2,048 formulas) and
`prepareInfoLay` (only when the infoview's layout changes). When the cache passes 4,096 entries it starts
over and neither is redone: `texWarm` stays true and the infoview's layout still fits.

Scenario and evidence (ran, interpreted, `/tmp/rev-rv-tx-lean/previewframe.lean`): a preview of 300
formulas with 37 on screen: 53 ms a frame with its formulas cached; 158 ms after the cache was emptied as
`prepareTexGroup` empties it; a frame does not refill it (0 entries afterwards). Compiled, at TX4's measured
65 µs a formula laid out and made into ops (65.1 µs in my run of `TexBackend`'s timing unit), that is about
2.4 ms a frame for 37 formulas and 6.5 ms for a full preview of 100, against 8.3 ms a frame at 120 Hz.

Consequence: permanent for a preview with more than 2,048 formulas; for others after a session has laid out
4,096 distinct formulas, until the preview renders again or the infoview changes. The layouts take a large
share of the frame exactly on the large math documents TX6's cache was built for.

Direction: ensure the pane formulas on screen in `prepareFrame`, as the editor's are (and after the cache
starts over), or keep the `Sized` with the pane row.

### AB5 (P3) Hover formulas never give way: a 462-character docstring overflows the op store

`Ideil/UI/PxHover.lean:159-168`, `Ideil/UI/PxFrame.lean:423-428`, `Ideil/Term/Screen.lean:273-276` (FX-TX,
TX6).

The hover's formula ops are overlay ops, outside `formulaRun`, and `ChromeOp.outside` keeps every op right
of or below the window, so a docstring formula that expands (within `maxExpand`) to many glyphs puts all of
them in every frame. `PxFrame.screen`'s docstring and FX-TX's decision promise that a composed frame fits
`opMax` and that the chrome never gives way.

Evidence (ran, `/tmp/rev-rv-tx-lean/hoverbomb.lean` on `PaneMath.hoverScene`): a docstring with
`$\def\a{x…x}\def\b{\a…}\def\c{\b…}\c$` (931 expansions): 202 characters give 36,025 hover ops; 462
characters give 270,025, a composed frame of 270,155 store entries against `opMax` 262,144, `formulasCut` 0:
the C store drops the last 8,011 ops of each frame (the hover's border and status row, then the caret and
what follows). The editor's formulas cost the same per frame below `opMax`.

Consequence: hovering a symbol from a careless or hostile dependency replays hundreds of thousands of glyph
ops a frame and loses the chrome after them; the documented invariant does not hold.

Direction: cap a formula's ops (drop ops wholly outside the clip on every side, not only left and above),
let the hover's and the infoview's formulas give way like the editor's, and correct the docstring.

### AB6 (P3) The TeX approximation is still quadratic for nested root indices

`Ideil/Lang/TexUnicode.lean:258` (TX4).

QA10-TR10-03's fix bounds group nesting (`maxDepth`), but a `\sqrt[…]` index is approximated by
`go (cs.extract (k + 1) e) 0 false d`: a copy of the rest of the formula, with `inGroup` false (the depth
check does not apply) and the depth not counted.

Evidence (ran, `/tmp/rev-rv-tx-lean/approx.lean`): `\sqrt[` nested: 10,001 characters 0.54 s, 20,001 2.1 s,
40,001 8.0 s (interpreted); nested braces of 8,001 characters: 6 ms. The approximation runs for each visible
span on every frame in the terminal UI (`placeholderCells`, `drawMathCells`) and the preview's terminal
path. The recursion is as deep as the nesting, on the terminal's 8 MB main stack: a stack overflow on a
very long line is suspected, not shown (a pty run on a ~150,000-character line would settle it).

Consequence: a long crafted formula slows every frame of the terminal UI it shows in; the recorded fix is
incomplete.

Direction: count the index as a nesting level (pass `d + 1`, apply `maxDepth`) and approximate the range in
place instead of copying it.

### AB7 (P3) The missing-advance bookkeeping is quadratic in distinct characters

`Ideil/UI/TexMath.lean:134-137`, `Ideil/UI/State/Math.lean:242-245` (FX-TX).

`layout` dedups `missing` with `Array.contains` per glyph; `texWants` does the same over the frame.

Evidence (ran, `missing.lean`): `\text{…}` of 4,000 distinct CJK characters 2.7 s, 8,000 10.2 s; the same
lengths of one repeated character 0.26 s and 0.53 s (interpreted).

Consequence: a formula with many characters KaTeX's fonts lack costs seconds on the frame path.

Direction: a `Std.HashSet` of the seen pairs.

### AB8 (P3) `Laid.extent` makes all of a formula's ops whenever its kept ops are at another em

`Ideil/UI/TexMath.lean:274-280` (TX4).

With ops kept at another em it computes `l.at em 100` (every op, every path key hashed) for two numbers.
That is the state `texEnsure` leaves every inline formula drawn shrunk, and `mathShown?`, `texEmFor` and
`mathCells` ask for the extent at the full em several times per formula per frame.

Evidence (ran, `tallframe2.lean`): 200 calls 9.4 ms with the ops at a smaller em, 0.07 ms at the same em
(140×); a frame with 60 shrunk four-row inline matrices 37 ms against 20 ms with 60 short inline formulas
(interpreted).

Consequence: tall inline formulas pay their op generation several times a frame (small compiled, but per
frame and per formula).

Direction: for a one-line layout take height plus depth whatever `sized` holds; keep the extent per em.

### AB9 (P3) The layout-cache property test cannot fail on the formulas' drawing

`LeanTests/PaneMath.lean:239, 243` (TX6).

Every generated pair gets the same `look?` and `mathSig`, so the test stays green if `LayKey.fits` ignored
`mathSig` (zoom, backing scale, cell size, measured advances). The advances check for the infoview reads
`texWants`, which `mathOverRow` computes at draw time, not the kept rows; no check zooms with formulas in the
infoview, hover or preview and compares the layout. Evidence: read.

Consequence: a regression that keeps stale formula cells after a zoom or a measurement passes the suite.

Direction: vary `mathSig` (two geometries, a measured advance) in the generator; one zoom check per pane.

### AB10 (P3) After identical diagnostics are re-sent, every frame compares them by value

`Ideil/UI/State/Engine.lean:52`, `Ideil/UI/Infoview.lean:906` (TX6).

When the engine sends an equal diagnostics array as a new object, `sameOrEq` matches by value and the kept
layout keeps the old array, so the pointer fast path never returns and each `infoState` call (several a
frame) compares all diagnostics: the linear check TX6's decision says the cache avoids. Evidence: read.

Consequence: per-frame work linear in the file's diagnostics (small for typical files).

Direction: when a key fits by value, put the new arrays into the kept layout.

### AB11 (P3) C stores: a linear key search on every mask draw, and an unchecked length cast

`c/ideil_gui_imgmem.c:16-17, 45-48`, `c/ideil_gui_px.c:52-53` (TX4, FX-TX).

Op 14 calls `find`, a linear `strcmp` scan of 2,048 slots, for every mask op of every frame on the main
thread (a full store and a few hundred masks on screen: about half a million to a million comparisons a
frame); `lru` scans all slots on every put. `named` converts `strlen` to `int` before `room` (a text of
2 GiB or more would pass `room` and overflow the pool; not reachable with realistic texts). Evidence: read.

Direction: a hash or the slot index in the op; reject `n >= MAXPOOL` before the cast.

### AB12 (P3) Pane line wrapping is quadratic in a line's length

`Ideil/UI/Infoview.lean:61-104` (pre-existing; FX-TX added a second whole-line pass per piece).

`wrapItems` (still `partial`) takes `cs.length` and, since FX-TX, `cs.toArray` of the whole remaining line
for every piece. Evidence (ran, `wrap.lean`): one line of 10.9k characters 15 ms, 22.9k 41 ms, 46.9k 122 ms,
100.9k 465 ms (interpreted). Consequence: the first layout of a large `#eval` output costs time quadratic in
its length. Direction: an array and an index, with a termination measure instead of `partial`.

### AB13 (P3) `math_parity.sh` deletes its output-folder argument unchecked

`tests/gui/math_parity.sh:31` (TX4, FX-TX).

`rm -rf "$out"` on a caller-supplied path: `bash tests/gui/math_parity.sh ~/Desktop` deletes the Desktop
folder (`gui-regress.sh` passes a subfolder of its own output, which is safe). Evidence: read. Direction:
refuse an existing folder the script did not make, or keep it under `/tmp`.

## The status files' claims

Confirmed by running (on `9dc814c1`):

- `IDEIL_MATH_EDGES_ONLY=1 ideil-gui-test`: 129 passed, 0 failed (FX-TX's 141 less TX8's removed
  `(auto)`/`(lean)` duplicates); `IDEIL_TX6_ONLY=1`: 138 passed, 0 failed (TX6's 145 less TX8's removals).
- TX6: a scrolled infoview frame costs the same for 600 and 6,000 numbers (998 and 977 µs in that run).
- TX4 and FX-TX timing units: keystroke frame with 864 formulas 3,008 to 3,252 µs, a new formula laid out
  and made into ops 65 to 67 µs (load average about 30).
- TX4 (QA10-TR10-03): the approximation is linear for nested braces; not for root indices (AB6).
- LeAnTeX `c2a35fa` keeps KaTeX's `maxExpand` of 1,000 (read) and lays out linearly in the expansion
  (ran); no stack overflow at 30,000 nested braces, 5,000 nested superscripts, 3,000 nested fractions,
  1,000 nested roots (interpreted). Nested fractions grow faster than linearly (1,000: 5.1 s, 3,000: 30.7 s
  interpreted), within what a frame sees only for crafted input.

Confirmed by reading:

- FX-TX: the op store grows by doubling to 262,144 ops and 16 MiB with no size overflow; every op without
  room is counted; it is written by the Lean thread and replayed only inside main-thread jobs the Lean
  thread waits for (frame end, live frame), so the `realloc` cannot race a replay; the Lean sizes mirror C
  (the check also ran).
- TX9: the attribute scan stops at comment openers, steps over strings, carries the attribute's bracket
  depth in the comment state's third field, and start states it never produces push no empty span; the
  math scanner needs no change. The tests exercise the lexer and the GUI state, and the property test
  covers every start state.
- TX6: the hover's and the infoview's keys include width, theme (by object), metrics, geometry and
  `mathSig`; the pointer comparisons are safe because the kept layout holds a reference (no in-place reuse).
- TX4: the fill is exact under the non-zero rule along 16 sample lines a row and survives NaN and infinite
  coordinates; curves are cut into at most 1,000 pieces.
- TX8: nothing reads `IDEIL_KATEX`, `IDEIL_MATH_ENGINE` or `IDEIL_MATH_TRACE`; `c/ideil_gui_math.m`,
  `page.html`, `katex.min.js` and `katex.min.css` are gone and the bundle check refuses them; `--regen`
  refuses and prints `SOURCE.txt`; the parity comparison fails on a band-count mismatch, so the stored shots
  cannot pass vacuously, and it compensates layout shifts up to 24 × 12 device pixels.
- Notices: KaTeX's MIT text (`vendor/licenses/KaTeX-MIT.txt`, `katex/LICENSE`) covers the KaTeX-derived
  layout; the fonts' OFL notice is in their name tables and its text in `KaTeX-fonts-OFL-1.1.txt`;
  `Credits.html` names both and `bundle-app.sh` checks it. LeAnTeX itself is the owner's Apache 2.0 code,
  covered by IDEiL's own licence text.

Not confirmed, or not as stated:

- "A composed frame fits `opMax`; the chrome never gives way to formulas" (FX-TX, `PxFrame.screen`): false
  for hover formulas (AB5).
- "A frame that changes nothing hands the same objects, so the check costs a few pointer comparisons"
  (TX6 §2): not after an equal diagnostics array arrives (AB10).
- "The property test compares a kept layout with a fresh one over 576 generated pairs" (TX6): it runs and
  passes but holds the formulas' drawing fixed (AB9).
- The formula cache "past 4,096 entries starts over" (TX4 §3) without consequence: the panes are then laid
  out every frame (AB4).
- Not run (GUI, the QA pass and the end batch): `math_parity.sh`'s numbers, the goldens, the smoke flows
  (`math_store`'s `ops 4237 … dropped 0`), the M2 feel numbers, the bundle sizes, TX9's PNT count. FX-TX's
  "no frame shows the stand-in": one measuring pass per presented frame by reading; live-resize frames not
  checked.

## Not covered

LeAnTeX's layout builders and display-list code beyond the limits probed by running (its parser and
expander were read for limits only); `MathScan`, `Markdown.render` and the display map beyond the paths
above; the GUI itself (QA-TX's ground): goldens, `math_parity.sh`, smoke flows, the quarter-pixel atlas
sizes in `c/ideil_gui_tiles.c` and `c/ideil_gui_uitext.c`, the baseline shim; `IdeilGui/Loop.lean` beyond
the measuring step, `Probe.lean`; TX8's moved tests in detail (spot checks only), the hit and frame digests;
the terminal UI under the pty harness (AB6's stack overflow left suspect). The track has no proofs.
