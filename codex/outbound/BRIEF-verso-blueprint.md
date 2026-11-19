# Review brief: a fork of verso-blueprint (the fork's own additions)

**For the operator:** review output stays private until the repository is public.

Repository: `https://github.com/eric-vergo/verso-blueprint`, branch `v4.35.0`, commit
`9fa92b2bf1d3bf2071963157e077b011666c435d`. It is a fork of `https://github.com/leanprover/verso-blueprint`
and tracks upstream's branch `v4.35.0`. **Review only what the fork adds over upstream**; upstream's
own code is out of scope except where an addition depends on it. Paths are relative to the repository
root. Run the tests, try to break the claims rather than read them, and be blunt.

## 1. Seeing the fork's additions

```sh
git clone --branch v4.35.0 https://github.com/eric-vergo/verso-blueprint && cd verso-blueprint
git checkout 9fa92b2bf1d3bf2071963157e077b011666c435d
git remote add upstream https://github.com/leanprover/verso-blueprint
git fetch upstream v4.35.0
base=$(git merge-base HEAD upstream/v4.35.0)     # 4943d3335ffa at the time of writing
git log --oneline "$base"..HEAD                  # the fork's commits
git diff --stat "$base" HEAD                     # about 185 files
git diff "$base" HEAD -- doc/MANUAL.md README.md # the fork's documentation of its additions
```

If upstream has moved and the merge base differs, use `4943d3335ffa9221a39949e60836a8ad5dc2a456` as
the base. The additions are mainly: a kernel replay behind "proved" (`src/VersoBlueprint/Replay.lean`,
`ReplayView.lean`, `Stats/RunReplay.lean`, `tests/KernelReplayWorkerMain.lean`); a Comparator headline
and a Project Stats page (`Stats/`, `VbpComparator.lean`, `Commands/Stats.lean`); colour that follows
the replay (`StatusColors.lean`); sites generated from compiled code (`CodeSite/`); author's claims
(`ClaimView.lean`, `Stats/Claims.lean`, `Meaning.lean`); axioms per declaration (`Axioms.lean`, changes
to `SorryAnalysis.lean` and `ProvedStatus.lean`); the dependency graph laid out and drawn at build time
with the PILean library (`GraphLayout.lean`); math typeset at build time with LeAnTeX
(`StaticMath.lean`, changes to `Math.lean`); a node view, a sidebar, a work-queue page, side-by-side
runs, resident builds, reproducible output.

## 2. What the fork claims

From `doc/MANUAL.md`, "Kernel replay": "a site says 'proved', and draws the check mark, only after a
kernel replay of what the declaration concerned depends on"; "Nothing is left out because of where it
is. Constants that no such declaration depends on are not checked."; "The checker reads the export, not
the compiled modules, so what it checks is what was loaded."; "A replay that is stopped at a limit is
reported with the limit, never as accepted."; the record of accepted exports "is never read from the
project's own folders".

From "What each state says": "Every sentence a site prints about the replay is true of the state it is
printed in; `tests/VersoBlueprintTests/BlueprintReplayWording.lean` renders each combination and pins
its words." From "Colour follows the replay": "a success colour is drawn only where a kernel replay
accepted the Lean code concerned"; "After a rejected replay nothing on the site is green".

From "Drawings made at build time": every graph view is drawn "in Lean ... as inert SVG: no script, link
or event handler"; "The drawing of a view is deterministic: the same graph gives the same bytes."
From `README.md`: formulas "are typeset by LeAnTeX's KaTeX-compatible layout and written into the page
as inline SVG, so they need no script. A formula LeAnTeX does not accept is rendered by KaTeX in the
browser as before." From "Author's claims": "No status, count or colour depends on it."

## 3. Building and running the tests

Upstream's documented commands (`doc/MAINTAINER_GUIDE.md`; Lean toolchain from `lean-toolchain`):

