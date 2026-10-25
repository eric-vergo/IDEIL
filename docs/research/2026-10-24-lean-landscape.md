# Lean landscape survey for IDEIL (2026-10-24)

Purpose: establish what "Lean all the way down" can mean today, before scoping
IDEIL (Interactive Development Environment In Lean). Facts below were checked
against the Lean source tree at commit `9e118e97` (2026-10-24), project READMEs,
and release/blog summaries. Items marked *(secondary)* come from search
summaries of pages this session could not open directly.

## 1. Current Lean releases

| Version | Date | Notes |
|---|---|---|
| 4.35.0 | 2026-10-12 | Latest stable. `lake check`, `lake check --paranoid`, bundled external checkers, `vcgen`. |
| 4.36.0-rc1 | 2026-10-14 | Current release candidate. |
| 4.34.1 | 2026-09-24 | Patch: runtime refcount / UB fixes that could in principle prove `False`. |
| 4.33.1 | 2026-08-21 | Fixes from the kernel soundness bug hunt (refcount overflow, GMP < 6.3.0). |

Cadence is roughly monthly minor releases with no strong backwards-compat
guarantee (lean4 `RELEASES.md`). macOS aarch64 (macOS 14+) is a Tier 1
platform *(secondary: language reference, platforms page)*.

Mathlib is deliberately out of scope for now. Relevant only as: a stress test
for any checker (full export is ~6 GB NDJSON, ~691k declarations), and a
dependency we would have to download `.olean`s for (~5 GB) if ever enabled.

## 2. What is still C/C++ in the official toolchain

Measured on the lean4 source tree (`src/`), lines of `.cpp/.h/.c`:

| Directory | LOC | Role |
|---|---|---|
| `runtime` | 17,757 | Object model, refcounting, allocator glue (mimalloc), bignums (GMP or built-in `mpn`), IO, threads, libuv, OpenSSL, CaDiCaL hooks |
| `kernel` | 7,631 | The trusted type checker: `type_checker.cpp`, `inductive.cpp`, `quot.cpp`, `expr/level`, environment |
| `library` | 6,193 | IR interpreter (`ir_interpreter.cpp`), module loading, dynlib, LLVM glue |
| `util` | 3,006 | misc |
| `include` | 3,840 | `lean.h` runtime ABI header used by all generated C |
| `shell`, `initialize` | ~280 | entry point |
| **Total C++** | **~38.7k** | |

Lean-written parts, lines of `.lean`:

| Directory | LOC |
|---|---|
| `src/Lean` (parser, elaborator, server, compiler, meta) | 292,176 |
| `src/Init` | 217,476 |
| `src/Std` | 198,766 |
| `src/lake` | 32,002 |
| of which `Lean/Elab` | 78,269 |
| of which `Lean/Compiler` (new LCNF code generator) | 26,975 |
| of which `Lean/Server` (LSP watchdog + file worker) | 13,300 |
| of which `Lean/Data/Lsp` (LSP types, JSON-RPC, IPC) | 3,437 |
| of which `Lean/Widget` | 1,502 |

So the official stack is ~95% Lean by line count. The C++ that remains is
exactly the pieces that sit *under* the language: the kernel, the runtime, and
the IR interpreter. External third-party dependencies also sit there: mimalloc,
GMP (>= 6.3.0 required; older versions are known-unsound), libuv, OpenSSL,
CaDiCaL (for `bv_decide`).

Compiler status: the new Lean-written compiler (LCNF) took over in 4.22.0
(Aug 2025) and its backend was declared complete in 4.30.0 (May 2026), with C
emission ported from IR to LCNF *(secondary: release notes)*. Output is still C
compiled by the bundled clang (`leanc`). An LLVM backend exists behind a build
flag. Bootstrapping uses checked-in C sources (`stage0/`) generated from Lean
(`doc/dev/bootstrap.md`).

Implication for IDEIL: a 100%-Lean *binary* is not achievable with the official
toolchain. Every Lean program links `libleanrt` (C++) and uses the C ABI in
`lean.h`. The honest formulation is "everything above the runtime/OS boundary
is Lean, and the logical kernel can be Lean too".

