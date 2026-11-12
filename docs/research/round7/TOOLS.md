# Lean tooling survey for IDEiL (round 7 research, agent A)

Written 2026-11-12. Facts were collected by a Sonnet helper from primary sources (GitHub API repository records for
licence / language / last push / archived; `raw.githubusercontent.com/.../lean-toolchain` for the pin; READMEs) and
spot-checked by me (Loogle, LeanHammer, doc-gen4, ProofWidgets4 and repl toolchain files; LeanHammer's premise-server
paragraph; Reservoir's package API; the 4.35.0 toolchain's `bin/` and `lake --help` on this Mac). Licences are the
SPDX ids GitHub detects unless marked; I did not read every LICENSE file. "Last push" is the repository's `pushed_at`.

**Lean 4.35 compatibility.** Most Lean libraries keep `main` on the newest release candidate (`v4.36.0-rc2` today)
and publish one tag per toolchain (`v4.35.0`); a "4.36-rc2 on main" row therefore usually means "use the `v4.35.0`
tag". That per-tag convention is how Mathlib's dependencies work, but I did not list each repository's tags
(**unverified per tool**). A tool pinned *behind* 4.35 (Loogle at 4.30, lean4lean's repo at 4.33, LeanAide at 4.28)
would need porting to run inside IDEiL's embedded 4.35 engine.

**How a tool can surface in IDEiL** (column "surface"): **cmd** a palette command; **panel** a panel tab (Problems,
Build, Search…); **engine** code that runs inside the embedded / supervised engine, which has the project's
environment loaded; **ext** an external process IDEiL starts; **web** a web tab (WKWebView); **CA** code actions /
`Try this`.

## 1. Documentation

| tool | what | maturity | licence | 4.35 | surface | offline | effort |
|---|---|---|---|---|---|---|---|
| **doc-gen4** <https://github.com/leanprover/doc-gen4> | HTML API docs per module (what the hosted Mathlib docs are) | mature, used by Mathlib; pushed 2026-11-03 | Apache-2.0 | main on 4.36-rc2; per-toolchain tags (unverified) | **web**: today IDEiL's "Go: Open Documentation" opens the *hosted* page (`Ideil/UI/DocsUrl.lean`, online). Offline: run doc-gen4 for the **project's own modules** (cheap) and fall back to hosted pages for dependencies | yes once generated; generating Mathlib's docs locally is hours and GBs (not attempted) | S (project-only), L (Mathlib) |
| **Verso** <https://github.com/leanprover/verso> | the authoring tool (manual, blog, blueprint genres) | active; pushed 2026-11-10 | Apache-2.0 | main on 4.36-rc2; IDEiL's fork `sbs` builds on 4.35 | already integrated (manual, blueprints). Next: Verso **authoring** (preview beside source) — `FRO-ROADMAP.md` §1 | yes | M |

## 2. Search

| tool | what | maturity | licence | 4.35 | surface | offline | effort |
|---|---|---|---|---|---|---|---|
| **Loogle** <https://github.com/nomeata/loogle>, <https://loogle.lean-lang.org/> | type / pattern / name search (`_ * (_ ^ _)`, `Real.sin`, `⊢ …`) over the loaded environment | mature; site up (serving a Mathlib revision); repo pushed 2026-07-09 | Apache-2.0 | **main pinned `v4.30.0-rc1`** (checked) | **engine + panel**: the search runs over a loaded `Environment` — exactly what IDEiL's embedded engine has. A "Search: Declarations by Type…" panel driven by Loogle's library code in the engine; or IDEiL's own implementation of the query language with `DiscrTree` (Lean core) | **yes, locally**; the web service is the online fallback | M (port Loogle's core to 4.35 or reimplement the query subset) |
| **LeanSearchClient** (Mathlib dependency) | `#leansearch`, `#loogle`, `#moogle` commands that query web services | in Mathlib's dependency set (seen in IDEiL's `DocsUrl` package list) | Apache-2.0 (unverified) | yes (Mathlib's) | works already wherever Mathlib is imported — results arrive as messages | **no** (remote) | — |
| **LeanSearch** <https://leansearch.net> (repos `frenzymath/LeanSearch`, `-v2`, Apache-2.0) | natural-language semantic search over Mathlib et al. | active service; v2 repo pushed 2026-05-18 | Apache-2.0 (repos) | n/a (Python service) | **web** tab or **panel** calling its HTTP API | **no** (self-hosting needs Postgres, embeddings and compute) | S (panel over the API) |
| **LeanExplore** <https://github.com/justincasher/lean-explore> | declaration search (BM25 + PageRank), CLI / HTTP / MCP server | active; pushed 2026-11-11 | Apache-2.0 | n/a (Python) | **ext** process with `lean-explore[local]` and a downloaded database | **yes with the local extra** (database download once; size unverified) | M (Python dependency — a purity cost) |
| **Lean Finder** <https://github.com/delta-lab-ai/lean-finder> | intent-aware semantic search (ICLR 2026) | research; indices for Mathlib at 4.19 / 4.24 / 4.28 (search summary) | **unclear**: GitHub detects no licence; README reportedly Apache-2.0 | n/a | web | no | — (licence) |
| **Moogle** moogle.ai | semantic search (FRO Y2 item "Moogle 2.0") | **appears dead**: HTTPS certificate expired, HTTP 404 (2026-11-12) | — | — | — | — | do not use |
| core `exact?` / `apply?` / `rw?` / Mathlib `#find` | library search by goal | core / Mathlib | Apache-2.0 | yes | **CA** (they produce `Try this`, which IDEiL turns into code actions) | yes | already works |

## 3. Proof automation and hammers

| tool | what | maturity | licence | 4.35 | surface | offline | effort |
|---|---|---|---|---|---|---|---|
| **grind** (core) | SMT-style automation: congruence closure, E-matching, arithmetic (`lia`, `grobner`) | headline of 4.22; active every release | Apache-2.0 | yes | **CA** + a "Try automation here" command (`FRO-ROADMAP.md` §4); render `grind` cost diagnostics (#14118) | yes | S |
| **`try?`, `simp? +suggestions`, `grind +suggestions`** (core) | try a battery of tactics / library suggestions; 4.35 made first use faster (#15391) | core | Apache-2.0 | yes | **CA**, one key | yes | S |
| **`bv_decide`** (core) | bit-blasting to SAT (CaDiCaL), LRAT-checked | core | Apache-2.0 | yes (`cadical` in 4.35 `bin/`, checked) | nothing new; counterexamples could get a nicer view | yes | — |
| **Aesop** <https://github.com/leanprover-community/aesop> | white-box best-first proof search; `aesop?` gives a script | mature (Mathlib dependency) | Apache-2.0 | main 4.36-rc2 | **CA** (`aesop?`) | yes | — (works) |
| **LeanHammer** <https://github.com/JOSHCLUNE/LeanHammer> | `hammer`: premise selection + Aesop + Duper + lean-auto + Zipperposition, proof reconstruction | research-grade, active (pushed 2026-11-07); README supports Lean 4.20 – 4.35 | Apache-2.0 | **main on v4.35.0** (checked) | project dependency; IDEiL only shows the result | **partly**: the default premise selection is a cloud server ("the premise selection server may have to calculate embeddings…", README); the Sine Qua Non selector is local; the README's `hammer {aesopPremises := 0, …}` disables the server | — (user's choice) / S (a setting that defaults to local premises) |
| **Duper** <https://github.com/leanprover-community/duper> | superposition prover in Lean | research-grade, active | Apache-2.0 | main on v4.35.0 | dependency | yes | — |
| **lean-auto** <https://github.com/leanprover-community/lean-auto> | translation to external ATPs / SMT solvers | active | Apache-2.0 | main on v4.35.0 | dependency | needs external solvers installed (unverified) | — |
| **Canonical** <https://github.com/chasenorman/CanonicalLean> | `canonical`: exhaustive term search in dependent type theory (Rust core) | research, active (pushed 2026-10-26) | MIT (GitHub detection; LICENSE file path not found) | main on v4.35.0 | dependency | yes (unverified) | — |

IDEiL should not bundle any of these beyond core: they are project dependencies chosen per project. IDEiL's job is to
make their output (`Try this`, traces, counterexamples) pleasant, and to warn when a tactic will call the network
(useful for the offline story: a setting "allow network tactics" is cheap if detection is possible — unverified).

## 4. Checkers

| tool | what | maturity | licence | 4.35 | surface | offline | effort |
|---|---|---|---|---|---|---|---|
| **`lake check` / `--paranoid`** (core 4.35) | export + replay through the kernel; `--paranoid` adds all bundled checkers | **new in 4.35** | Apache-2.0 | yes | **cmd + panel** (`FRO-ROADMAP.md` §2, shortlist 1). Sandbox is bubblewrap (Linux); on macOS use `--from-export` on IDEiL's own export | yes | S–M |
| **`lake comparator`** (core 4.35) | challenge vs solution judge | new in 4.35; standalone repo archived | Apache-2.0 | yes | beside IDEiL's own `comparatorAudit` | yes | S |
| **leanchecker / leanchecker-paranoid** (core) | the official kernel as a replay tool (was lean4checker, archived; in-tree since 4.28) | core | Apache-2.0 | yes (`bin/`) | already used by IDEiL's on-save check | yes | — |
| **con-leche** <https://github.com/leanprover/con-leche> | kernel in Lean with a consistency proof; IDEiL's default on-save checker | "production ready" (README); pushed 2026-11-12 | Apache-2.0 | bundled in 4.35 `bin/` | already integrated (`Ideil/Kernel/Verify.lean`) | yes | — |
| **lean4lean** <https://github.com/digama0/lean4lean> | kernel port to Lean; verification "expected in the next few months" (FRO blog) | complete implementation, verification in progress | Apache-2.0 | bundled in 4.35 `bin/` (repo main on 4.33-rc2) | add as a checker choice | yes | S |
| **nanoda** <https://github.com/ammkrn/nanoda_lib> | independent Rust checker | mature | Apache-2.0 | `nanoda_bin` bundled in 4.35 | add as a checker choice (it takes a JSON config, unverified how `lake` calls it) | yes | S |
| **con-ron** <https://github.com/leanprover/con-ron> | Rust port of con-leche, refinement-proved with Aeneas | new | Apache-2.0 | bundled in 4.35 | add as a checker choice | yes | S |
| **lean4export** <https://github.com/leanprover/lean4export> | NDJSON export | mature; `leanexport` in 4.35 `bin/` | Apache-2.0 | yes | IDEiL links `LeanExport.Basic` already | yes | — |
| **Lean Kernel Arena** <https://arena.lean-lang.org/> | public test suite and benchmark for checkers | active | (site) | n/a | none; a source of extra checkers | n/a | — |

## 5. REPL and interaction layers

These exist because VS Code-style clients cannot drive Lean programmatically. IDEiL's embedded engine already *is*
an in-process interaction layer, so the question for each is whether IDEiL should **offer** its interface to others
(AI agents, scripts), not consume it.

| tool | what | maturity | licence | 4.35 | relevance to IDEiL | offline | effort |
|---|---|---|---|---|---|---|---|
| **lean-beam** (FRO) <https://github.com/leanprover/lean-beam> | CLI + MCP server + LSP plugin; speculative `runAt`, checkpoints, `todo` | **beta**; in macOS / Linux release toolchains **from 4.36** (#15665) | Apache-2.0 | standalone install on 4.35 (unverified) | **the official agent interface**: IDEiL should host it for the open project rather than invent its own MCP server (`FRO-ROADMAP.md` shortlist 5) | yes | M |
| **lean-lsp-mcp** <https://github.com/oOo0oOo/lean-lsp-mcp> | MCP server wrapping the Lean language server; also wraps LeanSearch / Loogle / Lean Finder | active, v0.33.0 (2026-11-03) | MIT | works with any `lake serve` | the community equivalent of Beam; only useful if Beam is not ready | core tools local, search tools remote | — |
| **repl** <https://github.com/leanprover-community/repl> | JSON REPL (commands, tactic mode, pickling environments) | mature, widely used for ML | Apache-2.0 | main 4.36-rc2 | IDEiL's scratchpad covers the human use; a `ideil-engine --repl` mode compatible with its JSON would let ML tooling use IDEiL's engine (low value) | yes | M (not recommended) |
| **Pantograph / PyPantograph** <https://github.com/lenianiva/Pantograph>, <https://github.com/stanford-centaur/PyPantograph> | machine-to-machine proof interaction (goal-state trees) | research; Pantograph is a mirror, default branch `dev` | Apache-2.0 | `dev` on v4.35.0 | none | yes | — |
| **LeanInteract** <https://github.com/augustepoiroux/LeanInteract> | Python wrapper over repl | active, v0.11.6 | MIT | — | none | yes | — |
| **LeanDojo / LeanDojo-v2** <https://github.com/lean-dojo> | data extraction, prover training framework | research | MIT | — | none | v1 yes; v2 needs models | — |
| **Kimina Lean server** <https://github.com/project-numina/kimina-lean-server> | batch-verification server for provers | research, last push 2026-01-11 | MIT | — | none | self-hosted | — |

## 6. Widgets

| tool | what | maturity | licence | 4.35 | surface | offline | effort |
|---|---|---|---|---|---|---|---|
| **ProofWidgets4** <https://github.com/leanprover-community/ProofWidgets4> | user widgets (JS modules, React) for the infoview; used by Mathlib (e.g. `#conv?`-style selectors, plots) | mature | Apache-2.0 | main 4.36-rc2 | IDEiL's infoview is drawn natively and **cannot run widget JS today**. Two routes: (a) a WKWebView infoview tab that hosts `@leanprover/infoview` for widget-bearing goals only (licence fine, but it pulls React/TS into the product and needs the RPC bridge), (b) native renderers for the few widgets that matter (e.g. `HtmlDisplay` of static HTML) | yes | (a) L, (b) M per widget family |
| **@leanprover/infoview** (in <https://github.com/leanprover/vscode-lean4>, v0.0.242 of 2026-11-11) | VS Code's React infoview | mature | Apache-2.0 | — | the reference for infoview **behaviour parity** (goal diffs, hover in goals, pinning, "go to definition" in goals, filters) — a feature checklist, not code to port | — | S (checklist) |

## 7. CI and linting

| tool | what | licence | surface | offline | effort |
|---|---|---|---|---|---|
| **`lake lint`** (core; 4.35 adds `--code-quality` metrics #14748, `@[package_code_quality_check]` #14716) | the package's lint driver | Apache-2.0 | **panel**: Problems rows from `lake lint`; a "Lint Project" command | yes | S |
| **Batteries `#lint` / `runLinter`** <https://github.com/leanprover-community/batteries> | environment linters (docBlame, simpNF, unusedArguments…) | Apache-2.0 | same panel via `lake exe runLinter` (Mathlib projects) | yes | S |
| **Mathlib `lake exe lint-style`** | text-style linter | Apache-2.0 (Mathlib) | same panel, Mathlib projects only | yes | S |
| **lean-action** <https://github.com/leanprover/lean-action> | GitHub Action: build, test, lint, Mathlib cache | Apache-2.0, v1.7.1 | a "New Project" template could include a workflow file | n/a | S |

## 8. Import analysis

| tool | what | licence | surface | offline | effort |
|---|---|---|---|---|---|
| **`lake shake`** (core; 4.36 adds `--add-downstream` #15630) | unused-import minimisation from `.olean`s (checked locally: options `--force`, `--keep-implied`, `--keep-prefix`, `--keep-public`, `--add-public`) | Apache-2.0 | **cmd + CA**: "Remove Unused Imports" for the file, with the edits as a diff. Also applicable to IDEiL itself: round 6's open item "narrowing the umbrella imports" is exactly a `lake shake` job | yes | S |
| **import-graph** <https://github.com/leanprover-community/import-graph> (`lake exe graph`, `#find_home`, `#min_imports`) | import graph as dot / html; where a declaration could live | Apache-2.0, main on v4.35.0 | **web**: render the graph with the d3-graphviz IDEiL already vendors for blueprints (verso-blueprint fork, F-3); `#min_imports` as CA | yes | S–M |

## 9. Package registry

| tool | what | licence | surface | offline | effort |
|---|---|---|---|---|---|
| **Reservoir** <https://reservoir.lean-lang.org/> (<https://github.com/leanprover/reservoir>, pushed 2026-09-09) | Lake package index | Apache-2.0 | **picker**: "Lake: Add Dependency…" with a search over Reservoir; per-package JSON at `/api/v1/packages/<owner>/<name>` (checked on `leanprover-community/aesop`: name, description, licence, stars, sources, updatedAt). **No public list/search endpoint found** (`/api/v1/packages` 404), so search would scrape the site or need an index file | **no** (online by nature; cache results) | M |

## 10. AI assistants and provers

| tool | what | licence | offline | relevance |
|---|---|---|---|---|
| **LeanCopilot** <https://github.com/lean-dojo/LeanCopilot> | tactic suggestion / premise selection with local models (C++ runtime) | MIT; release v4.35.0 (2026-10-13) | runs local models (download; unverified size) | project dependency; IDEiL shows its `Try this`. Native code, large downloads |
| **LeanAide** <https://github.com/siddhartha-gadgil/LeanAide> | autoformalisation | Apache-2.0; pinned **v4.28.0** | needs an LLM backend | none (stale pin) |
| **Open-weight provers**: DeepSeek-Prover-V2 (7B / 671B; licence file not read), Goedel-Prover-V2-32B (Apache-2.0), Kimina-Prover-72B (MIT) / Distill-8B (Apache-2.0) | whole-proof generation | as listed (HF metadata) | offline only with serious hardware; 7–8B models are feasible on the M2 Ultra | out of scope for a "Lean all the way down" product; a plug-in point at most |
| **Harmonic Aristotle** | commercial remote prover (CLI / Python package, API key) | closed | no | none |
| **lean-beam** | see §5 | Apache-2.0 | yes | the FRO's agent interface |

## Ranked shortlist

1. **Trust panel over the bundled checkers + `lake check --from-export` + `lake comparator`** (S–M). Already
   argued in `FRO-ROADMAP.md`; everything is in the 4.35 toolchain IDEiL ships.
2. **Offline type search (Loogle-style) inside the engine** (M). The biggest *offline* gap: every search service
   above is remote except Loogle, and Loogle's model (query over the loaded environment) fits IDEiL's embedded engine
   exactly. Port Loogle's core to 4.35 (it is on 4.30) or reimplement its query subset on `DiscrTree`.
3. **`lake shake` as "Remove Unused Imports"** (S), and run it on IDEiL itself to close round 6's umbrella-import
   item.
4. **Automation one-key + suggestion code actions** (S): `try?` / `exact?` / `grind?` / `aesop?` through the
   existing `Try this` path.
5. **Problems panel from `lake lint` (and `runLinter` / `lint-style` when present)** (S).
6. **Import graph web tab** using the already vendored d3-graphviz (S–M).
7. **Project-only doc-gen4** for offline docs of the user's own modules, hosted pages for dependencies (S).
8. **Host lean-beam for AI agents** (M, after the 4.36 bump).
9. **Reservoir "Add Dependency…" picker** (M; online; no index endpoint).
10. **ProofWidgets**: decide (a) WKWebView infoview vs (b) native renderers vs (c) not supported. Today (c); the
    decision matters because Mathlib users meet widgets. Effort L for (a).

Not recommended: bundling hammers or models; an own REPL protocol; LeanSearch / Lean Finder / Moogle beyond an
optional online panel.

## Not verified

- Per-toolchain `v4.35.0` tags of each library (doc-gen4, Verso, Aesop, ProofWidgets4, repl, Batteries) — the
  convention is standard but not checked per repository.
- Whether Loogle's core builds on 4.35 without changes (its `lean-toolchain` is `v4.30.0-rc1`).
- LeanExplore's local database size; LeanCopilot's model size; whether lean-auto needs external solvers.
- Lean Finder's licence (conflicting signals); DeepSeek-Prover-V2's licence text; Canonical's LICENSE file (GitHub
  detects MIT, the file path I tried returned 404).
- Whether lean-beam runs standalone against a 4.35 project.
- Whether a network-calling tactic (LeanHammer's premise server, `#leansearch`) can be detected before it runs.
- No tool was run; every "offline" answer comes from documentation.
- `lake exe unused`, mathlib-ci, lean4-nightly: not checked.
