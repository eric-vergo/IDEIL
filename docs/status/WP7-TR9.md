# WP7-TR9 status: product build without test hooks, and a test build (SECURITY S-12, decision 15)

Branch `wt-tr9` in `../IDEIL-wt-tr9`, from `f9f78c30`. Model: Opus.

## Plan

1. Lean: `Ideil.Rt.TestHooks` (the hooks as an enumeration, read through a table that is empty unless a
   test root installs one; the trust-all value honoured only then; the "test mode" title mark) and
   `Ideil.Rt.TestBuild` (the only module that names the hook variables; installs the table). Every hook
   read goes through `TestHooks.get`: `App/Files.lean` (`openUrl`), `App/Terminal.lean` (the shell and
   its arguments), `IdeilGui/Script.lean` (script, demo), the GUI entry (shot, quit), `Raylib.lean`
   (shot canvas / folder, the unfocused look), `Project/Trust.lean` (`IDEIL_TRUST=off`).
2. Roots: the executables' bodies move to `Ideil/Cli.lean` and `IdeilGui/Entry.lean`; thin roots
   `Main.lean` / `IdeilGui/Main.lean` (test build: install the table) and `ProductMain.lean` /
   `IdeilGui/ProductMain.lean` (product). Lake: `ideil`, `ideil-gui` stay the test build (every suite
   and harness unchanged); `ideil-product`, `ideil-gui-product` are the product.
3. C: the product links none of the hook objects (`inject*.m`, `wheelinj.c`, `webtest.m`, `bg.m`,
   `watch.m`, the new `testhooks.c`) but `c/ideil_gui_nohooks.c` (inert stand-ins); the two pointer
   helpers that were not hooks leave `inject.m` for plain C over GLFW (`c/ideil_gui_pointer.c`);
   `titlebar.m` loses its hook reads (the focused look of a scripted run is decided in Lean).
4. `scripts/bundle-app.sh`: product by default, `--flavour test` / `--test` the test build in
   `dist/test`; `--dmg` and `--install` refuse the test build; the OFL check of Credits.html.
   `scripts/product-check.sh`: `static` (no hook name in the shipped binaries' strings, no hook object
   linked, with a self-test on the test build) and `launch` (one launch under the GUI lock with every
   hook set: none takes effect; quit by pid).
5. `accept.sh`: both bundles assembled; rows `product-static` and `product-launch`; the suites, the
   bundle test and the menu check on the test build; the TR8, FE2 and TR5 blocks kept in order.
6. Tests, docs (decision file, guide, architecture, QA-GUI, FEATURES, PURITY, SECURITY S-12, BUGS),
   gates, main merged.

## Steps

- [x] 1. Lean hook table and reads (`40916dae`)
- [x] 2. Roots and Lake targets (`40916dae`)
- [x] 3. C objects (`40916dae`): product binaries hold no hook name (`strings`), no test object
- [x] 4. bundle-app.sh, product-check.sh (`bb02c46c`): product bundle and test bundle assembled
      (`--no-docs`, `/tmp/tr9-dist`, `/tmp/tr9-dist-test`); `static` PASS on the product, FAIL on the
      test bundle and on the parent's shipped binaries (19 names); `launch --control` PASS on the test
      bundle (hidden); `launch` PASS on the product, once, under the GUI lock (quit by pid, exit 143)
- [x] 5. accept.sh (`f6b6369c`): both bundles, rows `product-static`, `product-launch`; not run (end batch)
- [x] 6a. Tests (`LeanTests/ProductBuild.lean`), docs, ledgers, API pages
- [x] 6b. Gate: first `qa.sh --quick` failed only `docs` (a `{name}` of a module the manual does not import);
      fixed. Main merged twice (FE9, TH3; then BP3, FE9b; BUGS rows of both sides kept), generated files
      regenerated, rebuilt with `--wfail` and every test executable and both product executables;
      `product-check.sh static --selftest` PASS, `static` PASS on `ideil-gui-product`, `ideil-product`,
      `ideil-engine`; final `qa.sh --quick`: QA PASS (422 s; engine-unit passed on its retry; gui stub
      3746 passed)

Not run (end-of-round batch): `accept.sh` with its new rows `product-static` and `product-launch` and the
moved rows (bundle test and menu check on `dist/test/IDEiL.app`); `bundle-app.sh --test`'s two launches on the
test bundle; `mac-smoke.sh`, the golden suite, `gui-smoke.sh`.

## Resume notes

- Scratch: `/tmp/tr9-*` logs only (the bundles in `/tmp/tr9-dist*` and the launch folders were removed).
