# WP7-FX-END: what the gate runs, and a formula scrolled partly out of its pane

## Every test entry point is run by a gate

The closing re-check found two ways a test passed while no gate ran it: FX-THa's `ThFixes` checks were
called only under their own selector (`IDEIL_THFIX_ONLY`), and `IDEIL_TEST_UNITS` naming a function that
is not a unit ran nothing and passed. And one throwing check (F3Round5's tap on an unresolved `@text:`
target) ended its whole shard.

Alternatives for the "claimed by a main" check:

1. **A stub check in Lean, reading `LeanTests/` (chosen).** `LeanTests/TestEntryPoints.lean` parses
   the test sources textually (a declaration at column 0, its body up to the next column-0 line,
   namespaces, comments dropped), takes the mains' unit lines (two-space lines that are not a
   selector or a binding) as roots and follows names through bodies. It runs as a unit of the stub
   suite, so every gate that runs the shards runs it, and its self-test runs the same reading over a
   planted tree.
2. A Python static check beside `walk-check.py`: runs without a build, but adds non-Lean code, a
   ledger row and a gate line that the light gate's list would have to name; the owner prefers Lean
   where Lean can do the job.
3. Reading the compiled environment (the constants reachable from each main): precise, but the mains
   are separate executables whose roots cannot be imported together (each defines `main`), and a
   module no main imports would be invisible to it, which is one of the faults to catch.

The entry points are public top-level `def`s named `run` or containing `timing` that take a check
callback and return `IO Unit`; sub-parts named otherwise (`runCaps`, `runGuards`) are reached through
them. `gateSelectors` would name an entry point a gate runs through a selector of its own; it is empty,
and a row that names a reached entry point fails.

A unit that throws is one failed check (`guardUnit`, counted in `unitErrors`, added to each main's
totals), rather than a catch in each module's helpers: no module can end a shard, whatever it does.
F3Round5's taps catch their own errors too, so its later checks still run.

## A display block whose head row is above the pane

A display formula is laid out as one head row carrying the span and blank rows below it, in the
preview and in the infoview, and the painters visit only the rows on screen. Alternatives:

1. **Look back from the first shown row (chosen):** `State.mathOverAbove` checks at most
   `mathRowsMax - 1` rows above it for a block reaching into the view and draws it with its first
   shown row as `y` and the rows above as `FormulaDraw.above`; `PxFrame.formulaOrigin` places the
   formula in the whole rectangle and the clip cuts it at the pane. Bounded work per frame, whatever
   the pane's length.
2. Put the span on every row of the block: changes the layouts' shape (the caches, the hit paths
   and the tests that read spans) and still needs a placement relative to the head row.
3. Negative screen rows: `Screen` rows are `Nat` throughout.

The editor's block rows do not share the fault: the editor scrolls by buffer lines and a line's block
rows are shown whole with it.

## Defaults taken, pending the owner's review

None product-visible: the preview and the infoview now keep the visible part of a scrolled display
formula drawn, as VS Code's preview does.
