# The generated site: its wording, its counts and its headline

IDEiL can show a project's blueprint site: either the project's own Verso blueprint, or a site IDEiL
generates from the compiled code of a project that has none ("Blueprint: Open" on such a project). Both are
built by the owner's fork of verso-blueprint (`fork:` below, at the revision IDEiL pins, `fd59b81e`, in
`generator/lake-manifest.json`; a project with its own blueprint builds with its own pinned VersoBlueprint,
which `MATRIX.md` names per row). The site reads everything from the compiled modules of one build, and
**while it is generated the generator runs a kernel replay of the project's own compiled modules** ("The kernel
replay" below). A site says "proved", and draws a check mark, only where that replay accepted.

The pages that carry the words are: the front page; the chapter pages (one card per node: the informal
statement, if any, beside the Lean code); the dependency graph with its node view; and the Project Stats page
("Headline result", "Kernel replay", "How far along", "Does it build", "What the Lean code rests on"). Shots: `MATRIX.md`.

## The headline (Project Stats)

A project with a Comparator challenge gets a headline card per judged theorem.

**What it computes** (`fork:src/VersoBlueprint/Stats/Comparator.lean` `Headline.compute`):

1. Find the challenge configuration: `comparator.json` at the project root (`challenge_module`,
   `solution_module`, `theorem_names`, `definition_names`, `permitted_axioms`), else the modules
   `Comparator.Challenge` and `Comparator.Solution` with every theorem of the challenge judged and **Lean's
   standard three as the permitted axioms**.
2. Read the challenge's compiled module (`.olean`) **without importing it** (the two modules declare the same
   names). If it is not there: "Not compared: The challenge module has not been built." with the build's
   reason. If its theorems' name ranges do not spell their names in the current source (`matchesSource`):
   "Not compared: The compiled challenge module does not match its source."
3. Check that the generator's environment imports everything the challenge imports and the solution module.
4. For each judged theorem: the solution's constant of that name must be the same kind with the same universe
   parameters and type; every declaration of the challenge module that this type reaches must be the
   identical term in the solution (a definition hole and another judged theorem only by type)
   (`firstDifference`). The axioms of the solution's theorem (`collectAxioms`) must not contain `sorryAx`, and
   none may be outside the permitted list (`axiomsNotAllowed`).
5. The conditions of step 4 are `HeadlineTheorem.conditionsMet`; the headline also records the project's modules
   the solution rests on (`Headline.solutionModules`: the solution module and every module of the project it
   imports).
6. The verdict (`fork:src/VersoBlueprint/Commands/Stats.lean` `headlineVerdict`, `headlineStanding`) joins the
   conditions with the kernel replay's standing for those modules.

| Verdict token | Words | When |
|---|---|---|
| `proved` | "Lean statement proved" | the conditions hold **and** the replay accepted the solution's modules (the solution module itself among them) |
| `rejected` | "Proof rejected by the kernel checker" | the conditions hold and the replay rejected a module of the build |
| `not-replayed` | "Same Lean statement as the challenge; no sorry; permitted axioms: as the compiled files report, not replayed by a kernel" | the conditions hold and no replay gave a verdict |
| `sorry` | "Same Lean statement as the challenge; the proof uses sorry" | |
| `axioms` | "Same Lean statement as the challenge; the proof rests on an axiom the challenge does not permit (NAME)" or "… an axiom outside Lean's standard three (NAME)" | |
| `open` | "Same Lean statement as the challenge; not proved" | |
| `differs` | "Lean statement differs from the challenge: WHY (DECLARATION)" | |
| `missing`, `hole`, `not-compared` | "Not in the solution", "Definition hole", "Not compared" | |

