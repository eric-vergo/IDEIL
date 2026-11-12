# Docs ↔ code provenance, the literate half: code by reference from compiled modules

Round-7 research, agent B (Opus), 2026-11-12, branch `wt-r7b`. The other half — reproducible builds
and the build identity's guarantees — is agent C's. Round 6's tie is the starting point
(`docs/decisions/WP6-D4-api-and-provenance.md`): one build identity in the binaries, the bundle,
the manual's footer and its *This Build* page; the source the API reference links to ships in the
app.

## Summary

- **The manual is already mostly "by reference"**: its Architecture part (26 chapters, 7,062
  lines) names declarations with 504 `{name}` and modules with 411 `{api}` roles that the docs
  build resolves against the compiled environment (the manual's package requires IDEiL and imports
  its modules), and its 123 `lean` examples (61 with `leanOutput`) are elaborated and their output
  checked at every docs build. **What it lacks is excerpts of the code itself**: no chapter shows
  the actual definition of `ChromeOp`, `Backend`, `State`, `AppMsg` — it describes them in prose.
  And 657 identifier-like spans, 101 file paths and 33 `IDEIL_*` variables in prose are plain
  backticks that nothing checks.
- **Verso and SubVerso already have the machinery**: SubVerso's `highlighted` module facet
  (re-elaborates a module and writes its commands as highlighted, hover-carrying JSON; verified in
  `/tmp/rok5/.lake/build/highlighted/`), the fork's declaration lookup by name / position /
  enclosing name (`SubVerso.Module.Decl`), anchors (`-- ANCHOR: x` … `-- ANCHOR_END: x`), and
  Verso's external-code roles (`{module}`, `{anchor}`, `{moduleTerm}`, `{anchorName}`,
  `{moduleOut…}`, `{anchorInfo…}`) with an `ExternalCode` instance for the manual genre.
