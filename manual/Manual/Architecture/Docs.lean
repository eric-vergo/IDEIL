/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.Core.Buffer
import Ideil.Project.OwnSource
import IdeilGui.Raylib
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

This manual is a Lean program: a Verso document in its own Lake package, {file}`manual/`, that
requires IDEiL by path and imports its modules. Whatever it says about the code it can check
against the code, when it is built; this chapter is about those checks, for anyone who writes a
page. The build is {file}`scripts/docs-build.sh` (stage `docs` of {file}`scripts/qa.sh`), and the
markup the manual adds to Verso is documented in {file}`manual/Manual/Meta.lean`.

# What a Page Can Refer To
%%%
tag := "arch-docs-refs"
%%%

Each of these fails the build when what it names no longer exists, so a rename in the code cannot
leave a stale name on a page:

* `{name}` with a declaration in backticks: a Lean constant of the imported modules, linked to its
  entry in the API reference;
* `{api}` with a module in backticks: a module with a page in the API reference;
* a `lean` code block, elaborated when the manual is built, and a `leanOutput` block that must
  match its output;
* `{declSource N}` and `{declSig N}` (below): the code of a declaration itself;
* `{file}`, `{env}` and `{cfun}` (below): a path, an environment variable or a C function.

Plain backticks are for everything else: keys, values, syntax, commands typed in a shell. The
ratchet (last section) counts the plain spans that could have been one of the checked forms.

# Excerpts of the Code
%%%
tag := "arch-docs-excerpts"
%%%

`{declSource N}`, on a line of its own, shows the command that defines `N`, as it is in the
source, highlighted the way the editor highlights it and with the same hovers. The link rule for
IDEiL's own source, for example:

{declSource Ideil.Project.OwnSource.relOk}

`-docstring` leaves the docstring out, and `(fields := "…")` keeps only the named fields of a
structure, or constructors of an inductive type, with `…` for each run of the others. Here is
{name}`Ideil.Core.Buffer` with two of its three fields
(`{declSource Ideil.Core.Buffer -docstring (fields := "lines cursor")}`):

{declSource Ideil.Core.Buffer -docstring (fields := "lines cursor")}

`{declSig N}` gives the signature alone, up to the `:=`, `where` or `|` that starts the body: on a
line of its own as a block, or inside a sentence with the name in backticks, as in
{declSig}`Ideil.Project.OwnSource.resolve`.

The code comes from SubVerso's `highlighted` module facet, which elaborates a module again and
writes each of its commands (range, kind, the names it defines, highlighted code) as JSON. The docs
build runs the facet for every module the manual quotes before it builds the manual, and the
element finds the command with SubVerso's declaration lookup: by name, then by the position Lean
records, then by the enclosing name, so that a structure's field leads to the structure. Three
rules keep an excerpt equal to the code:

* when the page is built, the element compares the command with the source file's text at the
  range Lean records now (`Lean.findDeclarationRanges?` of the name, of its owner, or of a name its
  command defines), exactly: only blank lines and line comments may come before it; it fails with
  "run the docs build" when the JSON is older, and when Lean records no range (the pure comparison
  is `commandMatches`);
* the docs build makes Lake elaborate the quoting pages again whenever a JSON changed, since Lake
  tracks a page's source and imports but not the files its elements read;
* a page that quotes a module with no JSON yet fails, leaving the module's name for the docs build,
  which builds it and the manual once more.

A name that does not resolve fails like `{name}`; a field `(fields := …)` asks for and the
structure lacks fails with the list of the fields it has.

# Paths, Variables and C Functions
%%%
tag := "arch-docs-roles"
%%%

Three roles cover names that are not Lean declarations, each with its argument in backticks:

* `{file}`: a path git tracks, relative to the repository root, such as
  {file}`Ideil/Project/OwnSource.lean` or a directory such as {file}`tests/gui/`. A Lean, C or
  Objective-C file is a link that IDEiL's web tabs open read-only, like the API reference's source
  locations (an ordinary browser shows the path as text);
* `{env}`: a variable of the registry, the rows of kind `env` in the "Settings and environment"
  section of {file}`docs/FEATURES.md`, such as {env}`IDEIL_SOURCE`; linked to
  {ref "environment"}[Environment Variables];
* `{cfun}`: a C or Objective-C function of the purity ledger, {file}`docs/PURITY.md`, such as
  {cfun}`ideil_net_listen`, linked to the line of its definition.

Lake knows only a page's source and imports, so the docs build keeps a stamp of what these roles
read (the two registries, the list of tracked paths, the C sources) and makes Lake elaborate the
pages that use them again when it changes. A path counts as tracked once it is committed or staged.

# The Ratchet on Plain Names
%%%
tag := "arch-docs-ratchet"
%%%

{file}`scripts/docs-ratchet.py` reads every hand-written page (not the API reference, the
generated chapters or the Non-Lean chapter) and counts the plain spans in backticks that could be
a checked form: a variable of the registry, a tracked path, a function of the ledger with an
underscore in its name, a module with an API page, or a constant IDEiL defines, written in full or
as a dotted suffix of exactly one (a single word such as `update` is never counted). The docs gate
prints the totals and fails when a chapter listed in {file}`manual/ratchet.tsv` has more of a kind
than its committed count. Only the work that moves a chapter to checked forms lists it (`--add`)
or lowers its counts (`--update`, which never raises one); a chapter that is not listed is
reported and not gated, so an addition to such a chapter never fails the gate. `--list` prints
each countable span with its place.

# Figures
%%%
tag := "arch-docs-figures"
%%%

