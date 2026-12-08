/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.Core.Buffer
import Ideil.Project.OwnSource
import IdeilGui.Native
import Ideil.Rt.Permit

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

-- A `{file}` of a Lean, C or Objective-C file is a link IDEiL's web tabs open; the manual's list
-- of those extensions must be the one the editor checks.
#guard IdeilManual.sourceExtensions == Ideil.Project.OwnSource.extensions

#doc (Manual) "The Manual and Its Checks" =>
%%%
tag := "arch-docs"
htmlSplit := .never
%%%

This manual is a Lean program. It is a Verso document in its own Lake package, {file}`manual/`,
that requires IDEiL by path and imports its modules. When the manual is built, it can check against
the code all that it says about the code. This chapter is about those checks, for each writer of a
page. The build is {file}`scripts/docs-build.sh` (stage `docs` of {file}`scripts/qa.sh`).
{file}`manual/Manual/Meta.lean` documents the markup that the manual adds to Verso.

{file}`scripts/docs-publish.sh` publishes the site to GitHub Pages, on the branch `gh-pages`. The
script runs only when the working tree is clean and HEAD is `origin/main`. It runs the build and its
checks. Then it refuses an address from the server's root or out of the site, because the site
is below `/IDEIL/`.
It also refuses a `file:` address and a path of this machine. It stamps its copy of the site with
the build identity ({ref "this-build"}[This Build]) through {file}`scripts/identity.sh`. Thus the
foot of each page names the commit. It commits the site with a `.nojekyll` file and pushes the
commit.

# What a Page Can Refer To
%%%
tag := "arch-docs-refs"
%%%

Each of these forms makes the build fail when what it names no longer exists. Thus a rename in the
code cannot leave a stale name on a page:

* `{name}` with a declaration in backticks: a Lean constant of the imported modules, linked to its
  entry in the API reference
* `{api}` with a module in backticks: a module with a page in the API reference
* a `lean` code block, elaborated when the manual is built, and a `leanOutput` block that must
  match its output
* `{declSource N}` and `{declSig N}` (below): the code of a declaration itself
* `{file}`, `{env}` and `{cfun}` (below): a path, an environment variable or a C function.

Plain backticks are for all other text: keys, values, syntax, and commands typed in a shell. The
ratchet (last section) counts the plain spans that can be one of the checked forms.

# Excerpts of the Code
%%%
tag := "arch-docs-excerpts"
%%%

`{declSource N}`, on its own line, shows the command that defines `N`, as it is in the source. The
highlight and the hovers are the same as in the editor. For example, the link rule for the own
source of IDEiL:

{declSource Ideil.Project.OwnSource.relOk}

`-docstring` leaves out the docstring. `(fields := "…")` keeps only the named fields of a
structure, or constructors of an inductive type, with `…` for each run of the others. Here is
{name}`Ideil.Core.Buffer` with two of its three fields
(`{declSource Ideil.Core.Buffer -docstring (fields := "lines cursor")}`):

{declSource Ideil.Core.Buffer -docstring (fields := "lines cursor")}

`{declSig N}` gives the signature alone, up to the `:=`, `where` or `|` that starts the body. On its
own line it is a block. In a sentence, with the name in backticks, it is inline, as in
{declSig}`Ideil.Project.OwnSource.resolve`.

The code comes from the `highlighted` module facet of SubVerso. This facet elaborates a module
again, and writes each of its commands as JSON: range, kind, the names that it defines, and
highlighted code. The docs build runs the facet for each module that the manual quotes, before it
builds the manual. The element finds the command with the declaration lookup of SubVerso. It looks
by name, then by the position that Lean records, then by the enclosing name. Thus a field of a
structure leads to the structure.

Three rules keep an excerpt equal to the code:

* When the page is built, the element compares the command exactly with the text of the source
  file at the range that Lean records now. This is `Lean.findDeclarationRanges?` of the name,
  of its owner, or of a name that its command defines. Only blank lines and line comments can come
  before it. The element fails with "run the docs build" when the JSON is older, and when Lean
  records no range. The pure comparison is `commandMatches`.
* The docs build makes Lake elaborate the quoting pages again each time that a JSON changed. The
  reason is that Lake tracks the source and imports of a page, but not the files that its elements
  read.
* A page that quotes a module with no JSON yet fails, and leaves the name of the module for the
  docs build. The docs build builds it, and builds the manual one more time.

