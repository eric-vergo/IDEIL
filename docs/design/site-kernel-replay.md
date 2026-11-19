# The kernel replay behind "proved" on a generated site

A blueprint site says "Lean statement proved" in its headline, draws a check mark on a node and fills it green
only for Lean declarations that a **kernel replay** checked again while the site was generated: the
declaration and every constant it depends on, in the project, in its dependencies and in Lean's own library,
exported from the loaded compiled modules by a worker process and checked from an empty environment by the
Lean toolchain's own `leanchecker`. This note describes what the replay reaches, how it runs inside bounded
time and memory, what it leaves trusted, and IDEiL's part in it.

The replay is code of the verso-blueprint fork that builds IDEiL's sites, at the revision
`generator/lake-manifest.json` pins (`VersoBlueprint` at `9fa92b2bf1d3bf2071963157e077b011666c435d`).
Paths written `fork:…` are in that package's sources at that revision, which Lake checks out under
`generator/.lake/packages/VersoBlueprint/`: `fork:src/VersoBlueprint/Stats/RunReplay.lean` holds the two halves
of a replay (`loadModules`, `restingAxioms`, `prepareExport` in the worker; `checkExport` for the checker),
`fork:src/VersoBlueprint/Stats/Comparator.lean` the request and the headline computed in the loaded environment
(`ReplayRequest.run`, `ProjectStats.withKernelReplayAt`), and `fork:src/VersoBlueprint/Replay.lean` the result
and its words (`Informal.Replay`). On IDEiL's side:

- `Ideil/Project/CodeSite.lean`: a site generated from a project's compiled code (`runGenerator`,
  `replayEnv`, `replaySeconds`, `cancel`);
- `Ideil/Project/Build.lean`: a written blueprint's build (`replayRecordEnv`, `startWith`);
- `Ideil/Project/SiteGenerator.lean`: the generator's progress lines and the build message's clause on the
  replay (`replayNote`).

Every word a site shows, with the condition behind it, is in the review packet's `docs/proved/SITES.md`
(headline verdicts, the band "Kernel replay", node marks, colours, counts). This note gives the design behind
them.

## The problem

A site is generated from compiled modules (`.olean` files). What they record (a statement, the absence of
`sorry`, a list of axioms) is what Lean's elaborator recorded. A file can keep the kernel from seeing a
declaration (`set_option debug.skipKernelTC true` with `Lean.addDecl`), in the project or in anything it
depends on. A proof that rests on such a constant has no `sorry` and no extra axiom, so the comparison with a
Comparator challenge accepts it. The requirements:

1. A positive statement on a site ("proved", a check mark, a green fill or count) rests on a kernel's check of
   the declaration **and of everything it depends on**, wherever that lies: a forged constant in a dependency
   must be found as surely as one in the project.
2. The constants checked are exactly the constants the site reports on: no second lookup of a module by name
   may find another file than the one the comparison and the marks were computed from.
3. The checker is the toolchain's own program, not code compiled into the generator.
4. A large project (Mathlib-sized dependencies) gets a verdict or a stated reason within a time limit and
   without exhausting the machine's memory; a replay stopped at a limit is never an acceptance.
5. A site built outside IDEiL (`lake exe vbp build`) says the same as one IDEiL builds.

## The design

### What is reached

The **roots** are the Lean declarations of the site's nodes (`ReplayRequest.targets`) and, when the project
has a Comparator challenge, the theorems its headline judges. From each root the dependencies are followed
through its type and its value (statement and proof; for an inductive type its constructors and recursors), to
the end: the project's modules, its dependencies (Mathlib included) and Lean's own library (`Init`, `Std`,
`Lean`). Nothing is exempt as toolchain: the checker starts from an empty environment, so Lean's own library is
checked like everything else. A judged theorem's challenge statement is covered because the comparison requires
it to be the identical term of the solution's. Constants that no root depends on are not checked.

### How it runs

1. **The worker loads, compares and exports.** A worker process reads a request file, loads the compiled
   modules that hold the roots (and, with a challenge, the modules the comparison needs) into one environment by
   the build's search path (`loadModules`), recomputes the headline in that environment (`Headline.computeIn`),
   walks the terms under each root for the axioms they rest on (`restingAxioms`), and writes the roots with every
   constant they depend on to an export file with the Lean toolchain's exporter (`LeanExport`, `prepareExport`).
   It leaves its reply in a second file.
2. **The checker checks the export.** The toolchain's `leanchecker --from-export FILE` adds every constant of
   the file to an empty environment through Lean's kernel (`checkExport`). Only the checker's own line "Lean
   default kernel accepts the solution" with exit status 0 counts as acceptance (`parseVerdict`).

