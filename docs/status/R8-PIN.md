# R8-PIN: IDEiL on the reviewed heads of PILean and LeAnTeX

Worktree `/Users/eric/Github/IDEIL-wt-r8-pin`, branch `wt-r8-pin`, from main `12bdf7db`. Started
2026-11-16 19:42 EST (read from `date`).

**BATCH GATE PASS** (second run, 2026-11-16 21:04 EST, on `a1be890f`, main `049d33aa` merged): build
with the product executables, stub units (MathCost, TexMacros, ThFixes), engine lookup, the unit
suite (1,088), every static and documentation check, the proofs (186 theorems, 0 faults), the manual
(540 pages). The first run, on the same merged head before two test-only fixes, ended `BATCH GATE
FAIL` on `style` (one line of 103 columns in `LeanTests/MathCost.lean`) and `reach` (LeAnTeX's new
`Backend.readSource` not in the allow-list); every other step passed there, among them the whole
stub suite (6,628), the figures flow, `math_parity.sh` and `gui-regress.sh` (goldens 0 px). Not run
(left to the sentinel): auto-blueprint crashdump dmg-build engine-unit engine-unit-build fuzz
fuzz-build gui-<k> gui-timing provenance pty unit-timing.

## What was done

1. **PILean, the Mathlib package's axiom check walks its modules** (pushed to PILean `main`, `3b6ae17c`, on
   `6fa972f`): `#assert_standard_axioms` and `#assert_modules_imported` move into `PILean.Trust.Attr`;
   `PILeanMathlib/Axioms.lean` imports every module of the package and runs both on `PILeanMathlib`, with a
   planted bare axiom; the package's `lake test` checks that every file below `PILeanMathlib/` is imported by
   the check. Core `lake build` and `lake test`, the Mathlib package's `lake build` and `lake test` (15 of 15)
   pass offline; a bare axiom planted in `PILeanMathlib/Interpolation.lean` fails the build; a stray file
   fails `lake test`.
2. **Pins**: PILean `3b6ae17c` (root, `manual/`, `proofs/`, `pilean-verso-manual`), LeAnTeX `1a4a3d93` (root,
   `manual/`, `proofs/`, `generator/`); package folders moved by local fetch; `Scaffold.generatorManifest`'s
   build products deleted. HANDOFF and THIRD-PARTY updated. The test projects `/tmp/rok5`, `/tmp/noper5` keep
   their own LeAnTeX (`9badbe4c`): the scaffold reuses a project's own packages and the codesite flows use the
   project's own `vbp`, so nothing requires them to move; they were not touched.
3. **The seven figure theorems** restated as `fig = builder data ∧ P data` (first conjunct `rfl`); the
   builders `splitPic`, `cellsPic`, `wheelPic`, `editRow`, `permitsPic`, `coversPic` are `@[irreducible]` so a
   change fails with a type mismatch, not a heartbeat timeout; `coversPic` takes the record, `permitsPic` the
   trust columns (`permitTrusts`, pinned by the theorem). The SVGs (light, dark) and text alternatives of all
   seven are byte-identical to the old ones (checked by evaluating both versions). Mutation test by a Sonnet
   non-author, then re-run after the tightening: see the hand-back.
4. **PILean consequences**: "Proved by" → "Theorem" in the flow (`t1b_web_figures`, now also checks the word),
   the chapters and FEATURES; what a Theorem link establishes in `ProvedPictures`, `Architecture/Docs`,
   `Guide/Blueprint`. `art-sync` PASS (ideil-art's bytes unchanged). IDEiL's image-source reader needs no
   change (a file not in the manifest is already `not in manifest`). Recorded fingerprints in the tree: only
   the frozen fixture `tests/fixtures/pilean/` (a format sample; not re-recorded).
5. **LeAnTeX consequences**: the new nesting limit and argument budget were shown as `KaTeX: Too deeply
   nested…` and as "macros expand past 20,000 tokens"; `TexMath.layout` now gives IDEiL's reason for each
   (`maxNesting`, `argumentTokens`), with MathCost checks, the math chapters and BUGS R8-PIN-01.
6. **The bundle route**: `bundle-app.sh --test --out /tmp/R8-PIN-dist` (books `/tmp/lb2-books-accept8`,
   generator sources local) OK, its bundle-books and bundle-codesite flows PASS; the Rokicki copy's generated
   site from the bundle's own generator (`ideil-engine-rt` + `libideil_vbp.dylib`, recorded in `site.json`),
   hidden: Project Stats `data-bp-verdict = proved`, "Lean statement proved", the leanchecker line, no
   "could not run to a verdict".
