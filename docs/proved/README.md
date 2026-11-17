# What IDEiL's marks mean: a review packet

This packet is for a reviewer who knows Lean and nothing about this project. It asks you to attack one
property of the product: **no display says or implies "checked", "proved", "accepted" or "matches" unless that
is exactly and currently true.** It is self-contained apart from the repository it sits in; every path below is
relative to the repository root.

## What IDEiL is

IDEiL is an IDE for Lean 4, written in Lean 4, for macOS. It has a window (`ideil-gui`, bundled as
`IDEiL.app`) and a terminal front end (`ideil`), both driving the same editor core. Lean files are checked by
an *engine*: by default a worker process (`ideil-engine`) running Lean 4.35.0's elaborator on the file as you
type, supervised by the editor; projects on other Lean versions are checked by that toolchain's own
`lean --server`. After a save, a second, independent checker (con-leche, a Lean kernel reimplementation) checks
the file's declarations and everything they use again, from an export of the engine's environment.

IDEiL also shows a project's blueprint site, and for a project without one it generates a site from the
compiled code: one node per declaration, a dependency graph, and a Project Stats page with a *headline* that
compares the project's Comparator challenge (a module stating the main theorems with `sorry`) with its
solution. The sites are built by the owner's fork of verso-blueprint.

The product is meant to be examined by mathematicians at a time when proof assistants are relied on to judge
machine-produced mathematics. Its worst possible defect is a mark that overstates. This round defined a
vocabulary of what can be established, reworded every display, changed what some marks compute, and fixed the
five ways to see a wrong mark that an independent review then found. The packet lets you attack the result
again.

## What you are asked to do

1. Read `VOCABULARY.md` (what each kind of check claims, trusts, and how it can be wrong).
2. Pick displays from `MARKS.md` (the editor) and `SITES.md` (the generated site) and try to make one say
   more than is true. `QUESTIONS.md` has 24 concrete starting points.
3. Report what you find, with a reproduction. Also report wording you find misleading even where it is
   technically right, and your view on the unconfirmed choices in `OPEN-CHOICES.md`.

## How to read the packet

| File | What it holds |
|---|---|
| `VOCABULARY.md` | the seven kinds of check, "which build", and which exist on each engine route |
| `MARKS.md` | every mark and wording in the editor: the exact state condition and the code that decides it; what is not detected |
| `SITES.md` | the generated site: headline, counts, node marks, numbering, informal statements, claims and attestations; before and after; the headline against `lake comparator` |
| `FIGURES.md` | what a PILean figure's theorem does and does not establish |
| `HISTORY.md` | what the earlier passes found, how it was shown, what changed, how it is tested (J, J2 and J3 were found by this packet) |
| `MATRIX.md` | the test matrix of site states and editor states, with the expected sentences and a screenshot per row |
| `OPEN-CHOICES.md` | wording and design choices the owner has not confirmed, with the case for each side |
| `QUESTIONS.md` | questions for you |
| `shots/` | the screenshots `MATRIX.md` refers to |

Code references are `path` plus a function name; `fork:` paths are in the owner's verso-blueprint fork at the
revision IDEiL pins (`9f7cabb5`, `generator/lake-manifest.json`), `pilean:` paths in PILean
(`github.com/eric-vergo/PILean`, `main`). The design records behind the packet are in `docs/decisions/` (the
file names carry internal ids; the content is self-contained).

## How to reproduce

All commands run from the repository root on macOS with elan and the toolchain `leanprover/lean4:v4.35.0`
installed (the file `lean-toolchain`). Nothing below downloads anything except where it says so.

**The test build.** The repository builds two flavours of one tree: the product (`lake build ideil-product
ideil-gui-product`, what `scripts/bundle-app.sh` ships) honours no test hook; the test build (`lake build ideil
ideil-gui ideil-engine`) is what the suites run and what this packet's editor screenshots came from. A test
bundle: `bash scripts/bundle-app.sh --flavour test`. Environment switches the packet uses (all in
`manual/Manual/Guide/Environment.lean`): `IDEIL_ENGINE` (`supervised`, `embedded`, `external`, `off`),
`IDEIL_KERNEL` (`cpp`, `lean4lean`, `skip`), `IDEIL_CHECKER` (`con-leche`, `leanchecker`, `off`).

**Run under a scratch home**, so that your own settings are not touched: `source scripts/home-isolate.sh` in the
shell first; then run the toolchain's binaries by full path, not elan's proxies.

**The end-to-end tests of the marks.**

```
python3 -m unittest tests/pty/test_verdict_currency.py     # four cases in the terminal UI, real engine
IDEIL_TEST_UNITS=VerdictOracle.run,TabCheckStates.run,CheckedWords.run .lake/build/bin/ideil-gui-test
                                                           # after lake build ideil-gui-test: the stub units
python3 -I scripts/spawn-check.py --selftest               # the trust gate's listing; --plants: the compiler's refusals
bash tests/gui/t1b.sh /tmp/out hostile trust               # the hostile project, restricted and trusted (hidden GUI instances)
```

