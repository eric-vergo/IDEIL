/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.UI.RunWebJump
import Ideil.Project.Scaffold
import Ideil.Project.Build
import Ideil.Project.BlueprintCache
import Ideil.Project.BlueprintAnchors
import Ideil.Project.BlueprintManifest
import Ideil.Project.Serve
import Ideil.Project.SiteMarks
import Ideil.Project.Docs
import Ideil.Project.OwnSource
import Ideil.Project.Viewer
import Ideil.Project.BookLinks
import Ideil.Project.AutoBlueprint
import Ideil.Project.CodeSite
import Ideil.UI.RunAutoBlueprint
import Ideil.Project.Library
import Ideil.UI.RunLibrary
import Ideil.UI.PxLibrary

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "Blueprints and Sites" =>
%%%
tag := "arch-sites"
htmlSplit := .never
%%%

A *blueprint* is a Verso document, built with the verso-blueprint generator, that presents a
formalisation as mathematics: chapters of definitions and theorems, each linked to its Lean
declarations and marked by how far its proof has got. IDEiL builds a project's blueprint, decides
without building whether the site it has is still current, serves the site from inside the editor,
shows it beside the code, and links the two ways: from a declaration to its node on the site, and
from a node's Lean link to the declaration. IDEiL's own manual is served the same way. This chapter
is about the services behind that; the user's view of it is in the User Guide's
{ref "blueprint"}[blueprint chapter].

```
  sources ─▶ fingerprint ─▶ fresh? ── yes ─▶ serve the site
                              │
                              no
                              ▼
                  build: resident session,
                  or one-shot `vbp build`
                              │
                              ▼
     record the fingerprint ─▶ serve ─▶ reload changed pages
```

# Building a Blueprint
%%%
tag := "arch-sites-build"
%%%

A blueprint build is `lake exe vbp build --verbose` in the workspace root, run like any other
`lake` command ({ref "arch-project-build"}[Builds]); its output's progress lines are recognised and
dimmed. On a large project a full build takes tens of seconds, mostly re-elaborating chapters that
did not change. A generator that offers `vbp build --resident` (IDEiL's fork of verso-blueprint
does; {name}`Ideil.Project.BlueprintCache.residentAvailable` looks for the option in the generator's
checkout) is therefore run as a *resident session*: one long-lived `vbp build --resident` per
workspace, which builds once when it starts and then once per request line written to its standard
input — `build`, or `build --full` for a forced rebuild. When only chapters changed, it elaborates
just those chapters in its own process, which takes seconds instead of a full Lake rebuild; anything
else goes through Lake. Its output is byte-identical to a one-shot build's.

To the rest of the editor a resident build looks exactly like a one-shot one:
{name}`Ideil.Project.startBlueprint` returns a {name}`Ideil.Project.Run` that collects the lines of
that one request and ends at the session's `vbp resident: done exit=… mode=… ms=…` line, so
freshness, page reloads and Cancel are the same code for both. A session that ends — cancelled,
crashed, or restarting itself after a lakefile change — is started again by the next request; a
request for another workspace ends the previous session; an idle session ends after twenty minutes
({env}`IDEIL_BLUEPRINT_RESIDENT_IDLE`), since it holds its chapters' environments in memory;
quitting
IDEiL closes its input, which ends it. While a chapter's source is the active document, IDEiL asks
the session to *prepare* it ({name}`Ideil.Project.prepareResident`), so that the first edit of the
chapter is fast too. A generator without `--resident` — an unmodified upstream verso-blueprint —
gets one-shot builds as before.

# Freshness
%%%
tag := "arch-sites-fresh"
%%%

Opening a project whose blueprint is up to date should run no `vbp` and no `lake` at all.
{api}`Ideil.Project.BlueprintCache` makes that decision from a *fingerprint* of everything that
decides
what a build writes ({name}`Ideil.Project.BlueprintCache.compute`):

: Global inputs

  {file}`lean-toolchain`, {file}`lake-manifest.json` (so every package revision, the generator's own
  included),
  `.lake/package-overrides.json`, the root lakefile and the lakefile of each path package, the
  generator flags IDEiL passes, and a format tag.

: Sources

  The generator file, found the way `vbp` finds it, and every module in the transitive closure of
  its imports that resolves to a file *inside the workspace* — under the root, a source directory
  of the root lakefile, or a path package. Modules of git packages (Mathlib, Verso, …) are covered
  by their revision in the manifest instead of their files.

Each file contributes its path and a content hash. The fingerprint has a total, a hash of the global
inputs alone, a hash of the generator and the document module, and one hash per *chapter* — the
workspace modules the document imports — over that chapter's closure. Computing it is cheap in the
common case: a file whose size and modification time are those of the last computation is not read
again, so a project where nothing changed costs one `stat` per input.

