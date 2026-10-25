# IDEIL overnight build plan

## Context

IDEIL (Interactive Development Environment In Lean) is a Lean-only IDE written in Lean 4, to run on the user's Mac. The survey in `docs/research/2026-10-24-lean-landscape.md` established the layer map (section 7), the four-step program toward "Lean all the way down" (section 9), and the purity-for-performance tradeoffs (section 10), all of which the user accepted. The user wants all four steps attempted in one overnight run, with me as the single continuous orchestrator, at most two Opus 5.5 subagents at a time, maximal autonomy, and heavy UI/stability/usability testing performed by agents driving the real application through screenshots and keystrokes.

User decisions already taken: tests run in-container first (browser-driven terminal), on the Mac via computer use only if it gets linked; on blockers I take the pre-planned fallback and log it; steps 3 and 4 run as parallel stretch tracks once step 1 is green; the native backend targets arm64 Mach-O with an x86_64 ELF twin that is executed here; the final checks include downloading a Mathlib-dependent repo, opening it in IDEIL, and building it.

## What "done" means per step (stated up front)

- **Step 1, MWE IDE: full working product.** Open/edit/save `.lean`, inline diagnostics, goals at cursor, embedded elaborator with an external-server alternative, kernel route through lean4lean when it builds, con-leche verified re-check on save with a visible badge, Lake project awareness (open a file inside a Lake package, imports resolve, build from the IDE). QA-tested by agents in two rounds.
- **Step 2, bounded ports: working libraries integrated into the IDE where they apply.** Bignum (checker path), syscall-shim IO replacing libuv use, Lean IR interpreter with differential tests against the C++ interpreter and used for `#eval` display when self-contained.
- **Step 3, Lean runtime: a vertical slice, not a runtime that runs the IDE.** Allocator plus refcount deletion written in Lean's scalar subset, linked under `lean.h` symbol names into a test binary, differentially tested and benchmarked against the C++ runtime. The emitted C is grep-checked to contain no runtime calls.
- **Step 4, native backend and GUI: vertical slices.** Scalar-subset functions compiled from Lean IR to x86_64 ELF (executed and compared here) and arm64 Mach-O (byte-checked with `llvm-mc`/`llvm-objdump` here, run on the Mac in the morning). GUI backend compiled against a stub here and against raylib on the Mac.

Steps 3 and 4 are research-class. The plan gives them real slots and real acceptance tests, and the morning report states exactly how far each got. I will not call either "done" beyond its slice.

## Environment facts (verified)

- Container: Linux x86_64, 4 cores, 15 GB RAM, ~30 GB free. Cannot run arm64 code; no qemu; apt cannot install new packages (ttyd, zstd, mesa, qemu all unavailable).
- Lean 4.35.0 Linux tarball downloads from GitHub releases (`lean-4.35.0-linux.tar.zst`, HTTP 200). `lean-lang.org` and the elan installer are blocked. No `zstd` binary: decompress with `pip install zstandard` (PyPI is allowed).
- Available: Node 22 + npm (registry allowed), Playwright + Chromium at `/opt/pw-browsers`, Xvfb, tmux, clang/gcc/cmake/make, `llvm-mc`, `llvm-objdump`, python3 (pip works for `pexpect`, `pyte`, `zstandard`).
- GitHub clones work: `digama0/lean4lean` (pins `v4.33.0-rc2`, requires `batteries` at that rev), `leanprover/con-leche` (pins `v4.35.0`, no dependencies, exe target `con-leche`, model-free lib `ConLecheBase`). The 4.35.0 toolchain is documented to bundle the alternative checker binaries; verify on extraction.
- Mathlib: the `.olean` cache is ~5 GB. Its hosts (`lakecache.blob.core.windows.net`, `mathlib4.lean-lang.org`, GitHub releases) are unreachable from this container (verified: connection refused/403). Building Mathlib from source is not feasible on 4 cores overnight. Therefore the in-container WP-15 run uses the same Lake-project code path against a `batteries`-dependent fixture, and the real Mathlib check runs on the Mac (via `scripts/mac-smoke.sh` in the morning, or via computer use if the Mac gets linked overnight). Mathlib `master` pins `v4.36.0-rc1`; the Mathlib fixture pins the Mathlib tag matching `v4.35.0`.
- Branch: all work lands on `claude/ideil-research-scope-az6yia`, pushed after every merge. No PR unless asked.

