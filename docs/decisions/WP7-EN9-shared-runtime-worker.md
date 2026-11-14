# WP7-EN9: the shared-runtime engine worker (Lake's plugins loaded, verified, with fallback)

Status: accepted (round 7, package EN9). The owner's decision 77 (2026-11-13): "Ship it, verified,
with fallback". Follows `docs/decisions/WP7-EN7-worker-memory.md` section 3 (the prototype and its
measurements) and closes `QA10-EN7-03` and `QA10-EN5b-02`.

Machine: M2 Ultra (`Mac14,14`), 24 cores, 64 GB, shared with twenty or more other agents; every
timing below was taken under the machine-wide timing lock with the one-minute load average beside
it. Test copies `/tmp/rok5-en9` (Rokicki with its Verso blueprint) and `/tmp/pnt7-en9`
(PrimeNumberTheoremAnd), APFS clones, removed afterwards. The end-of-round batch re-measures on a
quiet machine with the commands named here.

## 1. What ships

| File in the bundle | What it is |
|---|---|
| `Contents/MacOS/ideil-engine-rt` | the launcher, `c/ideil_engine_rt.c`: plain C, linked against `libSystem` only, no rpath (34 KB) |
| `Contents/Frameworks/libideil_engine.dylib` | the engine library: `ideil-engine`'s own objects linked as Lake links a plugin, against the toolchain's shared runtime, with `@rpath/…` install names, no rpath and the exported entry `ideil_engine_main` (`c/ideil_engine_entry.c`); 9.7 MB |
| `Contents/MacOS/ideil-engine` | the built-in engine, statically linked as before (186 MB): the fallback |

A supervised engine starts

    ideil-engine-rt <toolchain>/lib/lean <bundle>/Contents/Frameworks/libideil_engine.dylib --serve …

The launcher `dlopen`s `libleanshared.dylib`, `libleanshared_1.dylib`, `libleanshared_2.dylib`,
`libInit_shared.dylib` and `libLake_shared.dylib` from the given folder by absolute path, with
`RTLD_GLOBAL`, then the engine library, and calls its entry with the worker's arguments. The engine
library's references to the runtime are install names (`@rpath/libleanshared.dylib`, …), which
dyld binds to the copies already loaded; the plugins Lake builds reference
`@rpath/libLake_shared.dylib` the same way and have no rpath of their own (`otool -l` of Verso's
libraries in Rokicki), so they bind to the same copies when the engine loads them. The worker knows
it may hand plugins to the import because the image that defines its Lean runtime is
`libleanshared.dylib` (`dladdr`, `Ideil.Rt.runtimeIsShared`); the built-in engine and the embedded
engine find their own executable there and leave the plugins out, as before.

The lakefile builds both as default targets (`ideil-engine-lib`, `ideil-engine-rt`), so every
suite runs the shared-runtime worker by default; `IDEIL_WORKER_RUNTIME=builtin` runs the built-in
engine (the suites' fallback runs, and a user's way out).

## 2. How the worker finds the toolchain's libraries

The toolchain lives under each user's own `ELAN_HOME`; PV3's bundle check refuses a `/Users/`
string in a shipped binary. The candidates, with the evidence:

