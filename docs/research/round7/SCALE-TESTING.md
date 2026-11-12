# Scale testing: IDEiL on large real repositories, and the scheduling study

Research document of round 7, exploration agent C (robustness), 2026-11-12, main `fb090bb9`.
Nothing large was downloaded (the machine may be on a phone hotspot). Measurements were taken on
what is local: an APFS clone of `/tmp/ideil-preflight-mathlib` (a project that depends on Mathlib
`v4.35.0`, with its built cache), through this worktree's `ideil-engine` and hidden background GUI
instances. Evidence: [`c/sched/`](c/sched/) (scripts and raw output).

## Summary for the owner

- **The scheduling study's answer is clear, and it is about QoS classes, not core pinning.** One
  Mathlib-importing file (the goal at a `ring` step) took **3.5–3.8 s** to elaborate on an idle
  machine. Next to 24 CPU-bound processes at the default QoS (as a concurrent `lake build` would
  be): **4.4–5.6 s** (+25–55 %); next to 48 of them: **7.0–7.5 s** (×2). With the same 24
  processes demoted to the *background* QoS class: **3.6–3.9 s — the same as idle.** The engine
  itself at a low class is a disaster: at *utility* under load **18.7–21.9 s**, at *background* on
  an idle machine **17–18 s** (×4.8: E-cores only, and I/O throttled).
- So: **run background builds (Lake, blueprint, docs) at a lower class than the active file's
  worker, and never let the worker or the UI drop below the default.** macOS has no core
  affinity on Apple Silicon (affinity tags are hints, not supported there), so "its own
  performance core per Lean process" is not available as such; QoS is the mechanism that keeps
  P-cores for the interactive work, and the numbers above show it is enough.
- **Threads.** The supervised worker ran with 9 threads and ~100 % of one core for this file
  (elaboration of one file is mostly serial; Lean's `-j` / `--threads` defaults to the core count
  for its task pool). Lake runs jobs on Lean's task pool; there is no `-j` flag in Lake 5 (its
  help lists none), so a build fills all 24 cores.
- **The big public repositories mostly run on other toolchains than IDEiL's 4.35.0** (checked
  today from their `lean-toolchain` files): FLT, Sphere Eversion and PrimeNumberTheoremAnd are on
  **4.35.0**; Mathlib master and PFR on **4.36.0-rc2**, Carleson on **4.36.0-rc1**,
  equational_theories on **4.29.1**. On those IDEiL uses the external engine: diagnostics and
  goals, but no hover, go to definition, references, rename, completion or code actions
  (NIGHT-REPORT-6 (f)). A campaign would therefore test two products: the full engine on 4.35.0
  projects and the reduced one elsewhere — and the result is mostly a measure of that gap.
- **Cost of the campaign**: about 3–4 GB of download and 25–40 GB of disk for five projects
  (table in §3), dominated by each toolchain's Mathlib cache; feasible on a home connection, not
  on the hotspot.

### Top three recommendations

1. **Give every process IDEiL starts a QoS class** (UI thread user-interactive — AppKit does that
   already for the main thread; active-file worker user-initiated; other workers default; `lake
   build`, `vbp build`, docs builds utility, or background when the user is typing), via
   `posix_spawnattr_set_qos_class_np` in `c/ideil_sys.c`'s spawn and `pthread_set_qos_class_self_np`
   for the Lean threads. Measure with the script of §2 and gate with a test: "goal latency under a
   24-process load ≤ 1.2 × idle".
2. **Run the scale campaign in one package on a fast connection**, on FLT and Sphere Eversion
   first (IDEiL's own toolchain, so every feature is exercised), then Mathlib itself (8,624 files,
   2.34 M lines at `v4.35.0` locally), then one 4.36 project for the external engine. The failure
   catalogue method of §4 turns what breaks into BUGS rows with reproduction.