## Repository layout (Lake package `ideil`, toolchain `leanprover/lean4:v4.35.0`)

```
lakefile.lean, lean-toolchain
Ideil/Core/        Buffer (piece table), Cursor, Undo, Document (load/save)
Ideil/Term/        Ansi, Input (key decoding, bracketed paste), Screen (cell grid, diff render), Raw (FFI to c/ideil_term.c)
Ideil/UI/          Layout, EditorView, InfoView (goals, diagnostics), StatusBar, Help, BuildPanel
Ideil/Engine/      Types (Engine interface), Embedded (Lean.Language.Lean.process + snapshot tree + InfoTree), External (LSP client to `lean --server` via Lean.Data.Lsp / JsonRpc)
Ideil/Project/     Lake workspace detection, `lake setup-file` for search paths, `lake build` runner with streamed output
Ideil/Kernel/      Route (official | lean4lean via debug.skipKernelTC), Verify (con-leche on save via LeanExport NDJSON)
Ideil/Rt/          Step 2: Bignum/, IO/ (syscall shims), Interp/ (Lean IR interpreter)
IdeilSys/          Step 3: Mem (intrinsics), Alloc, Rc, Object; rt-test/ link-override harness
IdeilNative/       Step 4: MIR, Arm64, X64, MachO, Elf, oracle tests
IdeilGui/          Step 4: Screen -> raylib renderer; stub backend for Linux
c/                 ideil_term.c (raw mode, winsize), ideil_sys.c (syscall wrappers), ideil_mem.h (load/store/mmap intrinsics), ideil_fswatch.c; each under 100 lines, counted in docs/PURITY.md
tests/harness/     node-pty + xterm.js + Playwright daemon and CLI (agents' "computer use" surface)
tests/pty/         pexpect + pyte deterministic scenarios
tests/scenarios/   human-readable QA scripts with expected screens
tests/fixtures/    .lean files incl. fault-injection fixtures; a tiny Lake package fixture; a Mathlib-dependent package fixture
scripts/           bootstrap.sh, qa.sh, mathlib-check.sh, mac-smoke.sh
docs/              research/, decisions/ (one file per deviation), qa/ (findings + screenshots), NIGHT-LOG.md, NIGHT-REPORT.md, PURITY.md
vendor/lean4lean   fork as Lake path dependency (only if it builds on 4.35.0)
```

Reuse from the toolchain (no reimplementation): `Lean.Language.Lean.process` and `Lean.Language.ToSnapshotTree` (`src/Lean/Language/Lean.lean`), `Lean.Elab.InfoTree` queries in `src/Lean/Server/InfoUtils.lean`, goal pretty-printing from `src/Lean/Widget/InteractiveGoal.lean` and the `$/lean/plainGoal` handler in `src/Lean/Server/FileWorker/RequestHandling.lean`, LSP types and framing in `src/Lean/Data/Lsp/*` and the `IpcM` pattern in `src/Lean/Data/Lsp/Ipc.lean`, `debug.skipKernelTC` in `src/Lean/AddDecl.lean`, the in-tree `LeanExport` library for NDJSON export, Lake as a library for workspace loading and `setup-file`, `Lean.IR` data types for the interpreter, `src/Lean/Compiler/LCNF/EmitC.lean` as the reference for the native backend's IR consumption.

## Orchestration protocol

