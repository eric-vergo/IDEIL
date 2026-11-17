# WP8-FX-SITE: the replay checks what a theorem reaches

Status: accepted (round 8, batch FX-SITE). It replaces how the kernel replay of
`WP8-FX-V2-replay-and-marks.md` §1 and `WP8-FX-REPLAY-bounded-replay.md` runs and what it covers, and settles
the open choice of `WP8-FX-V3-colour-and-disk.md` about a node that rests on an axiom. The rule is unchanged: a
display says what was looked at, by what, and no more.

## What was wrong

An independent review of the released build found two ways to a false "Lean statement proved" on a generated
site. Both are reproduced by scripts kept with the review, and both gave "proved" on the build at `c63d67de`.

1. **The replay could check another file than the one the site reports on.** The generator ran
   `leanchecker -v M` per module, on a search path it ordered by the number of files in each directory. The
   checker resolves a module name to a file by that path. A dependency's build folder with more files and a
   harmless compiled file of the solution module's name was replayed in place of the project's forged
   solution, and the result was matched by the module's name alone.
2. **A forged constant in a dependency was never checked.** The replay covered the project's own modules, each
   on top of its imports. A theorem of the project that rests on a dependency's constant added with the kernel
   switched off (`debug.skipKernelTC`) has every constant of its own module accepted.

## The owner's decision

"Replay what the theorem reaches" (16 November): every constant the judged theorem depends on is checked again,
in dependencies too, Mathlib included; "proved" in green only when all of it was accepted; past a time or
memory limit, the neutral wording with the reason.

## What runs now

Fork pull requests `eric-vergo/verso-blueprint` #14, #15 and #16 (`Informal.Stats.ProjectStats.withKernelReplayAt`,
`ReplayRequest.run`, `prepareExport`, `checkExport`).

- **What "reaches" means.** The roots are the Lean declarations of the site's nodes and the theorems the
  headline judges. From each root the dependencies are followed through its type and its value (statement and
  proof; for an inductive type its constructors and recursors), to the end, wherever they lead: the project's
  modules, its dependencies, and Lean's own library (`Init`, `Std`, `Lean`). Nothing is exempt as "toolchain":
  the checker starts from an empty environment, so Lean's own library is checked like everything else. The
  challenge's statement is covered because the comparison requires it to be the identical term of the
  solution's.
- **How.** A worker process loads the compiled modules into one environment, takes the roots from it, and
  writes them with everything they depend on to a file, using the exporter that ships with the Lean toolchain
  (`LeanExport`, the code of `leanexport`). The toolchain's `leanchecker --from-export` then adds every constant
  of the file to an empty environment through Lean's kernel. This is the route the editor's re-check on save
  already takes (`Ideil/Kernel/Verify.lean`), with `leanchecker` as the checker.
- **One environment.** With a Comparator challenge, the headline is computed again in the environment the
  worker loaded, with the axioms found by walking the terms, and replaces the one captured earlier. So the
  comparison with the challenge, the axioms, and the constants that are exported and checked all come from the
  same loaded modules. The checker is given no module name and reads no compiled module.
- **A module name with two files.** A module is still found by name when the environment is loaded. A loaded
  module, or the challenge, whose compiled file is in more than one directory of the search path gives no
  verdict, in either order of the path, and the page names the module and the directories.
- **Axioms.** A kernel accepts an axiom without a proof. The worker walks the terms for the axioms under each
  root; it does not read the axiom tables that compiled modules record. A root with an axiom outside Lean's
  standard three under it (for a judged theorem: outside the challenge's permitted list) is checked and is not
  shown as proved.
- **The worker.** The generator of a written blueprint is run by `lean --run` and has the project's modules
  loaded; a second copy of a compiled module in one process is read into memory instead of being mapped. So
  the loading and the export happen in a process of their own: `vbp`, which `vbp build` names to the generator,
  or `vbp code-site` itself. The app's generator is a library that the shared-runtime launcher loads, so IDEiL
  names the worker with the launcher's two paths (`VERSO_BLUEPRINT_KERNEL_REPLAY_WORKER`,
  `Ideil.Project.CodeSite.replayEnv`). Without a worker there is no replay, and the page says so.
- **When the worker does not finish.** The comparison is made in the worker. A replay stopped while the worker
  runs (no time, the memory limit) leaves a site from code with "Not compared: The compiled modules were not
  loaded for the comparison", with the limit; stopped while the checker runs, the comparison stands and the
  verdict is the neutral one.
- **Limits.** The worker and the checker run one after the other, at a lower priority, under the time limit of
  the whole replay (900 s; 480 s when IDEiL generates a site) and a memory limit each (a quarter of the
  physical memory, 16 GiB on this Mac); the export has a size limit (4 GiB). Stopped at a limit, the outcome is
  no verdict with the limit named.
