# Fork inventory: what the `sbs` branches add

The owner's forks of the Verso tool chain carry IDEiL's changes on a branch `sbs` in each of
`eric-vergo/verso`, `eric-vergo/subverso` and `eric-vergo/verso-blueprint`. The aim is to bring this work
onto each fork's trunk through one pull request per fork (opened inside the owner's forks only), after the
trunk has been synchronised with the upstream project. This file lists, per fork, what `sbs` adds over the
trunk, grouped by theme, what in it assumes IDEiL, what is not yet at upstream quality, and how far the
trunk is from upstream. Figures are as of 2026-11-14, after `git fetch upstream`. The state of the pull
requests is in `docs/status/WP8-R8-D1.md`.

IDEiL pins the `sbs` heads: verso `ea2e2ab3`, subverso `7202fb62`, verso-blueprint `0d3ba8fd`
(`manual/lake-manifest.json` and the test projects' manifests).

## subverso

- **Trunk:** `main`, 14 commits behind `upstream/main` and none ahead (upstream is on Lean
  `v4.36.0-rc2`). `sbs` branches from the fork's `main` of 2026-11-09.
- **What `sbs` adds:** one feature, 2 commits, 6 files, about 400 lines.
  - *Declaration source lookup:* `Module.findDecl?` (`src/SubVerso/Module/Decl.lean`) finds the command that
    defines a declaration in extracted module data and returns its highlighted code, range, kind and defined
    names; by name, then by a source position the caller supplies (anonymous and derived instances), then
    by the nearest defined prefix (constructors, recursors, equation lemmas). Tests in `InternalTests.lean`,
    `Tests.lean` and `small-tests/Small/Decls.lean`; a README section.
- **Assumes IDEiL:** nothing. The lookup is a general API; verso-blueprint's code-site generator uses it.
- **Upstream quality:** written in the project's style (module system, `public section`, copyright header,
  tests across toolchain versions in the test driver). Against today's upstream `main` it conflicts in three
  places where both sides added lines (the imports of `src/SubVerso.lean` and `InternalTests.lean`, and test
  cases at the ends of `InternalTests.lean` and `Tests.lean`); the branch `sbs-main` resolves them by keeping
  both sides.
- **Stands in the way of upstreaming:** only review; the full test driver needs every toolchain of
  `demo-toolchains`, which upstream CI provides.

## verso

- **Trunk:** `main`, 1 commit behind `upstream/main`, none ahead. Upstream `main` is on Lean
  `v4.36.0-rc2`; `sbs` stays on the `v4.35.0` line (it branches from the toolchain bump to 4.35), because
  IDEiL builds against 4.35. The fork's `main` is 47 commits past the point where `sbs` branched.
- **What `sbs` adds:** 5 changes, 10 commits, 24 files, about 780 lines.
  - *Dark theme for manual HTML:* a light/dark switch that follows the operating system's preference and a
    toggle, with the colours of the page chrome, search box and code (`VersoManual/Html/Style.lean`,
    `static-web/theme-preload.js`, `static-web/theme-toggle.js`); browser tests; a release-notes entry.
  - *The find page's title:* opening `find/` without a name keeps the page's title (a one-line change in
    `static-web/find.js`, with a browser test).
  - *Vendored Markdown renderer:* manual sites ship the docstring Markdown renderer (marked) with the site
    instead of loading it from a CDN; its licence is added to the licence list.
  - *Docstrings:* a change to how docstring Markdown is parsed (`VersoManual/Docstring.lean`,
    `VersoManual/Markdown.lean`), with tests. Held: see `docs/status/WP8-R8-D1.md`.
  - *Page tag anchors:* a page's title carries its part's HTML id, so a link to the page's tag lands on it;
    a test module.
- **Assumes IDEiL:** nothing; no IDEiL name or path appears. The dark theme's `data-theme` attribute on the
  root element is a general hook any viewer can set.
- **Upstream quality:** small, tested commits with neutral messages. Two of the five touch code that upstream
  has since rewritten: upstream `main` replaced the HTML template syntax in `VersoManual.lean` and
  `VersoManual/Html.lean` and introduced a heading type that gives a page's title its id. A merge into the
  synchronised trunk therefore needs the dark theme's template additions ported to the new syntax, and the
  page-tag change checked against upstream's heading (it may now be redundant). The branch `sbs-main` holds
  that merge (local, not pushed).
