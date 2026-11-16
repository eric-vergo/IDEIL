# WP8-FX-REPLAY: the kernel replay with bounded memory

Status: accepted (round 8, batch FX-REPLAY). It changes how the replay of
`WP8-FX-V2-replay-and-marks.md` §1 runs. What it establishes, and the words for it, are unchanged.

## What was wrong

The generator ran the toolchain's `leanchecker` once, with module-name prefixes as arguments, in one
process. In Lean 4.35.0 and 4.36.0-rc2 (`src/lean/LeanChecker.lean`, the same source in both) an argument
without `--fresh` names every module on the search path whose name starts with it (`Name.isPrefixOf`,
component by component). Every such module is replayed as a task of its own, all at once. Each task loads the
module's imports again (`importModulesCore`), and only the first copy of a compiled file can be mapped from
the disk at its fixed address. Every later copy is read into the process's memory, about one gigabyte per
module of a project that imports Mathlib.

Measured with the old runner, the single process went past a 40 GB guard and was stopped:

- after 14 s on the Prime Number Theorem copy (104 modules);
- after 18 s on Rokicki's constant;
- after 39 s on Noperthedron.

Earlier, unguarded, Rokicki's constant had reached 99 GB. GitHub's 16 GB runner could not run the replay
without a 32 GB swap file. One module alone in a process needs a few hundred megabytes: 0.17 GB footprint
for a module of the example port, against 1.2 GB for two in one process.

`--fresh` takes exactly one module and replays its whole import closure, Mathlib included, into an empty
environment, which is far beyond a site build. No argument names a module without its children: a root
module `A` is a prefix of `A.B`.

## What runs now

The fork's `Informal.Stats.replayBuildRuns` (pull request #12 of `eric-vergo/verso-blueprint`) works as
follows:

- **One module per process.** Each process is `leanchecker -v M` for one module `M`.
- **A module with children.** The process is given a search path on which `M` is the only module of the
  project that the checker finds by name (`buildShadow`). In place of the project's directory of compiled
  modules there is a directory that holds:
  - real directories along the path to `M`;
  - a hard link (or a copy) of `M`'s compiled files;
  - symbolic links to everything else.

  `leanchecker` lists modules by the real paths of their files (`moduleNameOfFileName` calls `realPath`).
  Those real paths lie outside every directory of its search path, so the children are still importable but
  are not counted as modules to replay. The module that `-v` reports is checked against `M`.
- **Every module exactly once.** Every module of the project that the site covers is replayed exactly once,
  imports first. A rejection in any process rejects the build and names the module. The other processes are
  then stopped.
- **Jobs.** A quarter of the processors run at once, at least one and at most four
  (`VERSO_BLUEPRINT_KERNEL_REPLAY_JOBS`), each under `nice`.
- **Memory limit.** Each process's memory is sampled twice a second: the physical footprint (`footprint`) on
  macOS, the anonymous and swapped memory (`/proc/PID/status`) on Linux, the resident size elsewhere. Mapped
  compiled files are not counted where the system says which pages they are. A process over its limit is
  stopped, which gives the outcome `overMemory`: no verdict, "the replay was stopped: leanchecker (Lean V)
  went over its memory limit of N MiB while it replayed module M". By default the processes run at once
  share a quarter of the physical memory, which is 4 GiB each with four at a time on this 64 GiB Mac
  (`VERSO_BLUEPRINT_KERNEL_REPLAY_MEMORY_MB`; `0` for none).
- **Time limit.** The limit now bounds the whole replay (900 s; 480 s when IDEiL generates a site).
- **The record.** A module accepted by its own process is recorded even when another module is not. A later
  build replays only what changed, as before.
- **Process group.** Checker processes stay in the generator's process group. IDEiL starts the generator in
  a process group of its own (`SpawnArgs.ownGroup`), so the generator and its checkers end together at
  IDEiL's time limit, at Build: Cancel, and when IDEiL ends.

## Measured

On the M2 Ultra (64 GiB, 24 cores), four processes at once, the replay accepted all four projects. The checker
processes together peaked at:

- 1.0 GB for Rokicki's constant (15 modules, 23 s);
- 2.3 GB for Noperthedron (62 modules, 66 s);
- 0.13 GB for the example port (3 modules, 3 s);
- 1.1 GB for the Prime Number Theorem copy (104 modules, 99 s; 262 s and 0.4 GB with one process at a
  time).

The single-process runner went past 40 GB on the three larger projects, where the guard stopped it. A
cached build starts no checker. The table, with the load, is in `docs/status/FX-REPLAY.md` "Measured".

## Alternatives weighed

- **Batches of modules up to a memory budget estimated from compiled-file sizes.** A batch saves only the
  walk over the search path. That walk is about 7 s per process on a project that imports Mathlib, against
  a full copy of the import closure for every extra module. Separate processes share the mapped files
  through the page cache, so several at once cost little memory.
- **A replayer of our own.** Its loop would be the same as `replayFromImports` for exactly one module. But
  the trusted checker would then be code compiled with the generator, not the toolchain's program.
- **An operating-system limit.** macOS does not enforce `RLIMIT_AS` or `RLIMIT_DATA` for allocations made
  with `mmap`, so the memory is sampled instead. A limit sampled like this can be overshot between two
  samples. What it stops is a process that keeps growing.

## Defaults taken, pending the owner's review

1. A quarter of the processors at once, one to four.
2. All processes together get a quarter of the physical memory, an equal share each.
3. Memory is sampled twice a second.
4. After a rejection the other processes are stopped; after a process stopped over the limit the others go
   on, because a rejection found later is the stronger news.
5. A Cancel that comes while the project's data is still being read takes effect when the generator would
   start.
6. The message line shows each of the generator's kernel-replay lines while a site from code is generated.
