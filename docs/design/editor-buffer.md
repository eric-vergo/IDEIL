# The editor's buffer, undo and very large files

What a document is in memory, how it is loaded and saved, how characters map to screen cells, how the
editing operations and the multi-document state work, how undo keeps changes within budgets, what
stays bounded per keystroke and per frame in very large files and on very long lines, and how
bidirectional and invisible characters are shown.

Where it lives: `Ideil/Core/Buffer.lean` (the buffer), `Ideil/Core/Document.lean` and
`Ideil/Project/Document.lean` (file conventions, load and save), `Ideil/Core/Undo.lean` (undo),
`Ideil/Core/LineDiff.lean` (the change between two versions), `Ideil/Core/Text.lean` (columns, byte
offsets, long-line limits), `Ideil/Term/Width.lean` and `Ideil/Term/Screen.lean` (cell widths and the
screen model), `Ideil/Core/Invisible.lean` (flagged characters), `Ideil/Edit/` (indent, comments, line
operations, words, brackets, abbreviations), `Ideil/UI/Reduce.lean` (`State.edit`),
`Ideil/UI/State/Doc.lean` (`EditorDoc`), `Ideil/UI/Highlight.lean` and `Ideil/UI/LexAhead.lean` (the
per-line caches and the background catch-up).

## The problem

1. A file must load and save byte-exactly, whatever its line endings and final newline.
2. Columns must mean the same thing to the cursor, the engine and the user (`Ln`, `Col`), while the
   screen gives some characters two cells and others none.
3. Every editing step must be undoable, with typing grouped as a user expects, and the history must
   be bounded in memory on any file.
4. A keystroke and a frame must cost what the visible part costs, not what the file costs, on files of
   hundreds of thousands of lines and on lines of millions of characters.
5. Text that reads differently from what Lean reads (bidirectional reordering, invisible characters)
   must be visible as such (`docs/SECURITY.md` S-10).

## The design

### The buffer

`Ideil.Core.Buffer` is an array of lines (never empty) and a cursor (`Pos`: line and column) with a goal
column for vertical motion. Columns count Unicode scalar values (codepoints), not bytes or cells.
Every operation is total: a cursor out of range is clamped first. An edit replaces the line array by a
new one that shares the unchanged line strings. Within a line, edits cut with `Text.splitAtCol`, which
finds the cut in constant time on an ASCII line (a line's codepoint length and byte size are stored, and
equal exactly when it is ASCII) and otherwise walks from the last cut on that line (`Text.ColHint`) or
from the nearer end, so typing in the middle of a very long line walks only as far as the caret moved.
Backspace and Delete take the part before the deleted character and the part after it with
`Text.takeCol` and `Text.dropCol`, so each part is copied once. An edit inside a line still copies the
line about twice (each part, then their join: the `String` API has no way to build a string of a given
capacity from two slices), about 1 ms on a line of 2,000,000 characters.
`Buffer.ofString` splits a text into its lines in one pass (`Buffer.splitLines`); `Buffer.newlines`
counts line endings without splitting.

### Load and save

`Ideil.Core.Document` holds what IDEiL knows about the file behind a buffer; `Ideil.Project.Document`
does the IO.

- Loading strips one final `\n` and remembers it (`finalNewline`), so a file of N newline-terminated
  lines shows N lines; saving adds it back. A new file defaults to `finalNewline := true`. An existing
  empty file stays empty. The final newline the file had at load or at the last save is
  `savedFinalNewline`; a tab whose final newline differs from it is dirty, as a changed line or sequence
  makes it. Only a restored recovery copy changes the final newline after a load
  (`recovery-and-hot-exit.md`, "Restore"); every other change of the text is a change of the lines.
