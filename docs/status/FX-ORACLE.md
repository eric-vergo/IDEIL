# FX-ORACLE: the oracle's violation after an Undo

Round 8, batch FX-ORACLE. Worktree `IDEIL-wt-r8-oracle`, branch `wt-r8-oracle`, from main `00881404`.
Decision record: `docs/decisions/WP8-FX-ORACLE-answers-and-versions.md`. Packet: `HISTORY.md` J7,
`QUESTIONS.md` Q1 and Q2b. Bugs: `docs/qa/BUGS.md` R8-FXO-01, R8-FXO-02.

## Finding

The violation `docs/status/FX-V3.md` left open ("after undo: tab 0 shows passed but the last re-check was
…") was a defect of the bridge, not of the test.

1. **A re-check's answer recorded for another text (R8-FXO-01).** A report is stamped with the generation of
   the text last handed to the engine (`Local.sentGen`), which moves when the hand-over starts; the re-check's
   answer was compared with the op epoch, which moves when the hand-over ends. An answer that arrived in
   between was recorded as an acceptance of the text on its way. After an Undo back to the saved text the
   buffer is clean, so the tab showed `✓✓`. Now: a re-check's or replay's answer is a verdict only at the
   epoch and generation its question started at, with no op in flight (`Ideil/UI/EngineBridge/Poll.lean`,
   `Local.checkRunGen?`, `Local.routeRunGen?`).
2. **A text reported checked with the diagnostics of the text before it (R8-FXO-02)**, found in the same runs
   under load: an edit handed over and finished between two reads of the engine's status was never seen busy,
   so its diagnostics were not read until the idle reading (500 ms). Now: a poll that finds the engine
   not busy at another op epoch than the last such poll did ends a "busy" even when none was seen
   (`Local.idleEpoch?`).

## Tests

- `LeanTests/VerdictOracle.lean`: `forced` (three orders of the answer against the Undo, made with the
  stand-in's holds), `forcedFast` (the state of an edit finished between two status reads); a violation now
  says what the tab holds of its check (generation, engine and re-check items, number of diagnostics).
- `tests/pty/test_verdict_currency.py`: `test_recheck_answer_before_an_undo`, `_with_an_undo`,
  `_after_an_undo`: the real `ideil`, engine and checker, the checker's answer held back by the test (a
  stand-in toolchain root whose `con-leche` waits on a FIFO).

## Measured (the M2 Ultra, 24 cores)

| Probe | Before | After |
|---|---|---|
| `forced`, two of its three orders | fail every time (double tick on `Falpha`, which the stand-in's checker rejects) | pass |
| `test_recheck_answer_with_an_undo` on main's `ideil` (`00881404`) | `✓✓` on a theorem of `False` in 3 of 5 rounds | `–` in 5 of 5 |
| `forcedFast` | fails (the dash with 0 diagnostics on a text with an error) | pass |
| `VerdictOracle.run`, 16 runs at once beside 24 niced CPU-bound processes (load 20 to 29) | random part: 6 of 64 and 19 of 64 runs with a weak-mark violation (two series) | 0 of 64, then 0 of 96 on the final tree |

The violation of the double tick in the random part was not met again at this head in these runs (0 of 64
before the change); the forced order produces the same message.

Planted old behaviours after the change (`docs/qa/round8/passes/fx-oracle/oracle-mutations.log`): a changed
import ignored and "ready" inferred from a silent worker are found; the loop's look at the disk switched off
is found in every run of the unit; the two others of `fx-v/oracle-mutations.log` were not run again.