The two run one after the other, each under `nice -n 10`, under one time limit for the whole replay and a
memory limit each; the export has a size limit. Without a worker there is no replay, and the page says so.

### One environment

Everything a positive statement rests on is taken from the one environment the worker loaded: the comparison
of a judged theorem with its challenge, the axioms under it, and the constants that are exported and checked.
The checker is given no module name and reads no compiled module; it reads the export. So it cannot be led to
another file than the one the site reports on.

The loaded environment itself is found by module name on the search path. A loaded module, or the challenge,
whose compiled file exists in more than one directory of the search path could be either file depending on the
order of the path, so the replay then gives no verdict and names the module and the directories
(`duplicateModule?`). Directories are compared by their real paths; a symbolic link to the same file counts
once, a hard link as a second file, and on a file system that ignores case two names that differ only by case
are two candidates for one module.

### Axioms

A kernel accepts an axiom without a proof, so acceptance alone is not "proved". The worker walks the terms under
each root for the axioms they rest on; it does not read the axiom tables that compiled modules record. A root
with an axiom outside Lean's standard three under it (`sorryAx` and the axioms `native_decide` adds are such;
for a judged theorem, outside the challenge's `permitted_axioms`) is checked and is not shown as proved
(`Replay.provedStanding`): its node gets the warning mark, whose tooltip says the replay accepted it and
names the axiom, and the site's counts and bars stay grey with "The kernel replay accepted the build, and the
counts are as the compiled files report: N nodes without sorry rest on the axiom NAME, which a kernel accepts
without a proof, so it is not shown as proved." A judged theorem in that state gets the verdict "Same Lean
statement as the challenge; replayed and accepted by a kernel; it rests on an axiom … (NAME), which a kernel
accepts without a proof, so it is not shown as proved".

### What the page says

- **"Lean statement proved"** needs the same statement as the challenge, no `sorry`, only permitted axioms (all
  three from the loaded environment), and an accepted replay that covers the theorem. The line under it says
  what was checked: "Kernel replay: leanchecker (Lean 4.35.0) accepted this theorem and every constant it
  depends on, in this project, in its dependencies and in Lean's own library, starting from an empty
  environment."
- **A rejected replay** gives "Not accepted: the kernel checker rejected this build" with the checker's
  message, in the error colour. One export holds what every root depends on and `leanchecker` stops at its first problem, so what
  else it would have rejected is not known: a rejection stands against every node and the headline.
- **No verdict** (a replay started and stopped: a time or memory limit reached, a module with two compiled
  files, an error) gives the neutral
  wording with the reason: "Same Lean statement as the challenge; no sorry; permitted axioms: as the compiled
  files report, with no verdict of a kernel replay", and the node mark `◇`. **Nothing replayed** (no checker
  found, the export over its size limit, no worker, the replay switched off) says
  "…, not replayed by a kernel" with the reason. The words of every state are in the fork's manual, "What each
  state says", and its test `BlueprintReplayWording` renders each combination.
  When the worker stopped before it compared anything, a site from code has no headline card but "Not
  compared: The compiled modules were not loaded for the comparison" with the reason.
