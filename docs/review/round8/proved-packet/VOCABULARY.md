# The kinds of check, and on which engine route each one exists

IDEiL's rule for every display is: **a mark says what was looked at, by what, and nothing more**. There are
seven different things that can be established about a Lean declaration or a project, plus one fact that
qualifies all of them (which build). Each has one word in the product, and no display uses the word of a
stronger one. This file defines them. `MARKS.md` and `SITES.md` say where each word appears.

The definitions are the project's own (`docs/decisions/WP8-R8-X5-what-proved-means.md`, the reader's version
in the manual page `manual/Manual/Guide/Marks.lean`, "What IDEiL's Marks Mean and Do Not Mean"). Every row
below was re-read against the code named in it for this packet; where a row could not be confirmed it says
so.

Paths are relative to the repository root unless they start with `fork:` (the owner's fork of
verso-blueprint, the site generator, at the revision IDEiL pins: `d708d33e`, see `generator/lake-manifest.json`)
or `pilean:` (the PILean image library, see `FIGURES.md`).

## 1. Elaborated without errors

- **Claim.** Lean's elaborator processed the declaration (the file) as it is now and reported no error.
- **Established by.** The engine's diagnostics for the current text.
- **Trusts.** The elaborator and every program the file and its imports run while it is elaborated: macros,
  tactics, elaborators, `#eval`, `run_cmd`, the `initialize` blocks of the imported modules.
- **How it can be wrong.** It is not a claim about truth. A declaration with `sorry` elaborates with a
  warning, not an error. A file can turn the kernel off for a declaration (`set_option debug.skipKernelTC
  true`) and can add a declaration without any check (`Lean.addDecl` under that option; the test
  `tests/pty/test_verdict_currency.py` uses exactly this, its constant `FORGED`).
- **Words.** "No errors"; the engine item's word `idle` (`Ideil/UI/EngineBridge/Poll.lean` `idleMark`); on a tab
  and in the gutter a dimmed dash `–`, with "Lean's elaborator reported no errors or warnings for this text; not
  checked by a second checker: WHY" (`Ideil/UI/State/TabCheck.lean` `describe`); never "proved", "checked",
  "accepted" or a tick.

## 2. Accepted by Lean's kernel while it was elaborated (`kernel: cpp`)

- **Claim.** When the declaration was added to the environment, Lean's own kernel (C++, in the elaborating
  process) type-checked it.
- **Established by.** Elaboration with the kernel route `cpp`, the default (`IDEIL_KERNEL`; the label
  `Ideil/UI/EngineBridge/Ops.lean` `initialKernelLabel`). Nothing in IDEiL repeats it.
- **Trusts.** The kernel in the toolchain binary; the process it runs in, which also runs the project's
  metaprograms; the compiled modules (`.olean`) of every import, which are loaded and not checked again;
  the options in force.
- **How it can be wrong.** A kernel bug; the kernel switched off for a declaration (item 1); an imported
  `.olean` that is not the honest build of its source.
- **Important limit of the word.** IDEiL does not know, per declaration, whether the kernel actually saw it:
  "kernel: cpp" names the *route*, not a per-declaration fact. A file that uses `debug.skipKernelTC` for one
  declaration still shows `kernel: cpp`. No mark and no hover words it as a fact (`HISTORY.md` J).
- **Words.** `kernel: cpp`; with `IDEIL_KERNEL=skip` the bar says `kernel: NONE`, and the tab shows `K-` until
  the re-check accepted the saved text, then `✓✓` with a hover that names what was skipped
  (`Ideil/UI/State/TabCheck.lean` `kernelOf`, `none?`).

## 3. Accepted by a second checker

Two routes run inside IDEiL; a third, stronger one is named but not run.

