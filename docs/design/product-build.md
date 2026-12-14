# The product build and the test build

IDEiL's suites drive the real app through environment variables: a step script for the GUI, a file of injected
input, a program that receives the URLs IDEiL opens, the terminal panel's shell, a screenshot and a timed
close, background instances, the programs IDEiL runs as its engine worker, viewer window, blueprint generator
and kernel checkers, the trust store, faults to inject. In a shipped app the same variables would let any
process of the user that can set the environment of a later launch (`launchctl setenv`) run a program of its
choice whenever IDEiL opens a link or a Lean file, switch workspace trust off, or drive the UI from a file. So
IDEiL is built in two flavours from one tree: the **product**, which honours no test hook and does not contain
their names, and the **test build**, which every suite runs.

The parts:

- `Ideil/Rt/TestHooks.lean`: the hooks (`Hook`), the table they are read through (`table`, `get`), and what
  depends on whether a table is installed (`isTestBuild`, `trustOffAllowed`, `titleMark`).
- `Ideil/Rt/TestBuild.lean`: the only module that names the hooks' variables (`envName`), and `install`.
- The roots: `Main.lean`, `IdeilGui/Main.lean`, `EngineTestMain.lean` (test build) and `ProductMain.lean`,
  `IdeilGui/ProductMain.lean`, `EngineProductMain.lean` (product); the shared bodies in `Ideil/Cli.lean`,
  `IdeilGui/Entry.lean` and `EngineMain.lean`.
- `lakefile.lean`, "Two builds of one tree": the executables and the C test objects (`ideil_gui_hooks_a`) with
  their inert stand-ins (`c/ideil_gui_nohooks.c`).
- `scripts/product-check.sh` (`names`, `static`, `launch`) and `scripts/bundle-app.sh` (`--flavour`).

The security row is `docs/SECURITY.md` S-12. The hooks and their variables are listed for testers in
`docs/QA-GUI.md` and the user guide's environment page (`manual/Manual/Guide/Environment.lean`).

## The problem

1. Every test hook must be absent from the shipped app: not merely ignored at run time, but not readable at all,
   so that no code path, present or future, can honour one.
2. The suites must run the real app's code, not a copy, with the hooks working.
3. A forgotten hook must be found by a check, not by review: a new raw read of an `IDEIL_` variable in product
   code, or a hook's name in a shipped binary, must fail.
4. The cost must stay small: the whole library must not be compiled twice.

## The design

### Hooks are read through one table

Every hook is a constructor of `Ideil.Rt.TestHooks.Hook` (the GUI's step script, demonstration, shots and their
options, timed close, unfocused drawing, injected input, background instances, the URL program, the terminal
panel's shell and its arguments, the sub-point test shifts, the Library catalogue, the worker program, the
viewer program, the blueprint generator, the trust store, the checker toolchain, the dialog switch, the web
tab's test page and its handling of other sites, the documentation base, a delay of the goals answer, the status
bar's default, crash-port inheritance, the trust suites' gate hole and spawn log, injected faults and a faked
worker memory reading). Code reads a hook only through `TestHooks.get : Hook → IO (Option String)` (and `flag`,
`nat`, `holeOpen`), which reads `TestHooks.table`, an `IO.Ref (Option Table)` that is `none` unless the root
installed one.

`Ideil.Rt.TestBuild` is the only module that names the variables (`envName`: `IDEIL_GUI_SCRIPT`,
`IDEIL_GUI_INJECT`, `IDEIL_OPEN_URL`, `IDEIL_SHELL`, `IDEIL_TRUST`, `IDEIL_TOOLCHAIN`, `IDEIL_WORKER_EXE`,
`IDEIL_FAULT`, …). The test build's roots import it and call `install` before anything else, which fills the
table with reads of the real variables. The product's roots do not import it. So in the product every `get` is
`none`, the variables' names are not in the binary, and the trust records are the settings folder's own:
`trustOffAllowed` is `isTestBuild`, so `IDEIL_TRUST=off` is honoured only in the test build, and the product
reads no trust hook at all. A new hook is one constructor in `TestHooks` and one line in `TestBuild`, and exists
in the test build only.

