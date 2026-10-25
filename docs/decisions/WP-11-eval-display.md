# WP-11: `#eval` display through `Ideil.Rt.Interp`

## What
* **Where.** `Ideil.Engine.Embedded.interpDiags`, called by the embedded engine's reporter task
  after the snapshot tree of a version is fully reported and before the version is marked done.
  It never runs on the UI thread. The status bar stays busy (`⟳`) until it finishes, which
  takes at most one interpreter budget per `#eval`: 2·10^6 steps, about 0.2 s.
* **What runs.** The 4.35 `#eval` elaborator does not keep its auxiliary declaration in the
  command's environment (it elaborates and evaluates inside `withoutModifyingEnv`), so there is no
  `_eval` decl in `CommandEnv` to pick up. The hook re-elaborates the `#eval` term instead, as
  `def _ideil_interp_eval : String := Std.Format.pretty (repr (TERM))`, or
  `toString (TERM)` when there is no `Repr` instance, with `Elab.IO.processCommands` in the
  command state *before* the `#eval` (so `open`, `namespace` and `variable` apply), with
  `Elab.async` off so the IR is in the resulting environment. Then
  `Ideil.Rt.Interp.evalString env _ideil_interp_eval { fuel := 2_000_000, maxDepth := 2000 }`.
* **What it shows.** When an info diagnostic of Lean's on that line has the same text, its message
  is **replaced** by `interp: <value>`, so `interp:` means "our interpreter computed exactly what
  Lean printed". When it differs (or Lean printed nothing on that line), an extra info diagnostic
  `interp: <value>` is **added** on the `#eval` keyword and Lean's own message stays.
* **When it is silent.** Anything that does not elaborate as a `String` (IO actions, `Unit`,
  terms with errors), any `Interp.Error` (unknown extern, IO primitive, out of fuel or depth),
  and any exception in the hook: Lean's own output is shown unchanged.
* **Switches.** The hook is off unless `Ideil.UI.EngineBridge.createEngine` turned on the
  process-global `Embedded.interpDisplay` for an embedded engine, i.e. only in the editor.
  `IDEIL_INTERP=off` turns it off there too (default on). The external engine is never affected.
  With the WP-08 guard on (the default), a file containing `#eval` opens in the external engine,
  so the display shows only with `IDEIL_EVAL_GUARD=off` (or `warn`).

## Why
* Replacing on agreement keeps the message row to one line per `#eval` (the row shows a single
  diagnostic per line) and makes the `interp:` prefix itself the agreement signal.
* `ideil-engine --diags` is the engine contract that `tests/engine/run.sh` compares between the
  embedded and the external engine. Leaving the CLI unchanged keeps that comparison meaningful;
  the display is an editor feature.
* Re-elaborating costs one small `def` per `#eval` and adds no state to the engine; the
  alternative (capturing the `_eval` IR from inside Lean's `#eval`) would need a change to the
  elaborator.