- **The gap is small and specific**: a role that quotes **a declaration by name** (not by anchor
  comment) from the *same* package the manual imports, with elision (signature only, fields only,
  proof hidden), plus checked roles for files, environment variables and C functions. Both are
  fork work in `verso` (or IDEiL's `Manual/Meta.lean`), reusing verso-blueprint's
  `DeclarationSource` pattern.
- **Gate**: the docs build fails when a quoted declaration, anchor, file, variable or C function
  does not exist, and a coverage report counts the prose spans that could be roles but are not.

### Top three recommendations

1. **Add `{declSource N}` (block) and `{declSig N}` (inline/block)** to the manual's meta, built on
   SubVerso's `highlighted` facet and `SubVerso.Module.Decl`: excerpts with hovers that are
   regenerated at every docs build from the code the build compiles, so they cannot go stale.
   Start in `manual/Manual/Meta.lean` (no fork change needed), move to the verso fork once stable.
2. **Check the prose, not only the code**: `{file}` (a tracked path; links into the shipped
   source), `{env}` (an `IDEIL_*` variable of the registry `docs/FEATURES.md` already gates),
   `{cfun}` (a C function named in `docs/PURITY.md`'s ledger), and convert the 657 + 101 + 33
   plain spans that match.
3. **Migrate by chapter with a ratchet**: each chapter gets its key types as excerpts and its
   checkable spans as roles; a report gates "no new unchecked span", so the number only goes down.

## 1. What the manual does today

| Mechanism | Where | Checked by the docs build | Count (Architecture part) |
|---|---|---|---|
| `{name}` | Verso manual genre | the constant must exist in the manual's environment; links to its API entry | 504 |
| `{api}` | `manual/Manual/Meta.lean` | the module must have an API page (`api-<module>` tag) | 411 |
| ```` ```lean (name := x) ```` + ```` ```leanOutput x ```` | Verso `InlineLean` | elaborated in the manual's environment; the output must match | 123 / 61 |
| `{lean}` | Verso | elaborated term | 5 |
| `{moduleDoc M}` | `Manual/Meta.lean` (block command) | the module's `/-! … -/` docstrings, from the environment | in API pages |
| `{apiModule M}`, `{apiDecl N}` | `Manual/ApiMeta.lean` | docstring and position from the environment; fails on an undocumented declaration | 279 modules, 7,216 declarations |
| plain ```` ``` ```` fences | — | nothing | 23 (diagrams and GUI / TUI step scripts; none is a Lean excerpt) |
| plain `` `…` `` in prose | — | nothing | 657 identifier-like, 101 file paths, 33 `IDEIL_*` variables, 471 other (keys, values, syntax) |

So the manual never *copies* Lean code (good: nothing to go stale), but it also never *shows* the
real code: a reader of the GUI Rendering chapter reads about `ChromeOp` and has to follow a link to
its API entry to see the constructors, without the source text.

## 2. What Verso and SubVerso support (the forks' `sbs` branches)

- **SubVerso `highlighted` facet** (`subverso/lakefile.lean`: `module_facet highlighted`,
  `library_facet`, `package_facet`): re-elaborates a module with info trees and writes
  `.lake/build/highlighted/<Module>.json` — a list of commands with their range, kind, `defines`
  (names) and highlighted code (tokens with kinds, hovers, docstrings, tactic states). A facet
  defined by a dependency applies to the root's modules: the Rokicki project's own modules have
  highlighted JSON in `/tmp/rok5/.lake/build/highlighted/RokickiConstant/` (6 files, 4.5 MB for
  1,230 source lines — about 3.7 KB per line).
- **`SubVerso.Module.Decl`** (round 5's `feat/declaration-source` in the fork): finds a
  declaration's command by name, then by position (`findDeclarationRanges?`), then by the nearest
  enclosing name (`Point.mk` → the structure, `f.eq_1` → `f`); private names by their user-facing
  form; mutual blocks map to the whole block.
- **Anchors** (`SubVerso.Highlighting.Anchors`): `-- ANCHOR: name` / `-- ANCHOR_END: name`
  comments split a module's highlighted code into named pieces; checked for balance.
- **Verso external code** (`verso/src/verso/Verso/Code/External.lean`, 829 lines): `{module}`,
  `{anchor}`, `{moduleName}` / `{anchorName}` (quote the first occurrence of a name),
  `{moduleTerm}` / `{anchorTerm}`, `{moduleOut}` / `{moduleInfo}` / `{moduleError}` /
  `{moduleWarning}` and the anchor versions (messages), configured by `verso.exampleProject` and
  `verso.exampleModule`; the manual genre has the `ExternalCode` instance
  (`verso-manual/VersoManual/ExternalLean.lean`). Its loader (`External/Files.lean`) runs
  `elan run --install <toolchain> lake build subverso-extract-mod` and `lake build +M:highlighted`
  **in a separate example project** and caches the result per module.
- **Verso `{docstring}`** (manual genre): signature and docstring of a constant from the
  environment (what IDEiL's API pages use).
- **verso-blueprint `DeclarationSource`**: one `lake build +M:highlighted …` for every referenced
  module in a `prepare` step, then microsecond lookups by name — the pattern to copy.

## 3. Gaps, and what closes each

| Gap | Today | Closes it | Where |
|---|---|---|---|
| Quote a declaration of the documented package by name, with hovers | Verso's external roles target a *separate example project* and quote by anchor or first occurrence of a name in text | `{declSource N}`: name → module (environment) → highlighted JSON (facet, built in the manual's workspace) → `SubVerso.Module.Decl.find?` → render as Verso highlighted code | `Manual/Meta.lean` first, then the verso fork's manual genre |
| Show part of a declaration | — | options: `(signature := true)` (up to `:=` / `where`), `(fields := "a b")` for structures, `(constructors := …)`, `(proof := false)` (replace `by …` blocks — the highlighted tree marks tactic blocks — with `…`), `(lines := "1-12")` relative to the declaration | same |
| The excerpt and the prose agree | — | the excerpt is regenerated from the compiled code at every docs build; the build identity (D4) names the commit both come from | — |
| Non-Lean code (C, Objective-C, shell) | prose names files and functions | `{cfun f}` checks the ledger's function list for `f` and links to the file in the shipped source; `{sourceExcerpt "c/ideil_gui_math.m" "batch"}` quotes a C function by the ledger's name (a small C-function extent finder: the ledger's `purity-doc.py` already finds C definitions) | `Manual/Meta.lean` |
| Paths, variables, commands, keys | plain backticks | `{file}` (tracked path), `{env}` (registry of `IDEIL_*` variables), `{cmd}` and `{kbd}` (already roles in `Manual/Meta.lean`; whether they check the registry was not read) | `Manual/Meta.lean` |
| Step scripts shown in Testing chapters | plain fences copied from `tests/gui/*.txt` | `{fixture "tests/gui/x.txt" (lines := …)}` quoting the real file | `Manual/Meta.lean` |
| Claims with numbers ("16 buffers", "64 MB or 2048 entries") | prose | quote the constant: a `{leanValue …}` role on a (hypothetical) constant such as `cacheMaxBytes` — elaborate a term and print its value, so the number is the code's | Verso `{lean}` exists; needs a value-printing variant |

Cost and scale of the facet: re-elaboration is roughly a compile of the module; the manual would
build `highlighted` only for the modules it quotes (40–60 modules, perhaps 10,000 source lines,
about 35 MB of JSON at the measured density), cached by Lake per module, so a docs build after a
change re-highlights only the changed modules.

## 4. What the forks would need

- **verso** (`sbs`): a `declSource` / `declSig` block and role in the manual genre that resolve a
  name against the document's environment and read the highlighted JSON of the declaration's
  module from the *workspace's* build (not a separate example project); elision options; a
  `prepare`-style batch build of the needed facets (or a Lake `needs` on them from the document's
  executable target). This generalises what verso-blueprint's `DeclarationSource` does for nodes.
- **subverso** (`sbs`): nothing new for Lean declarations (the lookup exists); optionally a
  "signature extent" helper (where the statement ends) so elision does not live in Verso.
- **verso-blueprint**: none for the manual; it would reuse the same block for its Lean column
  (`AUTO-BLUEPRINT.md` §5).

Pushed to `origin` only, as round 6's fork work; IDEiL's `Manual/Meta.lean` can carry the first
version so the forks change only once the design has settled.

## 5. Migration plan for the Architecture chapters

| Step | Work | Size |
|---|---|---|
| 1 | Add `{declSource}` / `{declSig}` (in `Manual/Meta.lean`), `{file}`, `{env}`, `{cfun}`, `{fixture}`; a facet build step in `scripts/docs-build.sh` (or a Lake dependency of the manual's executable) | S |
| 2 | Per chapter, its key types and functions as excerpts: e.g. GUI Rendering (`ChromeOp`, `IdeilGui.plan`), The GUI Shell (`IdeilGui.Backend`), UI State (`Ideil.UI.State`), The Reducer (`AppMsg`, `Cmd`, `update`), Math Preview (`LineMap`, `MathImg`), Sites (`BlueprintAnchors.findNode`), Engine (the engine interface) — about 2–3 per chapter, 50–70 in all, each with elision so a chapter stays readable | M |
| 3 | Convert the plain spans: the 657 identifier-like spans that resolve to constants → `{name}` (a script proposes, a person accepts: some are C names, keys or values), the 101 paths → `{file}`, the 33 variables → `{env}`; the 23 fences: diagrams stay, step scripts → `{fixture}` | S |
| 4 | The ratchet and the gate (§6) | S |

Total: M (Sizes are relative: S (small), M (medium), L (large); no time estimates.). The User Guide chapters can follow with `{file}` / `{env}` / `{cmd}`
only (they rarely need code).

## 6. The gate

Part of `scripts/docs-build.sh` (stage `docs` of `qa.sh`):

1. **Existence**: the docs build fails on a `{declSource}` / `{declSig}` whose name does not
   resolve or whose module has no highlighted entry, an anchor that does not exist, a `{file}` not
   tracked by git, an `{env}` not in the variable registry, a `{cfun}` not in the purity ledger.
   (These are elaboration errors in the manual's build, like `{name}` today.)
2. **Freshness**: nothing to check by construction — excerpts are produced from the compiled
   tree at build time; the build identity on every page names the commit (D4), and the docs
   build's fingerprint (`docs-build.sh`'s `fingerprint`) already includes the Lean sources.
3. **Coverage ratchet**: a report counts, per chapter, plain backtick spans that match a constant,
   a tracked path or a variable; `docs/…/literate-ratchet.tsv` holds the counts; the gate fails
   when a count goes up. The target is zero for paths and variables, and "only what a person has
   marked as not-a-name" for identifiers.
4. **Excerpt budget** (optional): a chapter's excerpt lines stay under a set share of its length,
   so the prose stays prose.

## Not verified

- That `lake build +Ideil.X:highlighted` works from the manual's workspace on a module of the
  required `ideil` package, and where it writes the JSON (the Rokicki project shows the facet
  applied to the *root* package's modules; a dependency's modules were not tried). Not run: it
  re-elaborates IDEiL modules, which this research avoided.
- The highlighted JSON size per line was measured on one Mathlib-heavy project; IDEiL's modules
  (fewer hovers per line) may be smaller.
- The counts of plain spans are a regular-expression classification; "identifier-like" includes
  C names, key names and option values.
- Sizes are estimates.
