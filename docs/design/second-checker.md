# The second checker: re-check, replay, axioms and the Comparator audit

Elaborating a Lean file already runs Lean's kernel on every declaration, in the elaborating process. IDEiL adds
checks that do not take that process's word: the **re-check on save**, which exports a file's declarations
with everything they use and has a separate checker program check the export; the optional **lean4lean
replay**, which replays a file's own declarations through a second kernel implementation; the **axioms per
declaration**, read from the environment; and the **Comparator audit**, a drafting aid that compares a
challenge file with a solution file. This note describes what each checks, by which program, from what input,
and what stays trusted.

The code:

- `Ideil/Kernel/Types.lean`: the data (`ElabResult`, `Route.Mode`, `Route.Outcome`, `Verify.Checker`,
  `Verify.Outcome`, `Verify.Verdict`), kept apart from the functions so that the engine interface and the
  worker protocol can name and serialise them.
- `Ideil/Kernel/Verify.lean`: the export and the checker run.
- `Ideil/Kernel/CheckerPins.lean`: the size and SHA-256 of each checker program, recorded when IDEiL is built.
- `Ideil/Kernel/Route.lean`: the kernel route and the lean4lean replay.
- `Ideil/Engine/Types.lean` (`Engine.elabResult`, `Engine.kernelCheck`, `Engine.verify`, `Engine.declStatus`,
  `Engine.auditDecls`) and `Ideil/Engine/Embedded/Status.lean`: what the engines hand the checks.
- `Ideil/UI/EngineBridge/Kernel.lean`: the background tasks and the merge into the declaration marks.
- `Ideil/UI/Diff.lean`, `Ideil/UI/RunDiff.lean`, `Ideil/Edit/Diff.lean`: the diff view and the audit.
- `vendor/README.md`, `vendor/patches/lean4lean.patch`, `scripts/bootstrap.sh`: the pinned lean4lean.

The manual's chapter `manual/Manual/Architecture/Kernel.lean` documents the modules; what each check
establishes and trusts, for a reader of the marks, is `docs/proved/VOCABULARY.md` §3 and §5. How the results
become marks, and how they are tied to one version of the text, is `proved-and-marks.md`.

## The problem

Lean's kernel inside the elaborating process is the first check, and it is not independent of what it checks:
the same process runs the project's macros, tactics and `initialize` blocks, and a file can keep a declaration
from the kernel altogether (`set_option debug.skipKernelTC true` with `Lean.addDecl`). A user who wants more
than one kernel's word needs a check that:

1. runs a different checker, in a different process, on a description of the declarations that does not
   depend on the elaborator's in-memory state being honest;
2. covers what the declarations rest on, not only the declarations themselves, without re-checking a whole
   Mathlib import closure on every save;
3. cannot be redirected to another program by the environment IDEiL runs in;
4. says plainly when it did not run, declined, or ran out of time, and never turns any of those into an
   acceptance.

## The design

### What the engines hand the checks

`Engine.elabResult` gives, once a version is fully elaborated, an `Ideil.Kernel.ElabResult`: the environment
after the imports (`headerEnv`) and the environment after each command, with the command's line. The embedded
engine reads it from its snapshot chain; the supervised engine runs both checks inside its worker process, so
the environments never cross a process boundary (`Engine.kernelCheck`, `Engine.verify`). The external engine
(`lean --server` of another toolchain) has no in-process environment and offers neither:
`check: n/a (Lean v4.34.1)` and `kernel: cpp (Lean v4.34.1)` for a project on that toolchain, `check: n/a
(external)` and `kernel: cpp (external)` on IDEiL's own (`Ideil/Engine/External/Limits.lean`).

### The re-check on save

`Ideil.Kernel.Verify.check` takes the environment after the last command and:

1. names the file's own constants: every constant added after the imports (`localConstants`, stage 2 of the
   constant map), auxiliary ones such as `match_1` and equation lemmas included;
2. exports them as NDJSON with the toolchain's own exporter (`LeanExport`, the code of `leanexport`):
   `dumpConstant` writes each constant together with every constant its type and value depend on, recursively,
   so the export holds the file's declarations **and their whole dependency closure**, imported constants of
   Mathlib and of Lean's own library included, and nothing else (`exportNdjson`). `dumpConstants` runs the same
   steps as `LeanExport.dumpEnv` but starts from small hash maps, since `dumpEnv`'s default state is sized for
   whole-library exports and costs about 0.4 s per call to allocate;
