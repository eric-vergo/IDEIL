# RV-BP, reviewer A: behaviour and safety

Track: Blueprint (the extractor, the site generated from code, statements beside Lean, the
generator in the bundle, leanblueprint folders, the Project Stats page). Packages BP2, BP3, BP4,
BP4b, BP4c, BP5, BP7, BP8, BP9, BP10, BP11, BP13, BP16, reviewed as they stand on main at
`6588a273`, and the verso-blueprint fork's `sbs` at `c5918d6f` (only the code this project added).

## Verdict

**Sound with changes.** No security boundary is crossed: extraction, generation and serving run
only for trusted folders, plugins and the project's own `vbp` load only after that check, nothing
is written into the project, and the fork's text sinks escape project text (Markdown read with
raw HTML as text, links limited to web and mail schemes, the TeX prelude's angle brackets
replaced, KaTeX untrusted). Three behaviour defects should be fixed before the generated site is
relied on: the site is looked up under a different cache folder than it is written to when the
open folder is not the Lake workspace root (A1); the stats-input walk follows symbolic links,
leaves the project and does not end on a link cycle, on the UI loop for Verso blueprints (A2,
the bug class FX5 fixed elsewhere the same morning); and the freshness record leaves out the
informal statements' sources, so a TeX edit leaves the site "fresh" (A3). The rest is minor.

How things were run: scratch Lean files under `/tmp/rev-rv-bp-*`, run with the toolchain's
`lean --run`, the search path of the built copy `/Users/eric/Github/IDEIL-wt-qa` (head
`4f24d848`; the track's sources are identical to `6588a273` except `Workspace.lean`, `Jobs.lean`
and `TrustPolicy.lean`, changed by other packages in places these probes do not reach) and
`--load-dynlib` of its `libideil_engine.dylib`, so the product's compiled functions run.
`HOME`/`CFFIXED_USER_HOME` a scratch folder, `IDEIL_AUTOBP`/`IDEIL_HOME` under it (it stayed
empty), nothing written outside `/tmp/rev-rv-bp-*`, no build, no GUI, no process left running.

## Findings

### A1 (P2) The generated site is written under one cache folder and looked up under another when the open folder is not the workspace root

- **Where:** `Ideil/Project/CodeSite.lean:206-207` (`generate` writes into `s.dir`, the folder of
  `AutoBlueprint.run`'s root, which `run` replaces by the enclosing workspace,
  `Ideil/Project/AutoBlueprint.lean:486-488`); `CodeSite.lean:92-94`, `:231-235`, `:253-257`
  (`folder?`, `check`, `existing?` hash the root they are given); the UI passes the open folder
  (`State.codeRoot` = `bpRoot` = `s.tree.root`, `Ideil/UI/RunWebJump.lean:175`;
  `Ideil/UI/App/Jobs.lean:449-455`).
- **Scenario:** open `/tmp/noper5/Noperthedron` (a path package with its own `lakefile.toml`,
  included by `/tmp/noper5`), Blueprint: Open. `run` extracts the enclosing workspace and writes
  `…/autobp/cb8c5535a494392b/`; `existing?` and `check` read `…/autobp/77aaed4f30177e0c/`.
  After a Lake build, the check finds no site, so `stale?` is `none`
  (`RunCodeSite.lean:167-174` keeps the old `dir`): no banner, no regeneration, the stale site
  stays shown. After a restart every Open finds "no site" and regenerates from scratch (minutes
  with a Comparator challenge). `keysOf` with the open folder would also cover a different
  module set than the record.
- **Evidence (ran):** `/tmp/rev-rv-bp-root/Root.lean` on `/tmp/noper5/Noperthedron`:
  `run's root (generation): /tmp/noper5`, `generate writes into: …/cb8c5535a494392b`,
  `existing?/check read: …/77aaed4f30177e0c`, `same folder: false`. The stub tests call
  `check root (some folder)` with an explicit folder, so they cannot see this.
- **Direction:** resolve the root once, as `run` and `Trust.forWorkspace` do (`engineWorkspace?`),
  in `folder?`/`existing?`/`check`, or make `codeRoot` the workspace root; a stub test with the
  `tests/fixtures/nestedpkg` layout that generates, then checks from the nested folder.
- **Package:** BP4.

### A2 (P2) The stats-input walk follows symbolic links: it leaves the project and does not end on a link cycle (on the UI loop for Verso blueprints)