3. **Close the external-engine gap before or with the campaign** (hover, definition, references,
   completion through `lean --server`'s own LSP methods): today 4 of 7 flagship projects would
   show IDEiL at its weakest.

## 1. What to test at scale

| Area | Test | Measure | Budget (proposed gate) |
|---|---|---|---|
| Open | open the project folder; file tree, quick open index (`scanTruncated` at 20,000 paths), git status | time to first frame; time to tree; RSS | first frame ≤ 1 s; tree ≤ 2 s on Mathlib (≈ 8,600 files + `.lake`); quick open complete ≤ 5 s |
| Open file | a 1,500-line Mathlib file (the largest are ~1,500 lines: style limit), a 5,000-line synthetic file, a 50,000-line file | time to highlighted text; time to diagnostics; editor idle CPU | text ≤ 200 ms; diagnostics as `lean` itself + ≤ 10 %; idle CPU ≤ 1 % |
| Elaborate | each file of a random sample of 50 per repo, cold and warm page cache | wall time vs `lake env lean <file>` alone; worker RSS | ≤ 1.1 × the command line; RSS within 10 % |
| Edit | type in a proof in the middle of a 1,500-line file | goal update latency after the keystroke (first goal shown) | ≤ 1.5 × the time `lean --server` needs for the same edit (VS Code's figure, measured on the same file, PERF-PARITY) |
| Navigate | go to definition / references across packages; outline; breadcrumbs | latency per request | ≤ 300 ms for definition on a warm worker |
| Search | Find in Files for a common identifier across Mathlib (2.3 M lines), regex mode, whole word | time to first hit and to all hits; memory | first hit ≤ 300 ms, all ≤ 5 s; RSS growth ≤ 200 MB |
| Blueprint | `vbp build` and the in-process server on a large blueprint (FLT's, Carleson's — both have blueprints, currently in the LaTeX `leanblueprint` form, so a Verso one would be our own conversion: agent B's topic) | build time, server first page, a reload after a chapter edit | as round 6's Noperthedron figures scaled by size |
| Many tabs | open 200 files of Mathlib in turn (round 6's long-session test, at scale) | RSS curve, frame time | flat after the first 50 opens |
| Workers | 8 files open in two groups, each with its own worker | total RSS, swap | ≤ 16 GB on a 64 GB machine; workers beyond a limit are parked (a policy to design) |
| Toolchain mismatch | each repo whose toolchain is not 4.35.0; one whose toolchain is not installed | which features are available; the messages | no crash, a clear message, nothing downloaded or built implicitly (today's behaviour: `Workspace.toolchainProblem?`, `missingDeps`) |
| Failure | kill the worker / `lean --server` during elaboration; fill the disk to 1 GB free; drop the network | recovery, messages | respawn within 2 s; no data loss (recovery copy) |

**Measured on what is local** (the scheduling study below has more): the 1,155-line
`Mathlib/Analysis/SpecialFunctions/Pow/Real.lean`, copied into the project and elaborated by the
supervised engine: **5.35 s** to idle with 0 diagnostics, worker **RSS 1.36 GB** (`/usr/bin/time
-l`: 1.44 GB peak). A hidden GUI instance (`gui-drive.sh`, pixel chrome on, scale 1) launched to
its first frame in **276 ms** (main → first frame, `IDEIL_GUI_TRACE`) on `tests/fixtures/big5k.lean`.

## 2. The scheduling study

### Question

Elaboration time and typing / goal latency on a large project, idle vs. under a concurrent build,
with and without quality-of-service (QoS) classes for the UI thread, the active file's worker
and background builds; how many threads Lean and Lake get; what a performance core per Lean
process would buy on this M2 Ultra (16 performance + 8 efficiency cores, 64 GB).

### Method (measured)

`c/sched/sched.sh` and `sched2.sh`: the supervised engine (`ideil-engine --engine supervised
--goals 15:4`) on `Check/Sched.lean` (imports `Mathlib.Analysis.SpecialFunctions.Pow.Real`;
three small proofs, one by induction with `push_cast; ring`), in an APFS clone of the Mathlib
project, warm page cache (the first, cold run took 13.9 s), 5 runs per condition, wall time of
the whole command (worker start, imports, elaboration, the goal). Load: N copies of a CPU-bound
shell loop, either at the default QoS or started under `taskpolicy -b` (background); the engine
either at its default or under `taskpolicy -c utility` / `-b`. The machine was in normal use by
the owner (light). Raw: `c/sched/run1.txt`, `run2.txt`.

| Condition | runs (s) | median |
|---|---|---|
| idle | 3.84 3.50 3.54 3.52 3.65 | **3.54** |
| 24 burners, default QoS | 4.36 4.44 4.93 5.52 5.58 | **4.93** |
| 24 burners, background QoS | 3.77 3.61 3.67 3.92 3.77 | **3.77** |
| 48 burners, default QoS | 7.02 7.35 7.12 7.52 7.49 | **7.35** |
| 24 burners default; engine at utility QoS | 21.89 21.81 19.86 19.50 18.68 | **19.86** |
| idle machine; engine at background QoS | 32.86 18.09 16.93 17.45 17.11 | **17.45** |

The worker during elaboration: 9 threads, 91–99 % CPU (one core): this file's elaboration is
serial; Mathlib's imports are memory-mapped `.olean`s (no CPU work beyond the mapping).

### Reading

- At 24 default-QoS processes the 16 P-cores are shared: the worker loses 25–55 % (and the
  growth over the five runs suggests thermal / frequency effects as well). At 48 it gets about
  half a core's worth: ×2.
- Demoting the load to background QoS restores idle speed: the scheduler keeps the P-cores for
  default work and runs background work on E-cores (and throttles its I/O). That is the whole
  effect a "dedicated performance core" would have — achieved without affinity.
- The opposite mistake is far worse: a worker at utility or background runs ×5 slower. Today
  IDEiL does not set QoS at all, so everything runs at the default (the inherited class). A GUI
  app launched from Finder gets default for its children; but **a child of a process that was
  itself demoted (App Nap of a hidden window, a background-QoS parent) inherits the demotion** —
  the background test instances hold App Nap off for exactly this reason (`c/ideil_gui_bg.m`).
- Typing latency: the reducer and drawing run on IDEiL's Lean thread and the main thread, both
  in the GUI process. With the build at default QoS, a 16 ms frame budget is still met (F-7's
  frames are 3–4 ms of work) unless all P-cores are busy *and* the UI thread is not
  user-interactive; AppKit's main thread is, IDEiL's Lean thread is not (it is a plain
  `pthread`, `c/ideil_gui_main.c`). Setting it to user-interactive is one call.

### Not measured here (design)

1. **Typing / goal latency under load in the GUI**: a hidden instance with
   `IDEIL_GUI_TRACE=1`, a script that types into a proof every 300 ms and records the time from
   the keystroke frame to the first frame showing the new goal (`expect goals ~ …` with a
   timestamp probe), idle vs. under `lake build` of a cloned project at default / utility /
   background, ×3 runs. Needs a small probe: the time an `expect` was satisfied (today only the
   pass / fail).
2. **A real concurrent build** instead of burners: `lake build` of a fresh clone of IDEiL (574 +
   816 jobs, ~80 s), started with and without `taskpolicy -c utility`, while the engine series
   runs. The burners model the CPU contention; a build adds I/O and memory pressure.
3. **The build's own cost of demotion**: `lake build` at utility vs default on an idle machine
   (utility runs on P-cores when they are free; background does not). The recommendation is
   utility while the user is idle and background while a worker is busy on the active file;
   this needs the measurement.
4. **Many workers**: 8 open files' workers at once, each at default, vs. only the active one at
   user-initiated.

## 3. Repositories, sizes and download cost

Sizes from the GitHub API (`size`, the repository's packed size in KB, fetched today; the
download of a full clone is about that, a shallow clone much less); toolchains from each
repository's `lean-toolchain` on its default branch today.

| Repository | Repo size | Toolchain | IDEiL engine | Blueprint | Why |
|---|---|---|---|---|---|
| `leanprover-community/mathlib4` | 484 MB (local `.git` of the `v4.35.0` checkout: 983 MB) | v4.36.0-rc2 (tag `v4.35.0` exists) | full at tag `v4.35.0`, external on master | — | the largest; 8,624 files / 2.34 M lines locally |
| `ImperialCollegeLondon/FLT` | 39 MB | v4.35.0 | full | LaTeX (leanblueprint) | flagship, IDEiL's toolchain |
| `leanprover-community/sphere-eversion` | 11 MB | v4.35.0 | full | LaTeX | older, geometry-heavy |
| `AlexKontorovich/PrimeNumberTheoremAnd` | 9 MB | v4.35.0 | full | LaTeX | analytic NT, many files |
| `teorth/pfr` | 6 MB | v4.36.0-rc2 | external | LaTeX | the classic blueprint project |
| `fpvandoorn/carleson` | 7 MB | v4.36.0-rc1 | external | LaTeX | large, active |
| `teorth/equational_theories` | 161 MB | v4.29.1 | external | — | very many generated files (stress for tree, search, quick open) |

Per project on disk: the source (as above), plus Mathlib's built cache for that project's Mathlib
version — locally **6.6 GB** decompressed `.lake/build` for Mathlib `v4.35.0` (the whole project
clone is 8.1 GB); Mathlib's cache download is compressed `.ltar` files (the local
`~/.cache/mathlib` holds 1.3 GB, possibly of more than one version; the per-version download size
was not measured). A **new toolchain** (4.36.0-rc2, 4.29.1) is roughly 0.4–0.6 GB more each
(unverified figure; elan installs one per name). Estimate for five projects across three
toolchains: **3–4 GB download, 25–40 GB disk** (each project its own `.lake/packages/mathlib`
with its cache; APFS clones of a common Mathlib checkout share blocks only while the versions
match). The scratch rule of 20 GB per agent would need raising for this package, or one project
at a time with cleanup.

**Never on the hotspot**: `lake exe cache get` is the bulk of the cost. A plan that works on any
connection: one project at a time, at its own toolchain, deleted after its run (keep only the
failure catalogue and the numbers).

## 4. Failure-catalogue method

1. **Fixed script per repo** (a `tests/scale/<repo>.txt` step script plus a shell driver), so a
   run is repeatable: open folder, wait for the tree, quick open three named files, open each,
   wait for idle, query goals at three named positions, Find in Files for two identifiers, go to
   definition at two positions, edit and revert one proof, open 50 files in turn, quit. Every step
   is an `expect` with a time budget; the probe prints `step <n> <ms> <pass|fail> <detail>`.
2. **Measurements** per step: wall time, GUI RSS, worker RSS (`ps`), frames over 16 ms during the
   step (`IDEIL_GUI_TRACE`), messages shown.
3. **A failure** is any of: an `expect` timeout, a crash (crash report under
   `~/Library/Logs/DiagnosticReports`, never VS Code's Crashpad: runs under `crashpad_off.py`), an
   error message the user would see, a frame over 100 ms, a budget of §1 missed, a feature
   reporting "not available". Each becomes a `BUGS.md` row `SCALE-<repo>-<n>` with the step, the
   file and position, the log excerpt, and whether it reproduces on a 30-line extract (a minimal
   case is the goal; most scale bugs are a pathological file, not size).
4. **Classify**: IDEiL bug / engine gap (external engine) / Lean or Lake behaviour (reported to
   the overseer, not filed anywhere) / project's own breakage (the project does not build on its
   pinned toolchain).
5. **Compare against `lake env lean <file>`** and, for interactive latency, against VS Code on
   the same file (PERF-PARITY's harness): a slow step is only IDEiL's if the reference is fast.

## 5. Toolchain mismatches: what the external engine can and cannot do

On a project whose toolchain is installed but differs from 4.35.0, IDEiL spawns that toolchain's
`lean --server` (`Engine/External.lean`) and speaks LSP: diagnostics, goals (`$/lean/plainGoal`
and the infoview's `getInteractiveGoals`), file progress, semantic tokens, document symbols. Not
wired: hover, definition, references, rename, completion, code actions — all of which `lean
--server` offers as standard LSP methods, so the gap is client work, not a missing server
feature. On a project whose toolchain is **not installed**, IDEiL refuses (no download, no build
with its own toolchain: `Workspace.toolchainProblem?`); the user gets the `elan toolchain install`
line. That is safe (SECURITY S-7) and should stay the default; a one-click "install toolchain"
would be an explicit action.

## Not verified

- The burners model CPU contention only; a real `lake build` (I/O, memory) was not run beside the
  engine. The machine was in light use by the owner during the series.
- Goal latency after a keystroke in the GUI under load was not measured (design in §2).
- Lake's job count and the effect of `LEAN_NUM_THREADS` on a build were not measured; the claim
  that a build uses all cores rests on Lake's design and the absence of a `-j` flag in its help.
- Download sizes of Mathlib caches and toolchains are estimates; repository sizes are GitHub's
  packed sizes, not measured clones.
- That thread affinity is unavailable on Apple Silicon rests on XNU's source
  (`thread_policy.c` returns `KERN_NOT_SUPPORTED` when affinity sets are 0, as on arm64:
  <https://opensource.apple.com/source/xnu/xnu-7195.101.1/osfmk/kern/thread_policy.c.auto.html>)
  and an Apple engineer's forum answer (<https://developer.apple.com/forums/thread/703361>); not
  tested here.
