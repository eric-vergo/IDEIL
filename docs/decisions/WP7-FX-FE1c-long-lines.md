# WP7-FX-FE1c: very long lines, the zoom's part rows, jobs on the main thread

Spec: the task brief (no block in `docs/PLAN-7.md`): QA10-QAFE1-03 of the QA pass QA-FE1, findings AB2 and
AB3 of the review RV-FE1, and the audit of the jobs the app starts. Status: `docs/status/WP7-FX-FE1c.md`.
Tests: `LeanTests/LongLine.lean` (`run`, `timing`), `LeanTests/JobStart.lean` (`timing`),
`ViewConsistency.zoomBothWays`, the long-line cases of `LeanTests/Fuzz/Extreme.lean`; the selector
`IDEIL_FXFE1C_ONLY=1`.

VS Code is the reference ("Let's duplicate vscode behavior"). The pinned copy (1.145.3) was not on disk
(the machine restarted, and nothing may be downloaded), so VS Code's rules below are taken from its source
as known for that line of releases, not re-read from the pinned copy; each is named by the setting or the
function it comes from, so that the documentation package or a later pass can check it against the copy.

## 1. What a long line shows

- **Chosen: VS Code's `editor.stopRenderingLineAfter` (10,000)**: the editor draws a line's first 10,000
  codepoints (`Text.renderLimit`, `Text.shownPart`); a longer line ends with VS Code's marker
  `Show more (1.9 MB)` (`viewLineRenderer`'s `mtkoverflow`, its size by `renderOverflowingCharCount`:
  characters below 1024, else tenths of a KB or MB), drawn in the primary button's colours with a blank
  cell on each side (VS Code draws it as a button with padding). A column past the drawn part is drawn after
  the marker (VS Code's visible range of such a column), a cell after the drawn text stands for the line's
  end (a click after a line's text), and the horizontal scroll stops where the drawn part and its marker
  fit (VS Code's scroll width is measured from what it renders). The text itself is never cut.
- *Every pass bounded by the window from the scroll column instead, with no limit*: cheaper still on a
  screen of many long lines, but not what VS Code shows, and the brief names the limit. Rejected.
- **Default taken, pending the owner's review: the marker does nothing when pressed.** VS Code's long lines
  helper (`editor.contrib.longLinesHelper`) turns the limit off for that editor on a press at or past the
  limit, after which the whole line is drawn, at the cost the limit exists to avoid; the brief asks for every
  frame bounded, so IDEiL keeps the limit. The rest of the line is reached by the caret (End, a click after
  the marker), find, selection and copy.

## 2. What a long line is lexed as

- **Chosen: VS Code's `editor.maxTokenizationLineLength` (20,000)**: a line of 20,000 codepoints or more
  (`Text.tooLongToLex`, VS Code's `>=`) is not scanned by any lexer (`scanLine` of each language, the math
  scanner): no spans, the scanner's state passes over it unchanged (VS Code's `nullTokenize`). It is drawn
  in the text colour.
- **Default taken, pending the owner's review: such a line also shows no semantic colours**
  (`SemLines.forLine` gives none): laying a long line's tokens over its spans is quadratic in the tokens.
  VS Code would still colour the semantic tokens of the drawn part.

## 3. The passes that read past what is shown

- **Brackets**: on a line too long to tokenise every bracket counts (VS Code's brackets on an untokenised
  line), and the scan reads at most `tokenLimit` codepoints from where it enters the line; a partner farther
  along such a line is not found. **Default taken, pending the owner's review** (VS Code bounds its search by
  time instead).
- **Words** (the hovered word, Go to Definition's word, the completion prefix): VS Code's `getWordAtText`
  window (1,000 codepoints around the column): `Buffer.wordWindow` 500 on each side.
- **Search rows**: VS Code's search preview (`MAX_PREVIEW_CHARS`, 250): a row keeps about 30 characters
  before the match and 250 after it (`Search.previewAfter`).
- **The panes that quote text** (infoview messages, hovers, Problems and References rows): each line cut
  at `renderLimit` with ` …` (`Text.cutLongLines`). **Default taken, pending the owner's review**: the app's
  usual cut mark, not VS Code's editor marker, which promises an action these panes do not have. Goals are
  not cut: their text carries the spans of the interactive goal, and Lean's pretty printer breaks its output
  at its width.
- **Diff tabs**: each half drawn up to `renderLimit`, without a marker. **Default taken, pending the owner's
  review.**
- **Columns to bytes**: on an ASCII line a codepoint column is its byte offset, known in constant time
  (`length` and `utf8ByteSize` are stored), so `Text.window` takes a window by its bytes; other lines are
  walked to the column without copying.

## 4. Typing on the long line

- **Kept: the buffer's edit stays as it is** (`Buffer.insertInline` splits the line through `String.toList`,
  about 25 ms for 2,000,000 characters; the whole frame 30 ms). Its proofs (`insertChar_backspace`,
  `insertInline_deleteRange`) are about that definition. A copy by bytes would bring the edit to the walk
  to the column plus a copy of the line (about 3 ms near the start, 13 ms near the end of a 2,000,000-character
  line on a non-ASCII line): still proportional to the line. Only a different storage of the line (VS Code's
  piece tree, a rope, or chunked lines) makes an edit independent of the line's length; not built here.

## 5. The part row after a zoom

- **Chosen: one normalisation (`State.normRowSubs`) for every surface whose rows are the editor's cell
  high** (each tab's editor in both groups, its infoview, the build output, the completion list, and now the
  scratch output), **called where the cell height reaches the state**: the reducer's `resize`, the shell's
  geometry update (`pxSync`, the zoom keys' and a display change's path), and `prepareFrame` before every
  frame. The offset is kept in points and re-split at the new row height (VS Code's stable viewport after a
  font change keeps the top line and the offset into it in pixels). The other lists (tree, outline, quick
  pick, help, Welcome, Library) keep their point row heights through a zoom.
- *Scale the offset by the new row height over the old*: keeps the same fraction of a row, but VS Code keeps
  the offset in pixels, and the reducer's resize does not know the old height. Rejected.

## 6. Jobs started from the frame

- **Chosen: the work a job does is made in its task** (`IO.lazyPure` inside the action, or the action's
  value built from the inputs only). The audit (the list is in the status file) found one more: the engine's
  update after an edit, its open and its restarts made the document's whole text on the main thread before
  the op's task was made (9.7 ms on 500,001 lines); `EngineBridge.stateTextLater` makes it in the task.

## Defaults taken, pending the owner's review

1. The `Show more (…)` marker does nothing when pressed (VS Code turns the limit off for the editor).
2. A line too long to tokenise shows no semantic colours (VS Code colours its drawn part's semantic tokens).
3. Brackets on such a line: a partner more than 20,000 codepoints along it is not looked for (VS Code bounds
   its search by time).
4. Infoview messages, hovers and Problems rows cut a line past 10,000 codepoints with ` …`, not with the
   editor's marker.
5. Diff tabs draw each half up to 10,000 codepoints, without a marker.
