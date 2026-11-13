# WP7-BP4b status: the generated blueprint site, the parts of BP4's block still missing

Worktree `../IDEIL-wt-bp4b`, branch `wt-bp4b` (from `374c30a0`). Preconditions: BP4, BP3, BP13,
FX4 in `/tmp/ideil-merged/`.

## Steps

1. Read the brief, AGENT-RULES, BP4's status and decision, PLAN-7's BP4 block,
   AUTO-BLUEPRINT, BP2/BP10/BP13/FX4's records. Worktree set up (the two links; `.lake`,
   `manual/.lake`, `proofs/.lake` cloned; `leantex` at the pin).
2. Fork worktree `/Users/eric/Github/verso-blueprint/.worktrees/code-site-complete`, branch
   `feat/code-site-complete` off `sbs` `3fdb6b90` (the fork's `blueprint_harness create-worktree`,
   reference sync skipped; root browser venv copied in). Copies `/tmp/rok5-bp4b`,
   `/tmp/noper5-bp4b`, `/tmp/pnt7-bp4b`. Baseline sites from BP4's data
   (`/tmp/bp4b-scratch/base/`); time to a drawn graph before, headless Chromium, timing lock,
   load 47–52: Rokicki 0.64 s (full view, 87 nodes), Noperthedron 0.74 s (group view), PNT
   0.81 s (group view); switching to the full view: Noperthedron 3.71 s (805 nodes), PNT 2.25 s
   (2,866 nodes). `dot -Tdot` at generation (exploratory, load 40): Rokicki full 1.8 s,
   Noperthedron full 6.5 s, PNT full 5.5 s; group views under 1 s.