The table is fail-safe: no table, no hook. The variables of the hooks are also kept out of the terminal panel's
shell in the test build (`TestHooks.names`).

A test build with a hook set, or with trust switched off, ends its window and terminal titles with
` — test mode` (`TestHooks.active`, `titleMark`; the trust hook counts only when it is `off`, the status bar's
default not at all, since every suite sets them).

### The executables

| Product | Test build | Root of the product / test build |
|---|---|---|
| `ideil-product` (shipped as `ideil`) | `ideil` | `ProductMain.lean` / `Main.lean` |
| `ideil-gui-product` (shipped as `IDEiL.app/Contents/MacOS/IDEiL`) | `ideil-gui` | `IdeilGui/ProductMain.lean` / `IdeilGui/Main.lean` |
| `ideil-engine` (the engine program every build starts as its worker) | `ideil-engine-hooks` (for the tests of the engine's own faults; never bundled) | `EngineProductMain.lean` / `EngineTestMain.lean` |

The executables the suites run keep the short names (`ideil`, `ideil-gui`): the scripts and the harnesses
call `.lake/build/bin/ideil(-gui)` with hooks set, and a product binary in their place would ignore the
hooks and sit until a timeout. The shipped binaries carry the product under the bundle's names either way. The
two flavours share every module and every other object; the second build costs the links.

### The C side

The GUI's C and Objective-C test objects (in-process input `c/ideil_gui_inject.m`, `c/ideil_gui_inject2.m`,
`c/ideil_gui_inject3.m`, wheel lines `c/ideil_gui_wheelinj.c`, background and watched instances
`c/ideil_gui_bg.m`, `c/ideil_gui_watch.m`, the scripted GUI's page queries `c/ideil_gui_webtest.m`, and whether a
step script runs `c/ideil_gui_testhooks.c`) form the archive `ideil_gui_hooks_a`, linked into `ideil-gui` only.
`ideil-gui-product` links `c/ideil_gui_nohooks.c` in its place: one stand-in per entry point the shared code
calls, each doing nothing and reading no environment variable. The two pointer helpers that are not hooks live in
`c/ideil_gui_ninput.m` (AppKit), and the focused look of a scripted run is decided in Lean
(`IdeilGui.Native.windowFocused`), so no shared object reads a hook.

### Bundles

`scripts/bundle-app.sh` builds the product by default into `dist/`; `--flavour test` assembles the test bundle
into `dist/test/`; `--test` and `--test-only` mean the test bundle and its checks (they need the hooks); `--dmg`
and `--install` refuse the test build. A product bundle is checked by `scripts/product-check.sh static` before it
is signed (`build-manifests.md` has the full order), and its `BUILD-INPUTS.json` records the flavour.

### The checks

- **`product-check.sh names`** (on the sources, without a build): every `"IDEIL_…"` string literal of the
  product's Lean sources (`Ideil/`, `IdeilGui/`, the root `*Main.lean` files, except `Ideil/Rt/TestBuild.lean`)
  and every `getenv("IDEIL_…")` of the product's C sources (`c/`, except the test objects' sources) is a
  variable the manual's environment page documents, and none is a test hook's. A new raw read of an `IDEIL_` variable
  fails until it is documented as the product's or made a hook.
