# WP2-C: `#eval` guard default is `warn`

## Decision (user, PLAN-2)

`IDEIL_EVAL_GUARD` now defaults to `warn`: a file with a line starting (after indentation)
with `#eval` stays on the embedded engine, and the message line says once:

`#eval runs inside the editor; a runaway #eval cannot be stopped by Ctrl-R (IDEIL_EVAL_GUARD=external for the old behaviour)`

`external` (the WP-08 default: such a file opens with the external engine, message
`File has #eval: using the external engine (IDEIL_EVAL_GUARD=off keeps embedded)`) and `off`
(no check, no message) stay as explicit values.

## Where

`EngineBridge.guardEngine (name : String) (path : FilePath) : IO (String × String)`, with
`hasEval` and the `IDEIL_EMBEDDED_MAX_LINES` guard, moved from `Main.lean` (the GUI had its own
weaker copy, which is deleted). Both mains call it for the first tab's message; the bridge calls
it through `EngineBridge.kindFor cfg path` on open and on every tab switch, so the routing is
per tab: `Config.kind` is now the engine *asked for* (flag / `IDEIL_ENGINE`), and each tab's
engine is that kind after the guards. Consequence: the GUI now also applies the line-count
guard (`IDEIL_EMBEDDED_MAX_LINES`, default 10000), as the terminal always did.

## Costs (unchanged from engine.md section 4)

- QA1-06: an infinite `#eval` in-process cannot be stopped (interpreted code never polls the
  cancel token); Ctrl-R starts a new elaboration, the old thread spins until exit. The message
  says so, and names the escape hatch.
- QA1-01: deep recursion in the interpreter aborts the process. WP-08's crash path restores the
  tty and writes `<file>.ideil-recover`, so edits survive.
- The structural fix (a supervised child-process embedded engine) is out of scope.

## Tests

- `tests/scenarios/QA1-01_embedded_stack_overflow_survives.txt` sets `env IDEIL_EVAL_GUARD=external`
  (it checks the survival that only the external routing gives).
- `tests/pty/test_crash.py`: `test_eval_guard_uses_external` and
  `test_runaway_eval_stopped_by_restart` pass `IDEIL_EVAL_GUARD=external` explicitly; new
  `test_eval_guard_default_warns` checks the default: the message (its start; it wraps at 100
  columns) and `| embedded`. `test_line_guard_uses_external` is unchanged.
- `test_engine_ui.py`, `test_kernel.py`, `test_interp.py` keep `IDEIL_EVAL_GUARD=off`.
- Usage strings of both binaries say `default warn`.
