# WP7-TR8: how the test suites are trusted, and trust switched on

## Problem
TR6 and TR7 put workspace trust in place behind a switch (`Ideil.Project.Trust.onByDefault`, off). Switched on,
every app a suite starts would stop at the trust dialog (modal) on its first project, unless the suite names a trust
file that covers its fixtures. PLAN-7 TR8 asks for the suites to be opted in centrally ("tests written by other
packages inherit trust without knowing about it"), the tests of trust itself to use an empty file, a check that the
count of suites migrated equals the count of suites, the marker and `core.fsmonitor` fixtures as `accept.sh` rows,
and then the switch. No suite may trust a folder outside `/tmp` or its fixtures, and the harness default is never
"trust everything".

## Where the suites' trust is set
| option | for | against |
|---|---|---|
| per test (each pty test, scenario, GUI flow names its `IDEIL_TRUST`) | explicit | hundreds of edits; every new test of another package must know about trust |
| per harness (the pty harness, `gui-drive.sh`, the engine suite, `accept.sh`, `mac-smoke.sh`, ... each writes a file) | the plan's list | about ten copies of the same few lines; scripts that launch the app directly (the `tests/gui/*_check.sh` group, `golden.sh`, the QA tools) would each need one |
| **the scratch-home set-up that every launching script already goes through: `scripts/home-isolate.sh` (shell) and `scripts/home_isolate.py` (Python, the pty harness and the scenario runner), plus the Lean test mains' shared set-up (`LeanTests/Support/Check.lean`)** (chosen) | one place per language; the rule "every script that launches IDEiL sources home-isolate.sh" already holds (round 6), so the harnesses of the plan's list (pty, `gui-drive.sh` and its GUI scripts, the engine suite, the scenario runner, `accept.sh`'s journeys, `mac-smoke.sh`, the feel-baseline and parity runners) inherit it; `open -n` gets it through `IDEIL_OPEN_ISOLATE` | a hand launch must source `home-isolate.sh` first (already the rule in AGENT-RULES); the node soak `tests/harness/monkey.mjs` refuses to start without `IDEIL_TRUST` |

`home-isolate.sh` and `home_isolate.py` export `IDEIL_TRUST=<scratch home>/.ideil-suite-trust` unless the caller set
it; a nested script keeps the file it got. The Lean test mains (`ideil-test`, `ideil-gui-test` through
`disableHomeFiles`, `ideil-engine-test` directly) set `Trust.override` to such a file in a fresh scratch folder: an
in-process check must never read or write the user's `~/.config/ideil/trust`, whatever the environment says.

## What the file trusts
| option | for | against |
|---|---|---|
| each suite's own copies, listed one by one | narrowest | the suites create their fixtures in `mktemp -d` folders after the set-up; every test would have to add its folder |
| **the fixture roots: `/tmp`, `$TMPDIR` and the checkout, each by its real path** (chosen) | every fixture a suite makes lives under one of them (copies under `/tmp`, Python's and Lean's temporary folders under `$TMPDIR`, the repository's own `tests/fixtures`); a file of the checkout has the checkout as its Lake root and its repository top, so the checkout itself must be trusted for those | broader than a list of copies; it is still only temporary folders and the code under test, never the owner's folders, and only in a test run |

A test asks for a restricted folder by naming its own trust file: an empty one (`: > "$w/trust-empty"`;
`IDEIL_TRUST=$w/trust-empty` in `GUI_DRIVE_ENV`, in a pty test's `env`, or `env IDEIL_TRUST=...` in a scenario), or
one that lists only some folders. In-process tests use `Trust.override` (`withMode` in `LeanTests/WorkspaceTrust.lean`).

## The check that every suite goes through it
`scripts/trust-suites-check.py` (the `qa.sh` stage `trust-suites`) counts the suites: every script under `tests/`,
`scripts/` and `docs/qa/` whose code starts `ideil`, `ideil-gui` or the bundled app (`open -n`), and every Lean test
main of the lakefile. A script is migrated when it sources `home-isolate.sh`, imports `home_isolate` or the pty harness,
names `IDEIL_TRUST` itself, or hands the launch to a script that does (`gui-drive.sh`, `qa2_run.sh`); a Lean main when
it calls `disableHomeFiles` or `trustFixtureRoots` (six mains that link no trust check are listed with a reason). It
fails when the counts differ and names each suite that is not migrated; its self-test plants one of each. A static
check was chosen over a run-time one: a launch without a trust file would only show as a dialog in a hidden instance,
that is as a timeout.

## The fixtures
The marker project (TR6's `t1b.sh trust`: restricted, nothing runs; trusted, both markers written) and a new
`core.fsmonitor` repository (`t1b.sh trust-fsmonitor`: a repository whose configuration names a monitor program that
writes a marker; restricted, git is never called and the monitor never runs; trusted, git runs and the monitor still
does not, because every IDEiL git call carries `-c core.fsmonitor=false`, TR2). The plan's "trusted: marker written"
holds for the marker project; for the monitor the trusted outcome is "git ran, the monitor did not" (owner decision
37: a repository's own programs stay off for IDEiL's automatic git calls, trusted or not). Both are `accept.sh` rows
(`trust-marker`, `trust-fsmonitor`). `trust-fsmonitor` is not in `t1b.sh`'s default list, so `gui-smoke.sh` does not
run it a second time; `trust` stays in it (TR6, TR7).

## Defaults taken, pending the owner's review
1. Trust is on by default in the product (`onByDefault := true`): an unset `IDEIL_TRUST` means the settings folder's
   `trust` file; with no settings folder (`IDEIL_HOME=off`, no `HOME`) nothing is trusted and every project prompts.
2. The suites trust `/tmp`, `$TMPDIR` and the checkout under test, not a list of copies (above).

## References
- `docs/PLAN-7.md` TR8, section 5 "Workspace trust touches every suite"; `docs/decisions/WP7-TR6-workspace-trust.md`,
  `docs/decisions/WP7-TR7-trust-prompt.md`, `docs/decisions/WP6-F6-home-isolation.md`.
- `scripts/home-isolate.sh`, `scripts/home_isolate.py`, `LeanTests/Support/Check.lean` (`trustFixtureRoots`),
  `scripts/trust-suites-check.py`, `tests/gui/t1b.sh` flows `trust` and `trust-fsmonitor`, `scripts/accept.sh`.
