# The generated site: its wording, its counts and its headline

IDEiL can show a project's blueprint site: either the project's own Verso blueprint, or a site IDEiL
generates from the compiled code of a project that has none ("Blueprint: Open" on such a project). Both are
built by the project's fork of verso-blueprint (`fork:` below): IDEiL's generator at the revision
`generator/lake-manifest.json` pins (`9fa92b2bf1d3bf2071963157e077b011666c435d`), a project with its own
blueprint with the VersoBlueprint revision that project pins (`MATRIX.md` names it per row). The fork's
changes are meant for upstream. The site reads everything from the compiled modules of one build, and
**while it is generated the generator runs a kernel replay of what the site's declarations depend on**: the
declarations of its nodes and the theorems its headline judges, each with every constant it depends on, in
the project, in its dependencies and in Lean's own library, exported in one file and checked from an empty
environment by the toolchain's `leanchecker`, in a worker process with bounded time and memory ("The kernel
replay" below). A site says "proved", draws a check mark and uses its success colour only for what that
replay covers and accepted. The design is `docs/design/site-kernel-replay.md`.

The pages that carry the words are: the front page; the chapter pages (one card per node: the informal
statement, if any, beside the Lean code); the dependency graph with its node view; the Blueprint Summary; and
the Project Stats page ("Headline result", "Kernel replay", "How far along", "Does it build", "What the Lean
code rests on", "What this page reports, and what it does not"). Pictures: `MATRIX.md`.

## The headline (Project Stats)

A project with a Comparator challenge gets a headline card per judged theorem; without one the card reads "No
headline result: a Comparator challenge (a module that states the main theorems with sorry, and a solution
module that proves them) would add one here."

**What it computes** (`fork:src/VersoBlueprint/Stats/Comparator.lean` `Headline.compute`):

1. Find the challenge configuration: `comparator.json` at the project root (`challenge_module`,
   `solution_module`, `theorem_names`, `definition_names`, `permitted_axioms`; read by `ChallengeConfig.parse`,
   which requires `permitted_axioms` as `lake comparator` does), else the modules `Comparator.Challenge` and
   `Comparator.Solution` with every authored theorem of the challenge judged (`isAuthored`) and **Lean's
   standard three as the permitted axioms**.
2. Read the challenge's compiled module (`.olean`) **without importing it** (the two modules declare the same
   names). If it is not there: "Not compared: The challenge module has not been built." with the build's
   reason. If its theorems' name ranges do not spell their names in the current source (`matchesSource`):
   "Not compared: The compiled challenge module does not match its source."
3. Check that the generator's environment imports everything the challenge imports and the solution module.
4. For each judged theorem: the solution's constant of that name must be the same kind with the same universe
   parameters and type; every declaration of the challenge module that this type reaches must be the
   identical term in the solution (a definition hole and another judged theorem only by type)
   (`firstDifference`). The axioms of the solution's theorem must not contain `sorryAx`, and none may be
   outside the permitted list (`axiomsNotAllowed`).
5. The conditions of step 4 are `HeadlineTheorem.conditionsMet`.
6. With a kernel replay, steps 2 to 5 are made **again in the environment the replay exports from**
   (`ReplayRequest.run`, `Headline.computeIn`), and that headline replaces the one captured with the site's
   data. Its axioms are found by walking the terms of that environment (`restingAxioms`,
   `Headline.withWalkedAxioms`), not read from the axiom tables that compiled modules record.
7. The verdict (`fork:src/VersoBlueprint/Commands/Stats.lean` `headlineVerdict`, `headlineStanding`) joins the
   conditions with what the replay established for the judged theorem (`Replay.provedStanding`): the replay
   checked it with everything it depends on, and found no axiom under it that the challenge does not permit.