| Way | Verdict |
|---|---|
| **A launcher that loads the libraries by absolute path, then the engine as a library** (chosen) | Works: a scratch test (`libB` referencing `@rpath/libA.dylib`, no rpath anywhere) loads after `dlopen("/abs/libA.dylib")` and fails without it ("no LC_RPATH's found"); the real worker loads all 14 plugins of a blueprint chapter (`lsof` of the worker: `libverso_*`, `libVersoBlueprint_*`, `libMD4Lean_*`, … mapped). The path is an argument from the supervisor, which has just checked those files; nothing is looked up through a search path; no user path is in any binary (`strings` of both files: no `/Users/`; PV3's `paths` check passes on the bundle). |
| An rpath to the toolchain built into the worker (EN7's prototype) | Rejected: the builder's home path in a shipped binary (PV3's check fails), and the wrong folder for every other user or `ELAN_HOME`. |
| The supervisor sets `DYLD_LIBRARY_PATH` / `DYLD_FALLBACK_LIBRARY_PATH` for the child | Rejected: under the hardened runtime a notarized build needs, dyld ignores `DYLD_*` variables unless the executable has `com.apple.security.cs.allow-dyld-environment-variables`, which also honours `DYLD_INSERT_LIBRARIES` (any process that can set the worker's environment could then inject code); the variables are inherited by everything the worker starts (the kernel checkers, `git`), and a search path finds whatever is there first instead of the file that was checked. |
| A copy of the runtime libraries in the bundle (`@executable_path/../Frameworks`) | Rejected: 190 MB more in the bundle; IDEiL would then distribute `libleanshared.dylib`, which carries GMP (section 7); and the owner's requirement is the installed toolchain's own runtime, which the projects' plugins were built against. |
| A run-time folder of links to the toolchain, named by a fixed rpath | Rejected: the rpath would have to name a fixed absolute place outside the signed bundle (for example under `/tmp`), which another local user could fill first. |
| Lake's `sharedLean` executables | Not available: Lake links an executable against the shared runtime only on Windows (`LeanExe.sharedLean`), and it would still need an rpath. |

## 3. The check

`Ideil.Engine.RuntimePins.buildPins` is a constant of the program: the name, size and sha256 of the
five libraries, computed while that module is compiled, by the `build_runtime_pins%` term, from the
toolchain whose `lean` compiles it (the same toolchain Lake links the engine library with), with
`/usr/bin/shasum`. Lake compiles the module again when the toolchain changes. `ideil-engine
--runtime-pins` prints them; the bundle's `--test` checks compare them with `BUILD-INPUTS.json`,
which records the same five files among the toolchain's key files (`scripts/build-manifest.py`,
`RUNTIME_LIBS`).

Before the first shared-runtime worker of a run, the supervisor compares the installed libraries
with the pins: sizes first, then (only when every size matches) the sha256 of each
(`c/ideil_rtcheck.c`: CommonCrypto, 1 MiB at a time). The verdict is kept with each file's path,
size and modification time; a later engine stats the five files and reuses it while they are
unchanged.

Cost (`ideil-engine --runtime-check`, five processes, load 15-22): the first check 87.8, 88.7, 88.0,
91.3, 89.1 ms; the kept verdict 0.0 ms each time. Per tab after that: five `stat` calls.

The check is a guard against running the engine on another build of the runtime (a locally built
toolchain named 4.35.0, a damaged download), whose data layout or symbols could differ in ways no
message explains. It is not a security boundary: whoever can change files in the user's toolchain
can change `lean` and `lake` too, and the window between the check and the launcher's `dlopen` is
not closed.

## 4. The fallback

| Case | What the user sees |
|---|---|
| a library missing, or of another size or hash | the built-in engine; once per run, on the message line: `leanprover/lean4:v4.35.0 (<folder>): the runtime library libLake_shared.dylib is not the one IDEiL was built with (16736 bytes, IDEiL's build had 11274320); using IDEiL's built-in engine: Lake's plugins are not loaded, so files that import precompiled packages (Verso documents, blueprints) check slower` |
| the launcher or the engine library not beside the program | the same, with "IDEiL's shared engine (ideil-engine-rt, libideil_engine.dylib) is not installed beside <folder>" |
| the launcher cannot load a library that passed the check (exit 70 before `hello`) | that file's engine switches to the built-in engine with its current text (`Supervised.Fallback`: started only after the failed worker's requests were failed, so no answer of the new worker is lost; `waitIdle` waits for it), the message says "the shared runtime did not load (<dyld's reason>)", and the rest of the run uses the built-in engine |
| `IDEIL_WORKER_RUNTIME=builtin` | the built-in engine, no message |
| a crash in a plugin | that file's worker exits; the supervised engine reports it and the bridge replaces it as it replaces any worker that died, the document keeping its diagnostics (EN6) |

The fallback elaborates such files as before EN9: the same diagnostics, the precompiled packages
interpreted. One exception, Lean's own: an elaborator whose code calls a function only the
package's compiled code defines cannot be interpreted, and Lean aborts the process (`lean` without
the plugin does the same); in the built-in worker that ends the worker (`QA10-EN9-01`).

## 5. Entitlements a notarized build would need

Nothing is signed differently now (the bundle stays ad hoc). A notarized build needs the hardened
runtime on every executable, and then:

* **`ideil-engine-rt` (the worker process), alone: `com.apple.security.cs.disable-library-validation`.**
  Library validation lets a hardened process load only code signed by Apple or by its own team.
  The worker loads the installed toolchain's runtime libraries, which are signed ad hoc by the
  linker (`codesign -dv`: `flags=0x20002(adhoc,linker-signed)`), and the project's plugins, which
  Lake builds on the user's machine, signed the same way. No design that loads unsigned project
  plugins avoids this entitlement.
* Nothing else for it: no `allow-dyld-environment-variables` (no `DYLD_*` variable is used: the
  supervisor starts the launcher with every `DYLD_` variable removed, `SharedRuntime.loaderEnv`, and
  the launcher refuses to run when one is set, exit 70), no
  `allow-jit` or `allow-unsigned-executable-memory` (Lean's interpreter does not generate machine
  code; every page of code comes from a signed file), no `disable-executable-page-protection`.
  Entitlements belong to an executable, not a library, which is one more reason for a launcher of
  its own: `libideil_engine.dylib` is signed with the app's identity and loaded by it.
* **The GUI app (`Contents/MacOS/IDEiL`) needs none of them**: it never loads the toolchain's
  libraries or a plugin (its Lean runtime is linked statically, and its embedded engine, not the
  default, leaves plugins out); it only starts the worker as a child process, which no entitlement
  governs. The built-in `ideil-engine` needs none to run, but it loads a project's `dynlibs`
  (`--load-dynlib`) as it did before EN9, and a notarized build that keeps that would need the same
  entitlement on it.
* A library carrying the quarantine attribute (a toolchain unpacked from a browser download) is
  refused by Gatekeeper in a hardened process; the launcher then exits 70 and the built-in engine
  takes over with the message (section 4).

## 6. The start rule for projects with precompiled libraries

EN5b ruled that a project with precompiled libraries never starts a later file from the project
record; EN7 relaxed it for engines that cannot load plugins. With the shared-runtime worker the
two candidates are: the full lookup for such a project's files (EN5b's rule), or a quick start from
the record followed by one restart when the file's late answer lists plugins.

