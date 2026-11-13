# WP7-BP4b: the generated blueprint site, the parts of BP4's block it had left

Status: accepted (round 7, package BP4b), from `docs/PLAN-7.md` §3.4 BP4 and
`docs/research/round7/AUTO-BLUEPRINT.md` §3–§5. Evidence: `docs/status/WP7-BP4b.md`. The fork
work is on verso-blueprint `feat/code-site-complete` (merged into `sbs`); the fork's MANUAL
("Sites from Compiled Code", "Neighbourhood (ego) view", "Layout at build time") describes it.

## Choices

1. **Layout at generation time: Graphviz `dot`, drawn in the page by Graphviz's `nop2` engine.**
   Measured on the three test projects (`dot -Tdot`, load about 40): Rokicki's full graph
   1.8 s, Noperthedron's 6.5 s, PrimeNumberTheoremAnd's (2,866 declarations) 5.5 s, the module
   views under 1 s each, so every view of every project is affordable at generation (PNT's 87
   views together add about 20 s to a 70 s generation). The layout travels beside the graph
   data as raw text, one `<script type="text/vnd.graphviz">` per view, so the page reads only
   the view it shows (inside the JSON it doubled PNT's graph page to 17.8 MB and made its first
   view slower to draw); the first view is also drawn as SVG at generation, which the page
   shows as soon as it is parsed. Alternatives: a Lean layout (Sugiyama; the research's pure
   route, about a thousand lines and a second graph look) — not taken: Graphviz is what the
   pages already render with, so a precomputed view looks exactly like one laid out in the
   page; shipping SVG for every view — not taken: the page's renderer (d3-graphviz) needs its
   own SVG for zoom, transitions and the node handlers, and `nop2` gives that without a layout
   pass. Views above 6,000 nodes, layouts slower than two minutes, a direction or packing the
   reader picks, and ego views are laid out in the page.
2. **Ego views are cut in the page, not precomputed.** A view per declaration and hop count
   (2,866 × 3 on PNT) is too many to lay out or ship; the ego view is cut from the full view's
   DOT (one statement per line, as `Graph.toDot` writes it) and laid out in the page, which is
   fast at the sizes one to three hops give. The URL names it (`#ego=<label>&k=<k>`).
3. **Highlighting from the build, not re-elaboration.** The compiled data cannot give the
   elaborated highlighting of a Verso blueprint's sources (that needs SubVerso's re-elaboration,
   seconds to minutes per module). What it gives, and what is built: the token classes from a
   lexer over the source text, the constants at the positions the module's `.ilean` records,
   with their signatures and docstrings from the environment the extractor imports — rendered as
   SubVerso `Highlighted` code by the same renderer, so classes and hovers are those of a Verso
   blueprint page. **The gap**, recorded in the fork's MANUAL: local variables' types, hovers on
   notation and tactic keywords, tactic states and messages.
4. **The headline: computed as on a Verso blueprint site.** For a project with a challenge the
   generator imports the solution module and the challenge's imports from the project's build
   (with the Lean installation IDEiL passes as `LEAN_SYSROOT`) and runs the fork's
   `Headline.compute`; the judged theorem's node is its declaration. Without a challenge there is
   no card; "not compared" appears only when the comparison could not be made, with the reason
   (not built, the solution not loadable, …). Cost: Rokicki's generation 3.7 s → about 30 s (the
   Mathlib import), only for projects with a challenge.
5. **Search**: each declaration is entered as Lean constant documentation (the quick search's
   "Documentation" results) and its name, signature and docstring go into the full-text index;
   module names are the chapter titles; module docstrings are chapter text.
6. **Module docstrings** are read from the module's source (`/-! … -/`), not from the
   environment: the extractor's import does not load the module-doc extension's server-level
   entries, and the generator reads the sources anyway.
7. **Docstrings as Markdown** with md4c: raw HTML shown as text, link targets other than web,
   mail and site-relative ones dropped (a docstring is the project's text; the page should not
   run it).

## Defaults taken, pending the owner's review

- **Graphviz is used when it is on the `PATH`** of the generator (`/opt/homebrew/bin/dot`
  here); a machine without it gets the page's layout as before, with a warning in the
  generator's log. Bundling Graphviz with IDEiL is not done (BP4c ships the generator).
- **The ego view starts at one hop**, the page offers up to three; the node view and the chapter
  entry link to one hop. Its centre is outlined in the link colour.
- **The node view's link is called "Neighbourhood"**, top right in its header; the chapter
  entry's sits after "defined in …" in the declaration's header.
- **The source excerpt stays folded** under "Source" in chapter entries, as BP4 had it.
- **The source link goes to GitHub** (the checkout's commit) when the project is a GitHub
  checkout, as Verso blueprint sites do; otherwise the file and line are named, not linked (the
  card's editor link `lean:decl/…` is there in both cases).
- **Long names in the left bar wrap after their dots**, an entry still cut off gets a tooltip.