Under a verdict that rests on the conditions stands one line (`replayNoteText`): "Kernel replay: leanchecker
(Lean 4.35.0) accepted the N project modules the solution rests on." / "Kernel replay: leanchecker (Lean 4.35.0)
rejected module M: MESSAGE" (error colour) / "No kernel replay: REASON." Under the cards: "Comparator challenge
X, solution Y. Compared by this site's generator from the compiled modules of this build, which it does not
rebuild in a sandbox as lake comparator does. The comparison runs no kernel: a verdict says "proved" only when a
kernel replay of the solution's modules accepted them." (not shown when nothing was compared). The card's order:
the verdict; the replay line; "Lean statement, from the challenge" (the statement's text from the challenge's
**source**); the axioms ("Axioms of the solution's proof"); "Definitions of the challenge: X (same in the
solution)"; the docstring under "Docstring in the challenge (not checked against the Lean statement)"; the
author's claim, if any.

## The kernel replay

`fork:src/VersoBlueprint/Stats/RunReplay.lean` `replayBuild`; the words in `fork:src/VersoBlueprint/Replay.lean`.

- **What runs.** The toolchain's own `leanchecker` (in the `bin` of Lean 4.35.0 and 4.36.0-rc2; source
  `src/lean/LeanChecker.lean` of the toolchain), one process per module, a quarter of the processors at once
  (one to four), at a lower priority, with a time limit for the whole replay (900 s for `vbp build`; 480 s when
  IDEiL generates a site from code, `Ideil/Project/CodeSite.lean` `replaySeconds`). For the module it names,
  it loads the module's imports and checks every constant the module adds again in Lean's kernel
  (`Lean.Environment.replay`). `leanchecker` itself replays every module whose name starts with an argument,
  all in one process, each with its own copy of its imports; so a module with children is given a search path
  on which it is the only module of the project the checker finds by name (`buildShadow`), and the module the
  checker reports with `-v` is checked against the one named.
