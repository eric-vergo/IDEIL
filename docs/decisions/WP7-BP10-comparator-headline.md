# WP7-BP10: the stats headline from the project's Comparator challenge

The owner decided (2026-11-12) that the Project Stats page's headline card is driven by the
project's Comparator challenge, and that a project without one gets no card and a one-line hint.
This package computes the headline in the verso-blueprint fork (branch
`feat/comparator-headline`): `Stats/Comparator.lean` (configuration, reading the compiled
challenge, comparison, capture), the `Headline` types in `Stats/Data.lean`, the schema
(`doc/schemas/project-stats.schema.json`, version 2), `VbpComparator.lean` (vbp builds the
challenge), the MANUAL section "The headline: a Comparator challenge". BP13 draws the card.

## Choices

1. **The convention is `lake comparator`'s.** `comparator.json` at the project root names the
   modules (`challenge_module`, `solution_module`), the theorems (`theorem_names`), definition
   holes (`definition_names`) and `permitted_axioms`, with the fields `lake comparator` requires.
   Without the file the modules are `Comparator.Challenge` and `Comparator.Solution` (the Rokicki
   layout), detected by the challenge's source file in a source directory; every theorem the
   challenge states is judged and no axiom list is stated. Alternative: Lean options naming the
   modules (rejected: a second configuration beside the one the tool already reads).
2. **How "the same statement" is decided without both modules in one environment.** The solution
   comes from the environment the site is generated from (the Blueprint must import it, as
   Rokicki's `MainTheorem` chapter does). The challenge is read from its compiled module
   (`.olean`, and with the module system `.olean.server` and `.olean.private`) with
   `readModuleDataParts`, without importing anything. The rule is `lake comparator`'s
   (`Lake/Check/Compare.lean`): same kind, universe parameters and type for the judged theorem;
   every declaration of the challenge module its type reaches, directly or through other such
   declarations, must be the identical `ConstantInfo` in the solution (type and value, as terms);
   a judged theorem or a definition hole only needs the same type (a hole also the same safety).
   Constants from imports are not compared term by term: the challenge's direct imports must be
   modules of the site's environment, so both sides have them from the same compiled modules; the
   solution's declaration must come from the solution module or its imports. The first
   declaration found to differ is reported with a few words ("the statement differs", "the
   definition differs", "not in the solution", "a different kind of declaration").
   Alternatives: run `lake comparator` itself (rejected: it needs `bwrap`, absent on macOS, or
   `--inadvisably-no-sandbox`, runs nested Lake builds and exports inside a site build, and stops
   at the first failure without per-theorem detail); import the challenge in a second environment
   (rejected: it re-reads every import, Mathlib included, into memory); compare the source text
   (rejected: equal text can mean different things, the definition fixture shows it).
3. **Which compiled challenge is trusted.** Freshness is Lake's: `vbp build` builds the
   challenge module through Lake before running the generator (and a resident session whenever
   it goes through Lake), since nothing imports it and building the generator does not build it.
   A challenge that fails to build is reported and the site is still generated. The generator
   itself only checks that the compiled module matches the source as far as its declaration
   ranges tell (the text at each theorem's name range spells its name), else
   `challengeOutOfDate`. Alternatives: compare modification times (rejected: a checkout or a
   stash touches files without changing them, Lake then rightly does not rebuild, and the
   headline would stay "out of date" for good); recompute Lake's content hash from its trace file
   (rejected: Lake internals, and the core library does not depend on Lake).
4. **What is reported when no comparison can be made** (`Headline.unavailable` and a detail):
   `configInvalid`, `challengeNotBuilt`, `challengeOutOfDate`, `challengeUnreadable`,
   `solutionNotImported`, `importsNotAvailable`. Where the challenge could be read, its theorems
   are still listed (name, docstring, statement) with `solution: notCompared`.
5. **Statement and docstring as written** come from the challenge source, located by the
   declaration ranges stored in the compiled module: the docstring is the `/-- … -/` at the start
   of the declaration's range, without delimiters and common indentation; the statement runs from
   the keyword before the name to the end of the signature (the first `:=`, `where` or line-initial
   `|` outside brackets, comments and strings, not counting the `:=` of a `let` or `have`).
6. **Sorry and axioms** come from BP8's memoised `declarationAxioms` on the solution's declaration
   (`sorryAx` anywhere means not sorry-free), sorted by BP8's classes. **Proved** = the same
   statement and sorry-free. **Node**: the Blueprint node whose external references or inline Lean
   declarations include the theorem (the first by label).
7. **Data**: `ProjectStats.headline : Option Headline` (was a reserved `Option Json`) and
   `hasComparatorChallenge : Bool`, schema version 2. Theorems in source order; `definitions`
   lists the challenge's other authored declarations with the same comparison.

## Defaults taken, pending the owner's review

- A project without `comparator.json` but with `Comparator/Challenge.lean` judges every theorem
  of the challenge (helper lemmas in a challenge would be judged too); `lake comparator` itself
  requires `theorem_names`.
- No axiom list without `comparator.json`: `axiomsPermitted` is null and the page shows the
  axioms with their classes (BP13 decides the wording, e.g. "on the three standard axioms").
- The headline is a summary for readers, not a verdict; the MANUAL says that `lake comparator`
  remains the authority.
- `vbp build` hides the challenge build's warnings (its `sorry`s are expected) and shows errors.