| Verdict token | Words | When |
|---|---|---|
| `proved` | "Lean statement proved" | the conditions hold **and** the replay accepted an export that holds the theorem with every constant it depends on, and found no axiom under it outside the permitted list |
| `rejected` | "Not accepted: the kernel checker rejected this build" | the conditions hold and the replay rejected the export |
| `not-replayed` | "Same Lean statement as the challenge; no sorry; permitted axioms: as the compiled files report, with no verdict of a kernel replay" (a replay was started and stopped, at a limit or on an error), or "…, not replayed by a kernel" (no replay ran, it was switched off, no checker was found, the export went over its limit before the checker ran, or the replay accepted the build without covering the theorem) | the conditions hold and no replay gave a verdict that covers the theorem |
| `axioms` | "Same Lean statement as the challenge; replayed and accepted by a kernel; it rests on an axiom outside Lean's standard three (NAME)" (or "… the challenge does not permit (NAME)"), "which a kernel accepts without a proof, so it is not shown as proved" | the conditions hold as the compiled files report, the replay accepted the theorem with everything it depends on, and found under it an axiom the verdict does not allow |
| `sorry` | "Same Lean statement as the challenge; the proof uses sorry" | |
| `axioms` | "Same Lean statement as the challenge; the proof rests on an axiom the challenge does not permit (NAME)" or "… an axiom outside Lean's standard three (NAME)" | |
| `open` | "Same Lean statement as the challenge; not proved" | |
| `differs` | "Lean statement differs from the challenge: WHY (DECLARATION)" | |
| `missing`, `hole`, `not-compared` | "Not in the solution", "Definition hole", "Not compared" | |

Under a verdict that rests on the conditions stands one line (`replayNoteText`): "Kernel replay: leanchecker
(Lean 4.35.0) accepted this theorem and every constant it depends on, in this project, in its dependencies and
in Lean's own library, starting from an empty environment." (with "(in an earlier run, for an export identical
to this build's)" when the record answered) / "Kernel replay: leanchecker (Lean 4.35.0) rejected this build:
MESSAGE" (error colour) / "No kernel replay: REASON." / "No verdict of a kernel replay: the replay found an
axiom under it that a kernel accepts without a proof (NAME)." Under the cards (`headlineMethodText`):
"Comparator challenge X, solution Y. Compared by this site's generator from the compiled modules of this build,
which it does not rebuild in a sandbox as lake comparator does. The comparison runs no kernel: a verdict says
"proved" only when a kernel replay accepted the theorem with everything it depends on." (not shown when
nothing was compared). The card's order: the verdict; the node link ("Its node on this site" on a site
generated from code, "This site's Theorem N" on a written blueprint); the replay line; "Lean statement, from
the challenge" (the statement's text from the challenge's **source**); "Axioms of the solution's proof"; the
docstring under "Docstring in the challenge (not checked against the Lean statement)"; the author's claim, if
any; below the cards "Definitions of the challenge: X (same in the solution)".

When the compiled modules could not be loaded for the replay (a module name with two compiled files, the
worker stopped at a limit), a site generated from code has no card: "Not compared: The compiled modules were
not loaded for the comparison. (REASON)". A written blueprint keeps the comparison captured when its
generator was compiled, with the neutral verdict.

## The kernel replay

`fork:src/VersoBlueprint/Stats/RunReplay.lean` (`loadModules`, `restingAxioms`, `prepareExport`, `checkExport`,
`duplicateModule?`), `fork:src/VersoBlueprint/Stats/Comparator.lean` (`ReplayRequest.run`,
`ProjectStats.withKernelReplayAt`); the words in `fork:src/VersoBlueprint/Replay.lean`.

- **What is checked.** The roots are the Lean declarations of the site's nodes and the theorems the headline
  judges. Each root is checked together with every constant it depends on: through its type and its value
  (statement and proof; for an inductive type its constructors and recursors), to the end, wherever that leads:
  the project's modules, its dependencies (Mathlib included), and Lean's own library (`Init`, `Std`, `Lean`).
  **Nothing is exempt as toolchain.** Constants that no root depends on are not checked.
- **How.** A worker process loads the compiled modules into one environment, takes the roots from it and writes
  them, with everything they depend on, to a file in the export format of the Lean toolchain, using the
  toolchain's own exporter (`LeanExport`, the code of `leanexport`). The toolchain's `leanchecker --from-export`
  then adds every constant of the file to an **empty** environment through Lean's kernel. Only the checker's own
  line "Lean default kernel accepts the solution" with exit status 0 counts as acceptance.
- **One environment.** The comparison with the challenge, the axioms and the exported constants come from the
  same loaded modules ("The headline", step 6). The checker is given no module name and reads no compiled
  module, so it cannot be led to another file than the one the site reports on.
