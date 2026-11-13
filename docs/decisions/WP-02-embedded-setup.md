# WP-02: embedded engine setup choices

Status: accepted (WP-02)

## Imports come from the header only (no `lake setup-file`)

The official file worker asks Lake (`lake setup-file`) for the module setup
(search path, options, plugins, pre-built artifacts). The embedded engine
skips that. `setupImports` returns `stx.imports` with empty options, and the
search path is `Lean.initSearchPath (← Lean.findSysroot)` plus whatever is in
`LEAN_PATH`. Files that import modules outside the toolchain (Mathlib, or a
package's own modules) only work in embedded mode if `LEAN_PATH` already points
at their built `.olean`s. The external engine has no such limit because
`lean --server` runs Lake itself.

Why: it is the only way that stays Lean-only, needs no subprocess, and has no
Lake dependency. Lake integration can come later as a separate setup callback.

## Main module name

`Lean.Server.moduleFromDocumentUri`, which the file worker also uses. A file
outside the source search path gets the server's `externalUriToName` name, so
private names and auxiliary declarations are the same in both engines.

## Options

* `Elab.async := false` by default, which gives deterministic snapshot trees and
  message order. `IDEIL_ELAB_ASYNC=1` turns it on, matching the server.
  *Superseded (round 7, `WP7-EN5-elab-parity.md`): `Elab.async` is on by default, the
  diagnostics are sorted by position, and `IDEIL_ELAB_ASYNC=0` turns it off.*
* `Elab.inServer := true`, as in the server. It affects `#eval`/initializer
  behaviour.
* `internal.cmdlineSnapshots` is left off, so info trees are kept for goals.

## Re-import workaround

`importModules` (through `withImporting`) clears the "initializers enabled" flag
when it finishes. So a second import in the same process fails with
"`enableInitializersExecution` must be run before calling `importModules`".
That second import happens on a header change and on `restart`. The setup
callback therefore calls `enableInitializersExecution` before every import,
the same workaround as in `Lean.Elab.runFrontend`. Imported environments are
never unloaded, so each header change leaks one environment's worth of memory.
The official server avoids this by restarting the worker process.

## Diagnostics and goals reuse server code

* Messages are converted with `Widget.msgToInteractiveDiagnostic` (hasWidgets
  false), then `InteractiveDiagnostic.toDiagnostic`. This is exactly what the
  server sends, so the embedded and external texts are identical by
  construction. The spec suggested `msg.toString`; it was not used.
* Tactic goals: `Lean.Server.FileWorker.findGoalsAt?` runs on a synthetic
  `EditableDocument`, and goals are printed with
  `Widget.goalToInteractive`/`.pretty`, which is what `$/lean/plainGoal` does.
  `Meta.ppGoal` was not used because its output can differ in small ways (for
  example in `case` tags and in how hypotheses are grouped).
* Term-goal fallback: `findInfoTreeAtPos` + `termGoalAt?`, as in
  `$/lean/plainTermGoal`. The external engine falls back the same way.
  `Goals.isTermGoal` (an extra field) marks this case.