## 3. Kernels and verified checkers

Since 4.35.0 the toolchain ships five checkers and two Lake commands:

- `lake check`: exports the project, replays it through the official kernel
  (`leanchecker`, formerly `lean4checker`, in-tree since 4.28.0), fails on
  non-standard axioms. Runs in a bubblewrap sandbox *(secondary; bubblewrap is
  Linux-only, so macOS behaviour needs checking)*.
- `lake check --paranoid`: additionally runs all bundled external checkers plus
  a `leanchecker-paranoid` build using mimalloc secure level 3 so stale
  refcount operations abort instead of corrupting memory (confirmed in
  `src/runtime/CMakeLists.txt`).

| Checker | Language | Independent of C++ kernel? | Verified? | Notes |
|---|---|---|---|---|
| `leanchecker` (official) | C++ | no (it *is* the kernel) | no | ~7.6k LOC. Replays `.olean`s. |
| `lean4lean` (Carneiro) | Lean | partially: direct port of C++ kernel, uses `Lean.Expr` | **in progress**; FRO expects completion "in the next few months" *(secondary: de Moura blog, 2026-10-15)* | Found 3 kernel soundness bugs. Exposes a Lean `addDecl` API (`Lean4Lean.Environment`) that takes `Lean.Kernel.Environment`. Toolchain pin: 4.33.0-rc2. ~1.2x official kernel time on Mathlib. |
| `con-leche` (Breitner / FRO) | Lean | yes: own term representation, does not use `Lean.Expr` | **yes**: `model_exists` and `no_False_declaration` theorems; every accepted environment has a set-theoretic model | Reads lean4export NDJSON. Rejects all axioms except `propext`, `Classical.choice`, `Quot.sound`. Faster than official kernel: 0.69x instructions, 10.7 min vs 28.9 min wall on full Mathlib, 4.3 GiB vs 11.4 GiB RSS. Written and proven by Claude under supervision. Toolchain pin: 4.35.0. |
| `con-ron` (FRO) | Rust | yes | partial: Aeneas-translated refinement proof against con-leche's algorithm; "not high assurance" by its own README | Exists to catch Lean *runtime/compiler* bugs that con-leche inherits. |
| `nanoda` (ammkrn) | Rust | yes | no | Independent since 2019. JSON config, reads NDJSON. One user report of stack overflow on full Mathlib under `--paranoid` *(secondary)*. |

Important trust caveats:

- con-leche's consistency proof assumes ZF (minus infinity/choice) plus an
  ω-chain of Grothendieck universes, bridged to Carneiro's model. It proves the
  *checker* is consistent, not Lean's metatheory in general.
- con-leche, being a Lean program, still runs on the C++ runtime and (by
  default) GMP for `Nat`. Its README calls out a verified bignum library as
  future work. That is why con-ron exists.
- lean4lean deliberately diverges from the kernel in listed places
  (`divergences.md`), e.g. no `reduceBool` native reduction, stricter
  primitive checks, a more complete universe-level decision procedure.

Elaborator hook: the elaborator calls the C++ kernel through
`@[extern "lean_add_decl"]` in `Lean/Environment.lean`. There is a built-in
option `debug.skipKernelTC` (`Lean/AddDecl.lean`) that bypasses the kernel.
Combining that with lean4lean's Lean-side `addDecl` is a plausible way to run
the elaborator with a Lean kernel *in-process*. Nobody appears to ship that
yet; it would be an IDEIL-specific experiment.

## 4. How the Lean IDE stack works today

All of this is Lean (`src/Lean/Server`, `src/Lean/Language`):

- **Watchdog** (`Server/Watchdog.lean`, 1,820 LOC): one process per editor
  session. Speaks LSP over stdio to the editor, spawns one **FileWorker**
  process per open file, forwards messages, restarts crashed workers, keeps
  file contents so it can diff and detect header changes.
- **FileWorker** (`Server/FileWorker.lean`, 1,091 LOC): runs
  `Lean.Language.Lean.process`, which produces an asynchronously-built
  **snapshot tree** (one snapshot per command, nested for tactic blocks). The
  worker reports diagnostics/progress incrementally and answers requests
  (hover, goals, completion, go-to-def) by locating a snapshot and walking its
  `InfoTree`.