Measured with `ideil-engine-test --lake-reuse-probe --late --serve-precompiled false|true` on
`/tmp/rok5-en9` (one process opens the files in turn as tabs, acting on each late answer as the
bridge does), three interleaved rounds of four files: `RokickiConstant/Defs.lean` first (the full
lookup fills the record), then the blueprint chapter `PartialSums.lean`, the math file `Chi4.lean`
and the chapter `Introduction.lean`. Milliseconds from the open until the file is checked:

| Round (load) | rule | PartialSums (chapter) | Chi4 (math) | Introduction (chapter) |
|---|---|---|---|---|
| 1 (15-33) | full lookup | 15,812 | 41,650 | 27,237 |
| 1 | quick start + restart | 59,082 (restarted) | 30,103 | 20,612 (restarted) |
| 2 (26-39) | full lookup | 30,609 | 14,162 | 8,564 |
| 2 | quick start + restart | 13,419 (restarted) | 6,447 | 4,714 (restarted) |
| 3 (22-27) | full lookup | 10,709 | 5,749 | 3,661 |
| 3 | quick start + restart | 16,414 (restarted) | 4,779 | 5,705 (restarted) |

Every chapter's quick start was restarted (its late answer lists the 14 plugins and the blueprint
library's own options), and in the functional runs before these a chapter's quick start showed 7
wrong errors (the math library's options) until the restart. On the quietest round the restart
cost a chapter 1.5-2 s over the full lookup (the import done twice), while a math file gained about
1 s; under heavier load the lookup's own time dominates and the numbers scatter (a single
`setup-file` took 3-22 s).

