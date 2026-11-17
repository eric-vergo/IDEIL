/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.Kernel.Types
import Ideil.Kernel.Route
import Ideil.Kernel.Verify
import Ideil.Engine.Types

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "Kernel Checks" =>
%%%
tag := "arch-kernel"
htmlSplit := .never
%%%

Elaborating a file already runs Lean's kernel on every declaration. `Ideil.Kernel` adds two
*independent* checks of a file's own declarations, for users who want more than one kernel's word
— as people formalising mathematics for others to trust often do:

: The kernel route ({api}`Ideil.Kernel.Route`)

  Which kernel type-checks declarations as they are elaborated: the C++ kernel (the default),
  *lean4lean* (Lean's kernel reimplemented in Lean), or none.

: The verified re-check ({api}`Ideil.Kernel.Verify`)

  After a save, the file's constants are exported and checked again by an external checker
  program, in a separate process.

Neither re-checks the whole import closure, which for a Mathlib file is hundreds of thousands of
declarations. The kernel route replays the file's own constants, starting from the imported
environment as the `.olean` files give it. The re-check exports the file's own constants together
with everything they use, directly or indirectly, so the checker sees those declarations of the
imports too (a few thousand for a typical Mathlib file), but not the rest of the imports. What
each establishes and what it takes on trust is set out for users in
{ref "marks"}[What IDEiL's Marks Mean and Do Not Mean].

# The Kernel Route
%%%
tag := "arch-kernel-route"
%%%

{name}`Ideil.Kernel.Route.Mode` is chosen with `--kernel cpp|lean4lean|skip` or
{env}`IDEIL_KERNEL`:

: `cpp`

  The C++ kernel, as Lean always does.

: `lean4lean`

  The elaborator runs with `debug.skipKernelTC := true`. Once a version is elaborated, the
  constants each command added are replayed, in order, through lean4lean's `addDecl` into a
  mirror kernel environment that starts from the imported one ({name}`Ideil.Kernel.Route.check`).
  A rejected command is reported at its line, and the mirror then continues from the elaborator's
  environment after that command, so the commands after a rejected one are still checked.

: `skip`

  `debug.skipKernelTC := true` and nothing else: nothing checks the declarations, and the status
  bar says `kernel: NONE`, so the choice can never go unnoticed.

The replay works on what the engine elaborated: {name}`Ideil.Kernel.ElabResult`, the imported
environment and the environment after each command. Only an in-process engine has these, so the
replay runs inside the embedded engine, or inside the supervised engine's worker (through the
engine field {name}`Ideil.Engine.Engine.kernelCheck`); the external engine cannot offer it. The
result, a {name}`Ideil.Kernel.Route.Outcome`, counts the declarations checked and the commands
that added any, lists the errors by line, and records which commands' constants were accepted,
which the declaration-status view uses.

# The Verified Re-Check
%%%
tag := "arch-kernel-verify"
%%%

{name}`Ideil.Kernel.Verify.check` takes the environment after the last command, exports the
constants the file defined (with the toolchain's exporter, as NDJSON) to a temporary file, and runs
a checker on it:

: `con-leche --verified --jobs=2 FILE` (the default)

  Exit 0 accepts, 1 rejects, 2 declines (for instance a proof that uses `sorryAx`), 3 is an error.
  A decline for `sorryAx` is shown as "skipped: the file uses sorry"
  ({name}`Ideil.Kernel.Verify.sorryLabel`), since the checker's own reason reads as a limit of
  the checker.

: `leanchecker --from-export FILE`

  The official C++ checker on the same export; any failure is a rejection.

Both are looked up in the toolchain's `bin` directory (the folder {name}`Ideil.Rt.sysroot` finds,
which `LEAN_SYSROOT` can name; in the test build {env}`IDEIL_TOOLCHAIN`). A verdict is taken only
from the program IDEiL was built with: {api}`Ideil.Kernel.CheckerPins` records the size and
SHA-256 of each checker while IDEiL is compiled ({name}`Ideil.Kernel.checkerPins`), and
{name}`Ideil.Kernel.Verify.pinProblem?` compares the program about to run with it, once per file
state. A missing checker, and a program under its name that differs, give the verdict
`unavailable` with the reason, not an error and never an acceptance. `check`
never throws: every outcome, including a timeout or an exception while exporting, is a
{name}`Ideil.Kernel.Verify.Verdict` with the exit code, the number of declarations accepted, a
one-line reason for a rejection, the declaration it names when the checker names one, and the
time spent exporting and checking. The editor runs it on a background task after each save, and
once after opening a file without errors; its label becomes the status bar's check badge.

```lean (name := kernelLabelEx)
open Ideil.Kernel in
#eval do
  IO.println <| Verify.Verdict.label
    { outcome := .accepted, accepted := 26, ms := 140 }
  IO.println <| Verify.Verdict.label
    { outcome := .declined, reason := "uses sorryAx" }
  IO.println <| Route.Outcome.label { checked := 12 }
```

```leanOutput kernelLabelEx
check: con-leche ✓ 26 (140 ms)
check: skipped: the file uses sorry
kernel: lean4lean ✓ 12
```

The checker's output is read by small, separately testable parsers
({name}`Ideil.Kernel.Verify.parseAccepted?`, {name}`Ideil.Kernel.Verify.parseReason`,
{name}`Ideil.Kernel.Verify.parseFailingDecl?`):

```lean (name := kernelParseEx)
open Ideil.Kernel.Verify in
#eval
  let out := "con-leche: rejected: type mismatch " ++
    "[at theorem Foo.bad, fold position 302] (--verified)"
  (parseReason out, parseFailingDecl? out)
```

```leanOutput kernelParseEx
("type mismatch", some `Foo.bad)
```

# Design Notes
%%%
tag := "arch-kernel-design"
%%%

The data types live in {api}`Ideil.Kernel.Types`, apart from the functions, so that the engine
interface can name them and the worker protocol can send them as JSON without importing the
checkers. Two library calls print to standard output — the exporter and lean4lean's replay — and
are run inside `IO.FS.withIsolatedStreams`, which captures that output on the calling thread only;
this is one of the few uses of the toolchain's `IO.FS` that the purity ledger allows, because
redirecting the runtime's own output streams is something only the runtime can do.

# Testing
%%%
tag := "arch-kernel-tests"
%%%

{file}`tests/kernel/run.sh` runs `ideil-engine --check` with con-leche on fixtures (a correct file
is
accepted; files with `sorry` and with an axiom are declined or rejected with their reasons), feeds
a hand-corrupted export — a theorem retyped as `False` — to the checker directly, which must not
accept it, runs the same with `leanchecker`, and runs `--kernel-check` (the lean4lean replay); the
engine checks run with the embedded and the supervised engine. `ideil-kernel-test`
({file}`LeanTests/Kernel.lean`) builds declarations by hand against `Init`: an ill-typed theorem
must be
rejected by lean4lean (and, as a check of the test itself, by the C++ kernel), well-typed ones
accepted, and an error in one command reported at its line with the later commands still checked.
The suite is not part of {file}`scripts/qa.sh`; it needs the checkers in the toolchain.

# Modules
%%%
tag := "arch-kernel-modules"
%%%

: {api}`Ideil.Kernel.Types`

  `Mode`, `KernelError`, `Outcome` of the route; `Checker`, `Outcome`, `Verdict` of the re-check;
  their JSON instances.

: {api}`Ideil.Kernel.Route`

  The modes and the lean4lean replay of a file's commands.

: {api}`Ideil.Kernel.Verify`

  The export, the checker run, the parsers of its output, the badge and verdict lines.