- **A module name with two files.** The environment is loaded by module name. A loaded module, or the
  challenge, whose compiled file is in more than one directory of the search path gives no verdict, in either
  order of the path: "module M has a compiled file in more than one directory of the search path (DIRS), so
  which of them a build means depends on the order of the path". Directories are compared by their real
  paths: a symbolic link to the same file counts once; a hard link counts as a second file; on a file system
  that ignores case, two names that differ by case are two files for one module.
- **Axioms.** A kernel accepts an axiom without a proof. The worker walks the terms for the axioms under each
  root. A root with an axiom outside Lean's standard three under it (`sorryAx` and the axioms `native_decide`
  adds are such; for a judged theorem: outside the challenge's permitted list) is checked and is **not** shown
  as proved.
- **The worker.** The generator of a written blueprint runs under `lean --run` with the project's modules
  loaded, and a second copy of a compiled module in one process is read into memory again. So the loading and
  the export happen in a process of their own: `vbp`, which `vbp build` names to the generator
  (`--kernel-replay-with`); for IDEiL's bundled generator, the shared-runtime launcher with its paths, which
  IDEiL names (`VERSO_BLUEPRINT_KERNEL_REPLAY_WORKER`, `Ideil/Project/CodeSite.lean` `replayEnv`). A generator
  without a worker gives no verdict and says so.
- **Which checker runs.** `VERSO_BLUEPRINT_KERNEL_CHECKER` names a program, or is `off`; otherwise `leanchecker`
  is looked for in `LEAN_SYSROOT` and beside the running program. No toolchain is looked up by name on the
  `PATH`. Lake sets `LEAN_SYSROOT` for `vbp build`; for a site from code IDEiL passes the project's own Lean
  installation (`CodeSite.sysrootOf?`, `runGenerator`). So the site's checker is the **project toolchain's**
  `leanchecker`, and IDEiL's checker pins (`Ideil/Kernel/CheckerPins.lean`, which hold for the editor's
  re-check) are not applied to it (`OPEN-CHOICES.md`, item 9). The page names the program that ran. Without
  one the result is "no kernel checker was found".
- **The record.** The key of an accepted export is the SHA-256 of its bytes (hashed in 4 MiB pieces as it is
  written, then the SHA-256 of the pieces' digests and the length) with the checker's path, size, modification
  time and Lean version. An entry stands for that export and that checker and nothing else; the export is
  written and hashed from the loaded environment on every build, and only the checker's run is saved. The
  record is never read from the project: `vbp build` keeps it in the user's cache directory, IDEiL beside the
  generated site (a site from code, `replayEnv`) and in its blueprint cache (a written blueprint,
  `Ideil/Project/Build.lean` `replayRecordEnv`). So "accepted" can mean "accepted in an earlier build for the
  identical export"; the band and the line under the verdict say so.
- **The band "Kernel replay"** on the Project Stats page (`Replay.Result.summary`): "Accepted: leanchecker
  (Lean 4.35.0) checked N declarations and everything they depend on, C constants in all (A of this project,
  B of Mathlib, … and D of Lean's own library (Init)) again in Lean's kernel, starting from an empty
  environment." (from the record: "Accepted: leanchecker (Lean 4.35.0) accepted an export identical to this
  build's in an earlier run: N declarations and everything they depend on, …") / "Rejected: leanchecker (Lean
  4.35.0) found a problem in what this site's declarations depend on. Nothing on this site counts as checked by
  a kernel." with the checker's message / "Not replayed by a kernel: REASON. The marks on this site say what the
  compiled files report."; then folded lists: the declarations checked; the declarations of the site that the
  replay does not cover, each with its reason (not in the compiled modules that were loaded, in another module
  there, unsafe code); the declarations that depend on an axiom outside the standard three, with the axioms;
  the nodes not part of the replay; the nodes without `sorry` that rest on such an axiom. Then what a replay is
  and what it leaves trusted (`Replay.trustedText`): "… It leaves trusted: the checker and Lean's kernel in it;
  the export, which the generator writes from the modules it loaded with the exporter of the Lean toolchain;
  and Lean's elaborator, for the step from the source text to the compiled module. A kernel accepts an axiom
  without a proof, so the axioms a declaration depends on are found by walking the same terms, and a declaration
  that depends on one outside Lean's standard three is not shown as checked. A replay says nothing about what a
  statement means."
- **Reasons for no verdict** (`Replay.Result.whyNot`): "no kernel checker was found"; "the replay with
  leanchecker (Lean V) did not finish within N s"; "the replay was stopped: WHO went over its memory limit of N
  MiB"; "the replay was stopped: the export of what the site's declarations depend on went over its size limit
  of N MiB"; "the replay could not run to a verdict: WHY" (a module with two files, modules that cannot be
  loaded together, no worker program, a checker that did not say it accepted); "the kernel replay was switched
  off for this build"; "this site was generated without a kernel replay".