- **RPC + widgets** (`Server/Rpc`, `Widget/`): custom `$/lean/rpc/*` methods
  carrying interactive goals, interactive diagnostics (`TaggedText`), and user
  widgets. A user widget is a **JavaScript ES module** registered with
  `@[widget_module]`, rendered by the editor's React-based InfoView
  (`@leanprover/infoview`, TypeScript). ProofWidgets4 is built on this.
- **LSP client pieces already in Lean**: `Lean/Data/Lsp/*` has all protocol
  types and JSON-RPC framing; `Lsp/Ipc.lean` has an `IpcM` monad for driving
  an external LSP process over pipes (used for server tests). The Watchdog is
  itself an LSP client to its workers. An IDEIL front end can reuse all of
  this verbatim.
- **Direct embedding** is also possible: `Lean.Elab.Frontend.process`,
  `IO.processCommandsIncrementally`, and `Lean.Language.Lean.process` are
  library functions. An in-process IDE would skip the LSP layer entirely, at
  the cost of losing crash isolation (a user `#eval` or stack overflow would
  take the editor down; the watchdog design exists precisely to avoid this).

What is **not** Lean in today's IDE: the editor (VS Code, Emacs, Neovim), the
InfoView (React/TS), and user-widget JS. There is no Lean-native InfoView or
editor shipped by the FRO. The FRO's Y4-Part-1 roadmap (Sep 2026 to Feb 2027)
is focused on the web **Workbench** (sandboxed code-server, i.e. VS Code in a
browser), Verso, Blueprints, kernel hardening, and `lake check` follow-ups
*(secondary)*. A native Lean IDE is not on their roadmap. That is the gap.

## 5. UI options for a Lean program on macOS

| Approach | Lean purity | Maturity | Notes |
|---|---|---|---|
| **Terminal (TUI)** via ANSI escapes + raw mode | Highest: only `IO` from the stdlib. | Proven small: `SamuelSchlesinger/lean-editor` is a working modal editor in pure Lean (no C shims, uses `stty` for raw mode). `jonaprieto/lean-termcolor` + `termcolor-layout/widgets/terminal` offer styled text, layout, pure views. | Cannot render JS widgets. Can render `TaggedText` goals/diagnostics natively. Works in any terminal on the Mac. |
| **raylib** via FFI (`funexists/raylean`, macOS-only; `KislyjKisel/Raylib.lean`) | Lean app code, C library underneath, needs Xcode CLT, OpenGL. | Working demos; raylean has an active community. | Immediate-mode drawing; we would write text layout/editor widgets ourselves. |
| **SDL3** via FFI (`oOo0oOo/LeanDoomed`) | same shape as raylib | Tested on Linux only so far. | |
| **GLFW** via hand-written FFI (tutorial repo) | same | tutorial-level | |
| **Cocoa/AppKit** via `objc_msgSend` FFI | Lean app code, ObjC runtime underneath | nothing exists | Most "native Mac" result; most glue to write. |
| **Web view / Electron** | front end would be JS | n/a | Defeats the purpose. |

Note that *any* GUI route goes through C: Lean's own `IO` already does
(libuv, C runtime). The TUI route minimizes the non-Lean surface to the
terminal emulator.

## 6. Build and run constraints on macOS

- Install via `elan`; stable aarch64-darwin builds exist and are Tier 1.
- The toolchain bundles clang (`leanc`) and `lean.h`; executables link against
  the toolchain's runtime library. Third-party FFI libraries (raylib, SDL)
  additionally need Xcode Command Line Tools and the macOS SDK frameworks.
- `lake check` sandboxing uses bubblewrap, which is Linux-only; expect either
  no sandbox or a different mechanism on macOS *(needs verification once we
  have a Mac toolchain in hand)*.

## 7. Candidate layer map for IDEIL