- **The band "Kernel replay"** on the Project Stats page gives the number of declarations and constants checked,
  where the constants come from (this project, each dependency by name, Lean's own library), the declarations
  checked, those left out with the reason, those resting on an axiom, and what stays trusted.

### Colour follows the replay

Green is a statement. Every success colour of the site's stylesheets is a custom property with two values
(`fork:src/VersoBlueprint/StatusColors.lean`, `successColors`, `replayScopeCss`): the property the stylesheets use
carries a neutral grey and takes its green value only inside an element marked as covered by an accepted replay
(the class `bp_replay_accepted` or the attribute `data-bp-replay-scope="accepted"`; `bp_replay_none` and
`bp_replay_rejected` switch it back). A page, element or custom stylesheet that carries no such mark shows no
green, so a forgotten mark fails towards grey. A node is green when the accepted replay covers every Lean
declaration of the node and found no axiom outside the standard three under them; the darker "dependencies
too" fill needs the same of every node it depends on; counts, bars and legends are green only when that holds
for every node counted (`Replay.siteState`). A declaration written in a code block of the blueprint's own text
records the module it was elaborated in; one whose module is not among those replayed, or not known, is not
covered.

### The record of accepted exports

An export is not checked twice. The key of an accepted export is the SHA-256 of its bytes (hashed in 4 MiB
pieces as it is written, then the SHA-256 of the pieces' digests and the length) together with the checker's
path, size, modification time and Lean version. An entry stands for that export and that checker and nothing
else; the export is written and hashed from the loaded environment on every run, and only the checker's run is
saved. The page says when an acceptance comes from the record ("in an earlier run, for an export identical to
this build's").

The record is never looked for inside the project: a record says that a checker accepted something, and a
project must not be able to bring such a statement with it. `vbp build` outside IDEiL keeps it in the user's
cache directory (`verso-blueprint/kernel-replay.json`). IDEiL names the file in the generator's environment
(`VERSO_BLUEPRINT_KERNEL_REPLAY_RECORD`): beside the generated site for a site from code
(`CodeSite.replayEnv`, `kernel-replay.json` in the auto-blueprint's cache folder), and in IDEiL's blueprint
cache for a written blueprint (`Build.replayRecordEnv`), with an empty value (no record) when that cache is off.
So generating a site writes nothing into the project.

### Finding the checker and the worker

`VERSO_BLUEPRINT_KERNEL_CHECKER` names the checker program, or is `off`; otherwise `leanchecker` is looked for
in `LEAN_SYSROOT` and beside the running program. No toolchain is looked up by name on the `PATH`. Lake sets
`LEAN_SYSROOT` for `vbp build`; for a site from code IDEiL passes the project's own Lean installation
(`CodeSite.sysrootOf?`), and nothing is asked of elan. The page names the program that ran.

The generator of a written blueprint runs under `lean --run` with the project's modules already loaded, and
loading them again in the same process would hold a second copy of each in memory. So the loading and the
export happen in a process of their own. `vbp build` names itself as the worker (`--kernel-replay-with`); a
compiled generator is its own worker. IDEiL's bundled generator is a library that the shared-runtime launcher
`ideil-engine-rt` loads, so IDEiL names the worker with the launcher's paths followed by the library's
(`VERSO_BLUEPRINT_KERNEL_REPLAY_WORKER`, one per line; `CodeSite.replayEnv`).

### Limits

| Limit | Default | Set by |
|---|---|---|
| time of the whole replay (worker and checker) | 900 s in the generator; for a site IDEiL generates from code, the generator's limit less two minutes: 780 s with the default 900 s (`CodeSite.replaySeconds`, `IDEIL_CODE_SITE_TIMEOUT_MS`), so a replay that does not finish leaves time to write a site that says so | `VERSO_BLUEPRINT_KERNEL_REPLAY_SECONDS` |
| memory of the worker, and of the checker | a quarter of the machine's physical memory each (4 GiB when it cannot be read), sampled every 500 ms: the physical footprint on macOS, the anonymous and swapped memory on Linux, the resident size elsewhere | `VERSO_BLUEPRINT_KERNEL_REPLAY_MEMORY_MB` (`0`: none) |
| size of the export | 4 GiB | `VERSO_BLUEPRINT_KERNEL_REPLAY_EXPORT_MB` (`0`: none) |

Stopped at a limit, the outcome is no verdict with the limit named ("the replay was stopped: … went over its
memory limit of N MiB", "… did not finish within N s"). IDEiL starts the generator in a process group of its
own (`SpawnArgs.ownGroup`), which also holds the worker and the checker, so all of them end at IDEiL's time
limit, at Build: Cancel (`CodeSite.cancel`) and when IDEiL ends. While a site from code is generated the
message line shows each of the generator's replay lines, and the build message ends with its outcome
(`SiteGenerator.replayNote`).

## Alternatives considered

- **Replaying each project module on top of its imports** (`leanchecker` per module). It keeps a changed module
  cheap to re-check, but it never checks a dependency's constants, and a verdict would rest on two mechanisms
  and a link between them: that the files the per-module checker resolves by name are the files the comparison
  was made from. That link would have to be held by checks of file identity (hashes, links, case, a file
  replaced between two steps). Rejected for one export of what is reached, checked from nothing: one mechanism,
  no name resolved to a file by the checker, one sentence of claim. Its price: any change to a reached constant
  changes the export, so all of it is checked again.
- **`leanchecker --fresh` on the solution module.** It replays every constant of the import closure whether the
  theorem depends on it or not, so its cost is that of all of Mathlib rather than of what is reached.
- **A replayer compiled into the generator.** Its loop would be the same, but the trusted checker would then be
  code compiled with the generator, not the toolchain's program.
- **Loading the modules again in the generator's own process** when no worker is named. Rejected: a generator
  without a worker gives no verdict and says so.
- **Running the replay in IDEiL rather than in the generator.** A site built with `vbp build` outside IDEiL would
  then say something else than the same site built in IDEiL.
- **Keeping "proved" with a stronger footnote.** A badge is read before its footnote.
- **A 64-bit hash for the record** (Lean's `Hashable`). An export must not be taken for another, so the record
  uses SHA-256.
- **For colour**: a page-wide marker read with the CSS `:has()` selector (a node inside an accepted page could not
  be told apart, and a browser without `:has()` would keep the green); recomputing the graph's statuses with the
  replay as a condition (the statuses are also the site's query data and its counts, which say what the
  compiled files report); a separate bar segment for "without sorry, not replayed" (more to read; the uncovered
  nodes are listed on the Project Stats page instead).
- **Green per node on a partly rejected project.** The checker stops at its first problem, so which other
  declarations are sound is not known. Rejected: a rejection stands against every node.

## Measurements

Apple M2 Ultra, 64 GiB, 24 cores, under a load average of 2 to 7, November 2026. Times and peaks are the
generator's own progress lines (memory sampled twice a second).

| Project | Roots | Constants | Export | Worker | Checker | Site build, first / unchanged |
|---|---|---|---|---|---|---|
| The example port (site from code) | 51 and the judged theorem | 3,387 | 11 MiB | 3 s, 212 MiB | 1 s, 28 MiB | 9 s / 3 s |
| Rokicki's constant (`vbp build`) | 82 and the judged theorem | 59,247 | 381 MiB | 36 s, 1,062 MiB | 47 s, 616 MiB | 107 s / 88 s |
| Noperthedron (`vbp build`) | 126 | 34,357 | 240 MiB | 13 s, 576 MiB | 40 s, 1,737 MiB | 69 s / 30 s |
| A copy of the Prime Number Theorem project (site from code) | 2,866 | 84,978 | 675 MiB | 51 s, 1,012 MiB | 92 s, 1,002 MiB | 286 s / 191 s |

All four are accepted inside the limits. An unchanged project pays the worker's time again on every build,
because the export is written and hashed again; only the checker's run is saved. The fixture
`tests/fixtures/replay-states` (2 to 5 roots, about 1,400 constants, all of Lean's own library) is generated and
read in 9 to 11 s per state by the scripted flow below.

## What is tested and what is proved

- `tests/gui/app-flows.sh` flow `replay`: six copies of `tests/fixtures/replay-states`, built with IDEiL's toolchain's
  own Lake, each trusted and its site generated from code, read back in a hidden web view (the flow is skipped when no
  site generator with the replay is found): an honest solution
  (proved, the check mark), a forged solution (rejected, with the checker's message), the honest one with no
  checker (what the compiled files report), a replay that gets no time (nothing loaded, nothing compared, with
  the reason), a solution resting on a forged constant of a dependency (rejected, naming the dependency's
  constant), and the forged solution beside a harmless compiled file of the same module name in a dependency's
  build folder (no verdict, not compared). Flows `codesite` and `stats` read the pages.
- `LeanTests/SiteGenerator.lean`: the record beside the site, the worker named with the launcher's paths, a
  blueprint build's record in IDEiL's cache or none; the replay's lines and its clause in the build message;
  Build: Cancel ends the generator and the processes it started.
- `LeanTests/CodeSiteUi.lean`: the replay's lines on the message line while a site from code is generated, and
  Build: Cancel.
- The fork carries its own tests of the replay (worker, record, limits, verdicts), run in the fork's repository.

No theorem of `proofs/` covers the replay.

## Known limits

1. **Constants that no node's declaration and no judged theorem depends on are not checked**, in the project or
   outside it; and nothing is checked by a kernel where the band says "Not replayed".
2. **The export is trusted to be the loaded modules.** The generator writes it with the toolchain's exporter;
   nothing reads it back against the environment.
3. **The compiled modules are trusted to be an honest build of the sources shown.** The replay checks the
   `.olean` files; the step from source text to compiled module is Lean's elaborator, run by the project's own
   build. The headline compares the compiled challenge and shows the challenge's source statement; whether the
   compiled challenge matches its source is checked only by the text at each theorem's name range
   (`matchesSource`), so an edit inside a statement that moves no name, not rebuilt, is not detected there.
   For a site from code IDEiL builds the challenge from its current source before generating
   (`CodeSite.buildChallenge`) and asks for a check of the site when the challenge's source is saved
   (`CodeSite.challengeSource?`).
4. **Code that a build runs with the user's rights can write the record**, as it can write the site: building a
   project is trusting its build.
5. **A memory limit sampled twice a second can be overshot between two samples**; it stops a process that keeps
   growing.
6. **One rejection stands against the whole site**, also against nodes that do not depend on the rejected
   constant.
7. **The export is written and hashed again on every build**, also when the record then saves the checker's
   run.
8. **A replay says nothing about what a statement means**, nor about a release a site was ported from (another
   Lean, another Mathlib): the site reports on the build it was generated from.
9. **A written blueprint is built by the project's own pinned VersoBlueprint**; it has this replay only when
   that pin is at a revision that carries it.
