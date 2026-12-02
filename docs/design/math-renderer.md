# The math preview

With the math preview on (the default), the TeX in Lean comments and docstrings, in Markdown and in Verso
documents is shown as rendered math. In the macOS app a formula is laid out in Lean by LeAnTeX, a TeX math
layout library written in Lean (a port of KaTeX's layout algorithms and metric tables), and drawn as glyphs,
rules and filled paths in the frame that first shows it; the same layout draws the formulas of hovers, of the
infoview's messages and of the Markdown preview. In the terminal a formula is shown as a Unicode approximation.
The buffer stays the truth: a formula only ever changes how many cells and rows its source takes on screen.

Where the parts live:

- Finding formulas: `Ideil/Lang/MathScan.lean` (the scanner, per kind of text); the terminal's approximation:
  `Ideil/Lang/TexUnicode.lean`.
- The display map: `Ideil/UI/DisplayMap.lean` (`LineMap`, `Seg`, `ViewRows`, the reveal rule); the preview's
  view of the active tab: `Ideil/UI/State/Math.lean`.
- Layout and drawing: `Ideil/UI/TexMath.lean` (LeAnTeX's display list as chrome ops, the bounds),
  `Ideil/Core/PathFill.lean` (the path fill), `Ideil/Core/CssColor.lean`, `Ideil/UI/PxFrame.lean`
  (`formulaOps`), `IdeilGui/Render.lean`, `IdeilGui/MaskStore.lean` (the mask store),
  `IdeilGui/Caches.lean` (the store's textures, made by `c/ideil_gui_imgmem.c`), `IdeilGui/Lower.lean` (the op store and its lowering), `c/ideil_gui_pxplay.c` (the primitives drawn, glyph advances),
  `c/ideil_gui_monotext.c` (the editor font's baseline).
- The panes: `Ideil/UI/HoverItems.lean`, `Ideil/UI/HoverFlow.lean`, `Ideil/UI/PxHover.lean`,
  `Ideil/UI/Infoview.lean`, `Ideil/UI/Markdown.lean`, `Ideil/UI/MathView.lean` (the formula under a cell, the
  scripted GUI's `math:<i>` targets and the `math` probe).
- Typing TeX: `Ideil/UI/Reduce.lean` (`texAt`, `typingTex`).
- A project's own macros: `Ideil/Project/TexMacros.lean`, `Ideil/UI/RunTexMacros.lean`.
- Statement math in generated sites: `Ideil/Project/SiteGenerator.lean` (`mathFontsDir?`) and
  `Ideil/Project/CodeSite.lean`.
- LeAnTeX is a Lake dependency pinned in `lakefile.lean` (`require leantex … @ "7af03d4b…"`). KaTeX's twenty
  font files ship in the app (`vendor/katex/fonts/`); licences in `docs/THIRD-PARTY.md`, "KaTeX (the fonts the GUI
  draws math in)" and "The blueprint site generator".

The architecture chapter is `manual/Manual/Architecture/UiMath.lean`; the user guide's is
`manual/Manual/Guide/Math.lean`.

## The problem

1. The editor is a grid in which a buffer line is a screen row and a buffer column a cell. A formula's picture is
   not as wide as its source, and a display formula wants rows of its own. Every place that converts between buffer
   positions and screen cells must agree on where a formula's source went.
2. With the preview off, or on a line without formulas, nothing may change: the frames must be byte-identical to
   the editor without the feature.
3. The source must be editable: the formula under the caret, the selection, a diagnostic or the current find match
   shows its TeX.
4. A formula must appear in the frame that first shows it, at the editor's size and colour, on the text's
   baseline, recoloured at once by a theme change.
5. Formulas come from any file the user opens and from the docstrings of dependencies. Merely looking at one must
   cost a bounded amount of time and memory.
6. TeX typed into a formula must not be rewritten by the editor's Unicode abbreviations, which also start with a
   backslash.
7. A blueprint's formulas use its own macros; the editor must understand the same definitions the generated site
   does, without running anything and without reading outside the project.

## The design

### Finding the formulas

`Ideil.Lang.MathScan` knows, per kind of text (`DocLang`: Lean, Markdown, Verso), which delimiters open a formula
(`$`, `$$`, `\(`, `\[`, and Verso's `` $` `` and `` $$` ``) and where formulas may appear (a Lean file's comment,
docstring and module-doc regions; Markdown outside code; Verso text outside code, fences and `%%%`). Its results
are cached in the document beside the highlight cache (`EditorDoc.math`), filled only by `prepareFrame` from the
first changed line to the bottom of the screen. The Lean comment regions come from the lexer states the highlight
cache has just made valid, so there is no second lexer. With the preview off nothing is scanned.

### The display map

A `LineMap` describes one visible line from the horizontal scroll on as segments (`Seg`): runs of buffer columns
drawn as text, and concealed spans drawn as some number of cells of rendered math. `LineMap.toDisplay` converts a
buffer column to a cell offset and `LineMap.toBuffer` a cell back to a column, with the fraction of the cell a
click fell in. Every conversion between the two goes through these functions: the caret, a click, a drag, the
popups' anchors, scrolling the caret into view, the context menu. Three properties keep the map from changing
anything a formula does not touch:

- **The identity map is the plain layout.** A line without formulas, or every line with the preview off, gets one
  text segment, and every function on it reduces to the plain-text formulas, so frames are byte-identical.
- **The scroll stays a buffer column.** The map is applied after the horizontal scroll, and a span the scroll cuts
  is shown as source.
- **Decorations stay keyed by buffer columns**, so selections, diagnostics and find matches in text segments are
  unchanged.

A span is **revealed**, shown as its source, when the caret is in it (on any line of a multi-line span), when the
selection, a diagnostic or the current find match touches it, or when the scroll cuts it (`spanRevealed`). The
rule is per span: the formula being edited shows its TeX while the others on the line stay rendered. A diagnostic
reveals a span rather than underlining a picture, so the error's text stays readable and its squiggle exact.

### Display rows

A display formula takes rows of its own below the line that holds it. `ViewRows` lists the editor's screen rows
from the scroll line on, each a buffer line and a sub-row. The scroll position stays a buffer line and the top row
is always a line's first row: a block belongs to the line above it and the view never scrolls into the middle of
one. The rows depend only on the spans and the setting, not on the caret, so a display block stays in place while
its source is edited and the text never jumps vertically as the caret moves. A multi-line display span keeps its
source lines visible (hiding whole lines would be folding, which IDEiL does not have) and its block appears below
the closing line; a single-line display span is concealed to zero cells and shown by its block. Page Up and Page
Down count rows; the scrollbar's thumb counts lines, since counting rows would need the formulas of the whole
document, which the cache scans only to the bottom of the screen.

Moving the caret up or down keeps the column the user sees: the vertical goal is kept in display cells
(`EditorDoc.goalDisp`, a UI-level field; `Ideil/Core` stays map-free), and where it falls inside a concealed span
the caret lands at the matching column of the revealed source, so revealing the source does not make the caret
jump sideways.

### Layout in Lean, in the frame that shows it

`State.prepareTexGroup`, a step of `prepareFrame`, lays out with LeAnTeX every formula the next frame shows,
synchronously: the editor's from the first row on screen to the row after the text area, line by line, so that a
line's display blocks are known before the rows below it are counted; a Markdown preview's once after each render.
A formula is laid out once per source and display mode (`TexMath.layout`); its drawing operations are made once
per size and backing scale (`TexMath.Laid.at`) and kept beside it in the state's cache, which holds at most
`State.texKeep` (4,096) formulas and starts over past that. The work is the lines on screen, whatever the
document's length.

A formula on screen is either laid out (`State.texDrawn?`) or rejected (`State.texError?`, with KaTeX's message;
LeAnTeX rejects exactly the formulas KaTeX rejects, with the same message). A laid-out formula takes
`⌈width / cell width⌉` cells and a display block `⌈height / cell height⌉` rows (`State.mathShown?`); a rejected
one shows its source, squiggled in the error colour while the caret is outside it, and a rejected display block
shows the message on its row. The first frame already knows both, so there is no pending state, no placeholder and
no late re-layout.

LeAnTeX's display list becomes chrome operations from the formula's baseline origin, in hundredths of a point, at
an em of the editor font's size × 1.21 (KaTeX's `font-size: 1.21em`; at Menlo 12 its x-height matches Menlo's):

- **Glyphs** of KaTeX's twenty fonts, given to the backend as glyph faces at start-up, unmodified (as the fonts'
  licence requires of their reserved names), at sizes rounded to a quarter of a device pixel (the other faces keep
  whole pixels; at 1x a whole-pixel em would be 3 % large). A character those fonts lack (`‖`, `•`, another script
  inside `\text`, an emoji) is drawn from the font the system picks for it, at that font's advance (below).
- **Rules** (fraction bars, borders, backgrounds, dashes) as sub-point rules.
- **Paths** (the surd of a root, stacked and stretchy delimiters, accents and arrows, braces, `\cancel` strokes) as
  masks filled in Lean at device pixels by `Ideil.Core.PathFill`: SVG's path grammar and viewport rules, the
  non-zero fill rule computed exactly along sixteen sample lines per pixel row (sorted crossings, winding spans,
  exact horizontal coverage; vertical error at most 1/32 pixel, overlaps counted once). A path is placed in its
  rectangle snapped to device pixels, as a browser snaps an element's box. The shell fills a mask the backend does
  not hold before it draws the frame, and `ChromeOp.bitmap` draws the stored mask tinted, in operation order (a
  `\colorbox` background must lie under the surd it holds).

An item without a colour of its own takes the ink when the frame is placed (`PxFrame.formulaOps`), so a theme
change, or each step of a colour drag in the theme designer, recolours every formula in the same frame, and a
path is never filled again for a colour. An inline formula sits on the row's text baseline (`PxGeom.monoBase`, the
editor font's line box), kept within a quarter row above and below (scaled down when taller); a display formula
sits at the line's indent plus two cells, centred in its rows; the origin is on a whole device pixel, so a mask's
pixels fall on the screen's. On a 1x display an inline formula that would have to shrink below 70 % to fit its row
keeps the Unicode approximation (`State.mathTooTall`), since a fraction would be six pixels high; at 2x it is drawn
shrunk. A formula cut by the editor's right edge starts at its own cells and is clipped before the `»` overflow
mark.

**Characters KaTeX's fonts lack.** KaTeX has metrics only for its own fonts, and everything after such a glyph and
everything holding it (a root, a fraction) depends on its width, so a back end cannot reflow the list afterwards.
The layout therefore takes the advance from the back end (`TexMath.Advances`, LeAnTeX's
`DisplayOptions.fallbackAdvance`), as a browser lays the glyph out with its fallback font: a formula is first laid
out with the characters whose advance is unknown, the frame lists them (`State.texWants`), the GUI shell measures
each once in the font that draws it (`Backend.glyphAdvance`, the glyph atlas's own advance) and `State.texMeasured`
lays those formulas out again before the frame is drawn, so no frame shows a stand-in width. The measured advances
are kept for the run.

### Formulas in hovers and the infoview

The pixel hover (`Ideil.UI.HoverFlow`) takes the docstring's formulas out before its Markdown is parsed, as the
preview does, and lays each out at the prose's size × 1.21 as an inline box in a flow of items in points: a line
is as high as the prose line or its tallest formula, every formula on the text's baseline; a display formula is a
centred block. The infoview stays a grid of cells (its rows' keys, presses, the span hover, copying and point
scrolling all count cells), so it does what the editor does: an inline formula over no-break cells under a math
span, fitted into its row and a quarter row above and below, a display formula as a block of whole rows
(`Infoview.messageLines`). Formulas are rendered in the infoview's messages, under Markdown's `$` / `$$` rules, not
only in docstrings. A pane asks how each formula is drawn through `State.mathLook?`, answered with an
`Infoview.MathAns`: drawn (cells, rows, and the cells after which an inline formula may break), failed (KaTeX's
message), or pending, which only the terminal answers. A failed formula shows its source, delimiters included, in
the error colour and underlined.

An inline formula wider than its pane breaks between the parts LeAnTeX's display list gives (KaTeX's top-level
base spans, after relations and binary operators), as a browser breaks KaTeX's output; each piece is drawn from its
own first cell. A formula that cannot break where the row ends goes to the next row whole; a display formula wider
than the pane is drawn once, flush left, and cut at the pane. When a display formula's head row is scrolled above
the first row a pane shows while its lower rows are still in view, the preview and the infoview look back at most
`State.mathRowsMax` rows for its head (`State.mathOverAbove`) and draw it in its whole block, cut at the pane.

**The panes' layout cache.** The infoview's layout is kept in its tab (`Infoview.Lay`), the hover's in the state
(`PxHover.FlowKey`), the preview's with its render, each with what it depends on (the goals, the messages, the
collapsed parts, the title's fields, the width, the theme, and the formulas' drawing, `State.mathSig`: the editor
font, cell size, backing scale and `mathGen`), and laid out again only when that changes. Each check compares the
parts by pointer first, then by value (`Ideil.Core.sameOrEq`); themes and UI metrics, which have no decidable
equality, are compared as objects (`Ideil.Core.samePtr`: a pointer comparison at run time, `false` in the logic,
so the logical model always lays out afresh and the compiled code reuses only what was made from the very same
object). A frame that changes nothing hands the same objects, so the check costs a few pointer comparisons and
scrolling lays nothing out; a layout that does not fit is never used. The message line and the error lens read
only the start of a diagnostic they can show (`Ideil.Core.Text.prefixOf`), so a scrolled infoview frame does not
grow with an `#eval` result's length.

### What looking at a formula may cost

No single bound makes looking at an arbitrary formula cheap, so there is one at every level:

| Level | Bound | Value |
|---|---|---|
| a size the formula writes | `TexMath.maxSizeEm` (LeAnTeX's `Settings.maxSize`, KaTeX's `maxSize`) | 100 em |
| what macros expand to | `TexMath.maxTokens` (`Settings.maxTokens`) | 20,000 tokens |
| arguments nested in each other | `TexMath.argumentTokens` (LeAnTeX's argument budget) | 1,000,000 tokens |
| groups nested in each other | `TexMath.maxNesting` (`Settings.maxNesting`) | 1,000 levels |
| the source | `TexMath.maxSourceChars` | 10,000 characters |
| width and height | `TexMath.maxExtentEm` | 1,000 em each |
| items | `TexMath.maxItems` | 10,000 |
| a mask | cut to what is shown past `TexMath.maskClipPx`; none filled past 4,194,304 pixels (16 MiB, the store's `maskMaxBytes`) or 8,192 pixels a side | 262,144 pixels |
| a frame's fill | `fillFramePx` in the frame; masks over `fillSyncPx` in a background task, at most `fillTasksMax` at once | 262,144 px; 65,536 px; 2 tasks |
| pane and block rows | `State.mathRowsMax`, the formula cut there | 200 rows |
| a hover's formula ops | `PxHover.opsMax`; formulas after it show their source | 32,768 ops |

A formula past a limit is rejected as a LeAnTeX rejection is: it shows its source with the rejected-formula
marking, and the reason starts with `IDEiL: ` (`TexMath.tooLarge`, for instance `IDEiL: formula too large to draw
(1,100 em wide; at most 1,000)`). One formula's layout then costs time linear in at most
`maxSourceChars + maxTokens` tokens, once (hover formulas go into the same cache). A mask cut to what is shown has
its edges moved out to a 256-pixel grid from the mask's own corner, so a small scroll keeps its key and does not
fill it again. A mask not filled yet (a large one while its task runs, or one past the frame's fill) draws nothing
for that frame: the formula's glyphs and rules show, and the frame asks for the next one. No frame waits for a
fill.

**The stores.** The mask store (`IdeilGui.MaskStore`, in Lean; its textures made and named by
`c/ideil_gui_imgmem.c`) evicts only masks in use and stops when none is left, refuses a mask over 16 MiB before
it makes a texture, counts no bytes for a mask whose texture could not be made, and is proved to stay within its
byte and count caps (`IdeilProofs.Gui.MaskStore`); the drawing code finds a mask's texture through a hash index
(linear probing over 8,192 slots). A frame takes at most half the store, so its own puts evict
older masks, never its own, and the shell trusts that the last frame's masks are stored only while the store's
eviction count is unchanged. The chrome's op store (`IdeilGui.Lower.Store`) has room for 4,096 ops at the start and holds up to
262,144 ops and 16 MiB of text; an op that finds no room is counted (the `store` probe), never dropped silently, and at
the store's end the frame gives way in content, not chrome: `PxFrame.screen` leaves out whole formulas past the
room the rest of the frame needs and counts them (`Screen.formulasCut`). The stub suite fails when any frame of
its run would have dropped an op.

### Typing TeX: the guard for abbreviations

The editor's Unicode abbreviations start with a backslash, as TeX commands do. With the preview on
(`State.mathActive`), a backslash typed inside a formula does not start an abbreviation, so `\sum` stays TeX. The
guard asks the math scanner (`MathScan.inMathAt`): it scans the line up to the caret plus what is being typed, from
the line's real start states (the Lean lexer state and the scanner's state, which carries an open display block and
Verso's `#doc` switch), and answers whether that end is inside a formula of any delimiter, or the caret lies in a
span closed later on the line. The regions are exactly the scanner's, so the guard and the renderer agree by
construction. `Reduce.texAt` first brings the highlight and math caches up to date for the caret's line (both are
incremental), so keys faster than frames see the current text; the cost is paid only when a `\` is typed. Since
`\(` and `\[` are prefixes of abbreviations (`\((` → `⸨`, `\[[` → `⟦`), a pending lone `\` followed by `(` or `[`
that opens a formula at that place is dropped and the bracket typed as text. In code, and with the preview off,
abbreviations behave as everywhere else.

### A project's own TeX macros

Every formula is laid out with the project's macros (`State.texMacros`, LeAnTeX's `Settings.macros`, KaTeX's
`macros` option). The definitions come from where the generated sites read them, so the editor and the site
understand the same text: the `tex_prelude` string literals of a Verso blueprint's Lean files
(`TexMacros.preludeChunks`, only when the project is a Verso blueprint) and a leanblueprint folder's TeX files
(`CodeSiteStatements.texFilesRead`, inside the blueprint folder only, following `\input`), each read by the sites'
own parser (`CodeSiteTex.prelude`) and turned into names and bodies (`TexMacros.macrosOf`).

- A macro takes the arguments it declares, also those its body does not use: such a body is given as
  `\@firstoftwo{body}{#k…#n}` (`TexMacros.bodyFor`), so LeAnTeX counts the declared number and drops the unused
  ones, as TeX does.
- `\let` is read in order as TeX reads it (`TexMacros.meaningsOf`): it copies the project's body of the name at
  that point or refers to LeAnTeX's built-in, and a definition that is its own name is dropped, so the
  leanblueprint template's `\let\oldmathbb\mathbb` / `\let\mathbb\oldmathbb` leaves `\mathbb` as it is.
- The text is untrusted: only files inside the project, through the bounded reader (a FIFO, a device or a link loop
  never stalls the job), with caps on the files, their sizes, the definitions and each body; expansion is
  bounded at use by `maxTokens`. Nothing is run.
- When: a background job (`AppJob.readTexMacros`, `TexMacros.load`) when the workspace root or its trust changes,
  after a save, and when the window gains the focus (the moments IDEiL already checks for files changed elsewhere),
  one read at a time. The job stats the files first and answers "unchanged" when their stamp (paths, sizes, times)
  is the one it was asked with, so a focus change costs a listing and stats. New definitions drop the laid-out
  formulas and bump `mathGen`, so the panes lay theirs out again.
- A folder in restricted mode reads nothing: the reducer does not ask (`State.texMacrosKick`) and the job checks
  `Trust.forWorkspace` again; its formulas use LeAnTeX's own macros until the folder is trusted.

### Statement math typeset when a site is built

The generated blueprint sites (`blueprint.md`, `site-server.md`) typeset the formulas of statements when the site
is built, with the same LeAnTeX, as inline SVG whose glyphs are outlines of New Computer Modern fonts; a formula
LeAnTeX does not accept is left to KaTeX in the page, that formula alone, and a page with none of those carries no
KaTeX. In the generator (the verso-blueprint fork that `generator/` builds), each formula typeset for a node
view is written once per page that has a dependency graph, in an inert `<template>`, with a reference in its
place that the page's script replaces by a copy of the template's nodes (`document.importNode`), so no markup
is ever built from a text; the preview cards keep their formulas inside their fragments, since which cards a
page can reach is not known when the site is written. Formulas in docstrings (module docstrings on chapter
pages, hovers) stay on KaTeX in the page.

IDEiL's side: the app bundle carries the five New Computer Modern font files the generator reads, unmodified
(`Contents/Resources/fonts/newcomputermodern`, with the package's licence; `docs/THIRD-PARTY.md`, "The blueprint
site generator"), and IDEiL names that folder in the app generator's environment (`VERSO_BLUEPRINT_MATH_FONTS`,
`SiteGenerator.mathFontsDir?`, passed by `CodeSite.runGenerator`). A project's own generator finds the fonts in the
project's packages.

### The terminal and Markdown

The terminal draws the same map with the approximation of `Ideil.Lang.TexUnicode` as text in the span's cells, in
the editor's foreground colour so that it stands out from the comment around it, and a display block as one row of
the approximation, indented to the line's text. The Markdown preview uses the same scanner and layout: its formulas
are replaced by private-use marks before the Markdown is parsed, so `*`, `_` and backslashes inside TeX are not
Markdown, and put back as runs of no-break cells under a math span over which the GUI draws the formula; a
paragraph that is one display formula is a block of its rows.

### The default

The preview is on by default in both shells: `State.mathPreviewDefault` is `true`, the value used when the UI
config has no `mathPreview` key, and the config writes the key only when it differs from that default. The setting
(`mathPreview = on|off`), the command (Lean: Toggle Math Preview) and `IDEIL_MATH_PREVIEW=on|off` for one run
(`State.mathOverride`, never saved) remain. A bare `State`, as the unit and stub tests build it, keeps the field's
own default (off), so those checks describe the editor without the preview unless they turn it on.

## Alternatives considered

- **A web view running KaTeX as the renderer.** An offscreen web view typeset formulas in batches and returned
  bitmaps, keyed by source, size, colour and scale. Rejected for LeAnTeX: a formula is pending
  until its bitmap arrives (a placeholder, then a re-layout of its line or the rows below), a theme change
  asks for new bitmaps instead of recolouring, the protocol needs a request queue, a result poll and an
  eviction answer, and the app runs web code for every formula. LeAnTeX lays out in the frame, so there is no
  pending state.
- **A path op in C.** C fills the same path about ninety times faster, but a path is filled once and the cost
  is well under a frame; C would add an SVG path parser and a cache to the C layer. Rejected: IDEiL prefers its
  main language where the cost allows. A signed-area accumulation counts overlapping
  outlines twice at anti-aliased edges; rejected for the exact non-zero fill.
- **Placing a path in its exact rectangle.** Measured against WebKit on the path fixtures, the rectangle snapped to
  device pixels gives the smaller difference in every band; rejected.
- **An `ImageSrc` naming a layout.** `PxFrame` would have had to look formulas up in the state; rejected for
  formulas as frame data (`Screen.formulas`).
- **Variable row heights in the infoview.** The infoview's whole row model counts cells; rejected for formulas
  fitted into rows and display blocks of whole rows.
- **A content version counter or a content hash as the panes' cache key.** A forgotten writer draws stale rows; a
  hash is linear in the content on every check. Rejected for pointer-then-value comparison.
- **A larger fixed op store, or a separate store for formula ops.** The first moves the cliff; the second adds a
  second store and replay path in C and an order to keep against the cards and embeds. Rejected for a store that
  grows and gives way in content.
- **Laying out everything in tasks.** Every formula would show without its paths for a frame; rejected for filling
  in the frame up to a budget and only large masks in tasks.
- **Bounding a formula only by its items.** The whole layout would be paid before the count is reached;
  rejected for a bound at every level, starting with the source and the macro expansion.
- **Underlining a concealed formula that a diagnostic touches.** Rejected for revealing it, so the error text stays
  readable and its squiggle exact.
- **Landing the caret at a formula's start or end on a vertical move.** The caret would jump sideways once the
  source appears; rejected for the goal column of the revealed source.
- **Prepending the `\def` lines to every formula, as the sites do.** Every formula would parse up to thousands of
  definitions and could pass `maxSourceChars`; rejected for `Settings.macros`.
- **Reading macros from the built site's front page.** Cheap, but it changes only after a rebuild, so an edited
  macro would not take effect; rejected. Reading `.sty` files or the whole tree was rejected too: reading more
  than the site would make a formula draw in the editor and fail on the site.
- **Polling the macro files with the active tab's disk check.** It would list and stat a blueprint's Lean files
  every two seconds; rejected for the existing moments.
- **For node views: a site-wide formula store fetched on demand, the same store for preview cards, or an
  external SVG referenced with `<use>`.** A fetched text would have to be parsed into markup by the script,
  which the design excludes; every page would need every card formula (about 470 KiB more per page on one large
  site, 620 KiB on another); the external SVG would still carry the MathML and the source as text. Rejected.
- **Compiling the fonts into the generator library, or reading them from IDEiL's own package folder.** The first
  would change the fork for IDEiL's packaging and put font data into a library whose notices say it holds none; the
  installed app has no package folder. Rejected for the bundled folder named in the environment.

## Measurements

Where a figure below names no machine or no date, it was not recorded. Each was taken under the timing lock with the load average
noted.

- **The keystroke frame** (a hidden instance, 1440 × 900 points, 480 formulas on screen, 11 typed keys, load
  average 9 to 13; from the start of the step to the end of the frame's work): median 3.5 ms, p90 9.1 ms, max
  18 ms. The stub frame (update, prepareFrame, render, composition) with 852 formulas: 3.3 to 3.6 ms.
- **One new formula** laid out and made into ops: 63 to 70 µs (stub suite, loaded); layout alone 11 to 51 µs. The
  first formula after launch: 0.5 to 1.0 ms.
- **The path fill** (once per path and key): the exact non-zero fill costs 0.2 to 1 ms a path. A
  signed-area fill (not the shipped one), measured against the same algorithm in C at `-O2` on the same segments at 2x (load 8 to 14):

  | Path at 2x | Segments | Lean: parse and flatten | Lean: coverage | C: coverage |
  |---|---|---|---|---|
  | `\sqrt{\frac{a}{b}}`, 52 × 73 px | 203 | 79 µs | 155 µs | 1.7 µs |
  | `\xrightarrow{abcdefgh}`, 103 × 16 px | 63 | 66 µs | 53 µs | 0.5 µs |
  | `\widehat{abcdef}`, 87 × 13 px | 21 | 21 µs | 35 µs | 0.4 µs |

- **Pixel comparison with KaTeX** (`tests/gui/math_parity.sh`, against stored shots of KaTeX 0.19.1 in a browser;
  per formula, the share of ink pixels with no match within one device pixel, after aligning the formula and each
  32-pixel tile within a CSS pixel): paths alone worst 0.00 % at 1x and 0.20 % at 2x (tolerance 1.5 %); with their
  glyphs worst 4.84 % at 1x (tolerance 5 %) and 2.08 % at 2x (tolerance 3 %), the rest being glyph rasterisation
  (IDEiL's glyph atlas places glyphs on whole device pixels). A planted fault (paths not drawn) fails every fixture
  (38 % to 48 %). The fixture of characters KaTeX's fonts lack: worst band 5.9 % at 1x and 14.3 % at 2x with the
  measured advances, 55 % with stand-in advances (tolerances 8 % and 18 %).
- **The panes** (hidden instances, one pixel a point, 240 wheel notches at 120 Hz, load 6 to 10): the infoview
  with a 6,000-element `#eval` result moved in 238 of 904 frames, 118.7 frames a second; a Markdown preview of
  900 items in 239 of 475, 119.2 a second. Stub timing (load 9.8, medians of 15): opening a hover with ten
  formulas 2.1 to 2.2 ms against 1.6 ms without; an infoview update with fifty formulas laid out for the first
  time 5.7 to 6.1 ms against 1.0 ms without; a scrolled infoview frame 1.1 ms on both 600 and 6,000 numbers.
- **The op store** (stub composition of the formula-dense fixtures): `Dense.lean` at 2560 × 1440 points zoomed out
  three times with the palette open, 570 formulas and 4,370 store entries; `Deep.lean` at 1100 × 640 points, 4,443
  entries; the hidden GUI run of the first, 4,237 entries. All fit the growing store.
- **Build-time display formulas** (the four display formulas of one blueprint site, the build-time picture against
  KaTeX's rendering of the same source in the same place, a browser at 1280 and 390 px wide): the same computed
  font size (15.2048 px), width within 0.005 em (0.07 px), height within 0.0004 em. The generator's fork pins
  this with a browser test at 0.01 em. The slash of `\ne` in the build-time picture is New Computer Modern's
  own negation slash, 0.250 em below and 0.750 em above the baseline, where LuaTeX draws it with that font;
  with Computer Modern it is 0.216 and 0.716 em. It is kept as the font draws it.

## What is tested and what is proved

Tested (the stub suite runs from `LeanTests/Gui.lean`):

- The model: `LeanTests/MathPreviewModel.lean` (the scanner over each delimiter and context, the map's conversions,
  the identity property, the reveal rule, the rows), `LeanTests/AttrMath.lean` (formulas in docstrings inside
  attributes), `LeanTests/MathTypingRegressions.lean` (the TeX guard: every delimiter and context, closed and
  unclosed, multi-line inner lines, code spans, fences, Verso text, in both front ends, with and without a frame
  after every key, and the cases where abbreviations must still work).
- Layout and drawing: `LeanTests/MathRendered.lean`, `LeanTests/TexBackend.lean` (the path fill, the ops,
  recolouring, the frame's cost), `LeanTests/MathEdges.lean` (wide formulas in the panes, rejected ones, fallback
  advances, the op store; `IDEIL_MATH_EDGES_ONLY=1`), `LeanTests/MathCost.lean` (every bound in the editor, the
  preview, a hover and the infoview, and the reason shown; `IDEIL_MATH_COST_ONLY=1`), `LeanTests/PaneMath.lean`
  (hovers and the infoview, and the cache: a kept layout equals a fresh one over generated pairs of states, widths
  and themes).
- Project macros: `LeanTests/TexMacros.lean` (a fixture project, links out of it, a FIFO, a changed file,
  restricted mode) and the fuzz targets in `LeanTests/Fuzz/Statements.lean`.
- The real window: `tests/gui/math_parity.sh` (refuses `--regen`, since new references need KaTeX 0.19.1 in a
  browser outside IDEiL; refuses an output folder it did not make), the flows `tests/gui/math_preview_mouse.txt`,
  `math_lean_mouse.txt`, `math_scrolled_mouse.txt`, `math_store_mouse.txt`, `math_masks_mouse.txt` (the real mask
  store under the stress scenarios), `tex_macros.txt`, the goldens `golden_math_mouse.txt`,
  `golden_math_md_mouse.txt` and `golden_pane_math.txt` (`tests/gui/golden.sh`), and `web_static_math.txt`
  for a site's build-time math.
- The terminal: `tests/scenarios/101_math_tui.txt`, `tests/scenarios/130_math_nested_tui.txt`.
- The mask store: `IdeilGui/MaskStore.lean`, the store the app keeps its masks in; the stub backend keeps its
  masks in one too, and `LeanTests/MathCost.lean` holds its counts on the nine stress scenarios to the recorded
  ones; `LeanTests/TextureCaches.lean` checks the order of eviction.

Nothing about the math preview is proved. LeAnTeX's agreement with KaTeX (the same rejections and messages, the
metrics) is LeAnTeX's own claim, tested in its repository; IDEiL tests the drawn result by the pixel comparison
above. That a formula is drawn within its bounds is tested, not proved.

## Known limits

1. **The scrollbar's thumb counts lines, not rows**, so with display blocks on screen it is off by the blocks.
2. **A multi-line display formula keeps its source lines visible**; IDEiL has no folding.
3. **On a 1x display an inline formula that would shrink below 70 % shows the approximation.**
4. **Characters KaTeX's fonts lack** are laid out at the advance of the font that draws them, but their shapes come
   from the system's font cascade from the KaTeX face, so a double bar or a bullet may be drawn from another font
   than a browser's style sheet would pick.
5. **A display formula taller than 200 rows is cut**, its lower part not shown; a mask over 65,536 pixels appears a
   frame or more after its formula, which meanwhile shows its glyphs and rules without its stretched delimiters or
   surd.
6. **A name `\let` to a built-in command that the project then redefines** is not passed to LeAnTeX
   (`Settings.macros` holds names and bodies only); the alias is left out and a formula using it is rejected
   rather than drawn with the project's definition.
7. **A folder in restricted mode gets no project macros** until it is trusted.
8. **In generated sites, docstring formulas and formulas LeAnTeX does not accept** are typeset by KaTeX in the
   page.
9. **The pixel comparison has tolerances** (above); it shows that LeAnTeX's drawing is close to KaTeX's, not
   equal to it.
