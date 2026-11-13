# WP7-TR9: a product build without test hooks, and a test build

SECURITY S-12, decision 15. The suites drive the real app through environment variables (a step
script, injected input, a URL program, the terminal panel's shell, shots and a timed close, background
instances, `IDEIL_TRUST=off`). In the shipped app the same variables let a process of the same user
that can set the environment of a later launch (`launchctl setenv`) run a program whenever IDEiL opens a
link, or drive the UI from a file.

## Decision

Two builds of one tree, chosen at the root module and at the link:

- **Lean.** Every hook is read through `Ideil.Rt.TestHooks.get : Hook → IO (Option String)`, which
  reads a table that is empty unless the root installed one. `Ideil.Rt.TestBuild` is the only module
  that names the hooks' variables; the test roots (`Main.lean`, `IdeilGui/Main.lean`) import it and
  call `install` first; the product roots (`ProductMain.lean`, `IdeilGui/ProductMain.lean`) do not
  import it. The executables' bodies moved to `Ideil.Cli` and `IdeilGui.Entry`, shared by both roots.
  `IDEIL_TRUST=off` is honoured only in the test build (`TestHooks.trustOffAllowed`); the product
  treats it as unset, so the settings folder's trust records decide. `IDEIL_TRUST=<file>` (a trust
  store) is honoured by both.
- **C.** The product links `c/ideil_gui_nohooks.c` (inert stand-ins) in place of the archive
  `ideil_gui_hooks_a` (`inject.m`, `inject2.m`, `inject3.m`, `wheelinj.c`, `bg.m`, `watch.m`,
  `webtest.m`, the new `testhooks.c`). The two pointer helpers that were not hooks
  (`ideil_gui_frame_changed`, `ideil_gui_pointer_now`) left `inject.m` for plain C over GLFW
  (`c/ideil_gui_pointer.c`), and `titlebar.m` lost its two hook reads: the focused look of a scripted
  run is decided in Lean (`IdeilGui.Raylib.windowFocused`). No Objective-C was added; three
  Objective-C files only lost lines.
- **Names.** The Lake executables the suites run keep their names and are the test build (`ideil`,
  `ideil-gui`); the product is `ideil-product` and `ideil-gui-product`, which `scripts/bundle-app.sh`
  ships under the bundle's names (`IDEiL.app/Contents/MacOS/IDEiL`, `dist/ideil`).
- **Bundles.** `bundle-app.sh` builds the product by default into `dist/`; `--flavour test` builds the
  test bundle into `dist/test/`; `--test` and `--test-only` mean the test bundle and its checks (they
  need the hooks); `--dmg` and `--install` refuse the test build. A product bundle is checked by
  `scripts/product-check.sh static` before it is signed.
- **Checks.** `product-check.sh static`: no hook variable's name in the binaries' strings (the names
  read from `Ideil/Rt/TestBuild.lean` and the C test objects' `getenv` calls), no symbol of
  `Ideil.Rt.TestBuild`, no symbol only the C test objects define; a self-test on the test build and a
  planted file. `product-check.sh launch`: the product launched once under the GUI lock with every
  hook set; none may take effect; quit by pid. `accept.sh` rows `product-static` and
  `product-launch`; every suite, the bundle test and the menu check run on the test build.
- **Title.** A test build with a hook set (or trust off) ends its window and terminal titles with
  ` — test mode`.

## Alternatives

1. *The product keeps the names `ideil` / `ideil-gui`, the test build gets new ones.* The usual
   convention, but about forty scripts, the harnesses and every running package's own tests call
   `.lake/build/bin/ideil(-gui)` with the hooks set; after the switch a product binary would ignore
   them and sit until a timeout, silently. Rejected for the risk to the suites; the shipped binaries
   carry the product either way.
2. *A Lake option or a generated flavour module compiled into the library.* The hook names would sit
   in modules both builds share, or the whole library would be compiled twice. Rejected.
3. *A C flavour object that answers `getenv` for Lean (`@[extern]`).* Every executable that links the
   library would need one of the two objects; the names would move into C. Rejected for the Lean table,
   which is fail-safe (no table: no hook) and keeps the names in one Lean module.
4. *Linking `inject.m` into the product with its hook dead (`-dead_strip`).* The variable name would
   stay unless the linker stripped it; the check would depend on the linker. Rejected for moving the
   two production helpers out.

## Defaults taken, pending the owner's review

1. **Which variables are hooks.** The spec's set (`IDEIL_GUI_SCRIPT`, `IDEIL_GUI_INJECT`,
   `IDEIL_OPEN_URL`, `IDEIL_SHELL`, the background values, `IDEIL_TRUST=off`) plus what belongs to the
   same scripted-run family: `IDEIL_GUI_DEMO`, `IDEIL_GUI_SHOT`, `_SHOT_MS`, `_SHOT_DIR`,
   `_SHOT_CANVAS`, `IDEIL_GUI_QUIT_MS`, `IDEIL_GUI_UNFOCUSED`, `IDEIL_SHELL_ARGS`, `IDEIL_WATCH_*`,
   `IDEIL_GUI_LIVE_MARK`. Diagnostics that neither drive the UI nor run a program stay in the product
   (`IDEIL_GUI_TRACE`, `_LIVE_LOG`, `_SCALE`, `_REFRESH`, `_BATCH`, `IDEIL_WEB_TRACE`, …), as do the
   engine worker's fault injection (`IDEIL_FAULT`, `IDEIL_WORKER_RSS_FAKE`, in modules other packages
   own) and `IDEIL_WEB_EXTERNAL`, `IDEIL_WEB_TEST_URL`: listed for the overseer.
2. **"Test mode" is in the native window title**, which the unified title bar hides (it shows in the
   Window menu, Mission Control and with `IDEIL_TITLEBAR=native`), and in the terminal's title. Shown
   only while a hook is set, as the spec says.
3. **`IDEIL_TRUST=off` in the product means unset** (the settings folder's records), not "fail closed
   with no store".
4. **`bundle-app.sh --test` means the test bundle**, as the plan says, and keeps meaning "and run its
   checks", which its callers (mac-smoke, accept) rely on; `--flavour test` assembles without checks.
5. **The proofs package ships in `Contents/Resources/src`** (its Lean files, lakefile, toolchain and
   manifest), so that the "Proved Properties" chapter's source links resolve in the app.

## References

- `Ideil/Rt/TestHooks.lean`, `Ideil/Rt/TestBuild.lean`, `lakefile.lean` "Two builds of one tree".
- `scripts/product-check.sh`, `scripts/bundle-app.sh`, `scripts/accept.sh`.
- `LeanTests/ProductBuild.lean`.
- `docs/research/round7/SECURITY.md`, S-12.
