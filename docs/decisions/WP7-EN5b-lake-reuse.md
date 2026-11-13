# WP7-EN5b: the Lake lookup reused across the files of a project

Status: accepted (round 7, package EN5b), from the owner's decision 56 (2026-11-12): "Reuse across
files - better than VS Code: the first file of a project pays the lookup; later tabs start at once
from the remembered project-wide path while the per-file check (imports not built, precompiled
libraries) runs behind."

## What VS Code does, and what IDEiL did

Lean's language server (`Lean/Server/FileWorker/SetupFile.lean` in the 4.35.0 toolchain) runs
`lake setup-file <file>` in every file worker it starts and keeps nothing between files; the
answer's `dynlibs` are loaded with `loadDynlib` and its `plugins` passed to `processHeader`.

IDEiL ran `lake --no-build setup-file` and `lake env printenv LEAN_SRC_PATH` side by side for each
new (workspace, file) pair (`Ideil/Project/Setup.lean`, made parallel by EN5); on the
PrimeNumberTheoremAnd project that was about 1.9 s on a quiet machine, most of it Lake's up-to-date
check of the import graph. `setup-file` answers per file (the roots of that file's imports and
the libraries they need); `lake env printenv LEAN_PATH` is the project-wide path.

## What was built

1. **The project record** (`Setup.ProjectRecord`), one per workspace root, in the app's process
   only (no disk cache): the project-wide `.olean` roots (Lake's `LEAN_PATH` minus the toolchain's
   own `lib/lean`, plus the existing `projectLibDirs`), `LEAN_SRC_PATH`, and whether the project has
   precompiled libraries. It is valid while the watched files keep their stamps (modification
   time in seconds and nanoseconds, and size): `lakefile.lean`, `lakefile.toml`,
   `lake-manifest.json` and `lean-toolchain` in the workspace root, each also when it is created or
   removed (`Setup.watchedFiles`). The per-file cache uses the same stamp (before: the modification
   times of the lakefile and the manifest only). A finished build forgets both (`invalidate`).
2. **The first file** takes the full lookup as before, and the record is filled from it: the
   second Lake run of the lookup is now one `lake env printenv` (no argument; `LEAN_PATH` and
   `LEAN_SRC_PATH` are read from its output, `parseEnvDump`), which replaces
   `printenv LEAN_SRC_PATH`, so the first file runs exactly as many Lake processes as before, side
   by side as before. macOS's `printenv` prints only its first argument, hence no argument. When
   `setup-file` fails, `LEAN_PATH` from the same run stands in for its roots (before: a third,
   sequential `lake env printenv LEAN_PATH`).
3. **A later file** of the same project starts its engine at once from the record
   (`Setup.startSetup`: the file's own cached answer if any, else the record if it serves the file,
   else the full lookup). Its own `setup-file` then runs behind it on a dedicated task, spawned at
   utility class (`Ideil.Rt.IO.SpawnArgs.qos := .utility`, `Setup.checkFile`); its answer is cached
   for the file and merged into the record. `Engines.ProjectInfo` carries the task; the bridge's
   `poll` (step 1b) reads `ProjectInfo.lateVerdict?` once it has finished:
   - (a) the same roots and no shared library the engine lacks: nothing visible happens;
   - (b) a warning (imports not built, Lake failed or timed out): the existing project warning is
     shown, late;
   - (c) roots or `dynlibs` the engine did not start with: the engine is replaced once (shut down,
     then `openOp`, which now finds the file's own answer in the cache) and the message line says
     `project: engine restarted: this file needs N .olean folders, M precompiled libraries its quick
     start did not have`. The old engine's answers are dropped exactly as on a tab switch (the
     switch epoch), so its diagnostics do not stay. Paths are compared canonically (`realPath`),
     so `/tmp/p` and `/private/tmp/p` are one folder.
4. **A tab switch inside one workspace** keeps the running engine (as before), whose setup is the
   first file's. The new file's own answer is now judged the same way (`ProjectInfo.recheck`: at
   once when cached, else `checkFile` behind it); before, it was never asked (`QA10-EN5b-01`).