```
 UI            : Lean (TUI or FFI-drawn)                 <- IDEIL writes this
 IDE logic     : Lean (buffers, LSP client, InfoView)    <- IDEIL writes this
 Language srv  : Lean (reuse Lean.Server as-is, or embed Lean.Language.Lean)
 Elaborator    : Lean (as shipped)
 Kernel        : C++ (as shipped)  |  Lean (lean4lean in-process, experimental)
 Re-check      : con-leche (Lean, verified) / con-ron / nanoda via lake check
 Compiler      : Lean (LCNF) -> C -> bundled clang
 Runtime       : C++ + mimalloc + GMP/mpn + libuv        <- not replaceable today
 OS            : macOS
```

## 8. Open scope questions (for discussion)

1. **Where to draw the "Lean all the way down" line**: (a) Lean source for
   everything IDEIL writes, reuse the official toolchain; (b) additionally
   route the elaborator's kernel calls to lean4lean; (c) additionally re-check
   every saved file with con-leche; (d) attempt to shrink the C++ runtime
   (out of reach for an MWE).
2. **UI substrate**: terminal vs raylib/SDL vs AppKit FFI.
3. **Server coupling**: talk LSP to `lean --server` (crash-isolated, reuses
   13k LOC of server code) vs embed `Lean.Language.Lean.process` in-process
   (simpler, faster, less robust).
4. **MWE feature floor**: open/edit/save a `.lean` file, show diagnostics
   inline, show goals at cursor. Everything else (completion, go-to-def,
   widgets, multi-file, Lake projects, Mathlib) is optional.
5. **JS widgets**: drop (TUI/raylib cannot run them), or render only the
   non-JS interactive payloads (`TaggedText`, goals, diagnostics).

## Sources

- lean4 source tree, commit 9e118e97 (2026-10-24): `src/CMakeLists.txt`,
  `src/runtime/CMakeLists.txt`, `src/kernel/`, `src/Lean/Server/README.md`,
  `src/Lean/Environment.lean`, `src/Lean/AddDecl.lean`, `src/Lean/Widget/UserWidget.lean`,
  `src/Lean/Data/Lsp/Ipc.lean`, `doc/dev/bootstrap.md`, `RELEASES.md`
- https://github.com/leanprover/con-leche (README, PERF.md)
- https://github.com/leanprover/con-ron (README)
- https://github.com/digama0/lean4lean (README, divergences.md, bugs-found.md)
- https://github.com/ammkrn/nanoda_lib (README)
- https://github.com/leanprover/lean4export (README, format_ndjson.md)
- https://github.com/leanprover/lean4checker (deprecation notice)
- https://github.com/SamuelSchlesinger/lean-editor, https://github.com/jonaprieto/lean-termcolor,
  https://github.com/funexists/raylean, https://github.com/oOo0oOo/LeanDoomed,
  https://github.com/leanprover/lean-workbench
- Secondary (search summaries only; pages blocked from this session):
  https://lean-lang.org/doc/reference/latest/releases/ (4.35.0, 4.34.1, 4.30.0, 4.22.0),
  https://leodemoura.github.io/blog/2026-10-15-lean-now-ships-with-verified-kernels/,
  https://leodemoura.github.io/blog/2026-8-24-postmortem-for-the-kernel-soundness-bug-hunt/,
  https://lean-lang.org/fro/roadmap/y4-1/, https://lean-lang.org/fro/roadmap/y3/,
  https://arxiv.org/abs/2403.14064 (Lean4Lean paper),
  https://terrytao.wordpress.com/2026/10/09/

## 9. Porting the remaining C/C++ into Lean: feasibility (added 2026-10-25)

Question raised: instead of accepting the C++ floor, port the non-Lean parts of
the toolchain (and the libraries they wrap) into Lean, using the existing code
as a reference implementation and differential-test oracle.

### The structural constraint

Every function the Lean compiler emits for a *boxed* value calls the runtime
ABI in `lean.h` (`lean_inc`, `lean_dec`, `lean_alloc_ctor`, `lean_apply_*`).
Code that implements reference counting or allocation therefore cannot itself
be ordinary Lean: it would call the very functions it defines. This is the
same reason a C runtime cannot be written in GC'd Java. It is a compilation
model constraint, not a line-count problem.

