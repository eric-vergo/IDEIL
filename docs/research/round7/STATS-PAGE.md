# Project Stats page for blueprint sites: design record

The design record of the Project Stats page that every verso-blueprint site now carries: the owner's
request, the three designs the discovery proposed, every decision with the owner's answer, and the
packages as they stand. All six packages are merged; the page is on main's test sites. The code is the
truth where this record and the code differ: each package's status and decision files say what it built.

## The request

The owner, 2026-11-12: "for versoblueprint, please add a project stats page with all the canonical
things one would like to see when looking at a repo for the first time."

## What existed before, and what exists now

**Before** (verso-blueprint `sbs` at `fad89488`, the discovery's reading): a blueprint site had a
Blueprint Summary page (counts by kind, progress, the sorry list, most-used nodes, owners and tags),
Ready to Prove, the dependency graph and a build box on the home page; no page answered a newcomer's
questions (what this is, how big, how far along, what the proof rests on). Axioms were collected only
for axioms themselves, so the node view's Axioms row was never filled; whole-project numbers (all
declarations, modules, lines) were computed nowhere; the graph's status colours were hex values in
`Graph.lean`, apart from the page tokens `--bp-color-status-*`; IDEiL builds every site with
`--reproducible`, which strips git data.

**Now** (verso-blueprint `sbs` at `2aabae89`, the pin of the test projects `/tmp/rok5` and
`/tmp/noper5`; `docs/PLAN-6.md` "Test projects"):

- *Axioms per declaration* for every node's Lean declarations, memoised, in four classes (standard:
  `propext`, `Classical.choice`, `Quot.sound`; `sorryAx`; compiler-trusted: on 4.35.0 each
  `native_decide` adds an axiom named `<decl>._native.native_decide.ax_<n>_<m>`; other), filling the
  node view's Axioms row (fork `Informal.Data.declarationAxioms`, `ExternalRef.axioms`;
  `docs/status/WP7-BP8.md`).
- *Project statistics* captured with the render model at build time, no git (`Stats/Data.lean`,
  `Stats/Collect.lean`, `Stats/Source.lean` line scanner, `Stats/Repo.lean` identity; the render model's
  fourth member and the `stats` overview; schema `doc/schemas/project-stats.schema.json`, checked
  against the captured JSON by the fork's test; `docs/decisions/WP7-BP9-project-stats.md`).
- *The headline* from the project's Comparator challenge (`Stats/Comparator.lean`, `VbpComparator.lean`;
  `comparator.json` or the default modules; the compiled challenge read without loading it into the
  site's environment; `lake comparator`'s rule for "the same statement"; schema version 2;
  `docs/decisions/WP7-BP10-comparator-headline.md`). No challenge, no headline card.
- *One shared set of status tokens* (`StatusColors.lean`, fifteen tokens with light and dark values)
  read by the graph, the Summary and the page; light graph colours unchanged, the dark graph changed
  slightly on every node (`docs/decisions/WP7-BP11-status-tokens.md`, captures in
  `docs/qa/round8/bp11/`).
- *The page* (`Commands/Stats.lean`, `Commands/stats.css`, `{blueprint_stats}`): appended by the
  generator entry points (`blueprintMain`, `blueprintMainWithPreviewData`) as an unnumbered part at the
  end of every HTML site's table of contents, so it is in the site's left navigation bar; HTML only;
  `statsPage := false` or the generator's `--no-stats-page` leave it out; a document may place it itself
  (`docs/decisions/WP7-BP13-stats-page.md`).
- *In IDEiL*: the guide's "Project Stats" (`manual/Manual/Guide/Blueprint.lean`, sections
  `blueprint-stats` and below), the architecture chapter's "What the Fork Computes at Build Time"
  (`manual/Manual/Architecture/Sites.lean`), the flow `bash tests/gui/t1b.sh <dir> stats`
  (`tests/gui/t1b_web_stats.txt`), three FEATURES rows. IDEiL has no menu entry for the page: it is
  reached from the site's own left bar.

Measured on the test sites (`docs/status/WP7-BP13.md`): Rokicki 58 nodes, 100 % fully proved, 18 Lean
files, 2,133 lines, 95 declarations, 6 chapters, headline `rho_irrational` (Theorem 7.2, proved, the
standard three axioms); Noperthedron 69 nodes, 98 % fully proved, 165 files, 13,616 lines (`wc -l` says
13,615: one file has no final newline), 876 declarations, "No license file", no headline card.

## The three designs

1. **D1 First-look essentials.** One page read in a minute: identity (title, description, licence,
   toolchain and key revisions, links), the headline result with its status and axioms, how far along
   (one progress bar, per-chapter rows, links to Ready to Prove and the sorries), how big (files, lines,
   declarations, nodes, chapters), whether it builds, and who and when (commits, contributors, weekly
   activity). It matched the request almost word for word; its costs were the largest data package (a
   walk of the environment and a line scanner) and git history, which `--reproducible` strips.
