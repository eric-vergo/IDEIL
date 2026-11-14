# WP7-CL2: the close of round 7: three repairs and their alternatives

The closing package fixed what the final acceptance run and its agent's notes found. Three of the fixes had real
alternatives.

## 1. A fixture that links to a line of IDEiL's own source

The GUI flow `ownsrc` linked to `Ideil/Core/Buffer.lean` line 23 and expected `structure Pos` there; an import line
added at the top of that file moved it to line 24.

- **Change the number to 24**: the smallest edit, and the next header change breaks it again.
- **Compute the line in the runner (chosen)**: `tests/gui/t1b.sh ownsrc` reads the line of `structure Pos` from
  the file it copies and writes it for `@LINE@` into the page and the flow, as the `nodeview` flow already writes
  its own script. `scripts/gui-flow-check.py` refuses a pinned line of a file under `Ideil/` or `IdeilGui/` in a
  flow, a served page under `tests/fixtures/` or a runner under `tests/gui/`, and an `expect cursor = <line>:…`
  after an `expect file ~` such a file, so the class cannot return unnoticed. The Lean unit checks that parse
  `ideil:source/Ideil/Core/Buffer.lean:23:1` are left alone: they parse a string against files they write
  themselves.

## 2. Crash dialogs and crash reports from test children

The crash-ports test's control aborted a Python child; Python runs from an app bundle, so macOS showed "Python quit
unexpectedly". Measured on this machine with an aborting copy of `ideil-engine` under a fresh name (so the system's
per-day limit could not hide a report):

| The child's crash handler | Reaches the test's handler | A report in DiagnosticReports |
|---|---|---|
| none (the product's reset, `crashpad_off.detach`) | — | yes |
| a test handler that destroys the message (the test until now) | yes | yes |
| a test handler that answers it as handled | yes | **no** |

A platform binary (`/bin/sh`) drops an inherited handler at exec, so a shell cannot be the control; the Command Line
Tools' hardened Python is killed for setting crash ports at all.

- **A shell as the control** (the brief's first suggestion): it never reaches the stand-in reporter, so the test
  would fail.
- **The product's crash-port reset for test children** (the brief's second suggestion): the reset hands the crash
  to the system's reporter, which writes the report; it removes Crashpad's dumps, not the reports.
- **A handler of the test's own that answers the crash as handled (chosen)**: `crashpad_off.QuietCrashes`, used as
  the crash-ports test's stand-in reporter and, through `App(quiet_crash=True)`, by the two terminal tests whose
  `ideil` crashes on purpose. The control is now the engine aborting on the deep-recursion fixture in its own
  process (embedded: no worker, so no reset), our binary and not an app.
- **Left as they are**: the crashes of children IDEiL starts itself (the workers, Lean's server's workers). IDEiL
  resets their ports under any inherited handler, which is what the crash-ports test proves; reaching them would need
  a switch in the C spawn for the test build only. None of them is an app, so none raises a dialog.

## 3. The engine item in the first frame after a tab switch

After a switch to a file with no worker yet, the status bar showed the left file's `supervised ✓` until the next
engine poll (every 100 ms in the GUI).

- **Reset the label in the reducer at the switch**: the UI core does not know the new tab's engine state, so it
  would have to invent one (`⟳`) that is wrong for a tab without an engine or a kept worker that is checked.
- **Make the poll due in the tick of the switch (chosen)**: `App/Commands.lean`'s `docSwitched` calls the hook and
  sets `Shell.lastPoll` to 0, so `afterTick` polls in the same tick and the bridge sends the new tab's label (`⟳`,
  `engine: -`, or a kept tab's own state); one extra poll per switch. Test: `LeanTests/EngineItemSwitch.lean`.

## Defaults taken, pending the owner's review

1. The engine item shows the new tab's state in the first frame after a switch, as VS Code's status bar does.
2. The crash reports of children IDEiL starts itself stay (the system's small reports, no dialog); a test-build
   switch for them is a round-8 candidate.
3. `docs/research/round7/s1/steps/jump.txt` now holds the end-of-round form of the jump steps (Back finds the file
   checked); the first run's form is in git history and its run in `s1/runs/jump.txt`.
4. The time-spent analysis's scripts stay outside the repository (with the overseer's session); its tables are in
   `docs/qa/round8/time/`.