There is one escape hatch already in the compiler. Functions over unboxed
scalars only (`UInt8/16/32/64`, `USize`, `Float`, `Bool`) with no allocation
compile to plain C with no runtime calls, and self tail calls become `goto`
loops (`Lean/Compiler/LCNF/EmitC.lean`, `emitTailCall`). What this subset
lacks is raw memory load/store and address arithmetic. Those are a handful of
`static inline` C primitives (or new compiler intrinsics) and the per-module
`initialize_*` function, which today calls the runtime. With those two
additions, a "systems Lean" dialect exists in which an allocator, refcount
routines, and object layout *could* be written and linked under the existing
symbol names. The FRO is already probing this edge: draft PR
leanprover/lean4#15511 moves reference-count *deletion* into Lean while
explicitly leaving allocation, publication and finalizers in C++.

### Component by component

Sizes are from the lean4 tree at `9e118e97`. Effort figures are my estimates
for a working, differentially-tested port; verification would be extra.

| Component | C/C++ LOC | Pure-function? | Port feasibility | Status / notes |
|---|---|---|---|---|
| Kernel (`src/kernel`) | 7,631 | yes | **done** | lean4lean is exactly this port, with `--compare` against the C++ kernel as oracle. con-leche is an independent, verified alternative. |
| Bignum arithmetic (`mpz.cpp`, `mpn.cpp`, or GMP) | 1,469 (+GMP) | yes | **high** for a checker's `Nat`; **blocked** for the runtime's `Nat` | con-leche's README invites a verified bignum drop-in. The runtime's `Nat` literals compile to `lean_nat_*`, so replacing *that* requires the systems dialect above. |
| IR interpreter (`ir_interpreter.cpp`) | 1,245 | mostly | **medium** | Needed for `#eval` and non-precompiled macros/tactics, so the IDE cannot drop it. A Lean port needs `dlsym` plus a calling-convention trampoline to invoke native symbols; that trampoline stays C (tens of lines). |
| Object model, refcounting, closures (`object.cpp`, `apply.cpp`, `lean.h`) | ~7,600 | no (memory) | **blocked** without the systems dialect; **medium-hard** with it | The actual floor. Hot path; every regression is a global slowdown. |
| Allocator (mimalloc, `alloc.cpp`) | ~10k (mimalloc) | no | same as above | A simple Lean allocator is a few hundred lines; matching mimalloc's speed is not. |
| Compacted regions / `.olean` mmap (`compact.cpp`) | 688 | no | same as above | Needed to import anything. |
| Threads, tasks (`thread.cpp`, `mutex.cpp`) | ~400 | no | thin shims over pthreads | The elaborator depends on `Task` heavily. |
| File/process IO (`io.cpp`, `process.cpp`) | 2,275 | no | **medium**, mechanical | Replace with Lean over ~30 `@[extern]` libc syscall shims. |
| libuv (`libuv.cpp`, `uv/*`) | ~3,300 (+libuv ~50k) | no | **medium** | Only `Std.Internal.Async` uses it. An IDE MWE can avoid it entirely; a kqueue-based Lean event loop is a later, bounded project. |
| OpenSSL (`openssl.cpp`) | 39 (+OpenSSL) | n/a | **drop** | Not needed by an IDE. |
| CaDiCaL (`cadical.cpp`) | 398 (+CaDiCaL ~20k) | yes | **high** feasibility, **low** value now | Only `bv_decide` uses it; its LRAT output is already checked by verified Lean code. A Lean CDCL solver is feasible but slow. |
| C compiler (bundled clang) | n/a | yes | **hard**: needs a native backend | An LLVM emitter exists (`EmitLLVM.lean`, links C++ LLVM). A Lean-written arm64 Mach-O backend is a compiler project in its own right. Third-party `lean-native` claims this; unverified. |
| GUI (raylib/SDL/AppKit) | n/a | no | **medium** | Window + input via ObjC runtime FFI shims; rendering via a Lean software rasterizer into an `IOSurface`/`CALayer`. Doable, but it is a graphics project, not an IDE one. |
| macOS kernel, WindowServer, terminal | n/a | | **never** | |

### What the "soft target" method buys

Porting against a reference works best for pure functions with a clear
input/output oracle: kernel, bignums, SAT, parsers, the IR interpreter. lean4lean
is the existence proof, including the `--compare` oracle flag. It works worst for
the runtime, where the oracle is "whole programs behave identically and no slower",
and where every Lean-side bug is a memory-safety bug.