After a successful build the fingerprint taken when the build started is saved as the *record*,
with a stamp of the site (the size and modification time of the site's manifest). The pure
{name}`Ideil.Project.BlueprintCache.verdict` then compares the current fingerprint and stamp with
the record ({name}`Ideil.UI.BlueprintVerdict`):

```lean (name := sitesVerdictEx)
open Ideil.Project.BlueprintCache in
#eval
  let fp : Fingerprint :=
    { total := "t2", global := "g", top := "d",
      files := #[], newest := (100, 0),
      chapters := #[("Intro", "a"), ("Main", "b2")] }
  let r : Record :=
    { total := "t1", global := "g", top := "d",
      site := (9, 50, 0),
      chapters := #[("Intro", "a"), ("Main", "b1")] }
  let built := some (9, 50, 0)
  [verdict fp none (some r),
   verdict fp built (some r),
   verdict { fp with total := "t1" } built (some r),
   verdict fp (some (9, 200, 0)) none].map verdictText
```

```leanOutput sitesVerdictEx (whitespace := Lean.Elab.Tactic.GuardMsgs.WhitespaceMode.lax)
["missing", "stale [Main] (1 chapter changed)", "fresh",
 "fresh (adopted)"]
```

No site is `missing`. The same total and the same stamp is `fresh`. A site that changed since the
record (or for which there is no record) and is newer than every input was built outside IDEiL and
is `fresh (adopted)`. Otherwise it is `stale`, with the chapters whose hash differs — or all of them
when a global input, the generator or the document module changed — and a few words saying why. The
records are JSON files in a cache directory, one per project, keyed on the project's real path
({env}`IDEIL_BLUEPRINT_CACHE`; `off` keeps them in memory only, which the test executables use).
{env}`IDEIL_BLUEPRINT_TRACE` appends one line per check, build start and commit, with the verdict,
the
time and the number of files read, which the tests and the real-project checks assert on.
`ideil --blueprint-status <folder>` prints the same verdict from the command line.

After a rebuild the editor reloads only the open pages whose content changed
({name}`Ideil.Project.BlueprintCache.pageHashes`,
{name}`Ideil.Project.BlueprintCache.changedPages`); neither reads a linked page outside the site.

# Serving Sites
%%%
tag := "arch-project-serve"
%%%

{api}`Ideil.Project.Serve` is a small static web server in IDEiL's own process: no child process, no
dependency, loopback only. {name}`Ideil.Project.Serve.listen` serves the files under a directory on
`http://127.0.0.1:<port>/<token>/` until it is stopped ({name}`Ideil.Project.Serve.Server.url`):

* Who may ask. Loopback alone does not keep other web pages out: a page in any browser on the
  machine can make its own name resolve to `127.0.0.1` (DNS rebinding) and then read the port as if
  it were its own site. So a request is answered only when its `Host` is `127.0.0.1:<port>` or
  `localhost:<port>`, it carries no foreign `Origin` and no `Sec-Fetch-Site: cross-site`, and its
  path starts with the server's *token* — 32 random hex digits, new for every server
  ({name}`Ideil.Project.Serve.newToken`), so a site's URL cannot be guessed from its port. Anything
  else is 403 ({name}`Ideil.Project.Serve.admitted`, {name}`Ideil.Project.Serve.stripToken`). The
  token does not change a page's origin, so a page's local storage still survives a restart (see
  the stable port below); Verso's pages resolve their links against their `<base href>` and work
  unchanged below the prefix.
* What it serves. `GET` and `HEAD`. The path below the token is percent-decoded as UTF-8, the
  query and the fragment are dropped, `.` segments are skipped, and any `..` segment, NUL or
  backslash is refused with 403. Then the file's *real* path, with every symbolic link resolved,
  must lie inside the real path of the directory served ({name}`Ideil.Project.Serve.locate`,
  {name}`Ideil.Project.Serve.inside`), or the answer is 403: a link inside a site cannot reach a
  file or a directory outside it, and the file read is the real path that was checked. A directory
  serves its `index.html`, after a 301 redirect to its `/`-terminated URL so that the page's
  relative links resolve; anything else missing is 404.
* The file system is a parameter. {name}`Ideil.Project.Serve.respond` reads through a record
  ({name}`Ideil.Project.Serve.FS`: `realPath`, `stat`, `read`), generic in the monad; the app passes
  the disk ({name}`Ideil.Project.Serve.FS.disk`), the tests a model in a state monad that logs every
  read, so "nothing outside the root is read" is a checked property and can become a theorem.
* How much at once. One accept loop — a dedicated task polling the listening socket every 200 ms,
  so a stop takes effect within that time — and one dedicated task per connection, at most
  {name}`Ideil.Project.Serve.maxConns` (32) at a time: the next connection is answered 503 and
  closed at once. The loop goes on after an error of one accept, and `start` and `get?` replace a
  server whose loop has ended. A connection has {name}`Ideil.Project.Serve.deadlineMs` (ten
  seconds) in all to deliver its request head, however slowly it trickles in; then it is answered
  and closed. The head's end is found in its bytes ({name}`Ideil.Project.Serve.answerHead`): a head
  that is not UTF-8 is answered 400, and one longer than
  {name}`Ideil.Project.Serve.maxHeadBytes` (64 KiB, its blank line included) is answered 431,
  whether or not its end has arrived.
* `Range` requests (`bytes=a-b`, `a-`, `-n`) give 206 with `Content-Range`, or 416 when
  unsatisfiable; content types come from the file extension.
* What a page may do. Every response carries a content security policy
  ({name}`Ideil.Project.Serve.contentPolicy`, set in {name}`Ideil.Project.Serve.head`), as defence
  in depth for the manual, the books, blueprint sites and generated sites: everything from the site
  itself; scripts from the site's files and, for an HTML page, the inline script elements of its
  head by their hashes ({name}`Ideil.Project.Serve.inlineScriptHashes`, which finds the head's end
  with {name Ideil.Project.Serve.headEndIn}`Serve.headEndIn` and
  {name Ideil.Project.Serve.endsTagName}`Serve.endsTagName`; {name}`Ideil.Project.Serve.policyFor`),
  so an inline script elsewhere runs only when its text is exactly that of one in the head (a
  browser checks a script's hash wherever the script stands), and nothing is compiled from
  WebAssembly or evaluated from a string; no script in attributes, no
  plugins, no frames in or around the page, no form submissions, the base address fixed to the
  site. Every response also carries `X-Content-Type-Options: nosniff`, so a file is never run as
  another type than its extension names. The served pages work under it; two things a page did
  otherwise are left out in IDEiL: a
  click on the backdrop behind Verso's contents panel in a narrow window does not close the panel
  (its toggle does), and the Language Reference's "Live" links do nothing (its Open in Scratchpad
  links remain). The measured choices are in {file}`docs/design/site-server.md`.

The request parsing and the path resolution are pure, so their edge cases are unit-tested rather
than discovered:

```lean (name := sitesServeEx)
open Ideil.Project.Serve in
#eval do
  for t in ["/Intro/", "/a%20b.html?x=1#top",
      "/../etc/passwd", "/x/%2E%2E/y", "relative"] do
    let r := (reprStr (resolvePath t)).replace
      "Ideil.Project.Serve.Resolved." ""
    IO.println s!"{t}  ↦  {r}"
  IO.println (reprStr (parseRange "bytes=-100" 1000))
  IO.println (reprStr (parseRange "bytes=2000-" 1000))
```

```leanOutput sitesServeEx
/Intro/  ↦  dir ["Intro"] false
/a%20b.html?x=1#top  ↦  file ["a b.html"]
/../etc/passwd  ↦  forbidden
/x/%2E%2E/y  ↦  forbidden
relative  ↦  bad
some (some (900, 999))
some none
```

Several sites can be served at once, one per *key*: {name}`Ideil.Project.Serve.start` returns the
running server of a key when it already serves the requested directory, and otherwise replaces that
key's server only; {name}`Ideil.Project.Serve.stop` and `stopAll` end one or all. The manual's key
is {name}`Ideil.Project.Serve.docsKey`; a blueprint's key is its project's real path, so a blueprint
and the manual are served side by side, and two projects' blueprints too. Each directory is served
on the same port in every run if it can be ({name}`Ideil.Project.Serve.preferredPort`, derived from
the path, below the system's range of ephemeral ports): a page's origin, and with it its local
storage — a blueprint's light or dark choice, its sidebar — then survives a restart of IDEiL.

{api}`Ideil.Project.Docs` finds the manual to serve ({name}`Ideil.Project.Docs.locate`):
{env}`IDEIL_DOCS`
(`off`, or a site directory), else the copy inside the app bundle, else the copy in an `IDEiL.app`
beside the executable (the terminal `ideil` that the bundle script writes next to the app), else the
source tree's build output, `manual/_out/html-multi`, else an installed app in `/Applications` or
`~/Applications` ({name}`Ideil.Project.Docs.candidates`); a directory counts only when it holds an
`index.html`, and when nothing is found, the reason ({name}`Ideil.Project.Docs.Missing`) becomes the
message the user sees.

# Between the Code and the Site
%%%
tag := "arch-sites-links"
%%%

*Reveal in Blueprint* goes from a declaration to its node.
{name}`Ideil.Project.BlueprintAnchors.findNode` scans the site's pages for the first element whose
`data-lean-decls` attribute names the declaration (IDEiL's fork of verso-blueprint writes it on
every node with Lean references) and returns the page and the element's `id`. For a site built by
an upstream verso-blueprint, whose pages carry no such attribute, it falls back to the site's
manifest ({name}`Ideil.Project.BlueprintManifest.findNode`), whose entries know their declarations,
page and anchor; the manifest is read tolerantly, for both of the schema versions in use. It is
read pruned ({name Ideil.Project.JsonCap.parsePruned}`JsonCap.parsePruned`,
{name Ideil.Project.BlueprintManifest.readKeys}`BlueprintManifest.readKeys`): only the members the
lookups use
are built, the others stepped over, and the graph's node declarations of a page are kept per site
({name Ideil.Project.BlueprintAnchors.graphNodeDeclsOf}`BlueprintAnchors.graphNodeDeclsOf`,
`graphDeclsCache`, from
{name Ideil.Project.BlueprintManifest.graphNodeDeclsIn}`BlueprintManifest.graphNodeDeclsIn`).

```lean (name := sitesAnchorEx)
open Ideil.Project.BlueprintAnchors in
#eval
  let html := "<div class=\"node\" id=\"thm-main\" " ++
    "data-lean-decls=\"Foo.main «my lemma»\">…</div>"
  (idInPage html "Foo.main", idInPage html "my lemma",
   idInPage html "Foo.other")
```

```leanOutput sitesAnchorEx
(some "thm-main", none, none)
```

(`«my lemma»` is listed with its guillemets, as Lean writes the name, so only that spelling
finds it.) The other direction is the web view's: a click on a node's Lean link (or its *Lean*
button) asks the editor to open the declaration, whose module path is resolved to a file under the
root, a package beside it, or `.lake/packages`
({name}`Ideil.Project.BlueprintAnchors.resolveSource`). The fork's "Ready to Prove" page is found
for the editor's shortcut to it ({name}`Ideil.Project.BlueprintAnchors.readyPage`).

The fork's dependency graph opens a node's *view* when the node is clicked: its informal
statement beside its Lean declarations, or the Lean side alone when the node has no prose. The
page names the open view in its URL fragment, `#node=<label>`, through a same-document navigation
the web tab follows, so the toolbar's *Lean* can target it: on a graph page
{name}`Ideil.Project.BlueprintAnchors.pageDecls` adds every graph node from the site's manifest
under the id `node=<label>` ({name}`Ideil.Project.BlueprintManifest.graphNodeDecls`), and those
count only while the fragment names one, so the graph page without an open view still documents
none.

The manual has links of the same kind into IDEiL's own code: every module and declaration of its
API reference carries `ideil:source/<path>:<line>:<col>`, which the editor opens read-only from
the source the app ships (`Contents/Resources/src`) or the checkout a binary was built in
({name}`Ideil.Project.OwnSource.locate`). The rules are a blueprint link's with another root and
three more file types ({name}`Ideil.Project.OwnSource.relOk`,
{name}`Ideil.Project.OwnSource.resolve`): a relative path without `..`, a `.lean`, `.c`, `.m` or
`.h` file, inside the source tree once links are resolved
({ref "own-source"}[Reading IDEiL's Own Source]).

# What the Fork Computes at Build Time
%%%
tag := "arch-sites-stats"
%%%

The Project Stats page ({ref "blueprint-stats"}[the user's view]) and the node view's Axioms row
are computed by IDEiL's fork of verso-blueprint while it builds the site; IDEiL has no code for
them and only serves the pages. What the fork computes, and when, decides what the page can be
trusted to show and what it costs a build:

: With the render model

  The fork's render model is captured once the generator has imported the whole blueprint (the
  `blueprint_render_model%` default argument of `blueprintMain`). Beside the nodes, the graph and
  the summary it carries the project statistics, `Informal.Stats.ProjectStats`, saved as the
  traversal's `stats` overview in the form the fork's `doc/schemas/project-stats.schema.json`
  describes. From the environment come the project's modules (those whose source lies under the
  project's root and outside `.lake`), their declarations by kind, and for each node's
  declarations the axioms Lean's `collectAxioms` finds, classified (a `sorry`, an extra axiom, an
  axiom that trusts compiled code, the standard three) and memoised per declaration name and
  environment (`Informal.Data.declarationAxioms`). The axioms are cheap because Lean answers an
  imported declaration from its module's table of axioms: on the test projects the walk over
  every node's declarations takes well under a millisecond. From the graph come the nodes by
  status, overall and per chapter, and the trust ledger.

: When the generator runs

  The files at the root are read again (`refreshStats`), so an edit that no Lean module depends
  on reaches the page without rebuilding the generator: the README's heading and first paragraph,
  the licence file and its SPDX guess, {file}`lean-toolchain`, the locked revisions of
  {file}`lake-manifest.json`, and a scan of every `.lean` file under the root for its blank, comment
  and
  code lines. A file is *imported* when its module is in the generator's environment, *compiled*
  when a library directory of the project holds its `.olean`, and in no build otherwise.

: The headline

  `vbp build` builds the challenge libraries before the site. For each challenge, a folder
  `Comparator/<Name>/` of the one layout the fork accepts (its manual's chapter "Comparator
  challenges"; the fork checks the layout before it builds anything), the fork then reads the
  compiled challenge with `readModuleDataParts`, without importing it (it declares the same names
  as the solution the blueprint imports), and compares each theorem, and the definitions its type
  uses, with the solution in the environment by `lake comparator`'s rule for the same statement.
  Each challenge has its own band on Project Stats (`ProjectStats.challenges`, schema 9), its own
  page under `Comparator/<Name>/` and a row on the `Comparator` index page, all drawn from the
  same statistics. A
  compiled challenge counts as current when each theorem's name range in it still spells the
  theorem's name in the source; Lake decides the rebuilds.

The statistics hold no version-control data and only paths relative to the root, so an unchanged
project gives byte-identical pages on every `vbp build --reproducible`, the flag
{name}`Ideil.Project.BlueprintCache.generatorFlags` adds when the generator has it. Measured under
load on the test projects, the statistics take 13 to 14 ms of the capture on Rokicki's constant
and 45 to 51 ms on the Noperthedron, and the Rokicki headline 36 to 48 ms more, on every build
that recomputes the model, the resident session's chapter rebuilds included.

Two consequences for IDEiL. The freshness fingerprint ({ref "arch-sites-fresh"}[Freshness])
covers the generator's imports, not the files the generator reads by itself: the README, the
licence, the `comparator.json` files, the challenge modules and Lean files that nothing imports
can change while the site stays `fresh`, and the page shows the change only after the next build.
And a site
from an upstream verso-blueprint has neither the page nor the Axioms row; nothing in IDEiL depends
on them.

The status colours of the graph, its legend, the summary and the stats page are one set of tokens
with a light and a dark value each (`--bp-color-status-*`, `Informal.StatusColors`), so a project
stylesheet that overrides one changes it everywhere.

# Blueprints from Code
%%%
tag := "arch-sites-autobp"
%%%

A project without a blueprint still has the data a blueprint is drawn from: its declarations, what
they depend on and how far they are proved. {api}`Ideil.Project.AutoBlueprint` reads it from the
project's build, without elaborating anything and without writing into the project (the choices
and the data's schema: {file}`docs/design/blueprint.md`, "The auto-blueprint extractor").

*Where it runs.* Reading the declarations means importing the project's modules, which runs the
project's `initialize` code, so it happens only for a folder the user trusts
({ref "arch-project-trust"}[Workspace Trust]: {name}`Ideil.Project.AutoBlueprint.run` checks
{name}`Ideil.Project.Trust.forWorkspace` itself, and the shell's chokepoint refuses
{name Ideil.UI.AppJob.autoBlueprint}`AppJob.autoBlueprint` first) and never in the editor's process.
For a project on IDEiL's toolchain
it runs in an `ideil-engine --serve` worker started for that request alone, through the supervised
engine's executable and the same spawn: the request
{name Ideil.Engine.Protocol.Req.autoBlueprint}`Req.autoBlueprint` is the one worker request
that is not an `Engine` field, answered through the handler `EngineMain` passes to
{name}`Ideil.Engine.Worker.serve`, and the worker is shut down after the answer, so the imported
environment (2–3 GB with Mathlib) never stays in a document's worker. The worker is the one a
supervised engine starts ({name}`Ideil.Engine.SharedRuntime.workerCommand`): on the toolchain's
shared runtime, after its runtime libraries passed the check, so the import is given Lake's
plugins as Lean's server gives them to a file
({name}`Ideil.Project.AutoBlueprint.pluginsFor`: what `lake --no-build setup-file` lists for a
header importing the modules, asked only when a lakefile of the project precompiles) and the
precompiled packages' initialisers run natively; the built-in engine when the check fails, and
again on the built-in engine when the shared runtime does not load. For another toolchain the
extractor's own source, compiled into IDEiL as text
({name}`Ideil.Project.AutoBlueprint.coreSource`),
runs under that toolchain's `lean --run` at utility class.

*What it reads.* {api}`Ideil.Project.AutoBlueprintCore` imports only `Lean`, so the same file is
the script. For every constant of the project's own modules it decides whether it is a declaration
(not an internal detail, a source range of its own, not a companion Lean generates for an inductive
type), and records its kind, ranges, signature, docstring, status, axioms (classified as the
verso-blueprint fork classifies them) and the declarations its type and value use, walking through
auxiliary lemmas and matchers to the next declaration. {name}`Ideil.Project.AutoBlueprint.plan`
chooses the modules (the root package's and its path packages'; a module that imports Verso is a
document; of two modules that declare one name, the later is skipped, except that a Comparator
challenge of the project is the module left out of such a clash, also when its solution module is
present: {name}`Ideil.Project.ComparatorLayout.challenges` finds the challenges as real folders
`Comparator/<Name>/` with a challenge's name holding a `Challenge.lean`, never reading
`comparator.json`) and lists the source modules
without build output; the `.ilean` files ({ref "arch-project-ilean"}[Built Modules]) add the uses of
each declaration. The challenges' `sorry`s are there by design, so each is listed on the front page
as
skipped, and its solution is counted.

*The cache.* One JSON file per module, keyed by the `.hash` files Lake writes beside the module's
`.olean`, `.olean.server`, `.olean.private` and `.ilean`, under
{api}`Ideil.Project.AutoBlueprintCache`'s directory ({env}`IDEIL_AUTOBP`); a run reads only the
modules
whose key changed and starts no process when none did. `Blueprint: Extract from Code`
({api}`Ideil.UI.RunAutoBlueprint`) runs it from the editor and puts the counts on the message
line; the generated site reads the cache.

# The Generated Site
%%%
tag := "arch-sites-generated"
%%%

A project without a Verso blueprint gets a site drawn from the auto-blueprint's data. The
generator lives in the verso-blueprint fork (the choice is in {file}`docs/design/blueprint.md`),
as `vbp code-site`, which reads a schema of its own (`verso-blueprint-code-1`,
the fork's `doc/schemas/code-site.schema.json`) and turns it into the same Blueprint state and
render model a written blueprint gives its generator, so the site has the fork's chapters, node
cards, dependency graph, node views, summary and Project Stats page with nothing drawn twice.

{api}`Ideil.Project.CodeSite` joins the two. The project a folder belongs to is decided once
({name}`Ideil.Project.AutoBlueprint.projectRoot`: a path package of a Lake workspace belongs to the
workspace), and `run`, `check`, `generate` and the lookups of an existing site all use it.
`generate` holds an exclusive file lock (`generation.lock`) in the project's cache folder
({name}`Ideil.Project.CodeSite.withGenerationLock`), so two generations of one project never run at
once: the system gives the lock back when its holder ends, however it ends, and the holder is named
in `generation.owner` ({name}`Ideil.Project.CodeSite.Owner`: process id, start time, program;
`selfOwner`, `ownerOf?`, {name Ideil.Project.CodeSite.Owner.alive}`Owner.alive`), so a generation
that has to wait can say for whom. A busy
lock is answered through `withGenerationLock`'s `onBusy` as
{name Ideil.Project.CodeSite.Result.busy?}`Result.busy?` and, in the editor,
{name Ideil.UI.AppMsg.codeSiteBusy}`AppMsg.codeSiteBusy`: the view waits
({name Ideil.UI.CodeSiteView.waiting?}`CodeSiteView.waiting?`, `retryAt`, `genForce` kept for a
forced build) and Build: Cancel ends the wait. Names on the generated pages are shown with a word
joiner after each `<` ({name Ideil.Project.CodeSite.shownName}`CodeSite.shownName`), so a
declaration's name can never read as a tag, while
ids and `lean:` targets keep the real name. It first runs the generator's own layout check on the
project's Comparator files ({name}`Ideil.Project.CodeSite.layoutProblems?`: `vbp comparator-check`,
which reads the files only); a project off the layout stops there, with the message line from
{name}`Ideil.UI.ComparatorText.layoutMessage` (the first rule broken and the count, or for the
single-challenge layout rule L1 and {cmd}[Blueprint: Migrate Comparator Layout…], which runs the
fork's `comparator-migrate` as a dry run, lists its moves in a dialog with Cancel selected and
makes them only after Move Files ({name}`Ideil.Project.CodeSite.migrate`, the reducer
{api}`Ideil.UI.RunComparatorMigrate`); the generator's lines go to the Build panel; the words
are the pure module
{api}`Ideil.UI.ComparatorText`, which also words a refused `vbp build` of a written
blueprint). Which modules are challenges {api}`Ideil.Project.ComparatorLayout` says from names
and kinds alone (the real folders `Comparator/<Name>/` with a challenge's name holding
`Challenge.lean`; it reads no file's content). It then builds each Comparator challenge
({name}`Ideil.Project.CodeSite.buildChallenges`: `lake build` of each challenge module, trusted
folders only), and runs the extraction (trust first), writes the data in the fork's format beside
the auto-blueprint's cache (`code-site.json`), runs the generator under the project's root at
utility class into `<cache>/<project>/site/` (when no challenge built, the generator is told why
with `--challenge-not-built` and each band says
it was not compared; when some built, every challenge is compared and the generator's own
build-record check reports an unbuilt one as not compared on its band; a generator that does not
know
`--challenge-not-built` is run again with `--no-comparator`;
{name}`Ideil.Project.CodeSite.comparisonOf`, {name}`Ideil.Project.CodeSite.Comparison`,
{name}`Ideil.Project.CodeSite.generatorArgs`), and records the module keys it read, a fingerprint
of the files the Project Stats page reads, the files the informal statements were read from with
their stamps, and the generator's identity ({name}`Ideil.Project.CodeSite.generatorId`) in
`site.json` (format `ideil-code-site-2`). `check` compares the current keys (Lake's `.hash` files,
nothing imported), that fingerprint, the statements' files and the generator with the record, and
names the first that changed. The data carries each declaration's informal statement when the
project has one ({api}`Ideil.Project.CodeSiteStatements`), taken from the first of four sources, in
this order of trust: a built Verso blueprint's manifest (the statement's HTML read back to Markdown
with its formulas, a formula typeset when that site was built by its copyable source, a reference
to a stored formula by the source it carries), a
leanblueprint folder's TeX ({api}`Ideil.Project.CodeSiteTex`: the statement
environments by their `\lean{…}` names, the macros as the KaTeX prelude, the prose as Markdown;
`\input` followed only inside the blueprint folder, real paths compared), LeanArchitect's
`@[blueprint (statement := …)]` docstrings read from the declaration's source, and a docstring with
math. Everything read is the project's text: the readers are linear with bounded nesting and sizes,
escape every Markdown-active character of the prose, keep links only to web and mail addresses and
never put a `$` inside a formula (fuzz targets `tex-statement`, `attr-statement`, `html-statement`);
the generator reads the Markdown with raw HTML as text and typesets the formulas as Blueprint math
after the prelude while it builds the site: pictures on the chapter pages, and for the graph's node
views one inert template per formula in the page of the graph, which the page's script copies into
the view in place of the reference the view's data carries (nothing is made into markup from a
text there). A formula the generator does not accept stays TeX for the page's KaTeX, and a site
whose formulas were all accepted loads no KaTeX file. `generator?` finds the generator through
{api}`Ideil.Project.SiteGenerator`: in the test build {env}`IDEIL_BLUEPRINT_GENERATOR`; else the
generator shipped in the app; else the project's own VersoBlueprint build.

The app's generator is built by the Lake package {file}`generator/` (beside {file}`manual/` and
{file}`proofs/`, so
IDEiL's own library depends on no Verso): it requires verso-blueprint, verso and subverso from the
project's forks at the revisions its manifest pins, and links `vbp`'s objects, as Lake would link a
plugin, into `libideil_vbp.dylib` against the toolchain's shared runtime.
{file}`scripts/generator-build.sh` fills its packages from checkouts already on the machine,
offline,
leaving out of verso-slides' copy the reveal.js theme fonts that only slide decks use (Source Sans
Pro stays), and {file}`scripts/bundle-app.sh` puts the library in `Contents/Frameworks` and fails a
bundle in which one of those fonts appears. The bundle also carries the five New Computer Modern
font files the generator typesets formulas with (`Contents/Resources/fonts/newcomputermodern`, the
files of the generator's `leantex` package, unmodified, with the package's licence and README),
and IDEiL names that folder to the app's generator in its environment
({name}`Ideil.Project.SiteGenerator.mathFontsDir?`); a project's own generator finds the fonts in
the project's packages. It runs as the engine
worker does ({ref "arch-engine"}[the shared-runtime worker]):
`ideil-engine-rt <toolchain>/lib/lean …/libideil_vbp.dylib code-site …`, after IDEiL's own
toolchain's runtime libraries passed the same check against the hashes compiled into the app;
when they do not, the project's own generator is used if there is one, else the message says why.
A project on another toolchain still gets its site; its headline says "not compared", with the
reason, because the generator (on IDEiL's toolchain) cannot import that project's build.

{cmd}[Blueprint: Create from Code] ({api}`Ideil.Project.Scaffold`, the command
{api}`Ideil.UI.RunScaffold`) writes a Verso blueprint from a generated site's data into a new folder
beside the project's library, never into one that exists (the shell answers with a free name, which
a dialog offers): its own Lake package requiring the project by path and the forks at the
generator's pins ({name}`Ideil.Project.Scaffold.generatorManifest`, the generator package's manifest
compiled in), with the project's own dependencies as path entries into the project's packages
folder, so that building it reuses the project's build. Every text from
the project reaches the generated files only as a Lean string literal or as Verso inline text with
each ASCII punctuation character escaped (a formula or inline code as a code span, which holds
anything but a backtick); labels and file names come from a fixed alphabet, and a module name goes
into an `import` line only as guillemet-quoted components. The folder is filled under a temporary
name and renamed into place, so a failure leaves nothing.

The generator lays out and draws every view of the dependency graph while it builds the site
(verso-blueprint's `Informal.GraphLayout`, the layered layout of the PILean library, in Lean):
the first drawing is in the graph page, the others are files of the site's data folder the page
fetches when it shows them, so a served page runs no layout and IDEiL passes the generator
nothing for the graph. The build message ends with the kernel replay's outcome
({name Ideil.Project.SiteGenerator.replayNote}`SiteGenerator.replayNote`); it is shown once the
site is open, in place of the opening message ({name Ideil.UI.SiteOpen.note?}`SiteOpen.note?`).
The generator adds to the folder it writes into and removes nothing, so each generation writes
into an empty folder ({name Ideil.Project.CodeSite.nextSite}`CodeSite.nextSite`) that
{name Ideil.Project.CodeSite.replaceSite}`CodeSite.replaceSite` renames into the place of the
earlier site once the generator succeeded; a failed generation leaves the earlier site as it
was.

The kernel replay that runs inside the generator checks the site's declarations with two
checkers of the project's Lean toolchain, `con-leche` and `con-ron`, and accepts only when both
accept ({file}`docs/design/site-kernel-replay.md` is the design). IDEiL's part is what it hands the
generator. The generator looks for the checkers in `LEAN_SYSROOT`'s `bin`: for a site from code
{name Ideil.Project.CodeSite.sysrootOf?}`CodeSite.sysrootOf?` gives the project's own Lean
installation and {name Ideil.Project.CodeSite.sysrootEnv}`CodeSite.sysrootEnv` sets it, or
removes an inherited value when that installation is not there, so the replay finds no checker
rather than another installation's. The three variables with which the generator would take
other programs for the checkers, or switch the replay off, are removed from the environment of
every generator IDEiL starts ({name Ideil.Project.replayCheckerEnv}`replayCheckerEnv`, which
{name Ideil.Project.CodeSite.replayEnv}`CodeSite.replayEnv` and
{name Ideil.Project.replayRecordEnv}`replayRecordEnv` add); only the test build takes them from
test hooks, which the replay flow's stand-in checkers use. The record of exports both checkers
accepted is a file named {name Ideil.Project.replayRecordName}`replayRecordName` beside the
generated site, or in IDEiL's blueprint cache for a written blueprint, never in the project.

{api}`Ideil.UI.RunCodeSite` takes Blueprint: Open, Build, Rebuild (force) and Reveal before the
Verso blueprint's handlers when the workspace has none (no Verso blueprint detected, or the shell's
check found that the detected one has no Verso generator), and Open Site Generated from
Code in any workspace. The jobs are {name Ideil.UI.AppJob.codeSite}`AppJob.codeSite` (a `blueprint`
effect: it imports the
project), `codeSiteCheck` (in process) and `serveCodeSite`, whose trust subject is the project, not
the cache folder that holds the site; the server is the project's in-process one, so the web tab's
toolbar, its `Lean` button and the `lean:` links work as on any site. Freshness follows the build:
the end of a Lake build while the site is shown asks for a check, and so does a saved file of the
project that is not a Lean file (a TeX statement, the README, the licence) or is a Comparator
challenge's `Challenge.lean` ({name}`Ideil.UI.CodeSiteView.challengeSrcs`, from
{name}`Ideil.Project.CodeSite.challengeSources`: no build of the default targets rebuilds it, and
the band's verdict comes from it), two seconds after the last save; a stale site is regenerated in
the
background under the freshness banner, and its tabs
reload in place. When a blueprint build or a
regeneration ends, the site's web tabs also forget the page declarations they read
({name Ideil.UI.State.webDeclsRefresh}`State.webDeclsRefresh` in {api}`Ideil.UI.RunWebJump`) and ask
again: a rebuild can change only the
manifest, from
which a graph page's node declarations are read, so the toolbar's `Lean` would otherwise keep the
old answer.

The Verso blueprint's own fingerprint ({ref "arch-sites-fresh"}[Freshness]) also counts, when the
site has the Project Stats page, the files the page reads and no chapter imports:
{name}`Ideil.Project.BlueprintCache.statsInputs` (README, licence, every `comparator.json`, every
Lean file under the root and every file under `Comparator/`, following no link, at most 20,000
files and 12 levels) as one more chapter entry, `statsChapter`.

# The Viewer for the Terminal Editor
%%%
tag := "arch-sites-viewer"
%%%

The terminal editor has no web view of its own. {api}`Ideil.Project.Viewer` starts the GUI binary as
a viewer — `ideil-gui --viewer <url>`: one native window, one web view, no editor — with a pipe on
its standard output, and hands the lines it prints to the terminal editor's shell, one job per line.
Each line is an event, `kind<TAB>id<TAB>arg`: `jump` for a Lean link (the terminal editor then opens
the declaration), `closed` when the window closes. {name}`Ideil.Project.Viewer.available` decides
whether a window can appear at all — {env}`IDEIL_VIEWER` is not `off`, there is no `SSH_CONNECTION`,
`launchctl managername` reports a GUI login session, and a binary exists (in the test build
{env}`IDEIL_GUI_BIN`; else beside the running executable, else the installed app) — and the caller
falls
back to the system browser otherwise. Help ▸ Documentation in the terminal editor takes the same
path.

# Testing
%%%
tag := "arch-sites-tests"
%%%

The server is tested on its pure parts (request heads, paths, ranges, content types) and by running
a real server against a temporary directory, including two keys at once and a second key that must
not stop the first ({file}`LeanTests/HelpMenuDocsServer.lean`).
{file}`LeanTests/ServeHardening.lean` tests
who may read
through it: the checks of `Host`, `Origin` and the token, {name}`Ideil.Project.Serve.respond` over a
model file system (a link out of the root refused and never read), and a real server with links to
a file and to a directory outside its root, foreign headers, missing and wrong tokens, 32 idle
connections and a silent one. The freshness logic ({file}`LeanTests/BlueprintFreshness.lean`) is
tested on its pure parts — every case of the verdict, the stale chapters, the changed pages — and
on projects written to a temporary directory: the fingerprint is stable and reads nothing the second
time, each class of input changes it while unrelated files do not, only the chapter that was edited
is stale, a site built outside IDEiL is adopted, and records survive into a new
process.
{file}`LeanTests/ResidentBuilds.lean` drives a resident session through a fake `lake` that speaks
its
protocol: requests and their `done` lines, the `prepare` hint, a failing build, a session that
restarts itself, Cancel, and a request for another workspace. The pty suite runs the
blueprint flows end to end on a fixture project with a fake `lake`
({file}`tests/fixtures/blueprint/`),
and the GUI suites open sites in real web views; the flow `stats` of {file}`tests/gui/app-flows.sh`
opens each test project's Project Stats page from the site's left bar in IDEiL's web view and
checks its numbers, the headline card or the hint, light and dark, and the link to the summary.
The page's markup, the statistics and the Comparator comparison are tested in the fork, on
fixtures with a `sorry`, extra axioms, `native_decide`, and challenges that match their solution
or differ from it in each way. On real blueprints, the measurements are in
{file}`docs/design/blueprint.md`: an unchanged open is `fresh` in about a millisecond, and a
one-chapter
edit rebuilds through the resident session in a few seconds.

The auto-blueprint is tested on a fixture project (`tests/fixtures/autobp`: a `sorry`, a theorem
that depends on it, an axiom, `native_decide`, a private theorem, an edge only through an auxiliary
lemma, a `module` file, two modules that declare one name), built in a temporary directory by
`ideil-engine-test --auto-blueprint` ({file}`LeanTests/AutoBlueprint.lean`): restricted mode starts
nothing; the worker's data is checked declaration by declaration; a second run reads no module and a
rebuilt module alone is read again; under 4.34.1 and 4.36.0-rc2, when installed, the script route
gives the same declarations. {file}`LeanTests/AutoBlueprintUi.lean` checks the command, its trust
prompt
and the shell's chokepoint.

# The Bundled Books
%%%
tag := "arch-sites-books"
%%%

Two Lean books are built with the same pipeline as the manual: the Lean Language Reference
(its `v4.36.0` tag) and Theorem Proving in Lean (its newest revision, written for Lean 4.33 and
4.34: the document is built on IDEiL's 4.36.0 toolchain, its examples on Lean 4.34.0, whose
definitions match the text). Both are Apache-2.0 at repository level. Only the Reference is
bundled: Theorem Proving in Lean has no revision for IDEiL's Lean version, so it stays a link of
the Library until one exists, and nothing of it enters the app. {file}`scripts/books-build.sh`
fetches each pinned source once (a shallow clone, `--fetch`), builds a patched copy against the
forks of verso and subverso that the manual pins, with their packages cloned from the manual's own
build so that Lake fetches nothing, and generates the site. The patches make a site work offline
and under a path prefix: no analytics script, relative asset paths, no remote cross-reference data
(the Reference's few links into the separate tutorials site become plain links). A fingerprint of
the pin, the script, the forks' pins and the link writer decides whether a built site is still
fresh, as for the manual.

After generating, the executable `ideil-book-links` (in the manual's package) runs
{api}`Ideil.Project.BookLinks` over every page: after each Lean example (a run of code blocks with
only white space, their outputs and hidden setup lines between them) it adds a small link,
{name}`Ideil.Project.BookLinks.linkLabel`, to `lean:scratch/<the block's code, percent-encoded>`.
The code is the block's text without what Verso puts inside a block that is not code
({name}`Ideil.Project.BookLinks.hiddenClasses`: an example's messages, the tactic states). The links
show only in IDEiL's web view: the page's style hides them unless the root element has
`data-lean-links`, which the web view sets. A press on one puts the code into the Scratchpad's
input with its newlines and keeps the focus where it was, raising no window (`RunWebJump`,
{name Ideil.UI.RunWebJump.Jump.scratch}`Jump.scratch`,
{name Ideil.UI.State.scratchFillFromPage}`State.scratchFillFromPage`, `showScratchPanel`): the input
is marked as a page's
({name Ideil.UI.ScratchState.fromPage}`ScratchState.fromPage`, set by `setPageInput`; the panel's
head row and the code's lines,
`pageRows`) until it is `edited`. The Scratchpad's Run button runs it after the last command of the
Lean file in the other group, which it focuses (`scratchRun`), and Enter does not; a page's code
gets no recovery copy (`copyPlan` skips it); a page cannot run code by itself.

Which links act depends on where their page comes from ({name}`Ideil.UI.WebSource`, from the
documentation server's base, the bundled books it serves,
{name Ideil.UI.SiteState.docsBooks}`SiteState.docsBooks` from
{name Ideil.UI.AppMsg.docsServed}`AppMsg.docsServed`, and the blueprint's or generated site's
server): {name Ideil.UI.WebSource.allows}`WebSource.allows` lets
`lean:scratch/…` act only on the bundled books' pages, and `lean:decl`, `lean:source` and IDEiL's
source links on IDEiL's own pages (the manual, the books, blueprint and generated sites); on an
internet page or a file neither acts ({name Ideil.UI.State.webLinkRefusal?}`State.webLinkRefusal?`).
A tab's link may come from the page
shown or the one a navigation under way is going to ({name Ideil.UI.WebTab.navTo}`WebTab.navTo`,
{name Ideil.UI.WebTab.loading}`WebTab.loading`). Addresses
are judged by `WebScheme`: `outsideOk` (http, https and mailto go to the system), `navOk` (what a
page may load in the tab itself: http, https, `about:`, and from a local file another local file)
and `verdict`. The native delegate reports every navigation to another origin and every new window
as an `open`, which {name Ideil.UI.State.webAskOutside}`State.webAskOutside` passes through the
press gate and {name Ideil.UI.WebScheme.verdict}`WebScheme.verdict`; a
`mailto:` navigation goes the same way, and its `fail` changes nothing. The terminal editor's viewer
window reports a press on a link as `jump\t1\t<link>\t<page>\t<next>` and reads its address from
standard input with `--viewer -`.

```
  pinned source ─▶ patched copy ─▶ lake build ─▶ generate ─▶ ideil-book-links ─▶ checks ─▶ site
                        ▲
     manual/.lake/packages (forks of verso, subverso)
```

{file}`scripts/bundle-app.sh` runs the script for the Reference (a fresh site is not rebuilt, and no
build touches the network) and copies the site into the bundle as
`Contents/Resources/books/reference`, with the Library's catalogue as
`Contents/Resources/library/catalogue.txt`. Help: Documentation
serves the manual and the books from one server, {api}`Ideil.Project.Docs`'s
{name}`Ideil.Project.Docs.sites`: the server's mounts ({name}`Ideil.Project.Serve.Site.mounts`)
put the manual at {file}`manual/` and each book at its id below the one path token, and the token's
root
is a page listing them ({name}`Ideil.Project.Docs.indexPage`: the manual, then under "Lean books
(community)" each book with its authors, its licence as its files state it, the licence text and
its source). Help: Documentation opens the manual itself ({name}`Ideil.UI.RunHelp.manualPage`);
the manual's front page links the Reference (`../reference/`) and the listing (`../`). Each
mounted site is answered from its own root with every check of the server (the
token, `Host` and `Origin`, `..` refused, a link out of the site refused), and a first segment
that names no site is 404. One origin for all of them keeps the links between the listing, the
manual and the books inside the web tab, while a link to any other site (the Reference's links
into the tutorials, its source links) opens the browser as on every IDEiL site, so nothing in a
bundled book needs the network. The books are found beside the manual
({name}`Ideil.Project.Docs.booksBeside`: the bundle's `books/`, the source tree's
`.lake/books/site`) or in {env}`IDEIL_BOOKS`; a stand-in manual ({env}`IDEIL_DOCS`) comes alone, and
without
a book the manual is served alone, at the root. The Library's scan records which books are
served ({name}`Ideil.UI.LibraryScan.books`), so the Reference's *Open* shows its page in the
documentation's tab ({name}`Ideil.UI.State.helpDocsAt`) and a build without it says so.

```
  /<token>/            the listing (Docs.indexPage)
  /<token>/manual/…    Contents/Resources/docs/html-multi
  /<token>/reference/… Contents/Resources/books/reference
```

# The Library
%%%
tag := "arch-sites-library"
%%%

The Library page lists the books and games of a catalogue that ships with IDEiL
({file}`mac/library/catalogue.txt`, read by {api}`Ideil.Project.Library` from the bundle's resources
or
the source tree; the test build may name another file, so that a test's book is a local `file://`
repository). Its format and rules are pure ({api}`Ideil.UI.LibraryState`): one `[id]` per item, `key
= value` lines with the title, the authors and the web page, and for an item IDEiL downloads or
bundles the licence as the item's files state it, the source,
the revision Get fetches and the commit it must arrive at, the toolchain, Update's tag (`v{lean}`),
the size and `needs`, what the item's Lean files need that Get does not download (shown in Get's
dialog and on the row). The kinds: `get`
(downloadable: Mathematics in Lean), `included` (built and bundled: the Reference) and `link`
(opened in the browser only: the page shows a link's title, authors and address and nothing else
of its row, {name}`Ideil.UI.Library.facts`). The parser turns a `get` row without a
stated licence, or with a source that is not `https://`, into a link, and the buttons of a row
({name}`Ideil.UI.Library.actions`) never include Get for any other kind, which the theorem
`IdeilProofs.UI.Library.actions_get_only` proves ({ref "proved-IdeilProofs.UI.Library"}[Proved
Properties: the Library]).

Get and Update run git as a call of IDEiL's own in IDEiL's own folder, so workspace trust classes
them as a program IDEiL chooses ({name}`Ideil.UI.Effect.tool`): an empty repository made with no
template (so no hook) in a partial folder, one shallow `git fetch` of the revision, a checkout.
Each call has the guarded arguments of IDEiL's own git calls
({name}`Ideil.Project.Git.guardedArgs`) and more ({name}`Ideil.Project.Library.fetchGuards`): only
the source's protocol, no hooks, no submodules, symbolic links checked out as plain files, and the
source and the ref after `--end-of-options`. The processes start at utility class, their progress
lines go to the item's row, and Cancel ends git and every process it started. Every git call goes
through {name Ideil.Project.Git.guardedArgv}`Git.guardedArgv` with the Library's runner
({name Ideil.Project.Library.guardedGit}`Library.guardedGit`), so it is made only after
the repository's filter drivers were read. Only a complete fetch replaces anything: the partial
folder is renamed into place; Update first moves the old copy to the Trash (or deletes it with
`IDEIL_TRASH=off`, which its dialog then says,
{name Ideil.UI.Library.updateDialog}`Library.updateDialog`'s `trash`) and drops its trust
record only after the copy has gone (`trustRecorded`). Remove (`removeDialog`) does the same with
the folder. A partial folder `.<id>.partial-<digits>` (`partialId?`) holds an owner file
(`.git/ideil-library-owner`, the fetching process); `running` lists the fetches of this process,
`stopAll` (the quit command) cancels them, and `sweepPartials`, run by every scan (`scanDir`) and at
the start of a fetch, removes the partial folders no running fetch owns.

The record a download leaves (`ideil-library`) and the catalogue are read as untrusted text:
{name}`Ideil.Project.Library.recordSafe` keeps only values within their rules
(`recordValueOk`: at most 256 characters, no control, bidirectional or invisible character, the
first line of a key counting; `commitOk`: 40 lowercase hexadecimal digits), when the record is
written and when it is read; {file}`lean-toolchain` and the record are read with
{name Ideil.Rt.IO.readControlText}`Rt.IO.readControlText`. A catalogue that cannot be read is an
error on the page
({name Ideil.Project.Library.unreadableCatalogue}`Library.unreadableCatalogue`), a record that
cannot be read a folder error
({name Ideil.UI.LibraryScan.folderErrors}`LibraryScan.folderErrors`,
{name Ideil.Project.Library.installedScan}`Library.installedScan`), and Update names the book's open
tabs with
unsaved changes ({name Ideil.UI.Library.dirtyLine}`Library.dirtyLine`, at most `dirtyShown` names).

The downloaded folder is someone else's code, so the reducer ({api}`Ideil.UI.RunLibrary`) asks for
its trust when a download ends and opens the trust prompt for exactly its subjects
({name}`Ideil.UI.State.openTrustPromptFor`); the user's answer records it or leaves it restricted.

```
  catalogue ─▶ page ─▶ Get ─▶ licence dialog ─▶ git init / fetch / checkout ─▶ rename into place
                                   │ Cancel: nothing                              │
                                   ▼                                              ▼
                              nothing fetched                     trust check ─▶ trust prompt
```

The folder is {env}`IDEIL_LIBRARY`, else the rule of IDEiL's caches ({api}`Ideil.Project.CacheDir`);
the test harnesses set `IDEIL_LIBRARY=off` and the test executables switch it off, so no suite
writes a user's Library.

# Modules
%%%
tag := "arch-sites-modules"
%%%

: {api}`Ideil.Project.BlueprintCache`

  The fingerprint, the records, the verdict, changed pages, the generator's options.

: {api}`Ideil.Project.BlueprintAnchors`, {api}`Ideil.Project.BlueprintManifest`

  A declaration's node on a site, from the pages' anchors or the manifest; the Ready to Prove page;
  a source anchor's file.

: {api}`Ideil.Project.Serve`, {api}`Ideil.Project.Docs`

  The keyed in-process static server; where the manual is.

: {api}`Ideil.Project.SiteMarks`

  Whose rules a served blueprint site's marks follow: the site's Project Stats page read when it
  is served ({name}`Ideil.UI.SiteMarks.ofStatsPage`: schema exactly 9, the shipped generator's
  ({name}`Ideil.UI.SiteMarks.twoCheckerSchema`), or not known: a site of an earlier revision of the
  fork, of schema 8 or 7, is not known), for the web tab's frame line
  ({name}`Ideil.UI.State.siteNote?`).

: {api}`Ideil.Project.OwnSource`

  Where IDEiL's own source is, and which of its files a manual link may open.

: {api}`Ideil.Project.Viewer`

  The standalone web viewer for the terminal editor.

: {api}`Ideil.Project.BookLinks`

  The Open in Scratchpad links after the code blocks of the bundled books.

: {api}`Ideil.Project.Library`, {api}`Ideil.Project.CacheDir`, {api}`Ideil.UI.LibraryState`,
  {api}`Ideil.UI.Library`, {api}`Ideil.UI.RunLibrary`, {api}`Ideil.UI.PxLibrary`

  The Library: the catalogue, the folder, Get, Update and Remove; the page, its reducer and its
  pixels.

: {api}`Ideil.Project.AutoBlueprint`, {api}`Ideil.Project.AutoBlueprintCore`,
  {api}`Ideil.Project.AutoBlueprintCache`, {api}`Ideil.UI.RunAutoBlueprint`

  A project's declarations and their dependencies from its build: the request and its routes, the
  extractor (also the other toolchains' script), the cache directory, the command.

: {api}`Ideil.Project.CodeSite`, {api}`Ideil.Project.CodeSiteStatements`,
  {api}`Ideil.Project.CodeSiteTex`, {api}`Ideil.UI.RunCodeSite`

  The generated site of a project without a Verso blueprint: the data in the fork's format, the
  informal statements and their TeX, the generator, the record and the freshness check; Blueprint:
  Open and its kin in the reducer.

The blueprint builds themselves, one-shot and resident, are in {api}`Ideil.Project.Build`
({ref "arch-project-build"}[Builds]).
