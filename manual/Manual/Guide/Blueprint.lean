/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Manual.Figures.Legend
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Blueprints and Web Tabs" =>
%%%
tag := "blueprint"
htmlSplit := .never
%%%

A *blueprint* is the mathematical companion of a formalisation: a document with the definitions,
statements and proofs in ordinary mathematical language, their dependency graph, and for every
node a link to the Lean declaration that formalises it. IDEiL works with blueprints written in
Verso with [VersoBlueprint](https://github.com/leanprover/verso-blueprint): it builds the site with
`lake exe vbp build`, serves it from inside the editor, and shows it in a tab beside your code,
with links in both directions. A project has a Verso blueprint when it has a `BlueprintMain.lean`
or a `VbpMain.lean`, or VersoBlueprint among its dependencies; a `blueprint/` folder alone is not
one. A `blueprint/` folder in [leanblueprint](https://github.com/PatrickMassot/leanblueprint)'s
layout (a `src/web.tex`, `src/plastex.cfg` or `src/content.tex`, or TeX with `\lean{…}` macros) is
a *LaTeX blueprint*: IDEiL recognises it but does not build it, and its Blueprint commands open the
site generated from the project's build instead ({ref "blueprint-generated-site"}[A Site for Any
Project]).

The same web tabs show this manual, documentation pages and any other web page.

# Opening the Blueprint
%%%
tag := "blueprint-open"
%%%

