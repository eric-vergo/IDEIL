# WP7-BP5 status: the LaTeX column on generated sites, extraction with plugins, reload after a rebuild

Worktree `../IDEIL-wt-bp5`, branch `wt-bp5` (from `e9217b50`). Spec: `docs/PLAN-7.md` §3.4 BP5 and
the task brief (three added points: the statement sources including attribute docstrings, the
shared-runtime worker for extraction, the web tab's page declarations re-read on build end).

Preconditions BP4, BP4b, BP7, BP3, FX4, EN9: all in `/tmp/ideil-merged/`.

## Steps

- [x] 0. Worktree, the two links, `.lake`, `manual/.lake`, `proofs/.lake` cloned; `leantex` at the
      pinned `370b7f88` in all three.
- [x] 1. Fork: verso-blueprint `feat/code-site-statements` off `sbs` `5c89fe5d` (worktree
      `.worktrees/code-site-statements`, the fork's `create-worktree`, reference sync skipped):
      `Declaration.statement` (text, proof, title, source; Markdown with TeX math) and
      `Project.texPrelude` in the data and schema; the statement as the node's statement block
      (its formulas as Blueprint math after the prelude, so the graph's node view renders them),
      the proof as its proof block; front page counts; search; Lean and browser checks; MANUAL.
- [x] 2. IDEiL: `Ideil/Project/CodeSiteTex.lean` (leanblueprint environments, macros as a KaTeX
      prelude, TeX prose to Markdown; linear with a brace table, bounded nesting and output),
      `Ideil/Project/CodeSiteStatements.lean` (manifest HTML back to Markdown, TeX files inside
      the blueprint folder only, LeanArchitect attribute docstrings, docstrings with math; merged
      in that order of trust, counted per source); `CodeSite.dataJson` and the message carry them.
- [x] 3. Extraction on the shared-runtime worker (`SharedRuntime.workerCommand`, its check and its
      fallback; Lake's plugins from `lake --no-build setup-file` on a header importing the modules,
      asked only when a lakefile precompiles; the handler loads them inside an import block);
      the built-in engine rerun when the launcher exits 70. `ideil-engine --code-site DIR`.
- [x] 4. Page declarations re-read when a Verso blueprint build or a generated site's
      regeneration ends (`State.webDeclsRefresh`).
- [x] 5. Tests: fuzz targets `tex-statement`, `attr-statement`, `html-statement` (480,000 inputs
      over eight seeds before landing; found and fixed: formulas joining into `$$`, `$` inside a
      formula, `$` in a link target, an empty formula); engine lane `--auto-blueprint` 40 passed
      (plugin fixture `tests/fixtures/autobp-plugin`, statements fixture
      `tests/fixtures/codesite-stmt`); stub module `LeanTests/CodeSiteStatements.lean` 20 passed.
- Counts per source (`ideil-engine --code-site` on APFS copies): Rokicki 87 declarations, 82 from
  its Verso blueprint's manifest, 5 without; Noperthedron 805, 126 from the manifest, 679
  without; PrimeNumberTheoremAnd 2,866, 402 from LeanArchitect attributes, 6 from docstrings with
  math, 2,458 without (all 402 attribute statements of its 104 built modules are matched; the
  other attribute statements are in its 130 unbuilt modules, which the extraction cannot read;
  its `blueprint/src/` TeX has no `\lean{…}` node, only the macros, used as the prelude).