A name that does not resolve fails like `{name}`. A field that `(fields := …)` asks for and that
the structure does not have fails with the list of the fields that it has.

# Paths, Variables and C Functions
%%%
tag := "arch-docs-roles"
%%%

Three roles cover names that are not Lean declarations, each with its argument in backticks:

* `{file}`: a path that git tracks, relative to the repository root, such as
  {file}`Ideil/Project/OwnSource.lean`, or a directory such as {file}`tests/gui/`. A Lean, C or
  Objective-C file is a link that the web tabs of IDEiL open read-only, like the source locations
  of the API reference. An ordinary browser shows the path as text.
* `{env}`: a variable of the registry, such as {env}`IDEIL_SOURCE`. The registry is the rows of kind
  `env` in the "Settings and environment" section of {file}`docs/FEATURES.md`. The role links to
  {ref "environment"}[Environment Variables].
* `{cfun}`: a C or Objective-C function of the purity ledger, {file}`docs/PURITY.md`, such as
  {cfun}`ideil_net_listen`. The role links to the line of its definition.

Lake knows only the source and imports of a page. Thus the docs build keeps a stamp of what these
roles read: the two registries, the list of tracked paths, and the C sources. When the stamp
changes, it makes Lake elaborate the pages that use them again. A path counts as tracked after it
is committed or staged.

# The Ratchet on Plain Names
%%%
tag := "arch-docs-ratchet"
%%%

{file}`scripts/docs-ratchet.py` reads each hand-written page. It does not read the API reference,
the generated chapters or the Non-Lean chapter. It counts the plain spans in backticks that can be a
checked form:

* a variable of the registry
* a tracked path
* a function of the ledger with an underscore in its name
* a module with an API page
* a constant that IDEiL defines, written in full or as a dotted suffix of exactly one constant. A
  single word such as `update` is never counted.

The docs gate prints the totals. It fails when a chapter listed in {file}`manual/ratchet.tsv` has
more of a kind than its committed count. Only the work that moves a chapter to checked forms lists
it (`--add`) or lowers its counts (`--update`, which never raises a count). The script reports a
chapter that is not listed, but does not gate it. Thus an addition to such a chapter never makes
the gate fail. `--list` prints each countable span with its place.

# Figures
%%%
tag := "arch-docs-figures"
%%%

PILean draws each picture of the manual, other than the screenshots themselves, as a Lean value
when the manual is generated. PILean is the image library of the project, set to one revision like
LeAnTeX. These pictures are the architecture diagrams, the figures of the proved properties, and
the callouts over the screenshots of the User Guide. Each is a declaration with the attribute
`@[figure]` in {file}`manual/Manual/Figures/`. One place sets its look (colors for each theme, the
type faces of the manual, sizes): {file}`manual/Manual/Figures/Style.lean`. It uses the color
tokens of the manual itself and the teal, navy and gold of the brand (`IdeilArt.Brand`).

: The block

  The adapter of PILean for the Manual genre of Verso gives the block. This adapter is the package
  `pilean-verso-manual` in the `verso/manual` folder of PILean. At elaboration, it checks these
  items:

  * The declaration has `@[figure]`.
  * There is a text alternative.
  * With `proves`, the theorem is proved on the standard axioms, and its statement names the figure
    itself. This is the rule of PILean for `figure_proves`. The constant of the figure must occur
    in the statement after its `let`s and `have`s are replaced by their values and its
    beta-redexes are reduced. The block refuses a statement about a definition from which the
    figure is built.

  Thus the figure theorems of the manual start with the equation `fig = builder data`, proved by
  `rfl`. They state the value of each datum (`splitSizes = [520, 720, 960]`, …), and then continue
  about `data`. The check `#assert_figures_pinned` of PILean, run at the end of
  {file}`manual/Manual/Figures/Proofs.lean`, holds them to that. A statement that leaves a datum
  of the module open makes the build fail. The drawing functions of
  {file}`manual/Manual/Figures/ProofPics.lean` are their vocabulary, not stated and not proved.

  On the page, the block shows the light or the dark picture by the theme of the page (stylesheet
  only, no script). It also shows these items:

  * a numbered caption
  * the declaration with its file and line. This is a link that the web tab of IDEiL opens
    read-only, like the source locations of the API reference. The figure modules are part of the
    source of the app.
  * the fingerprint
  * "Linked theorem" with the linked theorem, when it is given.

  The link is a pointer to a statement about the figure for the reader to read. It is not a
  certificate that the picture is correct. The rule checks which names the statement contains and
  the axioms of its proof, not what the statement says. `:::drawn` puts a diagram on a page, and
  `:::annotated` puts a screenshot with its callouts and legend (`Manual.Figures.Legend`). The
  *Figures* page lists each figure with its files.

