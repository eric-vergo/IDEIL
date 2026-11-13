# WP7-EN7: worker memory and CPU against `lean` in server mode; Lake's options and plugins

Status: accepted (round 7, package EN7). Findings SCALE-PNT-3 of `docs/research/round7/SCALE-PNT.md`,
the CPU lead of FE2's M11 run and `QA10-EN5b-02`; the yardstick is the owner's decision 55: `lean`
run with the language server's options, which is what VS Code does.

Machine: M2 Ultra (`Mac14,14`), 24 cores, 64 GB, shared with about twenty other agents throughout;
the one-minute load average is printed beside every timing, and every timing was taken under the
machine-wide timing lock. Test projects: APFS copies `/tmp/pnt7-en7` (PrimeNumberTheoremAnd at
`938912b`) and `/tmp/rok5-en7` (Rokicki with its Verso blueprint), removed afterwards. The
end-of-round batch re-measures on a quiet machine with `scripts/elab-parity.sh` and the commands
below.

## The yardstick

`scripts/elab-parity.sh` now measures against **`lean` as the language server runs it**: `lake env
lean -Dinternal.cmdlineSnapshots=false -DElab.inServer=true`, plus the project's own options (the
`options` of `lake --no-build setup-file`'s answer for the file, as `-D` arguments). That run is
the baseline of every ratio and of `--gate`; plain `lake env lean` (with the project's options) is
reported as the second column. `--gate` now also holds peak RSS within 1.1x of the baseline on the
three large files (this package's target).

Why the project's options belong in the baseline: Lean's file worker elaborates with them (it
merges `setup.options` into its options), and IDEiL's engines now do too (below). Without them the
baseline would elaborate a different file: on `Wiener.lean` plain `lean` reports two `sorry`
warnings that VS Code does not show, because the project sets `warn.sorry = false`.

## 1. A defect found on the way: Lake's options were never applied (`QA10-EN7-01`, fixed)

IDEiL parsed `setup-file`'s answer for the `.olean` roots and libraries and dropped its `options`:
the lakefile's `leanOptions` for the file's package and library. PrimeNumberTheoremAnd sets
`autoImplicit = false`, `warn.sorry = false` and Mathlib's standard linter set; Rokicki sets
`maxSynthPendingDepth = 3`, `doc.verso = true` and, for its blueprint library, more. None of them
applied in IDEiL, so its diagnostics could differ from VS Code's in both directions (a missing
`autoImplicit` error, extra `sorry` warnings, missing linter warnings).

Now `SetupResult.options` keeps the object (compact JSON), the worker gets it as `--options`, and
`Embedded.elabOpts` builds the options as `Lean.Server.FileWorker.setupImports` does: the
project's options, then `Elab.async` unless they set it (`IDEIL_ELAB_ASYNC=0` still forces it off),
then `Elab.inServer`. Unknown `weak.` options are dropped by Lean's own `reparseOptions` after the
import, as in the server. A later file that starts from the project record takes the record's
options (the first file's), and its own late answer restarts the engine once when its options
differ ("this file's Lake options differ from its quick start's"), which covers a project whose
libraries set different options (Rokicki's math and blueprint libraries).

## 2. CPU: where the system time went

FE2's M11 run had the engine at 32.7 s of user + system CPU on `ZetaConj.lean` (74 lines) against
4.45 s for plain `lean`, 29 s of it system time, at a load of about 50.

**It is not the worker.** Per-thread and per-process attribution (`ps -M` and a `ps` sampler over
the engine's process tree, every 0.1-0.2 s; `sample` on the worker during the import):

| Part of one engine run on `PartialSums.lean` (Rokicki, load 6-12) | user | system |
|---|---|---|
| `lake --no-build setup-file` | 0.9-1.6 s | 1.9-5.2 s (37.6 s once) |
| `lake env printenv` beside it | 0.2 s | 0.4-0.9 s |
| the `git` processes Lake starts | 0.0 s | 0.5-1.4 s |
| the worker | 3.7-4.0 s | 1.0-2.4 s |
| `lean` with the server's options, the whole run | 4.2-4.4 s | 2.3-2.4 s |

The worker's own CPU is `lean`'s. Its idle cost is negligible: a worker with nothing to do used
0.01 s of user and 0.01 s of system time in 30 s, with FE7's priority loop (every thread's
precedence re-applied every 100 ms) and the 50 ms status poller running; the parent's RSS
watchdog runs one `ps` every 3 s. Neither explains seconds of system time.

**The spikes are kernel lock contention in file-metadata calls**, and Lake's lookup is the part
most exposed to them. They do not come with CPU load: with 24 `yes` burners beside it, the
engine's run on `ZetaConj.lean` stayed at 5.7-6.0 s wall and 5.8-6.4 s system time, as without
them. They come with other programs' disk work: with an APFS clone of `/tmp/pnt7` running beside
(the kind of thing twenty agents do all day: `cp -c -R`, worktrees, builds), the same commands
measured (load 17-54):

| Run under a running APFS clone | wall | system |
|---|---|---|
| `setup-file`, one thread per core | 2.9 / 5.8 / 23.4 s | 6.8 / 22.1 / 36.8 s |
| `setup-file`, `LEAN_NUM_THREADS=4` | 2.6 / 4.3 / 41.4 s | 4.6 / 9.3 / 45.9 s |
| `lean` with the server's options | 4.5 / 5.1 / 58.8 s | 3.0 / 3.6 / 31.1 s |
| the engine before | 11.8 / 33.7 / 53.6 s | 36.9 / 46.2 / 60.1 s |
| the engine after | 14.3 / 60.4 / 27.2 s | 26.3 / 62.5 / 17.4 s |

`setup-file` checks that every import of the file is up to date: thousands of `stat` and `open`
calls on trace and hash files, issued by as many threads as cores. Early in the clone `lean` was
untouched (3 s of system time) while `setup-file` and the engine were not; at its height everything
was slow. The same happens without a clone of mine whenever the machine is busy with disk work,
and that is what FE2's run met.

**What changed: the lookup's Lake runs use four threads** (`Setup.lookupThreads`, through
`LEAN_NUM_THREADS` in their environment, unless the user set the variable). Interleaved runs of
`setup-file` alone, six per setting, load 6.6-10.4:

| `setup-file` on | threads | wall median (max) | system median (max) |
|---|---|---|---|
| `ZetaConj.lean` (Mathlib imports) | one per core | 3.09 s (5.52 s) | 7.10 s (41.70 s) |
| | 8 | 3.21 s (4.17 s) | 8.59 s (16.88 s) |
| | 4 | 2.73 s (3.16 s) | 4.48 s (6.28 s) |
| | 2 | 2.71 s (4.41 s) | 2.74 s (5.59 s) |
| `PartialSums.lean` (Rokicki) | one per core | 2.09 s (2.26 s) | 2.45 s (3.26 s) |
| | 4 | 2.12 s (2.62 s) | 2.52 s (3.62 s) |
| | 2 | 2.41 s (2.55 s) | 2.20 s (2.28 s) |

Four threads keep the wall time (equal or better) and cut the worst case of system time by a
factor of six on the Mathlib file; two cost wall time on the smaller graph. Lean's own server runs
`setup-file` with the default threads, so here IDEiL now does better than VS Code. Under extreme
disk contention (the clone's height) no thread count helps; that is the machine, not IDEiL.

Measured before and after on `ZetaConj.lean` with the same probe (load 11-17, no disk work beside):
wall 4.17-4.24 s before, 4.18-4.64 s after; system 5.7-6.2 s before, 5.7-6.4 s after. The change shows only
when the disk is contended.

The rest of the engine's start over `lean` is the lookup itself (about 1-2 s of `setup-file` on a
quiet machine, which VS Code's server pays too) and, for a small file, the worker's import with
the server's options.

**M5 (`RokickiConstant/PartialSums.lean`: 13.0 s in the GUI against VS Code's 7.8 s at load 8).**
From the command line the engine checks it in 6.1-10.6 s (load 5.6-7.1), against 5.2-5.6 s for
`lean` with the server's and the project's options; the difference is the lookup (about 2 s of
`setup-file`, which VS Code's server also runs, plus `lake env`). The GUI's 13.0 s was not
re-measured here (FE2's harness drives the GUI; the end batch re-runs `scripts/parity.sh --rok`),
and what the GUI adds over the command line is not attributed here. A later Rokicki file no longer
pays the full lookup (section 4).

## 3. Lake's plugin libraries (`QA10-EN5b-02`, fixed in part; `QA10-EN7-03`, open)

`lake setup-file` lists the shared libraries of a file's precompiled imports under `plugins`; a
Rokicki blueprint chapter lists 14 (Lake's own `libLake_shared.dylib`, then Verso, SubVerso,
MD4Lean, Illuminate, verso-slides, VersoBlueprint), a Mathlib or Rokicki math file none. Lean's
file worker hands them to `processHeader`, whose `importModules` loads each with `loadPlugin`
before reading the `.olean` files; those packages' code then runs natively.

**The plumbing is in place**: `--plugin` for the worker, `Embedded.create (plugins := …)`, and the
import gets them through `SetupImportsResult.plugins`, each once per process (Lean never unloads a
plugin and refuses to load one twice; a restart or a header change in the same worker re-imports).

**The shipped worker cannot load them.** Every plugin is linked against the toolchain's shared
runtime (`@rpath/libleanshared.dylib`, through `libLake_shared.dylib`), and `ideil-engine` carries
the runtime statically, as every Lake executable on macOS does (`LeanExe.sharedLean` is true only
on Windows). Handing them to its import fails the whole file:

    6:1-6:1 error: error loading library, dlopen(.../lib/lean/libLake_shared.dylib, 0x0009):
    Library not loaded: @rpath/libleanshared.dylib

and if `dlopen` found a `libleanshared.dylib` the plugin would run on a second copy of the runtime
(its own allocator, task manager and environment-extension registry), which cannot work. So the
import gets the plugins only when the process links `libleanshared.dylib` itself
(`Embedded.hostsPlugins`, which reads the running executable's Mach-O load commands); the static
worker leaves them out and elaborates as before.

**What it costs** — a blueprint chapter with and without its plugins (`/tmp/rok5-en7`; "lean" is
`lake env lean` with the server's options and the chapter's project options; the prototype is a
worker linked from the same object files against `libleanshared.dylib`, `libInit_shared.dylib` and
`libLake_shared.dylib` with an rpath to the toolchain, run through `IDEIL_WORKER_EXE`):

| `blueprint/RokickiBlueprint/PartialSums.lean` | wall | user | load |
|---|---|---|---|
| `lean`, no plugins | 22.7 / 24.4 / 24.5 / 25.9 s | 20.4-22.4 s | 6.8-9.0 |
| `lean`, the 14 plugins | 6.7 / 6.8 / 7.0 / 7.9 s | 4.5-5.0 s | 7.0-20.1 |
| the engine (static worker, no plugins) | 28.7 s | 24.3 s | 18.8 |
| the prototype worker, the 14 plugins | 7.8 / 8.0 s | 5.9-6.1 s | 15.3-15.6 |

`Introduction.lean` (the short chapter) takes 2.5-3.8 s in every variant. The diagnostics are the
same in every variant (none), so without the plugins a chapter is slower, not wrong: Verso's and
the blueprint's elaborators run interpreted from their `.olean` files. The prototype also
elaborated the chapters and a math file cleanly; it was not run through the engine suite.

**What should change — for the owner's decision.** Ship the worker linked against the shared
runtime, as `lean` itself is: the same objects linked with `-lleanshared -lInit_shared
-lleanshared_1 -lleanshared_2 -lLake_shared` and an rpath to the toolchain's `lib/lean` (8.9 MB
instead of 186 MB; the libraries are the project toolchain's, which every 4.35 project the
engines serve has). This needs a lakefile target outside Lake's `lean_exe` (Lake links its
executables statically on macOS), a decision on where the bundled app finds `libleanshared.dylib`
(the toolchain under elan, or a copy in the bundle), and a run of the engine suite on that worker.
The lakefile's targets and the bundle are other packages' files this round (`scripts/bundle-app.sh`,
`lakefile.lean` flags: TR9, PV3, LB2, TX8), so this package leaves it at the measurement and the
plumbing: the day such a worker is shipped, it loads the plugins with no further change.

## 4. EN5b's rule for precompiled projects, revisited

`docs/decisions/WP7-EN5b-lake-reuse.md` decided that a project with precompiled libraries never
starts a later file from the project record, because "once the engines load plugins, a fast start
in such a project would be wrong for exactly the files that import a precompiled package, and each
would cost a restart".

With the static worker, a fast start elaborates such a file exactly as the full lookup does: the
plugins are left out either way, and its `.olean` roots, options and `dynlibs` are what the
record's quick start plus the late answer check give (other roots, libraries or options restart
the engine once). The rule bought nothing and cost every Rokicki file the full lookup (2-3 s on a
quiet machine, 10-50 s under load in EN5b's runs). So:

- **Now**: a precompiled project starts from the record when the engine cannot load plugins
  (`startSetup (servePrecompiled := true)`, from `Embedded.hostsPlugins` for the embedded engine and
  `Embedded.linksSharedLean` of the worker executable for the supervised one), and a late answer's
  plugins do not count for such an engine (`ProjectInfo.hostsPlugins`), so no restart is made for
  libraries it would not load anyway.
- **With a worker that loads plugins** the rule applies as EN5b wrote it (no quick start in a
  precompiled project), and a late answer's plugins count like `dynlibs`. A finer rule would then
  pay off: serve from the record unless the file's library is one whose files listed plugins (the
  record can keep that per source directory), so that Rokicki's math files start at once and only
  its blueprint chapters take the full lookup.

## 5. Memory against `lean` in server mode

SCALE-PNT measured the worker 34-38 % above plain `lean` (`Wiener.lean` 3.07 against 2.30 GB,
`ZetaAppendix.lean` 3.83 against 2.87 GB). EN5 found the cause, and these runs confirm it: the
two options of the language server. `lean -Dinternal.cmdlineSnapshots=false` alone takes
`Wiener.lean` from 2.30 to 2.90 GB, and with `-DElab.inServer=true` to 3.09 GB — the worker's
size. `internal.cmdlineSnapshots` (on in `lean` only) throws away each command's syntax, parser
state and full elaboration state after it, and the per-tactic snapshots; the server keeps them,
because they are what an edit inside a proof re-elaborates from and what goals, hover and
references are answered from. Against `lean` with the server's options the worker is at 1.00x on
all three large files (table below): the target of 1.1x is met.

What IDEiL's own state adds on top is below what `/usr/bin/time -l` resolves: the engine's request
state (`Embedded/Requests.lean`: the in-flight table and the status cache), the reporter's
diagnostics (a few thousand records at most) and the worker's last pushed diagnostics, against a
3-4.6 GB process. Nothing in `Ideil/Engine/Embedded/*` holds an environment, an info tree or a
snapshot beyond the current document's, so there is nothing of IDEiL's to remove without giving
up what the server's snapshots are kept for. The rest of the gap to plain `lean` is that design,
and it is VS Code's too.

## Measurements: the large files

`scripts/elab-parity.sh --runs 3 --gate /tmp/pnt7-en7 Wiener.lean IEANTN/Erdos392.lean
IEANTN/ZetaAppendix.lean`, the baseline `lean` with the server's and the project's options:

| File (load) | baseline wall | engine wall | ratio (pairs) | user + sys ratio | baseline RSS | engine RSS | ratio | diagnostics |
|---|---|---|---|---|---|---|---|---|
| `Wiener.lean` (13-20) | 12.80 s | 13.46 s | 1.05 (1.07) | 0.98 | 3,095 MB | 3,096 MB | 1.00 | same, 0 errors |
| `IEANTN/Erdos392.lean` (16-41) | 31.55 s | 27.86 s | 0.88 (0.77) | 1.26 | 4,586 MB | 4,581 MB | 1.00 | same, 0 errors |
| `IEANTN/ZetaAppendix.lean` (16-45) | 28.06 s | 21.91 s | 0.78 (0.78) | 0.82 | 4,015 MB | 4,017 MB | 1.00 | same, 16 errors |

Every per-file gate check passed (no `GATE FAIL` line: wall within 1.1x, RSS within 1.1x, user +
sys within 1.3x on `ZetaAppendix.lean`, the same diagnostics). The run's closing `GATE PASS` line
was not printed because the script was edited while it ran (a `bash` script is read as it runs);
the end batch re-runs it. The wall and CPU figures moved with the load (a single `lean` run took
from 22 to 105 s on `Erdos392.lean`); the RSS figures did not. Against plain `lean` (the second
column) the engine's RSS is 1.34x, 1.12x and 1.40x: the server's snapshots (section 5).

Resident size once the file is checked (the worker's RSS sampled every 0.5 s by `ps` until the
engine's command line finished, load 11-14): `Wiener.lean` 3,088 MB, `Erdos392.lean` 4,562 MB,
`ZetaAppendix.lean` 4,008 MB, each equal to its peak: nothing is released after the check (the
snapshots stay for the requests), and nothing grows after it.

## Defaults taken, pending the owner's review

1. The parity baseline includes the project's own options (the `options` of `setup-file`'s answer)
   on both `lean` columns, since Lean's server elaborates with them and the engine now does.
2. The lookup's Lake runs use four threads unless `LEAN_NUM_THREADS` is set (a user's own setting
   wins).
3. The static worker leaves the plugins out silently (no message): the result is the same as Lean's
   server's, only slower, and the user cannot act on it. `QA10-EN7-03` records it.
4. Precompiled projects start from the record while the engine cannot load plugins (section 4).
5. A later file whose own options differ from its quick start's is restarted once, with the
   message line saying so, as for other roots or libraries.
