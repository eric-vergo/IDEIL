# IDEIL night report (2026-10-24/25)

Written by WP-16 at the end of the night, for the morning read. The plan is
[`docs/PLAN.md`](PLAN.md); the timeline is [`docs/NIGHT-LOG.md`](NIGHT-LOG.md); every package has
a status file in [`docs/status/`](status/) and every deviation a file in
[`docs/decisions/`](decisions/). The final regression log (commands and verbatim output) is
[`docs/status/WP-16.md`](status/WP-16.md).

Machine for everything below unless a row says otherwise: Apple M4 Pro, 24 GB, macOS 26.5
(Darwin 25.5), Lean 4.35.0. WP-01..04, 06 and 07 ran first in a Linux x86_64 cloud container
(4 cores); the Mac session took over at commit `f9600d2` (22:57 EDT).

## (a) Verdict per step, against the plan's own "done" definitions

**Step 1, MWE IDE ("full working product"): done, with known limits.** Every item in the
plan's definition exists, is tested, and was re-run tonight: open/edit/save with undo
(WP-01), inline diagnostics and goals at the cursor (WP-03), an embedded elaborator plus an
external `lean --server` alternative (WP-02, `--engine embedded|external|off`), a lean4lean
kernel route (WP-07, `--kernel lean4lean`, lean4lean ported to 4.35 inside its box), the
con-leche re-check on save with a status-bar badge (WP-07; `check: con-leche ✓` seen by hand
tonight, [`docs/qa/final/`](qa/final/)), and Lake project awareness: imports resolve from the
package, Ctrl-B runs `lake build` into a streaming panel, Ctrl-E jumps to the error (WP-05),
including on real Mathlib v4.35.0 in both engines (WP-15). Two agent QA rounds ran (WP-06,
WP-13) with a fix round after each (WP-08; WP-13 fixed its own findings). What is **not**
done: wide characters (CJK, emoji) still corrupt the line (QA1-13); SIGKILL/OOM loses unsaved
edits (QA2-07); the embedded engine costs about 200 KB per declaration, so files over 10,000
lines and files with `#eval` are routed to the external engine by default rather than fixed;
a runaway `#eval` in the embedded engine cannot be stopped; a build error in another file is
named but that file is not opened; Lake runs as a subprocess, not as a linked library; the
Mathlib check uses a generated project, not a cloned third-party repo, and a cold
(no-cache, ~5 GB) download was not measured. Open bugs are in section (g).

**Step 2, bounded ports ("working libraries integrated into the IDE where they apply"):
two of three integrated; bignum is a tested library only.** The syscall-shim IO
(`Ideil.Rt.IO` over `c/ideil_sys.c`, 99 lines) carries document load/save, mtime checks,
`lake setup-file`, the streaming `lake build`, the checker subprocesses and (since WP-13)
stdin; IDE code imports no `Std.Internal.Async` (libuv), enforced by
`scripts/purity-check.sh`. Still on the runtime's IO: the `lean --server` child and its LSP
pipes, the terminal streams, `realPath`, two reads in `Project/Workspace.lean` and two
`withIsolatedStreams` (allow list in [`PURITY.md`](PURITY.md)). The IR interpreter
(`Ideil.Rt.Interp`) matches `Environment.evalConst` on 50/50 corpus programs (target ≥45) and
shows `interp: <value>` on `#eval` lines in the embedded engine; but the `#eval` guard sends
files that contain `#eval` to the external engine by default, so a user sees the display only
with `IDEIL_EVAL_GUARD=off` (or for an `#eval` typed after opening). `Ideil.Rt.Bignum`
(UInt64 limbs) passes 178,995 checks against the runtime `Nat`, but **nothing in the IDE uses
it**: the checker is the bundled con-leche binary, lean4lean and the interpreter use the
runtime's GMP `Nat`. It is 3.3-3.4x slower than GMP at 256-bit mul and 18x at 512/256 divMod.