### Realistic sequencing

1. **Now (MWE):** ship on the official runtime. Adopt the already-ported
   kernel (lean4lean in-process via `debug.skipKernelTC`, or con-leche
   re-check). Zero porting cost, large purity gain.
2. **Next:** port the pure components where porting is bounded and testable:
   Lean `Nat` bignum library for the checker path, IR interpreter, IO shims
   replacing libuv for what the IDE needs.
3. **Later, if still wanted:** the systems dialect (raw memory intrinsics +
   runtime-free module init), then allocator/refcounting/object model behind
   the existing `lean.h` symbol names so the rest of the toolchain is
   unchanged. This is upstream-compiler work that the FRO would need to accept
   or we would need to fork; it is also the step with the most upside for the
   whole ecosystem.
4. **Last:** native backend and GUI stack.

Rough scale, my estimates: step 1 is weeks; step 2 is a few person-months
total; step 3 is a year-class project with soundness risk until proven; step 4
is open-ended.

## 10. Purity-for-performance tradeoffs (added 2026-10-25)

Assumption: IDEIL is a Lean-only IDE. Consequence: all semantic work (parsing,
elaboration, goals, completion) is reused from the toolchain and is already
Lean. The IDE's own hot paths are rendering, input, file/process IO, and
moving data between the editor and the elaborator.

Rule of thumb for accepting non-Lean code: it already ships with the toolchain
or with macOS, it has no logical content (or is cross-checked by a verified
checker), and it sits in a hot loop.

| # | Tradeoff | Non-Lean surface | Gain | Call |
|---|---|---|---|---|
| 1 | Keep the shipped C++ runtime, mimalloc, `.olean` mmap, thread pool | ~18k LOC, already present | Everything. A Lean allocator/refcounter would be slower for years. | Take it. Revisit only as the step-3 research track. |
| 2 | Let the terminal emulator (or a GPU library) rasterize | Terminal.app / raylib / CoreText | Font shaping, glyph caching, compositing for free. A Lean software rasterizer would be large and slow. | Take it. TUI first. |
| 3 | C++ kernel in the interactive loop; verified Lean checker off the critical path | 7.6k LOC kernel | Instant feedback; con-leche/lean4lean run on save or in background and gate "verified" status. | Take it. Purity of the *result* is preserved by the verified re-check. |
| 4 | Native-compile metaprograms (`precompileModules`) rather than interpreting | bundled clang + 1.2k LOC interpreter | 10-100x on tactic/macro code. | Take it for the IDE binary and its own tactics. |
| 5 | Raw-mode terminal via `tcsetattr` shim instead of spawning `stty` | ~10 lines of C | Removes a process spawn per mode switch and a fragile dependency. | Take it. |
| 6 | OS file watching (FSEvents/kqueue) via shim instead of polling | ~50 lines of C | No polling wakeups, instant reload on external edits. | Take it when multi-file matters. |
| 7 | GMP for bignums instead of built-in `mpn` | GMP (>= 6.3.0) | Faster large-`Nat` reductions in numeric proofs. | Neutral: both are C; con-leche/con-ron catch GMP bugs. Use whatever the toolchain ships. |
| 8 | In-process elaborator instead of JSON over pipes | none (this *increases* purity) | Zero-copy access to `InfoTree`/goals; no JSON round-trips, which dominate for Mathlib-sized goals. Cost is crash isolation, not purity. | Prefer, behind an interface that also allows the external server. |
| 9 | JavaScriptCore via FFI for ProofWidgets | Apple-shipped JS engine | Full widget compatibility without reimplementing in Lean. | Optional; functionality rather than speed. Keep as a plug-in point. |
| 10 | libc `wcwidth`/grapheme shims vs Lean Unicode tables | small | Minor; Lean tables are fine. | Stay in Lean. |

Things not worth trading: text buffer structure (rope/piece table in Lean is
fast enough), syntax highlighting (use the server's semantic tokens), JSON
(avoided by #8), hashing and UTF-8 (already in the runtime).
