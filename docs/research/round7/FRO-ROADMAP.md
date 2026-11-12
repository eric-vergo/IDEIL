# The Lean FRO roadmap and what IDEiL can do with it (round 7 research, agent A)

Written 2026-11-12 by exploration agent A (Opus) for Eric's down-selection. Sources are linked per item; "checked
locally" means read from the installed toolchain `~/.elan/toolchains/leanprover--lean4---v4.35.0` (its `bin/`, its
`lib/lean/` module tree, `lake <cmd> --help`), nothing was installed or built. Effort: **S** = days, **M** = one
package (1–2 weeks of agent time), **L** = several packages or a round.

## How the roadmap is published

The FRO publishes one page per period at <https://lean-lang.org/fro/roadmap/> (fetched 2026-11-12):

| period | page | state |
|---|---|---|
| Year 4, part 1: Sep 2026 – Feb 2027 | <https://lean-lang.org/fro/roadmap/y4-1> | **current**; the first six-month roadmap ("the field changes too quickly for a plan a year ahead") |
| Year 3: Aug 2025 – Jul 2026 | <https://lean-lang.org/fro/roadmap/y3> | finished; no year-end report found |
| Year 2: Aug 2024 – Jul 2025 | <https://lean-lang.org/fro/roadmap/y2> | finished |
| Year 1: Aug 2023 – Jul 2024 | <https://lean-lang.org/fro/roadmap/y1> | finished |