3. writes the export to a fresh temporary directory and runs the checker on it (`runChecker`, 30 s by default,
   `Config.checkTimeoutMs`; the child is killed at the limit):
   - `con-leche --verified --jobs=2 FILE` (the default, `IDEIL_CHECKER=con-leche`): exit 0 accepts, 1 rejects,
     2 declines (for instance a file whose proofs use `sorryAx`), anything else is an error;
   - `leanchecker --from-export FILE` (`IDEIL_CHECKER=leanchecker`): Lean's C++ kernel on the same export, in a
     new process starting from an empty environment; any non-zero exit is a rejection. Its verdict line carries
     no count, so the badge shows the number of exported file constants;
   - `IDEIL_CHECKER=off`: no check, `check: off`.

`check` never throws: every outcome, an exception while exporting included, is a `Verdict` with the outcome
(`accepted`, `rejected`, `declined`, `error`, `timeout`, `unavailable`), the exit code, the count accepted, a
one-line reason (`parseReason`), the declaration the checker names (`parseFailingDecl?`, from con-leche's
`[at theorem bad, …]` tag), and the time spent exporting and checking. A decline for `sorryAx` is shown as
`check: skipped: the file uses sorry` (`sorryLabel`): what the user needs to know is that nothing was
re-checked. `ideil-engine --check FILE` prints the verdict line and exits with the checker's code (3 when no
checker ran or the run gave no code, 4 for a timeout; `Verdict.exitCode`); `--export FILE` prints the NDJSON.

The export runs in the engine's process (the worker, for the supervised engine), on the environment the
elaborator built; the checker runs in a process of its own and reads only the file.

### Which checker program counts

The checkers are programs of the Lean toolchain's `bin/` (`con-leche`, `leanchecker`; the toolchain also ships
`leanchecker-paranoid`, `con-ron`, `nanoda_bin`, `lean4lean` and `leanexport`, which IDEiL does not vendor).
Which toolchain folder is IDEiL's own is decided at run time (`Ideil.Rt.sysroot`, which `LEAN_SYSROOT` can
point elsewhere), so the folder could hold another program under the checker's name. IDEiL therefore records,
while its own build compiles `Ideil/Kernel/CheckerPins.lean`, the size and SHA-256 of each checker beside the
`lean` that compiles it (the term elaborator `build_checker_pins%`, which hashes with `/usr/bin/shasum`), as a
constant of the program (`Ideil.Kernel.checkerPins`). Before a run, `Verify.pinProblem?` compares the program
about to run with its pin, once per file state (path, size, modification time); a missing checker, a toolchain
whose build recorded no pin, and a program that differs all give `unavailable` with the reason, which the
editor shows as "no second checker" and never as a tick. In the test build only, the hook `IDEIL_TOOLCHAIN`
names a folder of stand-in checkers, which are not compared (`product-build.md`).

### The kernel route and the lean4lean replay

`Ideil.Kernel.Route.Mode` is chosen with `--kernel` or `IDEIL_KERNEL`:

- `cpp` (default): Lean's C++ kernel checks each declaration as it is elaborated.
- `lean4lean`: the elaborator runs with `debug.skipKernelTC := true`; once a version is elaborated, a
  background task walks the per-command environments in order and replays the constants each command added
  that the mirror lacks through lean4lean's `Lean4Lean.Replay.replay`, into a mirrored kernel environment that
  starts from the imported one (`Route.check`, `checkKernelEnvs`). A rejected command is reported at its first
  line, and the mirror then continues from the elaborator's environment after that command, so later commands
  are still checked. lean4lean's own output is captured with `IO.FS.withIsolatedStreams`.
- `skip`: `debug.skipKernelTC := true` and nothing else; the bar says `kernel: NONE`.

The result, a `Route.Outcome`, counts the declarations replayed and the commands that added any, lists the
rejected commands by line and records the lines whose constants were accepted (`okLines`), which the
declaration marks use. Imported constants are **not** replayed: they come from the `.olean` files as loaded.
That is why a passed replay is the state `K+` (a ring, dim, "imported constants taken as given") and never the
double tick, which only the re-check gives (`TabCheck.replayed`, `UIKernelState.replayed`,
`StatusBar.replayWords`).

The replay runs after the whole version is elaborated rather than after each command's snapshot: it reuses the
one `elabResult` hook and does not race the reporter.

### lean4lean: pinned and patched

lean4lean is a Lake path dependency (`require lean4lean from "vendor/lean4lean"`, `lakefile.lean`) on a clone
that `scripts/bootstrap.sh` makes of `github.com/digama0/lean4lean` at commit
`67f63b0c818920dfaed2ad07ccff187a6a8fe1e3` and patches with `vendor/patches/lean4lean.patch`. The clone is
ignored by git; the patch is tracked, and `vendor/README.md` says how to regenerate it. The build manifests
record the commit and the patch's hash (`build-manifests.md`). The patch:

