# Statement math in node views typeset when the site is built (R8-X6)

## Where the typeset formulas of node views are kept

- **Chosen:** in the page that shows them. The fork's `finishSite` takes each formula typeset at build
  time out of `blueprint-node-views.json`, leaves a reference in its place (a `code` element with the
  TeX source and a key derived from the formula's markup) and writes each distinct formula once, in an
  inert `<template>`, into every page that has a dependency graph. The glyph outlines of the templates
  join the page's one set. The page's script replaces a reference by a copy of the template's nodes
  (`document.importNode`); no markup is built from a text. Node views are shown by graph pages only, so
  the pages that need the templates are known when the site is written.
- Rejected: a site-wide store fetched on demand. A fetched text would have to be parsed into markup by
  the script, which is what the design excludes, and a frame that holds it is refused by the content
  policy IDEiL serves sites under (`frame-src 'none'`).
- Rejected: the same store for the preview cards (`blueprint-html-cache.json`), which any page can
  show. Which previews a page can reach is not known when the site is written (nested previews,
  relation panels, a page's own script), so every page would need every formula: about 470 KiB more per
  page on the Rokicki site, 620 KiB on Noperthedron. The cards keep their formulas inside the fragment,
  as blueprint sites have had them since build-time math.
- Rejected: one external SVG file referenced with `<use>`. No script at all, but it depends on
  browsers resolving nested references inside an external file, and the MathML and the source would
  still travel as text.

## Statements of a site generated from code

- **Chosen:** typeset at build time like a written blueprint's (the fork's `bpMathInline` now asks for
  it). A formula LeAnTeX does not accept stays a `code` element for KaTeX, that formula alone; KaTeX's
  files leave every page when no page and no data file has such a formula.
- Kept on the browser path: formulas in docstrings (module docstrings on chapter pages, docstrings in
  hovers). They are not statements, and a page with one keeps KaTeX.

## The fonts for the app's generator

- **Chosen:** the bundle carries the five New Computer Modern files the generator reads
  (`Contents/Resources/fonts/newcomputermodern`, 4.5 MiB, with the package's `License.txt` and
  `README`), copied unmodified from the generator's `leantex` package, and IDEiL names the folder in the
  generator's environment (`VERSO_BLUEPRINT_MATH_FONTS`, `SiteGenerator.mathFontsDir?`). No change in
  the fork.
- Rejected: compiling the fonts into the generator library. It would change the fork for IDEiL's
  packaging and put font data into a library whose notices say it holds none.
- Rejected: reading them from IDEiL's own `leantex` package folder. The installed app has no package
  folder.

## Display formulas against KaTeX (measured)

The four display formulas of the Rokicki site, the build-time picture against KaTeX's rendering of the
same source in the same place (Chromium, 1280 and 390 px wide): the same computed font size
(15.2048 px), width within 0.005 em (0.07 px), height within 0.0004 em. No change was needed. The fork
pins it with a browser test (`test_display_formula_has_the_size_katex_gives_it`, 0.01 em).

## The slash of `\ne`

Ink of the slash below and above the baseline, in em:

| Typesetter | Below | Above |
|---|---|---|
| TeX with Computer Modern (`\not`, `cmsy10` slot "36; dvisvgm, exact box) | 0.216 | 0.716 |
| KaTeX (its glyph U+E020; font file and Chromium) | 0.215 | 0.716 |
| LuaTeX with New Computer Modern Math, `\not` as U+0338 | 0.250 | 0.750 |
| LuaTeX with New Computer Modern Math, `≠` as one glyph U+2260 | 0.230 | 0.730 |
| The build-time picture (New Computer Modern's U+0338 over `=`) | 0.250 | 0.750 |

- KaTeX and TeX agree with each other (the earlier figure of 0.43 em for KaTeX was not reproduced), so
  there is no difference between them to settle.
- **Chosen:** the picture stays as it is. Its slash is New Computer Modern's own negation slash,
  drawn where LuaTeX draws it with that font; it is 0.035 em longer at each end than Computer
  Modern's. Shortening it to KaTeX's length would redraw a glyph of the font to match another font.
- Not measured: `unicode-math`'s own `\ne` (the installed TeX lacks `lualatex-math.sty`); the glyphs
  were set directly.