- One end-of-line sequence per document, as VS Code has (`crlf`, `Document.detectCrlf`): CRLF when
  `\r\n` and lone `\r` together are more than half of the file's line ends (VS Code's rule, the lone CR
  counted with CRLF), LF otherwise and for a file without one. Loading turns every `\r\n` and every lone
  `\r` into `\n` (`Document.toLf`), as a paste and a restored recovery copy do, so no text that comes
  into the buffer from a file, the clipboard or a copy leaves a `\r` in a line, and a column or a search
  of such text never counts one. A line of the buffer can still hold a `\r`: an edit made by a command can
  put one there, and nothing removes it; `encodeDiffers` (below) covers the one case where that changes
  what Lean reads. Saving writes every `\n` as the sequence. A file with mixed endings is therefore saved with
  one sequence. The status item `LF`/`CRLF` and Change End of Line Sequence change it (`RunEol`): a tab
  whose sequence differs from its file's (`Document.savedCrlf`) is dirty, as a changed line makes it; the
  change is not an undo step. The uniform encoder (`Document.encode`) joins lines with one sequence.
  The engine gets this projection with LF.
- **Physical boundaries.** `Document.decodeLayout` and `Document.Layout.payload` form a separate,
  lossless pair. The scanner delays a CR until it knows whether LF follows. It records one tag
  per complete line and keeps the unterminated tail separate. A trailing boundary can be the
  hidden final newline or followed by an empty visible line. Both layouts write identical bytes.
  The exact encoder refuses a boundary count different from the number of visible lines minus one
  plus the final newline flag. A uniform run needs one tag and one count. Mixed files use an array.
  `Layout.crlf` gives the preference for a split, independent of existing boundaries.
  `Layout.cut` rejects reversed or out-of-range selections and keeps the hidden final newline.
  A literal CR or LF within a visible line can change the layout on reload. Removing text can
  also leave a CR and an LF on either side of an empty line. Those bytes would form one CRLF.
  The encoder checks the reloaded layout and refuses these changes. The explicit `Layout.repair`
  edit adds one CR before each such LF. This preserves the empty line with two ends, CR and CRLF.
  It changes one boundary per collision, the minimum possible when preserving every line.
  The proposal must pass the same reload check. The encoder never applies it automatically.
- **Acknowledged bytes.** `Document.Baseline` takes the actual text of a read or successful
  write. Failure keeps the baseline. The whole-file comparison `Baseline.dirty` compares exact
  text independently of insertion preference or equivalent EOF layouts. A lone CR can leave this
  comparison clean while `Baseline.inputAgrees` is false. The latter compares the normalized LF
  projection with the normalized file text. Neither operation supplies a checker verdict.
- **Change coordinates.** `Separators.splice` replaces the physical ends from the first line of
  a range up to but excluding its last line. A split adds a boundary, a join removes one and a
  literal replacement supplies all its own boundaries. The original suffix keeps its boundary.
  A diff of line text cannot locate the cut between identical lines or describe a change of line
  ends alone. A splice within a single line that inserts no boundary shares the old sequence.
  `IdeilProofs.Core.Separators.splice_inverse` proves the inverse with the removed span.
  `IdeilProofs.Core.Document.roundTrip` proves the file text and boundary count for either
  layout. These laws concern the pure operations. They do not cover the editor or the IO paths.
