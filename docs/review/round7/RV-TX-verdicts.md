# RV-TX batch 1: verifier's verdicts

Reviewed code: main at `0e2d422a`. Runs: the built copy `/Users/eric/Github/IDEIL-wt-qa` at `9dc814c1`
(an ancestor of `0e2d422a`; every file these findings touch is byte-identical between the two:
`git diff 9dc814c1 0e2d422a` over `c/ideil_gui_imgmem.c`, `Ideil/UI/TexMath.lean`, `Ideil/UI/State/Math.lean`,
`Ideil/UI/State/Frame.lean`, `IdeilGui/Render.lean`, `Ideil/Core/PathFill.lean`, `Ideil/UI/Markdown.lean`,
`Ideil/UI/Infoview.lean`, `Ideil/UI/RunMarkdown.lean`, `Ideil/UI/View/Editor.lean`, `Ideil/UI/PxFrame.lean`,
`Ideil/UI/PxHover.lean` and the test helpers used is empty). Lean scratch files ran as `lake env lean` with the pinned
v4.35.0 toolchain called by full path under `source scripts/home-isolate.sh` (scratch HOME, real ELAN_HOME); nothing
was built in a checkout, nothing downloaded, no window opened. Lean timings below are interpreted, for comparison
only. Scratch: `/tmp/rev-rv-tx-v-imgmem/`, `/tmp/rev-rv-tx-v-lean/`.

| id | verdict | severity | fix size |
|---|---|---|---|
| AB1 | CONFIRMED | P1 | small |
| AB2 | CONFIRMED | P1 | medium |
| AB3 | CONFIRMED | P2 | small |
| AB4 | CONFIRMED | P3 | small |

## AB1: the mask store's byte-cap eviction never ends (CONFIRMED, P1, small)

Read: `c/ideil_gui_imgmem.c:21-22` `lru()` returns the entry with the smallest `used`, and a free entry has
`used == 0`, so it returns a free entry whenever one exists. `drop()` (18-20) of a free entry frees `NULL`, subtracts
0 bytes and zeroes the entry: nothing changes. The loop at line 25 then spins forever once it is entered while an
entry is free, or after its first eviction (which frees one). It runs inside `MAIN(...)` (line 33), which is
`ideil_gui_on_main` (`c/ideil_gui.h:13-14`: run on the main thread and wait), so the main thread spins and the Lean
thread waits. Nothing on the Lean side bounds what is put: `IdeilGui/Render.lean:210-228` puts every new mask with
no size check, and the store is emptied only at window close (`c/ideil_gui.c:81`). The stub backend's store is a
`HashSet` (`IdeilGui/Stub.lean:87-89, 237-240`) and no test names the C store, so no test can see this.

Ran: lines 12-28 of the file at `0e2d422a`, extracted by `git show` (not retyped), compiled with raylib's
`Texture2D`/`UnloadTexture` stubbed (`/tmp/rev-rv-tx-v-imgmem/drive.c`), each scenario under `alarm(3)`:

- three 31.4 MB masks: the third put never returns (SIGALRM);
- 40,000-byte masks: the 1,678th never returns (`g_bytes` 67,080,000 before it);
- 2,048 x 20,000 bytes, then one 31.4 MB mask: never returns;
- the 3,388,028 x 36 mask (487,876,032 bytes), then a 48 x 36 one: never returns;
- full store needing two evictions: never returns; needing exactly one: returns;
- 5,000 x 20,000 bytes (entry cap only) and 1,000 x 40,000 bytes (under the cap): return.

Reachability without crafted input: masks are kept for the session and keyed by size, sub-pixel place and backing
scale, so zoom levels, displays and edits each add their own. Measured with `TexMath` (`masks.lean`, 14 pt, 2x): a
display `\sqrt{x_1^2+\cdots+x_n^2}` mask is 225 x 63 px, 56,700 bytes (the finding says 75 KB; either way well over
the 32 KiB average at which 2,048 entries reach 64 MiB), and a mask's area grows with the square of the zoom. With a
crafted formula it is immediate: `\left(\rule{1pt}{10000em}\right)` gives two delimiter masks of about 81 MB each, so
the second put of that one formula spins. Consequence: a permanent freeze needing a force quit; edits since the last
recovery copy are lost.