3. Fork `229a0186` graph views laid out at build time (`GraphRenderVariant.layout`, drawn with
   Graphviz's `nop2` engine; `vbp code-site --graphviz` / `--no-graph-layout`); `bb5a0298` the
   ego view (`#ego=<label>&k=<k>`, hops 1–3 in the page, the node view's "Neighbourhood" link).
4. IDEiL extractor (`AutoBlueprintCore`, format `ideil-autobp-2`): each declaration's constant
   occurrences from the module's `.ilean` (`Node.occurrences`), the hover of every mentioned
   constant per module (`ModuleOut.hovers`: signature and docstring, each printed with its own
   heartbeat budget); `CodeSite.dataJson` passes them on (`hovers` once per project). Script
   route on the copies: Rokicki 87 declarations, 1,519 occurrences, 433 hovers; Noperthedron
   805 / 15,466 / 1,630; PNT 2,866 / 77,219 / 7,330 (data 23 MB).
5. Fork: `018b99ff` `renderCodeDecl`, `f9e86b07` lexer/highlighter from recorded positions,
   `0f46d4bd` search entries (`Block.declSearch`), `f35d766e` generated sites' API entries
   (highlighted signature and source with hovers, Markdown docstrings, module docstrings,
   GitHub source link, neighbourhood link), `97b09407` layouts as raw text beside the graph
   data and the first view prerendered as SVG, `f6c9fd63` sidebar names wrap after dots.
   Search on the generated Rokicki site: `chi4_ne` → the declaration, `Chi4` → module and
   declarations, `nontrivial character` → docstring text (before: 0 results).
6. Fork `570a3440` the headline computed as on a Verso site (the solution imported from the
   project's build; `--no-comparator`): Rokicki's generated Project Stats card "Theorem 1.2
   rho_irrational, Proved, the standard axioms" (was "not compared"); generation 3.7 → 30 s
   (Mathlib import), only with a challenge. `a38480f3`, `6b46dac7` Lean test
   `BlueprintCodeSiteApi`; `e98d8ca7` neighbourhood links relative to the site root (pages
   have `<base href="./../">`); `d722d2e2` browser test `test_code_site_runtime.py` (6 checks,
   Chromium); `23288f19` MANUAL and schema. Fork `lake build`, `lake test` exit 0 (Comparator
   fixtures rebuilt without the artifact cache first).
7. Time to a drawn graph (headless Chromium, timing lock, load 10–17, external requests
   blocked; `/tmp/bp4b-scratch/ttg-*.txt`), median of three, before → after: first view drawn
   Rokicki 0.42 → 0.33 s (interactive 0.50 s), Noperthedron 0.43 → 0.33 s (0.48 s), PNT
   0.47 → 0.34 s (0.57 s); switching to the full view Noperthedron 3.58 → 0.55 s (805 nodes),
   PNT 2.28 → 1.07 s (2,866 nodes).
8. IDEiL: `LEAN_SYSROOT` for the generator (`CodeSite.sysrootOf?`); tests: `AutoBlueprint`
   (occurrences, hovers, the script route's occurrences), `CodeSiteUi` (occurrences and hovers
   in the data); FEATURES rows, the Sites chapter, the BP3 schema record; the `codesite` flow
   extended (build-time layout, ego view and hops, search, a hover in a source excerpt, back to
   the graph); `accept.sh` row `codesite` (not run here). `lake build --wfail` and every test and
   product executable built; `ideil-engine-test --auto-blueprint` 27 passed, `ideil-gui-test`
   4239 passed, 0 failed.
9. Fork browser suite (`validate-test-blueprints.sh`, root venv copied, `UV_OFFLINE=1`): 6
   failed, 112 passed, 114 skipped — the baseline's six (diffed), plus the six new checks.
   `codesite` flow on APFS clones of `/tmp/rok5-bp4b`, `/tmp/noper5-bp4b` (pin moved to the
   fork head, `lake build VersoBlueprint vbp`) and `/tmp/pnt7-bp4b`, generator the Rokicki
   copy's `vbp`: PASS — Rokicki 34 expects (with freshness) and the restricted case 8,
   Noperthedron 30, PNT passed its run; captures `/tmp/bp4b-t1b/`. The fork worktree's own
   `vbp` uses upstream verso (`304b8561`), whose pages have no theme control: the flows use a
   generator built in a test project (verso `ea2e2ab3`). `site-copy.sh` drops `.lake`, which a
   generated site needs, so the copies are `cp -c -R` clones.
10. Fork `feat/code-site-complete` merged into `sbs` (`5c89fe5d`, tree equal to the branch);
    pushed `feat/code-site-complete` and `sbs` to `origin` only.
11. Light gate (decisions 94/95): `lake build --wfail` and every test and product executable;
    `ideil-engine-test --auto-blueprint` 27 passed; `ideil-gui-test` 4407 passed (one run 4406 / 1
    failed under load, passed on the re-run); style, brand, purity, layer, local headers,
    feature coverage, API coverage, trust suites PASS; the manual's Sites and Blueprint guide
    modules built. `docs-coverage.sh` fails only on BP7's three rows from main (no section).
    Main merged (`077adca0`; `tests/gui/t1b.sh` header resolved keeping both).
12. **Pins moved** (last step): `/tmp/rok5`, `/tmp/noper5` VersoBlueprint `3fdb6b90` →
    `5c89fe5d` (copies rebuilt at the pin: `lake build VersoBlueprint vbp`, `vbp build
    --reproducible`; their `.lake`, `_out`, `lake-manifest.json` swapped in at 17:15; `lake
    build VersoBlueprint vbp` in place is a no-op); verso `ea2e2ab3`, subverso `7202fb62`
    unchanged; the manual pins nothing of verso-blueprint; `/tmp/pnt7` has no VersoBlueprint.
    `docs/PLAN-6.md` "Test projects" updated.

## Not run here (for the end batch)

- `bash scripts/accept.sh` (with the new `codesite` row) and `qa.sh --quick` (decisions 94/95).
- The generated sites in Safari; a machine without Graphviz (the page's layout path is covered
  by the fork's tests only); timings in IDEiL's WebKit (Chromium figures above).
