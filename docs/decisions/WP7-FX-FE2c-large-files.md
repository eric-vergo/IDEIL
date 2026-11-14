# WP7-FX-FE2c: goals while a file is checked, the find bar and Replace All in very large files, keystrokes with the chrome on

Four fixes from the QA pass QA-FE2 ("goals and very large files") and the parity rows that had not measured
the last one. VS Code is the reference throughout; where its record (`docs/decisions/WP7-FE13b-vscode-scrolling.md`,
`docs/qa/round8/parity/VSCODE.md`, `docs/decisions/WP7-FX3-goal-request.md`) is silent, this file says so and
takes the plain reading of "as VS Code".

## 1. Goals while the file is checked

The goals step asked, and showed an answer, only when the engine was not `busy`, and `busy` included the
engine's own "elaborating" status. The infoview stayed empty until the whole file was checked.

**Now** (`EngineBridge.goalsStep`, `goalsReached`): the step separates "the engine does not hold the current
text" (`stale`: an op in flight, an unsent edit, a tab switch) from "the engine is elaborating"
(`Local.elaborating`, `Local.progressAt` from the last poll). The goals of a position are asked for and shown
when the text is held and the engine is idle or its progress line is past the position's line. A position not
reached yet gets the infoview's `(updating…)` mark once and is asked for when a later poll's progress passes it.
FX3's rules stay: one request in flight, a held key waits for rest. A request made while the engine elaborated
is made once more when it turns idle (the goals of a finished proof can change at the end of the file's check,
for example a "goals accomplished" mark). The progress counts only from a poll that holds the current text: an
engine created between two polls is not asked before a poll has read its status (otherwise a request went out
before the check started, waited for its timeout and showed "No goals").

The same step serves both engine kinds; the supervised worker reports its progress line, the external routes
report `$/lean/fileProgress`.

Alternatives:

- **Ask whenever the text is held and let the server wait** for the position's snapshot, as Lean's server does
  for VS Code's infoview. The supervised worker's goal call answers after its goal timeout when the position is
  not elaborated, and one request in flight for a far position would block a near one the user moves to. The
  progress gate gives the same visible result (goals as soon as the position is elaborated) with neither cost.
  Not chosen.
- **Keep the old rule** (goals at the end of the check). Rejected by the brief.

## 2. The find bar in a very large document

The search ran in the reducer on every query change and copied every candidate line into a character array:
about 0.8 s per key over 500,001 lines.

**Now:** a document of more than `Find.bigLines` (20,000) lines is searched in a task (`AppJob.findSearch`),
which sends a batch every `Find.batchLines` (20,000) lines (`AppMsg.findBatch`), as Find in Files streams its
results; a newer query or a closed bar stops it between two batches (`findLatest`, `AppJob.findCancel`), and a
batch of an older search is dropped (the job number). While it runs the count reads `…` (nothing found yet) or
`n…`. Next and Previous go to a match already found when the search has passed the caret, and otherwise wait
for the batch that brings it (`FindState.pendingStep`). A small edit is followed without a new search
(`FindState.followEdit`: the matches before and after the change move, the changed lines are searched again).
Small documents keep answering in the same frame. The literal search reads each line in place
(`Find.literalInLine`), with no per-line copy.