- **Where:** `Ideil/Project/BlueprintCache.lean:318-319` (`statsInputs`: `Ideil.Rt.IO.stat`, which
  follows links, then recursion on `.dir`; `partial`, no seen set). Callers:
  `BlueprintCache.compute` (`:405-406`) from `startBlueprintBuild`
  (`Ideil/UI/EngineBridge/Build.lean:81-88`, run by `onBlueprint` on the UI loop, whenever the
  project's VersoBlueprint has `Commands/Stats.lean`, which every fork pin since BP13 has) and
  from the `blueprintCheck` job; `CodeSite.inputsOf` from `generate` and `check` (jobs).
- **Scenario:** a project holding two links to an ancestor (`a -> .`, `b -> .`): Blueprint: Build
  on a Verso blueprint freezes the GUI; Blueprint: Open of a generated site stays on "Generating…"
  or "checking" for good. A link to a large tree (`~`, a Mathlib checkout, `node_modules`) walks
  all of it at every build start; `.lean` files behind a link out of the project become stats
  inputs, although the fork's own walker (`Stats/Source.lean` `leanFilesUnder`, BP9) uses
  `symlinkMetadata` and never counts them, so the fingerprint is not the page's file set.
- **Evidence (ran):** `/tmp/rev-rv-bp-walk/Walk.lean` calling the product's `statsInputs`: a link
  out of the root lists `link-out/deep/Secret.lean`; one self link gives 64 inputs
  (`self/self/…/Foo.lean`, 32 levels until the system's link limit); two links to the root
  (nothing else in the tree) did not return within 20 s, where a tree without links takes about
  1 ms. On the shared projects the walk itself is cheap (rok5 2 ms, noper5 4 ms, pnt7 10 ms).
- **History:** FX5 fixed this class (QA10-FX502, P2) at `8259d20a` (08:54 on 2026-11-13),
  guarding `pageHashes` in the same file with `isRealDir`; BP4 added `statsInputs` at `3ec33103`
  (09:57) without the guard. FX5's audit table (`docs/decisions/WP7-FX5-links.md:76`) still lists
  `BlueprintCache.compute` as reading "one level of the root, the import closure".
- **Direction:** descend only into `isRealDir` folders and skip linked files (as the fork's walker
  does), give it a bound, and add FX5's link fixture to `B9Fresh` / `CodeSiteUi`; correct the
  audit row; consider moving `compute` off the UI loop now that it walks the tree.
- **Package:** BP4.

### A3 (P2) The freshness record leaves out the informal statements' sources: a TeX edit leaves the generated site "fresh"

- **Where:** `Ideil/Project/CodeSite.lean:100-116` (`Record` holds the module keys and
  `inputsOf` = `BlueprintCache.statsInputs`: README, licence, `comparator.json`, `.lean` files),
  `:243`. The statements come from files outside both
  (`CodeSiteStatements.gather`: the leanblueprint TeX, the Verso blueprint's
  `-verso-data/blueprint-manifest.json`, `blueprint-html-cache.json` and its front page's prelude).
- **Scenario:** a project with a leanblueprint folder; Blueprint: Open generates the site with
  the statement from `blueprint/src/content.tex`; the user edits that statement. `check` answers
  fresh: no banner, no regeneration, the node view keeps the old statement beside the Lean side
  until some module is rebuilt or Rebuild (force) is chosen. The same holds after rebuilding a
  Verso blueprint (manifest and HTML cache change), and after an app update with a new
  generator (the record does not name the generator).
- **Evidence (ran):** `/tmp/rev-rv-bp-fresh/Fresh.lean` with the product's `keysOf`, `inputsOf`
  and `check` on a scratch project: right after the record `none`; after rewriting
  `content.tex` `none`; control after editing `README.md`:
  `some "the README, licence or Lean files changed"`.
- **Direction:** add the statement inputs (the files `texTexts` reads; the manifest, HTML cache and
  `index.html` stamps) and the generator's identity to the record; a test that edits a TeX
  statement and expects stale.
- **Package:** BP5 (on BP4's record).

### A4 (P3) The once-per-root tick check regenerates a stale generated site nobody asked for

- **Where:** `Ideil/UI/RunCodeSite.lean:241-244` (on a tick, a root with a detected Verso marker
  and no built site asks `codeSiteCheck` "whether it is a Verso one"), `:167-174` (the answer's
  no-pending branch regenerates whenever a generated site exists and is stale, whatever
  `verso` says); `Jobs.lean:449-455` computes `stale?` for every check.
- **Scenario:** a Verso blueprint project without `_out` for which a generated site was made
  earlier (Blueprint: Open Site Generated from Code works on any project) and has gone stale:
  opening the folder starts an extraction (the project's `initialize` code) and a generator run
  with no user action, for a site Blueprint: Open will not show (`noVersoBlueprint` is false).
  In a folder restricted since, the chokepoint refuses the job, `codeSiteDoneMsg` takes the
  refusal as a refused open and the trust prompt opens unasked; after **Trust**,
  `codeSiteAfterTrust` opens the generated site in a tab.
- **Evidence (ran):** `/tmp/rev-rv-bp-tick/Tick.lean` on a constructed `State`: the tick sends
  `codeSiteCheck /tmp/proj`; the answer `verso := true`, a site, `stale? := some "rebuilt: Foo"`
  leads to `io codeSite /tmp/proj force=false`, message "Blueprint out of date (rebuilt: Foo):
  regenerating…". The restricted path is read, not run.
- **Direction:** regenerate in the no-pending branch only while the generated site is shown
  (`codeSiteTabs` non-empty) and the project has no Verso blueprint, or give the job a reason as
  `blueprintCheck` has (`.auto` / `.opened`) and skip the staleness check for the tick.
- **Package:** BP4.

### A5 (P3) `CodeSiteTex.prelude` is quadratic on `\def` without a brace; the module says the scans are linear

- **Where:** `Ideil/Project/CodeSiteTex.lean:379-380` (`findFrom cs k2 "{"` scans to the next brace
  and `slice` copies everything up to it, for every `\def\X`; with no brace the next scan starts
  again from just after the name); the claim at `:29-31`. `gather` has no time bound.
- **Scenario:** a leanblueprint TeX file with many `\def\x` and no brace after them (accepted up to
  4 MiB per file, 16 MiB in all): Blueprint: Open stays on "Generating…" (the job never ends; the
  timeouts cover the worker and the generator only). Trusted project content only.
- **Evidence (ran):** `/tmp/rev-rv-bp-tex/Prelude.lean`: 2,000 occurrences (14 KB) 963 ms; 4,000
  3.8 s; 8,000 15.2 s; 16,000 (112 KB) 60.3 s; the same counts of `\def\a{x}` 2–10 ms. At the
  4 MiB limit the scan would take about 1,400 times the 112 KB case.
- **Direction:** bound the parameter-text search (stop at a newline or after a few dozen
  characters), never slice to the end; a timing case beside QA10-TR10-03's in the extreme suite.
- **Package:** BP5.

### A6 (P3) New pure parsers use `while`, `partial` and unchecked `!` indexing, against STYLE.md "Pure code"

- **Where:** `Ideil/Project/CodeSiteTex.lean:510` (`partial def conv`) and its `while` scans;
  `Ideil/Project/CodeSiteStatements.lean:130-261`, `:310-502`, `:595-619` (`while` loops, `cs[j]!`);
  `Ideil/Project/BlueprintCache.lean:306` (`partial def statsInputs`).
- **Evidence (read):** the guide asks new parsers for `for` loops or structural / well-founded
  recursion, no `partial`, so that theorems can be stated about the code the app runs.
- **Direction:** fuel or a measure; `cs[j]?` with a default.
- **Package:** BP5, BP4.

### A7 (P3) Package ids in code comments and docstrings; the style gate cannot see two-letter ids

- **Where:** `Ideil/UI/App/Jobs.lean:441`, `:464` (`-- BP4 begin` / `-- BP4 end`),
  `Ideil/UI/AppMsg.lean:180`, `:190`, `Ideil/UI/Commands.lean:279`, `Ideil/Project/CodeSite.lean:20`
  ("BP3's per-module entries"), `Ideil/Project/CodeSiteStatements.lean:26`, `:592` ("BP7's
  detection"): 27 lines in all.
- **Evidence (read):** `scripts/style-check.py:61` (`TICKET_BARE`) takes one capital letter, so
  round 7's `BP`, `TR`, `FE`, `EN`, `FX`… ids pass `--enforce`.
- **Direction:** delete the markers, say "the auto-blueprint's entries", widen the pattern.
- **Package:** BP3, BP4, BP5.

### A8 (P3) Nothing serializes generations per cache folder

- **Where:** `Ideil/UI/RunCodeSite.lean:73-75` (a root change starts a fresh view, `generating`
  false, while the job keeps running), `:119-123` (single-flight per view only);
  `CodeSite.generate` writes `code-site.json`, `site/` and `site.json` without a lock.
- **Scenario:** open project A (generation starts), switch the window to B, back to A, Blueprint:
  Open: a second `vbp code-site` writes into the same `site/` while the first runs; likewise a
  second window, or `ideil-engine --code-site` beside the GUI. The record is whichever finished
  last; the first job's answer also clears the second's `generating`.
- **Evidence (read).**
- **Direction:** a lock file in the project's cache folder (taken by `generate`), or the job keyed
  by root in the shell.
- **Package:** BP4.

## Claims of the status and decision files

Confirmed by running:

- BP4: the site and its data live in the cache folder, never in the project (`IDEIL_AUTOBP` →
  scratch, one folder per hashed real root: probe A1).
- BP4: the freshness check notices README, licence and Lean-file changes (control of A3).
- BP4 follow-up (a): `statsInputs` lists the root's README/licence and every `.lean` file outside
  hidden folders (rok5 20, noper5 166, pnt7 237 inputs) — and, unclaimed, files behind links (A2).

Confirmed by reading:

- BP3 §9 / BP4 §5: `AutoBlueprint.run` checks `Trust.forWorkspace` before planning, Lake's
  `setup-file`, the worker (and its plugins), the script route and the project's `vbp`; the
  shell's chokepoint checks `autoBlueprint`, `codeSite` and `serveCodeSite` against the project
  root; both resolve the root with `engineWorkspace?`.
- BP4: nothing in the fork's added code names IDEiL (outside tests); the format tag is the fork's.
- BP5: TeX is followed only inside the blueprint folder by real path; every file and text has a
  size limit; `\input` of absolute paths is skipped.
- BP4b/BP5: statement and docstring Markdown is read with raw HTML as text (`MD_FLAG_NOHTML` in
  `statementFlags` and in MD4Lean's `renderHtml` default), links are kept only for http, https,
  mailto and site-relative targets (`safeHref`, `sanitizeLinks`, `safeInline`; IDEiL's
  `safeUrl`/`safeHref`), the TeX prelude's `<`/`>` are replaced before it is embedded, KaTeX runs
  without `trust`; the stats page and the banner set text through escaping builders.
- BP4c: the generator order (variable, the app's on the checked runtime, a `vbp` beside the
  program, the project's) and the fallback with the reason; Homebrew's `bin` is put on the PATH
  of an app started from the Finder (`c/ideil_gui_cocoa.m`, per the decision).
- BP4: the graph opens on the module view above 300 declarations (`moduleViewThreshold`).
- BP3: the extraction worker is spawned for the request and shut down after it, killed on timeout.

Not confirmed:

- BP5 "the scans are linear" (`CodeSiteTex` module docstring): contradicted (A5).
- `Cmd.lean`'s "`CodeSite.check`: reads the build's hash files only": it also loads every
  module's `.ilean` through `plan` (6 MiB on PNT; moderate, not a finding).
- Test counts (`ideil-gui-test` 4407, `ideil-engine-test --auto-blueprint` 40, the 20 statement
  stub checks) and BP5's 480,000 fuzz inputs: not run (the stub suite has no package selector; the
  qa build has no `ideil-fuzz`; the sentinel build predates BP5).
- Counts and timings (BP3's 81/232 and 180/489, BP5's per-source counts and extraction times,
  BP4b's time to a drawn graph), BP4c's library size and the absence of `/Users/` strings in it:
  not measured.
- The GUI flows (`codesite`, `bundle-codesite`, `nodeview`, `stats`) and a Mathlib-sized project:
  not run (the QA pass's job; recorded as open by BP4/BP4b).

## Not covered

- The fork's Comparator comparison (BP10, `Stats/Comparator.lean`), the status tokens (BP11), the
  stats page's layout and counts (BP13, BP16) beyond their text sinks, the axioms row (BP8) beyond
  its escaping.
- The extractor's own logic (`AutoBlueprintCore`: kinds, statuses, edges, axioms) for correctness.
- `generator/lakefile.lean`, `scripts/bundle-app.sh`'s generator block, `product-check.sh`,
  `build-manifest.py` and the licence files (BP4c); `scripts/generator-build.sh` read only.
- BP7's `DefaultTarget`, `notBuiltFor` and the build summary (skimmed).
- The fork's graph layout and ego view beyond the `</script` guard and the hash handling.