- **Which modules.** The project's modules in the environment the site is generated from, the modules the
  Comparator solution rests on, and every module of the project those import. A module with no compiled file
  among the project's own (a file run as a script) is listed as not replayed. **Modules outside the project
  (Lean's own library, Mathlib, other dependencies) are loaded as imports and not replayed.**
- **Where the checker comes from.** `LEAN_SYSROOT` (Lake sets it; IDEiL passes the project's Lean installation),
  or beside the running `lean`; `VERSO_BLUEPRINT_KERNEL_CHECKER` names another, or is `off`. No toolchain is
  looked up by name. Without one the result is "no kernel checker was found".
- **The record.** An accepted module is not replayed again while nothing it rests on changed: its key is the
  SHA-256 of its compiled files' contents, the keys of the project's modules it imports, the checker (path,
  size, modification time, version) and the sizes and modification times of every compiled module outside the
  project on the search path. `vbp build` keeps the record in the project's build directory; IDEiL keeps it
  beside the generated site. So "accepted" can mean "accepted in an earlier build from the identical files";
  the band says so.
- **The band "Kernel replay"** on the Project Stats page: "Accepted: leanchecker (Lean 4.35.0) checked every
  constant of this project's N compiled modules again in Lean's kernel, in a process of its own." / "Rejected:
  leanchecker (Lean 4.35.0) found a problem in module M. Nothing on this site counts as checked by a kernel."
  with the checker's message / "Not replayed by a kernel: REASON. The marks on this site say what the compiled
  files report."; the folded list of modules; then: "A replay checks each constant that a module of this project
  adds again in Lean's kernel, on top of the module's imports, reading the compiled modules as they were when
  the site was generated (a module whose compiled file is identical to one a replay accepted before, with
  identical imports, is not replayed twice). It leaves trusted: the checker and Lean's kernel in it; the
  compiled modules of everything outside this project (Lean's own library and the project's dependencies), which
  are loaded and not replayed; and Lean's elaborator, for the step from the source text to the compiled module.
  It says nothing about what a statement means."
- **Reasons for no verdict**: "no kernel checker was found"; "leanchecker (Lean V) did not finish within N s";
  "the replay was stopped: leanchecker (Lean V) went over its memory limit of N MiB while it replayed module M";
  "leanchecker (Lean V) could not run to a verdict"; "the kernel replay was switched off for this build"; "this
  site was generated without a kernel replay" (a generator run directly, without `--kernel-replay`).
- **Cost, measured** (the M2 Ultra, 64 GiB, 24 cores; four checker processes at once, load 2 to 6): Rokicki's
  constant with its blueprint, 15 modules, replay 23 s, the checker processes together at most 1.0 GB of memory
  footprint; Noperthedron with its blueprint, 62 modules, 66 s, at most 2.3 GB; the example port, 3 modules, 3 s,
  0.13 GB; the Prime Number Theorem project copy, 104 modules, 99 s, at most 1.1 GB (one at a time: 262 s,
  0.4 GB). One process for all of a project's modules, as before, went past 40 GB on the three larger projects
  and was stopped. With every module recorded nothing is replayed.
- **Limits.** Time: the whole replay has the limit above; a replay stopped there is "did not finish". Memory:
  each checker process has a cap (`VERSO_BLUEPRINT_KERNEL_REPLAY_MEMORY_MB`; by default the processes run at
  once share a quarter of the machine's physical memory, so 4 GiB each on a 64 GiB Mac with four at a time); its
  memory is sampled twice a second (the physical footprint on macOS, anonymous and swapped memory on Linux), and a
  process over the cap is stopped: no verdict, "the replay was stopped: … went over its memory limit …". A cap
  sampled this way can be overshot between two samples; what it bounds is a process that keeps growing. IDEiL
  runs the generator in a process group of its own, so the generator and its checker processes end at its time
  limit, at Build: Cancel and when IDEiL ends.

**Against `lake comparator`.**

| | `lake comparator` | the site's headline |
|---|---|---|
| Builds challenge and solution from source | yes, in a `bwrap` sandbox (Linux) | no: reads the `.olean` files the project's own build wrote |
| Compares the terms | yes, on the two exports | yes, the same rule, on the loaded environment |
| Checks the axioms | yes, against `permitted_axioms` | yes, the same; standard three when no list is given |
| Replays the solution in a kernel | yes, with its imports (with `--paranoid` in four more checkers) | yes: the project's own modules, by `leanchecker`; the imports outside the project are not replayed |
| Runs on macOS | no | yes |

**The forged proof** (`MATRIX.md` row M10): a solution whose proof uses a constant added with the kernel switched
off (`set_option debug.skipKernelTC true` with `Lean.addDecl`) has no `sorry` and no extra axiom, so step 4
accepts it. The kernel replay rejects its module ("(kernel) declaration type mismatch, 'Cmp.sneaky' has type True
but it is expected to have type False"), and the badge reads "Proof rejected by the kernel checker". Before this
change the badge read "Lean statement proved". Neither the editor nor the fork flags `debug.skipKernelTC` in a
source; the replay is what notices.

**What follows from comparing the compiled challenge** while the card shows the *source* statement: an edit
inside a challenge statement that moves no theorem name, made outside IDEiL and not rebuilt, leaves the
comparison on the old compiled module while the card shows the new text (`matchesSource`'s own comment: "An
edit that moves a theorem breaks this, one inside a statement may not: Lake decides when the module is
rebuilt"). Inside IDEiL a save of the challenge regenerates the site (`docs/qa/BUGS.md` R8-X2-01, fixed). Not
tested from outside IDEiL for this packet.

**The axiom rule changed in this round.** The headline used to call a theorem "Proved" when the statement
matched and there was no `sorry`, whatever axioms the proof used; a project axiom gave a green badge with a side
note. Now "Lean statement proved" also needs every axiom permitted (`docs/decisions/WP8-R8-X5-what-proved-means.md`,
"The cases settled", item 4). Without `comparator.json` the permitted list is Lean's standard three (before:
any axiom).

## Node marks

`fork:src/VersoBlueprint/Informal/Block/Render.lean` `statusGlyph`, `StatusGlyphKind`. Every meaning is about
the node's Lean code.

| Mark | When | Words (tooltip, node view) |
|---|---|---|
| `✓` | every Lean declaration of the node, with everything it uses, is free of `sorry` (the inspection could read every body it reached), no axiom outside the standard three, **and the kernel replay accepted the node's module** | "Lean proof complete: no sorry in it or in what it uses; checked again in Lean's kernel by leanchecker (Lean 4.35.0)" (theorem), "Lean definition complete: …" (definition) |
| `◇` (neutral colour) | the same without an accepted replay that covers it: no replay, no verdict, or the node is not part of a replayed module (a declaration's module is outside the project's replayed modules, or is not known: a code block in a file that is never compiled) | "Lean proof without sorry, as the compiled files report; not replayed by a kernel (REASON)" |
| `⊘` (error colour) | the same, and the replay rejected the build: every such node, since the checker stops at its first problem | "Lean proof not accepted: leanchecker (Lean 4.35.0) rejected this build (module M)" |
| `⚠` | free of `sorry` but resting on an axiom outside the standard three, or on compiled code | "Lean proof without sorry, resting on an axiom outside Lean's standard three (NAME)" / "… resting on the result of compiled code (NAME)" |
| `⚠` | an axiom or opaque constant as the node's declaration | "Declared without a proof or a body (an axiom or an opaque constant): assumed, not proved" |
| `⚠` | a `sorry` in the statement, or code that could not be inspected | "Lean code needs a look: a sorry in the statement, an axiom (declared, or used beyond Lean's standard three), or code that could not be inspected" |
| `◐` | a `sorry` in the proof or in what it uses | "Lean code incomplete: a sorry in the proof or in what it uses" |
| `✗` | the named declaration is not in the environment | "Lean declaration missing" |
| `○` | no declaration attached | "No Lean declaration" |

The status legend ends "A mark is about the Lean code only. No tool checks that an informal statement says
the same as the Lean statement." The graph's legend: border "In Lean, no sorry", fill "Lean code without
sorry" / "Lean code without sorry, dependencies too", with "A status is about Lean code: no tool checks that a
Lean statement says what its informal statement says."

## Colour

`fork:src/VersoBlueprint/StatusColors.lean` `successColors`, `replayScopeCss`;
`fork:src/VersoBlueprint/ReplayView.lean`; `fork:src/VersoBlueprint/Replay.lean` `siteState`.

Green is a statement, so it follows the replay as the check mark does. Every success colour is a custom
property with two values; the property the stylesheets use carries a neutral grey and takes its green value
only inside an element marked as accepted (the class `bp_replay_accepted`, or the attribute
`data-bp-replay-scope="accepted"`). A page or an element that carries no such mark shows no green.

| What | Green when | Otherwise |
|---|---|---|
| A node: its fill and border in the dependency graph, its mark, the status chips of its Lean code | its Lean code has no `sorry` **and** the accepted replay covers the module of every Lean declaration of the node (the check mark's rule, without the axiom condition: see below) | grey fill and border; `◇` or `⊘` |
| The graph's darker fill, "dependencies too" | as above, and the replay covers every node the node depends on, directly or not | the node is drawn as complete on its own (the lighter fill) |
| Counts, bars, legends: the progress bar and its legend on Project Stats, the cards "Fully closed" and "Lean complete, dependencies open" of the Blueprint Summary, the graph's legend | the replay accepted the build **and** no node with Lean code is left uncovered (`Replay.siteState`: `accepted`) | grey; each entry says "(as the compiled files report, not replayed by a kernel)", the page says once why ("The counts are as the compiled files report, not replayed by a kernel: REASON."); Project Stats lists the uncovered nodes |
| After a rejected replay | nothing | grey fills, bars and cards; the entries say "(this build was rejected by the kernel checker)"; the sentence "This build was rejected by the kernel checker: the counts say what the compiled files report, and nothing here counts as checked by a kernel." and the headline are in the error colour |

**No per-node green on a partly rejected project.** `leanchecker` stops at its first problem, the result of a
rejected replay records no module as accepted, and which declarations rest on the rejected one is not known.
So a rejection stands against every node. Per-node colour exists only under an accepted replay, for the nodes
it does not cover.

**A code block in a file that is never compiled.** A declaration written in a code block of the blueprint's
own text records the module the block was elaborated in (`Data.LiterateDef.module`). The node is covered only
when that module is among the replayed ones; otherwise its mark is `◇` with "not part of a replayed module: M
is not among the project's modules that were replayed" (or "… the module of D is not known"), its fill is
grey, and the site's counts are grey with "1 node with Lean code is not part of a replayed module".

The headline's card and the sentence "Accepted: …" of the replay band are marked by their own standing, so
they stay green on a site whose counts are grey because one node is uncovered. The work queue's "ready"
stripe is the graph's blue for "ready", not a success colour.

Not changed: a node whose proof rests on a project axiom or on compiled code has the mark `⚠` and is still
counted, and filled, as "Lean complete" (`OPEN-CHOICES.md` item 2): under an accepted replay its fill is
green.

## Counts ("How far along") and the ledger

`fork:src/VersoBlueprint/Commands/Stats.lean` `leanCompleteText`, `informalText`;
`fork:src/VersoBlueprint/Stats/Collect.lean` `leanProgressOf`.

- "N nodes: T theorems, D definitions" (every non-theorem declaration is a definition).
- "Lean complete (no sorry in a node's Lean code or in what that code uses): a of T theorems, b of D
  definitions." **A node resting on a project axiom or on compiled code counts as Lean complete** here
  (the count is of `sorry`-freedom; `complete := proofStatus == .formalized || …WithAncestors`), while its
  mark is `⚠`, not `✓`. The axioms are listed in the ledger instead.
- "Informal statements: none. Every node shows its Lean code alone." or "Informal statements: K of N nodes
  have one. No tool has checked any of them against the Lean statements." A node counts when its statement
  has a body (`hasStatementBody`); Create from Code leaves a theorem without a docstring empty.
- The bar's buckets "Lean complete, dependencies too" and "Lean complete, a dependency is not"; the chapter
  table's column "Lean complete" (nodes whose own Lean code has no `sorry`).
- "What the Lean code rests on" (the ledger): rows "a sorry of its own", "sorry through a dependency", "axioms
  beyond Lean's standard three", "the result of compiled code (native_decide)"; when empty: "No node's Lean
  code uses sorry, an axiom outside Lean's standard three or the result of compiled code, as Lean reports the
  axioms of this build."
- "Does it build": "3 of 3 Lean files compiled: …" (a compiled file exists; not that it is current), "No Lean
  declaration of a node has a sorry of its own."
- Identity: name, licence, Lean version, package revisions, then "This page reports on one build, made with
  Lean v4.35.0 and the package revisions above. No other toolchain or revision was checked."

## Numbering

A site generated from code numbers nothing (`fork:` `NumberingMode.none`): nodes are titled by kind and
declaration name ("Theorem OAI.FiniteCongruence.graph_criterion"), chapters carry no number, and the front
page says "Nodes are named by their declarations and carry no numbers: nothing here is the numbering of a
paper." (`fork:src/VersoBlueprint/CodeSite/Build.lean`). A written blueprint keeps its author's numbers; the
headline links to "This site's Theorem 6.1" (or "Its node on this site" on a site generated from code). A
paper's own number appears only where an author supplies it in `informal-claims.json`.

## Informal statements: their sources

`fork:src/VersoBlueprint/Meaning.lean` `sourcePhrase`, `sourceLine`, `uncheckedNote`.

| Label | Source |
|---|---|
| "Informal statement from the blueprint" | a statement written in a Verso blueprint |
| "… from the project's TeX blueprint" | a `leanblueprint` folder's TeX |
| "… from a blueprint attribute" | the docstring inside a `@[blueprint]` attribute |
| "… from the docstring" | the declaration's docstring |
| "Docstring in the challenge (not checked against the Lean statement)" | the challenge theorem's docstring, on the headline card |
| "Author's claim" | the project's `informal-claims.json` |

Beside each stands "No tool has checked that this text says the same as the Lean statement."; on chapter
cards the short form "Informal statement from SOURCE · not checked against the Lean statement". All of it is
rendered as escaped text.

## Author's claims and attestations

`informal-claims.json` at the project root (format: `manual/Manual/Guide/Marks.lean`, "Saying Which Result a
Declaration Is Meant to State"; reader: `fork:src/VersoBlueprint/Stats/Claims.lean`; view:
`fork:src/VersoBlueprint/ClaimView.lean`): the source (title, authors, version, address) and per declaration the
result's own number in the source, its informal statement and attestations (who, when, a note). Shown on the
headline card, in the node's view and on its chapter page, under "Author's claim"; for declarations the
headline does not judge, in a band "Author's claims". An attestation reads "Attested by A. Reader,
2026-01-31: compared with v2", followed by "An attestation is a person's statement, not a check."; without one,
"Nobody has recorded comparing it with the Lean statement." **Attestations are not signed**, and nothing checks
who wrote them; no mark, colour or count changes because of one. The file is separate from `comparator.json` on
purpose: that file configures a judgement a tool makes.

## Before and after: the most important rewordings

From `docs/decisions/WP8-R8-X5-wording-inventory.md` (62 strings: 31 exact, 15 overstated, 16 ambiguous; every
overstated or ambiguous one reworded, three with a change of what is computed).

| Where | Said | Says now | Why |
|---|---|---|---|
| headline badge | "Proved" | "Lean statement proved" (and **computed**: every axiom must be permitted, and a kernel replay must have accepted the solution's modules) | a proof from a project axiom was "Proved"; then a forged proof was "Lean statement proved" |
| under the headline cards | "From the Comparator challenge X, proved in Y. A summary for readers; lake comparator is the authority." | "Comparator challenge X, solution Y. Compared by this site's generator from the compiled modules of this build: not rebuilt in a sandbox and not replayed in a kernel, as lake comparator does." | "proved in" whatever the verdict; nothing said what the summary leaves out |
| headline card | the challenge's docstring directly under "Proved" | after the statement and the axioms, under "Docstring in the challenge (not checked against the Lean statement)" | the prose read as what was proved |
| headline card, node link | "Theorem 2.28" | "This site's Theorem 6.1" (written blueprint) / "Its node on this site" (generated) | read as the paper's number; the paper's result was Theorem 2.2 |
| node titles on a generated site | "Theorem 2.28", "Definition 1.1" | "Theorem OAI.FiniteCongruence.graph_criterion" | as above |
| node mark `✓` | "Proved in Lean" | "Lean proof complete: no sorry in it or in what it uses" / "Lean definition complete: …" (and **computed**: an extra axiom gives `⚠`) | said of definitions; said whatever the axioms |
| mark detail | "Statement: completed; Proof: completed" | "Lean statement: no sorry; Lean proof: no sorry" ("Lean body" for a definition) | read as "an informal statement was completed", on a site with none |
| Stats lead | "51 nodes · 100% fully proved" | "51 nodes: 32 theorems, 19 definitions" / "Lean complete (…): 32 of 32 theorems, 19 of 19 definitions." / "Informal statements: none. Every node shows its Lean code alone." | definitions counted as proved |
| Stats "Trust" | "Trust"; "Nothing in the ledger limits trust: …" | "What the Lean code rests on"; "No node's Lean code uses sorry, …, as Lean reports the axioms of this build." | "nothing limits trust" was overstated |
| Stats identity | name, licence, versions | adds "This page reports on one build, made with Lean v4.35.0 … No other toolchain or revision was checked." | a port's site did not say which build |
| site title | "Readme" (the README's first heading) | the Lake package's name | a heading that names no project |
| graph legend | "Formalized", "locally formalized" | "In Lean, no sorry", "Lean code without sorry" | "formalized" says an informal statement was turned into Lean |

## What a site does not establish

1. Anything by a kernel about the compiled modules outside the project: Mathlib, Lean's own library and other
   dependencies are loaded, not replayed. And nothing by a kernel at all where the band says "Not replayed".
2. That the compiled modules are an honest build of the sources (they are the project's own build output; the
   replay checks the compiled modules, not that they came from the sources shown).
2a. That a green node rests on no axiom: colour follows the replay ("Colour" above), and a kernel accepts a
   proof from a project axiom. Such a node has the mark `⚠` and a green fill under an accepted replay
   (`OPEN-CHOICES.md` item 2).
3. That a Lean statement says what its informal statement, docstring, claim or attestation says.
4. That the release a site was ported from (another Lean, another Mathlib) checks.
5. Anything about results of a paper that are not formalized: a site shows the theorems it has.
