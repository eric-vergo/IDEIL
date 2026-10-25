# WP-14: raylib on the main thread (entry-point trampoline)

## Problem

The first `ideil-gui` build crashed in `InitWindow` with `SIGTRAP` in
`NSUpdateCycleInitialize` ("Main thread potentially initialized incorrectly"). Cocoa, and so
GLFW and raylib, must run on the process main thread. The Lean 4.35 runtime's `lean_run_main`
(called from the generated C `main`) always runs the Lean `main` on a fresh big-stack thread:
`lean::lthread` in `thread.cpp`, with no option to stay on the caller's thread.
`LEAN_STACK_SIZE_KB` only changes the stack size.

## Options considered

1. **Override `lean_run_main`.** Not possible: it lives in `thread.cpp.o` in the static
   `libleanrt.a`, next to symbols we need, so a second definition is a duplicate symbol.
2. **`dispatch_main()` on the main thread plus `dispatch_sync` to the main queue.** Tried and
   failed. `dispatch_main` calls `pthread_exit` on the main thread, and libdispatch then runs
   main-queue blocks on a worker thread. The crash report showed `InitWindow` on thread 4 with
   queue `com.apple.main-thread`.
3. **Chosen: a custom entry point.** `ideil-gui` is linked with `-Wl,-e,_ideil_gui_entry`.
   dyld runs all initializers and then calls `ideil_gui_entry(argc, argv)` on the main thread.
   That function starts the normal C `main` (Lean's, unchanged) on a 64 MB thread and serves
   jobs on the main thread: one mutex, one condition variable, one job slot.
   `ideil_gui_on_main(block)` runs the block inline when called on the main thread; otherwise
   it hands the block over and waits for it to finish. The Lean thread ends the process with
   `exit`, as `IdeilGui.Main` already does through `IO.Process.exit`.

## Consequences

- Every raylib call in `c/ideil_gui.c` goes through `MAIN(...)`, a block. That costs one
  thread hand-off per call: a frame is `begin` + N runs + `end`, plus `poll`, `size` and
  `should_close`. For the editor's frames (a few to a few dozen runs) the cost was not
  measurable. A batched API (one call per frame with all runs) is the fix if it ever shows up.
- The terminal `ideil` and all other executables are unaffected. Only `ideil-gui` links the
  trampoline.
- Engine tasks keep running on Lean's task threads as before. The main thread does nothing but
  raylib.