**Step 3, Lean runtime ("a vertical slice, not a runtime that runs the IDE"): done as a
slice.** The allocator and `lean_dec_ref_cold` are written in Lean's scalar subset
(`IdeilSys/`, 212 Lean code lines, 72% of the slice; the rest is 18 one-line C intrinsics and
7 signature adapters). They are linked under the runtime's real 4.35 entry points (seven
symbols; the plan's `lean_alloc_small`/`lean_free_small` do not exist under `LEAN_MIMALLOC`)
into `rt-test`, whose output is byte-identical to the stock runtime's (re-run tonight:
`IDENTICAL`), and the emitted C passes the purity grep (`sys-purity: PASS`). It is 1.22-1.41x
slower than mimalloc (three runs tonight), about 2-3 ns more per object. Not done, by the plan's own scope: it does not run the IDE; MPZ, Task,
Promise and External objects are leaked rather than finalized; small pages are never returned
to the OS; remote frees migrate to the freeing thread; `object.cpp`/`apply.cpp` primitives are
still C++ (they only allocate through the Lean code).

**Step 4, native backend and GUI ("vertical slices"): arm64 slice done, ELF twin skipped; GUI
slice done.** `IdeilNative` (867 lines, all Lean) lowers scalar-only `Lean.IR` to a MIR,
encodes arm64 and writes a relocatable Mach-O. Its `__text`, relocations and symbols are
byte-identical to `llvm-mc`, `llvm-objdump` parses it, and on this Mac all 20 corpus
functions match Lean's C backend on 1000 argument tuples each, in one object and split
across two objects linked through `ARM64_RELOC_BRANCH26` (re-run tonight: 20/20). The
x86_64 ELF twin the plan asked for was not built (the Mac can execute arm64, so it was
downgraded to "nice to have" at handoff; [decision](decisions/WP-12-elf-twin-skipped.md)).
Not done: boxed values, a register allocator (all-spill), linking native code into any real
binary. `IdeilGui` renders the editor's `Screen` through a backend interface; a recording stub
drives 18 tests and a raylib 6.2 window on macOS shows the same editor (gutter, diagnostics,
goals pane, status bar) through the shared reducer and view (`gui-smoke: PASS` tonight, from
the app's own canvas PNG). Not done or limited: real keyboard input was never exercised by an
agent, no HiDPI, fixed 10x20 cells, glyphs outside a fixed set draw as `?`, no clipboard or
mouse, the window close button quits without asking, and the GUI loop is a ~60-line copy of
the terminal one.

## (b) Work packages

Times are EDT, from git commit timestamps and the NIGHT-LOG timeline. Cloud packages
(WP-01..04, 06, 07) have no recorded dispatch time; their start is the preceding orchestrator
commit, so their durations are approximate. Box = 90 minutes per package (45 for the lean4lean
port inside WP-07). By these timestamps no package reached its box, and the NIGHT-LOG records no retry.

| WP | What | Status | Merge commit | Tests at merge | Dispatched → merged (used) |
|---|---|---|---|---|---|
| 01 | Terminal editor core | done | `2d660b2` | 32 unit, 7 pty | ~21:00 → 21:06 (cloud) |
| 02 | Engines (embedded, external) + `ideil-engine` | done | `adc2213` | 56 engine | ~21:00 → 21:09 (cloud) |
| 03 | Engine in the UI | done | `dc93cf4` | 39 unit, 56 engine, 22 pty | 21:10 → 21:26 (cloud) |
| 04 | Harness, scenarios, `qa.sh` | done | `b2a32fc` | 20 pty, qa.sh PASS | 21:07 → 21:35 (cloud) |
| 05 | Lake project awareness | done | `3140689` | 48 unit, 63 engine, 55 pty | 23:02 → 23:29 (27 min) |
| 06 | QA round 1 | done | `58cc931` | 18 bugs filed, 11 pending scenarios | 21:36 → 22:23 (cloud) |
| 07 | Kernel routes (lean4lean, con-leche) | done | `e5c108a` | 7 kernel, 28 pty | 21:29 → 22:19 (cloud) |
| 08 | Fix round 1 | done (2 P0/P1 partial by design) | `5fe40c8` | 55 unit, 63 engine, 7 kernel, 74 pty | 23:02 → 23:34 (32 min) |
| 09 | Bignum + syscall IO | done | `28c2dfc` | 178,995 bignum, 18 io | 23:30 → 23:44 (14 min) |
| 10 | Step 3 allocator slice | done as a slice | `ae256c3` | rt-test IDENTICAL, sys-purity PASS | 23:31 → 23:52 (21 min) |
| 11 | IR interpreter + `#eval` display | done | `8bac69d` | 50/50 corpus, 55 unit, 3 pty | 23:52 → 00:16 (24 min) |
| 12 | Native arm64 slice | done as a slice (no ELF) | `45a641e` | 20/20 functions, llvm-mc identical | 23:53 → 00:08 (15 min) |
| 13 | QA round 2 + fixes | done | `cc5e931` | 58 unit, 83 pty, soak, latency | 00:17 → 01:14 (57 min) |
| 14 | GUI slice | done as a slice | `da571d5` | 18 stub, gui-smoke PASS | 00:09 → 00:29 (20 min) |
| 15 | Mathlib project check | done (generated project) | `73e6f53` | MATHLIB CHECK PASS, both engines | 00:48 → 01:02 (14 min) |
| 16 | Final regression + this report | done | `debd158` | section (c) | 01:15 → 01:27 (12 min) |

The NIGHT-LOG puts WP-14's merge at 00:48 (when it was logged); the merge commit is 00:29.
WP-15 ran before WP-13 merged ([decision](decisions/WP-15-dispatched-before-WP-13.md)).

## (c) Test results (final regression, this tree)

All green. Full log: [`docs/status/WP-16.md`](status/WP-16.md).

| Command | Result |
|---|---|
| `lake build --wfail` | `Build completed successfully (114 jobs).` |
| `lake build --wfail ideil-engine ideil-test ideil-kernel-test ideil-rt-test ideil-interp-test ideil-gui-test` | `Build completed successfully (132 jobs).` |
| `ideil-test` | `unit: 58 passed, 0 failed` |
| `ideil-rt-test` | `rt bignum: 178995 passed, 0 failed (10529 cases)`, `rt io: 18 passed, 0 failed` |
| `ideil-interp-test` | `interp: 50/50 match` |
| `ideil-gui-test` | `gui stub: 18 passed, 0 failed` |
| `tests/engine/run.sh` | `engine tests: 63 passed, 0 failed` |
| `tests/kernel/run.sh` | `kernel tests: 7 passed, 0 failed` |
| `scripts/purity-check.sh` | `purity-check: PASS` |
| `scripts/sys-purity.sh` | `sys-purity: PASS` |
| `rt-test/run.sh` | `diff verdict: IDENTICAL` |
| `native-test/run.sh` | `native: 20/20 functions match`, `encoding: identical to llvm-mc (6068 bytes)` |
| `scripts/qa.sh` | `Ran 85 tests in 191.553s` / `OK (skipped=2)` / `QA PASS (full, 192s)` (the 2 skips are the Mathlib pty tests, which need `IDEIL_MATHLIB_DIR`) |
| `scripts/gui-smoke.sh` | `gui-smoke: PASS (window up 10000 ms, exit 0; canvas /tmp/ideil-gui.png; …)` |
| `scripts/mathlib-check.sh --reuse-preflight` | `embedded: PASS   external: PASS` / `MATHLIB CHECK PASS` (37 s) |
| Verification item 3 by hand (harness) | error marker + message, fix, goals, Ctrl-S, `check: con-leche ✓ 26 (53 ms)` ([dumps](qa/final/)) |
| `scripts/mac-smoke.sh` | 7 steps PASS, `MAC SMOKE PASS`, exit 0 (table in [WP-16 §4](status/WP-16.md)) |
| `scripts/mac-smoke.sh` re-run by the orchestrator on the merged tree (01:28) | 7 steps PASS, `MAC SMOKE PASS`, exit 0 |

The plan's "Verification (end-to-end)" items, as of tonight:

| # | Item | State |
|---|---|---|
| 1 | `bootstrap.sh && lake build` from a clean clone | PASS (orchestrator, 01:30): `git clone` of the branch into a scratch directory, `scripts/bootstrap.sh` (2.2 s, everything already installed; it re-cloned and patched `vendor/lean4lean` and ran `npm install`), `lake build --wfail` 114 jobs in 14.7 s wall, `ideil-test` 58/0, `tests/engine/run.sh` 63/0 |
| 2 | `qa.sh`, both engine modes | PASS (above) |
| 3 | harness session: error, fix, goals, save, badge | PASS by hand ([`docs/qa/final/`](qa/final/)); the badge reads `check: con-leche ✓`, not "verified: con-leche" |
| 4 | Lake project flow | PASS inside `qa.sh` (`test_project.py`, 14 tests) and in the Mathlib check |
| 5 | Mathlib | PASS (`mathlib-check.sh --reuse-preflight`; fresh project in WP-15) |
| 6 | rt-test under both runtimes, purity grep | PASS |
| 7 | native-test | arm64 half PASS; ELF half not built |
| 8 | `mac-smoke.sh` on the Mac | PASS |
| 9 | read this report | — |

## (d) Key measurements

Latency (WP-13 after its fixes, medians, default 200 ms debounce; WP-02/03/05 numbers are in
their status files):

| Measure | embedded | external |
|---|---|---|
| key echo | 3 ms | 3 ms |
| open → first diagnostic, file in `/tmp` | 266 ms | 338 ms |
| open → first diagnostic, Lake project | 472 ms | 433 ms |
| open → first diagnostic, file inside the IDEIL repo | 670 ms | 639 ms |
| goals after a cursor move | 106 ms | 108 ms |
| Ctrl-B → `Build: exit` (cached) | 310 ms | 310 ms |
| type `#eval` → `interp:` shown | 308 ms | n/a |
| Ctrl-S → `check: con-leche ✓` (ok.lean, WP-07, container) | 0.22-0.33 s | n/a (embedded only) |
| `kill -9` of `lean --server` → diagnostics back (WP-03) | n/a | 1.6-1.9 s |

Memory (RSS):

| Case | RSS | Source |
|---|---|---|
| 30-min monkey soak, engine off (document grows) | 56.5 → 198.8 MB | WP-13 §4 |
| 5-min soaks after the undo budget fix | 56.8 → 78.5 / 69.8 MB | WP-13 §4 |
| 10-min soak, embedded, 1928-line random file | plateau 1.7 GB (+0.7% in the last third) | WP-13 §4 |
| constant-size churn, big5k, engine off | flat 109.7 → flat 77.6 MB after QA2-06 | WP-13 §4 |
| embedded, 5k / 10k generated declarations | 0.98 / 2.0 GB (~200 KB per declaration) | WP-08 memory guard |
| embedded, 50k declarations (container) | OOM at 12.6 GB after ~100 s | QA1-02 |
| Mathlib `Check/Basic.lean` (2 imports), embedded / external app+children | 883 MB / 1239 MB | WP-15 |
| Mathlib `Check/Heavy.lean` (`Pow.Real`), embedded / external | 2196 / 2523 MB | WP-15 |

Mathlib timings (WP-15, warm cache): open to idle 1.7 s (Basic) and 2.8 s (Heavy) embedded,
1.8 / 2.6 s external; con-leche accepts Basic (5 declarations, 73 ms) and Heavy (16,011
declarations, 7.7 s); a fresh project's `lake update` took 75 s with the cache already local.
Tonight's re-run agrees: Basic 1.7 / 1.8 s at 882 / 1239 MB, Heavy 2.5 / 2.4 s at 2174 /
2520 MB (embedded / external), con-leche 5 declarations in 72 ms.

Runtime slices:

| Measure | Value | Source |
|---|---|---|
| Bignum 256-bit mul, Big vs Nat | 3.64M vs 12.15M ops/s (3.3x slower) | tonight |
| Bignum 512/256 divMod, Big vs Nat | 0.54M vs 9.61M ops/s (18x slower) | tonight |
| Interpreter, 50-program corpus | 39.5 ms vs Lean's 7.3 ms (5.4x); ~1 µs per call | WP-11 |
| Allocator lifo-list / fifo-array / random-size / tree-teardown | 1.34 / 1.38 / 1.22 / 1.40x stock | tonight |
| Allocator peak RSS, rt-test scale 4 | 109 MB vs 75 MB stock | WP-10 |
| Native: 27 functions, 6068 bytes of `__text` | lower+encode+write 5 ms, import 88 ms | WP-12 |
| lean4lean replay, 300-command file | 868 ms for 2101 declarations (~5x the C++ kernel) | WP-07 |

## (e) Deviations and fallbacks taken

- Lean test roots moved `Tests/` → `LeanTests/` (case-insensitive APFS) — [decision](decisions/mac-case-insensitive-tests-dir.md)
- On-save check exports only the file's own constants — [decision](decisions/phase0-checker-pipeline.md)
- One cell per codepoint; wide chars misalign — [decision](decisions/WP-01-cell-width.md)
- 0x08 is Ctrl-H (help), not Backspace — [decision](decisions/WP-01-ctrl-h.md)
- One final newline stripped on load, restored on save — [decision](decisions/WP-01-final-newline.md)
- Gutter, goals pane width (needs ≥57 columns), extra keys — [decision](decisions/WP-01-layout.md)
- stdin latency up to ~200 ms with `fread` (fixed in WP-13) — [decision](decisions/WP-01-stdin-latency.md)
- Undo: one step per key, 1000 snapshots (budgeted in WP-13) — [decision](decisions/WP-01-undo-snapshots.md)
- Embedded engine without `lake setup-file` (WP-05 added search paths) — [decision](decisions/WP-02-embedded-setup.md)
- External idle detection via `waitForDiagnostics` — [decision](decisions/WP-02-external-protocol.md)
- `Hooks` reshaped (`poll` gets the `State`, no `Cmd.cursorMoved`) — [decision](decisions/WP-03-hooks.md)
- Diagnostics refresh policy and short engine label — [decision](decisions/WP-03-ui-policy.md)
- Harness: plain-text scenario format, global Playwright — [decision](decisions/WP-04-harness.md)
- Monkey RSS bound applied to a small file — [decision](decisions/WP-04-monkey-rss.md)
- Lake as a subprocess with `--no-build` setup, not a library — [decision](decisions/WP-05-lake-subprocess.md)
- lean4lean replays after the whole version, in one background task — [decision](decisions/WP-07-kernel-checks.md)
- lean4lean ported to 4.35 inside the 45-min box (fallback not needed; Batteries dropped) — [decision](decisions/WP-07-lean4lean-port.md)
- `#eval` files open in the external engine by default — [decision](decisions/WP-08-eval-guard.md)
- Files over 10,000 lines open in the external engine — [decision](decisions/WP-08-memory-guard.md)
- Ask-then-overwrite on external change; CRLF by first line ending — [decision](decisions/WP-08-file-safety.md)
- Messages wrap upwards onto 3 rows; compact help — [decision](decisions/WP-08-ui-layout.md)
- LSP child stays on `IO.Process` — [decision](decisions/WP-09-external-io.md)
- Allocator overrides the 7 real 4.35 entry points via archive surgery — [decision](decisions/WP-10-link-override.md)
- Memory effects threaded through tokens, no closed terms — [decision](decisions/WP-10-scalar-effects.md)
- Interpreter shows `interp:` by re-elaborating the `#eval` term — [decision](decisions/WP-11-eval-display.md)
- Interpreter value representation (one `Value.num`, boxing is identity) — [decision](decisions/WP-11-value-representation.md)
- x86_64 ELF twin skipped — [decision](decisions/WP-12-elf-twin-skipped.md)
- Native IR subset, all-spill allocation, ≤8 register args — [decision](decisions/WP-12-subset-and-abi.md)
- QA2 policy changes (per-process stderr log, one `read(2)` per tick, undo line budget) — [decision](decisions/WP-13-qa2-fixes.md)
- GUI loop duplicated, persistent canvas — [decision](decisions/WP-14-loop-and-canvas.md)
- raylib on the main thread via a custom entry point (second GUI C file) — [decision](decisions/WP-14-main-thread.md)
- WP-15 dispatched before WP-13 merged — [decision](decisions/WP-15-dispatched-before-WP-13.md)
- Generated Mathlib project, not a cloned repo — [decision](decisions/WP-15-generated-project.md)
- Plan fallbacks that were **not** needed: zstd via npm, con-leche from source (the toolchain bundles it), lean4lean fallback to the official kernel, the standalone allocator binary. The Mathlib-in-container fallback was moot: the Mathlib run happened on the Mac (WP-15).

## (f) Product decisions to review

| Decision | Current behaviour | Where | Alternatives |
|---|---|---|---|
| `#eval` guard default | A file containing `#eval` at open uses the external engine; message names `IDEIL_EVAL_GUARD=off\|warn` | `Main.lean`, [WP-08-eval-guard](decisions/WP-08-eval-guard.md) | Default `warn`; or keep embedded when the interpreter can evaluate every `#eval` (WP-11 note). Today it hides the `interp:` display by default. |
| Memory guard at 10k lines | Over `IDEIL_EMBEDDED_MAX_LINES=10000` → external | [WP-08-memory-guard](decisions/WP-08-memory-guard.md) | 20k (≈4 GB) or a guard on elaboration size / RSS |
| File safety | mtime check; second Ctrl-S overwrites; no reload; unreadable files open empty read-only; CRLF kept per file | [WP-08-file-safety](decisions/WP-08-file-safety.md) | `.ideil-conflict` copy, in-editor reload |
| Status bar layout | `IDEIL  path  Ln, Col \| engine ✓ \| kernel: cpp \| check: …`; path shortened from the left; `F1 help` only when it fits, else gray on the message row | [WP-08-ui-layout](decisions/WP-08-ui-layout.md), [WP-13](decisions/WP-13-qa2-fixes.md) | Drop `kernel: cpp` when it is the default (QA2 usability item 1) |
| `interp:` replaces Lean's message | When our interpreter's value equals Lean's, the info reads `interp: <value>`; when different, both show | [WP-11-eval-display](decisions/WP-11-eval-display.md) | Keep Lean's text and mark agreement with a gutter sign |
| Cmd is Ctrl in the GUI | Cmd-S saves, Cmd-Q quits, etc. | `IdeilGui/Keys.lean`, [WP-14 status](status/WP-14.md) §6 | Mac-native Cmd bindings plus Ctrl for terminal habits |
| Check badge while dirty | `check: con-leche ✓` describes the last saved file and stays green while the unsaved buffer has an error (seen tonight, [`02_type_error.txt`](qa/final/02_type_error.txt)) | `Ideil/UI/EngineBridge.lean` | Dim the badge or show `check: stale` while the buffer is dirty |
| GUI close button | Quits at once, even with a dirty buffer (raylib cannot cancel `WindowShouldClose`) | [WP-14 status](status/WP-14.md) §6 | Write a recovery copy on close; or a GLFW close callback |

## (g) Open bugs and known limits

Open bugs from [`docs/qa/BUGS.md`](qa/BUGS.md). No P0 or P1 is fully open; two are mitigated
by the engine guards and left partial by design:

| ID | Sev | Title |
|---|---|---|
| QA1-02 | P0, partial | embedded OOM on a 50k-declaration file; guarded by line count, a 50k file in the external engine still OOMs the worker (editor survives) |
| QA1-06 | P1, partial | a runaway `#eval` cannot be stopped in the embedded engine (guarded files run externally, where Ctrl-R ends the worker) |
| QA1-13 | P2 | wide characters (CJK, emoji) corrupt the line and misplace the cursor |
| QA2-07 | P2 | SIGKILL / OOM kill loses all unsaved edits (recovery is written only from catchable signals) |
| QA2-10 | P2 | embedded engine on a project pinned to another toolchain shows green |
| QA2-08 | P3 | byte 0x08 opens help; terminals sending ^H for Backspace get help |
| QA2-09 | P3 | external-engine panic fills the message rows with the backtrace |
| QA3-01 | P3 | Ctrl-E counter counts warnings and infos (`build 3/3` next to `1 error`) |
| QA3-02 | P3 | build panel on Mathlib is mostly Lake noise; the error can scroll out |

Known limits (not filed as bugs):

- Embedded engine shares the IDE process: a stack overflow in an unguarded `#eval` aborts the
  IDE (the tty is restored and a recovery copy written, but the process dies), and Mathlib's
  ~0.9-2.5 GB sits in the IDE process and is reloaded on every restart.
- The LSP child (`lean --server`) is still on the runtime's `IO.Process` (allow list in PURITY.md).
- ELF/x86_64 native twin not built; native code is not linked into any shipped binary.
- The Lean allocator leaks MPZ/Task/Promise/External objects and never unmaps pages.
- GUI: fixed 10x20 cells, no HiDPI, glyphs outside the atlas ranges draw `?`, no clipboard,
  no mouse, no IME, Ctrl+letter has no auto-repeat, no recovery file, close button quits.
- Jumping to a build error in another file does not open it; one file per process.
- A file inside the IDEIL repo opens ~0.4 s slower (Lake loads IDEIL's own lakefile).
- An empty `$TMPDIR/ideil-stderr-<pid>.log` is left behind after a `kill -9`.

## (h) How to run things on this Mac

```sh
cd ~/Documents/GitHub/IDEIL && source scripts/env.sh     # in every shell
lake build --wfail                                        # builds ideil; `lake build ideil-engine` adds the CLI
./.lake/build/bin/ideil [--engine embedded|external|off] [--kernel cpp|lean4lean|skip] \
    [--checker con-leche|leanchecker|off] FILE.lean
bash scripts/mac-smoke.sh            # the morning smoke test; exit code = number of FAILs
bash scripts/qa.sh [--quick]         # build + unit + full pty regression (about 3 min)
bash scripts/mathlib-check.sh --reuse-preflight   # Mathlib flow in /tmp/ideil-preflight-mathlib
bash scripts/mathlib-check.sh        # same in a fresh /tmp/ideil-mathlib-check (lake update + cache)
lake build ideil-gui && ./.lake/build/bin/ideil-gui FILE.lean      # raylib window (brew install raylib)
bash scripts/preflight.sh            # environment check; also (re)creates /tmp/ideil-preflight-mathlib
```

Environment variables: `IDEIL_ENGINE`, `IDEIL_KERNEL` (default `cpp`), `IDEIL_CHECKER`
(default `con-leche`), `IDEIL_DEBOUNCE_MS` (200), `IDEIL_EVAL_GUARD` (`external`|`warn`|`off`),
`IDEIL_EMBEDDED_MAX_LINES` (10000, `0` = no limit), `IDEIL_INTERP` (`on`|`off`),
`IDEIL_RECOVERY=off` (no `.ideil-recover` files), `IDEIL_NO_ALT_SCREEN=1`, `IDEIL_TOOLCHAIN`
(checker binaries); GUI: `IDEIL_GUI_FONT`, `IDEIL_GUI_SIZE`, and the test hooks
`IDEIL_GUI_DEMO`/`_SHOT`/`_SHOT_MS`/`_QUIT_MS`. Keys: F1 help, Ctrl-S save, Ctrl-Q quit,
Ctrl-G goals pane, Ctrl-R restart engine, Ctrl-B build, Ctrl-E/F8 next build error, Esc hides
the panel.

Engine CLI: `./.lake/build/bin/ideil-engine --engine embedded|external --diags F`,
`--goals L:C F`, `--check F` (con-leche). Harness (drive the TUI from a shell; see
[`tests/harness/README.md`](../tests/harness/README.md)):

```sh
H="node tests/harness/cli.mjs"
$H start --cols 100 --rows 24 -- ./.lake/build/bin/ideil /tmp/x.lean
$H expect "embedded ✓"; $H key C-g; $H text; $H shot name; $H stop
```

**Caveat:** `/tmp/ideil-preflight-mathlib` (7.2 GB, made by `scripts/preflight.sh`) and
`/tmp/ideil-mathlib-check` live in `/tmp` and are gone after a reboot. `mac-smoke.sh` skips
the Mathlib step when the first is missing and says how to recreate it. `mathlib-check.sh`
rewrites `docs/qa/deps/shots/*.txt`; `git checkout -- docs/qa/deps` restores them
(`mac-smoke.sh` does that itself when they were clean).

## (i) Purity ledger summary

Everything IDEIL writes is Lean except these C files ([`PURITY.md`](PURITY.md);
`scripts/purity-check.sh` enforces < 100 lines each):

| File | Lines | Linked into | Why C |
|---|---|---|---|
| `c/ideil_term.c` | 99 | `ideil` | termios raw mode, winsize, signal handlers (crash recovery, SIGWINCH), stderr log |
| `c/ideil_sys.c` | 99 | `ideil` | 18 syscall wrappers (open/read/write/stat/dir/pipe/posix_spawnp/waitpid/kill/clock) |
| `c/ideil_mem.h` | 72 (47 code) | `rt-test` only | 18 `static inline` load/store/CAS/mmap intrinsics |
| `c/ideil_rt_glue.c` | 58 (37 code) | `rt-test` only | 7 signature adapters to the `lean.h`/mimalloc names, counters |
| `c/ideil_gui.c` | 94 | `ideil-gui` only | raylib calls take structs by value |
| `c/ideil_gui_main.c` | 79 | `ideil-gui` only | process entry on the main thread for Cocoa; font loading |
| `native-test/driver.c` | 98 | test only | calls both objects through the platform C ABI |

What is Lean: the editor, UI, engines' glue, project and build handling, kernel-route and
checker orchestration, `Ideil.Rt` (bignum, IO policy, IR interpreter), all allocator/rc policy
in `IdeilSys` (72% of that slice by code lines), the whole native backend (`IdeilNative`,
100% Lean), and the GUI renderer and loop. What is still the toolchain's runtime: the C++
runtime, kernel and IR interpreter, mimalloc, GMP, Lake, the bundled checkers, raylib.
Remaining runtime IO in IDE code, by allow list: `Engine/External.lean` (8 hits, LSP child),
`UI/App.lean` (2), `Term/Ansi.lean` (1), `UI/EngineBridge.lean` (2) and `Engine/Types.lean` (1)
(`realPath`), `Project/Workspace.lean` (2), `Kernel/Verify.lean` (1) and `Kernel/Route.lean`
(1) (`withIsolatedStreams`). `Ideil/Rt/` has none.

## (j) Suggested next steps, in priority order

1. **Periodic recovery write from Lean** (QA2-07): every ~30 s while dirty, so SIGKILL/OOM
   loses at most that much. Small, protects user data.
2. **Wide-character cell widths** (QA1-13): a Lean `wcwidth` table in `Ideil/Term`.
3. **Revisit the `#eval` guard** (section f): keep embedded when the interpreter can evaluate
   every `#eval` in the file, so `interp:` is visible by default; route QA2-10 (foreign
   toolchain) through the same switch.
4. **Embedded memory**: a guard by elaboration size, or supervising the embedded engine in a
   child process (which would also fix the unstoppable `#eval` and the in-process overflow).
5. **Build panel on Mathlib** (QA3-01/02): count only errors, fold module-system warnings and
   the `trace:` line; open the file of a cross-file error.
6. **GUI**: HiDPI, cell metrics from the font, clipboard, a close-with-recovery path, and
   the `App.runWith` refactor that removes the duplicated loop.
7. **Move the LSP child onto `Ideil.Rt.IO`** with an `Fd → IO.FS.Stream` adapter; add a
   second syscall shim for `realpath`.
8. **Native backend**: boxed values (`ctor`/`proj`/`inc`/`dec` as runtime calls), a linear-scan
   register allocator, then linking one real module into a test exe; the ELF twin if Linux
   matters.
9. **Allocator slice**: finalizers for MPZ/Task/External, page return, remote-free queues;
   then run a larger program than `rt-test` under it.
10. **Use `Ideil.Rt.Bignum` somewhere real** (the interpreter's `Nat` primitives are the
    obvious place), after base-2^64 division and Karatsuba.
