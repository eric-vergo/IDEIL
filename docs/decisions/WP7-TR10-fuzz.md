# WP7-TR10: the fuzz stage

Package TR10 of round 7 (`docs/PLAN-7.md` §3.2), from HARDENING's recommendation 2 (H3). The
harness is `LeanTests/Fuzz/`, the executable `ideil-fuzz` (`LeanTests/FuzzMain.lean`), the stage
the `fuzz` block of `scripts/qa.sh`, the long run `scripts/fuzz-long.sh`; the architecture chapter
"The Test System" ▸ Fuzzing describes it.

## Choices

1. **Inputs are byte strings; structured inputs read their parameters from the front.** The
   alternative was typed generators per target (Plausible's `Arbitrary` and `Shrinkable`, or a
   hand-written shrinker per type). With bytes, one shrinker (chunk deletion, then byte
   simplification) and one fixture format (the raw bytes) serve every target, every byte string is
   a valid input of every target, and a stored case stays meaningful as long as the target reads
   its bytes the same way. The cost: a shrunk structured input is less readable than a shrunk
   value, and a change to how a target reads its bytes invalidates its stored cases (the replay
   then reports an open case as passing, which is the signal to re-find it). No dependency
   (Plausible would come with Mathlib-style tooling into the test build).
2. **Panics are caught in the process.** A Lean `a[i]!` out of range prints its message on Lean's
   standard error and continues with a default value; `IO.setStderr` to a buffer around each check
   catches it (verified by the self-test's planted panic). The alternative, `LEAN_ABORT_ON_PANIC=1`
   with one process per input or a crash-and-restart loop, would make shrinking a process per step
   and needs crash dumps switched off for every abort.
3. **A fixed count, not a time budget, in the stage.** HARDENING proposed 20 s; a count at a fixed
   seed makes the stage deterministic (the same inputs on a quiet and a loaded machine) and its
   failures reproducible from the log. 2,000 inputs a target (scaled by a weight for the slow and
   the cheap ones) take about 6 s of the stage on a loaded machine. The time-bounded run is
   `scripts/fuzz-long.sh` at random seeds, which prints its seeds.
4. **Known defects are marked, not hidden.** A defect the fuzzing finds in code another package
   owns is not fixed here; it gets a `docs/qa/BUGS.md` row, an `open-<hash>.bin` case (replayed
   and reported, never failing), and a `knownOpen` predicate on its target (or extreme case) that
   names the row, so the fixed-seed run counts it instead of failing. The fixing package removes the
   predicate and renames the case; the replay says when an open case passes.
5. **Its own executable.** The alternative was a section of `ideil-test`; a separate `ideil-fuzz`
   keeps the long run, `--target`, `--seed` and the shrinker's output out of the unit test's
   pass/fail counting, and its stage runs in parallel with the others.
6. **Found inputs of the stage go to the log folder.** The stage passes `--found` under
   `.lake/qa/`, so a QA run never writes into the tree; the long run writes into
   `tests/fixtures/fuzz/` by default, where a person reviews the case before committing it.
7. **Extreme inputs are timed with generous limits** (5 s where the idle time is milliseconds):
   they catch a stack overflow (the process dies, the stage fails) and a scan gone quadratic, and
   do not fail on a loaded machine.

## Defaults taken, pending the owner's review

- The stage's seed (7) and count (2,000) and the long run's default (600 s, inputs four times as
  long); nothing product-visible.

## Findings

QA10-TR10-01 to -03 (`docs/qa/BUGS.md`, `docs/research/round7/HARDENING.md` §2.1); none fixed here:
`Engine/Client.lean` belongs to the engine packages, and the Markdown tokenizer and the TeX
approximation are outside this package's files.