- **Slots.** Exactly two agent slots. Code packages run as `general-purpose` agents with `model: "opus"` and `isolation: "worktree"`; QA packages run without worktree against the merged branch. Never a third agent.
- **Briefs.** Every brief is self-contained: goal, pointers to files and docs, hard constraints (toolchain pinned, no edits outside the package's directories, C shims only in `c/` and under 100 lines, every deviation written to `docs/decisions/`), the exact acceptance command(s), and the report format (changed files, test output verbatim, deviations, open issues).
- **Merge gate.** I run each package's acceptance command myself on the merged tree before merging to the branch, then push. A failing acceptance test goes back to the same agent via SendMessage with the failure output, one retry.
- **My loop while both slots are busy.** Review the last merged diff adversarially, run the pty regression suite, update `docs/NIGHT-LOG.md` (state, next briefs, decisions), write the next two briefs, re-arm the heartbeat.
- **Heartbeat.** `send_later` every 40 minutes with "check slots, merge, dispatch, log". Re-armed on every firing. Agent completion notifications are the primary wake; the heartbeat covers lost notifications and keeps the session alive. All state needed to resume from a fresh session lives in `docs/NIGHT-LOG.md`.
- **Time boxes.** Each package gets one 90-minute box; at the box I message the agent to commit what passes and report. Tracks never block each other beyond the stated dependencies.
- **Tracking.** One TaskCreate entry per work package, updated at dispatch, merge, and fallback.

## Test harness (the agents' computer-use surface)

`tests/harness/`:
- `daemon.mjs`: spawns `ideil <file>` under `node-pty` (120x40), attaches an xterm.js page served on localhost, opens it in headless Chromium via Playwright, and exposes a local HTTP API: `POST /keys` (raw key sequence or named keys), `POST /type` (text with per-char delay), `GET /text` (terminal buffer as plain text via `term.buffer.active`), `GET /screenshot` (PNG), `POST /resize`, `POST /restart`, `GET /proc` (RSS, CPU of the app from `/proc`).
- `cli.mjs`: thin CLI over the API so an agent types `node tests/harness/cli.mjs type "theorem t : 1 = 1 := by"`, `… key Enter`, `… wait-for "unsolved goals" 10s`, `… screenshot out.png`, then reads the PNG with the Read tool and asserts on `text`.
- `monkey.mjs`: random keystroke soak with periodic `/text` sanity checks and RSS tracking.
- `tests/pty/`: `pexpect` + `pyte` runner with the same step vocabulary for fast deterministic assertions; `scripts/qa.sh` runs it as the regression suite before every merge.
- Fault injection: fixtures with `#eval` panics, deep recursion (stack overflow), infinite loops, `sorry`, non-standard axioms; `IDEIL_FAULT` env var to force engine errors; `kill -9` of the external server; pty resize storms; 50k-line files; 10k-char paste.
- QA agents write findings to `docs/qa/<round>/FINDINGS.md` with screenshots and file bugs in `docs/qa/BUGS.md` (repro steps in harness CLI vocabulary). Fix packages consume `BUGS.md`.
- Mac: if the user's Mac is linked (Remote Control), a QA package runs `scripts/mac-smoke.sh` via computer use in Terminal.app. Otherwise `mac-smoke.sh` is left ready for the morning.

## Work packages, in execution order

Two packages run at a time (slot A and slot B). Order within each slot is the order listed; "needs" states dependencies across slots.

**Phase 0, me alone:** download and extract Lean 4.35.0 (python `zstandard`), put `bin/` on PATH, record which checker binaries the tarball bundles; `lake new ideil`; hello-world build; confirm `lean --server` responds to `initialize`; clone con-leche and lean4lean into `vendor/`; check Mathlib cache host reachability and start `lake exe cache get` for the Mathlib fixture in the background if reachable; `pip install pexpect pyte`; `npm init` harness with `node-pty`, `@xterm/xterm`, `ws`; write `scripts/bootstrap.sh`; commit scaffold, `NIGHT-LOG.md`, `PURITY.md`; arm the heartbeat; dispatch WP-01 and WP-02.

| # | Slot | Package | Needs | Acceptance |
|---|---|---|---|---|
| 01 | A | Terminal + editor core: `c/ideil_term.c`, `Ideil/Term/*`, `Ideil/Core/*`, `Ideil/UI/EditorView`, main loop, open/edit/save/undo/quit, status bar | Phase 0 | pexpect: open fixture, type, save, disk matches; scroll a 5k-line file; survive resize; `lake build --wfail` clean |
| 02 | B | Engine: `Ideil/Engine/{Types,Embedded,External}` + `ideil-engine` CLI (`--diags`, `--goals L:C`) | Phase 0 | CLI output matches expected diagnostics/goals on 6 fixtures in both modes; both modes agree |
| 03 | A | Integrate engine into UI: async `Task`-driven elaboration, inline diagnostics, goals panel with debounce, UI never blocks; `--engine=embedded\|external`; external auto-restart on crash | 01, 02 | pexpect: error appears, fix clears it, goals at cursor; kill external server, UI recovers |
| 04 | B | Test harness (daemon, cli, monkey, pexpect runner, fixtures, fault injection, `scripts/qa.sh`) | 01 | Round trip against the WP-01 build: type, screenshot, text dump, resize; `qa.sh` green |
| 05 | A | Lake project awareness: `Ideil/Project/*` (workspace detection, `lake setup-file` search paths so imports from the package resolve in both engine modes, `lake build` runner streaming into `BuildPanel`); tiny Lake package fixture | 03 | Open a file in the package fixture, imports resolve, goals shown; trigger build from the IDE, output streams, errors navigate to file:line |
| 06 | B | QA round 1 (agent drives the app via harness screenshots): 15 scenarios incl. faults, unicode, large file, rapid typing, paste, quit-without-save; usability notes | 03, 04 | `docs/qa/round1/FINDINGS.md`, `BUGS.md` populated with repro steps and screenshots |
| 07 | A | Kernel routes: build `vendor/lean4lean` (`Lean4Lean` lib only, bump `batteries`) on 4.35.0 within a 45-min box; `Ideil/Kernel/Route` replaying each command's new constants through lean4lean `addDecl` with `debug.skipKernelTC`; `Ideil/Kernel/Verify`: on save, export via `LeanExport`, run `con-leche`, show badge + timing; status line shows route | 03 | Fixture theorem gets "verified: con-leche"; `sorry`/axiom fixtures flagged; hand-corrupted NDJSON rejected; lean4lean route accepts fixtures or a decision file explains the fallback |
| 08 | B | Fix round 1 from `BUGS.md`; stability hardening; help screen; keybinding discoverability | 06 | All P0/P1 bugs closed with pty regression tests; `qa.sh` green |
| 09 | A | Step 2 part 1: `Ideil/Rt/Bignum` (Nat over `Array UInt64`, differential vs runtime Nat, 10k random cases) and `Ideil/Rt/IO` (file/dir/process over `c/ideil_sys.c` wrappers; IDE code imports no `Std.Internal.Async`) | 07 | Tests green; IDE built on `Ideil/Rt/IO`; `PURITY.md` updated |
| 10 | B | Step 3 slice: `c/ideil_mem.h` intrinsics; `IdeilSys/{Alloc,Rc,Object}` in the scalar subset; purity grep on emitted C; `rt-test/` links overrides for `lean_alloc_small`, `lean_free_small`, `lean_dec_ref_cold`, `lean_alloc_object`, `lean_free_object` | 08 (step 1 green) | Test program output identical under both runtimes; purity grep passes; alloc/free microbenchmark vs mimalloc reported |
| 11 | A | Step 2 part 2: `Ideil/Rt/Interp` Lean IR interpreter (boxed/unboxed values, ctor/proj/case/jmp/ret, calls, primitive table), differential vs `Environment.evalConst` on a 50-program corpus; IDE `#eval` display uses it when self-contained | 09 | ≥45/50 corpus match; mismatches documented |
| 12 | B | Step 4 native slice: `IdeilNative` lowers scalar-only `Lean.IR` decls to a two-target MIR; x86_64 and arm64 encoders; relocatable ELF64 and Mach-O writers; textual asm twin assembled by `llvm-mc` as encoding oracle | 10 | 20 scalar functions: our ELF `.o` linked with `clang` matches Lean's C backend; arm64 bytes equal `llvm-mc`; `llvm-objdump` parses the Mach-O; `mac-smoke.sh` runs them |
| 13 | A | QA round 2: regression of round 1, 30-min monkey soak with RSS tracking, latency perception, help/discoverability review; fixes folded in | 08, 11 | `docs/qa/round2/FINDINGS.md`; soak shows bounded RSS; `qa.sh` green |
| 14 | B | Step 4 GUI slice: `IdeilGui` renders `Screen` cells through a backend interface; stub backend (records draw calls) for Linux tests; raylib FFI backend compiled only on macOS via `mac-smoke.sh` | 12 | Stub tests green; macOS build path reviewed statically |
| 15 | A | Dependency-project check: `scripts/mathlib-check.sh` clones a Mathlib-dependent repo pinned to the `v4.35.0` Mathlib tag, runs `lake exe cache get`, opens a file importing Mathlib in IDEIL (both engine modes), shows goals, runs `lake build` from the IDE, records startup time and RSS. In-container (cache blocked) the same script runs against the `batteries`-dependent fixture; the Mathlib run is executed by a computer-use QA agent on the Mac if linked, else by `mac-smoke.sh` in the morning | 05, 13 | File opens, imports resolve, goals render, build completes from inside IDEIL; screenshots and timings in `docs/qa/deps/` |
| 16 | B | Final regression + `docs/NIGHT-REPORT.md` (per-step status, test results, screenshots, deviations, Mac instructions) | 13, 14, 15 | Report complete; branch pushed |

Then me: final merge, `qa.sh`, push, morning message. If the night runs short, drop order is WP-14, then WP-12; WP-01 through WP-08 and WP-15 are never dropped.

## Fallbacks (pre-approved; each gets a `docs/decisions/` entry)

- Tarball extraction: `zstandard` via pip; else npm `zstd-codec`.
- Bundled checker binaries missing from the Linux tarball: build the `con-leche` executable target from `vendor/con-leche` in the background with `nice -n 10 lake build -j2`; until it exists the badge reads "checker unavailable" and tests use the official `leanchecker`.
- lean4lean on 4.35.0: build only the `Lean4Lean` lib target (not `Theory`/`Verify`), bump its `batteries` requirement from `v4.33.0-rc2` to a 4.35-compatible rev, fix compile errors in a vendored fork. If not green within 45 min: kernel route stays official; verified path carried by con-leche; the Route interface and tests keep a `lean4lean` variant ready.
- con-leche in-process: primary is spawning the `con-leche` binary on the NDJSON export; linking `ConLecheBase` and calling its parse + `checkDecls` path in-process is a stretch inside WP-07.
- Mathlib cache host unreachable from the container: WP-15 runs the full Lake-project flow in-container against a `batteries`-dependent fixture instead (same code path, small download), and the Mathlib run moves to `scripts/mac-smoke.sh` for the morning, or to a computer-use session if the Mac gets linked. Mathlib's pinned toolchain may differ from 4.35.0; the fixture repo pins whatever Mathlib requires and IDEIL's engine uses the project's own toolchain for that file.
- Embedded engine dies on stack overflow in `#eval`: documented as the known cost of in-process mode; QA fault scenarios run in external mode; auto-restart covers them.
- Link-time symbol override fails both ways (archive surgery on `libleanrt.a`, `--allow-multiple-definition`): standalone test binary that calls our allocator directly, benchmarked side by side; report with evidence.
- A package overruns twice: merge what passes, log the gap, move on.
- Session interruption: everything is pushed per merge; `NIGHT-LOG.md` holds the resume state.

## Verification (end-to-end)

1. `scripts/bootstrap.sh && lake build` from a clean clone.
2. `scripts/qa.sh`: full pexpect regression, both engine modes.
3. `node tests/harness/cli.mjs` session: open fixture, introduce an error, screenshot shows inline diagnostic, fix, screenshot shows goals, save, screenshot shows "verified: con-leche" badge.
4. Lake project flow: open a file in the package fixture, imports resolve, `lake build` runs from inside IDEIL with streamed output.
5. Mathlib: `scripts/mathlib-check.sh` clones a Mathlib-dependent repo, fetches the cache, opens a Mathlib-importing file in IDEIL, shows goals, builds from the IDE (in-container if the cache host is reachable, otherwise on the Mac).
6. `lake exe rt-test` under both runtimes with identical output and the purity grep passing.
7. `lake exe native-test`: ELF results equal C-backend results; arm64 bytes equal `llvm-mc`.
8. Morning, on the Mac: `scripts/mac-smoke.sh` (build, run the TUI, run the arm64 objects, build the raylib GUI, Mathlib check if it did not run here). If the Mac is linked overnight, a QA agent runs it via computer use instead.
9. Read `docs/NIGHT-REPORT.md`.