- **Limits.** Time: the whole replay (worker and checker) has 900 s in the generator; for a site IDEiL generates
  from code, the generator's limit less two minutes, 780 s with the default 900 s (`CodeSite.replaySeconds`,
  `IDEIL_CODE_SITE_TIMEOUT_MS`), so a replay that does not finish leaves time to write a site that says so.
  Memory: the worker and the checker each have a cap (`VERSO_BLUEPRINT_KERNEL_REPLAY_MEMORY_MB`; by default a
  quarter of the machine's physical memory each, 4 GiB when it cannot be read), sampled every 500 ms (the
  physical footprint on macOS), so a process can overshoot between two samples. Size: the export has a cap of
  4 GiB (`VERSO_BLUEPRINT_KERNEL_REPLAY_EXPORT_MB`). Stopped at a limit, the outcome is no verdict with the
  limit named. IDEiL runs the generator in a process group of its own, so the generator, its worker and the
  checker end at its time limit, at Build: Cancel and when IDEiL ends (`CodeSite.cancel`,
  `LeanTests/SiteGenerator.lean`, `LeanTests/CodeSiteUi.lean`).
- **Cost, measured** (Apple M2 Ultra, 64 GiB, 24 cores, under a load average of 2 to 7, November 2026; times
  and peaks from the generator's own progress lines, memory sampled twice a second): the example port (site from
  code), 51 roots and the judged theorem, 3,387 constants, export 11 MiB, worker 3 s, checker 1 s; Rokicki's
  constant (`vbp build`), 82 roots and the judged theorem, 59,247 constants, 381 MiB, worker 36 s at most
  1,062 MiB, checker 47 s at most 616 MiB; Noperthedron (`vbp build`), 126 roots, 34,357 constants, 240 MiB,
  worker 13 s, checker 40 s at most 1,737 MiB; a copy of the Prime Number Theorem project (site from code), 2,866
  roots, 84,978 constants, 675 MiB, worker 51 s, checker 92 s, each at most about 1 GiB. An unchanged project
  pays the worker's time again on every build and skips the checker.

**Against `lake comparator`.**

| | `lake comparator` | the site's headline |
|---|---|---|
| Builds challenge and solution from source | yes, in a `bwrap` sandbox (Linux) | no: reads the `.olean` files the project's own build wrote |
| Compares the terms | yes, on the two exports | yes, the same rule, on the loaded environment |
| Checks the axioms | yes, against `permitted_axioms` | yes, the same; standard three when no list is given |
| Replays the solution in a kernel | yes, with its imports (with `--paranoid` in further checkers) | yes: the judged theorem with every constant it depends on, from an empty environment, by `leanchecker`; constants it does not depend on are not checked |
| Runs on macOS | no | yes |