There is **no published year report** for Year 3 (searched; the FRO page links only the roadmaps and the founder's
blog). Status below is therefore taken from release notes (<https://lean-lang.org/doc/reference/latest/releases/>:
4.35.0 of 2026-10-12 is the latest stable, 4.36.0-rc2 of 2026-10-27 the latest candidate), the founder's blog
(<https://leodemoura.github.io/blog/>), repository state (GitHub API, 2026-11-12) and the installed 4.35.0 toolchain.
The roadmap pages themselves link very few tracking issues; where an item has a PR in the release notes it is given.

## Year 4 part 1 (current): every item

### 1. UX: Workbench, Verso, Verso Blueprints, Games

| item | upstream status | IDEiL could… | effort | deps | collision risk |
|---|---|---|---|---|---|
| **Lean Workbench** (web environment, "now in beta") | <https://github.com/leanprover/lean-workbench> (Apache-2.0, pushed 2026-11-12): a multi-user **code-server (VS Code in the browser)** per user in a bubblewrap sandbox, Docker Compose, "experimental … interfaces are not yet stable" (README, fetched 2026-11-12) | *showcase* the native counterpart: IDEiL is the offline, single-user, native-speed answer to the same "one interface for Verso, Blueprints and Games" goal. *Integrate*: accept the same project templates / folder layout so a Workbench project opens in IDEiL unchanged | S (templates) | none | **low**: Workbench is web and VS Code based; IDEiL does not compete for the same deployment. Risk is only that Workbench defines the "unified" UX conventions first — copy its conventions (menu names, template names) when they settle |
| **Verso hardening** (reliability, performance, everyday usability) | active: <https://github.com/leanprover/verso> pushed 2026-11-10, main on 4.36.0-rc2. Core 4.36 #15064 replaces the Verso docstring parser with a concrete-syntax-tracking one "which paves the way for automatic formatting" | *integrate*: IDEiL already builds and serves Verso (the manual, blueprints). Next step is **Verso authoring**: live preview of a Verso document beside its source (the Markdown preview pattern), go-to-definition on Verso roles, math preview already works. *Showcase*: IDEiL's own manual is a large Verso manual-genre site (362 pages) | M | the verso fork (`sbs`) | **medium**: the fork carries five feature branches (NIGHT-REPORT-6 (d)); every upstream hardening release must be rebased. Offer nothing upstream (rule), so keep fork changes small |
| **Verso Blueprints hardening** | <https://github.com/leanprover/verso-blueprint> (fork in use) | already integrated (build, serve, reveal, Ready to Prove, incremental resident build). Agent B covers auto-blueprint | — | fork | **high** for the fork's `feat/incremental-build`: if upstream adds its own incremental build, the fork's resident session becomes a rebase burden. Watch upstream; drop the fork branch if upstream's lands |
| **Games hardening** ("Verso, Blueprints and Games … unified by the Workbench interface") | lean4game <https://github.com/leanprover-community/lean4game> (GPL-3.0, pushed 2026-11-11). The Y3 "revamped framework for educational Lean games" could not be confirmed (no announcement found) | *integrate offline play*: see `OFFLINE-LEARNING.md` (the game content is Lean; the server is GPL TypeScript) | M–L | game repos' toolchain pins | medium: a revamped framework may change the game format; build against the game *content* (Lean levels), not the server |
| **Onboarding for mathematicians and educators** | goal only; metric "active users, published documents/papers" | the Welcome page: "New Blueprint Project", "New Verso Document", "Open a Textbook", "Play a Game" (offline) | S–M | `OFFLINE-LEARNING.md` | none |

### 2. Trust

| item | upstream status | IDEiL could… | effort | deps | collision risk |
|---|---|---|---|---|---|
| **`lake check`** (export + recheck with the official kernel, comparator prelude checks) | **shipped in 4.35.0** (#14990). Checked locally: `lake check [--from-export FILE] [--paranoid] [--inadvisably-no-sandbox]`; its help says the project is untrusted input built "inside a `bwrap` sandbox … `bubblewrap` is required", and the kernel runs in a separate process (#15055) | *integrate*: a **"Lean: Check Project"** command and Build-panel rows. On macOS there is no bubblewrap, so plain `lake check` cannot run here; the honest options are `--from-export` on an export IDEiL produces itself (IDEiL already exports per file with `LeanExport.dumpEnv`, `Ideil/Kernel/Verify.lean`) or `--inadvisably-no-sandbox` behind a warning. Which of these is acceptable is a security question for agent C | S (command + panel), M with a macOS sandbox story | 4.35 toolchain (have it) | low; IDEiL wraps the upstream command rather than re-implementing it |
| **`lake check <kernel>`** (pick an alternative checker, e.g. nanoda) | roadmap wording; 4.35's help shows only `--paranoid`, no per-kernel argument (checked locally). The blog's future work: "letting users hook their preferred kernel into `lake check`" (<https://leodemoura.github.io/blog/2026-10-15-lean-now-ships-with-verified-kernels>) | *integrate*: IDEiL's on-save check already selects `con-leche` or `leanchecker` (`Ideil/Kernel/Types.lean`). All five checkers ship in 4.35's `bin/` (checked locally: `leanchecker`, `leanchecker-paranoid`, `lean4lean`, `nanoda_bin`, `con-leche`, `con-ron`), so IDEiL can offer all of them per file today | S | none | low; when `lake check <kernel>` lands, switch the project-level command to it |
| **`lake check --paranoid`** (all shipped kernels) | **shipped in 4.35.0** (#15145; checkers #15048, #15099, #15130, #15153, #14884) | *showcase*: a **trust panel** showing, per declaration or per file, which of the six checkers accepted it (the declaration-status gutter exists already, `Ideil/UI/DeclStatus.lean`) | S–M | above | low |
| **comparator in the distribution** | **shipped in 4.35.0** as `lake comparator` (#14885, #15146, #15147 `comparator.json`); the standalone repo <https://github.com/leanprover/comparator> is **archived** and says to migrate | IDEiL has **its own** Comparator audit in Lean (`Ideil/UI/Diff.lean`, command `comparatorAudit`). *Integrate*: run `lake comparator` as the authoritative second opinion and show both; read/write `comparator.json` | S | 4.35 | **medium (duplication)**: IDEiL's audit duplicates upstream logic. Recommendation: keep IDEiL's as the instant in-editor preview, label `lake comparator` the verdict |
| **`lake build` mode that skips kernel checks, validation left to `lake check`** | planned, not in 4.35 (no such option in `lake --help`, checked locally) or 4.36-rc2 notes | *later*: an "edit fast, check in background" mode — IDEiL's engine already separates elaboration from the on-save verified re-check | S once shipped | upstream | none if IDEiL waits |
| **postmortem follow-ups**: harden kernel invariants, collaborate with AI teams, support new external kernels | ongoing; blog posts 2026-08-01, 2026-08-24, 2026-10-15 | nothing to implement. *Support new kernels*: the **Lean Kernel Arena** <https://arena.lean-lang.org/> lists community checkers; IDEiL's checker setting could accept any arena checker that takes an NDJSON export | S | — | none |
| (blog future work) **binary export formats and incremental checking with external checkers** | "We need binary export formats and incremental checking with external checkers" (blog 2026-10-15); kernel renovation #14977 | *showcase*: IDEiL's per-file on-save export + check is an incremental external check in miniature. Measure it (agent C) and adopt the upstream format the day it exists | S (measure) | agent C | **medium**: do not invent an export format; it will collide |

### 3. Scalability: Mathlib and software verification

| item | upstream status | IDEiL could… | effort | deps | collision risk |
|---|---|---|---|---|---|
| **Typeclass/elaboration granular caching** (instance-caching prototype → maintained) | **4.36.0-rc2**: instance results persist across commands (#14316) plus invalidation fixes (#15399, #15354, #15355, #15325) | gets it free with a **toolchain bump to 4.36** (also needed for lean-beam below). The bump is the work: IDEiL embeds Lean, so every `Lean.*` API change hits the engine, and the three forks must move | M | forks rebased to 4.36 | none |
| **New `do` notation, intrinsic verification** | new `do` elaborator since 4.29/4.31; 4.35: invariants, `decreasing`, `assert`, erased state variables (#15090, #14860, #14703); 4.36: `__do_jp` hidden from VCs (#15322) | *showcase*: show `invariant`/`assert` obligations at the loop in the editor (code lens style, "3 VCs, 2 closed") | M | vcgen goals via the engine | low |
| **VC generator + foundational verification tooling** | `vcgen` new in 4.35 (#14874; `mvcgen` deprecated), still experimental; module `Lean/Elab/Tactic/VCGen` present (checked locally) | a **VC panel**: list the VCs of the declaration under the cursor with their state; jump to each | M | above | medium: the FRO may ship its own VS Code view; keep it a thin view on the goals |
| **`SymM` performance** (under the VC generator, Velvet, Aeneas) | 4.35/4.36 `sym` items (#14802, #15292, …) | nothing; gains come with the toolchain | — | — | — |

### 4. Proof automation

| item | upstream status | IDEiL could… | effort | deps | collision risk |
|---|---|---|---|---|---|
| **`grind` and `bv_decide`: robustness, integration, requested features** | active every release (4.35 homomorphisms #14727, cost diagnostics #14118; 4.36 `Sym.simp` normaliser #15464, signed `BitVec` #15365–15370, `bv_decide +uf` #15398) | *integrate* the suggestion flows: `try?`, `grind?`, `simp? +suggestions` already produce `Try this`, which IDEiL's embedded engine turns into code actions (`Ideil/Engine/Embedded/CodeActions.lean`). A one-key **"Try automation here"** (insert `try?` at the caret, run speculatively, offer the result) is the visible feature | S | none (better with lean-beam's `runAt`) | low |
| **`bv_decide` + `grind` together** | planned | nothing | — | — | — |
| **Fail fast, explain why** | planned | render the explanations well (they arrive as messages / traces); trace trees are an infoview feature IDEiL lacks today (check) | S–M | — | low |
| **`grind =>` and `sym =>` interactive modes** | present; 4.36 #15331 fixes the goal view after an empty block | *test* the infoview inside these blocks (cursor positions, goals per step) — the upstream fix shows it is a known rough edge | S | 4.36 | none |
| **Docs and error messages that work for AI agents** | planned | nothing directly; see lean-beam | — | — | — |

### 5. Standard library completion

| item | upstream status | IDEiL could… | effort | deps | collision risk |
|---|---|---|---|---|---|
| fix long-standing issues; stabilise fundamental modules | ongoing (4.36: `String` order now lexicographic over UTF-8 bytes #15581) | **audit IDEiL's own `String` comparisons before the 4.36 bump** (a semantics change, not a compile error) | S | 4.36 bump | — |
| better alternative APIs for legacy I/O modules | `Std.Async`, `Std.Http` present in 4.35 (checked locally: `lib/lean/Std/Async`, `Std/Http/{Server,Transport,Protocol}`) | IDEiL's docs/blueprint server and engine IO are hand-rolled; `Std.Http.Server` could replace the docs HTTP server (agent B/C: porting / hardening) | M | — | low |
| **additional linters; quantitative quality metrics over time** | 4.35: `lake lint --code-quality` reports linter-recorded metrics (#14748, #14933), `@[package_code_quality_check]` (#14716) | *integrate*: **Problems panel rows from `lake lint`**; IDEiL's own gates could become `@[package_code_quality_check]`s | S | — | low |
| **Grove** (QA tool for global consistency of the standard library) | only a conference deck found (<https://europroofnet.github.io/_pages/WG4/Orsay25/himmel.pdf>): a web UI over library state; no public repo found | none until a repo exists | — | — | — |

### 6. Tooling

| item | upstream status | IDEiL could… | effort | deps | collision risk |
|---|---|---|---|---|---|
| **Code formatter** (ship, refine with community) | **not shipped**: 4.35 notes mention only "the upcoming formatter" (#14350); 4.36-rc2 lists no formatter item; 4.36 #15064 prepares Verso docstrings for it. On every roadmap since Y1 (item 19) | **"Format Document" / format on save** the day it ships; it will most likely arrive as an LSP `textDocument/formatting` provider or a `lake` command — build the command and the edit application now against a stub, wire the real thing later | S (after ship) | upstream | **high if IDEiL writes its own formatter** — do not |
| **Python FFI; Nerodia** as the supported path for calling Lean from Python | <https://github.com/leanprover/nerodia> "Write Python modules in Lean! (WIP)", pushed 2026-10-28 (its README did not load) | not relevant to an IDE in Lean; only relevant if IDEiL's Python scripts (QA tooling) ever needed Lean calls | — | — | — |
| **Downstream regression testing** (behavioural and performance), usable by projects | ongoing | IDEiL could run as a downstream consumer of nightlies (its engine embeds Lean, so it breaks early) — a private CI job, no upstream interaction | S–M | — | none |
| **lean-beam** (AI agent interface: stabilise, product, ship with Lean) | <https://github.com/leanprover/lean-beam> (moved from ejgallego; Apache-2.0, pushed 2026-11-09): "beta software, and its interfaces may change"; CLI `lean-beam`, MCP server `lean-beam-mcp`, a daemon, and an LSP plugin; **speculative execution (`runAt`)** of tactics in a file's context without editing it, module checkpoints (`save`), `todo` (sorries, holes, diagnostics). **4.36.0-rc2 #15665 adds it to the Linux and macOS release toolchains** (not in 4.35's `bin/`, checked locally) | *integrate* in two ways: (1) **IDEiL as host for agents**: start `lean-beam-mcp` for the open project so an AI assistant works on the same files IDEiL shows (no new protocol in IDEiL); (2) **speculative tactics for the user**: the external engine (other toolchains) could use Beam's `runAt` for "try these tactics" without touching the buffer. Also a candidate for closing the external engine's feature gap (hover, references…) where Beam exposes them | M | 4.36 (bundled) or standalone install | **medium**: beta interfaces; and IDEiL's embedded engine already has an in-process way to run tactics speculatively — do not run two mechanisms for the embedded case |

### 7. AI projects

| item | upstream status | IDEiL could… | effort | deps | collision risk |
|---|---|---|---|---|---|
| **Tau Ceti** (AI-authored mathematics on a human roadmap) | <https://taucetiproject.github.io/TauCeti/> | a **real-project test** for IDEiL's blueprint and kernel-check flows (it is exactly the "blueprint + many sorries + external check" shape) | S | network to fetch once | none |
| **Hex** (verified computational algebra libraries by agents) | <https://github.com/leanprover/hex> (Apache-2.0, pushed 2026-10-15) | a real-project test (software verification shape) | S | — | none |
| **Palomar** (registry of Lean-verified results) | <https://palomar-registry.org/>: per entry "the exact statement, the libraries it uses, and the review's comments"; data feeds `data.palomar-registry.org/recent.json` and `feed.xml`; licence of the content **not stated** | a **Palomar web tab** plus "re-check this entry locally" (fetch the pinned sources, run IDEiL's Comparator audit / `lake comparator`) | M | content licence unclear | low |

### 8. Compiler

| item | upstream status | IDEiL could… | effort | deps | collision risk |
|---|---|---|---|---|---|
| performance, stack-allocated objects, recursive join points, uniqueness annotations, array programs | **design only this period; implementation from early 2027** | nothing now; benefits IDEiL's own binary later | — | — | — |
| **debugger: explicitly not planned** ("AI agents are increasingly handling bug isolation") | — | a Lean debugger in IDEiL would not collide with the FRO — but it needs compiler support that does not exist (L+, not recommended) | L | compiler | none (but low value per the FRO's own reasoning) |

## Year 3 (Aug 2025 – Jul 2026): every item, with what shipped

| # | item | status as far as verifiable | relevance to IDEiL |
|---|---|---|---|
| 1 | Std 1.0 RC, fundamental modules specified and verified | no "Std 1.0" announcement found; **unverified** | — |
| 1 | async/await primitives, HTTP server library | **present in 4.35** (`Std.Async`, `Std.Http.Server`, checked locally) | could replace hand-rolled servers (agents B/C) |
| 1 | Std scope document, stability policy | unverified | — |
| 2 | public daily performance dashboard | unverified (not fetched) | agent C may want it as a reference |
| 2 | micro-stress tests (kernel, elaborator, `simp`, `grind`, `bv_decide`); reproducible benchmark CI | unverified | — |
| 3 | new `do` notation + verification + async/await syntax | **shipped** (4.29 extensible `do` elaborator, 4.31 new `do`, 4.35 verification items) | VC view (above) |
| 3 | caching for terminal tactics | unverified as a separate feature; 4.36 instance caching is related | — |
| 3 | error messages and diagnostics | ongoing every release | — |
| 3 | coinductive predicates; module system improvements | module system **shipped** (4.35/4.36 module items; `.olean.private`/`.olean.server` files in the toolchain, checked locally); coinductive unverified | the engine already copes with the module file split |
| 3 | code formatter rollout | **not shipped** (see Y4) | — |
| 4 | `grind`/`simp`: order, nonlinear arithmetic, normalisers | **shipped** (`lia`, `grobner` in 4.35 notes) | suggestions as code actions |
| 4 | diagnostics explaining automation | partly (grind cost diagnostics #14118) | render traces |
| 4 | unify `rw` and `simp_rw` | unverified (4.35 redesigned `rwa`, #14937) | — |
| 4 | next-generation simplifier | `Sym.simp` exists (4.36 #15464 behind an option) | — |
| 4 | MVP counterexample generator | unverified | a "find counterexample" command would surface it |
| 5 | scalable `noConfusion`, deriving handlers, robust `match`, nested induction through `HashMap`/`TreeMap` | unverified individually | — |
| 5 | new code generator with stack allocation, ownership, better RC placement | LCNF backend since 4.22, "complete" in 4.30 (earlier landscape note, secondary); stack allocation moved to Y4 design | — |
| 6 | formatter in the VS Code extension | **not shipped** | parity item for IDEiL when it ships |
| 6 | Lake/Reservoir cloud caching, versioning | `lake cache`, `pack`/`unpack`/`upload` present in 4.35 (checked locally) | IDEiL's build panel could offer `lake cache get` style fetches (Mathlib today uses `lake exe cache get`) |
| 6 | FFI guidelines with C/Rust/Python samples | unverified | IDEiL's own C layer could follow them (agent B) |
| 6 | VS Code extension polish, LSP gap-filling, Lake stabilisation | ongoing; vscode-lean4 v0.0.242 of 2026-11-11 | **parity target** (see `VSCODE-PARITY.md` for feel; feature parity is a separate list) |
| 7 | case studies in software/hardware verification | e.g. LNSym (<https://github.com/leanprover/LNSym>, pushed 2026-11-06) | real-project tests |
| 8 | Verso PDF extraction, interactive website generation | PDF via LaTeX is "relatively immature" per Verso's own docs (<https://verso.lean-lang.org/doc/latest/>, via search summary) | "Export to PDF" from IDEiL would hit this immaturity; agent B's TeX renderer topic |
| 8 | LaTeX-inspired DSL prototype for scientific writing | not found | agent B (Lean TeX renderer) |
| 8 | live.lean-lang.org usability | live site exists | IDEiL's scratchpad is the offline equivalent |
| 8 | Lean Online Platform MVP (web UI, sandboxing) | became the Workbench (beta) | see Y4 |
| 8 | literate Lean authoring guide | Verso's user manual (<https://verso.lean-lang.org/doc/latest>) | bundle offline (`OFFLINE-LEARNING.md`) |
| 8 | revamped educational games framework | **unverified** (no announcement found) | `OFFLINE-LEARNING.md` |

## Years 1 and 2 (history; mostly delivered)

These are listed for completeness; nearly all of them are now part of the toolchain IDEiL embeds, and none is an open
opportunity except where noted.

- **Y2 (Aug 2024 – Jul 2025)**: cloud cache; private registries; private build systems (Bazel/Brazil); FFI paper
  cuts; Mathlib benchmark suite in core; Mathlib technical-debt plan; PR process; support for the FLT project;
  **UI performance; revamped auto-completion; new-user experience** (IDEiL parity targets); parallelism; `structure`
  command; structure instances; **module system** (shipped); phase separation; skipping expensive tactics; **reference
  manual** (shipped, Verso); **TPIL and FPIL ported to Verso** (see `OFFLINE-LEARNING.md`); new Verso release; website
  relaunch; Std scope document; basic types; **LeanSAT in core** (`bv_decide`, shipped); other finite types; HTTP
  server library (present in 4.35); async IO (present); mutual/nested structural recursion; simp theorem generation;
  kernel reduction engine; **grind** (shipped, 4.22); kernel performance; new code generator (shipped); **VS Code
  integrated chat assistant** (status unverified); **Moogle 2.0** (moogle.ai's HTTPS certificate is expired and HTTP
  returns 404 on 2026-11-12 — treat as gone); Lean datasets for partners.
- **Y1 (Aug 2023 – Jul 2024)**: error messages; elaborator usability; **VS Code plugin; LSP server features** (IDEiL
  reimplements the client side); **code formatter** (item 19, still open in 2026); incremental and parallel
  elaboration (shipped); `#lang`-style extensibility; module system; recursion; proof by reflection; automation
  overhead (omega shipped); test framework; Lake + Reservoir; CI against Mathlib; Std; **documentation authoring tool
  (Verso), reference manual, website**; metaprogramming guide; ML integration (REPL, gym: the community `repl`); new
  code generator; **debugger** (later explicitly dropped, Y4-1 §8).

## Ranked shortlist

Ranked by value to IDEiL per unit of effort, with collision risk as a tie-breaker.

1. **Trust panel over the shipped checkers** (S–M). All six checkers are already in the 4.35 toolchain IDEiL ships
   with, and IDEiL already exports per file. Offer every checker per file, a `--paranoid`-style "all checkers" run,
   and per-declaration verdicts in the gutter; add **"Lean: Check Project"** that runs `lake check --from-export` on
   IDEiL's own export (macOS has no bubblewrap; the sandbox question goes to agent C). This is the most distinctive
   showcase of where Lean is going, with no collision risk.
2. **`lake comparator` beside IDEiL's own audit** (S). Same `comparator.json`, upstream verdict authoritative, IDEiL's
   in-editor audit as the instant preview. Removes the duplication risk rather than adding to it.
3. **Toolchain bump to 4.36 when it is stable** (M). Brings instance caching (#14316), the lean-beam bundle (#15665),
   the `grind =>` goal fix (#15331); needs the forks moved and an audit of `String` ordering (#15581). Prerequisite for
   5.
4. **"Try automation here" + suggestion code actions** (S). `try?` / `grind?` / `simp? +suggestions` already work
   through IDEiL's `Try this` code actions; make it one command with a speculative run.
5. **lean-beam integration** (M, after 3). Start `lean-beam-mcp` for the open project (IDEiL as the host an AI agent
   shares), and evaluate Beam's `runAt` and navigation requests for the **external engine's feature gap** (round 6 open
   item). Beta interfaces: keep the adapter thin.
6. **Formatter hook** (S, but only after upstream ships). Build "Format Document" plumbing against a stub; never write
   an own formatter.
7. **Verso authoring support** (M): live preview of a Verso document beside its source; the onboarding entries
   "New Verso Document / New Blueprint Project" on the Welcome page.
8. **VC view for `vcgen` / new `do` verification** (M). Good showcase for software verification users; wait until
   `vcgen` is no longer experimental.
9. **Palomar web tab + local re-check** (M). Attractive, but the content licence is not stated; ask before bundling
   anything.
10. **`lake lint --code-quality` into Problems** (S). Small, cheap, upstream-aligned.

Not recommended: an own formatter, an own export format, a debugger, anything around Grove or Nerodia.

## Not verified

- No Year 3 report exists that I could find; every "shipped" mark above comes from release notes or the local
  toolchain, and every "unverified" means I found neither.
- Std 1.0 RC, the performance dashboard, the counterexample generator, `rw`/`simp_rw` unification, the revamped games
  framework, the VS Code chat assistant: status not confirmed.
- The nerodia README returned 404 (branch name guessed); its description comes from the GitHub API.
- The 4.35.0 release-notes page was read to 100,000 of 103,430 characters (the last 3 % not read).
- Whether `lake check --inadvisably-no-sandbox` actually runs on macOS was not tried (no project was built or run).
- Palomar's content licence and entry counts did not load.
- Grove has no public repository I could find; its description is from a slide deck.
- Lean Workbench's licence is from the GitHub API (Apache-2.0); its README does not state one.
- The roadmap pages were read through a summarising fetch tool; wording is paraphrased except where quoted, and a
  bullet could have been merged by the tool. The Y4-1 page should be re-read directly before a decision that hinges
  on its exact wording.
