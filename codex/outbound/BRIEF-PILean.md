# Review brief: PILean

**For the operator:** review output stays private until the repository is public.

Repository: `https://github.com/eric-vergo/PILean`, branch `main`, commit
`b1bb2ae20f33877ce6909a73cf914bd3c6467e45`. Review that commit. Paths are relative to the repository
root. Run the tests, try to break the claims rather than read them, and be blunt. The repository also
has a manual (`manual/`, section 5); the review covers it as well as the code.

## 1. What the project is and claims

From `README.md`:

- "A pure-Lean image library, in the role Pillow has in Python: colours, geometry, vector paths, a
  drawing canvas, SVG and PNG output, plots, graphs of nodes and edges, and animations (animated SVG, APNG,
  GIF)."
- "Every image is meant to be traceable to the Lean that made it." "The drawing library (`import PILean`)
  depends on Lean's `Init` and `Std` only (no Mathlib), so any Lean program can use it. The one module that
  needs more, `PILean.Trust.Attr` (the attribute `@[figure]` and the build-time checks), imports `Lean`;
  `import PILean` does not import it, and only code that uses the attribute or the checks does."
- "Theorems tying a figure to its Lean object: a plot of an exact function on the rationals (the plotted
  points are exactly its values on a stated grid; nothing is proved between two samples), a data plot
  (the points are the input list), a graph (nodes and edges are the relation and the layout has one
  route per edge) and an animation (frame `i` is the drawing at `i / fps`). The theorems are about exact
  numbers and lists; the step from them to pixels is floating point and tested, not proved".
- Trust model: "PILean treats what it is given as untrusted ... every loop is bounded by its input";
  "reading a PNG of `n` bytes holds at most the input, the image data (at most `n` bytes) and two
  buffers whose sizes together are at most `Limits.maxBytes` (512 MiB) ... and its work is linear in
  those sizes; a zlib stream is measured before its output is allocated"; "The command-line tools read
  only regular files, follow no symbolic link below the folder they are given".
- `docs/TRUST.md`: `figure_proves fig thm` "is an error, so the module does not build, unless `thm` is a
  theorem, depends on no `sorry` and on no axiom other than `propext`, `Classical.choice` and
  `Quot.sound`, and its statement names the figure itself", and "A link is a pointer from a picture to
  a statement to read, not a certificate that the picture is correct."

## 2. Building and running the tests

The README's own commands (Lean toolchain from `lean-toolchain`):

```
lake build --wfail
lake test
```

`lake test` runs the named checks (colour, geometry, paths, SVG, ticks, PNG and DEFLATE with mutated
files, image operations, rasteriser, LZW, quantiser, animated-image codecs, graph layouts), the bounded
checks of readers, layout and tools in child processes (`PILeanTest/Bounds.lean`, `PILeanTest/Tools.lean`),
and compares each gallery figure's SVG and PNG with `examples/` byte for byte. Expected: both pass.

Checks against tools on a Mac (from the README; `sips` is macOS-only, `dot` optional):

```
lake exe pilean-test --png-out /tmp/pilean-png && python3 -I tools/png-check.py scratch /tmp/pilean-png
lake exe pilean-test --compare-out /tmp/pilean-cmp && python3 -I tools/compare-render.py /tmp/pilean-cmp
lake exe pilean-test --anim-out /tmp/pilean-anim && python3 -I tools/anim-check.py /tmp/pilean-anim
lake exe pilean-test --bench
lake exe pilean-test --graph-bench
lake exe pilean-test --graph-quality /tmp/pilean-graphs && python3 -I tools/graph-compare.py /tmp/pilean-graphs
lake exe pilean-test --graph-quality-files PILeanTest/graphs /tmp/pilean-graph-files && python3 -I tools/graph-compare.py /tmp/pilean-graph-files
```

The optional packages are separate Lake packages in their own folders: `mathlib/` (requires Mathlib; a
large download, ask the operator first) and `leantex/` (requires LeAnTeX). `verso/` holds a Verso
integration and its manual. The core needs none of them.

## 3. Where to start

