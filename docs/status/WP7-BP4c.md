# WP7-BP4c status: the blueprint site generator shipped in the app

Branch `wt-bp4c` in `/Users/eric/Github/IDEIL-wt-bp4c`, from `769f5701`. Model: Opus. Spec: the task
brief (no block in `docs/PLAN-7.md`). Preconditions BP4, BP4b, LB2, EN9, PV3, TR9: markers present.
Scratch `/tmp/bp4c-*`.

## Plan

1. A Lake package `generator/` that requires the verso-blueprint fork at the pins the test projects
   use (VersoBlueprint `5c89fe5d`, verso `ea2e2ab3`, subverso `7202fb62`), populated offline from
   checkouts already on the machine; a missing pin stops with a message naming `--no-generator`.
2. Size: the static `vbp` against a library on the toolchain's shared runtime, as EN9 ships the
   engine; the choice recorded with the numbers.
3. IDEiL: the lookup (variable, the app's generator, the project's), the runtime check, the Graphviz
   note in the build message; tests (both Graphviz paths, the lookup order, the runtime check).
4. `scripts/bundle-app.sh`: the generator block, manifests, product checks, sizes.
5. Licences: every component in the generator and the assets it writes into sites; THIRD-PARTY,
   Credits, the Licences chapter, the licence texts.
6. A hidden GUI flow on the test bundle (no variable, no project-local VersoBlueprint).
7. Docs, FEATURES, decision file, BUGS; light gate; main merged.

## Steps

- [x] 0. Worktree, the two links, `.lake`, `manual/.lake`, `proofs/.lake` cloned (`leantex` at the pin
      `370b7f88` in all three).
- [x] 1. `generator/` (lakefile, manifest at the test projects' pins, toolchain); `ideil-vbp-lib`
      links `vbp`'s objects against the shared runtime: 53,608,560 bytes against the static `vbp`'s
      237,525,104; runs through `ideil-engine-rt`; the Rokicki site byte-identical to the static
      `vbp`'s. MD4Lean's wrapper recompiled with `-ffile-prefix-map` (no `/Users/` string left).
- [x] 2. `scripts/generator-build.sh` (offline fill, `--fetch`, `--pins`) and
      `tests/build/generator_build.sh` (PASS, 15 checks); a fill from scratch: 90 s, offline.
- [x] 3. `Ideil/Project/SiteGenerator.lean` (lookup, runtime check, `dotOnPath?`, `layoutNote`);
      `CodeSite.generator?` / `runGenerator` use it; `SiteOpen.note?` keeps the build message on a
      first open (`QA10-BP4c-02`). Stub tests `LeanTests/SiteGenerator.lean` (19 checks).
- [x] 4. `bundle-app.sh` BP4c block, `--no-generator`, `generator_problems`, the `bundle-codesite`
      flow; `build-manifest.py` records the pins; `product-check.sh` covers the library.
- [x] 5. Licences: 15 texts in `vendor/licenses/`, Credits, THIRD-PARTY, the Licences chapter.
- [x] 6. Test bundle (`--no-docs`) assembled; `generator_problems` empty, planted faults reported;
      `t1b.sh bundle-codesite` PASS (app 7, stand-in dot 7, no dot 7 expects); product bundle:
      product-check static PASS, provenance PASS. Sizes in the decision file.
- [x] 7. Docs (guide, Sites, environment), FEATURES rows, coverage, ledger, BUGS, API pages,
      decision file.