- **A document without unsaved changes holds the text Lean reads from its file.** Lean reads a file, and a
  text it is handed, with `String.crlfToLf`: a `\r\n` is a line end and a lone `\r` is not (an error in
  white space, part of a comment in a comment). The engine gets the buffer's lines joined with `\n`. For
  a file without a lone `\r`, `toLfWith` returns `String.crlfToLf` of the file text itself (or the text,
  when it holds no `\r`), so the engine's text is Lean's reading of the file by the code path, not by an
  argument about two normalizations. For a file with a lone `\r` the two differ, and `decode` says so
  (`Decoded.leanDiffers`, the count of lone `\r` not zero): the document is made with unsaved changes
  (`Decoded.doc`, the one constructor of a loaded document), keeps them through Undo and a change of
  sequence (`Document.unsaved`, the one rule of the unsaved mark), says why (`State.loneCrMessage`: on
  the open, on a reload, each time the tab is shown), and loses them only by a save. A save writes
  `encode`; Lean reads that as the engine's text unless the document is CRLF and a line of the buffer
  itself ends in `\r` (`\r\r\n`, which `crlfToLf` turns into `\r\n`); `encodeDiffers` finds exactly that
  case and `Document.saved` keeps the unsaved changes then (`State.crLineMessage`). Every reader of "has
  unsaved changes" (the marks, the close question, the quit question when no recovery copies are kept,
  the disk check, Revert Hunk, the build's and the audit's notes) thereby treats such a tab as what it
  is: a buffer that is not the file. The one function that tells whether a tab is unsaved after a change
  of its text, of its final newline or of its sequence is `State.dirtyAfter` (an edit, an undo, a redo,
  Change End of Line Sequence and a restored recovery copy all call it), over `Document.unsaved`, which
  compares the lines, the final newline and the sequence with the file's: `encode` is a function of those
  three, so a tab without unsaved changes writes the text that was loaded or saved and the engine gets
  that text with `\n` line ends (`proofs/IdeilProofs/Core/Document.lean`). Recovery asks a narrower
  question, "does the buffer hold a change that the file does not" (`EditorDoc.holdsChange`: the lines,
  the final newline or the sequence, not Lean's reading): such a tab gets a recovery copy only then, and takes the copy of an earlier session until
  then (`recovery-and-hot-exit.md`, "Restore"). The reason for the unsaved state is on the message line
  when the tab is opened, reloaded or shown (for a read-only tab it says that the line ends stay as they
  are, since no save of that tab can rewrite them), and it stays on the row of the tab's sequence in the
  pick of Change End of Line Sequence (`RunEol.currentDetail`). `docs/proved/MARKS.md`, "What Lean reads from the file", has the table of cases.

  The alternatives. (1) *Keep the tab clean and add a second state "differs from the disk as Lean reads
  it" to the verdict*: every reader of the unsaved mark listed above would need the second state too, and
  one that forgot it would again present the file as what was checked; the marks' machinery would gain a
  route that is not derived from an engine's record. (2) *Keep a lone `\r` in the line, as a character*:
  the buffer would be Lean's reading for a lone `\r` inside a line, but not for `\r\r\n` (the engines
  normalize the text they are handed once more, so a line that ends in `\r` loses it), so the same mark
  on the document would still be needed; and it departs from VS Code, whose behaviour the editor follows
  for line ends. (3) *Hand the engine the file's text with its sequence*: a change of sequence would then
  be a change of the engine's text, with a new check for no change of meaning. Chosen: the load-time mark
  and one rule for the unsaved state. The cost: such a file asks about unsaved changes when its tab is
  closed, although the user typed nothing; a read-only tab of such a file stays marked modified.

  Positions computed from the file on disk (the `.ilean` references and symbols, a definition in another
  file, a build's messages, git's hunks) count lines as Lean does. They are exact in a tab without
  unsaved changes, whose lines are Lean's (`Document.leanLines` gives the same split for a text of git);
  in a tab the load made modified they are the saved file's, as in every modified tab, and no map between
  the two line counts is kept (it would be stale after the first edit, and each jump would have to know
  whether its position came from the disk or from the buffer). Find in Files reads files with `decode`,
  so its positions are the buffer's in every case; Replace in Files does not write a file with
  `leanDiffers`, because its save would change lines that hold no hit.
- `save` refuses to overwrite a file whose modification time changed since it was loaded or last saved,
  unless forced (the overwrite dialog in `view-models.md`). A file that cannot be read (not UTF-8, a
  directory, no permission) opens as an empty buffer with `loadError` set, and saving it is refused.

### Cell widths and wide characters

`Ideil.Term.charWidth c` is the number of cells `c` occupies: 0 for combining marks and zero-width
characters, 2 for East Asian Wide and Fullwidth characters and emoji, 1 otherwise, including the
ambiguous-width symbols Lean uses (`∀ ⊢ ℕ ⟨⟩ α`), as Terminal.app and `wcwidth` count them. Control
characters count 1 (shown as their control picture or a blank), and so do the bidirectional and
invisible characters (shown as a marker, below). The table (`widthTable`) is a sorted array of inclusive
ranges searched by bisection, with a fast path below U+0300.

The screen model (`Ideil/Term/Screen.lean`): `Cell.cont` marks the right half of a wide glyph.
`Screen.putStr` advances by `charWidth`, writes the glyph and a `cont` cell of the same style, drops
width-0 characters, and writes a space where a wide glyph would cross the edge. `Screen.set` blanks the
other half when either half of a wide glyph is overwritten. `Screen.diff` widens each changed run so it
neither starts on a `cont` cell nor ends between a glyph and its `cont`; the terminal output emits
nothing for `cont` cells; the GUI draws each wide glyph after the background of its continuation cell.

