# WP8-R8-X5: what "proved" means, and what each mark is allowed to say

Status: accepted (round 8, batch R8-X5). Evidence and the inventory of every string:
`docs/decisions/WP8-R8-X5-wording-inventory.md`, `docs/status/R8-X5.md`. The reader's version is the manual page
"What IDEiL's Marks Mean and Do Not Mean" (`manual/Manual/Guide/Marks.lean`).

## The rule

A display says what was looked at, by what, and nothing more. Seven different things can be established about a
Lean declaration or a project; the product and its generated sites have one word for each and never use the word
of a stronger one. The seventh is established by no tool, and every place that shows informal text beside a Lean
statement says so.

## The vocabulary

Each row: the claim, what establishes it here, what that trusts, and how it can be wrong. The facts about Lean are
read from the sources of the installed toolchains (4.34.1, 4.35.0, 4.36.0-rc2) and from the code of IDEiL and the
verso-blueprint fork, not from memory.

### 1. Elaborated without errors ("no errors")

- **Claim.** Lean's elaborator processed the declaration and reported no error.
- **Established by.** The engine's diagnostics for the current text of the file.
- **Trusts.** The elaborator, and every program the file and its imports run during elaboration (macros,
  tactics, elaborators, `initialize` blocks).
- **How it can be wrong.** It is not a statement about truth at all: a declaration with `sorry` elaborates with a
  warning, not an error. A file can switch the kernel off (`set_option debug.skipKernelTC true`,
  `Lean.addDecl` then adds without checking).
- **Words.** "no errors"; the engine item's word `idle` (the engine states it finished the text it holds, with its
  imports confirmed); on a tab a dimmed dash `–` (no errors or warnings reported, no second checker; not a tick).
  Never "proved" or "checked".

### 2. Accepted by Lean's kernel at elaboration ("kernel: cpp")

- **Claim.** When the declaration was added to the environment, Lean's own kernel (C++, in the elaborating
  process) type-checked it.
- **Established by.** Elaboration with the kernel route `cpp`, the default; nothing in IDEiL runs a second time.
- **Trusts.** The kernel's implementation in the toolchain binary; the process it runs in, which also runs the
  project's metaprograms; the compiled modules (`.olean`) of every import, which are loaded, not re-checked; the
  options in force (item 1).
- **How it can be wrong.** A kernel bug; the kernel switched off for a declaration; an imported compiled module
  that does not come from an honest build of its source.
- **Words.** "kernel: cpp", which names the route and is never a verdict on a declaration: IDEiL does not know
  which declarations the kernel saw, so no mark and no hover says "accepted by Lean's kernel". With
  `--kernel skip` the bar says "kernel: NONE"; a saved file the re-check accepted still gets `✓✓` (the mark
  follows what was checked), and until then the tab says "not checked by any kernel".

### 3. Replayed by a second checker ("re-checked")

Three routes exist; they differ in what is replayed and by what.

| Route | What is replayed | By what | Trusts | Does not cover |
|---|---|---|---|---|
| Kernel route `lean4lean` (`Ideil.Kernel.Route`) | the constants each command of the open file added, in order | lean4lean (Lean's kernel written in Lean; vendored, ported to 4.35), inside the engine's process | that port; the same process; the imports' compiled modules, from which the replay starts | imported constants |
| Verified re-check on save (`Ideil.Kernel.Verify`) | the file's own constants **with their dependency closure**, exported from the engine's memory as NDJSON (`LeanExport`) | `con-leche --verified` (default) or `leanchecker --from-export`, the toolchain's binaries, in a separate process | the exporter, which runs in the engine's process on the environment the elaborator built; the checker binary in the toolchain's `bin` | that the exported terms are what the source text means (the elaborator's work); declarations of the file's imports that the file does not use |
| `leanchecker --fresh <module>` and `lake comparator` / `lake check` | a module with all its imports, from the compiled modules or from a sandboxed build | Lean's kernel in a fresh process; with `--paranoid` also `lean4lean`, `nanoda`, `con-leche`, `con-ron` | those checkers; for the sandboxed commands `bwrap` (Linux only) | not run by IDEiL: named in the manual as the stronger check |