- **Stands in the way of upstreaming:** the port to upstream's new template syntax; one change the owner
  holds back.

## verso-blueprint

- **Trunk:** `v4.35.0` (the fork has no `main`). Evidence: it is the upstream repository's default branch
  (`refs/remotes/upstream/HEAD -> upstream/v4.35.0`) and the fork's default branch on GitHub, upstream keeps
  one branch per Lean release (`v4.28.0` … `v4.35.0`, no `v4.36.0` yet), and the fork's `v4.35.0` equals
  upstream's (0 commits apart). `sbs` contains it and is 139 commits ahead; it merges into upstream's
  `v4.35.0` without a conflict.
- **What `sbs` adds:** 23 feature branches merged, 139 commits, 125 files, about 16,000 lines added. By theme:
  - *Side-by-side nodes:* a node rendered beside its Lean declaration source (highlighted from recorded
    constant positions or from the printed signature), typography and column widths, wide display formulas
    fitted to the column, folded proofs and compact hovers in narrow panes, one-column cards for statements
    without Lean.
  - *Dependency graph:* a node view (statement beside the Lean declarations, axioms by class, editor links on
    signature rows), a neighbourhood view, an initial view named by the graph block, layout at build time,
    the first view drawn as soon as the page is parsed, a readable starting scale for large graphs, nodes
    painted from shared status colour tokens.
  - *Sites generated from compiled code (`vbp code-site`):* a Blueprint site from compiled-code data, with
    informal statements and a TeX prelude, module docstrings on chapter pages, declarations as API and search
    entries, link checks on the generated HTML, the Comparator challenge built and compared (with a reason
    when it is not built).
  - *Project statistics:* captured with the render model, a Project Stats page on every generated site
    (identity read from the project's root files, Lean line counts, Comparator headline, chapters in order,
    an opt-out that removes an earlier page), a JSON schema.
  - *Work queue page* of nodes ready to formalize, with statements and numbered titles.
  - *Theme and chrome:* a dark theme following `data-theme` and the operating system, a navigation sidebar
    with external links and a theme switch, status colour tokens, the contents backdrop's click bound from the
    page script.
  - *Build:* reproducible output options, resident build sessions (`vbp build --resident`) and incremental
    preparation, shared declaration views across analyses, UTF-8 byte scanning of Lean source.
  - *Assets:* d3 and d3-graphviz shipped with generated sites instead of loaded from a CDN.
  - *Lean source anchors* for viewers that embed a page (`lean:` jump links shown only when the page's root
    has `data-lean-links`).
  - Documentation for each feature and Lean and browser tests (dark theme, sidebar, side-by-side, code-site,
    graph node views, offline graph libraries).
- **Assumes IDEiL:** no IDEiL name or path. Two features are shaped by an embedding viewer but are general:
  the `lean:` jump links (hidden unless a viewer sets `data-lean-links`) and the code-site generator, which
  a downstream tool runs. The `chore: require subverso with declaration-source lookup` commit makes the
  package depend on the subverso feature above, so subverso's change has to land first (or the requirement
  points at the fork until it does): the lakefile requires subverso from `eric-vergo/subverso`
  at the branch `feat/declaration-source`, with a comment saying so.
- **Upstream quality:** conventional commit messages, documentation and tests per feature; the size (16,000
  lines) is the obstacle: upstream would want it in reviewable pieces, roughly one pull request per theme
  above. The vendored d3 and d3-graphviz files need their licence notices checked at the source before an
  upstream offer, and the repository has no LICENSE file (the owner decides at the release audit).
- **Stands in the way of upstreaming:** splitting into per-theme pull requests, the subverso dependency, the
  licence notices, and a Lean 4.36 line when upstream opens one.

## Screen of messages and diffs

Every commit message and every added line on the three `sbs` branches was searched for text about weaknesses
in other people's software and for IDEiL-internal identifiers. verso-blueprint and subverso: nothing found;
the words that matched are about the forks' own new code (a link filter on generated pages, tests with
hostile input). verso: one finding, reported to the owner privately; its pull request is held until the
owner decides.
