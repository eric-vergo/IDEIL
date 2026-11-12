# Scale test 1: IDEiL on PrimeNumberTheoremAnd

Research document of round 7, package R7-S1, 2026-11-12, branch `wt-r7s1` (from main `5e60bf79`, main
merged before the gates). The first run of the campaign designed in [SCALE-TESTING.md](SCALE-TESTING.md),
on its smallest candidate. Method, budgets and catalogue format are that document's (§1, §4). Evidence:
[`s1/`](s1/) (step scripts in `s1/steps/`, run extracts in `s1/runs/`, helper scripts, downscaled
screenshots).

## Summary for the owner

- **Got it offline and it builds.** About 12 MB downloaded (a shallow clone and three small packages); Mathlib
  and its dependencies were APFS clones of the local `v4.35.0` build. `lake build`: 169 s, default target fine.
  104 of the 233 project files do not build on Mathlib `v4.35.0` (the project's own breakage, outside its
  default target), so the largest file cannot be fully checked; the tests use the largest one that can,
  `IEANTN/ZetaAppendix.lean` (5,805 lines).
- **Everything interactive is fast at this size**: first frame 0.4 s, goals / hover / definition 0.2–0.25 s,
  Find in Files 0.6 s, frames 17–20 ms while typing during elaboration and while scrolling, idle CPU under
  0.5 %, a 10-minute soak with no memory growth, a killed worker back in 1.4 s.
- **Find in Files is correct**: ten kinds of query checked against an independent count over the same files
  (plain, smart case, Unicode, whole word, regular expressions, the 2,000-hit cap): every count matches. One
  input problem: the Lean abbreviation input is active in the search box (`\chapter` becomes `χapter`).