Alternatives: a per-frame line budget in the reducer (as the lexer's catch-up once worked) would keep the
search on the frame path and make a long query take many frames; a task with batches is what Find in Files
already does. Chosen: the task.

## 3. Replace All

Replace All replaced the matches the bar kept, at most 10,000. **Now** it replaces every match of the document
(`Find.replaceEvery`, one line at a time, no array of every match), as VS Code's Replace All replaces a whole
model, as one undo step. The cap on what is highlighted stays. Over 500,001 matching lines the frame takes
about 0.4 s and the resident memory grows by about 60 MB (the new lines and the undo step's snapshot).
Running the replacement in a task was not chosen: the edit has to apply to the text it was computed for, and
VS Code also replaces in one synchronous step.

## 4. Keystrokes with the chrome on, and the per-frame work that grew with the document

- `Chrome.currentSymbol?` scanned the symbols with a structural comparison, four times a frame. The frame
  cache now keeps the innermost symbol's index (`EditorDoc.currentSymIdx?`, found by the binary search that
  finds the enclosing symbols).
- Enter and Backspace (and Delete at a line end) built the line array from three copies; the per-line caches'
  splices (`Chars.insertAfter`, `Chars.deleteAt`) copied too. Now one copy at most.
- The background frames of 15 to 24 ms after edits: the frame that adopted a large outline answer freed the
  outline it replaced (half a million symbols, about 20 ms) and marked the new answer as shared between threads
  (about 10 ms). The replaced outline is now let go on a job thread (`AppJob.releaseSymbols`) and the outline,
  catch-up and merge answers are marked in their own task (`App.sharedHere`).
- The GUI's frame loop kept every presented state in a global reference for its scripts (`IdeilGui.Probe`), in
  the product too, which has no script reader. Storing a state there marks what is new in it as shared, and the
  kept state stops the next edit from updating the line array in place: about 1.9 ms of a 3.4 ms keystroke at
  the end of a 500,001-line file (`LargeFileChrome` reports it). The product keeps nothing now
  (`Probe.wanted`); the test build keeps each frame as before, so every scripted measurement still includes that
  cost and the product is that much faster than the parity rows say.
- Not fixed, for the record: the first key of an undo step copies the line array once (the snapshot undo of
  `docs/decisions/WP-01-undo-snapshots.md`; 11-13 ms in the test build at 500,001 lines, quiet machine). The
  QA pass's 104 ms first key was not reproduced on the parent or on this branch. With the engine on, one
  background frame of about 16 ms every few seconds remains (an engine answer adopted; not measured further).

## 5. The parity rows and what they run with

The QA pass read `scripts/gui-drive.sh`'s `IDEIL_CHROME=off` as the parity runner's setting; the re-check
corrected it: `scripts/parity.sh`'s `drive` and the feel runner pass `IDEIL_CHROME=on` through
`GUI_DRIVE_ENV`, which comes later on the launch line and wins, and the pixel chrome is on unless
`IDEIL_PX_CHROME=off`. The blind spot was M6's file: 500,000 comment lines have no symbols, so the OUTLINE
section, the breadcrumbs and the current-symbol highlight had nothing to show.

**Now:** M6 also runs a file of 500,001 declarations (`def f<i> : Nat := <i> -- n`, the QA pass's file): keys at
its start, its middle and its end, and a Go to Line far jump (`m6_decls`). Like M6's other rows they are
reported, not failing (M6 has no failing row); the brief's "failing-mode gates where the chrome-off rows are
gates" therefore gives reported rows. M3 already measures the chrome on (the feel runner's `env_base`), so it
needs no second row.

Rows that should run with the product's defaults, by what `gui-drive.sh` switches off for isolation:

- **Recovery copies** (`IDEIL_RECOVERY=off` in `gui-drive.sh`, on in the product): they write the text a
  second after an edit, which matters in a 500,001-line file. Moved for M6 (both files); the M6 rows pass with
  them. Recommended for M3's typing scenario as well; not moved here because FX-FE1 is changing M3's keystroke
  row at the same time.
- Git, recent files, the session, the configuration, the theme, the blueprint cache and the trash stay off: they
  isolate the run from the owner's settings and do no per-frame work in the measured flows (the test files are
  not in a repository).

## Defaults taken, pending the owner's review

- The find bar searches in a task above 20,000 lines; the count shows `n…` while it runs.
- Next / Previous while a search runs go to a match already found, else wait for it.
- Replace All replaces every match of the document, uncapped, in one frame.
- Goals of a position the engine has not reached yet show the last goals with `(updating…)` until the progress
  passes it.