**A forged proof** (`MATRIX.md` row M10): a solution whose proof uses a constant added with the kernel switched
off (`set_option debug.skipKernelTC true` with `Lean.addDecl`) has no `sorry` and no extra axiom, so step 4
accepts it. The kernel replay rejects the export ("while replaying declaration 'sneaky': (kernel) declaration
type mismatch, 'sneaky' has type True but it is expected to have type False"), and the badge reads "Proof
rejected by the kernel checker". Neither the editor nor the fork flags `debug.skipKernelTC` in a source; the
replay is what notices.

**The same in a dependency** (`MATRIX.md` row M12, `tests/fixtures/replay-states/dependency`): the solution's
own module is sound, and its proof rests on a constant of that kind in a dependency. The replay of what the
theorem depends on rejects it, naming the dependency's constant ("while replaying declaration
'Lemmas.helper': …").

**One module name, two files** (`MATRIX.md` row M13, `tests/fixtures/replay-states/namesake`): the forged
solution, and a harmless compiled file of the same module name in a dependency's build folder. Nothing is
loaded, nothing is compared, no verdict is given, and the band says why.

These states, with an honest solution, the honest solution without a checker, and a replay that gets no time,
are a test: the flow `replay` of `tests/gui/app-flows.sh` builds six copies of `tests/fixtures/replay-states` with the
toolchain's own Lake, generates each site in the app and reads the pages and their computed colours in a
hidden web view. The fork carries its own tests of the replay
(`tests/VersoBlueprintTests/BlueprintKernelReplay.lean` in the fork, among them a forged constant in a
dependency, one module name with two files in both orders of the path with a symbolic and a hard link, an
axiom, the record not reused for another export, and the limits), run in the fork's repository.

**What follows from comparing the compiled challenge** while the card shows the *source* statement: an edit
inside a challenge statement that moves no theorem name, made outside IDEiL and not rebuilt, leaves the
comparison on the old compiled module while the card shows the new text (`matchesSource`'s own comment: "An
edit that moves a theorem breaks this, one inside a statement may not: Lake decides when the module is
rebuilt"). For a site from code IDEiL builds the challenge before generating (`CodeSite.buildChallenge`), and a
save of the challenge in IDEiL asks for a check of the site, which then reports it out of date
(`LeanTests/CodeSiteUi.lean`). An edit made outside IDEiL
and not rebuilt is not tested.

**Axioms and "proved".** "Lean statement proved" needs every axiom under the theorem permitted: the list in
`comparator.json`, or Lean's standard three without that file. A proof that rests on a project axiom gets the
verdict `axioms`, never "proved" (`MATRIX.md` row M5).

## Node marks

`fork:src/VersoBlueprint/Informal/Block/Render.lean` `statusGlyph`, `StatusGlyphKind`. Every meaning is about
the node's Lean code. "(Lean 4.35.0)" below is the checker's version as the page names it.

| Mark | When | Words (tooltip, node view) |
|---|---|---|
| `✓` | every Lean declaration of the node, with everything it uses, is free of `sorry` (the inspection could read every body it reached), no axiom outside the standard three, **and the kernel replay accepted every declaration of the node with everything it depends on, finding no axiom outside the standard three under them** | "Lean proof complete: no sorry in it or in what it uses; checked again in Lean's kernel by leanchecker (Lean 4.35.0), with everything it depends on" (theorem), "Lean definition complete: …" (definition) |
| `◇` (neutral colour) | the same without an accepted replay that covers it: the replay accepted the build without covering the node (a declaration is not in the compiled modules that were loaded, is in another module there, is unsafe code, or its module is not known: a code block in a file that is never compiled), a replay was started and stopped, or nothing was replayed | "Lean proof without sorry, as the compiled files report; not replayed by a kernel (not part of the replay: REASON)", "…; no verdict of a kernel replay (REASON)" or "…; not replayed by a kernel (REASON)" |
| `⊘` (error colour) | the same, and the replay rejected the build: every such node, since the checker stops at its first problem | "Lean proof not accepted: leanchecker (Lean 4.35.0) rejected this build" |
| `⚠` | free of `sorry`, covered by an accepted replay, and resting on an axiom outside the standard three or on compiled code | "Lean proof without sorry, as the compiled files report; replayed and accepted by leanchecker (Lean 4.35.0), with everything it depends on; it rests on an axiom outside Lean's standard three (NAME), which a kernel accepts without a proof, so it is not shown as proved" / "… it rests on the result of compiled code (NAME) …" |
| `⚠` | the same, where the compiled files report no axiom and the replay found one in the terms | the same, ending "(the replay found it in the terms; the compiled files report none)" |
| `⚠` | free of `sorry` and resting on an axiom or compiled code the compiled files report, under a replay that rejected, stopped or did not run | "Lean proof without sorry, as the compiled files report, resting on NAME; not accepted: leanchecker (Lean 4.35.0) rejected this build", "…; no verdict of a kernel replay (REASON)" or "…; not replayed by a kernel (REASON)" |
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
| A node: its fill and border in the dependency graph, its mark, the status chips of its Lean code | the check mark's rule: the accepted replay covers every Lean declaration of the node, each with everything it depends on, **and** found no axiom outside the standard three under them (`Replay.provedStanding`) | grey fill and border; `◇`, `⊘` or `⚠` |
| The graph's darker fill, "dependencies too" | as above, for every node the node depends on as well, directly or not | the node is drawn as complete on its own (the lighter fill) |
| Counts, bars, legends: the progress bar and its legend on Project Stats, the chapter table's bars, the cards "Fully closed" and "Lean complete, dependencies open" of the Blueprint Summary, the graph's legend | the replay accepted the build, no node with Lean code is left uncovered **and** no node without `sorry` rests on an axiom outside the standard three (`Replay.siteState`: `accepted`) | grey, in words that fit the state. After an accepted replay that leaves U nodes uncovered or R nodes resting on an axiom: each legend entry "(the kernel replay accepted the build; on this site U nodes with Lean code are not part of the replay, R nodes without sorry rest on the axiom NAME)", a Summary card "Counted as the compiled files report: the kernel replay accepted the build, and on this site …, which a kernel accepts without a proof, so it is not shown as proved.", the page once "The kernel replay accepted the build, and the counts are as the compiled files report: …"; Project Stats lists those nodes. After a stopped replay: "(as the compiled files report, with no verdict of a kernel replay)" and "The counts are as the compiled files report, with no verdict of a kernel replay: REASON." When nothing was replayed: "(as the compiled files report, not replayed by a kernel)" and "The counts are as the compiled files report, not replayed by a kernel: REASON." |
| After a rejected replay | nothing | grey fills, bars and cards; the legend entries say "(this build was rejected by the kernel checker)", a Summary card adds "The kernel checker rejected this build."; the sentence "This build was rejected by the kernel checker: the counts say what the compiled files report, and nothing here counts as checked by a kernel." and the headline are in the error colour |

**No per-node green on a partly rejected project.** One export holds what every node depends on, and
`leanchecker` stops at its first problem: what else it would have rejected is not known. So a rejection stands
against every node. Per-node grey exists only under an accepted replay, for the nodes it does not cover or
that rest on an axiom.

**Every sentence about the replay fits its state.** The site's words come from four kinds of state
(`fork:src/VersoBlueprint/Replay.lean` `SiteState.sentence`, pinned for every combination by
`fork:tests/VersoBlueprintTests/BlueprintReplayWording.lean`): accepted, rejected, no verdict (a replay
started and stopped) and nothing replayed. A site whose replay accepted the build while a node rests on an
axiom outside the standard three (`MATRIX.md` row M5) says that the replay accepted the build and names the
nodes and the axiom; "not replayed by a kernel" is said only when nothing was replayed. The Blueprint
Summary's card "Missing informal statement or proof" counts the nodes with Lean code that lack an informal
statement or, for a theorem-like node, an informal proof, and its description gives both parts ("Nodes with
Lean code: 4 nodes without an informal statement, 5 nodes of the theorem-like ones without an informal proof;
a node without either is counted once."); Project Stats' "Informal statements: 1 of 5 nodes has one." counts
statements over every node, in the same terms (`m1-proved-summary.png`).

**A code block in a file that is never compiled.** A declaration written in a code block of the blueprint's
own text records the module the block was elaborated in (`Data.LiterateDef`). The node is covered only when
the replay checked that declaration in that module; otherwise its mark is `◇` with "not part of the replay: D
is not in the compiled modules that were loaded" (or "… the module of D is not known"), its fill is grey, and
the site's counts are grey with "1 node with Lean code is not part of the replay".

The headline's card and the sentence "Accepted: …" of the replay band are marked by their own standing, so
they stay green on a site whose counts are grey because one node is uncovered or rests on an axiom. The work
queue's "ready" stripe is the graph's blue for "ready", not a success colour.

**A node that rests on an axiom** (a project axiom, or the result of compiled code): the mark `⚠`, a grey
fill, and grey counts for the site with "N nodes with Lean code rest on an axiom outside Lean's standard
three, which a kernel accepts without a proof" (`MATRIX.md` row M5). It is still counted under "Lean complete",
which counts `sorry`-freedom (`OPEN-CHOICES.md`, item 2).

## Counts ("How far along") and the ledger

`fork:src/VersoBlueprint/Commands/Stats.lean` `leanCompleteText`, `informalText`;
`fork:src/VersoBlueprint/Stats/Collect.lean` `leanProgressOf`.

- "N nodes: T theorems, D definitions" (every non-theorem declaration is a definition).
- "Lean complete (no sorry in a node's Lean code or in what that code uses): a of T theorems, b of D
  definitions." **A node resting on a project axiom or on compiled code counts as Lean complete** here (the
  count is of `sorry`-freedom), while its mark is `⚠`, not `✓`. The axioms are listed in the ledger instead.
- "Informal statements: none. Every node shows its Lean code alone." or "Informal statements: K of N nodes
  have one. No tool has checked any of them against the Lean statements." A node counts when its statement
  has a body (`Node.hasStatementBody`); Create from Code leaves a theorem without a docstring with an empty
  statement, never "Statement to be written." (`LeanTests/CheckedWords.lean`).
- The bar's buckets "Lean complete, dependencies too" and "Lean complete, a dependency is not"; the chapter
  table's column "Lean complete" (nodes whose own Lean code has no `sorry`).
- "What the Lean code rests on" (the ledger): rows "a sorry of its own", "sorry through a dependency", "axioms
  beyond Lean's standard three", "the result of compiled code (native_decide)", "Lean names not found",
  "references to no node"; when empty: "No node's Lean code uses sorry, an axiom outside Lean's standard three
  or the result of compiled code, as Lean reports the axioms of this build."
- "Does it build": "3 of 3 Lean files compiled: …" (a compiled file exists; not that it is current), "No Lean
  declaration of a node has a sorry of its own."
- Identity: the site's title is the Lake package's name; then licence, Lean version, package revisions, and
  "This page reports on one build, made with Lean v4.35.0 and the package revisions above. No other toolchain
  or revision was checked."
- "What this page reports, and what it does not": entries "Lean complete", "Green", "Kernel replay, and the
  check mark on a node", "Axioms", "Lean statement proved, in the headline", "This build", "Not checked by any
  tool" (`MATRIX.md`, `m1-proved-meaning.png`).

A blueprint written by Create from Code names the project as its root (`verso.blueprint.projectRoot`), so its
site keeps the project's headline (`LeanTests/CheckedWords.lean`; `MATRIX.md` row M7).

## Numbering

A site generated from code numbers nothing (`fork:src/VersoBlueprint/Informal/Block/Model.lean`
`NumberingMode`): nodes are titled by kind and declaration name ("Theorem OAI.FiniteCongruence.graph_criterion"),
chapters carry no number, and the front page says "Nodes are named by their declarations and carry no numbers:
nothing here is the numbering of a paper." (`fork:src/VersoBlueprint/CodeSite/Build.lean`). A written blueprint
keeps its author's numbers; the headline links to "This site's Theorem 7.2" (or "Its node on this site" on a
site generated from code). A paper's own number appears only where an author supplies it in
`informal-claims.json`. Test: `tests/VersoBlueprintTests/BlueprintMeaning.lean` in the fork.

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

## What a site does not establish

1. Anything by a kernel about constants that no node's declaration and no judged theorem depends on, in the
   project or outside it; and nothing by a kernel at all where the band says "Not replayed".
2. That the export is the loaded modules: the generator writes it with the toolchain's exporter, and nothing
   reads it back against the environment.
3. That the compiled modules are an honest build of the sources shown: they are the project's own build output;
   the replay checks the compiled modules, not that they came from the sources shown.
4. That a build did not interfere: code that a project's build runs with the user's rights can write the
   replay's record, as it can write the site.
5. That the checker is a particular program: the site's `leanchecker` is the project toolchain's, found through
   `LEAN_SYSROOT`, and is not compared with a pin; the page names the program that ran.
6. That a Lean statement says what its informal statement, docstring, claim or attestation says.
7. That the release a site was ported from (another Lean, another Mathlib) checks.
8. Anything about results of a paper that are not formalized: a site shows the theorems it has.
