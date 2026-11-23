/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.Kernel.Types
import Ideil.Kernel.Verify
import Ideil.Kernel.BuildHash
import Ideil.Engine.Types
import Ideil.Engine.Embedded.Status

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "Kernel Checks" =>
%%%
tag := "arch-kernel"
htmlSplit := .never
%%%

Elaborating a file already runs Lean's kernel on every declaration, in the elaborating process, as
the language server does. IDEiL keeps that kernel on and claims nothing from it: no mark and no
status item. `Ideil.Kernel` adds one check that does not take that process's word, the *re-check on
save*: the file's declarations are exported with everything they use, and `con-leche`, a checker
of the Lean toolchain, checks the export in a process of its own. Its acceptance is the only
source of a positive mark in the editor. What it establishes and what it takes on trust is set out
for users in {ref "marks"}[What IDEiL's Marks Mean and Do Not Mean].

The re-check does not cover the whole import closure, which for a Mathlib file is hundreds of
thousands of declarations. It exports the file's own constants together with everything they use,
directly or indirectly, so the checker sees those declarations of the imports too (a few thousand
for a typical Mathlib file), but not the rest of the imports.

# The Re-Check
%%%
tag := "arch-kernel-verify"
%%%

{name}`Ideil.Kernel.Verify.check` takes the environment after the last command and works in a fresh
private folder (mode 0700):

1. It names the constants to judge ({name}`Ideil.Kernel.Verify.judgedConstants`): every constant
   the file added, auxiliary ones included, without the unsafe ones and the `partial` definitions
   ({name}`Ideil.Kernel.Verify.notJudged`), which no safe declaration can use.
2. It exports them, with everything they depend on, as NDJSON with the toolchain's exporter.
3. It reads the file back and takes its census ({name}`Ideil.Kernel.Verify.census`). It goes on
   only when the export holds a record of every judged constant and ends in a whole last line
   ({name}`Ideil.Kernel.Verify.coverageProblem?`): con-leche accepts an empty export, and an export
   cut at a line boundary, with exit status 0 and a smaller count, so the count alone proves
   nothing.
4. It stages the checker program (below) and runs `con-leche --verified --jobs=N` on the export,
   with `N` from {name}`Ideil.Kernel.Verify.jobsFor`.
5. It judges the run ({name}`Ideil.Kernel.Verify.judge`), by the exit status first and the
   wording second.

The rule of the verdict:

: Exit 0

  An acceptance only with con-leche's line "accepted N declarations" and `N` at least the number
  of declarations written, counted as con-leche counts them; without it, an error.

: Exit 1

  A rejection only with the wording `invalid:`; an uncaught exception, such as a missing file, is
  an error.

: Exit 2

  A decline (a use of `sorryAx`, an axiom it does not take). A decline for `sorryAx` is shown as
  "skipped: the file uses sorry" ({name}`Ideil.Kernel.Verify.sorryLabel`), since the checker's own
  reason reads as a limit of the checker.

: Exit 3

  No answer (its fuel ran out, a usage or parse error), worded by
  {name}`Ideil.Kernel.Verify.noAnswerWords`; never a rejection.

: Anything else

  An error; a run killed at the time limit is a timeout.

The rule is a pure function, so it is evaluated here:

```lean (name := judgeEx)
open Ideil.Kernel.Verify in
#eval do
  let ok := "con-leche: accepted 24 declarations\n"
  let fuel := "con-leche: fuel exhausted: whnfCore"
  let dec := "con-leche: declined: uses sorryAx"
  IO.println (judge 24 2 (some 0) ok "").label
  IO.println (judge 24 2 (some 0) "" "").label
  IO.println (judge 24 2 (some 3) "" fuel).label
  IO.println (judge 24 2 (some 2) "" dec).label
```

```leanOutput judgeEx
check: con-leche ✓ 24 (0 ms)
check: error: con-leche exited 0 without its verdict line
check: no answer: fuel exhausted: whnfCore
check: skipped: the file uses sorry
```

The checker's output is read by small, separately testable parsers
({name}`Ideil.Kernel.Verify.parseAccepted?`, {name}`Ideil.Kernel.Verify.parseReason`,
{name}`Ideil.Kernel.Verify.parseFailingDecl?`):

```lean (name := kernelParseEx)
open Ideil.Kernel.Verify in
#eval
  let out := "con-leche: invalid: type mismatch " ++
    "[at theorem Foo.bad, fold position 302] (--verified)"
  (parseReason 1 out "", parseFailingDecl? out)
```

```leanOutput kernelParseEx
("type mismatch", some `Foo.bad)
```

{name}`Ideil.Kernel.Verify.check` never throws: every outcome, including a timeout or an exception
while exporting, is a {name}`Ideil.Kernel.Verify.Verdict` with the exit code, the number of
declarations accepted, the records written and the constants judged, a one-line reason, the
declaration the checker names when it names one, and the time spent exporting and checking. The
editor runs it on a background task after each save, and once after opening a file without errors;
{name}`Ideil.Kernel.Verify.Verdict.label` becomes the status bar's check item. The engine hands
the re-check what it elaborated through {name}`Ideil.Engine.Engine.elabResult` and runs it through
{name}`Ideil.Engine.Engine.verify`; only an engine that holds the environment (the embedded one,
and the supervised engine's worker) can, and the external engine gives no second check.

What the export leaves out is named beside an acceptance
({name}`Ideil.Kernel.Verify.Verdict.unjudged`), and a file with any such item has no double tick.
The engine lists the items from the same document version
({name}`Ideil.Engine.Embedded.scopeOf`): an `unsafe` constant or a `partial` definition's body,
read from the constants each command added; an `example`, read from Lean's information tree of
each command ({name}`Ideil.Engine.Embedded.foundOf`), where every command Lean elaborated is
recorded with its syntax, so an `example` under `#guard_msgs in`, from a macro or from
`elabCommand` in `run_cmd` or an `elab` command is found as well as one written in the file; a
declaration Lean elaborated whose constant did not stay in the environment; and a command whose
tree is missing, which is not seen. Code that elaborates an `example` and then removes the record
of it is not found; {file}`docs/design/second-checker.md` lists those routes.