- **Two large problems, both about elaboration, neither visible on the small test projects**:
  1. The engine elaborates **3.3–3.4× slower than `lean`** on large files (ZetaAppendix 62–69 s vs 18–21 s;
     Wiener 29 s vs 9 s; on Rokicki's ≤ 300-line files 1.04–1.21×). Cause measured: Lean's parallel proof
     elaboration (`Elab.async`) is off in IDEiL's engine.
  2. **One engine for the whole app**: every switch to another project file — a tab, the other editor group,
     Go to Definition into the project and Back — throws the worker away and re-elaborates from scratch. Going
     to a lemma in `ZetaBounds.lean` and back costs 24 s + 60 s.
- Plus five medium problems: worker memory +34–38 % over `lean`; references answered "No references found"
  while the file re-elaborates; the math preview skips every docstring inside `@[…]` (1,598 in this project:
  most of its mathematics); the LaTeX `blueprint/` folder is taken for a Verso blueprint (`unknown executable
  vbp`); the search-box abbreviations.

### Top three recommendations

1. **Turn on `Elab.async` in the worker** (with the deterministic message order that WP-02 wanted done another
   way, e.g. sorting by position) and find the remaining 1.75× (high system time). Size M.
2. **A worker per open file, with a cap** (an LRU of parked workers, the active file's worker never parked), so
   that a tab switch or a jump and Back does not re-elaborate. Size L; this is also the "many workers" policy
   SCALE-TESTING §1 asks to design.
3. **Run the full campaign after 1 and 2**, on FLT and Sphere Eversion next: on this project every other
   measurement passed, so a campaign now would mostly re-measure these two.

## 1. Setup

| Item | What was done | Size / result |
|---|---|---|
| Source | `git clone --depth 1 https://github.com/AlexKontorovich/PrimeNumberTheoremAnd /tmp/pnt7` at `938912b` | `.git` 2.5 MB, checkout 13 MB; GitHub `size` 9,399 KB |
| Toolchain | `leanprover/lean4:v4.35.0` (IDEiL's) | installed already |
| Mathlib, plausible, LeanSearchClient, importGraph, proofwidgets, aesop, Qq, batteries, Cli | `cp -c -R` from `/tmp/ideil-preflight-mathlib/.lake/packages` (same revisions, Mathlib `56a00585`), built `.lake` included | no download |
| checkdecls `3d425859` | `cp -c -R` from `/tmp/noper5/.lake/packages` | no download |
| PrimeCert `916ee9c3`, leancert `d3e7f686`, LeanArchitect `9f3bb539` | `git init` + `git fetch --depth 1 origin <rev>` + checkout | 540 KB, 8.7 MB, 432 KB (API sizes 5.3 MB, 4.9 MB, 0.3 MB) |
| Manifest check | every package's `HEAD` and `origin` URL set to and checked against `lake-manifest.json` (Lake re-clones on a URL mismatch) | 13 of 13 match |
| `lake build` (default target) | `/usr/bin/time -l` | **169 s wall**, 943 s user, 916 s sys; peak RSS 4.3 GB; 4,178 jobs (the Mathlib side replayed); 103 project modules; no download, no cache fetch |
| `lake build <the other 130 modules>` | by module name | 369 s; peak RSS 11.8 GB (`FKS2Cor24CheckedNumerics`, 309 s alone); 26 build, **104 of 233 do not** (`s1/build2-failures.txt`, `s1/unbuilt-modules.txt`) |

The failures are the project's: unknown constants (`Finset.factorization_lcm`, `Real.continuous_mul_log`),
failed rewrites and an unknown tactic in most of `IEANTN/` (not imported by the root module), `Unused/`, and
PrimeCert pinned at `v4.33.0` against Mathlib `v4.35.0`. The largest file, `IEANTN/CH2/CH2_part1.lean` (6,478
lines), imports `IEANTN.PrimaryDefinitions`, which does not build; it is the missing-import case below.

**Runs**: on an APFS clone `/tmp/pnt7-run` (the pristine built `/tmp/pnt7` is kept). GUI: hidden background
instances of this worktree's `ideil-gui` through `s1/gui.sh` (`docs/qa/round7/tools/qa2_run.sh`: isolated
home and config, stderr stamped in ms since launch, `IDEIL_GUI_TRACE=1`, pixel chrome and git on), the
process tree sampled each second by `s1/psmon.sh`. Engine alone: `s1/ref.sh` (`lake env lean` vs
`ideil-engine --engine supervised`, `/usr/bin/time -l`). Terminal: `s1/tui_pnt.py` through the pty harness.
Comparison: an APFS clone of `/tmp/rok5`. The machine (M2 Ultra, 24 cores, 64 GB) carried other agents'
suites (load ≈ 8) throughout.

Test files: `IEANTN/ZetaAppendix.lean` (5,805 lines, 17 imports, 16 errors on this Mathlib: the largest whose
imports build), `Wiener.lean` (4,391, clean), `IEANTN/Erdos392.lean` (3,180, the slowest clean module),
`PrimeNumberTheoremAnd.lean` (the root: 101 imports), `Mathlib/Analysis/SpecialFunctions/Gamma/StripBounds.lean`
(705), `ZetaConj.lean` (74), `IEANTN/CH2/CH2_part1.lean` (6,478, an import not built).

## 2. Measurements

### Elaboration and memory (engine alone, warm second pass; `s1/ref.txt`)

| File | lines | `lean` wall | IDEiL wall | ratio | `lean` RSS | IDEiL RSS |
|---|---|---|---|---|---|---|
| ZetaConj | 74 | 2.98 s | 5.26 s | 1.77 | 1.59 GB | 1.74 GB |
| StripBounds | 705 | 4.39 s | 8.76 s | 2.00 | 1.53 GB | 1.70 GB |
| Wiener | 4,391 | 8.81 s | 28.77 s | **3.27** | 2.30 GB | 3.07 GB |
| Erdos392 | 3,180 | 19.15 s | 51.40 s | 2.68 | 4.10 GB | 4.54 GB |
| ZetaAppendix | 5,805 | 21.17 s | 62.88 s | **2.97** (3.4 against the 17.6–17.8 s runs) | 2.88 GB | 3.83 GB |
| root (101 imports) | 102 | 3.72 s | 5.69 s | 1.53 | 3.64 GB | 3.64 GB |
| CH2_part1 (import missing) | 6,478 | 1.90 s | 5.24 s | — | 0.66 GB | 0.72 GB |
| Rokicki `Defs.lean` | small | 4.65 s | 4.86 s | 1.04 | 1.11 GB | 1.16 GB |
| Rokicki `CharacterSums.lean` | ≤ 295 | 5.55 s | 6.71 s | 1.21 | 1.70 GB | 1.82 GB |

Diagnostics agree with `lean` (ZetaAppendix: the same 16 errors; CH2_part1: the same missing-`.olean` message).
The small files' fixed cost (≈ 2–4 s) is the worker start and import; the large files' factor is elaboration.

**Cause** (`/usr/bin/time -p`, Wiener): `lean` default real 8.6 s / user 33.3 s (parallel);
`lean -DElab.async=false` real **28.8 s** / user 26.7 s — the engine's time; the engine with
`IDEIL_ELAB_ASYNC=1` real 14.6 s / user 43.2 s / **sys 23.9 s**. ZetaAppendix: `lean` 17.8 s, `lean
-DElab.async=false` 52.2 s, engine with `IDEIL_ELAB_ASYNC=1` 31.1 s (sys 99 s against `lean`'s 50 s), same 16
diagnostics at the same positions. So `Elab.async` explains about two thirds of the gap; the rest comes with
unusually high system time and is not explained here.

**In the GUI** (ZetaAppendix): elaborated to end ("supervised ✓") 58–69 s after launch over seven runs; Wiener
29.2 s (as the CLI). Worker peak 3.84 GB (4.3 GB after a Restart plus an edit), the app 250–430 MB.

### Open, navigate, search (GUI, warm worker unless said; `s1/runs/`)

| Operation | PNT (ZetaAppendix unless said) | Rokicki `PartialSums.lean` | Budget | |
|---|---|---|---|---|
| first frame (from `main`) | 388–451 ms | 292 ms | ≤ 1 s | pass |
| engine known to be the Lake one ("supervised", first `⟳`) | at the first frame (452 ms) | same | — | |
| file tree populated | ≤ 3 s (blank rows at the first frame; full by the first probe after it) | — | ≤ 2 s | not measured exactly |
| goals at a position (top 79, middle 1789, bottom 5728) | 216 / 224 / 249 ms | 209 ms | — | |
| hover (Mathlib `riemannZeta`; project `Zeta0EqZeta`) | 211 / 216 ms | 221 ms | — | |
| Go to Definition: into Mathlib / into the project (tab shown) | 0.25 s / 0.25 s | 0.14 s | ≤ 300 ms | pass |
| Find All References (message, file-local, other files counted) | 2.2 s | 0.2 s | — | |
| outline (Go to Symbol in File) | < 20 ms | — | — | |
| Find in Files `riemannZeta` (1,341 hits, 36 files), all results | 0.64 s | 0.96 s (1,296) | first ≤ 300 ms, all ≤ 5 s | all pass; first: results only arrive complete |
| regex `(theorem|lemma)\s+\w*[Zz]eta` (265) | 0.57 s | — | as above | pass |
| TUI Find in Files `riemannZeta` | 0.71 s | — | as above | pass |
| idle CPU after elaboration (`qa2_cpu.sh`, 20 s) | 0.45 % (ZetaConj 0.25 %) | 0.25 % | ≤ 1 % | pass |
| app CPU while the engine elaborates (unscripted) | 1.05 % (2 frames/s) | — | — | |

### Typing, scrolling, edits (`s1/runs/type_za.txt`)

`IDEIL_GUI_TRACE` frame times (the Lean side of a frame, including `EndDrawing`'s vsync wait):

| Action | frames | median | p90 | max |
|---|---|---|---|---|
| 24 keystrokes at the end of ZetaAppendix during its first elaboration | 169 | 17.6 ms | 17.7 ms | 20.1 ms |
| 60 wheel steps | 120 | 17.2 ms | 17.5 ms | 18.7 ms |
| 40 PgDn / 40 PgUp | 81 / 80 | 17.1 / 17.3 ms | 17.5 / 17.6 ms | 19.8 / 17.7 ms |

Typing at the end did not restart the elaboration (idle at 63.7 s, the normal time). TUI keystroke echo
(pty, 20 keys during re-elaboration): median 14.0 ms, max 14.9 ms (includes the 10 ms poll).

Edit → idle again: a space at the end of a proof line near the **bottom** (line 5728): **0.54 s**; the same
near the **top** (line 79): **60.5 s** (everything after the edit, as Lean's incrementality gives; `lean
--server` would take about the `Elab.async` time).

### Several files, jumps, workers (`s1/runs/many.txt`, `jump.txt`)

| Scenario | Workers | Memory | Cost |
|---|---|---|---|
| 20 project files opened in turn (Go to File, 2 s apart), one group | 23 worker processes started, never more than 1 live (2 for a moment at a handover) | worker ≤ 3.2 GB, app ≤ 251 MB | each switch elaborates the new file from scratch |
| split: Wiener in the second group, then focus back to the first | still 1: Wiener's worker ended when the first group's file got focus | — | the first group's file re-elaborated |
| ZetaAppendix → Go to Definition into `ZetaBounds.lean` → 3 s → Back | new worker for ZetaBounds, then a new one for ZetaAppendix | — | **24 s + 60 s** |
| ZetaAppendix → Go to Definition into Mathlib (`RiemannZeta.lean`, read-only) | unchanged: no engine for dependency files, ZetaAppendix's worker kept | — | none |

### Long session, restart, kill (`s1/runs/soak.txt`, `restart.txt`)

| Test | Result |
|---|---|
| soak: 670 s of scripted navigation in Wiener (820 actions: Go to Line, hover, page keys, wheel, Find in Files), 41 hang checks | all passed; one worker throughout; app 282 → 274 MB (max 289), worker 3,134 → 3,191 MB: **no growth** |
| Lean > Restart Engine 20 s into the elaboration | "Restarting engine", busy at once, idle 60 s later with the same 25 diagnostics |
| SIGKILL of the worker 20 s into a re-elaboration | a new worker 1.4 s later (budget respawn ≤ 2 s: pass), no message, unsaved edit kept, idle 60 s after the kill; the status bar shows 0 errors / 0 warnings until then (16 / 9 before) |

### Other features on this project

| Feature | What happened |
|---|---|
| Missing import (CH2_part1) | error at line 1 with Lean's `object file … does not exist` message, Problems 1, message "project: imports not built: run build (F7)"; F7 runs `lake build`: "Build: exit 0 in 2.1 s, 0 errors"; the error stays (catalogue 8) |
| Blueprint (LaTeX, `blueprint/src/*.tex`) | status item "blueprint"; Blueprint > Build runs `lake exe vbp build --verbose`: `error: unknown executable vbp`, "Build: vbp build: exit 1 in 1.0 s, 0 errors", then "Blueprint build failed (exit 1); see the Build panel", status "blueprint · rebuild failed: stale all" (`s1/blueprint_latex.jpg`) |
| Sorry Tracker | "231 sorries in the project" (`grep`: 262 `sorry` words in `.lean` files outside line comments; the difference is plausibly block comments and docstrings: not checked one by one) |
| Git | branch `main` in the status bar, Git > Refresh "Git refreshed" |
| Math preview | `blueprint_comment /-- … -/` formulas render (5 on ZetaAppendix's first screen); none of the `@[blueprint (statement := /-- … -/)]` ones (catalogue 5) |
| TUI | first screen 0.26 s, idle at 68 s on ZetaAppendix, search as above |

## 3. Find in Files: correctness

`s1/search_truth.py` re-implements the search's file walk (`Ideil.Project.Tree.walk`: skips `.lake`, `.git`,
`node_modules`, `.DS_Store`, `.olean` / `.ilean` / `.o` / `.icns` / recovery files; no `.gitignore` rules,
unlike quick open) and its file filter (over 2 MB, a NUL byte, not UTF-8) and counts matches with Python's
`re`, smart case. IDEiL's counts from the `search` probe (`s1/search.txt`):

| Query | Mode | Ground truth (hits / files) | IDEiL | |
|---|---|---|---|---|
| `riemannZeta` | plain (case-sensitive: upper-case letter) | 1,341 / 36 | 1,341 | ✓ |
| `zeta` | plain (case-insensitive) | 3,606 / 64 | 2000+ (cap) | ✓ cap shown |
| `ζ` | plain | 729 / 29 | 729 | ✓ |
| `simp` | plain | 9,636 / 184 | 2000+, first file `PULL_REQUEST_STYLE.md` (3) as the truth | ✓ cap shown |
| `‖·‖` | plain | 6 / 4 | 6 | ✓ |
| `term` | whole word | 389 / 53 | 389 | ✓ |
| `(theorem|lemma)\s+\w*[Zz]eta` | regex | 265 / 28 | 265 (also with abbreviations off) | ✓ |
| `^theorem\s` | regex | 3,954 / 195 | 2000+ | ✓ cap shown |
| `\$[^$]+\$` | regex | 6,808 / 68 | 2000+ | ✓ cap shown |
| `\chapter` | plain | 10 / 1 | **0: the box turned it into `χapter`**; 10 with View > Unicode Abbreviations off | ✗ input |

The cap is 2,000 hits (`Search.searchFiles`, `cap := 2000`); the Search tab's badge says `2000+`, and the hits
kept are the first in path order. VS Code's default cap is 20,000.

## 4. Failure catalogue

Severity for a user working on this project. Classes as SCALE-TESTING §4: IDEiL bug / engine gap / Lean or
Lake / project.

| # | Sev. | Class | Failure | Reproduction | Evidence | Suspected cause |
|---|---|---|---|---|---|---|
| SCALE-PNT-1 | high | IDEiL | Elaboration 3.3–3.4× `lean` on large files (budget 1.1×) | `ideil-engine --engine supervised --diags PrimeNumberTheoremAnd/Wiener.lean` vs `lake env lean` in the project | `s1/ref.txt` | `Elab.async` off unless `IDEIL_ELAB_ASYNC=1` (`Ideil/Engine/Embedded.lean:75-80`, decision WP-02: deterministic message order); with it on still 1.75× with high system time (unknown) |
| SCALE-PNT-2 | high | IDEiL | Any switch to another project file re-elaborates from scratch: tabs, the other group, Go to Definition into the project and Back (24 s + 60 s) | `s1/steps/jump.txt`, `s1/steps/many.txt` on ZetaAppendix / 20 files | `s1/runs/jump.txt`, `many.txt` (worker pids) | one engine per app (`Ideil/UI/EngineBridge.lean`: "Owns one `Ideil.Engine.Engine`"); `openDoc` respawns the worker for a second document (`Ideil/Engine/Supervised.lean`, `openDoc`: "a second document would import again inside the same worker: start a new one") |
| SCALE-PNT-3 | medium | IDEiL | Worker RSS 34–38 % above `lean` on large files (budget 10 %) | as 1 | `s1/ref.txt` | info trees and snapshots kept for goals (`internal.cmdlineSnapshots` off, WP-02) — expected in part; not split further |
| SCALE-PNT-4 | medium | IDEiL | Find All References during a re-elaboration: "No references found" (the CLI finds `1789:9-1789:20`); also file-local only (other files only counted by text) | jump to `ZetaBounds.lean` and Back, then References at 1789:12 at once (`s1/steps/explore_za.txt`) | `s1/refs_during_reelab.jpg`, `runs/explore_za.txt` | the answer of a not-yet-elaborated position is shown as final (`Ideil/UI/RunNav.lean:278`); should wait or say the file is still being checked |
| SCALE-PNT-5 | medium | IDEiL | Math preview never renders docstrings inside an attribute: 1,598 `statement` / `proof` docstrings in 54 files, most of this project's mathematics | `s1/math_attr_repro.txt` (17 lines, engine off): 2 of 4 docstrings render | `s1/math_attr_repro.jpg`, `runs/mathx.txt`, `runs/math.txt` (ZetaConj: `ready 0`) | the lexer makes `@[` … `]` one `.attribute` span, comments and strings inside included (`Ideil/Lang/Lex.lean:209`, `:389-392`), so `MathScan.commentRegions` (`Ideil/Lang/MathScan.lean:319`) sees no comment; the same text is also not coloured as a comment |
| SCALE-PNT-6 | medium | IDEiL | A LaTeX (leanblueprint) `blueprint/` folder is taken for a Verso blueprint: status item, Blueprint > Build → `unknown executable vbp`, "exit 1 … 0 errors", "rebuild failed: stale all" | open any PNT file, Blueprint > Build | `s1/blueprint_latex.jpg`, `runs/build_bp.txt` | `Workspace.blueprint?` accepts any `blueprint/` directory (`Ideil/Project/Workspace.lean:198`); should require a Verso marker and say "LaTeX blueprint (leanblueprint): not supported" |
| SCALE-PNT-7 | medium | IDEiL | Unicode abbreviations rewrite the Find in Files query: `\chapter` → `χapter`, 0 hits, no hint; TeX commands cannot be searched as typed in a LaTeX-heavy project | Find in Files, type `\chapter`, Enter | `s1/search.txt` | the abbreviation input is active in the pick's input row (not traced to the line) |
| SCALE-PNT-8 | low–medium | IDEiL | "imports not built: run build (F7)" when the import is outside the default target: F7 builds the default target, reports success, the error stays, nothing more is said | open `IEANTN/CH2/CH2_part1.lean`, F7 | `s1/runs/build_bp.txt`, `s1/missing_import.jpg` | Build is `lake build --no-ansi` (`Ideil/Project/Build.lean:126`); the hint (`Ideil/Project/Setup.lean:281`) could name the module and offer `lake build <module>` |
| SCALE-PNT-9 | low | IDEiL | Diagnostics vanish (0 / 0) while a respawned worker re-elaborates; the worker's death is not mentioned | kill the worker mid-elaboration (`s1/steps/restart.txt`) | `s1/restart_killed.jpg` | the new worker starts with empty diagnostics; VS Code keeps the stale ones marked |
| SCALE-PNT-10 | low | IDEiL (missing) | No workspace symbol search (only Go to Symbol in File); search results not streamed (first hit = all); cap 2,000 | — | §2, §3 | features not built |
| SCALE-PNT-11 | low | IDEiL | Go to File: the query and Enter in the same frame close the picker without opening anything (one frame between them works) | script `type <path>` then `key Enter` | `s1/runs/qo2.txt` | Enter handled before the filtered list of that frame (not traced) |
| SCALE-PNT-12 | — | project | 104 of 233 modules do not build on the pinned Mathlib (outside the default target) | `lake build <module>` | `s1/build2-failures.txt` | the project's `IEANTN/`, `Unused/`, PrimeCert `v4.33.0` |

Harness notes (not product bugs, but they mislead measurements): a scripted instance draws every frame while
steps remain (`IdeilGui/Script.lean:411`, `frameWanted`): idle CPU read 25 % until the scripts ended before
the sampling; `qa2_cpu.sh` reads a stale `pid` file when a run name is reused (both noted for whoever writes
the campaign's driver).

## 5. What this means

**For the full campaign.** The method works offline when the project's Mathlib matches a local build (here no
cache download at all); the budgets of SCALE-TESTING §1 are mostly met by today's build at 233 files /
172,000 lines. The two failures are not specific to this project and will dominate every larger one (FLT's
files are as large). Running the campaign before fixing them would re-measure them; after them, the campaign's
remaining questions are the ones this project is too small for: tree and quick open at Mathlib's 8,600 files,
search over 2.3 M lines (here 0.6 s for 172,000 lines, so roughly 13× more there — over the 5 s budget if it
scales linearly: an extrapolation), and the external engine on the 4.36 projects. A step-script driver for
the campaign must end its scripts before sampling CPU (harness note above).

**For round-7 priorities.** Elaboration speed (async) and a worker per open file (with parking) are the
largest user-visible gaps found so far at scale — larger than any rendering or navigation issue: navigation
latencies on PNT are the same as on Rokicki. The math-preview gap in attributes is cheap (S) and hits exactly
the blueprint-style projects IDEiL targets; the LaTeX-blueprint detection (S) and the search-box abbreviations
(S) likewise.

## Not verified

- The kernel re-check ("check: running" after open) and its cost on large files: seen, not measured.
- The Sorry Tracker's 231 against the project (only the total compared with `grep`).
- The exact time until the file tree is populated, and git status timing (status shown, refresh works).
- GUI keystroke-to-screen latency beyond the frame times (the frame trace is the Lean side of a frame; the
  OS input path is not in scripted runs); real-input runs were not made.
- Where the remaining 1.75× of the async engine (high system time) goes.
- Behaviour with several workers at once (the build has one; nothing to measure).
- Comparison against VS Code / `lean --server` on the same edits (PERF-PARITY's harness was not run here).
- The project files that do not build (most of `IEANTN/`, the largest file) beyond the missing-import message.
- All timings carry other agents' load on the machine (load ≈ 8 of 24 cores).