: The generator

  {file}`manual/Main.lean` runs the generator of Verso in `PILeanVerso.Manual.withFigures`. This
  function does these steps:

  * It renders the figures that the document uses.
  * It writes them below `-verso-data/pilean-figures/` with a manifest. Two builds write the same
    bytes, so the provenance hashes of the bundle do not change.
  * It refuses an SVG that is not inert: no script, nothing loaded.
  * It checks the folder after the site is written.

  Each figure also gets its own page below the figures page: its picture, standing, code and
  provenance. Each figure that the chapters link to a theorem (`proves :=`) has the matching
  `figure_proves` command after that theorem ({file}`manual/Manual/Figures/Proofs.lean`). The page
  records this as its standing.

: Drawn from the code

  A diagram reads the structure that it shows when its module is elaborated
  (`Manual.Figures.Data`):

  * The layer graph reads the real imports between the modules of IDEiL and the layer table
    {file}`scripts/layers.txt`.
  * The process picture reads the starts behind a permit (the callers of
    {name}`Ideil.Rt.Permit.spawn` and {name}`Ideil.Rt.Permit.run`) and the table of the other
    starts in {file}`LeanTests/Reach/Allow.lean`.
  * The trust picture and the states of the mark of a tab call the functions and enumerate the
    constructors that they show.

  Each diagram has a check that stops the build when the drawing and the code disagree. An example
  is a module without a layer, or a module that imports above it. Other examples are a start site
  that the picture does not place, and a callout whose target a shot no longer has. Lake tracks only
  the source and imports of a module. Thus {file}`scripts/docs-build.sh` elaborates the figure
  modules again when one of the files that they read changes.

: Proved properties

  A figure of the chapter *Proved Properties* draws a concrete instance, and calls the function
  that a theorem is about. It comes with a theorem of its own module (`<figure>_spec`). This
  theorem applies the theorem of the proofs package to exactly the values that the figure draws.
  The block links that theorem.

: Screenshots

  The scripted app writes the named targets of the frame of each shot next to it
  ({name}`IdeilGui.Native.writeShotTargets`). {file}`scripts/docs-shots.sh` keeps them as
  `manual/static/shots/<name>-<theme>.targets.txt`. A `Shot` puts its callouts, outlines and veil
  from those rectangles. Thus the next shots move the callouts with a layout change.

`lake exe ideil-figures-sheet OUT.png`, run in the package of the manual
({file}`manual/FiguresSheet.lean`), draws each figure on one contact sheet for review. It shows the
screenshots composed with their callouts in pixels.

# Testing
%%%
tag := "arch-docs-testing"
%%%

{file}`manual/tests/RoleChecks.lean` holds a broken use of each element: a renamed declaration,
field, file, variable and C function. It also holds checks of their pure parts. The docs build
elaborates it with `lake env lean`. It fails unless each broken use gives its error and nothing else
gives an error.

The self-test of the ratchet (`--selftest`, in stage `docs-selftest`) plants chapters. It checks the
count, the gate of only listed chapters, a rise that fails and a fall that passes. This chapter is
the positive case: it uses each element.

# Modules
%%%
tag := "arch-docs-modules"
%%%

The modules of the manual itself are not part of IDEiL, and have no API pages. Their module
docstrings explain them:

* `Manual.Meta`: the markup
* `Manual.Meta.Roles`: `{file}`, `{env}`, `{cfun}`
* `Manual.Meta.Excerpt`: `{declSource}`, `{declSig}`
* `Manual.Meta.Checks`: their pure part
* `Manual.ApiMeta`: the blocks of the API reference
* the modules of the figures: `Manual.Figures.Style`, `Manual.Figures.Pic`, `Manual.Figures.Data`,
  `Manual.Figures.Arch`, `Manual.Figures.Proofs`, `Manual.Figures.Shots` and
  `Manual.Figures.Legend`.