Buffer columns stay codepoints; only the mapping to cells uses widths: the cursor's cell is the width
of the line from the scroll column to the cursor (columns past the end count one cell each), horizontal
scrolling keeps that width within the text area, and a click maps a cell back to a codepoint (either
half of a wide glyph selects it).

### Editing operations

The operations of `Ideil/Edit/` are pure functions on `Buffer`. Block operations return the new buffer
and a map `Pos → Pos` that moves the selection's other end with the text, so a commented, moved or
duplicated selection stays selected.

- **Indent** (`Ideil/Edit/Indent.lean`): indentation counts leading spaces. Enter keeps the line's
  indent and adds two after a block opener (`opensBlock`: the line ends with one of `openers`, a word
  opener only as a whole word, not the tail of an identifier such as `standby`; or the line is a lone `·`); Enter inside the leading whitespace
  leaves an empty left part and keeps the indent on the right. Backspace inside the leading whitespace
  deletes back to the previous two-column stop; Tab there goes to the next stop, elsewhere it inserts
  two spaces.
- **Comments** (`Ideil/Edit/Comment.lean`): if every non-blank line of the block starts with the
  language's comment prefix after its indent, strip it; otherwise insert it at the smallest indent of the
  non-blank lines. A selection ending at column 0 does not include that line, as in VS Code.
- **Lines** (`Ideil/Edit/LineOps.lean`): duplicate, move, indent and outdent a block; Home toggles
  between the first non-blank column and column 0.
- **Words** (`Ideil/Edit/Words.lean`) delete by the buffer's word motions, whose word class follows
  Lean identifiers (`h₁`, `α'`).
- **Abbreviations** (`Ideil/Edit/Abbrev.lean`, wired in `Ideil/UI/Reduce.lean`): the key that completes
  a unique abbreviation is typed as usual, then the abbreviation is replaced as its own undo step, so
  Ctrl-Z after `α` gives back `\alpha`. A pending abbreviation is dropped after any event that moves
  the cursor, so moving away and back cannot revive it.

### The edit and multi-document state

`State.edit` (`Ideil/UI/Reduce.lean`) is the one path for an edit of a text tab: it applies the
operation, computes the `LineDiff` (common prefix and suffix of the old and new line arrays) once, and
from it records the undo step, updates the dirty mark, shifts the diagnostics and invalidates the
lexer cache. An edit that leaves the text unchanged only moves the cursor and records nothing. A
read-only tab refuses with a message.

The dirty mark compares with the text as last loaded or saved (`EditorDoc.savedLines`, recorded by the
first edit after a clean state): an edit, undo or redo that comes back to it makes the tab clean again;
the comparison looks at the changed lines first, and unchanged lines compare by pointer.

Each tab is an `EditorDoc` (`Ideil/UI/State/Doc.lean`): the buffer, its undo history, the file record,
scroll, selection anchor, diagnostics, the per-line caches and the tab's kind. `State.docs` is never
empty; `State.active` names the shown tab, and the projections (`State.buf`, `State.undo`, …) and setters
act on it. Closing a dirty tab asks first; closing the last tab leaves an untitled one. How the engine
follows the active tab is in `engine-pool-and-lake.md`.

### Undo: changes within budgets

The history (`Ideil.Core.Undo`) is two stacks of steps, `past` and `future`. A step is a list of
`LineChange`s: the number of lines kept at the start (`pre`) and at the end (`suf`) and the lines put
between them (`mid`), i.e. what takes the lines after the edit back to the lines before it. A step also
keeps the cursor before the edit and the cursor after it, so a redo puts the cursor after the redone
edit. `LineChange.back old d` builds the change from the `LineDiff` the edit computed anyway; a typed
character's step holds one line.

**Grouping.** `Undo.recordGrouped` adds an edit to the open group when it is of the same `EditKind`
(`typing` or `deleting`; `other` never groups), within `gapMs` (1,000 ms) of the last, contiguous on one
line (typing one column right; deleting one column left or in place). When it kept the same lines at
both ends as the step's newest change, that change already takes the new lines back to the group's
start and nothing is added; otherwise its own change goes in front, so the step stays exact. Line
splits and joins (any edit that changes the line count), selection replacements, word deletions and
abbreviation replacements are `other`. A cursor movement closes the group.