Every picture of the manual other than the screenshots themselves is a Lean value drawn by PILean
(the project's image library, pinned like LeAnTeX) when the manual is generated: the architecture
diagrams, the figures of the proved properties, and the callouts over the user guide's
screenshots. Each is a declaration with the attribute `@[figure]` in
{file}`manual/Manual/Figures/`; its look (colours for each theme, the manual's type faces, sizes) is
set in one place, {file}`manual/Manual/Figures/Style.lean`, from the manual's own colour tokens and
the brand's teal, navy and gold (`IdeilArt.Brand`).

: The block

  PILean's adapter for Verso's Manual genre (the package `pilean-verso-manual` in PILean's
  `verso/manual`) gives the block: at elaboration it checks that the declaration has `@[figure]`,
  that there is a text alternative and, with `proves`, that the theorem is proved on the standard
  axioms and that its statement names the figure itself (PILean's rule for `figure_proves`: the
  figure's constant occurs in the statement after its `let`s and `have`s are replaced by their
  values and its beta-redexes reduced; a statement about a definition the figure is built from is
  refused). The manual's figure theorems therefore begin with the equation `fig = builder data`,
  proved by `rfl`, state the value of each datum (`splitSizes = [520, 720, 960]`, …) and go on
  about `data`; PILean's check `#assert_figures_pinned`, run at the end of
  {file}`manual/Manual/Figures/Proofs.lean`, holds them to that (a statement that leaves a datum of
  the module open fails the build), with the drawing functions of
  {file}`manual/Manual/Figures/ProofPics.lean` as their vocabulary, not stated and not proved.
  On the page the block shows the light and the dark picture by the page's theme (stylesheet
  only, no script), a numbered caption, the declaration with its file and line (a link that
  IDEiL's web tab opens read-only, like the API reference's source locations; the figure modules
  ship with the app's source), the fingerprint, and "Linked theorem" with the linked theorem when
  given. The link is a pointer to a statement about the figure for the reader to read, not a
  certificate that the picture is correct: the rule checks which names the statement contains
  and the axioms of its proof, not what it says. `:::drawn`
  puts a diagram on a page and `:::annotated` a screenshot with its callouts and legend
  (`Manual.Figures.Legend`); the *Figures* page lists every figure with its files.

: The generator

  {file}`manual/Main.lean` runs Verso's generator inside `PILeanVerso.Manual.withFigures`, which
  renders the figures the document uses, writes them below `-verso-data/pilean-figures/` with a
  manifest (two builds write the same bytes, so the bundle's provenance hashes stay put), refuses
  an SVG that is not inert (no script, nothing loaded), and checks the folder after the site is
  written. Every figure also gets a page of its own below the figures page (its picture, standing,
  code and provenance), and every figure the chapters link to a theorem (`proves :=`) has the
  matching `figure_proves` command after that theorem
  ({file}`manual/Manual/Figures/Proofs.lean`), which is what the page records as its standing.

: Drawn from the code

  A diagram reads the structure it shows when its module is elaborated
  (`Manual.Figures.Data`): the layer graph the real imports between IDEiL's modules and the layer
  table {file}`scripts/layers.txt`; the process picture the starts behind a permit (the callers of
  {name}`Ideil.Rt.Permit.spawn` and {name}`Ideil.Rt.Permit.run`) and the table of the other
  starts in
  {file}`LeanTests/Reach/Allow.lean`; the trust picture and the states of a tab's mark call
  the functions and enumerate the constructors they show. Each has a check that stops the build when
  the drawing and the code disagree (a module without a layer or importing above it, a start site
  the picture does not place, a callout whose target a shot no longer has). Lake tracks only a
  module's source and imports, so {file}`scripts/docs-build.sh` elaborates the figure modules
  again when one of the files they read changes.

: Proved properties

  A figure of the chapter *Proved Properties* draws a concrete instance by calling the function a
  theorem is about, and comes with a theorem of its own module (`<figure>_spec`) that applies the
  proofs package's theorem to exactly the values it draws; the block links that theorem.

: Screenshots

  The scripted app writes the named targets of each shot's frame beside it
  ({name}`IdeilGui.Raylib.writeShotTargets`, kept by {file}`scripts/docs-shots.sh` as
  `manual/static/shots/<name>-<theme>.targets.txt`); a `Shot` places its callouts, outlines and
  veil from those rectangles, so a layout change moves the callouts with the next shots.

`lake exe ideil-figures-sheet OUT.png`, run in the manual's package
({file}`manual/FiguresSheet.lean`), draws every figure on one contact sheet for review, the
screenshots composed with their callouts in pixels.

# Testing
%%%
tag := "arch-docs-testing"
%%%

{file}`manual/tests/RoleChecks.lean` holds a broken use of each element (a renamed declaration,
field, file, variable and C function) and checks of their pure parts; the docs build elaborates it
with `lake env lean` and fails unless each broken use gives its error and nothing else does. The
ratchet's self-test (`--selftest`, in stage `docs-selftest`) plants chapters and checks the
counting, the gating of listed chapters only, a rise failing and a fall passing. This chapter is
the positive case: it uses every element.

# Modules
%%%
tag := "arch-docs-modules"
%%%

The manual's own modules are not part of IDEiL and have no API pages; their module docstrings
explain them: `Manual.Meta` (the markup), `Manual.Meta.Roles` (`{file}`, `{env}`, `{cfun}`),
`Manual.Meta.Excerpt` (`{declSource}`, `{declSig}`), `Manual.Meta.Checks` (their pure part) and
`Manual.ApiMeta` (the API reference's blocks), and the figures' modules `Manual.Figures.Style`,
`Manual.Figures.Pic`, `Manual.Figures.Data`, `Manual.Figures.Arch`, `Manual.Figures.Proofs`,
`Manual.Figures.Shots` and `Manual.Figures.Legend`.