**Decision: the full lookup stays** for a precompiled project's files when the worker loads
plugins (EN5b's rule; `startSetup (servePrecompiled := !hostsPlugins)` as EN7 left it). A quick
start saves a math file about a second and costs every chapter more than that, and shows wrong
diagnostics on a chapter until it restarts. The finer rule EN7 suggested (serve from the record
unless the file's library is one whose files listed plugins, kept per source folder) would give
the math files their quick start without touching the chapters; it is left for a later package.
`createSupervised (servePrecompiled? := …)` takes either rule, for the probe.

## 7. GMP, for the release audit (not decided here)

| Binary | GMP in it |
|---|---|
| `libideil_engine.dylib` (the shared-runtime worker's code) | none (`nm`: no `__gmpz_*` symbol); its big-number calls go to the toolchain's `libleanshared.dylib` |
| the toolchain's `libleanshared.dylib` (the user's own installation, not in the bundle) | GMP, statically linked into it by the Lean release (`nm`: `___gmpz_init` and 45 more exported) |
| `ideil-engine` (the fallback), `IDEiL` (the GUI), `ideil` (the terminal editor) | GMP statically linked, as before |

So the worker now runs on the user's installed copy of GMP, inside the Lean release's library, and
IDEiL does not distribute that copy. That does not settle the open LGPL question: the three other
binaries still carry GMP statically, as `docs/THIRD-PARTY.md` records. One new point for the audit:
the LGPL's aim that a user can run the program with a modified library meets the pin, which makes
IDEiL refuse a changed `libleanshared.dylib` for the shared-runtime worker; IDEiL still runs with
it, through the built-in engine and its own static GMP.

## 8. Measurements

### A blueprint chapter with its plugins

`scripts/elab-parity.sh --runs 3` on `/tmp/rok5-en9`, `blueprint/RokickiBlueprint/PartialSums.lean`,
with `--lean-arg --plugin=…` for each of the 14 plugins `lake setup-file` lists for the chapter, so
that both `lean` columns load them as Lean's server does; the engine's column is the whole
`ideil-engine --engine supervised --diags` run, Lake's lookup included (load 8.70-20.14):

| Worker | `lean` server mode, plugins (wall) | engine (wall) | ratio (pairs) | engine user + sys | peak RSS lean / engine | diagnostics |
|---|---|---|---|---|---|---|
| shared-runtime (default) | 7.44 s (7.17-9.00) | 8.61 s (8.25-8.77) | 1.16 (1.11) | 12.25 s | 3,357 / 3,363 MB | same, 0 errors |
| built-in (fallback, as before EN9) | 7.75 s (7.09-8.75) | 25.99 s (25.46-27.64) | 3.35 (3.35) | 30.00 s | 3,359 / 3,360 MB | same, 0 errors |

The shared-runtime worker checks the chapter within 1.2x of Lean's server, the difference being
the lookup (`lake setup-file` and `lake env`, which VS Code's server pays too); the built-in engine
takes 3.35x, as EN7 measured. The plugin fixture of the engine suite shows the plugins really run:
`#plug_mode` answers `native 42` in the default worker, as `lean --plugin` does.

### EN7's memory and time gate, before and after

`scripts/elab-parity.sh --runs 3 --gate /tmp/pnt7-en9` on the three large files; "before" is the
built-in worker (`IDEIL_WORKER_RUNTIME=builtin`: the statically linked `ideil-engine`, the worker of
the parent commit), "after" the shared-runtime worker; the baseline `lean` with the server's and
the project's options (load 9.9-31.0 through both runs):

| File | before: wall ratio (pairs) | after: wall ratio (pairs) | before: user + sys ratio | after | before: RSS ratio | after | diagnostics |
|---|---|---|---|---|---|---|---|
| `Wiener.lean` | 0.87 (1.10) | 1.12 (1.40) | 1.13 | 0.99 | 1.00 (3,094 MB) | 1.00 (3,096 MB) | same, both |
| `IEANTN/Erdos392.lean` | 0.95 (0.93) | 1.11 (0.96) | 1.10 | 1.25 | 1.00 (4,582 MB) | 1.00 (4,583 MB) | same, both |
| `IEANTN/ZetaAppendix.lean` | 1.36 (1.36) | 0.98 (0.97) | 1.28 | 1.10 | 1.00 (4,017 MB) | 0.99 (4,013 MB) | same (16 errors), both |

Memory is unchanged (every RSS ratio 0.99-1.00, against EN7's 1.00). The wall ratios moved both
ways with the load, on both sides: the gate's 1.1x wall limit failed once before (ZetaAppendix,
1.36) and twice after (Wiener 1.12, Erdos392 1.11, whose pairs ratios are 1.40 and 0.96); single
`lean` runs ranged from 22.9 to 54.7 s on one file in the same stretch. Nothing in these numbers is
attributable to the worker's runtime: the same objects run, only the runtime's linkage differs.
The end-of-round batch re-runs the gate on a quiet machine.

## Defaults taken, pending the owner's review

1. The worker finds the toolchain through a launcher that loads its libraries by absolute path
   (section 2); the bundle keeps the static built-in engine as the fallback (186 MB).
2. The check runs in the supervisor before the first shared-runtime worker of a run and is kept
   per library state; it compares sizes, then sha256 (section 3).
3. The fallback message appears once per run, on the message line, and names the toolchain and
   its folder, the problem, and what is lost (section 4); there is no other mark of which worker
   runs (the engine label is unchanged).
4. A launcher that cannot load the libraries switches that file, and the rest of the run, to the
   built-in engine.
5. `IDEIL_WORKER_RUNTIME=builtin` is a documented variable (User Guide, Environment Variables),
   not a test hook: it is the user's way back to the built-in engine.
6. The start rule (section 6).