```sh
lake build
scripts/lean-low-priority lake test
scripts/lean-low-priority lake build VersoBlueprint vbp
./scripts/run-lean-tests.sh
./scripts/generate-test-blueprints.sh preview_runtime_showcase
./scripts/validate-test-blueprints.sh --skip-generate
uv run --project tests/browser --extra test python -m pytest tests/browser -q --browser chromium
./scripts/validate-branch.sh     # everything
```

Notes. The first build clones the pinned dependencies (`lake-manifest.json`: Verso, a SubVerso fork,
LeAnTeX at `9badbe4`, PILean at `03a97d8`, and others). The browser suite and the test-blueprint scripts
may run `lake update` in fixture projects and fetch packages; ask the operator before running them if
the network is restricted. Two shell tests need GNU coreutils and bash 4 or later first on `PATH`.
Expected: `lake test` and `run-lean-tests.sh` pass. The tests most relevant here:
`tests/VersoBlueprintTests/BlueprintReplayWording.lean`, `BlueprintKernelReplay.lean`,
`BlueprintComparator.lean`, `BlueprintStats.lean`, `BlueprintStatsPage.lean`,
`BlueprintGraph/StatusColors.lean`, `BlueprintGraph/Layout.lean`, `BlueprintStaticMath.lean`,
`BlueprintCodeSite.lean`, `BlueprintMeaning.lean`, `BlueprintAxioms.lean`, with fixtures in
`tests/VersoBlueprintTests/ComparatorFixtures/`, `ReplayFixtures/`, `tests/browser/replay_site_fixture/`
and `tests/browser/code_site_fixture/`.

## 4. Where to start

| File | Why |
|---|---|
| `doc/MANUAL.md` "Project statistics", "Kernel replay", "Colour follows the replay", "What each state says" | the claims and every sentence a site prints |
| `src/VersoBlueprint/Stats/RunReplay.lean` | the worker, the export, `leanchecker --from-export`, limits, `restingAxioms` |
| `src/VersoBlueprint/Replay.lean`, `ReplayView.lean` | the record of accepted exports, the page's words |
| `src/VersoBlueprint/Stats/Comparator.lean`, `VbpComparator.lean` | the headline's comparison, `matchesSource` |
| `src/VersoBlueprint/SorryAnalysis.lean`, `Axioms.lean`, `ProvedStatus.lean` | `sorry` and axiom detection, `inspectSorryDependencies` |
| `src/VersoBlueprint/StatusColors.lean`, `Commands/graph.css`, `Commands/stats.css`, `Commands/summary.css` | green only under `bp_replay_accepted` |
| `src/VersoBlueprint/ClaimView.lean`, `Stats/Claims.lean`, `Meaning.lean` | `informal-claims.json` rendered |
| `src/VersoBlueprint/CodeSite/` with `doc/schemas/code-site.schema.json` | sites from compiled code |
| `src/VersoBlueprint/GraphLayout.lean`, `Commands/Graph.lean` | build-time drawing and its limits |
| `src/VersoBlueprint/StaticMath.lean`, `Math.lean` | build-time math and the KaTeX fallback |

## 5. Questions, by stakes

### A. "Proved", the check mark and green

A1. Build a project whose site says "Lean statement proved", draws ✓ or a green fill where the kernel
should not accept it, or where `lake comparator` would reject it. Routes to try: the export (the
generator writes it and nothing reads it back against the environment); the record of accepted exports
(its key is the export's SHA-256 with the checker: what identifies the checker, and can a project or its
build choose `VERSO_BLUEPRINT_KERNEL_REPLAY_RECORD` or `VERSO_BLUEPRINT_KERNEL_CHECKER`?); a constant
the theorem does not depend on but its meaning does; the worker process; the checker program (found in
`LEAN_SYSROOT` or beside `lean`, not pinned); a declaration in the file that generates the site.

A2. The Comparator headline (`Stats/Comparator.lean`): a compiled challenge older than its source with
an edit inside a statement (`matchesSource` compares the text at name ranges); a challenge import
compiled against another version of a module; `definition_names` left out; private names;
`env.header.isModule` choosing between exported and complete forms; a solution whose module is in the
import closure under another name; one module name with two compiled files (the manual says the replay
gives no verdict: does the headline agree?).

