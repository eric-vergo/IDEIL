# WP8-FX-ORACLE: which text a re-check's answer is about, and when a text counts as finished

Status: accepted (round 8, batch FX-ORACLE). It closes the oracle violation that
`docs/status/FX-V3.md` left unexplained. The rule is the one of `WP8-FX-V-verdicts-and-permits.md`:
a positive mark needs a current positive statement from a live checker about exactly the text the
tab holds and its inputs.

## 1. A verdict is recorded only for the text generation its question was asked of

**What was wrong.** The bridge stamps every report with the generation of the text it last handed
to the engine (`Local.sentGen`). That generation moves when the hand-over (an op) *starts*; the
op epoch, which the re-check's answer was compared with, moves when the op *ends*. An answer that
reached the bridge between the two passed the epoch test and was recorded as "accepted" for the
generation on its way to the engine. With a text that returns to its saved form (Undo, or an
edit back, or a reload) the buffer is clean, so the tab showed the double tick for a text the
checker had not seen. Reproduced in the terminal UI with the real engine and the real checker: a
saved theorem of `False` showed `✓✓`.

**The alternatives.**

1. *Keep the stamp, close the window* (taken). The re-check's answer, and the lean4lean replay's,
   is a verdict only when the op epoch is the one it started at, no op is in flight, no edit waits
   to be sent, no switch is under way, and the generation the report will name is the one recorded
   when the question started (`Local.checkRunGen?`, `Local.routeRunGen?`). Anything else is "of an
   earlier version": the check item says pending when a save owes another re-check, else that none
   was made of this version.
2. *Carry the generation in each item of a report.* The answer would be recorded at its own
   generation whatever the text is by then. Equivalent for what is shown (a generation never
   comes back, section 3), but it changes `EngineUpdate` and every producer of it. Not needed.
3. *Reuse an earlier acceptance of identical text.* After Undo the text is, byte for byte, one
   the checker may have accepted before. The product does not claim that: an acceptance is kept
   with a generation, and a generation is a version of the tab's text in time, not its content.
   A reuse rule would need the accepted texts kept with the inputs each was checked against and a
   confirmation that those inputs are unchanged; it would be a second route to the strongest
   mark. Left out.

**What follows for the user.** After an Undo back to the saved text while a re-check runs, the
tab shows the dash (no errors or warnings reported; not re-checked) until the next save. No
re-check starts by itself.

## 2. The end of an op ends a "busy" even when no poll saw it busy

**What was wrong.** The end of "busy" is the bridge's one signal that the engine finished a text:
it reads the diagnostics, asks for tokens and statuses, and starts the checks. When the hand-over
of an edit started and ended, and the engine finished the new text, between two reads of the
engine's status, "busy" was never seen. The engine item then went to `ready` at the new
generation with the diagnostics of the text before, until the idle reading of the diagnostics
(every 500 ms): a text with an error could show the dash for that long. With a real engine this
needs the UI thread to stall for as long as the elaboration takes; the stand-in engines of the
oracle finish at once, and under load (16 runs at once beside 24 CPU-bound processes) the
oracle met it in 6 and in 19 of 64 runs (two series).

**The rule.** The bridge keeps the op epoch of the last poll that found the engine not busy
(`Local.idleEpoch?`). A poll that is not busy at another epoch, with no busy poll in between, is
taken as the end of a busy stretch like any other: it reads the diagnostics in that same poll,
before any report of `ready` for the new generation.

**The alternatives.** (a) Counting one poll after every op as busy, whatever the status says: it
was tried and withdrawn. It moves every answer that waits for "not busy" by one poll (100 ms),
and the smoke flow `nav_external` then failed: Find All References, asked 100 ms later after a
return from another file, got the language server's answer without that file's uses (see
"Noticed"). (b) Reading the diagnostics in every poll: for the supervised and external engines
that is a round trip per poll, and the tokens, statuses and checks hang on the same signal.

## Noticed, not changed

On the external engine, Find All References asked a moment after returning from a file that
Go to Definition had just opened can come back without that file's uses: with the request 100 ms
later than today the flows `nav_external_beam` and `nav_external_plain` failed three times of
three, with it 300 ms or more later they passed, as they do with today's timing. The answer is
the language server's; IDEiL asks once. A user who presses the keys at that moment gets the
shorter list.

## 3. What was checked while reading the code

- `EditorDoc.editGen` only ever grows within a tab's life: `EditorDoc.withText` is its one
  writer, and edit, Undo, Redo, a reload, a restored recovery copy and Replace in Files all go
  through it (`VerdictOracle.sites` counts the places). A tab that is closed and opened again is a
  new tab at generation 0 with no kept verdict.
- Undo and Redo restore lines and the caret, nothing else (`Core.Undo`, `LineChange`): no mark,
  no verdict, no diagnostics. Gutter marks of declarations that end above the first changed line
  stay (`EditorDoc.declFresh`), as after any edit.
- An answer is tied to its tab by the path the bridge held when the question started and by the
  op epoch; a switch away and back is two ops. A kept label comes back on a return only when the
  kept engine still holds exactly the tab's text and the verdict was current when the tab was
  left (`restoreKernel`, `onDocSwitched`).

## Defaults taken, pending the owner's review

1. After a re-check's answer is dropped as "of an earlier version", no re-check starts by itself:
   the tab shows the dash until the next save (VS Code has no counterpart; the existing rule for
   an answer that arrives after an edit).