- sets the clone's toolchain to `leanprover/lean4:v4.35.0`;
- adapts the primitive recognizer to Lean 4.35, where `Decidable` is a structure with the fields `decide` and
  `reflects_decide`: the reflection of a decision procedure is `Bool.Reflects b p` with `Decidable.intro`, the
  proofs of the `Nat.ble` and `Nat.beq` conditions are built by `Bool.casesOn` from lemmas that precede
  `Nat.decLe` in the prelude, and `decide` is the structure projection `Decidable.decide`. Every check of the
  recognizer is kept, and it stays structural;
- removes the requirement on Batteries, replacing its `open private` command by a 40-line
  `l4l_open private` (the module `Lean4Lean.Std.OpenPrivate`, which the patch adds) and its union-find by one
  with fuel (`Lean4Lean.Std.UnionFind`). The `Lean4Lean` library and the `lean4lean` executable build;
  `Lean4Lean.Theory`, `Lean4Lean.Verify` and the tests, which are proofs about lean4lean and not part of the
  checker, do not build in this clone.

### Axioms per declaration

In the editor, each declaration's axioms come from `Lean.collectAxioms` on its constants, computed once per
finished command (`Embedded.computeCmd`), carried in `UIDeclStatus.axioms` and used by the declaration's
`sorry` status (`classify`) and by the audit. On Lean 4.35 `collectAxioms` answers for an imported declaration
from the axiom table its module records when it is compiled, so the answer trusts the imported `.olean` files
as Lean's inline kernel does. The class of an axiom is read from its name
(`Ideil.Project.AutoBlueprintCore.axiomClass`: standard, sorry, compiler-trusted, other), which is also what
IDEiL hands the site generator for each declaration of a site from code (`docs/proved/VOCABULARY.md` §5). On a
generated site, the axioms behind a "proved" are walked from the terms of the loaded environment instead
(`site-kernel-replay.md`).

The re-check's acceptance says nothing about axioms: a Lean kernel accepts an `axiom` without a proof, so an
export holding `axiom evil : False` is accepted by `leanchecker`. The axioms are shown separately for that
reason.

### The Comparator audit and the diff view

A Comparator challenge is a pair of modules: a *challenge* that states theorems with `sorry`, and a *solution*
that states the same theorems and proves them. The editor's audit is a drafting aid for such a pair while it is
being written; it is not the generated site's headline (`site-kernel-replay.md`) and not `lake comparator`.

- **Pairing** (`RunDiff`, `comparatorAudit`): the active file's sibling when it is `Challenge.lean` or
  `Solution.lean`, else the first `Challenge.lean` of the workspace scan with a `Solution.lean` beside it.
- **What is compared** (`Ideil.UI.Comparator.compare`, pure): each file is made active in turn and its engine
  asked for `Engine.auditDecls` (the final environment's user constants with declaration ranges, each with its
  kind, its type pretty-printed in the root namespace, whether it depends on `sorryAx`, and its axioms). Every
  challenge declaration must be in the solution under the same name (`Comparator.key` cuts the file-specific
  suffix of generated instance names) with an equal **printed** type (`typeText`, compared verbatim); no
  solution declaration may use `sorry`; none may use an axiom beyond `propext`, `Classical.choice` and
  `Quot.sound` (`Comparator.stdAxioms`). Solution-only declarations are listed as helpers and checked for
  `sorry` and extra axioms. The answers are cached per path and text version.
- **The verdict**: "✓ Printed statements match: N declarations, 0 sorry, axioms of T: …" or "✗ Solution
  differs: …", one row per declaration in the Audit tab (Enter jumps to the solution's line). The word is
  "printed" because two different terms can print alike.
- **The diff view**: a read-only diff tab (`DocKind.diff`) with the challenge on the left, the solution on the
  right. The alignment (`Ideil.Edit.Diff.diffWith`) strips the common prefix and suffix and aligns the middle by
  a longest common subsequence when the product of the two lengths is at most 4,000,000 (a `ByteArray`
  direction table of that many bytes and one rolling row of lengths), else line by line, with the tab saying
  "too large to align, compared line by line". The same tab serves "Git: Diff with HEAD" and "Compare: Active
  File with…". A diff tab has no engine.

The audit needs IDEiL's own engines (embedded or supervised); on the external engine, with the engine off or on
a read-only file it says so and still opens the diff.

### Stronger checks IDEiL does not run

`leanchecker --fresh <module>` replays a module with its whole import closure in a fresh process, and
`lake comparator` builds challenge and solution from source in a sandbox, compares their exports, checks the
axioms and replays the solution (with `--paranoid` through further checkers). The second needs Linux
(`bwrap`). IDEiL runs neither; the manual names them as the stronger checks.

## Alternatives considered