5. **Trust**: every new Lake call starts below `createEngine`'s or `openOp`'s workspace-trust check;
   the recheck on a switch asks `engineAllowed` itself before it runs Lake.

## Precompiled libraries

The question was whether a later file of a project with precompiled libraries may start from the
record at all. Evidence, on the round's test projects (`/tmp/rok5-en5b`, `/tmp/pnt7-en5b`):

- In Lake 5 (Lean 4.35) the shared libraries of precompiled modules are listed under `plugins`,
  not `dynlibs`. A Rokicki blueprint chapter (`blueprint/RokickiBlueprint/Introduction.lean`,
  imports `VersoManual` and `VersoBlueprint`) lists 14 plugin libraries (Verso, VersoBlueprint,
  MD4Lean, SubVerso, Illuminate, verso-slides, Lake's own) and no `dynlibs`; a Rokicki math file
  (`RokickiConstant/Chi4.lean`, 2,832 imported modules) lists none. The set is per file and
  depends on the file's imports, so the record cannot know it for a file it has not seen.
- Lean's server loads them; a file elaborated without them runs those packages' code interpreted
  from the `.olean` where it can, and an `extern` declaration whose implementation lives only in
  the library (MD4Lean's C parser) cannot run at all. A start without them is therefore a
  different elaboration from VS Code's, not only a slower one.
- IDEiL's engines do not load `plugins` today (`QA10-EN5b-02`, open, outside this package): they
  pass only `dynlibs`. So today a fast start and an exact start would be equally without them, and
  rule (c) could not see the difference. Once the engines load plugins, a fast start in such a
  project would be wrong for exactly the files that import a precompiled package, and each would
  cost a restart: a second import of a Verso-and-Mathlib environment, more than the lookup saves.
- PrimeNumberTheoremAnd has no precompiled package (its lakefiles say `precompileModules = false`
  where they say anything); none of its files lists a plugin or a dynlib.

Decision: **a project with precompiled libraries does not start from the record**; its files take
the full lookup as before. A project counts as precompiled when a lakefile of the workspace (the
root's or a manifest package's) turns `precompileModules` on or declares an `extern_lib`
(`lakefilePrecompiles`, a text check: comments ignored), or when any file's answer listed
`dynlibs` or `plugins` (`ProjectRecord.merge`). Rokicki counts as precompiled (VersoBlueprint,
MD4Lean and lean_vir set `precompileModules := true`), so it gains nothing from this package: its
math files pay the lookup as before.

Revisited by EN7 (`docs/decisions/WP7-EN7-worker-memory.md`, section 4): the shipped worker
carries the Lean runtime statically and cannot load plugins at all, so for it a fast start
elaborates a precompiled project's file exactly as the full lookup does. Such projects now start
from the record when the engine cannot load plugins; the rule above applies to an engine that can.

Alternative not taken: let such projects start from the record too and rely on (c). Cheaper for
Rokicki's math files, but wrong for its blueprint chapters as soon as plugins are loaded, and
paid for by a full restart each time; a finer rule (start fast only when a file's imports cannot
reach a precompiled package) needs the import graph, which is what `setup-file` computes.

## Measurements

Probe: `ideil-engine-test --lake-reuse-probe FILE…` (`LeanTests/LakeReuseProbe.lean`, identical on
both sides; it uses only APIs that predate the record): in one process, per file, a supervised
engine is created (`Project.createSupervised`: the Lake lookup and the worker's spawn), the file is
opened, and the probe records the milliseconds from the open to the engine's start, to the first
diagnostic, and to the end of elaboration; each engine is shut down before the next file. The
three files of each project are small probe files in the copies, each a `#check` after one import
line, so the first diagnostic comes right after the import: `EN5bProbeA.lean` (a Mathlib module),
`EN5bProbeB.lean` (a module of the project), `EN5bProbeC.lean` (another Mathlib module). "Before"
is the parent `6718e57a` (worktree `IDEIL-wt-en5b-base` with the probe added), "after" this branch,
interleaved, one run each, under the machine-wide timing lock.

Machine: M2 Ultra, 24 cores, shared with about twenty other agents' builds and suites; the
one-minute load average was 18 to 60 during the runs, and the same Lake call took from 5 s to over
30 s from one run to the next (`setup-file` alone 37 s once, against 1.9 s quiet). Every number
below is therefore one sample at the load shown; the end-of-round batch re-measures on a quiet
machine with the same probe. Every sample of both runs is in the tables below
(the raw files were removed with the copies).

**PrimeNumberTheoremAnd** (`/tmp/pnt7-en5b`), seconds from the open to the engine's start / to
the first diagnostic. "t/o": the lookup's `setup-file` hit its 30 s timeout (the engine then
starts from `LEAN_PATH` with a warning).

| Run (load) | | first file (A) | second file (B) | third file (C) |
|---|---|---|---|---|
| 1 (18-32) | before | 4.6 / 19.5 | 10.8 / 21.3 | 15.5 / 25.1 |
| | after | 14.4 / 20.9 | **0.026** / 6.1 | **0.024** / 11.3 |
| 2 (32-33) | after | 25.5 / 64.7 | **0.043** / 22.0 | **0.024** / 14.0 |
| | before | 59.9 / 112.9 (t/o) | 46.1 / 74.0 (t/o) | 60.3 / 108.3 (t/o) |
| 3 (44-60) | after | 30.2 / 35.0 (t/o) | 19.8 / 39.9 | **0.020** / 30.6 |
| | before | 18.1 / 44.4 | 11.7 / 22.9 | 5.1 / 9.9 |

- A later file's engine starts in 20-43 ms when the record exists, against 5-60 s before (each
  later file paid the full lookup). In run 3 the first file's lookup timed out and its `lake env`
  did not answer either, so no record was made and the second file took the full lookup (which
  then made the record; the third file started in 20 ms): the record is only made from a
  successful `lake env`.
- The time to the first diagnostic of a later file is the import of its header (Mathlib) on a
  loaded machine; it moves with the load more than with the lookup (6-31 s after, 10-108 s
  before).
- The first file: the only change on its path is the second Lake run, `lake env printenv` in place
  of `lake env printenv LEAN_SRC_PATH`, beside `setup-file` as before. Five interleaved pairs of
  just those two commands in the same copy (load 33-38): 6.0 / 13.2 / 13.8 / 9.8 / 11.9 s before,
  5.5 / 14.9 / 11.8 / 12.9 / 9.4 s after; medians 11.9 s and 11.8 s. The probe's first-file
  numbers (4.6-59.9 s before, 14.4-30.2 s after) are within this machine's spread; not slower
  is the reading the pair measurement supports, not a measured gain.

**Rokicki** (`/tmp/rok5-en5b`), the same probe (files importing `RokickiConstant.Defs`,
`.Chi4`, `.CharacterSums`). Precompiled (above), so every file takes the full lookup on both
sides; this run only shows that nothing else changed:

| Run (load) | | A | B | C |
|---|---|---|---|---|
| 1 (46-51) | before | 50.2 / 86.4 (t/o) | 22.6 / 50.8 | 49.6 / 82.7 (t/o) |
| | after | 10.1 / 12.6 | 13.3 / 16.7 | 22.4 / 25.5 |

The rows differ by load alone (the "before" run had two `setup-file` timeouts).

## Defaults taken, pending the owner's review

1. Projects with precompiled libraries (Rokicki) do not start from the record (above).
2. The restart is announced on the message line (`project: engine restarted: …`), once; nothing
   is announced for (a), and (b) is the existing warning.
3. The per-file check is spawned at utility class (FE7's clamp), on a dedicated task, with the
   lookup's existing 30 s timeout; a check that times out counts as a warning (b), not a restart.