| File | Why |
|---|---|
| `README.md`, `docs/PROOFS.md`, `docs/TRUST.md` | the claims: what is proved, tested, trusted |
| `PILean/Trust/Attr.lean` | `@[figure]`, `figures%`, `figure_proves`: `ruleStatement`, `statementNamesFigure`, `figureTheoremProblem?` |
| `mathlib/PILeanMathlib/Examples/Sine.lean`, `SineFigure.lean` | the one figure with a real-number bound, and the rule's negative test |
| `PILean/Exact.lean`, `PILean/Plot/Exact.lean`, `PILean/Graph/Spec.lean`, `PILean/Graph/Proofs.lean`, `PILean/Anim/Proofs.lean` | the theorems tying figures to objects |
| `PILeanTest/Axioms.lean`, `PILeanTest/ProvedExamples.lean` | the axiom check; the four gallery pictures that have a theorem, each with its theorem and an `example` beside it |
| `PILean/Trust/Verify.lean`, `Build.lean`, `Manifest.lean`, `Fingerprint.lean`, `Files.lean`, `Provenance.lean` | `pilean-build --check`, `pilean-verify`, the source record |
| `PILean/Svg/Inert.lean` | `Svg.isInert`: "an SVG runs no script and loads nothing" |
| `PILean/Png/` (with `Inflate.lean`, `Types.lean` `Limits`), `PILean/Anim/Frames.lean` `Limits` | readers of untrusted files |
| `PILean/Graph/Dot.lean` (`Dot.Limits`), `PILean/Graph/Layered.lean` | the DOT reader and the layout's work budgets |
| `PILeanTest/Bounds.lean`, `PILeanTest/Tools.lean`, `PILeanTest/GraphRoutes.lean`, `PILeanTest/GraphOrder.lean` | the bounded and property tests |

