# WP7-BP4: the generated blueprint site for any built project

Status: accepted (round 7, package BP4), from `docs/PLAN-7.md` §3.4 BP4 and
`docs/research/round7/AUTO-BLUEPRINT.md` §3–§6. Evidence: `docs/status/WP7-BP4.md`.

## Where the generator lives

The brief named two places: a program on IDEiL's side that uses the fork's page components as a
library, or a generator entry in the fork fed with BP3's JSON.

**Chosen: a generator entry in the fork, `vbp code-site`, fed with a schema the fork defines
(`verso-blueprint-code-1`, `doc/schemas/code-site.schema.json`); IDEiL converts BP3's data to it.**

- The fork's site is not a set of page components to call: it is a Verso document traversed with a
  render model (`Informal.RenderModel`: the node registry, the graph, the summary, the stats). The
  generator builds the same Blueprint state a written blueprint registers (one node per declaration,
  its Lean declaration attached with status, axioms, range and a rendered signature, statement and
  proof uses, the module as group), captures the render model from it the way
  `blueprint_render_model%` does, and renders a generated document (a chapter per module, a node
  block per declaration, the graph, the summary) through `blueprintMainWithPreviewData`. Every page
  kind of the fork comes out as it is on a written blueprint: chapter cards, the graph with its
  group view and node views (BP2), the summary, the Project Stats page (BP9, BP13), the sidebar,
  search, light / dark. Drawing them again on IDEiL's side would duplicate the fork and drift.
- A program on IDEiL's side would make IDEiL a Lake dependent of verso-blueprint (and of verso-slides,
  ProofWidgets, lean-vir), which IDEiL's build does not have and could not fetch on this connection.
- For a fork user who has never heard of IDEiL it is a documented input format and a command, like
  any static-site generator: any tool that reads a build can write the file. Nothing in the fork
  names IDEiL; the format tag is the fork's.
- Small generic fork changes it needed, each its own commit: a pure `summaryOfState`, a graph
  block's `initialView`, `renderPlainDecl` (a declaration from its printed signature), and the
  `vbp build --no-stats-page` hand-on (the stats chain's follow-up b).

## Choices

1. **IDEiL finds the generator** (`Ideil.Project.CodeSite.generator?`): `IDEIL_BLUEPRINT_GENERATOR`,
   a `vbp` beside IDEiL's executable, else the project's own VersoBlueprint build. Shipping a `vbp`
   in the bundle is not done here (`scripts/bundle-app.sh` is another package's hot file and the
   bundle would need IDEiL's build to build the fork): a project with neither gets a message.
2. **The site lives in the auto-blueprint's cache folder** for the project (`site/`, the data
   `code-site.json`, the record `site.json`), never in the project.
3. **Freshness follows the build**: the record holds BP3's module keys (Lake's `.hash` files) and a
   fingerprint of the files the stats page reads; a check needs no import. It runs on Open and when a
   Lake build ends while the site is shown; stale → regenerated in the background under the
   blueprint banner, the tabs reload in place.
4. **Which commands it takes**: Blueprint: Open (and its forms), Build, Rebuild (force) and Reveal,
   before the Verso blueprint's handlers, only when the workspace has no Verso blueprint: none
   detected, or a detected `blueprint/` folder without a Verso generator (`CodeSite.versoBlueprint`:
   `BlueprintMain.lean` / `VbpMain.lean`, or `VersoBlueprint` in the manifest). The detection itself
   is BP7's; until it lands the reducer asks the shell once per root (on a tick) when a blueprint was
   detected but has no site.
5. **Trust**: generating is a `blueprint` effect (it imports the project), serving the generated
   site a `site` effect whose subject is the project, not the cache folder. Restricted → the trust
   prompt, the open kept for **Trust**.
6. **The stats page's freshness gap** (BP16 item 3, follow-up a): with the page on (the project's
   VersoBlueprint has `Commands/Stats.lean`, the generator and flags do not turn it off), the Verso
   blueprint's fingerprint adds the README, licence, `comparator.json` and every Lean file under the
   root as one more chapter entry, `Project Stats`.

## Defaults taken, pending the owner's review

- **Blueprint: Open generates without asking** on a project without a Verso blueprint (the spec's
  "offers it"): the message line says it is generating from the compiled code. VS Code's pattern
  would be a notification with a button; the open is already the user's request for a site.
- **A new palette command, Blueprint: Open Site Generated from Code**, opens the generated site in
  any project (also one with a Verso blueprint, where Blueprint: Open keeps opening the written
  blueprint). Not in a menu (exemption list).
- **Blueprint: Build / Rebuild (force)** on a project without a Verso blueprint regenerate the site
  (from the changed modules / every module).
- **Nodes are numbered as the fork numbers them** ("Theorem 3.3", "Definition 5.1"): theorems are
  theorems, every other declaration kind a definition; the declaration's name is in its Lean card.
- **The graph opens on the module view above 300 declarations** (the research's threshold).
- **The headline card is "not compared"** for a project with a Comparator challenge: the
  comparison needs the solution's environment, which the generator does not load.
- **The order of the site**: Home, the module chapters in BP3's order, Dependency Graph, Blueprint
  Summary, Project Stats (the written blueprints' order). No Ready to Prove page (every node has
  Lean code).

## Not done

- **The ego view** (k hops around a declaration) of the spec is not built: the fork's graph renders
  precomputed DOT variants, and an ego view needs either a DOT variant per node (too many on a large
  project) or a DOT emitter in the page's script. The node view's Uses / Used by links and the
  module view are what a large graph has for now.
- **Layout at generation time**: the fork lays the graph out in the page (its vendored Graphviz);
  the DOT is computed at generation time.
- **Semantic highlighting and hovers in the source excerpts**: the excerpt is the source text; the
  signature is the printed one, without hovers.