- **How it can be wrong.** A bug shared by the kernel and the second checker; an exporter that does not export
  what the environment holds; for the first two routes, anything that controls the engine's process.
  `con-leche` declines (exit 2) to decide a file that uses `sorryAx`; a decline is "not re-checked", never a
  failure of the proof and never a pass.
- **Words.** "re-checked by con-leche" (or the checker's name), "accepted by a second checker" for a declaration's
  mark and for a tab's `✓✓` in the success colour (the saved text re-checked or replayed), "kernel: lean4lean ✓ N". Never "verified" alone: the word does not say by what.

### 4. Free of `sorry`

- **Claim.** `sorryAx` is not among the axioms the declaration depends on, directly or through anything it uses.
- **Established by.** In the editor, `Lean.collectAxioms` (what `#print axioms` prints). On a generated site, the
  fork's inspection of the declaration's dependency closure (`Informal.Data.inspectSorryDependencies`), which
  certifies absence only when it could read every body it reached, else says "unverified".
- **Trusts.** The environment as loaded from compiled modules. Since Lean 4.35 `collectAxioms` answers for an
  imported declaration from a table its module stores when it is compiled, so it trusts those modules as item 2
  does.
- **How it can be wrong.** As item 2. Free of `sorry` says nothing about other axioms (item 5).
- **Words.** "no sorry", "Lean complete" on a site (theorems and definitions alike). Never "proved" for a
  definition.

### 5. Depending on which axioms

- **Claim.** The list of axioms the declaration depends on.
- **Classes (Lean 4.35 and 4.36).**
  - *Standard*: `propext`, `Classical.choice`, `Quot.sound`.
  - *sorry*: `sorryAx`.
  - *The result of compiled code*: an axiom named `<declaration>._native.<tactic>.ax_<n>`, stating `e = true`,
    which `Lean.Meta.nativeEqTrue` adds for each use of `native_decide` (`decide +native`) and `bv_decide` after
    compiling and running `e`. The proof then trusts the compiler, the interpreter and every `@[implemented_by]`
    and `@[extern]` the computation reaches. `Lean.ofReduceBool`, `Lean.ofReduceNat`, `Lean.reduceBool` and
    `Lean.trustCompiler`, which carried this trust through 4.34 (deprecated there since 2026-02-01), are not in
    4.35.0 or 4.36.0-rc2; a project on an older toolchain shows them as *other*, which still flags them.
  - *Other*: any other axiom, for example one the project declares.
- **Established by / trusts / wrong.** As item 4. The class of an axiom is read from its name: a project axiom
  named with a `_native` component is shown as compiled code, a mislabel that still flags it.
- **Words.** The axioms by name, with "the standard three", "sorry", "the result of compiled code
  (native_decide)", "an axiom outside Lean's standard three".

### 6. The Comparator relation ("Lean statement proved")

- **Claim.** For each theorem a challenge names: the solution declares it with the same kind, universe
  parameters and type, every declaration of the challenge module that this type reaches is the identical term in
  the solution (a definition hole only by type), the solution's proof does not depend on `sorry`, and it depends
  on no axiom outside the challenge's `permitted_axioms`.
- **Established by `lake comparator`.** It builds challenge and solution from their sources inside a `bwrap`
  sandbox, exports both, compares the exports, checks the axioms in the solution's export, and replays the
  solution through Lean's kernel (with `--paranoid` through four more checkers). It needs Linux.
- **Established by IDEiL's headline** (the fork's `Informal.Stats.Headline.compute`, `Informal.Stats.replayBuild`):
  the same comparison of terms and the same axiom rule, made by the site's generator on **the compiled modules of
  the build the site is generated from** (the challenge read from its `.olean` without importing it, the solution
  from the generator's environment, the axioms from `collectAxioms`), **and a kernel replay**: the toolchain's
  `leanchecker` checks every constant of the project's own compiled modules again in Lean's kernel, in a process
  of its own, while the site is generated. It does **not** build anything in a sandbox and does **not** replay
  the modules outside the project (Lean's library, Mathlib, other dependencies). Without `comparator.json` (the
  `Comparator/Challenge.lean` layout) it judges every theorem of the challenge and takes Lean's standard three as
  the permitted axioms. `WP8-FX-V2-replay-and-marks.md` has the replay.
- **Established by the editor's Comparator view** (`Ideil.UI.Diff.compare`): the declarations of two open files
  matched by name, with equal **printed** types, no `sorry` and no axiom outside the standard three. Printed
  text can be equal for different terms, so this is weaker again: a drafting aid.
- **Words.** Headline: "Lean statement proved" (same statement, no `sorry`, no axiom the verdict does not
  allow, **and** the kernel replay accepted the modules the solution rests on), "Proof rejected by the kernel
  checker" (the replay rejected the build), "Same Lean statement as the challenge; no sorry; permitted axioms: as
  the compiled files report, not replayed by a kernel" (no verdict of a replay), "Same Lean statement as the
  challenge; the proof uses sorry", "…; the proof rests on an axiom …", "Lean statement differs from the
  challenge: …"; under the cards "Compared by this site's generator from the compiled modules of this build,
  which it does not rebuild in a sandbox as lake comparator does. The comparison runs no kernel: a verdict says
  "proved" only when a kernel replay of the solution's modules accepted them."; and the band "Kernel replay".
  Editor view: "Printed statements match".

### 7. That the Lean statement says what the informal statement says

- **Claim.** The Lean statement is the theorem of the paper, the docstring, or the blueprint's prose.
- **Established by.** Nothing in IDEiL, the fork, Lean or `lake comparator`. A person establishes it by reading
  both.
- **Words.** Informal text is always shown with its source ("Informal statement from the blueprint", "… from
  the docstring", "Docstring in the challenge", "Author's claim") and the sentence "No tool has checked that
  this text says the same as the Lean statement." A person's comparison is shown as "Attested by NAME, DATE",
  with "An attestation is a person's statement, not a check." No mark, colour or count is derived from informal
  text or from an attestation.

## One more: which build

Every report above is about one build: one toolchain and one set of dependency revisions. A site generated from a
port (another Lean version, another Mathlib) reports on the port. The Project Stats page says so under the
project's name: "This page reports on one build, made with Lean v4.35.0 and the package revisions above. No other
toolchain or revision was checked."

## The cases settled

1. **R8-X2-02, the site's numbers read as the paper's.** A site generated from code no longer numbers anything:
   nodes are titled by kind and declaration name ("Theorem OAI.FiniteCongruence.graph_criterion"), module
   chapters carry no number, and the front page says "Nodes are named by their declarations and carry no numbers:
   nothing here is the numbering of a paper." (fork: `NumberingMode.none`). A written blueprint keeps its
   numbers, which are its author's; the headline links to "This site's Theorem 6.1". The paper's own number is
   data the author supplies (Part 2). Alternative rejected: keep the numbers with a prefix ("node 2.28"); a
   prefixed number is still quoted as a number.
2. **R8-X2-03, the challenge's docstring under "Proved".** The card's order is now: the verdict, worded about the
   Lean statement; the Lean statement with the caption "Lean statement, from the challenge"; the axioms; then the
   docstring under "Docstring in the challenge (not checked against the Lean statement)"; then the author's
   claim.
3. **R8-X2-04, the counts.** Three sentences replace "N nodes · P% fully proved":
   - "51 nodes: 32 theorems, 19 definitions" (kind groups; every non-theorem declaration is a definition);
   - "Lean complete (no sorry in a node's Lean code or in what that code uses): 32 of 32 theorems, 19 of 19
     definitions." It excludes: axioms (listed in the ledger), informal statements, any second checker;
   - "Informal statements: none. Every node shows its Lean code alone." or "Informal statements: 20 of 52 nodes
     have one. No tool has checked any of them against the Lean statements." A node counts when its statement
     has a body; a blueprint made by Create from Code leaves a theorem without a docstring empty (it wrote
     "Statement to be written.", which counted as a statement).
   The buckets of the bar are "Lean complete, dependencies too" and "Lean complete, a dependency is not" (the
   dependencies are the site's graph), and a node's axis text says "Lean statement: no sorry; Lean proof: no
   sorry" ("Lean body" for a definition) where it said "Statement: completed; Proof: completed".
4. **A computation changed: axioms and "proved".** The headline called a theorem "Proved" when the statement
   matched and there was no `sorry`, whatever axioms the proof used; a project axiom gave a green badge with a
   side note. "Lean statement proved" now also requires that every axiom is permitted (the challenge's list, or
   the standard three when it has none); otherwise the verdict names the axiom. In the same way a node whose
   Lean code has no `sorry` but rests on an extra axiom or on compiled code no longer gets the check mark: it
   gets the warning mark with "Lean proof without sorry, resting on an axiom outside Lean's standard three
   (Name)".
5. **R8-X2-05, Create from Code and the headline.** The created blueprint is a Lake package of its own in
   `blueprint/`, and its site reported on that folder: no licence, three declarations, "No headline result".
   The fork gained the option `verso.blueprint.projectRoot`; the `lakefile.toml` IDEiL writes sets it to
   `..` as a weak option (a project whose own VersoBlueprint is older ignores it and builds as before), so the new site's Project Stats page reports on the project (README, licence, sources, the Comparator
   challenge with its statement and docstring), and the blueprint folder's own files are left out of the
   project's counts. Where the challenge's compiled module is missing the page says "Not compared" with the
   reason, never "No headline result". Alternative rejected: copying `comparator.json` into the new folder
   (the challenge's source stays outside it, so the card had no statement).
6. **R8-X2-06, the check label of a file with `sorry`.** "check: not run: the file uses sorry" replaces the
   checker's own "declined: not implemented yet: use of the sorryAx axiom".
7. **R8-X2-07, the title "Readme".** A README heading that names no project (Readme, Introduction, Overview, …)
   is not a title; the site falls back to the Lake package's name.
8. **A port.** Item "One more" above; nothing on a site names the upstream release as checked.

## Part 2: the informal claim beside the Lean statement

- **Sources, each named where the text is shown**: the blueprint (a written statement), the project's TeX
  blueprint, a blueprint attribute's docstring, a docstring, and **author-supplied** claims.
- **Author-supplied claims** live in `informal-claims.json` at the project root: the source (title, authors,
  version, address) and, per Lean declaration, the result's own number in the source ("Theorem 2.2"), its
  informal statement and attestations (who, when, a note). Chosen over fields in `comparator.json`: that file
  configures a judgement a tool makes and is written for `lake comparator`; nothing in a claim is judged, and a
  claim in the judge's file would read as judged. Chosen over a blueprint option: a project without a blueprint
  needs it most.
- **Shown** on the headline card, in the node view of the declaration's node, and in a band "Author's claims"
  for declarations the headline does not judge; always under the caption "Author's claim", with the unchecked
  sentence and the attestations. All of it is rendered as escaped text; an address becomes a link only when it
  is a web address.
- **Chapter cards** carry one quiet line under an informal statement that has Lean code beside it: "Informal
  statement from the blueprint · not checked against the Lean statement".

## Defaults taken, pending the owner's review

1. "Lean complete" is the site's word for "no sorry in the node's Lean code or in what it uses". An expert may
   prefer "sorry-free"; "complete" was kept because the bar's other states are about completeness.
2. "Lean statement proved" is said only after an accepted kernel replay of the solution's modules; without one
   the headline uses the stricter wording (`WP8-FX-V2-replay-and-marks.md`).
3. A site generated from code has no numbers at all, also no chapter numbers.
4. Without `comparator.json` the permitted axioms are the standard three (before: any axiom).
5. An extra axiom or compiled code takes the check mark away from a node (warning mark instead).
6. The claims file is named `informal-claims.json`; an attestation is free text and is not signed.
7. The line under chapter-card statements is shown on every card that has both columns.
8. The editor's Comparator view says "Printed statements match", not "Solution matches".
