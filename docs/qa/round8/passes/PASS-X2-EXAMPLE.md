# PASS-X2: IDEiL on a released, model-produced formalization

A real-world test of IDEiL's generated blueprint site, its Comparator headline and the editor on a
project from a public release of model-produced mathematics: the finite congruence lattice
criterion (a family of the release; manuscript "Finite congruence lattices: characterization and
undecidability"). Batch R8-X2, branch `wt-r8-x2` from main `46a098a3`, test build of IDEiL from the
worktree, hidden GUI instances only, 2026-11-15.

The release's files are not in this repository. The ported project, with the upstream licence, a
NOTICE naming every file's source and hash, and the list of changes, is kept outside it (the
overseer's `keep/r8/x2-example/`).

## 1. What was fetched

From the public repository at commit `4eaee875` (branch `main`), as raw files through the GitHub
contents API, no clone; 12 files, 1,426,808 bytes in all, of which the manuscript PDF is
1,362,521 bytes:

| File | Bytes |
|---|---|
| `lean/OAI/Algebra/Universal/GraphCriterion.lean` (the solution module) | 15,007 |
| `lean/OAI/Algebra/Universal/Congruence.lean` (its one import outside Mathlib) | 7,699 |
| `lean/ComparatorChallenges/FiniteCongruenceGraph.lean` and `.json` | 2,930 + 312 |
| `lean/docs/206.md` (the manuscript note) | 1,071 |
| root `LICENSE` and `README.md` | 11,357 + 4,417 |
| `lean/lean-toolchain`, `lean/lakefile.lean`, `lean/lake-manifest.json` | 25 + 16,876 + 14,622 |
| the manuscript `paper.pdf` and its folder's `README.md` | 1,362,521 + 671 |

The import closure of the solution module is the two files above plus Mathlib. The licence file is
the stock Apache License 2.0 text (identical, up to whitespace, to the copy IDEiL ships for
lean4lean), with the appendix's placeholder line `Copyright [yyyy] [name of copyright owner]` left
unfilled; no NOTICE file was seen; GitHub reports the repository's licence as Apache-2.0.

## 2. The port and the proof check

`FiniteCongruence`: a Lake package on Lean 4.35.0 with Mathlib `v4.35.0` (`56a00585`), its packages
an APFS copy of the built Mathlib checkout already on the machine, Git limited to local transports.
The upstream project is on Lean 4.34.1 with Mathlib `d13f23b7` and 29 other packages.

**Changes**: none to any Lean file. The three Lean files build unchanged on 4.35.0 (8.5 s with
Mathlib built); the bump leaves one deprecation warning per file that imports
`Mathlib.Data.Setoid.Basic` (Mathlib suggests `Mathlib.Order.Setoid.Basic`) and Lake's notes about
the module system. Written for the port: `lakefile.toml` (package `OAI`, library `OAI` with the two
solution modules as the default target, library `ComparatorChallenges`, `autoImplicit = false` as
upstream), `lean-toolchain`, `lake-manifest.json`, and `comparator.json` at the root (a copy of the
challenge's JSON, the file IDEiL's headline reads).

**Comparator layouts.** The release keeps the challenge in `ComparatorChallenges/<Name>.lean` with a
JSON file beside it naming the challenge module, the solution module (the library module itself),
the theorem and the permitted axioms; the Rokicki test project keeps `Comparator/Challenge.lean` and
`Comparator/Solution.lean` with no JSON. IDEiL's headline reads `comparator.json` at the project root
when there is one, so the faithful set-up is the release's own modules with that JSON copied to the
root; no file was renamed.

**Source scan**: no `sorry` in the solution (the challenge's one `sorry` is by design), no `axiom`,
`native_decide`, `implemented_by`, `extern`, `set_option`, `unsafe`, macro or elaborator; one
`decide` on `0 < 1`.

**Checks** (all on the port):

- `#print axioms OAI.FiniteCongruence.graph_criterion`: `propext`, `Classical.choice`, `Quot.sound`.
- `leanchecker --fresh OAI.Algebra.Universal.GraphCriterion` (the pinned toolchain's): accepted, a
  full replay from scratch including the imported Mathlib, 77 s at load average 4.
- An independent comparison written for this pass (the challenge's compiled module read without
  importing it; every challenge declaration the judged statement reaches compared with the
  solution's by kind, universe parameters, type and value): 21 declarations compared, no
  difference; every solution declaration comes from the two solution modules.
- `lake comparator` itself was not run: it needs `bwrap`, which macOS lacks, or its unsandboxed mode,
  which this pass did not use.

## 3. IDEiL as a user (hidden instances, scripted flows)

| What | Result |
|---|---|
| Open the folder, untrusted | the trust prompt "Trust this folder? [Trust, Stay restricted]"; Trust records it ([shot](x2/x2_trust_prompt.png)) |
| Engine check, `GraphCriterion.lean` | supervised engine ✓, 0 diagnostics, `check: con-leche ✓ 3066 (1142 ms)`, a check mark per declaration in the gutter |
| `Congruence.lean` | 1 warning (the deprecated import), `check: con-leche ✓ 915 (281 ms)` |
| the challenge | 2 warnings (deprecated import, `declaration uses 'sorry'`), a warning mark on the theorem, `check: declined: not implemented yet: use of the sorryAx axiom` ([shot](x2/x2_challenge_sorry.png); R8-X2-06) |
| Go to Symbol in Workspace `graph_criterion` | both declarations of that name, the challenge's first, then the solution's ([shot](x2/x2_wsymbol.png)) |
| Find All References on `IsGraphWitness` (solution) | 8 rows, all in `GraphCriterion.lean`; the challenge's same-named declaration is not mixed in |
| Blueprint: Open (no Verso blueprint) | "Blueprint generated from the code: 51 declarations in 2 modules; no informal statements, 51 without; the graph was laid out with Graphviz" |
| The site | chapters `OAI.Algebra.Universal.Congruence` (23 nodes) and `…GraphCriterion` (28); every node with signature, docstring (as Markdown), source, status and axioms; the challenge left out as designed |
| Dependency graph | 51 nodes, layout computed at generation (`build`), legend; the full view opens partly outside the canvas ([shot](x2/x2_site_graph.png)) |
| Node view of `graph_criterion` | "Theorem 2.28 · ✓ Proved in Lean (Statement: completed; Proof: completed)", the docstring, uses, axioms ([shot](x2/x2_site_node.png)) |
| Project Stats | identity card "Readme", Apache-2.0, Lean v4.35.0, mathlib v4.35.0 · 56a0058; headline (below); "51 nodes · 100% fully proved"; 3 Lean files, 532 lines, 51 declarations (32 theorems, 16 definitions, 2 instances, 1 structure); "3 of 3 Lean files compiled"; "No declaration has a sorry of its own"; nothing in the trust ledger ([shot](x2/x2_site_stats.png)) |
| Headline verdict | "Proved", axioms the standard three, all 13 definitions "(same)": agrees with the independent comparison and the axiom check of §2 |
| Headline after an edit of the challenge's statement | before the fix: "Proved" kept after the save, no banner, until a Lake build (R8-X2-01); after: regenerated within 15 s, "Statement differs" ([shot](x2/x2_stale_fixed.png)); after a build or another Open: "Statement differs" in both |
| Blueprint: Create from Code | `blueprint/` written: 2 chapters, 51 nodes; definitions carry their docstrings as the informal text, theorems "Statement to be written." (the one docstring theorem, `graph_criterion`, its docstring) |
| Build of the new blueprint, offline | the forks' packages copied from the machine at the generator's pins; `lake build` 20 s, `lake exe vbp build` 9.4 s (load 2); its stats page has no headline (R8-X2-05) and is "100% fully proved" (R8-X2-04) |
| The manuscript note as Markdown | `docs/206.md` opens; Markdown: Open Preview renders it ([shot](x2/x2_md_preview.png)) |
| Hovers | the theorem's and `IsGraphWitness`'s hovers show signature and docstring ([shot](x2/x2_hover_theorem.png)) |
| LeAnTeX | 0 formulas laid out, 0 rejected, in the preview, the editor and the hovers: neither the docstrings nor the note contain TeX (`math` probe `ready 0 failed 0`) |
| Image of the graph | the generator writes none: the layout is SVG inside the graph page |

Not exercised: the project's formulas typeset on the site (it has none outside the PDF); the
terminal UI; the product bundle.

## 4. Defects (rows in `docs/qa/BUGS.md`)

1. **R8-X2-01 (P1, fixed)**: a stale "Proved" headline after the challenge's statement was edited and
   saved with the site open. The shell's check now names the challenge's source, and its save asks
   for a check like a statements source.
2. **R8-X2-02 (P1, open, verso-blueprint)**: "Theorem 2.28" in the headline and node views is the
   site's own numbering; the manuscript's result is Theorem 2.2 (and Theorem 1.1(i)).
3. **R8-X2-03 (P2, open, verso-blueprint)**: the challenge's unchecked docstring sits under "Proved"
   as if it were the statement proved.
4. **R8-X2-04 (P2, open, verso-blueprint)**: "Statement: completed" and "100% fully proved" on a site
   with no informal statements; definitions counted as proved; the Create-from-Code blueprint with
   every theorem "Statement to be written." is also "100% fully proved".
5. **R8-X2-05 (P2, open)**: a blueprint from Create from Code loses the project's headline and says
   the project has no challenge.
6. **R8-X2-06 (P3, open)**: the check label for a file with a `sorry` reads as a checker limitation.
7. **R8-X2-07 (P3, open)**: the site's title is the README's generic first heading, "Readme".

## 5. What an expert reader would object to

The generated site gets the central fact right: the Lean theorem `graph_criterion` is proved from
the three standard axioms, and the release's challenge statement is reproduced exactly by the
solution (the headline's "(same)" for all 13 definitions agrees with an independent comparison).
What it presents around that fact is where a mathematician reading the release would push back:

- **"Theorem 2.28 … Proved."** The headline names the result by a number the site invented (second
  module, 28th node). The paper's result is Theorem 2.2, restated as Theorem 1.1(i), and its
  Definition 2.1 is not the site's "Definition 2.x" for the same notion. A reader holding the paper
  will read "Theorem 2.28 Proved" as a claim about the paper's Theorem 2.28.
- **The English sentence under "Proved" is not what was proved.** "A finite lattice is
  representable as the full congruence lattice of a nonempty finite algebra exactly when it has a
  finite nonempty colored-graph witness" is the challenge's docstring, written by the same model as
  the proof. What was checked is the Lean statement beneath it. The card's foot says "A summary for
  readers; lake comparator is the authority", but nothing says that the prose and the Lean statement
  were never compared, or that the Lean statement was never compared with the paper's Theorem 2.2.
  The note `docs/206.md` itself only says the formalization "proves the paper's colored-graph
  characterization"; that equivalence is a human judgement the site neither makes nor flags as
  missing. (Read against the paper, the Lean conditions match Theorem 2.2's three conditions and
  Definition 2.1's marked graph, with the witness's edges taken as ordered pairs: this pass's
  reading, not a check.)
- **"100% fully proved" and "Statement: completed".** On a site with no informal statements at all,
  every node is "Proved in Lean (Statement: completed; Proof: completed)" and 19 definitions count
  as proved. In blueprint language "statement completed" means a human-written statement exists and
  matches the Lean; here none exists.
- **What "Proved" depends on.** The verdict holds for this port (Lean 4.35.0, Mathlib `56a00585`),
  which the identity card says; it does not say that the release itself was checked on 4.34.1 with
  Mathlib `d13f23b7`, nor that the port changed no Lean file. A reader of a port's site cannot tell
  the two apart without the NOTICE.
- **Scope.** The site shows one theorem as "the headline result" of the project. The paper's
  undecidability and subgroup-interval results (Theorem 1.1(ii)–(iv)) are not formalized; the note
  says so, the site does not, and a reader who opens only the site sees a fully proved project.

## 6. Timings (load average beside them)

| Step | Time | Load |
|---|---|---|
| Lake build of the port, Mathlib built | 8.5 s | 3.9 |
| `leanchecker --fresh` of the solution with its imports | 77 s | 3.5–4 |
| Generation of the site in a hidden instance (start, extraction, challenge build, generator, open) | 27 s for the whole flow | 3.3 |
| Regeneration after the challenge's save (fixed path) | under 15 s from the save | 2–3 |
| con-leche re-check of `GraphCriterion.lean` | 1,142 ms | 3–4 |
| Created blueprint: `lake build` / `lake exe vbp build` | 20 s / 9.4 s | 2.1 |
