# WP7-FX2: keystrokes and the open of a very large file

The parity runner's M6 (`scripts/parity.sh --only big`: Go to File to a file of 500,001 comment lines, C-End,
30 keys 60 ms apart) measured 34 ms of Lean-side work per keystroke, about 130 ms on every fifth key, against a
budget of 8 ms (VS Code: 5.0 ms median key to swap), and 251–291 ms for the open (VS Code 113 ms); bug row
QA10-FE203. Status, measurements and the before/after table: `docs/status/WP7-FX2.md`.

## 1. Find the causes by measurement first

A phase benchmark of the keystroke frame on the pixel GUI state (`LeanTests/LargeFileKeys.lean`: the reducer,
`prepareFrame`, the composed screen, the named targets; `IDEIL_LARGE_FILE_BENCH=1 ideil-gui-test`) reproduced the
app's numbers exactly (32 ms, 120 ms every fifth key), and `sample` on the benchmark and on hidden instances
attributed them. The leads in the brief were checked one by one: `refreshInvisible` and the lexer cache's rescan
were each a pass over every line, but small (about 0.5 ms each); recovery copies and session saves were not in M6
at all (the harness runs with `IDEIL_RECOVERY=off`), but cost every user about 10 ms a key (§5). The large costs
were elsewhere:

| Cause | Cost at the end of 500,001 lines |
|---|---|
| The scrollbar (`State.mathRowsBefore`, from `scrollThumbs` in the screen and again in the targets) added up the display-math block rows of every scanned line above the view, twice per call | about 24 ms a key |
| The syntactic outline (`RunChrome.synKick` → `Outline.leanSymbols`) of the whole file, in the reducer, at most every 250 ms | 90–130 ms every fifth key |
| The math cache truncated with `extract` (a copy of two 500,000-entry arrays) and compared every line before the edit | a few ms a key |
| Every per-line cache (lexer, math, invisible characters) found the changed lines by its own comparison of every line; the edit did it twice more (`b.lines == s.buf.lines`, the dirty mark) | about 0.5 ms each |
| `Array ==` compares from the last element: an edit at the start compared all 500,000 lines first | about 2 ms at the start |
| Writes to shared arrays copy them: the GUI keeps the state in global references (the probe, the live-resize frame), which marks it shared between threads, and a shared array is never written in place | one copy per written array per frame |

## 2. The outline of a large file in a task, not incremental

**Choice.** Above `synBigLines` (10,000) the kick asks for the syntactic outline as a job (`AppJob.leanOutline`,
answered by `AppMsg.leanOutline`, applied by `RunChrome.outlineAnswer`), one at a time, at most every 250 ms as
before; a job not answered in 5 s is given up. The rows lag the text by the scan's time on a background core
(about 100 ms for 500,000 lines), as they already lagged by up to 250 ms. Alternatives: an incremental scan with
checkpoints (the outline's ranges are set retroactively — a namespace's end by its `end` many lines later — so
reusing the rows after an edit needs a replay of those writes; much more code for the same result), or a faster
scan alone (ten times faster would still be a 10 ms spike every 250 ms, and a larger file would bring it back).
Small files keep the synchronous scan, so their outline follows each key at once, as before.

## 3. One diff per edit, logged for the caches that follow

**Choice.** `Ideil.Core.LineDiff` (common prefix and suffix of two versions of the lines) is computed once by
`State.edit` and handed to the lexer cache; the lexer cache logs the last eight changes under its version numbers
(`LineLog`), and the math cache and the invisible-character scan take the change since their own version from
there (`HighlightCache.diffSince`). Version numbers, not array identity: a pure identity check of two arrays is not
expressible without `unsafe`, and `withPtrEq`'s fallback is a comparison. A version number is never reused
(`HighlightCache.reset` carries it across a language change or a reload), and a cache whose version is not in
the log falls back to its own comparison. The fuzz target `edit-caches` checks the result against scans from
nothing after random edits, undos and frames. Alternatives: an edit region carried in `Buffer` (every function
that builds a buffer would have to keep it right), or a rope for the lines (the change the problem needs, but a
rewrite of every user of `Buffer.lines`).

## 4. Write only what changes; keep the arrays flat

**Choice.** The lexer cache writes a line's start state only when it changed, and the math cache keeps a `valid`
count instead of truncating, writing a line's spans and state only when they differ (`setIfChanged`). A keystroke
inside a line rarely changes either, so the 500,000-entry arrays are not copied. The scrollbar's sum reads a
sorted index of the lines that end display math (`MathScan.Cache.display`). Alternatives: chunked arrays for the
caches (bounded copies always, but a new container type through `Scan.Cache` and its tests), or not sharing the
state with other threads (the probe and the live-resize frame need it).

## 5. Recovery work off the frame, protection unchanged

The shell serialized the whole buffer after every edit for the crash handler (`Platform.setRecovery`), also in the
GUI, whose platform has no handler: about 10 ms a key at 500,000 lines. The recovery copy, written two seconds
after the last edit, took about 12 ms of a frame.

**Choice.** `Platform.keepsCrashText` (true only for the terminal) decides whether the text is made at all. In the
terminal a tab over 10,000 lines (`recoveryTaskLines`) is serialized in a task, one at a time; the text is handed
to the handler on the main thread once ready, unless the tab was saved meanwhile, and an edit during the task
starts the next. The copy of such a tab is written by a task, chained after the previous write
(`recoveryWrites`), and every removal of a copy, the read of File ▸ Restore from Recovery Copy and a quit wait for
the chain first. The copies are still written in full, as before (the owner's decision that copies are flushed as
written; TR15 builds restore-on-start on them).

**What is at risk, and for how long.** A recovery copy is never older than before: during the write of a large
tab's copy (about 12 ms for 7 MB, longer on a loaded machine) the copy on disk is the previous one, exactly as
during a synchronous write. The terminal's crash handler may hold the text of an earlier edit for as long as one
serialization takes (about 10 ms for 7 MB) after each edit of a tab over 10,000 lines; a crash in that window
writes that earlier text. Small tabs are unchanged.

## 6. The open

**Choice.** `Document.detectCrlf` reads up to the first line ending instead of splitting the whole text into a list
of lines; `Buffer.ofString` splits in one pass into an array (`Buffer.splitLines`); the engine guard counts line
endings (`Buffer.newlines`) instead of splitting (the one change in the engine bridge). 264 ms → 95–115 ms. What
remains (QA10-FX204): the file is read and decoded twice (the guard reads it again: about 20–30 ms), the decode
and split themselves (about 40 ms for 7 MB), and the first frame.

## 7. Tests

Each bound compares the large file with the same work on 5,001 lines in the same run, interleaved, by a generous
factor, and measures a miss once more before failing, so a loaded machine slows both alike. All seven checks fail
on the parent commit and pass here (`docs/status/WP7-FX2.md`). FE6's lead (the 50k first frame slower after TX9):
before TX9 125–132 ms, on main 135–138 ms, on this branch 132–137 ms (alternating runs, load 13–14): about 4 %, the
cost of TX9's attribute comments, not a regression to fix; the check's bound (150 ms) holds alone.

## Defaults taken, pending the owner's review

- A Lean file over 10,000 lines gets its syntactic outline from a background task, at most every 250 ms while
  typing; the rows follow the text with the scan's delay (about 100 ms at 500,000 lines). VS Code also computes
  document symbols off the UI thread.
- In the terminal, the crash handler's text of a file over 10,000 lines follows the edits with the delay of one
  serialization (§5).