- **Exporting the whole import closure** for the re-check. Measured, it is a library-sized export per save (see
  Measurements). Rejected for the file's constants with their dependency closure, which the exporter computes.
- **A fallback for the external engine** that elaborates the file again in IDEiL's process
  (`Lean.Elab.Frontend.process`) to get an environment. It would elaborate every file twice, with IDEiL's Lean
  rather than the project's. Rejected: the external engine reports `n/a`.
- **Replaying after each command's snapshot** rather than after the version. It would race the reporter and
  need a second hook into the snapshot tree. Rejected for one replay per finished version.
- **`Lean.Environment.replay` as the replaying kernel** (`kernel: cpp-replay`), kept in reserve in case
  lean4lean could not be brought to Lean 4.35. The port works, so it is not built.
- **Taking a checker from whatever toolchain folder is found.** A program under the checker's name would then
  decide the strongest mark. Rejected for the pins.
- **For the audit, comparing source text or terms.** Equal source text can mean different things; comparing
  terms needs both modules in one environment, which they cannot share (they declare the same names). The audit
  compares what the engines print and says so; the site's headline compares terms and replays them
  (`site-kernel-replay.md`).

## Measurements

Where a figure below names no machine or no date, it was not recorded.

The size of an export, measured on the 4.35.0 toolchain in a Linux container with 4 cores, for a small test
file: the whole import closure including `Init` was 57,921 declarations, 345 MB, checked by
`con-leche --verified --jobs=2` in 52 s; the file's own constants with their dependency closure were 26
declarations, 40 KB, checked in 0.02 s (writing that export with the toolchain's `leanexport` took 1.8 s).

## What is tested and what is proved

- `tests/kernel/run.sh`: `ideil-engine --check` with con-leche on fixtures (a correct file accepted; files with
  `sorry` and with an axiom declined or rejected with their reasons), a hand-corrupted export (a theorem retyped
  as `False`) fed to con-leche directly, which must not accept it; `--checker leanchecker` accepting the
  correct file; and `--kernel-check` (the lean4lean replay) accepting it, with the embedded and the supervised
  engine.
- `LeanTests/Kernel.lean` (`ideil-kernel-test`): declarations built by hand against `Init`: an ill-typed theorem
  is rejected by lean4lean (and, as a check of the test, by the C++ kernel), well-typed ones are accepted, and an
  error in one command is reported at its line with the later commands still checked.
- `tests/engine/run.sh`: the shipped engine gives no verdict from a checker that is not the build's; the
  Comparator fixtures (`tests/engine/fixtures/comparator/`) audited under the embedded and supervised engines.
- `tests/pty/test_kernel.py`: the kernel and check badges in the terminal UI, embedded and supervised.
- `tests/pty/test_engine_ui.py`: the check badge after a save on each engine.
- `tests/pty/test_verdict_currency.py`: a saved forgery is rejected by the re-check; the lean4lean replay of a
  theorem resting on a forged constant of an import gives `K+`, never the double tick.
- `LeanTests/Unit.lean`: the diff (empty sides, identical, all changed, insertions, pairing, over the cap), the
  diff tab, the audit's verdicts (match, type mismatch, missing, renamed, extra axiom, `sorry`, helper, instance
  key) and the audit flow with simulated engine answers; `tests/scenarios/69_diff_view.txt` and
  `tests/scenarios/70_comparator_audit.txt` end to end.
- `LeanTests/CheckedWords.lean`: the re-check's labels and the audit's verdict wording.

No theorem of `proofs/` is about the checkers. What is trusted when the re-check accepts is listed below; it is
not checked by IDEiL.

## Known limits

1. **The exporter is trusted.** It runs in the engine's process, on the environment the elaborator built, in the
   same process as the project's metaprograms. That the exported terms are what the source text means is the
   elaborator's work and is not checked.
2. **The re-check covers the file's constants and what they use.** Imported declarations the file does not use
   are not checked by it; they are as the `.olean` files give them.
3. **A shared bug** of Lean's kernel and the second checker would pass both.
4. **con-leche declines a file whose proofs use `sorryAx`**: such a file is "not re-checked", never accepted and
   never rejected.
5. **The lean4lean replay takes every imported constant as given** and does not exist on the external engine.
6. **An exception of the replay task itself** is reported as a lean4lean error at line 0, which marks a
   declaration starting there as failed.
7. **`parseFailingDecl?` reads the name the checker reports with `String.toName`**, so a name with `«»` escapes
   is split at its dots and may not match the declaration it names; the file is still rejected.
8. **The audit compares printed types**, so different terms that print alike pass; definition bodies are not
   compared; one challenge/solution pair per directory is found.
9. **The checker pins are taken from the toolchain IDEiL is compiled with**; a build on a toolchain without a
   checker records no pin and then takes no verdict from any program of that name.