**Budgets.** The two stacks together hold at most `max limit 1` steps (1,000 by default).
Each stack has its own `lineBudget` (2,000,000 lines, measured by `UndoStep.lines`). On a push
or a group extension, `keepWithin` keeps the longest prefix within both limits. If even the first
step exceeds the line budget, the stack keeps that step alone. Discarding it would break immediate
undo or redo. Splitting it would undo only part of a single edit. Undo and redo trim the receiving
stack because an inverse change can hold many more lines than the original. Trimming never changes
a buffer or its saved text.

A grouped key usually changes only the cursor of the step. The limits can change independently
of the steps, so the editor checks both limits before sharing the tail. The check reads step
weights in one pass and allocates no list. Only a tail that does not fit needs a second pass to
copy its retained prefix. In a native probe of 10,000 grouped records with 1, 100 and 1,000 steps
(median of three runs), sharing took 0.98, 6.51 and 58.57 ms. Rebuilding the list on each key
took 0.98, 13.18 and 154.43 ms on the same probe.

**Undo and redo** rebuild the line array from the step's changes (`UndoStep.restore`), which costs what
an edit that changes the line count costs; the buffer's line array is not shared with the history, so
the next edit can update it in place.

### Very large files: what is bounded per keystroke and per frame

The rule: a keystroke and a frame do work proportional to what changed and what is visible; work
proportional to the file runs in a task, and the frame shows a result that is never of an earlier text.

- **One diff per edit, logged for the caches.** The lexer cache keeps the last eight changes under its
  version numbers (`LineLog`, `Ideil/Core/LineDiff.lean`); the math cache and the invisible-character
  scan take the change since their own version from there (`HighlightCache.diffSince`), so no cache
  compares every line. Version numbers, not array identity, are the key: an identity test of two arrays
  is not expressible without `unsafe`. A number is never reused, and a cache whose version has left
  the log falls back to its own comparison.
- **Write only what changes.** The lexer cache writes a line's start state only when it changed, and the
  math cache keeps a `valid` count and writes a line's spans and state only when they differ
  (`MathScan.setIfChanged`), so a keystroke inside a line does not copy the per-line arrays. The scroll
  bar's count of display-math rows above the view reads a sorted index of the lines that end display math.
- **Lexing after a far jump.** A frame lexes at most `FarLex.budget` (1,000) lines past the exact
  states. Visible lines farther down are lexed from a guessed window that starts from the language's first
  state `FarLex.lookback` (1,000) lines above the first visible line (`HighlightCache.view`); math spans
  likewise from 200 lines above (`MathScan.Cache.view`). The window is cut at every change above its
  lines (a line's state depends only on the lines above it), so it never holds a state of an earlier
  text; a wrong guess is wrong only until the catch-up arrives. The catch-up (`Ideil/UI/LexAhead.lean`)
  is a task per tab, on a dedicated thread, that brings both caches to the end of the text; its answer is
  adopted when it is for the tab's current text, and otherwise rebased through the change since its
  version and used as the seed of the next task, so typing during the catch-up does not restart it from
  the top. An answer nobody waits for is dropped; one lost for 30 s is given up.
- **The outline of a large file.** Above `Outline.bigLines` (10,000 lines), or above `Outline.bigBytes`
  (500,000 bytes, `Outline.isBig`: a file with a code line of a million characters takes milliseconds to
  scan) the syntactic outline and its
  merge with the engine's symbols run as jobs, at most one at a time and at most every 250 ms while
  typing; the rows shown stay until the answer comes (`search-and-symbols.md`). The outline replaced by a
  new answer is released on a job thread (`AppJob.releaseSymbols`), and answers are marked shared between
  threads in their own task.
- **Work made in the task, not before it.** A job's input that costs the file (the engine's text after
  an edit, `EngineBridge.stateTextLater`) is made inside the job's task.
- **The find bar** over a document of more than 20,000 lines searches in a task with batches
  (`search-and-symbols.md`).
- **Recovery copies** of a tab over 10,000 lines are serialized and written in a task
  (`recovery-and-hot-exit.md`).
- **No frame kept for probes in the product.** The test build keeps each presented state for its
  scripts' probes; the product keeps none (`Probe.wanted`), since a kept state makes the next edit copy
  the line array instead of updating it in place.

