# R8-I6: the carry-over batch's choices

## The cut a buffer remembers (`Ideil.Core.Text.ColHint`)

Typing in the middle of a very long line that is not ASCII walked half the line four times a key.
Alternatives: a sparse checkpoint index per line (a column-to-byte table every few thousand codepoints),
a rope behind `Buffer.lines`, or a hint: the last edit's cut on the line it built. Chosen: the hint. It
costs one string reference in the buffer, nothing per line, and an edit near the last one walks only the
distance; the checkpoint index needs per-line arrays kept in step with every edit (the rule against
per-line cache writes), and a rope changes the 371 read sites of `lines`. The hint is held as a `Squash`
(every two equal in the logic), so the buffer's and the history's theorems hold unchanged, and
`posOfCol` reads it only through `Quot.lift` with the proof that each hint's walk lands on the same
position. Whether a hint is about a line is string equality, which the runtime answers by a pointer
test first. A plain field with a proof was tried first: it made the undo theorems ("undo gives back
exactly the buffer before") false, since the restored buffer keeps the current hint.

## Live frames: shapes in one batch

Each rounded shape set its box as shader uniforms, which forced a batch flush per shape, and each flush
waited for the GPU. Alternatives: grouping shapes by uniform values (reorders drawing), or the box in
the vertices. Chosen: the box in the vertices (the offset from the centre as the texture coordinate,
the half size and the packed radius and thickness as the normal, a `flat` varying), and one shader for
the whole replay that draws every other operation as raylib's default shader does, so no flush happens
between a shape and the text beside it. rlgl attaches the normal buffer only to its own default batch;
IDEiL's 16-buffer batch attaches it itself.

## Crash reports of IDEiL's children in test runs

IDEiL resets an inherited crash handler for its children (so that a terminal's crash reporter writes no
memory dump). Alternatives: never reset (a product change), or a test-build switch. Chosen: the switch
(`keepCrashPorts`, bit 8 of the spawn class, set only by the test build), with the terminal harness
setting it for an app it starts under the quiet handler. The engine has no test build, so its own
children are not covered; making the engine keep a handler when IDEiL started it is the owner's call.

## TH18's verdict

The timing stage reports a failure as not comparable above the core count. The designer's steps of
2-4 ms move by a millisecond at loads well below it. Chosen: a unit may lower its own limit
(`capTimingLoad`); TH18 uses 8, the load its report already names, rather than asserting work counts,
which would not catch a slower step.
