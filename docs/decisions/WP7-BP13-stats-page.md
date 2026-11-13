# WP7-BP13: the Project Stats page on every blueprint site

The owner decided (2026-11-12) that blueprint sites get a Project Stats page ("first look plus
trust rows"), on every site automatically with a documented option to turn it off, reached from
the site's own left navigation bar, with the headline card from the project's Comparator challenge
and no git data. BP9 captured the statistics, BP10 the headline, BP11 the status tokens; this
package draws the page in the verso-blueprint fork (branch `feat/project-stats-page`) and moves the
pins.

## Choices

1. **How the page reaches every site.** The generator entry points (`blueprintMain`,
   `blueprintMainWithPreviewData`) append an unnumbered "Project Stats" part to the end of the
   document's top-level parts before HTML emission (`Informal.Commands.withStatsPage`), so Verso's
   table of contents (the left bar, restyled by the fork's sidebar) lists it after Ready to Prove,
   the dependency graph and the summary. Alternatives: a line in every project's document
   (rejected by the owner: "automatic"); a change in Verso's table-of-contents builder (rejected:
   Verso would need a hook for one extension, and the document already is the TOC's source).
2. **The documented option**: `statsPage := false` on both entry points and the generator flag
   `--no-stats-page`. A document may place the page itself with `{blueprint_stats}`; the generator
   then adds no second one and fills in its data (document title, sidebar links).
3. **HTML only.** The page is added to the document only for the HTML outputs; TeX, the PDF and
   the word count keep the document as written.
4. **What the page reads at render time**: the captured `stats` and `graph` overviews; node
   addresses and numbered titles from the traversal (per-chapter progress is computed there, as
   BP9 left it); chapter titles and numbers, and the addresses of the Summary and Ready to Prove
   pages, from Verso's section domain (by the pages' fixed titles).
5. **Bars**: flex segments sized by count (no rounding), the shared `--bp-color-status-*` fills,
   one CSS pattern per status except "fully proved", counts written in the legend and an
   `aria-label`; no script.

## Defaults taken, pending the owner's review

- The page sits at the end of the table of contents (after the Summary), not after the
  introduction.
- The identity's links are the generator's sidebar links (Rokicki: GitHub); there is no other
  source of a repository address without git data.
- Key dependency versions are the packages the project requires directly (not inherited), shown
  as "asked-for revision · locked commit".
- The home-page strip and a link from the Summary to the page (in the older BP13 spec) are not
  built: the owner named the left bar as the way in.
- No IDEiL menu entry (the owner: "there is no IDEiL menu entry").
- The reproducibility test of the fork's `BlueprintMainWrapper` builds without the page: the page
  says which modules are compiled, which changes while Lake builds the other tests.