- **`product-check.sh static`** (on built binaries or an app): no test hook's variable name in any binary's
  strings (the names read from `Ideil/Rt/TestBuild.lean`, from the test objects' `getenv` calls and from the
  names that the compiled test objects hold, as `scripts/c-symbols.txt` records them), no symbol of
  `Ideil.Rt.TestBuild`, no symbol that only the C test objects define (the archive's symbols less the
  stand-ins'), and every `IDEIL_` name in the binaries' strings documented. For an app it checks the GUI, the
  engine, the shared-runtime worker `ideil-engine-rt`, `libideil_engine.dylib` and, when present, the blueprint
  generator's `libideil_vbp.dylib`. `--selftest` requires it to find the hooks in the test builds and in a
  planted file, an undocumented name in a planted file, a documented hook's name that a test object holds in a
  form no `getenv` call of its source shows, and to pass the product build.
- **`product-check.sh launch`**: one launch of the app's executable under the GUI lock, in a scratch home, on a
  copy of `tests/fixtures/ok.lean`, with every test hook set (a step script that shoots and quits, a shot and a
  timed close, a background instance, injected input, a URL program, a shell, `IDEIL_TRUST=off`). After 8 s it
  must still run, have written no PNG, have said nothing of a background instance, and have started no engine
  (trust stays on, the file is not trusted); then it is quit by its pid. `--control` runs the same launch on a
  test bundle as a hidden instance and expects the hooks to work.

`scripts/accept.sh` runs `product-static` and `product-launch` as rows of its table; every other suite, the
bundle test and the menu check run on the test build.

### What the environment still decides in the product

By design, and listed in `docs/SECURITY.md` S-12: where the settings folder is (and so the trust records:
`IDEIL_HOME`, `IDEIL_CONFIG`, `HOME`), which folder is IDEiL's toolchain (`LEAN_SYSROOT`, `ELAN_HOME`), the
content shown in the web view (`IDEIL_DOCS`, `IDEIL_BOOKS`, `IDEIL_SOURCE`), and `PATH` for programs started by
name (`git`). Whatever the toolchain folder, a second checker's verdict is taken only from the program whose
size and SHA-256 the build recorded (`second-checker.md`), and the worker loads the toolchain's runtime libraries
only when they are the build's. Diagnostics that neither drive the UI nor run a program (trace and log switches)
are the product's and documented.

### Not to be confused: the shell's `Hooks`

`Ideil.UI.Hooks` (`Ideil/UI/App/Shell.lean`) is unrelated to test hooks: it is the record of extension points
through which the engine integration (`Ideil.UI.EngineBridge`) plugs into both shells' loops: `onOpen` (once
before the first frame), `poll`, `pollGoals` and `pollSymbols` (every tick, about every 100 ms, each given the
current `State` and returning engine updates to merge), `onDocChanged`, `onSaved` (returning updates, so a save
can show `check: pending` in the same frame), `onRestart`, `onBuild`, `onBlueprint`, `onDocSwitched` and
`onQuit` (in the `finally` after the terminal is restored, since an engine's shutdown may wait briefly). None of
them may block; long work goes to background tasks.

The reducer emits no command for cursor moves. `poll` and `pollGoals` receive the `State`, and the bridge
compares the cursor and an op counter with the key of the last goals request (`Ideil/UI/EngineBridge.lean`,
"Cursor moves"). That keeps the reducer unchanged and covers moves from any source: keys, Undo, paste, opening
the goals pane. The terminal editor's `main` ends with `IO.Process.exit` (`Ideil/Cli.lean`), so that an
elaboration still running on another thread (a long `#eval`) does not hold the process open after quit.

## Alternatives considered

- **The product keeps the names `ideil` and `ideil-gui`, the test build gets new ones.** The usual convention,
  but every script and harness that calls the short names with hooks set would then run a product binary that
  ignores them and waits until a timeout, silently. Rejected for the risk to the suites; the shipped binaries
  carry the product either way.
- **A Lake option or a generated flavour module compiled into the library.** The hook names would sit in modules
  both builds share, or the whole library would be compiled twice. Rejected.
- **A C flavour object that answers `getenv` for Lean** (`@[extern]`). Every executable that links the library
  would need one of two objects, and the names would move into C. Rejected for the Lean table, which fails safe
  and keeps the names in one Lean module.
- **Linking the injection objects into the product with their hooks dead** (`-dead_strip`). The variable names
  would stay unless the linker stripped them, and the check would depend on the linker. Rejected for moving the
  two production helpers out and linking stand-ins.
- **Treating `IDEIL_TRUST=off` in the product as "fail closed with no store".** Rejected: the product reads no
  trust hook at all, so the settings folder's records decide, as for any user.
- **A `Cmd.cursorMoved` from the reducer** for the goals request. Every source of a cursor move would have to
  emit it. Rejected for handing the state to `poll`.

## What is tested and what is proved

- `LeanTests/ProductBuild.lean` (run from `LeanTests/Gui.lean`): with no table every hook reads `none` whatever
  the environment holds, no step script, the system's URL opener, the user's shell, `IDEIL_TRUST=off` treated as
  unset, no "test mode" in the title, no variable kept from the panel's shell; with a table the hooks read
  through it, `off` switches trust off, the title says "test mode", the hooks' variables stay out of the panel's
  shell; `TestBuild.envName` names every hook once with an `IDEIL_` variable; the worker, the viewer, the
  generator and the trust store come from the hook table in a test build and from IDEiL's own choices without
  one.
- `scripts/product-check.sh names`, `static`, `launch`, each with its self-test or control.
- `tests/engine/run.sh`: the shipped engine honours no fault variable, and a checker that is not the build's
  gives no verdict.
- Proved: `mode_product_ne_off` in `proofs/IdeilProofs/UI/TrustPolicy.lean`: `TrustMode.of` with the product's
  two values (trust on by default, `off` not honoured) is never `off`, for any value of the trust variable and
  of the settings folder. That the product passes those values, and the override `Ideil.Project.Trust.mode`
  reads first (set by unit tests only), are outside the theorem; they are tested, not proved.

## Known limits

1. **The environment still decides some things in the product** (the settings folder, the toolchain folder, the
   web content folders, `PATH`), as listed above and in `docs/SECURITY.md` S-12.
2. **The static check reads the hooks' names as text**: the string literals of `Ideil/Rt/TestBuild.lean`
   (`LeanTests/ProductBuild.lean` checks that `TestBuild.envName` writes each hook's name as such a literal),
   the C test objects' `getenv("IDEIL_…")` calls, and every `IDEIL_` name that a compiled test object holds as
   ASCII text (the `E` lines of `scripts/c-symbols.txt`, which the reach gate holds to the built objects). So a
   name that a test object's source spells in another form (two literals that the compiler joins, an
   Objective-C literal, a literal kept in a variable) is found; the self-test plants one. Not found: a name that
   a test object builds at run time or holds only in UTF-16 (an Objective-C literal with a character outside
   ASCII), which the binaries' check (`grep -aoE`, ASCII text) would not see either; the archive's symbols are
   compared besides. A product variable that a test object names in a message counts as a hook's name, and the
   check then fails on the product: a false alarm, not a hook missed. The same holds for the product's own
   objects: a read of the environment whose name the product builds at run time passes every rule, as no rule
   lists such reads (no reach rule over the compiled code lists them). The product's
   Lean code reads the environment with a name that is not a literal at the call in three places, each
   with literal names in fact: `Supervised.envNat` (each caller passes a literal), `CodeSite`'s
   `replaySecondsVar` (a constant) and the GUI probe's `$NAME` (`IdeilGui/Probe.lean`, which only a step
   script reaches, and the product runs none); its C and Objective-C code calls `getenv` with literals
   only. A new such read is found by review, not by a check.
3. **The launch check covers one launch with the hooks set**, for 8 s; it shows that those hooks did not take
   effect, not that no other path could.
4. **"Test mode" is in the native window title**, which the unified title bar hides; it shows in the Window menu,
   Mission Control, with `IDEIL_TITLEBAR=native`, and in the terminal's title.
