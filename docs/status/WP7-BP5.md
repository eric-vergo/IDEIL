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
- [x] 6. Extraction timing on the Rokicki copy (`ideil-engine --auto-blueprint --force`, three
      interleaved runs each, timing lock, load 17.0-28.9, `/tmp/bp5-timing.txt`): built-in worker
      (as before) import 28.6 s median (10.6-30.0), total 41.6 s (24.3-83.7); shared-runtime
      worker import 13.0 s (9.1-20.4), total 36.6 s (25.3-78.4); 0 plugins on Rokicki (its code
      modules import nothing precompiled), so the difference is the runtime and the plugin lookup
      (`lake setup-file`, its lakefiles precompile). The end batch re-measures on a quiet machine.
- [x] 7. Docs: FEATURES rows (BP5 block), coverage lines, Sites and Blueprint chapters, API pages
      regenerated, decision `docs/decisions/WP7-BP5-statements.md`.
- [x] 8. Flows: `t1b.sh nodeview` (Rokicki, `site-copy.sh` copy): PASS, 26 expects (3 new: a
      Rebuild (force) whose fake build writes only a new manifest, then the toolbar's Lean says
      "No Lean declaration on this page" instead of the jump it gave before; on the parent the tab
      kept the old answer and jumped). `codesite` template: the probe's layout per project and a
      statement probe opened by its `#node=` URL (informal column, KaTeX, no error); project `stmt`
      (the statements fixture, built by the flow).
- [x] 9. Fork suites on `feat/code-site-statements` (`5af08881`): `lake build`, `lake test` exit
      0; `validate-test-blueprints.sh` (root venv copied, `UV_OFFLINE=1`): 6 failed, 115 passed,
      117 skipped (the baseline 112 / 114 plus the 3 new checks). The six, all on the written
      `preview_runtime_showcase`, none touching the code-site modules:
      `test_generated_slides_render_static_shell_and_rewrite_links`,
      `test_single_page_custom_graph_clients_use_generated_api_urls`,
      `test_graph_remains_interactive_after_variant_switch`,
      `test_external_declaration_docstrings_render_markdown`,
      `test_proof_uses_multiple_dependencies_loads_panel_previews`,
      `test_grouped_statement_and_proof_uses_columns_align`. The harness materialised the
      showcase project's git dependencies in the fresh worktree (lean-vir, ProofWidgets, subverso,
      verso-slides, verso, Cli, illuminate, plausible, MD4Lean; small source fetches, no Mathlib).
      Merged into `sbs` (`c5918d6f`, tree equal to the branch); pushed `feat/code-site-statements`
      and `sbs` to `origin` only.
- [x] 10. Copies `/tmp/rok5-bp5`, `/tmp/noper5-bp5` moved to VersoBlueprint `c5918d6f` (manifest
      rev edited, the commit fetched from the local clone, `lake build VersoBlueprint vbp`, `lake
      exe vbp build --output _out/site --reproducible`).
- [x] 11. `t1b.sh codesite` with the new generator (the Rokicki copy's `vbp` at `c5918d6f`) on APFS
      clones of `/tmp/rok5-bp5`, `/tmp/noper5-bp5`, `/tmp/pnt7-bp5` and the statements fixture:
      PASS — Rokicki 42 expects (its probe's view `both`; edit, Lake build, regeneration) and the
      restricted case 8; Noperthedron 38 (`Cayley.cTab_err`'s statement from its blueprint), PNT 38
      (`first_fourier`'s from its attribute, `\R` from the TeX prelude), fixture 38 (`tex_thm` from
      the leanblueprint TeX); captures `/tmp/bp5-t1b-cs3/`. The statement probe is opened by
      choosing its view and clicking its node until the view opens (a `#node=` URL does not open a
      node outside the view shown on a large graph, and PNT's view change is slow).
- [x] 12. Main merged (`80a4351b`; conflicts with BP4c's shipped generator in `CodeSite.lean`
      (its `SiteGenerator.locate` and layout note kept with the statements and counts), the stub
      suite's imports, the lakefile's test table, the Sites chapter and the coverage lines: both
      sides kept); `purity-doc.py chapter`, `api-coverage.sh --update`; rebuilt `--wfail` with every
      test and product executable; own tests again: stub units 335 passed (with BP4c's
      `SiteGenerator`), engine `--auto-blueprint` 40 passed, fuzz targets PASS; static checks PASS.
- [x] 13. **Pins moved** (last step): the app generator's `generator/lake-manifest.json`
      VersoBlueprint `5c89fe5d` → `c5918d6f` (`scripts/generator-build.sh`, offline, packages from
      the Rokicki copy: PASS, `libideil_vbp.dylib` 53,652,048 bytes; run from a scratch layout on the
      statements fixture it renders the statement column); `/tmp/rok5`, `/tmp/noper5` VersoBlueprint
      `5c89fe5d` → `c5918d6f` (the copies' `.lake`, `_out` and `lake-manifest.json`, its time kept
      older than the site, swapped in at 19:18; `lake build VersoBlueprint vbp` in place is a
      no-op); verso `ea2e2ab3`, subverso `7202fb62` unchanged; the manual pins nothing of
      verso-blueprint; `/tmp/pnt7` has no VersoBlueprint. `t1b.sh nodeview` on the shared projects
      after the swap: PASS, 26 / 26 expects. `docs/PLAN-6.md` "Test projects" updated.
