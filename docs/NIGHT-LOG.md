# Night log

Resume protocol for a fresh session: read this file, then `docs/status/WP-*.md`, then `git log --oneline -20`. Toolchain lives at /opt/lean/lean-4.35.0-linux (rebuild with scripts/bootstrap.sh). Branch: claude/ideil-research-scope-az6yia. Two agent slots max.

## State

- Phase 0: toolchain installed (bundles con-leche, con-ron, nanoda_bin, lean4lean, leanchecker, leanexport in bin/); scaffold builds; node-pty, pexpect, pyte installed. Bundled `lean4lean` binary reports "incompatible header" on the toolchain's own oleans, so the kernel route will build lean4lean from source (WP-07).
- WP-01 merged (2d660b2): editor core, 32 unit + 7 pty tests green.
- WP-02 merged (adc2213): embedded + external engines, 56 engine checks green; embedded open-to-idle ~200 ms, external ~390 ms.
- WP-03 merged (dc93cf4): inline diagnostics + goals pane in both engines; 39 unit, 56 engine, 22 pty tests green. Open-to-first-diagnostic 0.1-0.4 s embedded, 0.3-0.5 s external.
- WP-04 merged (b2a32fc): harness daemon/cli/monkey, scenarios, stress tests; scripts/qa.sh green (113 s full). Merge skew fixed: scenarios now default to IDEIL_ENGINE=off.
- WP-07 merged (e5c108a): lean4lean ported to 4.35 (Decidable-as-structure fix in Primitive.lean, batteries dropped), `--kernel cpp|lean4lean|skip`, con-leche on-save badge (Ctrl-S to `check: con-leche ✓` in 0.22-0.33 s), 7 kernel tests, 28 pty tests.
- WP-06 merged: QA round 1, 18 bugs (2 P0, 5 P1) in docs/qa/BUGS.md, 11 pending regression scenarios.
- Full suites green on the merged tree: qa.sh PASS (119 s), kernel 7/7, engine 56/56.
- HANDOFF: the cloud session stops here; the Mac CLI session continues with WP-05 and WP-08 (see docs/HANDOFF.md, docs/PREFLIGHT.md).
- Test conventions: scenario files and stress tests run with IDEIL_ENGINE=off unless a scenario sets `env IDEIL_ENGINE=...`; engine-dependent tests live in test_engine_ui.py and test_kernel.py.
- WP-14 merged at 00:48 EDT: IdeilGui (Backend/Render/Stub/Keys/Loop/Raylib/Main), c/ideil_gui.c (94) + c/ideil_gui_main.c (79; Lean's main runs on a second thread, raylib on the real main thread via a custom entry point), raylib 6.2 window shows gutter, text, diagnostics, goals pane and status bar through the shared State/update/View.render; 18 stub checks; gui-smoke PASS (canvas PNG; screencapture needs Screen Recording permission). Loop dispatch duplicated (~60 lines) because WP-13 was editing App.lean. Clean merge. Slot B: WP-15 Mathlib check dispatched 00:48 ahead of WP-13 (decision WP-15-dispatched-before-WP-13).
- WP-11 merged at 00:17 EDT: Ideil/Rt/Interp (Value/Env/Prim/Eval): every FnBody/Expr form, full/partial/over-application, join points, tail-call loop, primitive table for Nat/Int/UIntN/Float/String/Char/Array/Thunk; 50/50 corpus match vs Environment.evalConst (5.4x slower overall, ~1 us per interpreted call; fuel 2e6 / depth 2000 in the IDE); embedded engine shows `interp: <value>` on #eval lines (replaces Lean's message when equal, adds a diagnostic when different; IDEIL_INTERP=off). Note: the WP-08 eval guard sends #eval files to the external engine by default, so the interp display is only visible with IDEIL_EVAL_GUARD=off; WP-13 should weigh relaxing the guard when the interpreter can evaluate the file. Conflict: lakefile.lean (kept both). Slot A: WP-13 QA round 2 dispatched 00:17 (box ends +90 min).
- WP-12 merged at 00:09 EDT: IdeilNative (867 Lean lines): scalar Lean IR -> MIR -> arm64 (all-spill regalloc, AAPCS64) -> relocatable Mach-O (MH_OBJECT, __TEXT,__text, LC_SYMTAB, ARM64_RELOC_BRANCH26); 20/20 corpus functions match the C backend over 1000 cases each; __text, relocations and symbols byte-identical to llvm-mc; split-object link exercises 7 relocations. ELF/x86_64 twin skipped (decision WP-12-elf-twin-skipped). Slot B: WP-14 GUI slice dispatched 00:09 (box ends +90 min).
- WP-10 merged at 23:52 EDT: IdeilSys allocator + rc deletion in the scalar subset (212 Lean code lines, 84 C: c/ideil_mem.h intrinsics + c/ideil_rt_glue.c adapters), link-time override of the 7 real 4.35 entry points (lean_alloc_small_object_core, mi_malloc, mi_free, mi_free_size, lean_alloc_object, lean_free_object, lean_dec_ref_cold; the plan's 5 names do not exist under LEAN_MIMALLOC) via objcopy surgery on a copy of libleanrt.a; rt-test output IDENTICAL under both runtimes; 1.26-1.39x slower than stock mimalloc (TLS thunk + counters); sys-purity PASS. Leaks MPZ/Task/Promise/External objects (counted), never returns pages to the OS. Conflicts: lakefile.lean and PURITY.md (both kept). Slot B: WP-12 native backend dispatched 23:53 (box ends 01:23).
- WP-09 merged at 23:50 EDT: Ideil/Rt/Bignum (UInt64 limbs; 178,995 checks over 10,529 cases vs runtime Nat; 256-bit mul 3.4x slower, 512/256 divMod 18x slower than Nat, no Karatsuba), Ideil/Rt/IO over c/ideil_sys.c (99 lines: open/read/write/stat/dir/pipe/posix_spawnp/waitpid/kill/clock), Document/Setup/Build/Verify IO moved onto it, scripts/purity-check.sh with an allow list in PURITY.md (LSP child stays on IO.Process: decision WP-09-external-io). Conflicts with WP-08 in Document.lean (kept WP-08 semantics over WP-09 primitives; mtime now (sec,nsec) from the shim) and PURITY.md (both). Slot A: WP-11 IR interpreter dispatched 23:52 (box ends 01:22).
- WP-08 merged (5fe40c8) at 23:36 EDT: all P0/P1 fixed or guarded (eval guard: files with `#eval` open in the external engine by default, IDEIL_EVAL_GUARD=off|warn; files over IDEIL_EMBEDDED_MAX_LINES=10000 too), crash/signal path restores the tty and writes `<file>.ideil-recover`, CRLF, on-disk-change check, status-bar path shortening, message wrap, compact help; 11 pending scenarios now in tests/scenarios/. Merge conflicts with WP-05 (State, View, Unit) resolved by keeping both; one follow-up commit shrank the full help to fit 24 rows. Merged tree: 55 unit, 63 engine, 7 kernel, 74 pty green. QA1-02 (50k file) and QA1-06 (runaway #eval) are partial by design; QA1-12, QA1-13 open. Follow-ups for WP-13: stderr log is a fixed /tmp/ideil-stderr.log (make it per-process, O_NOFOLLOW); fixtures inside the IDEIL workspace open slower (0.67 s) since WP-05. Slot B: WP-10 runtime slice dispatched 23:31 (box ends 01:01); its worktree predates the LeanTests/ rename.
- WP-05 merged (3140689) at 23:29 EDT: Ideil/Project/{Workspace,Setup,Build,Engines}, BuildPanel (Ctrl-B build, Ctrl-E/F8 next error), lakeproj fixture, 14 project pty tests; 48 unit, 63 engine, 55 pty green in the worktree. Lean test roots moved to LeanTests/ (05538da, decision: mac-case-insensitive-tests-dir). Slot A: WP-09 Bignum + syscall IO dispatched 23:36 (box ends 01:06).
- Mac night (started 2026-10-24 23:02 EDT, user said go): orchestrator is this CLI session; heartbeat = session cron at :13/:53. Slot A: WP-05 Lake project awareness (dispatched 23:02, box ends 00:32). Slot B: WP-08 fix round 1 (dispatched 23:02, box ends 00:32). Worktree agents symlink vendor/lean4lean and tests/harness/node_modules from the main checkout (both untracked). raylib 6.2 installed via brew for WP-14. `lake setup-file` exists in Lake 5.0 (hidden command); its JSON is `{"dynlibs":[], "importArts": {module: [[olean paths]]}}`, not the old `paths.oleanPath` shape.
- Mac session (2026-10-24): bootstrap + preflight on the Apple Silicon laptop; macOS snags fixed (see docs/PREFLIGHT.md §4). Build, 39 unit, 56 engine green; Mathlib v4.35.0 cache at /tmp/ideil-preflight-mathlib. Orchestration tools checked: Opus worktree subagent, session cron for the heartbeat, harness screenshot, 20 s monkey. No work package started yet.

## WP-07 pre-work (orchestrator, while slots busy)

vendor/lean4lean on v4.35.0 with batteries v4.35.0-rc4: 2 of 3 compile errors fixed locally (`Lean.reduceBool`/`Lean.reduceNat` are no longer constants; replaced with name literals in Lean4Lean/TypeChecker.lean). Remaining: `Lean4Lean/Primitive.lean:616 (kernel) invalid form for primitive def Nat.div` — the structural check `checkNatDiv` no longer matches 4.35's `Nat.div` definition and must be updated against the current `Init/Nat` source. Everything else in the `Lean4Lean` lib compiled. Patch not yet saved to vendor/patches.

## Decisions

See docs/decisions/.

## Timeline

- Phase 0 complete.
- WP-01 merged; WP-04 dispatched.
- WP-02 merged; WP-03 dispatched.
- WP-03 merged; WP-07 dispatched.
- WP-04 merged; WP-06 dispatched.
- WP-07 merged; WP-06 merged; cloud session wound down for laptop handoff.
- Mac: setup + preflight green (f9600d2, 434ac1f); WP-05 and WP-08 dispatched 23:02 EDT.
- WP-05 merged 23:29; WP-09 dispatched 23:30; WP-10 dispatched 23:31; WP-08 merged 23:36; WP-09 merged 23:50; WP-11 dispatched 23:52; WP-10 merged 23:52; WP-12 dispatched 23:53; WP-12 merged 00:09; WP-14 dispatched 00:09; WP-11 merged 00:17; WP-13 dispatched 00:17; WP-14 merged 00:48; WP-15 dispatched 00:48.

## Orchestrator smoke notes (after WP-03 merge)

Manual pexpect run on type_error.lean: both errors marked `E` in the gutter, message line shows the first error, goals pane toggles and shows `(no goals at cursor)` outside proofs. UX notes for QA/WP-08: multi-line messages are flattened onto one line (newlines collapsed to spaces); a 2-3 line wrapped message area would read better. Status bar `kernel: -` / `check: -` until WP-07 lands.
