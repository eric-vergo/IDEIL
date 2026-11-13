# WP7-FX7: far jumps in very large files, and the big file's engine outline

Bug rows QA10-FX203 (a jump to the end of the 500,001-line file took one frame of about 1.2 s: the frame lexed and
math-scanned every line down to the caret) and QA10-FX205 (the engine's outline of a big file was merged with a fresh
syntactic scan of the whole file in the reducer, about 100 ms). Status and measurements: `docs/status/WP7-FX7.md`.

## 1. How the visible lines are coloured before the exact states reach them

**Choice.** A frame lexes at most `FarLex.budget` (1,000) lines past the exact states (`HighlightCache.ensure`, and
nothing at all when neither the lines it needs nor a line where the states could converge are within that budget).
The visible lines past the exact states are lexed from a **guessed window**: over the current text, from the
language's first state `FarLex.lookback` (1,000) lines above the first visible line (`HighlightCache.view`); the math
spans the same way from 200 lines above (`MathScan.Cache.view`), with the Verso flag of the last exact math state.
After such a frame the shell starts a **catch-up task** (`LexAhead.run`) that brings the lexer states and the math
spans to the end of the text; the reducer adopts its answer (`RunLexAhead.answer`).

Alternatives:

- *The nearest stored state* (the state left in the cache from an earlier text, or from an earlier lex). Rejected:
  it is a state of an earlier version of the text, so a comment opened and deleted again near the top would colour
  the lines far down as a comment until the catch-up arrives (the stub check "a frame drawn before the catch-up shows
  no colours of an earlier text" is exactly this case).
- *Checkpoints of the lexer state every N lines kept current by the version log.* The cache already keeps the state
  of every line and the version log keeps it current; what is missing after a jump is not a stored state but a lexed
  one. Checkpoints would only save memory, at the cost of re-lexing up to N lines per read.
- *VS Code's guess* (`guessStartState`: the initial state at the chain of lines of smaller indentation above the
  view). It suits brace languages; Lean's long-lived states are block comments and module docs written at column 0,
  which that chain does not see. Measured on Mathlib as "the first state, no look-back": 11.77 % of sampled lines
  wrong (below).
- *Lex synchronously but faster.* The frame would still be linear in the line count.

**Evidence for the look-back.** `IDEIL_FAR_JUMP_BENCH=1 IDEIL_FAR_JUMP_CORPUS=<Mathlib> ideil-gui-test` lexes every
97th line's start state from the first state `w` lines above it and compares it with the exact one, over the 8,624
files and 2,349,551 lines of the Mathlib checkout of `/tmp/ideil-preflight-mathlib` (25,276 sampled lines):

| look-back | wrong start states |
|---|---|
| 0 lines | 2,975 (11.77 %) |
| 50 | 78 (0.30 %) |
| 200 | 31 (0.12 %) |
| 1,000 | 0 |

The lexer's window costs about 1,000 lines a far jump (about 1 ms); the math window 200 lines, since a display block or
a fence in a comment that spans more is rare and a math scan costs more per line.

**Never stale, at most the catch-up's time wrong.** The window is cut at every change above its lines (each line's
state depends only on the lines above it), so it never holds a state of an earlier text; the math window is keyed on the
highlight generation and on the lexer guesses it was scanned with, and cut the same way at an edit. A wrong guess is
wrong for as long as the catch-up takes: on the parity file about 1.2 s on a quiet machine (1,158–1,206 ms at load
6–12; 3.1–4.4 s at load 22–28, `lexahead` lines of the frame trace), shown until its answer is drained and the next
frame drawn.

## 2. The catch-up while the user types

**Choice.** One task per tab at a time (`EditorDoc.lexAhead?`). An answer for the tab's current text is adopted (the
lexer states, the math cache; the window goes). An answer for an older text, while the tab still shows guessed lines,
is the seed of the next task (`LexAhead.rebase`): the answer's caches are brought to the current text through the change
since its version (the version log's, or the task's own comparison when the log no longer holds it), so the next task
lexes only from the first changed line and its answer arrives a few milliseconds later (3.9 ms in the parity run). An
answer nobody waits for is dropped; one lost for 30 s is given up. Alternatives: restart the task from the tab's caches
after every edit (typing faster than the task never lets it finish; the first version of this package did this when the
log of eight steps overflowed, and the parity run showed a second full catch-up), or merge the answer's states into the
tab's cache on the main thread (a splice and copy of 500,000 entries per adoption).

The task runs on a dedicated thread (`IO.asTask (prio := .dedicated)`): it takes about a second and must not hold a
thread of the pool the other jobs share.

## 3. The engine outline of a big file

**Choice.** Above `Outline.bigLines` (10,000) lines the merge of the engine's rows with the scanner's
(`Outline.engineMerge`: a scan of the file unless the shown outline is the syntactic one of this text, then
`mergeLean` or `reanchorLean`) runs in a task (`AppJob.outlineMerge`); the rows shown stay until it answers
(`State.outlineMergeAnswer`), as the syntactic outline of such a file already did (`AppJob.leanOutline`, FX2).
Alternatives: merge with the last syntactic outline the outline task computed, without a task (`mergeLean` is
quadratic in the number of declarations, so a big file of declarations would still be slow in the reducer), or make the
scan incremental (FX2's decision file §2: the outline's ranges are set retroactively).

## Defaults taken, pending the owner's review

- After a far jump in a very large file the visible lines are coloured at once from a guess (the lexer started 1,000
  lines above the view), and corrected when the background catch-up arrives (about a second for 500,000 lines). VS Code
  shows such a file (over 300,000 lines) uncoloured altogether (its large-file mode); for smaller files it tokenises in
  the background and colours the viewport from a guess too.
- The frame lexes at most 1,000 lines itself; the numbers (`FarLex`) are not settings.
- The engine outline of a Lean file over 10,000 lines appears when its merge task answers (about 100 ms after the
  engine's answer for 500,000 lines); the rows shown before stay meanwhile.
