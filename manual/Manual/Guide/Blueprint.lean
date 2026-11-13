/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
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
with links in both directions. A project has a blueprint when it has a `BlueprintMain.lean` or a
`VbpMain.lean`, a `blueprint/` folder, or VersoBlueprint among its dependencies.

The same web tabs show this manual, documentation pages and any other web page.

# Opening the Blueprint
%%%
tag := "blueprint-open"
%%%

{cmd}[Blueprint: Open] ({menu}[Blueprint ▸ Open], or the Blueprint button of the activity bar, or a
click on the status bar's `▤ blueprint`) shows the project's blueprint in a web tab:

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

:::shot "blueprint" "A built Verso blueprint open in a web tab, the project's files in the Explorer"
A blueprint open in a web tab: the site's own navigation on the left of the page, the toolbar
with Lean, Open in Browser and Detach above it, and the status bar's `▤ blueprint` with the port.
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
`fresh`, `stale: Cayley, Main` (the chapters that changed), or `building`.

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

Every blueprint site built with the project's VersoBlueprint has a *Project Stats* page, at the
end of the site's own table of contents on the left of the page. It is the page to read first in a
project you do not know: what the project is (its README's title and first paragraph, its
licence, its Lean version and the packages it requires), its headline result, how far along it
is (one bar for the whole blueprint and one row per chapter), how big it is (Lean files, lines,
declarations, nodes), whether it builds (the files the build compiled, the declarations with a
`sorry` of their own, the files on disk that no build uses) and what its proofs rest on (`sorry`,
axioms beyond Lean's standard three, proofs that trust compiled code). It ends with a link to the
*Blueprint Summary* for the detailed breakdown. The page shows no version-control data.

The headline result comes from the project's Comparator challenge: a module that states the main
theorems with `sorry` and a solution module that proves them, the convention `lake comparator`
checks. The card shows each theorem with its statement, whether the solution proves the same
statement without `sorry`, and the axioms its proof uses. A project without a challenge gets one
line in place of the card.

The page's bars use the same status colours as the dependency graph, each status with its own
pattern and its count written out, and follow the page's light or dark appearance. A project that
does not want the page turns it off in its generator (`statsPage := false`).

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

# Web Tabs
%%%
tag := "web-tabs"
%%%

A web tab holds a web page in the app: a blueprint, this manual ({menu}[Help ▸ Documentation]), a
documentation page ({cmd}[Go: Open Documentation]), or any address you give
{cmd}[View: Open URL in Web View…] (a path opens as a local file, a bare host name gets
`https://`). The toolbar above the page has:

: `◀` `▶` `⟳`

  Back, forward (dimmed when there is no history) and reload.

: The address

  Where the page is. A page of IDEiL's own sites (this manual, a blueprint) shows just its path in
  the site: `/` for the first page, `/Chapter-One/`, `/Dependency-Graph/#node=…`, with its escapes
  decoded (`/It's ü dir/` rather than `/It%27s%20%C3%BC%20dir/`; the query after `?` is left as it
  is, and so is a part that would decode to an invisible control character or one that reverses
  the text's direction). The messages in the status bar (*Opening …*, *Cannot load …*, *Blueprint
  served at /*) name these pages the same way. Any other page shows its whole address (`https://…`,
  `file:///…`). After a failed load it is shown with a warning sign, and reload tries again. *Open
  in Browser* always uses the page's full address.

: Lean

  Opens the Lean declaration the blueprint page documents: the node the address points at (after
  {cmd}[Blueprint: Reveal in Blueprint] or a link to a node), else the page's nodes. One
  declaration opens at once; several are listed in a pick, where {kbd}[Enter] opens the selected
  one. On a page that documents none (the dependency graph, the index, a page of another site) the
  button is dimmed and its tooltip says so. Each node's own Lean link opens its declaration too.

: Open in Browser

  Opens the page in your web browser.

: ⧉ Detach

  Moves the page into a window of its own ({cmd}[View: Move Web Page to New Window]); the page
  keeps its state. The window's {menu}[Dock] button ({cmd}[View: Dock Web Page]) puts it back into
  the focused editor group, and closing the window closes the tab.

A link to another site opens in your web browser, so the tab stays on its pages. A page's `lean:`
links and its links to other sites act only when you click them: IDEiL acts on such a link only
just after a press of yours in that page, one link per press, and opens at most three other sites'
pages from one tab in ten seconds (beyond that a message says it ignored the rest). A page's own
script cannot open your browser or move the editor by itself. With the page
focused, {kbd}[Cmd-C], {kbd}[Cmd-V], {kbd}[Cmd-A] and {kbd}[Cmd-F] (find in the page) work on the
page, while {kbd}[Cmd-W], {kbd}[Cmd-Q] and the other menu keys still reach IDEiL.
{cmd}[View: Close Web View] (or {kbd}[Cmd-W]) closes the tab.

Two web tabs can be shown side by side in the two editor groups. Pages follow the app's light or
dark appearance where they support it, as this manual and blueprints do.