{cmd}[Blueprint: Open] ({menu}[Blueprint ▸ Open], or the Blueprint button of the activity bar, or a
click on the status bar's `▤ blueprint` when the bar is shown) shows the project's blueprint in a
web tab:

* if the site has been built and is up to date, it opens at once, without running Lake or
  `vbp` at all;
* if it has been built but the sources changed since, the existing site opens at once, a small
  banner on the page says it is stale, and a rebuild starts in the background (see below);
* if it has never been built, IDEiL builds it first (the output in the panel's Build tab) and
  opens it when the build has finished.

The site is served on your machine only (`http://127.0.0.1:<port>/<token>/`, where the token is a
random string that changes each time IDEiL starts serving the site, so other web pages cannot find
it), by IDEiL itself, so no other program needs to run; the blueprint and this manual can be open
at the same time.
Opening again reuses the blueprint's tab.

:::annotated IdeilManual.Figures.Shots.blueprintTab
A blueprint open in a web tab: the site's own navigation on the left of the page, the slim row
with the history buttons and Lean above it.
:::

{cmd}[Blueprint: Build and Serve] instead runs VersoBlueprint's own preview server
(`lake exe vbp build --serve`), with its output in the Build tab; {cmd}[Blueprint: Open in Web View]
and {cmd}[Blueprint: Open in Browser] show the served site in a web tab or in your web browser
(starting the server first when none runs), and {cmd}[Blueprint: Stop Server] ends it.

In the terminal editor the blueprint opens in a small viewer window when you work at the Mac, and
in your browser otherwise (over SSH, for instance); see {ref "tui-web"}[Web Pages].

# Keeping the Blueprint Fresh
%%%
tag := "blueprint-freshness"
%%%

IDEiL fingerprints everything a blueprint build depends on: the toolchain and the manifest (every
dependency's version), the lakefiles, the generator, and every Lean file of the project that the
blueprint imports, one fingerprint per chapter. Comparing the fingerprint with the one the site was
built from says whether the site is *fresh* or *stale*, and which chapters changed; for an
unchanged project the check reads no file at all. The status bar's blueprint item shows the result:
`fresh`, `stale: Cayley, Main` (the chapters that changed), or `building`; with the bar hidden, a
stale site puts the number of stale chapters on the Blueprint button of the activity bar, whose
hover says the state, and no badge means the check found nothing stale.

: Rebuild on save

  While the blueprint is open, saving a Lean or Lake file checks again two seconds later (another
  save restarts the wait) and rebuilds when the blueprint went stale. A save during a build is
  remembered and checked when the build ends; builds never overlap.
  {cmd}[Blueprint: Toggle Rebuild on Save] turns this off and on; the choice is saved
  (`blueprintAutoRebuild`).

: After a rebuild

  Every blueprint tab whose page changed reloads and keeps its scroll position; pages that did not
  change are left alone. A failed rebuild keeps the old site and says `rebuild failed`.

: By hand

  {cmd}[Blueprint: Build] builds when the site is stale (and does nothing when it is fresh);
  {cmd}[Blueprint: Rebuild (force)] always builds. {cmd}[Build: Cancel] stops a build. While the
  site is stale or building, a click on the status item opens a menu with the stale chapters,
  {menu}[Rebuild Now], {menu}[Rebuild (force)], {menu}[Cancel Build], {menu}[Open] and the
  rebuild-on-save switch.

: Fast rebuilds

  When the project's VersoBlueprint supports it, IDEiL keeps one *resident* build session per
  project and sends every rebuild to it, so a change to the prose of one chapter rebuilds in a
  couple of seconds instead of the half minute a full build can take; IDEiL prepares the chapter
  you are editing ahead of time. The output is the same as a full build's. With a VersoBlueprint
  that has no resident mode, each rebuild runs `vbp build` as before. A session holds the
  blueprint's environments in memory (several gigabytes for a large project), so it ends after 20
  minutes without a build; the next build starts a new one.

# From Code to Blueprint and Back
%%%
tag := "blueprint-navigation"
%%%

: Reveal in Blueprint

  {cmd}[Blueprint: Reveal in Blueprint] (also in the text's context menu) opens the blueprint at
  the node of the declaration at the cursor — the innermost declaration of the outline, with its
  namespaces, or the name under the cursor.

: From a node to its declaration

  Each node's Lean link opens its declaration in the editor (in the other editor group when the
  editor is split, so the blueprint stays visible); a link to a source position opens that place.
  A `lean:` link acts only when you click it (a page cannot follow one by itself), and only on
  files inside the project and its packages: a link to a path outside them does nothing.

: From the dependency graph

  A click on a node of the *Dependency Graph* page opens the node's view over the graph: its
  informal statement on the left and its Lean declarations on the right, with their source,
  hovers and status; a node without a statement shows its Lean side alone, at full width. Its
  links go to the nodes it uses and that use it. The page's address names the open node, so the
  web tab's *Lean* button opens that node's declaration, and its *open in editor* link does too.
  A node's border shows its statement's status and its fill its proof's; the colours follow the
  page's light or dark appearance, and the graph's legend and the *Blueprint Summary* page use the
  same ones.

  The graph is laid out and drawn when the site is built, not in the page: the generator draws
  every view in each of the four directions (top to bottom, bottom to top, left to right, right to
  left), with a layered layout written in Lean, so the page shows its first drawing as soon as it
  loads and needs no layout program, graph library or WebAssembly. The wheel zooms about the
  pointer, a drag pans, two fingers pinch, and a double click zooms in; with the drawing focused,
  `+` and `-` zoom, the arrow keys pan and `0` goes back to the first view (pressed there, it shows
  the whole drawing). *Graph options* switches the direction and whether separate parts of the
  graph are packed side by side. A large graph starts at the smallest size at which its labels can
  be read. A node's *neighbourhood* (the nodes within one to three hops of it) is a drawing of its
  own too; the site leaves out the neighbourhoods of more than 150 nodes, and stops drawing them
  once they take 192 MiB in all, so on a very large project some are not drawn: the page then says
  so in a notice under the controls (or shows the other direction's drawing when that one was
  drawn). The algorithms (cycle removal, network-simplex layers, crossing reduction, coordinates,
  edge routes, packing) and their measured comparison with Graphviz's `dot` are described in
  PILean's design notes, section "Graph layout"
  (<https://github.com/eric-vergo/PILean/blob/main/docs/DESIGN.md>), and the table for blueprint
  graphs in the verso-blueprint fork's manual, "How the graph is laid out"
  (<https://github.com/eric-vergo/verso-blueprint/blob/v4.36.0/doc/MANUAL.md>).

: Chapter pages

  On a site built with VersoBlueprint's side-by-side layout, each node shows its statement on the
  left and its Lean declarations on the right. Each node has its own thin divider between
  the two columns, as tall as the node, with space between one node and the next; a narrow tab
  stacks the columns instead.
  *Proof \[show\]* opens the prose proof and the Lean proof together; a node with only a Lean
  proof keeps its own *Lean proof \[show\]*. The node a link brought you to is tinted.

: Figures

  A site that shows PILean's pictures (PILean's `pilean-verso` package) draws each figure in the
  page's light or dark style, which follows IDEiL's theme while the page's theme control is on
  *Auto*. The *Source* and *Theorem* names under a figure open the declaration that made the
  picture and the theorem linked to it (a statement about the figure to read, not a certificate
  of the picture); an image tab on one of the site's generated pictures shows the
  same declaration on its bottom row (see the status bar section of the window chapter).

These links need the project's VersoBlueprint to write them into its pages; with a site from a
VersoBlueprint that does not, Reveal still finds nodes through the site's manifest.

# Ready to Prove
%%%
tag := "blueprint-ready"
%%%

{cmd}[Blueprint: Ready to Prove] opens the blueprint's own *Ready to Prove* page, when the site
has one: the nodes whose dependencies are all done, so that they can be worked on next.

# Project Stats
%%%
tag := "blueprint-stats"
%%%

*Project Stats* is the page to read first in a project you do not know: what the project is, its
headline result, how far along and how big it is, whether it builds and what its Lean code rests
on, all on one page. Each sentence on it says what was looked at and no more;
{ref "marks"}[What IDEiL's Marks Mean and Do Not Mean] explains the words. Every site that the
project's VersoBlueprint generates has it when that
VersoBlueprint is IDEiL's fork; an upstream VersoBlueprint has no such page. It is the last entry
of the site's own table of contents, the bar on the left of the page, after the dependency graph
and the summary. There is no IDEiL menu entry for it: it is part of the site. It ends with a link
to the *Blueprint Summary*, which has the detailed breakdown.

The numbers are computed when the site is built, by the generator, from the project's files and
from the Lean environment the blueprint is generated from. IDEiL computes none of them; it builds
and serves the site as it does every other page.

## What the Page Shows
%%%
tag := "blueprint-stats-sections"
%%%

: Identity

  The project's name and description: the first heading and the first paragraph of prose of its
  README (the blueprint's title, else the Lake package's name, when the README has no heading
  or one that names no project, such as "Readme"). Its licence: the licence
  file at the project's root, named by its SPDX identifier when the text is one the generator
  knows (`Apache-2.0` for Rokicki's constant), or *No license file*. The Lean version from
  {file}`lean-toolchain`. The packages the project requires directly, each with the revision its
  lakefile asks for and the commit {file}`lake-manifest.json` locks (`mathlib v4.36.0 · fc4f59e`).
  Then the sentence "This page reports on one build, made with Lean v4.36.0 and the package
  revisions above. No other toolchain or revision was checked.": a site made from a port of a
  project reports on the port. The links of the site's sidebar, such as the repository.

: Headline result

  The main theorems, from the project's Comparator challenge
  ({ref "blueprint-stats-headline"}[below]). A project without a challenge gets one line in place
  of the card, saying that a challenge would add one.

: How far along

  Three sentences, then a bar. How many nodes are theorems and how many definitions (`58 nodes:
  46 theorems, 12 definitions`). How many of each are *Lean complete*, which means that the
  node's Lean declarations, with everything they use, contain no `sorry` (`46 of 46 theorems, 12
  of 12 definitions`); a definition is never called proved, and the count says nothing about
  axioms or about any second checker. How many nodes have an informal statement, followed by "No
  tool has checked any of them against the Lean statements"; a site without statements says
  "Informal statements: none. Every node shows its Lean code alone." The bar shows the nodes by
  the status the dependency graph fills them with (*Lean complete, dependencies too*, *Lean
  complete, a dependency is not*, *Lean code incomplete*, *ready to formalize*, *not ready*) with
  the count of each; then a link to *Ready to Prove* with its count when the site has that page,
  and a table with one row per chapter, in the chapters' order.

: How big

  The Lean files under the project's root (outside `.lake`) and their lines, split into code,
  comment and blank lines: docstrings and nested block comments count as comment, and a last line
  without a final newline counts, so the total can be one more than `wc -l` says. The
  declarations of the project's own modules by kind (theorems, definitions, instances,
  structures, classes, inductive types, axioms, opaque constants), without the declarations Lean
  generates. The blueprint's nodes by kind, the chapters that have nodes, and the dependencies
  between nodes, split into uses in statements and uses in proofs.

: Does it build

  How many of the Lean files are compiled, either imported by the site (their modules are in the
  environment the blueprint is generated from) or built by another target of the project (Lake
  has written their `.olean` into the project's build folder); the nodes' Lean declarations with
  a `sorry` of their own; and, by name, the Lean files on disk that are in no build, often files
  the lakefile forgot. *Compiled* means that the build output is there, not that it is current.

: What the Lean code rests on

  The nodes whose Lean declarations rest on more than Lean's standard three axioms: a `sorry` of
  their own, a `sorry` through a declaration they use, an axiom other than `propext`,
  `Classical.choice` and `Quot.sound`, or the result of compiled code (`native_decide`); then
  the Lean names that nodes refer to but that do not exist, and the references to labels that no
  node has. Each row gives its count and links its nodes. The axioms are the ones `#print axioms`
  reports for each declaration, classified as in the node view
  ({ref "blueprint-navigation"}[From the dependency graph]).

: What this page reports, and what it does not

  Seven short entries: what *Lean complete* means, what is drawn green, the kernel replay and the
  check mark on a node, the axioms, the headline's *Lean statement proved*, the one build the page
  is about, and
  what no tool checks:
  that a Lean statement says what an informal statement, a docstring or a manuscript says. The
  notes elsewhere on the site link here (*What this means*), and in IDEiL the entry *More in the
  viewer's guide* opens {ref "marks"}[the manual's page on the marks].

The bars use the dependency graph's status colours, and each status also has its own pattern and
its count written out, so colour is never the only signal. The page follows the site's light or
dark appearance and fits a phone's width. Its bars, patterns and counts are plain HTML and CSS
and need no script; the page carries the site's common scripts (search, the theme switch) like
every other page.

## The Headline and the Comparator Challenge
%%%
tag := "blueprint-stats-headline"
%%%

The Project Stats page has one headline band for each of the project's *Comparator challenges*,
each titled by its challenge's name. A challenge is the
convention `lake comparator` checks: a *challenge module* states each main theorem with `sorry`,
together with every definition its statement needs, and a *solution module* declares the same
theorems with the same statements and proves them. A reader then has to read only the
challenge's few lines to know which Lean statement was proved. For each theorem a band shows,
in this order: the verdict; the Lean statement as the challenge writes it; the axioms of the
solution's proof; the challenge's docstring, under the caption "Docstring in the challenge (not
checked against the Lean statement)"; and the author's claim about a paper, when the project has
one ({ref "marks-claims"}[Saying Which Result a Declaration Is Meant to State]). On a written
blueprint a link "This site's Theorem 6.1" leads to the theorem's node: the number is the
blueprint's own. Beside "Lean statement proved" the axioms line reads "Axioms of the solution's
proof", with "no axioms" or "the standard axioms of Lean's logic only"; beside any other verdict
it reads "Axioms of the solution's proof, as the build reports them, not confirmed by the kernel
checkers", with "none reported" or "only the standard axioms of Lean's logic reported", so that
it is not read as a finding. The verdicts:

: Lean statement proved

  The solution has the same Lean statement; its proof uses no `sorry`, directly or through what
  it uses; it uses no axiom the challenge does not permit (the `permitted_axioms` of the
  challenge's `comparator.json`); and the kernel replay checked the theorem
  with every constant it depends on, in the project, in its dependencies and in Lean's own
  library, and both of its checkers, `con-leche` and `con-ron`, accepted it. A line under the
  verdict names the two checkers.

: Not accepted: a kernel checker rejected this build

  The three conditions hold and the kernel replay rejected the build: one checker or both
  rejected it and neither accepted. The card shows the checkers' messages, which name the
  declaration, in the error colour, and says that the replay covers the whole build: a checker
  stops at the first declaration it rejects, so the rejection stands against every theorem
  judged on the site, also one whose proof does not use the rejected declaration.

: Not accepted: the two kernel checkers disagree on this build

  One checker accepted the build and the other rejected it. That counts as a rejection: the
  card names which accepted and which rejected, and shows the rejecting checker's message.

: Same Lean statement as the challenge; not checked by the kernel replay; it rests on an axiom …

  The three conditions hold as the compiled files report, but the theorem rests on an axiom
  outside Lean's standard three, named in the verdict. Both checkers decline an export that uses
  such an axiom, so the theorem is not exported and not checked, and it is not shown as proved;
  this holds also when the challenge permits the axiom. The rest of the project is still
  checked.

: Same Lean statement as the challenge; no sorry; permitted axioms …

  In full: "Same Lean statement as the challenge; no sorry; permitted axioms: as the compiled
  files report, with no verdict of a kernel replay" when a replay was started and stopped (at a
  limit of time or memory, or on an error), and "…, not replayed by a kernel" when nothing was
  replayed (the project's Lean ships no `con-leche` or `con-ron`, an export over its size limit,
  switched off, a site built without a replay, or a theorem the replay did not cover); the line
  under the verdict says which.

: Not a theorem in the challenge

  The challenge declares a judged name as a definition; only a theorem is judged as proved.

: Same Lean statement as the challenge; the proof uses sorry

  The statement matches; the proof is not finished.

: Same Lean statement as the challenge; the proof rests on an axiom …

  The statement matches and there is no `sorry`, but the proof uses an axiom that is not
  permitted; the verdict names it.

: Lean statement differs from the challenge

  The solution's theorem, or a definition of the challenge that its type uses, is not declared
  the same way; the card names the first declaration that differs.

: Not in the solution

  The solution declares no theorem of that name.

The definitions the challenge introduces are listed under the theorems, each marked as the same
or not. When no comparison can be made, the card says why and lists the theorems without a
verdict: the challenge has not been compiled or was compiled from another source, a module the
proof uses changed since the build or is not known to match it (the solution module or a module
of the project that the challenge or the solution imports, directly or not: "Not compared: a
module the proof uses changed since the build (Demo.Basic in Demo/Basic.lean); build it again
after an edit."), the site's environment lacks the solution,
`comparator.json` is not valid, or the compiled modules were not loaded for the replay (a module
whose compiled file is in two folders of the search path, or a replay stopped at a limit before
it had loaded them). Each band judges its own challenge: one challenge can be proved while
another is not compared.

Under the cards the page says what the comparison is: "Compared by this site's generator from the
compiled modules of this build, which it does not rebuild in a sandbox as lake comparator does.
The comparison runs no kernel: a verdict says "proved" only when a kernel replay accepted the
theorem with everything it depends on." The band *Kernel replay* below the headline gives the
replay's result (beside a source that changed since the build, or is not known to match it:
"Accepted for the compiled build, not for the sources shown: …", with the mark ◌, no check mark
and not in the success colour), each checker's answer (`con-leche` and `con-ron`, each with its
Lean version and the first digits of its program file's SHA-256), the message of one that
rejected the build,
how many constants were checked and where they come from (the project, each dependency, Lean's
own library), the declarations checked, those left out with the reason, those that rest on an
axiom and were therefore not checked, and what a replay leaves trusted: the export, which the
generator writes from the modules it loaded; `con-leche`, a checker written in Lean, with the
Lean compiler and runtime it is built with; `con-ron`, a checker written in Rust, with the Rust
compiler and the memory allocator it is built with; and Lean's elaborator for the step from the
source to the compiled module. The two checkers ship with the project's Lean, and `con-ron` is
a second implementation of `con-leche`'s design, so the pair guards against a fault of one
implementation or its tools, not against a flaw of the shared design. The replay runs while the
site is generated, at a low priority: one process loads the compiled modules and writes the
declarations with everything they depend on to a file, then each checker checks that file,
starting from its own built-in prelude; the replay accepts only when both accept. Together they
have a time limit, each a memory limit (a quarter of the Mac's memory), and the file a size
limit; a replay stopped at a limit makes the site say so, with the limit, never "proved". A
project that uses a broad part of Mathlib has tens of thousands of constants to check: for
Rokicki's constant (59,220 constants) the checkers took 14 s and 17 s, and the worker that loads
and exports about half a minute, on an M2 Ultra. An unchanged project is not checked twice: the
file is written again, and when it is byte for byte the one both checkers accepted before, the
checkers are not run and the page says so. IDEiL passes no checker setting from its own
environment to the generator, so the environment IDEiL was started with cannot choose the
programs whose acceptance a site reports. While IDEiL generates a site from code, the message
line says what the replay is
doing, and Build: Cancel stops the generation with its replay. For a site IDEiL generates from
code the record of accepted checks is kept with the generated site, and for a blueprint IDEiL
builds in IDEiL's own cache: never in the project, which could otherwise bring a record with it.
`lake comparator` builds the project from its sources in a sandbox;
run it before you rely on a result.
And neither compares the Lean statement with a paper's theorem: that is for a reader
({ref "marks"}[What IDEiL's Marks Mean and Do Not Mean]).

A project gets a band for each challenge it has in the one layout the generator accepts. Each
challenge is a folder `Comparator/<Name>/` with three files, `Challenge.lean`, `Solution.lean` and
`comparator.json`; the modules are `Comparator.<Name>.Challenge` and `Comparator.<Name>.Solution`.
The rules of the layout (the name of a challenge, the files, the fields of `comparator.json`) are
the fork manual's chapter "Comparator challenges"; the generator checks them before it builds
anything and refuses a project that breaks one, and IDEiL does not parse `comparator.json` itself.
A project in the single-challenge layout (`Comparator/Challenge.lean`,
`Comparator/Solution.lean` and a `comparator.json` at the root) is refused, and IDEiL's message
line names rule L1 and the palette command {cmd}[Blueprint: Migrate Comparator Layout…]. That
command runs the generator's own migration (`lake exe vbp comparator-migrate --name Main`) in two
steps: first its dry run, which changes nothing and whose list of moves a dialog shows, with
`[Move Files] [Cancel]` and Cancel selected; then, only after *Move Files*, the moves
themselves, which put the challenge into `Comparator/Main/` and the new module names into the
project's Lean files and `lakefile.toml` (a {file}`lakefile.lean` is left for you to
change). IDEiL moves nothing in a project without that confirmation, and the command is off in
restricted mode.
A project gets its bands when it has three things:

* The challenge folders, in that layout.
* A library of its own for each challenge in the lakefile. Nothing imports the challenge (it
  declares the same names as the solution), so no other target builds it; `lake exe vbp build`,
  and with it every blueprint build in IDEiL, builds it before the site.
* An import of the solution in the blueprint (a chapter that presents the main theorem can import
  it), so that the environment the site is generated from has its declarations. The challenge is
  read from its compiled module without being imported.

The Rokicki project, for example, has one challenge in `Comparator/Main/`, with these libraries in
its `lakefile.toml`; its band shows `rho_irrational`, *Lean statement proved*, on the standard
three axioms:

```
[[lean_lib]]
name = "Comparator"
roots = ["Comparator.Main.Solution"]

[[lean_lib]]
name = "ComparatorChallenge"
roots = ["Comparator.Main.Challenge"]
```

Besides Project Stats the site has a *Comparator* page, an index of the challenges, and one page
for each challenge (`Comparator/<Name>/`): the band exactly as Project Stats shows it, both files
in full, its `comparator.json`, links to Project Stats and to the challenge's neighbourhood in the
graph, a section "What this means" and the repository links. Both are drawn from the same
statistics as Project Stats. A "proved" about a challenge is only ever the site's own page:
IDEiL computes no verdict of its own.

## Turning the Page Off or Moving It
%%%
tag := "blueprint-stats-off"
%%%

A project that does not want the page passes `(statsPage := false)` to `blueprintMain` or
`blueprintMainWithPreviewData` in its generator file (`BlueprintMain.lean` or `VbpMain.lean`).
The next build leaves the page out of the site and out of its table of contents. The generator
also takes the flag `--no-stats-page`, and `lake exe vbp build --no-stats-page` hands it on; IDEiL's
own builds do not add the flag, so for them the option in the generator file is the way.
To put the page somewhere else in the document, write `{blueprint_stats}` where it should go; the
generator then adds no second one. TeX and PDF output never has the page.

## No Version-Control Data
%%%
tag := "blueprint-stats-nogit"
%%%

The page has no git data at all: no commits, contributors, dates or activity. Its paths are
relative to the project's root, so two builds of the same files give the same page, which IDEiL's
builds rely on: they run `vbp build --reproducible`, which also leaves the build time and the git
metadata out of the rest of the site. The revisions in the identity come from
{file}`lake-manifest.json`, a file of the project, not from git.

## When the Numbers Change
%%%
tag := "blueprint-stats-fresh"
%%%

The page shows the project as it was at the last build. The generator reads the README, the
licence file and the Lean files on disk every time it runs, so a rebuild picks up edits to them
even when no Lean module imports them. IDEiL's freshness check
({ref "blueprint-freshness"}[Keeping the Blueprint Fresh]) counts them too when the site has the
page: after an edit to the README, the licence, a `comparator.json`, a file under `Comparator/` or a
Lean file that nothing imports, the site is *stale* and the status item names `Project Stats`.

# Blueprints from Code
%%%
tag := "blueprint-from-code"
%%%

A project without a blueprint still has its declarations and their dependencies.
{cmd}[Blueprint: Extract from Code] reads them from the project's build: every theorem,
definition, structure, class and instance of the project's own modules, its signature and
docstring, whether it is proved, has a `sorry`, depends on one or uses other axioms, and which of
the project's declarations it uses. The message line then gives the counts, for example
`Auto-blueprint: 805 declarations, 3679 dependencies in 47 modules`, and says when some of the
project's modules have not been built yet.

- Nothing is written into the project and nothing is built: build the project first
  ({cmd}[Lean: Build Project (lake build)]); modules without build output are listed as not built.
- Reading the build loads the project's modules, which runs the project's code, so it works only
  in a folder you trust ({ref "workspace-trust"}[Workspace Trust]). In restricted mode the command
  opens the trust prompt instead, and runs once you choose *Trust*.
- A project on another Lean version is read with that version's own `lean`, which must be
  installed (through elan).
- The data is kept in the cache folder ({ref "caches"}[Caches]), one file per module, so a second
  run only reads the modules rebuilt since.

## A Site for Any Project
%%%
tag := "blueprint-generated-site"
%%%

In a project without a Verso blueprint, {cmd}[Blueprint: Open] opens a blueprint site generated
from the project's build: the declarations above, drawn by the verso-blueprint generator. The first
open reads the build and generates the site (the message line says so, and while the generator's
kernel replay runs it says what the replay is doing); later opens show it at once. The
message line after generating ends with the replay's outcome; an acceptance beside a source that
changed since the build, or is not known to match it, is said as the site says it: "both checkers
accepted the compiled build (N constants), not the sources", never as a bare acceptance. Where the
message does not fit (a narrow terminal, a short window) it is shown as "Blueprint generated; kernel
replay: sources changed since the build — only the compiled build was accepted (N constants)",
the qualification first; {cmd}[Notifications: Show Recent Messages] shows it whole.
{cmd}[Build: Cancel] stops a running generation together with its replay.
{cmd}[Blueprint: Open Site Generated from Code] opens the generated site in any project, one
with a Verso blueprint too.

- *Home* says what the site covers and lists the modules that are not built yet.
- One chapter per module, starting with the module's docstrings (HTML-like text in them is shown
  as written; `$…$`, `$$…$$` and Verso's `` $`…` `` and `` $$`…` `` are typeset), one node per
  declaration: theorems are theorems, everything else is a definition. Nothing is numbered: a
  node is titled by its kind and its declaration's name (`Theorem Project.main_theorem`), because
  a number such as "Theorem 2.28" would be read as the number of a result in the project's paper.
  Each node shows its Lean side:
  the signature, the docstring (as Markdown), the source (folded) highlighted with a hover on each
  constant (its signature and docstring), where it is defined (a link to GitHub when the project is
  a GitHub checkout), a *Neighbourhood* link and its status mark, which says whether its Lean code
  is free of `sorry` ({ref "marks-site"}[On a Generated Site]). Local variables have no
  hover and there are no tactic states: those need the file elaborated again.
- A declaration's *informal statement*, when the project has one, is shown beside its Lean side,
  in its card and in the graph's node view, as on a written blueprint: its formulas typeset, its
  proof below it, its title in bold. IDEiL takes it from the first place that has one: a built
  Verso blueprint of the project, a leanblueprint folder's TeX (the environment whose `\lean{…}`
  names the declaration; the folder's `\newcommand` macros are used in every formula), a
  LeanArchitect `@[blueprint (statement := /-- … -/)]` attribute on the declaration, or a docstring
  with math (`$…$`). Under the statement a line names that source and says that nothing compared
  it with the Lean statement ("Informal statement from the docstring · not checked against the
  Lean statement"). A declaration without one shows Lean at full width. The message line after
  generating counts the statements per source. The informal statement's formulas are typeset by
  the generator when the site is built (one it does not accept is left to the page's KaTeX
  script); a declaration's docstring in the formal column of the node
  view is left as TeX for the site's own KaTeX script, which renders it in the page from the site's
  folder (nothing is fetched from elsewhere). A theorem whose docstring is also its informal
  statement therefore shows its formulas twice in the node view. The project's text is shown as text: HTML in it is
  not run, and links go only to web and mail addresses.
- *Dependency Graph*: the nodes in a box per module, coloured as on any blueprint, laid out and
  drawn when the site is generated ({ref "blueprint-navigation"}[From the dependency graph]); a
  click opens the node view with the
  declarations it uses and is used by and the axioms it rests on. With more than 300 declarations it
  opens on the module view. *Neighbourhood* (in the node view and on each declaration's card) shows
  just the declaration, what it uses and what uses it, one to three hops (the *Hops* list).
- The search box finds declarations by name, modules by name and words of the docstrings.
- *Blueprint Summary* and *Project Stats* ({ref "blueprint-stats"}[Project Stats]) as on a Verso
  blueprint. A project with Comparator challenges gets a headline band for each, compared as on a
  Verso blueprint (generating then takes longer: the solutions are loaded from the build). Before
  it generates, IDEiL runs the generator's own layout check on the project's Comparator files. A
  project off the layout stops there: the message line names the first rule broken and how many
  problems there are (the generator's lines are in the Build panel), or, for the single-challenge
  layout, rule L1 and the fork's migration command as text. A written Verso blueprint whose
  `vbp build` the generator refuses for the same reason gets the same message line. Then IDEiL
  builds each challenge module (`lake build` of `Comparator.<Name>.Challenge`), so a band always
  compares a challenge built from its current source. When none builds, no band is compared and
  each says "Not compared: the challenge module has not been built (<module>: <why>).", and the
  message line after generating ends with "; the headline was not compared (…)". When some build,
  every challenge is compared, and the generator holds each to its source: a challenge that did
  not build reads "not compared" on its own band, and the message line says "not built, so not
  compared on its band: …". Without a challenge there is no band, and when the comparison cannot
  be made the band says why. The challenge modules are left out of the site's chapters and counts
  (their `sorry`s are there by design) and their solutions are counted; the front page lists each
  as skipped, "a Comparator challenge, sorry by design".
- The `lean:` links open the declaration in the editor, the toolbar's `Lean` button lists the
  page's declarations (read again whenever the site is rebuilt), and
  {cmd}[Blueprint: Reveal in Blueprint] goes from the cursor to the node.

The site follows the build: when a Lake build ends while it is shown, IDEiL checks it, and when a
module was built again (or the README, the licence or a Lean file the Project Stats page counts
changed) the page gets the *out of date* banner, the site is generated again from the changed
modules, and the open pages reload where they were. The site is also out of date when a file its
informal statements were read from changes (a leanblueprint TeX file, as soon as it is saved: a
saved file of the project that is not a Lean file, such as a TeX statement, the README or the
licence, is checked two seconds after the last save while the site is shown, and so is the
project's Comparator challenges, which no build of the default targets rebuilds; a Verso blueprint's
manifest, HTML cache or front page) or when the generator changes (an update of
the app, the project's VersoBlueprint rebuilt); the banner then says "the informal statements'
source changed: <file>" or "the site generator changed". A stale site opened with
{cmd}[Blueprint: Open] shows the regenerating banner on its pages, except a site another generator
wrote or one without a record of its generation: its words and marks may follow another
generator's rules for *proved*, so it is not shown until it has been generated again. A check's
answer generates the site again in the background only while it is shown.

{cmd}[Blueprint: Build] generates it again from the changed modules,
{cmd}[Blueprint: Rebuild (force)] from every module, and {cmd}[Blueprint: Build and Serve] serves it
(generated first when there is none). Two generations of one project never run at once: the second
waits for the first. A Rebuild (force) while a generation runs says "Blueprint: Rebuild (force) runs
once the running generation ends" and then runs forced, also when the running one failed. A
generation that finds another generation of the same site running, in this window or another
IDEiL, shows "Blueprint: waiting for another generation of this site (process N (program));
Build: Cancel stops waiting" and starts when that one ends; {cmd}[Build: Cancel]
({menu}[Lean ▸ Cancel Build]) stops the wait ("Blueprint: stopped waiting for the other
generation; this site was not generated"). A generation ended by a kill, a crash or a quit never
blocks the next one. `ideil-engine --code-site` prints the same wait on its error output. A folder
that is a path package of a Lake workspace (such as a project's library kept in its own folder)
shows the workspace's generated site.

A project with a LaTeX blueprint (leanblueprint) gets the same generated site: its Blueprint
commands first say `This project has a LaTeX blueprint (leanblueprint); IDEiL does not build it`,
and no `lake exe vbp` runs. In a restricted folder the trust prompt comes first and says the same.

Nothing is written into the project: the site lives in the cache folder ({ref "caches"}[Caches]),
beside the declarations it was drawn from. Generating it reads the project's build, which runs the
project's code, so like the site of a Verso blueprint it is generated and shown only in a folder you
trust ({ref "workspace-trust"}[Workspace Trust]); in restricted mode {cmd}[Blueprint: Open] opens
the trust prompt first. The generator is the verso-blueprint fork's `vbp` (its `code-site`
command), and the app ships one: IDEiL uses the one named by {env}`IDEIL_BLUEPRINT_GENERATOR`, else
its
own, else the project's own VersoBlueprint build; without one the message line says so. The app's
generator runs on the Lean toolchain IDEiL itself uses (4.36.0) once that toolchain's runtime
passed the check the engine worker makes; when it does not, the message line says what is wrong.
The generator lays out and draws the dependency graph itself, so nothing else needs to be
installed for it. Every generation writes the site into an empty folder that then takes the place
of the earlier one, so nothing of an earlier site (a page of a module that is gone, a drawing of a
graph that changed) is left in it.


## Creating a Blueprint from Code
%%%
tag := "blueprint-create-from-code"
%%%

{cmd}[Blueprint: Create from Code] turns the generated site into a Verso blueprint of your own, to
continue by hand. It writes a new folder `blueprint/` beside the project's library (when that name
is taken, a dialog asks whether to use `blueprint-2/` instead; Cancel writes nothing, and nothing
that exists is ever replaced):

- one chapter per module and one node per declaration, its Lean side linked
  (`(lean := …)`) and the declarations its statement and proof use (`(uses := …)`); the node's text
  is the informal statement the generated site found, else the docstring, else nothing: a node
  without one is left empty for you to write, and until then the new site counts it as having no
  informal statement ("Informal statements: 19 of 51 nodes have one"); each theorem gets a proof
  block, with the proof the site found or "Proof to be written."; the dependency graph and the
  summary pages. Private declarations are left out, and so
  is a module whose name cannot be written in an `import` line (the folder's README lists it);
- its own Lake package: `lakefile.toml` requires the project by path and the verso-blueprint,
  verso and subverso forks at the revisions IDEiL's generator is built from;
  {file}`lake-manifest.json`
  takes the project's own dependencies (Mathlib and the rest) from where the project keeps them, so
  building the blueprint reuses the project's build; `BlueprintMain.lean`, which `lake exe vbp
  build` runs. The lakefile names the project's folder as the project the site reports on
  (`weak.verso.blueprint.projectRoot = ".."`), so the new site's Project Stats page shows the
  project's licence, sources and Comparator headline, not the blueprint folder's (when the
  project brings its own, older VersoBlueprint, the option is ignored and the page reports on the
  blueprint folder).

The project's own text (names, docstrings, statements, TeX) is written as text: it cannot change
the structure of the generated files. When the folder is written, its `BlueprintMain.lean` opens.
The Blueprint commands act on the open folder, so open the new folder ({menu}[File ▸ Open Folder…])
to build it: {cmd}[Blueprint: Build] there builds the new blueprint (the forks are fetched the first
time unless the project already has them) and {cmd}[Blueprint: Open] opens it. Nothing outside the
new folder is changed; to undo the command, delete the folder. It needs the generated site
({cmd}[Blueprint: Open Site Generated from Code] first) and a folder you trust
({ref "workspace-trust"}[Workspace Trust]); `ideil-engine --create-blueprint DIR [--folder NAME]`
does the same from a terminal.

# Web Tabs
%%%
tag := "web-tabs"
%%%

A web tab holds a web page in the app: a blueprint, this manual ({menu}[Help ▸ Documentation]), a
documentation page ({cmd}[Go: Open Documentation]), or any address you give
{cmd}[View: Open URL in Web View…] (a path opens as a local file, a bare host name gets
`https://`).

On IDEiL's own pages (this manual, the bundled books, a blueprint, a site generated from code) the
row above the page is slim: `◀` `▶` `⟳` on the left and *Lean* on the right, with no address and no
breadcrumbs. *Open in Browser* and *Detach* are then in the {menu}[View] menu
({menu}[Open Web Page in Browser], {menu}[Move Web Page to New Window]), the palette and the tab's
right-click menu. Any other page, and an own page that failed to load, has the full toolbar with
its address, so you always see where an outside page comes from. The full toolbar has:

: `◀` `▶` `⟳`

  Back, forward (dimmed when there is no history) and reload.

: The address

  Where the page is. A page of IDEiL's own sites shown with the full toolbar (one that failed to
  load) shows just its path in the site: `/` for the first page, `/Chapter-One/`,
  `/Dependency-Graph/#node=…`, with its escapes decoded (`/It's ü dir/` rather than
  `/It%27s%20%C3%BC%20dir/`; the query after `?` is left as it is, and so is a part that would
  decode to an invisible control character or one that reverses the text's direction). The messages
  (*Opening …*, *Cannot load …*, *Blueprint served at /*) name these pages the same way. Any other
  page shows its whole address (`https://…`,
  `file:///…`). After a failed load it is shown with a warning sign, and reload tries again. *Open
  in Browser* always uses the page's full address.

: Lean

  Opens the Lean declaration the blueprint page documents: the node the address points at (after
  {cmd}[Blueprint: Reveal in Blueprint] or a link to a node), else the page's nodes. One
  declaration opens at once; several are listed in a pick, where {kbd}[Enter] opens the selected
  one. On a page that documents none (the dependency graph, the index, a page of another site) the
  button is dimmed and its tooltip says so. Each node's own Lean link opens its declaration too.

: Open in Browser

  Opens the page in your web browser ({cmd}[View: Open Web Page in Browser], also on the tab's
  menu).

: ⧉ Detach

  Moves the page into a window of its own ({cmd}[View: Move Web Page to New Window]); the page
  keeps its state. The window's {menu}[Dock] button ({cmd}[View: Dock Web Page]) puts it back into
  the focused editor group, and closing the window closes the tab.

A link to another site opens in your web browser, so the tab stays on its pages; so do a page's
script or refresh that goes to another site, and a page that asks for a new window. A page's
`lean:` links and its links to other sites act only when you click them: IDEiL acts on such a link
only just after a press of yours in that page, one link per press, and opens at most three other
sites' pages from one tab in ten seconds (beyond that a message says it ignored the rest). A
page's own script cannot open your browser or move the editor by itself.

What a link may do depends on where its page comes from:

- *Open in Scratchpad* acts only on the pages of the books that come with IDEiL
  ({ref "scratchpad"}[The Scratchpad]).
- `lean:` links, which open a declaration or a source file, act on IDEiL's own pages: this manual,
  the bundled books, a blueprint site and a site generated from code.
- On any other page, an internet page or a local file, neither acts, and the message says so: "Only
  IDEiL's own pages (its manual and books, a blueprint site) can open files: this page's link was
  ignored".

Only `http`, `https` and `mailto` addresses are opened outside IDEiL; any other is refused ("Not
opened: a vnc: address (only http, https and mailto addresses are opened outside IDEiL)"). A
pressed `mailto:` link, also one with a target, opens in your mail application ("Opening mailto:…
in the browser") and the tab shows its page again; a page script's `mailto:` navigation without a
press does nothing. A page that tries to load another kind of address in the tab is refused and the
tab shows its page again ("The page tried to load a data: address in the tab; only http and https
pages load there"). The pages IDEiL serves itself (this manual, the books, blueprint sites) run
only their own scripts: the scripts in their files and the inline scripts of a page's head (an
inline script anywhere in the page runs only when its text is that of one of those). A
redirect of the address you opened is followed, a local file may link to
other local files, and what IDEiL opens outside itself ({menu}[Open in Browser], a link to
another site, a mail link) is an `http`, `https` or `mailto` address only. With the page
focused, {kbd}[Cmd-C], {kbd}[Cmd-V], {kbd}[Cmd-A] and {kbd}[Cmd-F] (find in the page) work on the
page, while {kbd}[Cmd-W], {kbd}[Cmd-Q] and the other menu keys still reach IDEiL.
{cmd}[View: Close Web View] (or {kbd}[Cmd-W]) closes the tab.

Two web tabs can be shown side by side in the two editor groups. Pages follow the app's light or
dark appearance where they support it, as this manual and blueprints do.
