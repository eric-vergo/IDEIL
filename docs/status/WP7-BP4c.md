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

- [x] 0. Worktree, the two links, `.lake` and `manual/.lake` cloned.
