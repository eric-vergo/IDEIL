# WP8-R8-I5b: the undo history keeps changes, not snapshots

## The question

The undo history kept a whole-buffer snapshot per step (`docs/decisions/WP-01-undo-snapshots.md`). A snapshot
costs no text (the line strings are shared) but one pointer per line of the file, and the history's line
budget (two million lines over all steps) counts those pointers. The batch was asked to make a step cost what
the edit costs, after a measurement of an 11-13 ms first key of each step on a file of 500,001 lines.

## What was measured

- The first key of a step did not cost more than the keys after it, on main `9032b40f` before the change, in
  the hidden test-build GUI (500,001 declarations, chrome on, engine off; 10 steps of a Left and four letters,
  120 ms apart; timing lock, load 8.7-10.6): first keys about 5 ms, the others about 4.7 ms, the same after the
  change. In the compiled stub frame (`IDEIL_UNDO_BENCH=1 ideil-gui-test`): 4.4 ms for both, before and after.
  The editor's edit (`State.edit`) builds the new buffer while the state still holds the old one, so the line
  array is copied on every key, with or without a snapshot; that copy and the `LineDiff` pass are the per-key
  cost on a large file.
- What the snapshot history did cost: on a file of 500,001 lines it kept three steps (three snapshots fill the
  line budget), so a fourth undo was not possible. A long session on that file kept three snapshots of 1.5
  million lines.

## The alternatives

1. Keep snapshots and raise the budget: undo depth on large files grows only with memory (four MB of pointers
   a step at 500,001 lines).
2. A change per step (chosen): the lines the edit replaced, between the lines it kept at both ends
   (`Ideil.Core.LineChange`, found from the `LineDiff` the edit computes anyway). A typed character's step holds
   one line; undo and redo rebuild the array from the change, the cost of an edit that changes the line count.
   A group's later keys on the same line keep the group's change (it already takes the new line back); any
   other grouped edit adds its own change in front, so the step stays exact.
3. Structurally shared arrays (a persistent vector behind `lines`): the 371 read sites of `lines` would change.

## Consequences

- The history keeps up to 1000 steps on any file; the line budget counts the lines the changes hold.
- The theorems are restated for the representation: undo after `record` (given a `LineDiff` that describes the
  edit, which `LineDiff.of` always is: `IdeilProofs.Core.LineDiff.of_valid`, `LineDiff.of` now structurally
  recursive), redo after undo, undo after redo, undo after a grouped edit (the group's start), the limits.
- The snapshot history is kept as the test reference (`LeanTests/Support/SnapshotUndo.lean`): 300 random
  sequences of edits, undos and redos give the same buffers (`UndoSteps.run`); a planted fault is caught.
