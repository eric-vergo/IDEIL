# WP-08: `#eval` guard and crash recovery (QA1-01, QA1-03, QA1-06)

## What
1. **Guard (default on).** When the effective engine is `embedded` and a line of the file starts
   (after indentation) with `#eval`, `Main.guardEngine` opens the file with the **external**
   engine instead and says so on the message line:
   `File has #eval: using the external engine (IDEIL_EVAL_GUARD=off keeps embedded)`.
   `IDEIL_EVAL_GUARD=warn` keeps the embedded engine and only warns; `off` disables the check.
   The decision is made once, at open, from the file on disk.
2. **Crash path (always on).** `c/ideil_term.c` installs handlers for SIGTERM, SIGHUP, SIGINT,
   SIGQUIT, SIGABRT, SIGSEGV and SIGBUS, plus an `atexit` hook (covers `IO.Process.exit` from
   anywhere). On a fatal signal it writes the dirty buffer to `<file>.ideil-recover`, restores the
   tty (cooked mode, echo, bracketed paste off, cursor on, main screen), prints one line
   (`IDEIL crashed (details: /tmp/ideil-stderr.log). Unsaved edits: <file>.ideil-recover`) for
   crash signals, then lets the previous disposition run (default action, or Lean's own
   SIGSEGV handler for a native stack overflow). The next open of the file says
   `Recovery copy from a crash: <file>.ideil-recover (compare, then delete it)`.
3. **stderr goes to `/tmp/ideil-stderr.log` while the terminal is raw** and comes back in
   `disableRaw`.
4. **Cancellation.** The embedded engine now cancels the previous snapshot tree whenever it
   builds a fresh processor (Ctrl-R / restart, open), as `shutdown` already did.

## Why
* The QA1-01 crash is not a native stack overflow. The IR interpreter detects deep recursion and
  throws a C++ `lean::throwable` ("deep recursion was detected at 'interpreter'") in an
  elaboration task thread. Nothing catches it there, so libc++abi calls `std::terminate`. It
  prints the exception text, which holds the whole interpreter stack trace (1.29 million frames,
  17-35 MB), and then calls `abort()`. No Lean code can catch this, and no C code can make the
  thread continue. The only ways to keep the editor alive are to not evaluate the code in this
  process (the guard) or to fork the elaborator (a new engine design: out of scope for WP-08).
* An infinite `#eval` loop (QA1-06) never reaches a `checkInterrupted`/`IO.checkCanceled`
  point: interpreted user code does not poll the cancellation token. `IO.cancel`/`cancelRec`
  therefore cannot stop it, and Lean has no API to kill a thread. The cancellation in point 4
  stops ordinary elaboration (tactics, `simp`, elaborator loops) of a superseded version, but a
  spinning `#eval` thread stays until the process exits. With the guard, `#eval` runs in the
  external `lean --worker`, where Ctrl-R kills the process (and with it the loop).
* Lean's stack dump went to the terminal (the user's screen, and 17 MB through the pty). With
  stderr in a log file the user sees one clear line instead, and the dump is kept for bug reports.
* The buffer text is handed to C (`Raw.setRecovery`) after every tick that changed a dirty
  buffer, because a signal handler can only run async-signal-safe C (`open`/`write`). The C side
  owns one reference to the Lean string; no Lean code runs in the handler.

## Consequences
* Files with `#eval` (including `tests/fixtures/ok.lean`) get the external engine by default.
  That means no lean4lean kernel route and `check: n/a (external)` for them. Tests that exercise
  the embedded engine on such fixtures set `IDEIL_EVAL_GUARD=off` (`tests/pty/test_engine_ui.py`,
  `tests/pty/test_kernel.py`).
* An `#eval` typed into a file that was opened with the embedded engine is not guarded. If it
  crashes, the crash path keeps the edit (`test_embedded_stack_overflow_recovers`).
* `/tmp/ideil-stderr.log` is shared by concurrent IDEIL instances (it is truncated on each
  start), and a PANIC message printed by the embedded engine no longer shows on the screen (it
  used to corrupt the frame anyway).
* SIGINT/SIGQUIT are handled too. Raw mode turns off ISIG, so these only arrive via `kill`.
* Tests: `tests/scenarios/QA1-01_embedded_stack_overflow_survives.txt` (guard),
  `tests/pty/test_crash.py` (SIGTERM, SIGHUP, clean buffer, embedded overflow with the guard off,
  both guards).
