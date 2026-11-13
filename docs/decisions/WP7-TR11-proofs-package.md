# The proofs package, its gate and its chapter

Context: `docs/PLAN-7.md` TR11; `docs/research/round7/PROVABLE-PROPERTIES.md` §3. Theorems about
IDEiL's own definitions live in a Lake package `proofs/` that requires IDEiL by path; a `qa.sh`
stage builds them and checks their axioms; the manual shows them in a generated chapter.

## Choices

### How the stage finds the theorems

| Option | For | Against |
|---|---|---|
| a root module `IdeilProofs.lean` importing every file, plus a check that none is missing | the usual Lake layout | every tranche edits the root (two tranches at once conflict) |
| **a glob (`globs := #[.submodules `IdeilProofs]`) and a checker that walks the directory** | a tranche only adds files; nothing to forget | the checker reads the file tree as Lake does |

Taken: the glob. The checker (`proofs/ProofsCheck.lean`) imports exactly the modules under
`proofs/IdeilProofs/`, the same set the library builds.

### Where the axiom check runs

| Option | For | Against |
|---|---|---|
| `#print axioms` lines in a Lean file, compared with expected output by a script | no program | every theorem listed twice; a missed line is a theorem unchecked |
| **a Lean program over the built environment (`Lean.collectAxioms`, as `#print axioms`)** | every declaration of every module, auxiliary ones included, with nothing to list | links Lean into one more executable (as `ideil-doc-check` does) |

Taken: the program. It also checks the docstrings (Lean's `linter.missingDocs` exempts theorems)
and writes the chapter, so the chapter and the gate cannot disagree about which theorems exist.
`sorryAx` is refused even if it is put on the allow-list. The self-test runs it on planted faults
in `tests/fixtures/proofs/` (a `sorry`, an axiom, `native_decide`, a missing docstring, a missing
title) and on a clean module, built as a second library of the package that only the self-test
builds.

### How the chapter shows the theorems

| Option | For | Against |
|---|---|---|
| statements pretty-printed into the chapter as text | the manual needs no proofs package | no hovers or links in the statements; a second rendering of signatures beside the API reference's |
| **the manual requires `proofs/` by path and shows each theorem with Verso's `{docstring}` block** | the statement as the API reference shows declarations, with hovers and links; the docstring rendered as Markdown | the docs build also builds the proofs package (small; the app's build is unchanged) |

Taken: the manual requires the package. The chapter is still generated (which theorems, in which
sections, their source lines, the *About* links), by the checker, and compared by the stage. A
hash of the statements and docstrings is written into the chapter, so a docstring edit changes a
file under `manual/` and with it the docs build's fingerprint (`scripts/docs-build.sh` hashes
`manual/**/*.lean`, not `proofs/`).

### What a theorem is "about"

The API pages get a line naming the theorems about their module. A theorem is about the IDEiL
modules of the definitions its statement mentions; types, constructors and structure projections
count only when the statement mentions no definition. Without that rule every undo theorem would
be listed on the buffer's page because its statement mentions `Buffer × Pos`.

### Layout

One module per IDEiL module, at the same path (`IdeilProofs/Core/Undo.lean` for `Ideil.Core.Undo`),
namespace equal to the module name, as the research note proposed: names do not collide across
tranches, and the chapter's sections follow the code's layout.

## Defaults taken, pending the owner's review

1. The allow-list is Lean's three standard axioms with no per-theorem exception: `native_decide` and
   `bv_decide` (which trust compiled code) fail the stage. The research note had suggested allowing
   `Lean.ofReduceBool` for theorems marked as using it; the plan says "the standard three". A
   tranche that wants `bv_decide` (the plan's packed mouse and key words) proves those facts with
   `decide` or by hand, or brings a decision that adds a marked exception to the checker.
2. The chapter is a part of its own, "Proved Properties", after the API Reference.
3. Every public theorem is listed in the chapter, helper lemmas included (`keepWithin_go_length`);
   a helper that should not be listed is made `private`.

## References

`docs/PLAN-7.md` TR11–TR13; `docs/research/round7/PROVABLE-PROPERTIES.md`; `docs/STYLE.md` "Pure
code" and "Proofs"; `proofs/ProofsCheck.lean`; `scripts/proofs-check.sh`.