| Route | What is checked | By what | Trusts | Does not cover |
|---|---|---|---|---|
| The lean4lean replay (`IDEIL_KERNEL=lean4lean`, `Ideil/Kernel/Route.lean`) | the constants each command of the open file added, in order | lean4lean (Lean's kernel written in Lean, vendored and ported to 4.35), inside the engine's process | that port; the same process; the imports' compiled modules, from which the replay starts | imported constants |
| The re-check on save (on by default; `IDEIL_CHECKER` = `con-leche`, `leanchecker` or `off`; `Ideil/Kernel/Verify.lean`) | the file's own constants **and their whole dependency closure**, exported from the engine's memory as NDJSON (`exportNdjson`, `LeanExport`) | `con-leche --verified` (default) or `leanchecker --from-export`, binaries of IDEiL's toolchain, in a separate process | the exporter, which runs in the engine's process on the environment the elaborator built; the checker binary | that the exported terms are what the source text means (that is the elaborator's work); declarations of the imports that the file does not use |
| `leanchecker --fresh <module>`, `lake comparator`, `lake check` | a module with all its imports, from the compiled modules or from a sandboxed build | Lean's kernel in a fresh process; with `--paranoid` also lean4lean, nanoda, con-leche, con-ron | those checkers; for the sandboxed commands `bwrap` (Linux only) | **not run by IDEiL**; named in the manual as the stronger check |

- **How it can be wrong.** A bug shared by the kernel and the second checker; an exporter that does not export
  what the environment holds; for the first two routes, anything that controls the engine's process (the
  project's own metaprograms run in that process, item 1). `con-leche` declines (exit 2) a file that uses
  `sorryAx`; a decline is "not re-checked", never a pass and never a failure (`Ideil/UI/EngineReport.lean`
  `CheckRun.declined`, `qualifier?`).
- **The re-check is asked for by a save.** It runs after a save and once after a file opens without errors
  (`manual/Manual/Guide/Lean.lean`, "Declaration Marks"), when the engine is next quiet, on the environment the
  engine holds then (exported from memory, not read from disk); its answer counts only for the operation epoch
  it ran at (`Ideil/UI/EngineBridge/Poll.lean`, `checkAnswer`). An unsaved buffer can never be "accepted by a
  second checker" (`TabCheck.lean` `kernelOf`: `accepted? := if dirty then none …`).
- **Words.** `check: con-leche ✓ N`; on a tab the double tick `✓✓` in the success
  colour; in a declaration's message "accepted by a second checker" (`Ideil/UI/RunMouse.lean`
  `declStatusText`). These are the re-check's alone. **The lean4lean replay does not share them**: it does not
  cover imported constants (the table's last column), so a passed replay reads `kernel: lean4lean replayed N
  (imports as given)`, `K+` or a ring on the tab, a ring beside the declaration, "replayed by lean4lean
  (constants from imported modules taken as given)" in its message, none in the success colour
  (`TabCheck.replayed`, `UIKernelState.replayed`, `StatusBar.lean` `replayWords`;
  `tests/pty/test_verdict_currency.py` `test_replay_of_own_declarations_is_not_the_double_tick`: a theorem
  proved from a forged constant of an import, with the re-check off). Never "verified" alone. One exception kept on purpose: the feature is still called "the
  verified re-check" in the manual and in the tab's hover lines (`OPEN-CHOICES.md` item 9).

## 4. Free of `sorry`

- **Claim.** `sorryAx` is not among the axioms the declaration depends on, directly or through anything it
  uses.
- **Established by.** In the editor, the axioms the engine reports per declaration (Lean's `collectAxioms`,
  what `#print axioms` prints) together with the "declaration uses 'sorry'" warning
  (`Ideil/Engine/Embedded/Status.lean` `classify`). The Sorry Tracker is a separate text search of the
  project's `.lean` files, not an axiom check (`Ideil/UI/Panel.lean`, its empty text "No sorry in the
  project's .lean files"). On a generated site, the fork's inspection of the declaration's dependency closure
  (`fork:src/VersoBlueprint/SorryAnalysis.lean` `inspectSorryDependencies`), which certifies absence only
  when it could read every body it reached and otherwise marks the node "needs a look".
- **Trusts.** The environment as loaded from the compiled modules of the imports, as item 2 does.
- **How it can be wrong.** As item 2. Free of `sorry` says nothing about other axioms (item 5) and nothing
  about a declaration added with the kernel off (item 1): a forged constant made with `Lean.addDecl` is a
  theorem, not an axiom, so it adds nothing to the list.
- **Words.** "no sorry"; on a site "Lean complete" (theorems and definitions alike); never "proved" for a
  definition.

## 5. Which axioms

- **Claim.** The list of axioms the declaration depends on.
- **Classes** (Lean 4.35 and 4.36, read from the axiom's name):
  - *standard*: `propext`, `Classical.choice`, `Quot.sound`;
  - *sorry*: `sorryAx`;
  - *the result of compiled code*: an axiom named `<declaration>._native.<tactic>.ax_<n>`, which
    `native_decide` (`decide +native`) and `bv_decide` add after compiling and running a computation; the
    proof then trusts Lean's compiler, its interpreter and every `@[implemented_by]` and `@[extern]` the
    computation reaches. (Lean 4.34 and earlier used `Lean.ofReduceBool` and `Lean.trustCompiler`; a project on
    such a toolchain shows them as *other*, which still flags them.)
  - *other*: any other axiom, for example one the project declares.
- **How it can be wrong.** As item 4. The class is read from the name, so a project axiom named with a
  `_native` component is shown as compiled code: a mislabel that still flags it.
- **Words.** The axioms by name, with "the standard three", "sorry", "the result of compiled code
  (native_decide)", "an axiom outside Lean's standard three".

## 6. Same Lean statement as a Comparator challenge ("Lean statement proved")

A Comparator challenge is a pair of modules: a *challenge* that states theorems with `sorry` (and the
definitions they need), and a *solution* that states the same theorems and proves them. Three things in
this area have different strength:

| Who | What it compares | What it does not do | Words |
|---|---|---|---|
| `lake comparator` (not run by IDEiL; needs Linux) | builds both from source in a `bwrap` sandbox, exports both, compares the exports, checks the solution's axioms against `permitted_axioms`, replays the solution in Lean's kernel (with `--paranoid` in four more checkers) | — | — |
| The site's headline (`fork:src/VersoBlueprint/Stats/Comparator.lean` `Headline.compute`, `firstDifference`, `axiomsNotAllowed`; `ReplayRequest.run`; `fork:src/VersoBlueprint/Stats/RunReplay.lean` `prepareExport`, `checkExport`) | the same comparison of terms (same kind, universe parameters and type for the judged theorem; every declaration of the challenge module that this type reaches identical in the solution, a definition hole by type only), no `sorryAx`, no axiom outside `permitted_axioms` (Lean's standard three when no list is given); **and a kernel replay**: the judged theorem is exported from the loaded modules with every constant it depends on (project, dependencies, Lean's own library) and the toolchain's `leanchecker --from-export` checks the export from an empty environment; the comparison and the axioms are taken from the same loaded modules | builds nothing from source; does not check constants the judged theorem does not depend on; reads the challenge from its compiled module and the solution from the modules loaded for the replay, so the comparison is of the `.olean` files the project's own build wrote, and the export that is checked is written from those same loaded modules by the generator | "Lean statement proved" (only with an accepted replay that covers the theorem), "Proof rejected by the kernel checker", "Same Lean statement as the challenge; no sorry; permitted axioms: as the compiled files report, not replayed by a kernel", "Same Lean statement as the challenge; the proof uses sorry", "…; the proof rests on an axiom outside …", "Lean statement differs from the challenge: …", and the band "Kernel replay" |
| The editor's Comparator audit (`Ideil/UI/Diff.lean` `compare`) | the declarations of two open files matched by name, with equal **printed** types, no `sorry` and no axiom outside the standard three | compares no term and no definition body; two different terms can print alike | "✓ Printed statements match: …" (a drafting aid) |

- **Trust.** For the headline: everything of items 2, 4 and 5, plus the compiled challenge being the build of
  the challenge's current source. The headline checks that last point only weakly: `Comparator.lean`
  `matchesSource` compares the text at each theorem's *name* range with the name, so an edit inside a
  statement that moves no name is not detected there (the code comment says so; the editor regenerates the
  site after a save of the challenge, `docs/qa/round8/passes/PASS-X2-EXAMPLE.md` §4 item 1).
- **A forged proof.** A solution whose proof rests on a constant added with the kernel off has no `sorry` and no
  extra axiom, so the comparison's conditions are met. The kernel replay rejects its module, and the headline
  says "Proof rejected by the kernel checker" with the checker's message (`MATRIX.md` row M10). Where no replay
  gives a verdict (no checker, the time limit, a site built without one) the headline does not say "proved"
  (row M11).

## 7. The Lean statement says what the informal statement says

- **Claim.** The Lean statement is the theorem of the paper, the docstring or the blueprint's prose.
- **Established by.** Nothing in IDEiL, the fork, Lean or `lake comparator`. A person establishes it by
  reading both.
- **Words.** Informal text is always shown with its source ("Informal statement from the blueprint", "… from
  the docstring", "Docstring in the challenge", "Author's claim") and the sentence "No tool has checked that
  this text says the same as the Lean statement." (`fork:src/VersoBlueprint/Meaning.lean` `uncheckedNote`).
  A person's comparison is shown as "Attested by NAME, DATE: NOTE" followed by "An attestation is a person's
  statement, not a check." (`fork:src/VersoBlueprint/ClaimView.lean`). No mark, colour or count is derived
  from informal text or from an attestation.

## Which build

Every report above is about one build: one Lean toolchain and one set of dependency revisions. A site made
from a port (another Lean version, another Mathlib) reports on the port. The Project Stats page says so:
"This page reports on one build, made with Lean v4.35.0 and the package revisions above. No other toolchain
or revision was checked." (`fork:src/VersoBlueprint/Commands/Stats.lean`, line 228 at the pin).

## The engine routes

Which of the checks above exist depends on how a file is checked. IDEiL picks the route from the project's
`lean-toolchain` (`Ideil/Project/Engines.lean` `routeOf`): IDEiL's own toolchain (Lean 4.35.0, or none named)
uses IDEiL's engines; any other installed toolchain uses that toolchain's Lean server.

| Route | When | No errors (1) | Kernel inline (2) | Second checker (3) | Declaration marks in the gutter | Imports watched | Strongest tab mark |
|---|---|---|---|---|---|---|---|
| Supervised engine, shared-runtime worker (`ideil-engine-rt`; the default) | project on 4.35.0, the toolchain's runtime libraries match the ones IDEiL was built with (`Ideil/Engine/SharedRuntime.lean` `verify`) | yes | `cpp` (or `skip`) | re-check on save; lean4lean replay if chosen | yes | yes: the worker lists the `.olean` files it imported (`Engine.inputs`) | `✓✓` |
| Supervised engine, built-in worker (`ideil-engine` as the worker process) | the same, when the runtime libraries differ (an automatic fallback, with a message) or `IDEIL_WORKER_RUNTIME=builtin` | yes | as above | as above | yes | yes | `✓✓` |
| Embedded engine (Lean inside IDEiL's own process; `IDEIL_ENGINE=embedded`) | on request; refuses a project with precompiled libraries or plugins | yes | as above | as above | yes | yes (`Ideil/Engine/Embedded.lean` `inputs`) | `✓✓` |
| External engine, plain `lean --server` | project on another installed toolchain (for example 4.34.1) | yes | the project toolchain's own kernel, inline (`KernelRun.inline`) | none: `check: n/a (v4.34.1)` (`Ideil/Engine/External/Limits.lean` `checkLabel`; `CheckRun.unavailable`) | no (the manual: "The declaration marks, the kernel check, the lean4lean replay … need IDEiL's own engines") | **no** (`InputsState.untracked`): its files are checked again only when a build IDEiL started ends | the dash `–` |
| External engine, lean-beam (`lean --server` with Beam's plugin) | project on Lean 4.36.0 or later whose toolchain carries the plugin (`Ideil/Engine/Beam.lean` `beamFrom`) | yes | as the plain server | none | no | no | the dash `–` |
| External engine on IDEiL's own `lean` (route `missing`) | the project names a toolchain that is not installed | yes, **with IDEiL's 4.35 Lean, not the one the project names**, and a warning | inline | none | no | no | the dash `–` |

Not confirmed for this packet by running: the lean-beam row (no 4.36 project was opened here) and the
`missing` route's tab mark; both rows are read from the code named.
