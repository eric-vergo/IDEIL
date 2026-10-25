# WP-02: external engine protocol choices

Status: accepted (WP-02)

* **Idle detection** uses the Lean extension `textDocument/waitForDiagnostics`
  (the same as `Lean.Lsp.Ipc.collectDiagnostics`), not only
  `$/lean/fileProgress`. The server answers it only after every diagnostic for
  that version has been sent. The reader processes messages in order, so the
  diagnostics ref is complete when the response arrives. `fileProgress` still
  drives `status.busy`/`progressLine` between waits.
* **Diagnostics merge** uses `Ipc.mergePublishDiagnosticsParams`, so incremental
  diagnostics would also work, although the client does not advertise
  `incrementalDiagnosticSupport`. Positions are converted with the `FileMap` of
  the version the notification names. The engine keeps the last 8 versions for
  this.
* **Range**: our `Diagnostic.range` is the LSP `fullRange?` (the full semantic
  range), not the display range that the server truncates to one line. The
  embedded engine does the same.
* **Silent diagnostics** are dropped in both engines.
* **Working directory**: `External.create (cwd := …)`. The server runs
  `lake setup-file` when cwd holds a Lake project. The CLI uses the file's
  directory, so the standalone fixtures never hit the IDEIL lakefile. The UI
  should pass the project root.
* **stderr** is piped and its last 20 lines are kept. When the child dies,
  `lastError` is `lean --server exited (exit code N): <stderr tail>`.
* **Process reaping**: exactly one task calls `Child.wait`. Calling
  `tryWait`/`kill` on an already reaped child throws ESRCH ("no such process"),
  so nothing else does.
* **Server→client requests** get a `null` result.
* No `-DElab.async=false` is passed to the server. The outputs still match the
  embedded engine on every fixture. Diagnostics are sorted by (range, message)
  in both engines, which removes order differences.

## CLI

* `--goals L:C` takes a 1-based line and a 1-based codepoint column, the same
  convention as the printed diagnostics.
* `--scenario FILE` was added as an extra mode. It runs open, an edit, a revert,
  a header change, a header revert and a restart, and prints the diagnostics
  after each step. `tests/engine/run.sh` uses it to check the incremental and
  restart paths in both engines.
* The CLI waits for idle (`--timeout`, default 60 s) before it prints goals, so
  the goal output is deterministic.
