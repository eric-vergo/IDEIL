# WP7-TR5: every suite names its toolchain; none depends on `elan default`

## Problem
Owner decision 17: the tests must not depend on which toolchain `elan default` names. PLAN-7 TR5: fixtures carry a
`lean-toolchain`, scripts call the toolchain's binaries by full path or through the project's file, loose-file tests
name `leanprover/lean4:v4.35.0`; the proof is a scratch `ELAN_HOME` whose default is the 4.36 toolchain (installed by
EN1) with read-only links to the installed toolchains, under which `qa.sh`, the pty suite and the engine suite pass.

What was there: `scripts/env.sh` put on PATH the `bin` that `lean --print-prefix` named through elan's proxy, run in
the caller's folder, so outside a project elan's default decided; six scripts then put elan's proxies ahead of it
again; `tests/engine/run.sh` and `scripts/gui-smoke.sh` decided whether to run the 4.34.1 fixture from
`elan toolchain list`; `fuzz-long.sh`, the feel baseline and two Python gates called a bare `lake` or `lean` with no
set-up at all. The pty harness already pinned `ELAN_TOOLCHAIN` (read twice, in `harness_py.py` and `run_par.py`).
The product itself resolves toolchains by folder (`Ideil.Rt.sysroot`, `Ideil.Project.binDir`) and needed no change.

## Where the suites' toolchain is fixed
| option | for | against |
|---|---|---|
| export `ELAN_TOOLCHAIN` for every suite | one variable, elan honours it everywhere | it overrides every fixture's own `lean-toolchain` for proxy calls (the 4.34.1 and 4.36 fixtures, the books' examples toolchain of `books-build.sh`), so a test could not use "the project's file" any more |
| full paths at every call site (`"$IDEIL_LAKE" build`) | explicit | about forty call sites across shell, Python and the qa stages; every new script must remember; the app under test still finds `lean` on PATH in a project without `lean-toolchain` |
| **`scripts/env.sh` reads the checkout's `lean-toolchain`, finds that toolchain in `$ELAN_HOME/toolchains` by name and puts its `bin` first on PATH, elan's proxies after it; `home-isolate.sh` sources it, `home_isolate.pin_toolchain` is the Python twin called by `isolate()`** (chosen) | the place every suite already goes through (TR8 put the suites' trust there for the same reason); `env.sh` already put a real `bin` first, only its source changes from "ask elan" to "read the file"; a bare `lean` / `lake` is IDEiL's toolchain wherever it runs, and so is the `lean` the app under test finds on PATH; a fixture on another toolchain still runs it through elan's proxy by full path or by its folder | a script must go through the set-up before a bare call (checked: below); a fixture on another toolchain must not use a bare `lake` (documented in QA-GUI, not checkable statically) |

The variables are new names, `IDEIL_SUITE_TOOLCHAIN` (the name) and `IDEIL_SUITE_TOOLCHAIN_DIR` (the folder), not
`IDEIL_TOOLCHAIN`: the product reads `IDEIL_TOOLCHAIN` (`Ideil/Kernel/Verify.lean`, the checkers' folder), and setting it
in every suite would change what the kernel tests exercise. `LEAN_SYSROOT` is not set on macOS for the same reason
(the sysroot rules are under test in `test_f6_offline.py`). `ideil_toolchain_dir <name>` (shell) and
`home_isolate.toolchain_dir(name)` (Python) find another installed toolchain by name; a test skips, naming it, when it
is not there.

## The check
`scripts/toolchain-suites-check.py` (qa stage `toolchain-suites`, beside `trust-suites`), static over `tests/`,
`scripts/` and `docs/qa/` plus two probes:

- a bare `lean` or `lake` in a file that does not go through the set-up; a bare `elan` other than `elan --version`;
- elan's proxies put on PATH ahead of the pinned toolchain;
- a Lake project among the fixtures without a `lean-toolchain` naming one toolchain (another toolchain than the
  checkout's is accepted: `beam436` 4.36.0-rc2, `oldtc` 4.34.1, the engine tests EN2 adds); a script that writes a
  lakefile but no `lean-toolchain`;
- the set-up itself under a fake elan whose default is another toolchain and whose proxy answers for it: sourcing
  `env.sh` (and calling the Python twin) from a folder without `lean-toolchain` must give the checkout's toolchain.

Its self-test plants one case per rule beside lines that must not count (text in quotes, `case` labels, grep
alternations, comments, here-documents, full paths). Static, as the trust check: a bare call that reached elan's
default would show only as a different toolchain's error, if at all. On the parent commit `e048fb13` it names 18 places;
on the branch none.

"Loose-file tests name `leanprover/lean4:v4.35.0`": a loose file runs IDEiL's own toolchain, found by folder
(`Ideil.Rt.sysroot`) or as the `lean` on PATH, which the set-up pins to the checkout's `lean-toolchain`; the pty
harness also keeps its `ELAN_TOOLCHAIN` pin, now read through `home_isolate.toolchain_name()`. The check probes that
pin rather than a literal version, so the 4.36 bump changes one file.

## The proof
`scripts/elan-default-check.sh` builds `/tmp/ideil-elan-default.*`: `toolchains/` holds a symbolic link per installed
toolchain, `bin/` a link per elan proxy, `settings.toml` names the toolchain of `tests/fixtures/beam436` as default;
`toolchains/` and `bin/` are mode 0555 and `settings.toml` 0444, so elan can neither add nor remove an entry (and cannot
install anything: no download). PATH loses every entry under the real `ELAN_HOME`. Two probes (the scratch default
answers 4.36.0-rc2 from an empty folder; `env.sh` under it gives 4.35.0), then `qa.sh --quick` (which runs the pty
suite) and `tests/engine/run.sh`, then `find` over the real `toolchains/`, `bin/` and `settings.toml` for anything newer
than the start (elan writing through a link fails the run and names the paths). elan writes its `known-projects`
into the scratch folder's root, which is writable. Lake reaches the toolchain through the link but resolves its own
path, so the checkout's build stays current (no rebuild). `accept.sh` runs it as the row `elan-default`, alone after
the lock-free checks (it runs the same suites in the same checkout).

## Exceptions, each with its reason in the check
- `tests/fixtures/v3review` has no `lean-toolchain`: it is the golden reference folder, and a file there adds a row
  to the explorer every golden shows. It runs no Lake build, and the app's `lean` in a project without
  `lean-toolchain` is the pinned toolchain on PATH. A golden re-baseline may add the file and drop the exception.
- `scripts/bootstrap.sh` sets up a new machine (installs elan and the pinned toolchain, leaves the default alone and
  prints how to set it); it is not a suite. Rule G of `scripts/toolchain-suites-check.py` keeps `elan default` out of
  it and every other script.

## Defaults taken, pending the owner's review
1. The proof's default is the toolchain `tests/fixtures/beam436` names (4.36.0-rc2), as the plan says; when that
   toolchain is not installed the row reports SKIP with the reason instead of failing.
2. `v3review` stays without a `lean-toolchain` (above) until the goldens are re-baselined by their owner.

## References
- `docs/PLAN-7.md` TR5; owner decision 17; `docs/decisions/WP7-EN1-lean-beam.md` section 8;
  `docs/decisions/WP7-TR8-suite-trust.md` (the same central place for trust).
- `scripts/env.sh`, `scripts/home-isolate.sh`, `scripts/home_isolate.py`, `scripts/toolchain-suites-check.py`,
  `scripts/elan-default-check.sh`, `docs/QA-GUI.md` "The toolchain of the suites".