### Very long lines

The limits are VS Code's, so that showing a long line costs what showing its start costs; the text is
never cut (editing, selection, search, copy and save see the whole line):

- the editor draws the first `Text.renderLimit` (10,000) codepoints of a line (`Text.shownPart`, VS
  Code's `editor.stopRenderingLineAfter`); a longer line ends with VS Code's `Show more (1.9 MB)` marker,
  which does nothing when pressed (the limit stays on, so every frame stays bounded); the caret, a
  click after the marker, find and selection reach the rest;
- no lexer scans a line of `Text.tokenLimit` (20,000) codepoints or more (`Text.tooLongToLex`, VS Code's
  `editor.maxTokenizationLineLength`): it is drawn in the text colour, carries no semantic colours, and
  the lexer's state passes over it unchanged;
- brackets on such a line are searched at most `tokenLimit` codepoints from where the scan enters it;
- the word under the cursor is looked for in a window of 500 codepoints on each side
  (`Buffer.wordWindow`, VS Code's `getWordAtText` window);
- the panes that quote text (infoview messages, hovers, Problems and References rows) cut each line at
  `renderLimit` with ` …` (`Text.cutLongLines`); diff halves are drawn up to `renderLimit`;
- search result rows keep about 30 characters before a match and 250 after it (`Search.previewAfter`).

### Bidirectional and invisible characters

`Ideil.Core.Invisible.kind?` classes a character as bidirectional (Unicode's `Bidi_Control`: U+061C,
U+200E, U+200F, U+202A–U+202E, U+2066–U+2069) or invisible (the format characters U+200B–U+200D,
U+2060–U+2064, U+FEFF, and further characters that show as nothing in a name or a line: the soft
hyphen, the combining grapheme joiner, the Hangul fillers, the Khmer inherent vowels, the Mongolian
selectors, the line and paragraph separators, the deprecated format characters, the variation selectors
and the tag characters; the module docstring lists them).

- Each is drawn as one cell with a marker glyph, `⇄` for a bidirectional control and `▯` for an
  invisible character, in the warning colour; with pixel chrome the cell is also boxed in that colour.
  One cell keeps every caret, scroll, hit-test and display-map computation unchanged, because they all
  measure through `charWidth`; VS Code's eight-cell `[U+202E]` placeholder would need a second width
  function threaded through all of them.
- `Screen.safeChar` maps them to their markers, a C0 control or DEL to its control picture and a C1 control
  to U+FFFD; `putStr`, the terminal UI's editor rows and the terminal frame go through it, so no surface
  sends one to the terminal. The GUI's editor cells use `Screen.guiCellChar`, which marks the same characters
  and draws a C1 control other than U+0085 as the font draws it, as VS Code's editor does. In the GUI's proportionally drawn texts (tab titles, the Explorer, dialogs, search results)
  spaces other than U+0020 are shown as `␣` (`Screen.safeText`), since there a thin space is a point wide.
- One warning per open text tab holding any is listed in Problems, at the first one, with the count and
  the first one's name (`State.invisibleMessage`); the status bar's warning count includes it. The scan
  is cached per tab (`EditorDoc.invisible`) and brought up to date by `prepareFrame` from the changed
  lines only; a byte check with no allocation passes over a line before any character is decoded. A
  line changed in place (the line count unchanged) is counted from the line it replaced
  (`Invisible.lineCountAfter`): the bytes the two share at their start and end are found by `memcmp`
  in doubling then halving blocks, cut back to character boundaries, and only the stretch between is
  read, so an edit in a line of 2,000,000 characters costs about 0.1 ms here instead of the 3 ms of a
  read of the whole line.
- A U+FEFF at the start of a file is flagged like any other: IDEiL keeps it in the buffer and writes it
  back, and Lean reads it.
- The terminal panel's emulator drops these characters rather than showing markers (`terminal.md`).

## Alternatives considered

- **Whole-buffer snapshots per undo step.** Each snapshot shares the line strings but costs one pointer
  per line, so on a file of 500,001 lines three snapshots fill the line budget and a fourth undo is not
  possible. Raising the budget would let depth grow only with memory. A persistent vector behind `lines`
  would change several hundred read sites. IDEiL keeps a change per step. The snapshot history is kept as
  the test reference (`LeanTests/Support/SnapshotUndo.lean`).
- **An edit region carried in `Buffer`, or a rope.** Every function that builds a buffer would have to
  keep the region right; a rope would rewrite every user of `Buffer.lines`. IDEiL computes the diff once
  per edit and logs it.
- **For a far jump: the nearest stored state**, which belongs to an earlier text and would colour lines
  from it; **checkpoints** every N lines, which save memory but re-lex up to N lines per read; **VS
  Code's guess** from the chain of less-indented lines, which does not see Lean's long-lived states
  (block comments and module docs at column 0); **lexing synchronously but faster**, still linear in the
  file.
- **An incremental outline scan.** The outline's ranges are set retroactively (a namespace's end by its
  `end` many lines later), so reusing rows after an edit needs a replay of those writes; a task gives the
  same result with far less code.
- **No render limit, every pass bounded by the window instead.** Cheaper on a screen of many long lines,
  but not what VS Code shows.
- **For invisible characters: VS Code's full table**, which includes spaces of other widths that IDEiL
  already draws as blanks of their own width.

## Measurements

- Undo depth on a file of 500,001 lines: three steps with whole-buffer snapshots (three snapshots fill the
  two-million-line budget); 1,000 steps with changes. Counted from the budget rule; it depends on no
  machine.
- The far-jump look-back, measured by lexing every 97th line's start state from the first state `w`
  lines above it and comparing with the exact state, over the 8,624 files and 2,349,551 lines of a
  Mathlib checkout (25,276 sampled lines; `IDEIL_FAR_JUMP_BENCH=1 IDEIL_FAR_JUMP_CORPUS=<dir>
  ideil-gui-test`): wrong start states with no look-back 2,975 (11.77 %), 50 lines 78 (0.30 %), 200
  lines 31 (0.12 %), 1,000 lines 0. A count; it depends on no machine (the Mathlib revision and the date
  are not recorded).
- Edits in a file of 500,001 lines of 70 characters (34 MB), one frame each on the GUI state with the
  chrome (`LeanTests/LargeFileEdits.lean`; a load average of about 8 on 24 cores; medians): a typed
  character 5.8 ms (1.9 ms in 5,001 lines), Enter or Backspace that joins two lines 7.3 ms, Enter then Undo
  15 ms, Page Down 1.0 ms (the same as in 5,001 lines). One copy of the line array, with its release, takes
  3.0 ms there: an edit of a line array that the state before it still holds copies the array and counts a
  reference to every line, so an edit is linear in the line count; Undo of a line break makes about five such
  passes. No step is worse than linear in the line count. Only a different storage of lines (below) would
  make these independent of it.

## What is tested and what is proved

Proved (in `proofs/`):

- `proofs/IdeilProofs/Core/Undo.lean`: `IdeilProofs.Core.Undo.undo_record` (undo after `record` gives
  back the buffer before the edit, given a `LineDiff` that describes the edit), `undo_recordGrouped`
  (undo after a grouped edit gives back the group's start), `redo_undo`, `undo_redo`, `redo_record`,
  `undo_eq_none_iff`, the budget lemmas `keepWithin_prefix`, `keepWithin_lines` and `keepWithin_length_le`, and
  `bounded_record`, `bounded_recordGrouped`, `bounded_undo`, `bounded_redo` (the number of steps in
  `past` and `future` together stays within `limit`; the line budget is not part of `Bounded`);
  `apply_inverse` and `apply_back` for `LineChange`.
- `proofs/IdeilProofs/Core/LineDiff.lean`: `IdeilProofs.Core.LineDiff.of_valid` (`LineDiff.of` always
  describes the edit it was computed for).
- `proofs/IdeilProofs/Core/Buffer.lean`: the buffer's validity invariant is kept by every edit and
  movement (`valid_insertText`, `valid_backspace`, `valid_delete`, `valid_deleteRange`, `valid_move`, …),
  line counts after edits, and the inverse pairs `insertChar_backspace`, `insertNewline_backspace`,
  `insertInline_deleteRange`.
- `proofs/IdeilProofs/Core/Text.lean`: the ASCII fast path and the column-to-byte functions agree with
  the general walk (`posOfCol_eq`, `splitAtCol_eq`, `window_eq_of_not_ascii`, …).
- `proofs/IdeilProofs/Edit/Indent.lean`: auto-indent's Enter and Backspace keep validity
  (`valid_insertNewline`, `valid_backspace`); Backspace undoes Enter on an unindented line whose text before
  the cursor opens no block and that has no space after the cursor (`insertNewline_backspace`; false without
  these hypotheses), and undoes a typed character unless it is a space typed where only spaces precede the
  cursor (`insertChar_backspace`).
- `proofs/IdeilProofs/Core/Invisible.lean` (`isFlagged_iff`, `markerOf_not_flagged`,
  `controlShown_safe`) and `proofs/IdeilProofs/Term/Screen.lean` (`safeChar_safe`, `safeChar_blank`):
  the markers are not themselves flagged characters, and `safeChar` never returns a flagged or control
  character.

What these do not cover: the theorems are about the Lean definitions; the compiled code is trusted to
implement them, and the reducer's use of them (`State.edit`) is tested, not proved.

Tested:

- `LeanTests/UndoSteps.lean`: 300 random sequences of edits, undos and redos give the same buffers as the
  snapshot reference; a planted fault is caught.
- `LeanTests/LargeFileKeys.lean`, `LeanTests/FarJump.lean`, `LeanTests/LargeFileChrome.lean`,
  `LeanTests/LongLine.lean`, `LeanTests/JobStart.lean`, `LeanTests/LargeFileEdits.lean`: the keystroke
  frame on a file of 500,001 lines against the same work on 5,001 lines in the same run (a ratio, so a
  loaded machine slows both alike), line breaks, undo and Page Down in 500,001 lines of 70 characters
  (bounded by the small file's frame and a measured copy of the line array), far jumps and the catch-up,
  very long lines; their time bounds are timing units (`testing.md`).
- `LeanTests/Fuzz/EditCaches.lean` (fuzz target `edit-caches`): after random edits, undos, redos and
  frames, every per-line cache equals a scan from nothing; `LeanTests/Fuzz/Extreme.lean`: very long lines.
- `LeanTests/InvisibleChars.lean`, `tests/scenarios/113_bidi_markers.txt` and the `bidi` flow of
  `tests/gui/app-flows.sh`: the markers, the Problems row, the terminal UI and the GUI.
- `LeanTests/SplitEditor.lean` and `LeanTests/ViewConsistency.lean`: multi-document and split state.
- Terminal scenarios in `tests/scenarios/` for undo and redo, undo grouping, undo back to the saved
  text, wide characters, CRLF, auto-indent, comment toggling, tabs and abbreviations.

## Known limits

- The width table is an approximation of Unicode's: no tracking of Unicode versions, no grapheme
  clusters; a ZWJ emoji sequence shows as its parts. Combining marks are dropped from the screen (the
  buffer keeps them).
- A tab character is not indentation and is shown as one cell.
- Typing on a very long non-ASCII line costs a walk to the caret and a copy of the line; only a
  different storage of lines (a piece tree, a rope, chunked lines) would make an edit independent of the
  line's length.
- An edit in a very large file copies the line array (measured above: about 3 ms per copy at 500,001
  lines, a few copies per frame); chunked lines would make it independent of the line count.
- After a far jump in a very large file, visible lines may be coloured from a guessed state until the
  catch-up arrives; with 1,000 lines of look-back the measurement above found no wrong state.
- An edit that changes many lines (Replace All over a large file) is one synchronous step with an undo
  step that holds every changed line.
- The `Show more` marker does not lift the render limit.
- A line too long to tokenise shows no semantic colours.
- With `IDEIL_ENGINE=external` the text is normalized twice: IDEiL hands the server
  `String.crlfToLf` of the buffer's text (`Ideil/Engine/External.lean`), and the server applies
  `crlfToLf` to what it is handed. A buffer line that ends in two carriage returns (only a command's
  edit can make one) therefore reaches the server's elaborator with none, while Lean reads the saved LF
  file with one; `encodeDiffers` does not mark that case. The external route shows no tick (the dash
  at most), so no positive mark rests on it.
- Copy from a CRLF tab puts `\n` line ends on the clipboard (the buffer's lines joined with `\n`); VS Code
  puts the document's sequence there.