Fix: evict only used entries (the least recently used one with `used != 0`) and leave the loop when none is left;
refuse a mask larger than the cap (or than the GPU's texture limit, which no mask beyond can be uploaded at anyway);
keep the entry-cap path. Test: drive the C store directly (a test-only entry, or a Lean model of `put`/`lru` checked
against the C constants as `docs/STYLE.md` prescribes for C code) through the scenarios above under a time limit, each
put returning with `g_bytes <= CAP`. Side issue for the same fix: `Render.masksShown` assumes the last frame's masks
are still stored, which an eviction inside one frame breaks.

## AB2: path masks have no size bound (CONFIRMED, P1, medium)

Read: `TexMath.layout` (`Ideil/UI/TexMath.lean:129`) passes `{ displayMode := display }`; LeAnTeX's `Settings`
(pinned `c2a35fad`, `LeAnTeX/Parse/Base.lean:169-192`) has no `maxSize` at all and `Options.maxSize` defaults to
`none` (`LeAnTeX/Layout/Options.lean:117-118`), so `\hspace`, `\kern` and `\rule` sizes are unbounded. A surd's path
item is as wide as its container (`LeAnTeX/Layout/Display.lean:782-788`: `hide-tail` gets `iw`, not the SVG's 400em).
`pathOp` (`TexMath.lean:167-193`) makes the mask that whole rectangle, cut only by the item's own clip. The editor
pushes the whole `Sized` of any formula with a visible cell (`Ideil/UI/View/Editor.lean:277-293`). The composed frame
keeps every formula for its masks, including those `formulaRun` cut and the hover's (`Ideil/UI/PxFrame.lean:441-443`,
`Ideil/UI/PxHover.lean:191-201`), and `fillMasks` fills each new one synchronously before the frame. The math preview
is on by default (`State.mathPreviewDefault`) and workspace trust does not gate it.

Ran (`masks.lean`): at 14 pt, 2x, `\sqrt{\hspace{100000em}}` has one mask of 3,388,028 x 36 = 121,969,008 px
(487,876,032 bytes RGBA); `\left(\rule{1pt}{100000em}\right)` has two masks of 30 x 6,775,971 px. Through the real
reducer and view (`R6M2Math.gui`, 12 pt, 2x), a Lean comment `-- wide $\sqrt{\hspace{100000em}}$ x` gives one frame
formula showing 116 cells that carries a 2,904,024 x 31 mask (90,024,744 px). Fill cost (`fill2.lean`, RSS sampled
inside the run while the fill works in a task): 41, 40, 32 and 41 bytes a pixel at 0.37M, 1.22M, 1.83M and 2.44M px,
so linear, about 5 GB for the 122M px mask (extrapolated, not run), before a 488 MB copy into C and AB1's hang.

Fix: bound what a frame fills: before `PathFill.fill`, leave out (or clip) a mask whose side exceeds the texture limit
or whose area exceeds a pixel budget; better, clip each mask to the formula's on-screen clip so a wide formula's visible
part still draws. Also add `maxSize` to LeAnTeX's `Settings` (passed to `Options`) and set it in `TexMath.layout` (a few
hundred em), and build the coverage without boxing every pixel (clamp in place). Tests: TexBackend checks that the two
formulas above give masks within the bound in the editor and the hover, and a stub-shell step whose `mem put` sizes stay
under it.

## AB3: a tall display formula makes the preview and the infoview allocate rows by its height (CONFIRMED, P2, small)

Read: `mathLook?` (`Ideil/UI/State/Math.lean:180-181`) gives a display formula `cellsOfPt100 (l.extent em) cellH`
rows, unbounded. `Markdown.blockLines` (`Ideil/UI/Markdown.lean:578-584`) emits that many lines, and so does
`Infoview.messageLines` (`Ideil/UI/Infoview.lean:693-705`). `mdRender` (`Ideil/UI/RunMarkdown.lean:133-147`)
lays them out into rows of cells and makes a buffer line of every row, on each render (a source edit after the
debounce, a width, theme or math change), not on every frame.

Ran (`rows.lean`, `openPreview` and `prepareFrame` on the stub tests' GUI state): `$$\rule{1pt}{Nem}$$` gives 83,
809 and 8,069 preview rows (992,487 cells, 8,069 buffer lines) for N = 100, 1,000 and 10,000: linear. The gigabyte end
(about 1G cells at 10,000,000em) is extrapolated, not run. Not worse than recorded: it is not recorded.

Fix: the `maxSize` of AB2, plus a cap on a pane formula's rows in `mathLook?` (cut at the cap, as a wide formula is cut
at the pane). Test: PaneMath checks that `$$\rule{1pt}{10000em}$$` in a preview and in an infoview message gives at most
the cap's rows.

## AB4: pane formulas missing from `texCache` are laid out on every frame (CONFIRMED, P3, small)

Read: `mathOverRow` (`Ideil/UI/State/Math.lean:218`), the preview's and the infoview's row painter
(`View/Editor.lean:620`, `View/Panes.lean:54`), calls `texSized?`, which calls `texLook` (82-83). `texLook` lays the
formula out on a cache miss (`Option.getD` is `macro_inline` in v4.35.0, so it does so only on a miss), and `sizedAt`
makes its ops afresh. Pane formulas enter the cache only through the preview's warm-up (`Frame.lean:218-221`, skipped
when `2 * md.math.size > texKeep` while `texWarm` is still set) and `prepareInfoLay` (`Frame.lean:239-244`, skipped
while `layFits`, which does not look at the cache: `Infoview.lean:902-907`). After the start-over at `Frame.lean:208`,
`texWarm` is reset only by `mdRender` (`RunMarkdown.lean:145`) and the infoview's layout still fits. The hover keeps its
own flow (`contentsCached`) and is not affected.

Ran (`panecache.lean`, `panecache2.lean`): a 300-formula preview is warmed (300 cached). After the cache passes
`texKeep`, `prepareFrame` empties it, `texWarm` stays true, and none of the 300 come back over further `prepareFrame`s
while each frame draws 57 of them (interpreted frame 132 ms against 48 ms with the cache). A 2,100-formula preview at
its top had its 57 on-screen formulas cached only because the source tab's own `prepareFrame` had laid out the same
formulas. Scrolled to row 700: 0 of 57 cached, still 0 after more `prepareFrame`s (363 ms against 261 ms
interpreted). Compiled cost is not measured here: at TX4's recorded 63-70 µs per formula laid out and made into ops,
57 formulas on screen cost about 3.7 ms a frame. That is about half the 8.3 ms budget at 120 Hz, more on a larger
window.

Severity P3 rather than P2: only frame time is lost, never a wrong picture. The cost is permanent only for previews
over 2,048 formulas; after a start-over it lasts until the next render or infoview change.

Fix: in `prepareFrame`, ensure the formulas on the pane rows a frame shows (the preview's and the infoview's), as the
editor's are; or reset `texWarm` and drop the infoview's `lay?` when the cache starts over, ensuring only the on-screen
ones for previews over `texKeep / 2`. Test: PaneMath checks that after `prepareFrame` every formula on screen is in
`texCache`, for a preview over `texKeep / 2` scrolled to its middle and for a preview after the start-over.