Also `docs/DESIGN.md` "Graph layout" (phases, bounds, the comparison with Graphviz's `dot`) and
`THIRD-PARTY.md`.

## 4. Questions, by stakes

### A. What a figure's theorem establishes

A1. `docs/TRUST.md` "The rule, exactly" admits that a statement naming the figure and saying nothing of
substance passes (`fig = fig`, an unused hypothesis, `match fig with | _ => P`, `(fig, P).2`, and so on).
Given that, is the README's wording ("Theorems tying a figure to its Lean object") and any place that
shows a theorem beside a picture stronger than the rule? Find a statement that passes and that a careful
reader of the documentation would take as being about the figure while it is not, beyond the shapes the
document already lists.

A2. Is the axiom part of the rule complete? Can a linked theorem rest on `sorryAx` or another axiom
reached through an instance, an auxiliary definition, `@[implemented_by]`, `opaque`, or a declaration
added without the kernel (`debug.skipKernelTC`, `addDecl` from a `run_cmd`)? Is `decide +kernel` (used in
`Sine.lean`) treated correctly?

A3. Is the constant `figure_proves` checks the one whose pixels `pilean-build` renders and whose record
the file carries? Can a theorem be linked to one figure while the file shown is produced by another
(a different `ToOutputs` instance, a figure redefined in a later module, a namespace clash)?

A4. For each theorem listed in `docs/PROOFS.md` "What is proved": is it about the function the library
calls when it draws, not a copy or a function a caller does not use? In particular, "that every edge of
the input has one route is proved for `Graph.layout` only": which layout do the gallery and the
documented consumers call (`layoutPacked`, `mirror`, `toWebSvg`)? Is any proved property presented as
covering them?

A5. `sineFigure_spec` and the sine figure: is the theorem true to its docstring and to the gallery's
description in `examples/README.md` ("the polyline through those exact samples is vertically within
`δ = 1/2000` of the graph of the real sine")? The samples are of a Taylor polynomial; the bound is on the
exact polyline, not the drawn pixels. Is that visible wherever the picture is shown?

A6. The axiom check (`PILeanTest/Axioms.lean`): it is said to cover every declaration of the library and
of the test modules the driver imports "without a list of names", and `lake test` "checks that no file of
the library is left out". Plant a module with an axiom or a `sorry` that the check misses.

### B. Traceability and its checkers

B1. `docs/TRUST.md` "What the answers establish". Try to make `pilean-verify DIR` exit 0 on a directory
whose files are not what its manifest lists: symbolic and hard links, a file replaced between `lstat` and
`open` (the document names this window; is it reachable by the directory's author alone?), names that
differ only by case or Unicode normalisation on a case-insensitive file system, nested folders, hidden
files, a manifest naming a path with `..`.

B2. `pilean-build --check`: is the rendering deterministic as claimed (same bytes on every run and
machine)? The rasteriser "computes coverage in integers ... the outlines themselves are computed in
floating point", and `Float.sin` is the platform's. Is "the same outlines give the same pixels on every
machine" stated with its real scope?

B3. `pilean-info` and the source-record reader: hostile records (huge, nested, control characters,
terminal escape sequences in printed text). Does the output stay escaped and bounded?

### C. Untrusted input and bounded work

C1. PNG: find a file of n bytes that makes the reader hold more than the README's stated memory, or work
superlinear in it; a zlib bomb that allocates before it is refused; an Adam7, palette or 16-bit case that
escapes a cap.

C2. GIF and APNG (`Anim.readGif`, `Anim.readApng`): frame counts, frame sizes, disposal and blend modes,
LZW code-size edge cases. Bounded as stated?

C3. The DOT reader (`Dot.Limits`) and the graph layout's budgets (`layerWork`, `coordinateWork`,
`maxLayoutNodes`): find a graph within the limits whose layout takes far longer or more memory than
the stated phase bounds in `docs/DESIGN.md` allow (dense graphs, many clusters, deep nesting, long
edges, labels).

C4. SVG output: text in figures is escaped and element and attribute names are checked. Find a label,
title, class, id or URL that produces markup, an event handler, a script, or an external load in the
SVG, or in the web SVG of `Layout.toWebSvg`.

C5. `Svg.isInert`: find an SVG it accepts that runs script or loads a resource in a browser (`<style>`
with `@import` or `url()`, `xlink:href` or `href` to external or `data:` URLs, `<foreignObject>`,
`<animate>` or `<set>` targeting `href` or an event attribute, entity declarations, CDATA, namespaces,
case variants).

C6. Are the limits in `PILeanTest/Bounds.lean` tight enough that a real violation would fail the test,
and do its inputs include the worst cases you found?

### D. Graph layout claims

D1. Reproduce the table in `docs/DESIGN.md` "Graph layout" with its documented commands. Are the ratios
against `dot` computed fairly (the document notes `dot`'s area leaves out cluster boxes; anything else)?
Are the recorded `dot` numbers (`PILeanTest/graphs/dot-recorded.tsv`) reproducible with the stated
Graphviz version?

D2. `assignLayers_lt` holds "by construction" through a repair pass, and a test checks that the pass
changes nothing on the measured graphs. Is that test strong enough to support "the layers you see are
the simplex's own"?

### E. Dependencies, licences, documentation

E1. "The drawing library (`import PILean`) depends on Lean's `Init` and `Std` only ... `PILean.Trust.Attr`
imports `Lean`; `import PILean` does not import it" (`docs/TRUST.md` says it is the only part that
imports `Lean`; `PILeanTest/Axioms.lean` has a check on the import lines). Check every import reachable
from `import PILean` and the lakefile, and every module outside `PILean/` that imports `Lean`. Is the
README sentence, and the same claim in `docs/DESIGN.md`, `lakefile.lean` and the package READMEs, exactly
true? Is the test able to fail?

E2. `THIRD-PARTY.md` says no Pillow code is used. Is anything ported from another library (Graphviz,
zlib, a GIF encoder, colour tables) without a notice?

E3. **Give a list of every statement in `README.md`, `docs/` and the manual's sources (`manual/`) that is stronger than what the code, the
tests and the proofs support**, with file and line.

## 5. The manual

`manual/` is a Lake package that builds a Verso site (Verso is the Lean documentation tool) from Lean
sources: the manual is itself a Lean program. Review it as a document a newcomer would use and as a
set of claims, and review the machinery that is meant to keep it from drifting away from the code.

**What it is and how to build it.** From the README's "Manual" section:

```
cd manual
lake exe pilean-manual --output _out
```

then open `_out/html-multi/index.html` through a local web server (the pages use paths from the site's
root), for instance `python3 -m http.server --directory _out/html-multi`. `lake test` in `manual/`
checks that every module has its page (`lake exe pilean-manual-pages --check`), that every public
declaration of the core is documented or on the manual's allow-list, and a generated site (it exits 0;
every module has its page; every SVG figure passes `PILean.Svg.isInert`; no page names a path of the
machine it was built on). The first build fetches pinned Verso dependencies and builds them, which is a
large download: ask the operator before running it, and if you do not, review the sources and say so
under **Not reviewed**. The workflow `.github/workflows/manual.yml` builds the manual and uploads the
site as an artifact; it runs only when started by hand and has not been run on GitHub. The site is not
published anywhere.

**Parts** (sources in `manual/PILeanManual/`):

- Getting Started (`GettingStarted.lean`): adding PILean to a project, a first plot, a first PNG.
- Guide (`Guide/`): colours and styles; the canvas and paths; plots (every kind of series, axes,
  panels, data that does not fit); graphs and layout (including "Compared with Graphviz"); animations;
  raster images, writers and readers of untrusted files; text engines; optional packages.
- Trust and Proofs (`Trust/`): source records; builds, fingerprints and checks (`pilean-build`,
  `pilean-verify`); what a picture proves (the four kinds of theorem, linking with `figure_proves`,
  where floating point begins, what is tested, what is trusted, the real-number bound of the optional
  package).
- API Reference (`Api.lean`, `Api/`): one page for each of the core's 90 modules, listed by folder in
  one list, made from the docstrings when the manual is built; a page
  for what the reference covers (`ApiCoverage.lean`).
- A list of all figures (`{figure_list}` in `PILeanManual.lean`).

**What is meant to keep it true.** Examples are elaborated by the build and the result printed under
each is what the build printed (`leanResult` in `Meta.lean`). Pictures are drawn by PILean from the
declaration shown, light and dark, with a source line and, where the page names one, a theorem
(`proves := …`, accepted only under the rule of `figure_proves`). Theorem statements of the core are
shown with `{docstring …}`, that is, read from Lean. Names are checked references (`{name}`, `{api}`,
`{sourceFile}`). `#assert_standard_axioms PILean` runs in `Trust/Proofs.lean`. Coverage is checked in
`ApiScope.lean` and `ManualTest.lean`, with the one allow rule in `ApiAllow.lean` (`apiAllowList` is
empty; instances whose names Lean made up, beginning `inst`, are allowed without a docstring).

**Known gaps, so you need not rediscover them.**

- The package `pilean-mathlib` is not built by the manual (it would need Mathlib). Its theorem
  statements in the chapter "Plots Against the Real Numbers" are paraphrased from its documentation;
  only the names are checked, against the package's source text, by `{inSource …}`.
- The dark variants of the figures are generated and the tests check that their files are present and
  inert; they have not been checked by eye.
- The workflow has not been run on GitHub; the site is not published.

**Questions about the manual.** Cite the page (its title) and the source file.

M1. Accuracy. Does any sentence in "Trust and Proofs" (and in the "Proved and Tested" and "Compared
with Graphviz" sections of "Graphs and Layout") claim more than the code, the theorem statements or the
repository's own recorded measurements establish? Name the sentence and the source that falls short.
Is the floating-point caveat, and "samples, not graphs", stated wherever a reader could otherwise take a
picture beside a theorem as proved correct, including the captions under figures and the chapter on
plots? Is the comparison with Graphviz stated only as `docs/DESIGN.md` states its own measurements
(one run each, recorded numbers of one Graphviz version, a machine under load)?

M2. Can the checking machinery be fooled? In each case describe the input or edit that keeps the build
green while the page says something false, or say why you could not find one.

- Checked examples and printed results: can an example be written so that `leanResult` shows something
  other than what the displayed code does (hidden lines, `-show`, namespaces, `#eval` of a string
  literal as in the axiom check's label line)?
- Theorem statements pulled from Lean with `{docstring …}`, and the `proves` option of the figure
  directive: can a page show a statement that is not the one linked?
- The API coverage check (`ApiScope.lean`, `ApiAllow.lean`, `ManualTest.lean`): is "public" defined so
  that a declaration can escape it; can the one allow rule (a name made up by the compiler, in practice
  a last component beginning `inst`) cover an undocumented instance an author named by hand;
  does the count in the page and in `lake test` come from the same environment?
- `#assert_standard_axioms PILean`: what does it cover, and what does the manual say it covers
  ("every declaration of the modules `PILean.*`")? Is every core module reached from `PILean` and
  `PILean.Trust.Attr`?
- The page files check, and the `{sourceFile}` and `{inSource}` roles (which look for `theorem`, `lemma`
  or `def` followed by the name in the file's text).

M3. Completeness and usability for a newcomer. From "Getting Started" alone, can someone add the
library to a project, write a first plot, get an SVG or PNG file and know where to go next? Is the
order right; what is missing, misleading or assumed? Which public API (types, functions, options a user
will meet) is undocumented in the guide, or documented unhelpfully, or only in the reference?

M4. Examples. Are they idiomatic Lean and the intended way to use the library? Do they compile in a
fresh project the way a reader would write them (imports, `open`s, namespaces hidden by `-show`)?

M5. Presentation. Structure and navigation (the flat list of 90 API pages; cross-references), page
weight, the alt texts of figures (are they what a reader who cannot see the picture needs), light and
dark rendering, the page on narrow screens, anything a reader would find confusing.

## 6. What to send back

One Markdown file. For each finding: **severity** (S1 a wrong result shown as right, a stated bound that
does not hold, or unsafe output; S2 another defect; S3 wording), **where** (file and line at the commit
above), **what**, **reproduction** (commands or a minimal input; say **run** or **read**), and a one-line
suggested fix if you have one (for a finding about the manual, give the page title and source file in
place of file and line, and say whether you built it). Then the list asked for in E3, and a section **Not reviewed**: what you
did not reach and every command you could not run, with why.