- **The record.** The key of an accepted export is the SHA-256 of its bytes (hashed in 4 MiB pieces as it is
  written, then the SHA-256 of the pieces' digests and the length) together with the checker's path, size,
  modification time and Lean version. An entry stands for that export and that checker and nothing else. The
  export is written and hashed on every build; only the checker's run is saved. The record is never read from
  the project: `vbp build` keeps it in the user's cache directory, IDEiL beside the generated site
  (code sites) and in its blueprint cache (written blueprints, `Ideil.Project.replayRecordEnv`; no record when
  that cache is off). Code that a build runs with the user's rights can write the record, as it can write the
  site: building a project is trusting its build.

## Why this design

Three were weighed.

- **Keep the per-module replay and add an export of the dependencies' part.** It keeps a changed project module
  cheap to re-check. But a verdict then rests on two mechanisms and on a link between them: that the files the
  per-module checker loads as imports are the files the export was made from. That link is the first defect
  again, held shut by checks of file identity (hashes, links, case, a file replaced between two steps).
- **`leanchecker --fresh` on the solution.** It replays every constant of the import closure, whether the
  theorem depends on it or not. On Rokicki's constant it was stopped at 900 s without a
  verdict (1.8 GB).
- **One export of what is reached, checked from nothing (chosen).** One mechanism; the checker never resolves a
  name to a file; the claim on the page is one sentence. Its price: any change to a reached constant changes
  the export, so the whole of it is checked again, where the per-module replay re-checked a module.

## What the page says, and what stays trusted

"Lean statement proved" needs: the same statement as the challenge, no `sorry`, only permitted axioms (all three
from the loaded environment), and an accepted replay that covers the theorem. The line under it: "Kernel
replay: leanchecker (Lean 4.35.0) accepted this theorem and every constant it depends on, in this project, in
its dependencies and in Lean's own library, starting from an empty environment."

The band "Kernel replay" gives the number of declarations and constants checked, where the constants come from
(this project, each dependency by name, Lean's own library), the declarations checked, those left out with the
reason, and those resting on an axiom. It says what stays trusted: the checker and Lean's kernel in it; the
export, which the generator writes from the modules it loaded with the toolchain's exporter; and Lean's
elaborator, for the step from the source text to the compiled module. It says that constants no node or judged
theorem depends on are not checked, and that a replay says nothing about what a statement means.

## Node marks and colours: the axiom choice, settled

A node's check mark and its green (fill, border, chips) follow one rule: every Lean declaration of the node is
covered by an accepted replay, and the replay found no axiom outside Lean's standard three under it. So a node
that rests on a project axiom or on compiled code (`native_decide`) has the warning mark and a grey fill,
whatever the replay accepted. This closes `OPEN-CHOICES.md` item 2: such a node was filled green.

Counts, bars and legends are green only when that holds for every node counted as complete: one node resting
on such an axiom keeps them grey, with the sentence "N nodes with Lean code rest on an axiom outside Lean's
standard three, which a kernel accepts without a proof", and the page lists the nodes.

## Measured

The M2 Ultra (64 GiB, 24 cores), load 2 to 7. Times and peaks are the generator's own progress lines (memory
sampled twice a second).

| Project | Roots | Constants | Export | Worker | Checker | Site build, first / unchanged |
|---|---|---|---|---|---|---|
| The example port (site from code) | 51 and the judged theorem | 3,387 | 11 MiB | 3 s, 212 MiB | 1 s, 28 MiB | 9 s / 3 s |
| Rokicki's constant (`vbp build`) | 82 and the judged theorem | 59,247 | 381 MiB | 36 s, 1,062 MiB | 47 s, 616 MiB | 107 s / 88 s |
| Noperthedron (`vbp build`) | 126 | 34,357 | 240 MiB | 13 s, 576 MiB | 40 s, 1,737 MiB | 69 s / 30 s |
| The Prime Number Theorem copy (site from code) | 2,866 | 84,978 | 675 MiB | 51 s, 1,012 MiB | 92 s, 1,002 MiB | 286 s / 191 s |

The replay-states fixture (2 to 5 roots, about 1,400 constants, all of Lean's own library): each state's site
is generated and read in 9 to 11 s by the flow `replay`.

All four projects are accepted inside the limits. An unchanged project still pays the worker's time on every
build, because the export is written and hashed again; only the checker's run is saved. Before this change the
per-module replay took 3 s, 23 s, 66 s and 99 s on the same four, and nothing on an unchanged project.

## Defaults taken, pending the owner's review

1. Lean's own library is checked with everything else; nothing is exempt as toolchain.
2. One export for the whole site: a rejection anywhere stands against every node and the headline, as before.
3. One node resting on an axiom outside the standard three turns the site's counts, bars and legends grey.
4. The record is in the user's cache directory for `vbp build` (before: the project's build directory).
5. A generator without a worker program gives no verdict rather than loading the modules a second time in its
   own process.
6. The memory limit is a quarter of the physical memory for each of the two processes, which run one after the
   other; the export's size limit is 4 GiB.
7. The time limits are unchanged: 900 s in the generator, 480 s when IDEiL generates a site from code.
8. A replay stopped while its worker runs leaves a site from code "Not compared", with the limit; the
   comparison is made in the worker.
9. IDEiL keeps the record of a written blueprint's replay in its blueprint cache, and keeps none when that
   cache is off.

## Not closed

- The export is written again on every build, also when the record then saves the checker's run.
- The link from the source text shown on a page to the compiled module is Lake's build, not the replay.
- Code that a build runs with the user's rights can write the record, as it can write the site.