2. **D2 Progress and trust.** A reviewer's page: what is proved and what it rests on (sorry direct or
   through a dependency, extra axioms, `native_decide`, missing names), what to prove next, per-chapter
   tables; no git and no whole-project counts, so byte-identical under `--reproducible`. Its trust
   ledger is something no Lean blueprint site showed; it was not what the owner asked for (no identity,
   size or activity).
3. **D3 Data-rich dashboard.** Everything in the catalogue: tiles that filter one shared table, trend
   charts from git and a per-build ledger, code, trust, structure and activity sections, and the same page
   for projects without a blueprint. The most complete and by far the largest, overlapping the Summary
   page and the auto-blueprint packages.

**Chosen: "first look plus trust rows"**, D1 with D2's trust rows under its headline card, without
git (decision 2 below).

## Decisions

| # | Question | Owner's answer |
|---|---|---|
| 1 | Which design | **D1 plus D2's trust rows** ("first look + trust rows") |
| 2 | Git history under `--reproducible` | **No git on the page** (the sidecar file of the discovery is not built) |
| 3 | Whole-project size | **Now, in the fork** (environment walk and line scanner at capture time) |
| 4 | The headline theorem | "Not sure, but it should involve comparator somehow" → **the project's Comparator challenge**: `Comparator/Challenge.lean` states the result with `sorry`, `Comparator/Solution.lean` proves it; the card shows whether the solution proves the same statement, sorry-free, with its axioms; and **"Challenge only"**: no headline card without a challenge (no marker option, no inference) |
| 5 | Axioms for every node or only the headline | not asked; the overseer's default **every node, memoised** (it fills the node view's row) |
| 6 | Status colours | **One shared token set** (the graph moves onto it; its dark look changes slightly) |
| 7 | How a site gets the page | **Automatic on every site, opt-out** |
| 8 | Entry points | "This should be part of versoblueprint, so I'd say somewhere on the left bar of that" → **the site's left navigation bar**; no IDEiL menu entry (the discovery's home-page strip and Summary link are not built: BP13's default, pending the owner's review) |
| 9 | Projects without a blueprint | not asked; the overseer's default **queued after BP4** (the generated site of BP4 includes the page) |
| 10 | Upstream shape | not asked; the overseer's default **upstreamable** fork code (no IDEiL-only assumptions, one concern per commit) |

## Packages

All fork packages ran one at a time (one fork package at a time per fork), on branches off `sbs`, merged
into `sbs` and pushed to the owner's fork only. Model Opus for every package.

| Id | Title | Agent | Size | After | State |
|---|---|---|---|---|---|
| BP8 | Axioms per declaration, memoised; the node view's Axioms row | ideil-forks | M | BP2 | merged |
| BP9 | Project statistics captured with the render model (no git) | ideil-forks | L | BP8 | merged |
| BP10 | The headline from the project's Comparator challenge | ideil-forks | S as planned (re-specified, see below) | BP9 | merged |
| BP11 | One shared set of status tokens; the graph on tokens | ideil-forks | S | BP10 | merged |
| BP13 | The page on every site, in the left bar; the pins moved | ideil-forks | M | BP11 | merged |
| BP16 | Documentation of the page | ideil-docs | S | BP13 | merged |