{name}`Ideil.Kernel.Verify.checkExport` runs the same rule on an export another program wrote.
The proofs gate uses it (through `ideil-engine --check-export`) on the export of the {file}`proofs/`
package's constants made with `leanexport`.

# Which Program Runs
%%%
tag := "arch-kernel-pins"
%%%

The folder that holds the checker is the toolchain's `bin` ({name}`Ideil.Rt.sysroot` finds it, and
`LEAN_SYSROOT` can name another; in the test build {env}`IDEIL_TOOLCHAIN`). A verdict is taken
only from the program IDEiL was built with. {api}`Ideil.Kernel.CheckerPins` records the size and
SHA-256 of `con-leche` while IDEiL is compiled ({name}`Ideil.Kernel.checkerPins`).
{name}`Ideil.Kernel.Verify.stageChecker` reads the program once, compares those bytes with the
record ({name}`Ideil.Kernel.Verify.pinMismatch?`), writes the same bytes into the run's private
folder and runs that copy: what runs is what was compared. A missing program, a program that
differs and a build that recorded no pin give the verdict `unavailable` with the reason, never
an acceptance. The window that remains: between the write of the copy and its start, a process
of the same user can replace the copy.

# Design Notes
%%%
tag := "arch-kernel-design"
%%%

The data types live in {api}`Ideil.Kernel.Types`, apart from the functions, so that the engine
interface can name them and the worker protocol can send them as JSON without importing the
checker. The exporter prints to standard output, so it is run inside `IO.FS.withIsolatedStreams`,
which captures that output on the calling thread only; this is one of the few uses of the
toolchain's `IO.FS` that the purity ledger allows, because redirecting the runtime's own output
streams is something only the runtime can do.

# Testing
%%%
tag := "arch-kernel-tests"
%%%

{file}`tests/kernel/run.sh` runs `ideil-engine --check` with con-leche on fixtures (a correct file
is accepted; files with `sorry` and with an axiom are declined with their reasons; a `decide`
proof that exhausts con-leche's fuel gets no answer, never a rejection), feeds a hand-corrupted
export, a theorem retyped as `False`, to the checker directly, which must not accept it, and
checks what con-leche answers for exports that hold nothing of the file. `ideil-kernel-test`
({file}`LeanTests/Kernel.lean`) holds the rule on every such answer, the census, the comparison
with the pin and the real con-leche on declarations built by hand against `Init`. The suite is not
part of {file}`scripts/qa.sh`; it needs the checker in the toolchain.

# Modules
%%%
tag := "arch-kernel-modules"
%%%

: {api}`Ideil.Kernel.Types`

  `Checker`, `Outcome` and `Verdict` of the re-check, `ElabResult`; their JSON instances.

: {api}`Ideil.Kernel.Verify`

  The export, its census, the staged checker program, the rule of the verdict, the parsers of the
  checker's output, the badge and verdict lines.

: {api}`Ideil.Kernel.CheckerPins`

  The size and SHA-256 of the checker program, recorded when IDEiL is built.

: {api}`Ideil.Kernel.BuildHash`

  The SHA-256 of the toolchain's files while IDEiL compiles
  ({name}`Ideil.Kernel.BuildHash.sha256Files`), behind the build-time pins of the checker programs
  and the shared runtime's libraries.
