# WP5-R0b status: Rokicki, port to the Lean module system

Done 2026-11-09 in `/tmp/rok5-mod`, a fresh clone of `eric-vergo/Rokicki-s-Constant` on branch
`lean-4.35`. Opus did the work; no subagent was used, since the port touched only nine small
files. Eric's local checkouts were never touched. This follows WP5-R0 (`docs/status/WP5-R0.md`):
the bump to Lean 4.35.0 left 12 Lake warnings of the form "imports `Mathlib…` … designed for use
with the module system; consider adding `module`".

**PR: https://github.com/eric-vergo/Rokicki-s-Constant/pull/1** (updated). Title: "Bump to Lean 4.35.0
(Mathlib v4.35.0, VersoBlueprint v4.35.0) and port to the module system"; the body describes the
port.

| Commit | Change |
|---|---|
| `f160ed7` | `RokickiConstant/*.lean`, `RokickiConstant.lean`, `Comparator/{Challenge,Solution}.lean` are modules; notes in `README.md` and `blueprint/README.md` |

## Design

The port follows Mathlib v4.35.0's conventions and the reference manual
(`Source-Files-and-Modules`, "Recipe for Porting Existing Files"; the syntax was checked against
the 4.35 reference, not guessed).

- **Header**: `module` before the imports.
- **`public import`** where public statements need the import. Plain **`import`** where only
  proofs do:
  - `Mathlib.Analysis.SpecificLimits.Basic` (BinaryExpansion);
  - `Mathlib.NumberTheory.LSeries.Nonvanishing` (CharacterSums);
  - `Mathlib.Analysis.SpecialFunctions.Pow.Deriv` (PartialSums). This one is new:
    `Differentiable.const_cpow` used to arrive transitively and no longer does once the imports
    are modules, which was the only build error;
  - `RokickiConstant.CharacterSums` (Comparator/Solution), so the solution's public interface is
    the challenge's.

  Imports between project files stay public, so each module still provides what it did before.
  `lake shake` proposes further demotions, but each of them would need new fine-grained public
  imports, so they were not applied.
- **`@[expose] public section`** in the files that define things (BinaryExpansion, Defs,
  PartialSums, Chi4, EulerProduct) and in both comparator files. The definitions must unfold
  downstream: a trial build with plain `public section` everywhere failed in PartialSums because
  `Function.EventuallyPeriodic` no longer unfolds. A module importing `Comparator.Challenge`
  proves `rho = ∑' …` by `rfl`. CharacterSums has only theorems and gets a plain `public section`.
- **No `meta import`** was needed (no metaprograms).
- **The blueprint chapters stay non-module** (`blueprint/`, `BlueprintMain.lean`), for two reasons:
  - all imports of a module must be modules, and `VersoBlueprint` is not one at this version
    (its root says "VersoManual is not module yet … -- module", although VersoManual itself is
    now a module);
  - a non-module importer sees the imported modules' proofs, which VersoBlueprint's sorry/status
    classifier inspects. Its own tests (`SorryImport/Classification.lean`) show that a module
    importing at the ordinary level gets "unverified coverage" for hidden proof bodies.

## Acceptance (`~/.elan/bin/lake`)

| Step | Result |
|---|---|
| `lake exe cache get` | exit 0 |
| `lake build` | exit 0, **0 warnings** (before: 12 "designed for use with the module system") |
| `lake build ComparatorChallenge` | exit 0, only `declaration uses 'sorry'` at `Comparator/Challenge.lean:29` (the same `sorry`, 4 lines lower because of the header) |
| `#print axioms rho_irrational` (solution) | `[propext, Classical.choice, Quot.sound]` |
| `lake exe vbp build` | exit 0. Its remaining warnings are all inside the VersoBlueprint dependency, the same as before the port |
| blueprint status comparison | identical: 58 nodes, all statement `formalized` and proof `formalizedWithAncestors`; 82 linked declarations, all `present` and `proved`, from the same modules |

The status comparison used `blueprint-manifest.json` node statuses and the linked declarations
(name, kind, present, provedStatus, module), before and after the port. Logs and manifests are in
`/tmp/rok5-mod-logs/`: `status-before.txt` and `status-after.txt`.

## Not verified

- `lake comparator` (new in Lean 4.35, the merged comparator) was not run. The repo has no
  `comparator.json`. On macOS there is no `bwrap`, so it would need `--inadvisably-no-sandbox`,
  and this session's permission policy refused that. The comparator files keep the shape the
  README describes: the same statement, and the files differ only in imports, docstring prose
  and the proof.