A3. Without `theorem_names`, the judged theorems are the challenge's authored ones. Can a challenge
state a theorem that is not judged at all, so that the headline shows "Lean statement proved" for the
others and says nothing about it?

A4. Can a node get ✓ while its Lean code depends on `sorry` or an extra axiom through something the
inspection cannot read (`inspectSorryDependencies`), given that the replay also walks the terms
(`restingAxioms`)? Try `native_decide`, `implemented_by`, `opaque`, `debug.skipKernelTC`, auxiliary
declarations, and declarations in a dependency.

A5. "Every sentence a site prints about the replay is true of the state it is printed in." Find a page
(front page, chapter pages, graph legend, node view, Blueprint Summary, Project Stats, work queue) and a
state where a sentence, a count ("Lean complete: N of N") or a colour says more than is true, including
a state the manual's tables do not list (a replay stopped at the export-size limit, a cached acceptance
with a different checker version, a site rebuilt into a folder with an earlier build's files).

A6. Green: search every stylesheet and script of the fork for success colours used outside
`bp_replay_accepted` / `data-bp-replay-scope="accepted"`, including the dark theme, the sidebar, the
node view, the graph's `visual` colours and anything the page's script computes at run time.

A7. Is there a display a careful mathematician could read as saying that the Lean statement equals the
manuscript's theorem: the headline card with an author's claim ("Author's claim", "Theorem 2.2 of …",
next to "Lean statement proved"), the node view, the front page, the site's title and description?

A8. Sites from code (`vbp code-site`): the data file lists a proof status per declaration (`proved`,
`sorry-here`, …). Can a data file that says `proved` for a declaration produce ✓ or green without the
replay covering that declaration?

### B. Untrusted content in generated pages

B1. `informal-claims.json`: can it make the page show more than text (markup, a link other than a web
address, a claim under a different declaration than the one it names, an attestation rendered as
anything but a person's statement)?

B2. Markdown in docstrings and statements of a code site is read "with raw HTML shown as text and link
targets other than web, mail and site-relative ones dropped". Attack that filter: `javascript:` with
entities, case or whitespace; protocol-relative `//host`; `data:`; reference-style links; autolinks;
images.

B3. The build-time graph drawings: can a declaration name, label, docstring or module name put script,
a link or an event handler into the SVG, or into `index.json`? Are the stated limits (150 nodes per
neighbourhood, 192 MiB in all) enforced, and is the layout's work bounded for a project with many
thousands of declarations? Is the output really byte-identical across runs?

B4. Build-time math: a formula from an untrusted docstring or statement. Is its TeX source and MathML
escaped in the page? Does the KaTeX fallback run with KaTeX's `trust` off? Are the `<template>`
copies inert until shown, and is a template referenced by key from another node's formula possible?

B5. The replay's limits (time, memory sampled twice a second, export size): can a project make the
worker or checker exceed them by a large factor between samples, or leave processes running after the
generator ends?

### C. Tests and documentation

C1. Do `BlueprintReplayWording.lean` and `BlueprintGraph/StatusColors.lean` test the pages as rendered,
or the functions that produce the words? Is there a state combination the manual's tables list that no
test renders?

C2. Does any of the fork's changes alter what an upstream site (a written Blueprint without a replay)
shows for an existing mark, in a way an upstream user would not expect?

C3. **Give a list of every statement in the fork's additions to `README.md` and `doc/MANUAL.md` that is
stronger than what the code and tests support**, with file and line.

## 6. What to send back

One Markdown file. For each finding: **severity** (S1 a wrong result shown as right, or untrusted
content that runs or escapes; S2 another defect; S3 wording), **where** (file and line at the commit
above), **what**, **reproduction** (commands or a minimal project; say **run** or **read**), and a
one-line suggested fix if you have one. Then the list asked for in C3, and a section **Not reviewed**:
what you did not reach and every command you could not run, with why.