Dropped from the discovery: **BP12** (the git history sidecar: decision 2), **BP14** (an IDEiL menu entry
and finder: decision 8), **BP15** (IDEiL's freshness for the sidecar: decision 2).

**BP8 — Axioms per declaration.** *Owned:* fork `ProvedStatus.lean` or a new axiom module, `Data.lean`
(`ExternalRef`), `PreviewManifest.lean` (node views), `Informal/NodeView.lean`. *Spec:* a memoised axiom
walk keyed by constant name over each node's Lean declarations at capture time; four classes; fill the
node view's Axioms row; measure capture time before and after. *Acceptance:* a fixture with a sorry, a
project axiom and a `native_decide` proof shows the right classes; the built Rokicki node views carry the
row; the fork suites at their baselines. *Delivered* (`docs/status/WP7-BP8.md`): fork `ae0b92b5`, merged
as `sbs` `1bb4bd56`; 58 of 58 Rokicki and 68 of 69 Noperthedron node views have the row (the one without
has no Lean); the walk costs 0.24 and 0.33 ms the first time and 0.04 and 0.06 ms memoised, because Lean
answers imported declarations from each module's axiom table; IDEiL's `nodeview` flow checks the row.

**BP9 — Project statistics.** *Owned:* fork `Stats/{Data,Collect,Source,Repo}.lean`, `RenderModel.lean`,
`TraversalIndex.lean` (the `stats` overview). *Spec:* project modules (source under the workspace root,
not under `.lake`), declarations by kind, a line scanner (blank, comment, code; nested block comments and
docstrings as comments), `.lean` files in no build, per-chapter progress, graph size, the trust ledger,
identity (README's first paragraph, an SPDX guess from `LICENSE`, toolchain, manifest revisions); a
written JSON schema shared with the auto-blueprint extractor. *Acceptance:* the Rokicki and Noperthedron
counts reproduced or explained; "no licence file" for Noperthedron; two builds give identical output
under `--reproducible`. *Delivered* (`docs/status/WP7-BP9.md`): `sbs` `24cb6242`; the counts above; the
statistics byte-identical over two captures; statistics capture 13–14 ms (Rokicki) and 45–51 ms
(Noperthedron) of a 27–34 / 69–104 ms `captureJson`, timing lock, load 6.5 to 10.4.

**BP10 — The Comparator headline.** Re-specified after the discovery by decision 4: the discovery's
"headline marker option" is replaced. *Owned:* fork `Stats/Comparator.lean`, the headline types in
`Stats/Data.lean`, `VbpComparator.lean`, the fixtures `tests/VersoBlueprintTests/ComparatorFixtures/`.
*Spec:* find the challenge (`comparator.json` or the default modules), read the compiled challenge and
solution, decide "the same statement" by `lake comparator`'s rule, report proved / sorry-free / axioms /
the node it belongs to; no challenge, no headline; `vbp build` builds the challenge first. *Acceptance:*
fixtures for a match, a sorry, a different statement, a different definition and a hole; the Rokicki
headline `rho_irrational`; Noperthedron none. *Delivered* (`docs/status/WP7-BP10.md`): `sbs` `08e77690`;
headline 36–48 ms of Rokicki's capture at load 38; freshness of the compiled challenge checked by the
names' source ranges, not by modification times. Not run: `lake comparator` itself (it needs `bwrap`,
which macOS does not have).

**BP11 — Shared status tokens.** *Owned:* fork `Commands/Common.lean` (light tokens and `darkTokens`),
`Graph.lean`'s status colours, the graph's stylesheet and legend. *Spec:* status tokens next to the
existing `--bp-color-status-*` family, in light and dark; the graph reads them. *Acceptance:* the dark
theme runtime test extended with graph node contrast in both themes; before and after captures; no hex
colour left in the graph's status rules. *Delivered* (`docs/status/WP7-BP11.md`): `sbs` `887c5f1f`;
fifteen tokens; light captures byte-identical, every dark node changed (table in the decision file);
two new browser tests (they fail on a site built before the change).

**BP13 — The page.** *Owned:* fork `Commands/Stats.lean`, `Commands/stats.css`, the generator entry
points, the fork's page tests; IDEiL `tests/gui/t1b.sh` (flow `stats`), `tests/gui/t1b_web_stats.txt`,
the guide's section, the pins of the test projects and `docs/PLAN-6.md` "Test projects". *Spec:* the
bands of D1 with D2's trust rows; bars in CSS on the shared tokens with their counts as text and a pattern
per status, so colour is never the only signal; no script; on every site, in the left bar; the opt-out.
*Acceptance:* checks on the rendered HTML; a browser test in both themes and at 390 px width without
horizontal scroll; both test sites rebuilt; pins moved. *Delivered* (`docs/status/WP7-BP13.md`): `sbs`
`2aabae89`; pins moved from `fad89488` to `2aabae89` (verso and subverso unchanged); `t1b.sh stats` 28
and 27 expects on the shared sites; captures in `docs/qa/round8/bp13/`.

**BP16 — Documentation.** *Owned:* `manual/Manual/Guide/Blueprint.lean` ("Project Stats" and its
subsections), `manual/Manual/Architecture/Sites.lean`, three FEATURES rows with their coverage lines.
*Delivered* (`docs/status/WP7-BP16.md`): the guide's sections on what each part shows and where its
numbers come from, the headline and what a project needs for it, turning the page off, no version-control
data and when the numbers change; checked by experiment that a site stays "fresh" after edits the page
shows (README, `LICENSE`, the challenge, an unimported file).

**Follow-ups recorded by the chain** (they go to BP4, which is running in the fork now, and later
packages): `BlueprintCache.compute` leaves README, `LICENSE`, `comparator.json`, the challenge module and
unimported Lean files out of a site's fingerprint, so a site stays "fresh" while its stats page is stale;
`lake exe vbp build` does not pass `--no-stats-page` to the generator, so in IDEiL `statsPage := false` is
the only way to turn the page off; generated sites for projects without a blueprint (decision 9) come with
BP4; a fresh fork worktree needs the Comparator fixtures rebuilt without the artifact cache before
`lake test`.

## Risks

- The statistics are captured on every rebuild that recomputes the render model; measured cheap on the
  test sites (above), not measured on a Mathlib-sized project.
- Telling project modules from dependencies by source path may misclassify modules in multi-package
  workspaces or under symbolic links.
- The headline is a summary for readers, not a verdict: `lake comparator` remains the check, and the page
  says so (BP10's decision file).
- The dark graph's colours changed on every node; the owner judges it by eye.
- Both test sites are almost fully proved, so the trust rows and the progress views are tested on
  synthetic fixtures.

## Not verified

- The page in Safari or on a published site; the 390 px check in WebKit (done in Chromium); the graph's
  tokens in IDEiL's own web view (captures are Chromium).
- A site with an open trust ledger or a failing challenge, beyond the fixture views of the fork's tests.
- `lake comparator` as a cross-check of the headline's verdicts (it needs `bwrap`).
- The full acceptance (`accept.sh`): it runs in the end-of-round batch.