**Hidden GUI flows.** `tests/gui/t1b.sh [out-dir] [flow…]` runs scripted flows on background instances that
never take focus (`docs/QA-GUI.md`). The flows that touch this packet: `trust`, `hostile` (workspace trust and
the hostile project of `tests/gui/hostile-project.sh`), `codesite` (a site generated from a project's build,
needs built test projects), `stats` and `nodeview` (the Project Stats page and the graph's node view), `policy`,
`staticmath`, `scaffold` (Create from Code), `fileicons`, and `replay` (the kernel replay's six states on sites
generated from `tests/fixtures/replay-states`: accepted, a forged proof rejected, no checker, no time, a forged
constant in a dependency rejected, one module name with two compiled files not compared). Single step scripts run with `bash
scripts/gui-drive.sh <script> [files…]`; the step language is in `IdeilGui/Script.lean` and `docs/QA-GUI.md`.

**The example project** (matrix rows M6, M7). It is a port of one problem of OpenAI's public release of
model-produced mathematics, `github.com/openai/math` at commit `4eaee875` (licence Apache-2.0): the finite
congruence lattice criterion, theorem `OAI.FiniteCongruence.graph_criterion`, accompanying the manuscript
"Finite congruence lattices: characterization and undecidability". Its files are not in this repository. To
rebuild the port (as `docs/qa/round8/passes/PASS-X2-EXAMPLE.md` §2 did; this downloads the files and Mathlib):

1. Take from the release's `lean/` folder `OAI/Algebra/Universal/Congruence.lean`,
   `OAI/Algebra/Universal/GraphCriterion.lean`, `ComparatorChallenges/FiniteCongruenceGraph.lean` and its
   `.json`, and the repository's `LICENSE` and `README.md`. Do not change any Lean file.
2. Write `lean-toolchain` (`leanprover/lean4:v4.35.0`) and a `lakefile.toml` with package `OAI`, default target
   `OAI`, `autoImplicit = false`, a `require` of `mathlib` at `v4.35.0`, a library `OAI` with globs
   `OAI.Algebra.Universal.+` and a library `ComparatorChallenges` with globs `ComparatorChallenges.+`.
3. Copy the challenge's `.json` to `comparator.json` at the root (the file the site's headline reads).
4. `lake exe cache get` and `lake build` (the toolchain's `lake`), then open the folder in IDEiL, trust it, and
   choose Blueprint ▸ Open. `ideil-engine --code-site DIR` generates the same site from the command line.

The release itself is on Lean 4.34.1 with another Mathlib; the port is another build (`VOCABULARY.md`, "Which
build"). The independent checks made on the port (`#print axioms`, `leanchecker --fresh` of the solution with
all its imports, an independent comparison of the challenge's and the solution's terms) are in
`PASS-X2-EXAMPLE.md` §2.

**Rokicki's constant** (row M8) is a written Verso blueprint with a Comparator challenge, the owner's public
port `github.com/eric-vergo/Rokicki-s-Constant` (branch `lean-4.35`) on Lean 4.35.0 and Mathlib `v4.35.0`,
built with the fork at the revision `MATRIX.md` names (`lake build`, then `lake exe vbp build`).

## Limits of this packet

Stated as plainly as the rest. Each is also marked where it matters in the other files.

1. **`lake comparator` was not run** by this packet or by any pass of this round: it needs Linux (`bwrap`). Every
   statement here about what it does is read from its documentation and from the fork's code that mirrors it.
2. **The product bundle was not used** for the packet's screenshots: they come from the test build and from
   sites generated for the packet (`MATRIX.md` says which build and pins). The earlier QA pass ran the product
   bundle (`PASS-QA-R8.md`); the marks' code is the same in both flavours, which this packet did not check
   beyond reading.
3. **The lean-beam route and the `missing` route** (`VOCABULARY.md`, route table) were not opened; their rows are
   read from code.
4. **The verdict oracle uses stand-in engines** (`LeanTests/VerdictOracle.lean`); the real engines' "finished"
   is tested end to end only by the four cases of `tests/pty/test_verdict_currency.py` and the GUI flows.
5. **PILean and its Mathlib package were not built** for this packet; `FIGURES.md` quotes their sources and
   documentation.
6. **The fork's browser suite** (`tests/browser` in the fork) was run offline for the change of J8 (146 passed,
   6 failed, 146 skipped; the six fail on the fork's trunk as well); the site checks of `MATRIX.md` were made
   in headless Chromium against built sites.
7. **Who found what** is recorded only as far as the repository records it; the independent review's own
   report is not in the repository (`HISTORY.md` says where its findings are).
8. **Three defects the first version of this packet reported are fixed** and described as they are now: the dim
   tick's hover (`HISTORY.md` J), the kernel-off wording (J2) and the headline's "Lean statement proved" for a
   proof no kernel replayed (J3; `MATRIX.md` rows M10 and M11). Three more since: a site's success colours
   follow the replay (J4), a code block in a file that is never compiled gets no check mark (J5), and a hidden
   tab no longer keeps the double tick over a file changed on disk (J6). One more after that: a re-check's
   answer about the text before an Undo could give the text after it the double tick (J7). And two ways to a
   false "Lean statement proved" on a site, found by an independent review of the released build: the replay
   could check another file than the one the site reports on, and it never checked a dependency (J8;
   `MATRIX.md` rows M12 and M13).
9. Not attempted: a project on another toolchain with a rebuilt import (Q10), a rebuild that keeps modification
   time and size (Q8), two editor groups on one file (Q1).
