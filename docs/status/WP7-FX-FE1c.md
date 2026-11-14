# WP7-FX-FE1c status: very long lines, the zoom's part rows, jobs computed in their tasks

Branch `wt-fx-fe1c` in `../IDEIL-wt-fx-fe1c`, from main `bb83aa6b` (main merged at `562124db` and at the
end). Model: Opus. Preconditions FE4, FE5, FX2, FX7: merged (`/tmp/ideil-merged/`). Spec: the task brief (no
block in `docs/PLAN-7.md`). Records: `/tmp/ideil-qa/QA-FE1-result.json` (QA10-QAFE1-03),
`/tmp/ideil-qa/QA-FE1/ab2/`, `recheck/d03/`; `/tmp/ideil-review/RV-FE1-AB.md` (AB2, AB3). Decision file:
`docs/decisions/WP7-FX-FE1c-long-lines.md`. Scratch of this package: `/tmp/fx-fe1c-*`.

The pinned VS Code copy (`/tmp/ideil-vscode`) is not on disk (the machine restarted) and nothing may be
downloaded: VS Code's rules are taken from its source as known for the pinned line (see the decision file).

## Steps

- [x] 0. worktree (already set up: symlinks, `.lake` clones); main merged early (`562124db`)
- [x] 1. bench `LeanTests/LongLine.lean` (`IDEIL_LONG_LINE_BENCH=1 ideil-gui-test`; profile mode
  `IDEIL_LONG_LINE_PROFILE=<kind>`, `IDEIL_LONG_LINE_N`)
- [x] 2. render limit (`Text.renderLimit`, `shownPart`, `LineMap` cut with `overflowMark`), token limit
  (`Text.tokenLimit` in every lexer's `scanLine`, `MathScan`, semantic tokens), scroll clamp (`fitFrom`),
  brackets (`readFrom`), indent guides, words (`Buffer.wordWindow`), completion prefix, `Text.window` by
  bytes on ASCII lines, `Screen.putStr` and both ellipsis rules in one pass
- [x] 3. Search / References / Problems rows, infoview messages, hovers (`Text.cutLongLines`)
- [x] 4. AB3: `State.normRowSubs` (moved to `State/Layout.lean`, the scratch output added) called by the
  reducer's `resize`, the shell's `pxSync` and `prepareFrame`
- [x] 5. jobs audit (below); `EngineBridge.stateTextLater`
- [x] 6. tests: `LongLine.run` (19 checks), `LongLine.timing` (15), `JobStart.timing` (3),
  `ViewConsistency.zoomBothWays` (6), 10 fuzz extremes; selector `IDEIL_FXFE1C_ONLY=1`
- [x] 7. bug rows, decision file
- [x] 8. light gate, main merged (`4fcf05dc` FX-FE2b and FX-FE1a, `37877be9` FX-FE2c; both sides kept in
  `LeanTests/Gui.lean` and `docs/qa/BUGS.md`)

## Gate on the merged head (`37877be9` and after)

- Build: `lake build --wfail` (889 jobs) and `--wfail` `ideil-test`, `ideil-gui-test`, `ideil-fuzz`,
  `ideil-engine-test`, `ideil-product`, `ideil-gui-product` (1383 jobs): pass.
- `IDEIL_FXFE1C_ONLY=1 ideil-gui-test`: 1552 passed, 0 failed (`LongLine.run`, `ViewConsistency` with
  `zoomBothWays`, the scroll, wheel, math, find, panes, hit and frame digest modules: list in `fxFe1cOnly`).
- Timing units (`IDEIL_TEST_UNITS=LongLine.timing,JobStart.timing,FarJump.timingWithKeys`): 38 passed;
  FX-FE2c's `LargeFileChrome.run/timing`, `FindLarge.run/timing`: 24 passed (load 4.5-7).
- `ideil-test` units (`coreChecks` … `ThemeEdT.run` and the lexer, highlight, paste and abbreviation timing
  units; `PtyT` and `GitT` not run): 1023 passed.
- `ideil-fuzz`: extremes ok (the 10 long-line cases included), 25 cases replayed; targets `lexers`,
  `lean-rescan`, `math-scan`, `markdown-inline`, `edit-caches`, `diff`, `regex-bounds`, `wheel-rows` at
  seed 7, 2,000 inputs each: pass.
- pty scenarios `05_goals_pane`, `F1b_QA4-03_clip_markers` (the cut-line markers): OK.
- Static: `style-check`, `brand-check`, `purity-check`, `layer-check`, `local_headers`, `walk-check`,
  `gui-flow-check`: pass. `proofs-check`: passed on the branch before the second merge (127 theorems);
  **fails on the merged head in `proofs/IdeilProofs/Core/Buffer.lean` (`valid_backspace` 208, `valid_delete`
  222, `insertNewline_backspace` 445), which reason about `Buffer.backspace` and `Buffer.delete` as they
  were before FX-FE2c's `c9d5aa5a` changed them on main** (this package does not touch those two).

## Measurements (stub phases of a frame in Lean, compiled, under the timing lock)

Before (`/tmp/fx-fe1c-prof/bench-before.txt`, load 10-15) and after (`LongLine.timing`, load 5-10); the
median frame at 2,000 / 200,000 / 2,000,000 characters:

| Frame | Before | After |
|---|---|---|
| Down / Up with the line on screen | 1.0 / 15.0 / 147.4 ms | 0.9 / 1.3 / 1.3 ms |
| a typed character on another line | 1.2 / 15.2 / 144.6 ms | 1.0 / 1.4 / 1.4 ms |
| a horizontal wheel step | 1.1 / 19.7 / 222.2 ms | 0.9 / 1.4 / 1.4 ms |
| a live-resize step | 1.1 / 19.9 / 285.4 ms | 0.9 / 1.6 / 1.7 ms |
| a Search list frame, rows from the line | 2.0 / 112.3 / – ms | 1.3 / 1.3 / 1.2 ms (40 rows) |
| the infoview and Problems quoting the line | – / 31.2 / 308.0 ms | 1.3 / 2.8 / 5.8 ms |
| a hover quoting the line | 1.0 / 1.0 / 1.3 ms | 0.9 / 1.0 / 1.4 ms |
| a typed character on the long line | 1.5 / 46.8 / 478.5 ms | 1.5 / 5.0 / 30.5 ms |

(The "before" of the two quoting rows comes from the bench's first run with them, after the editor's
passes were bounded; the Search row at 2,000,000 characters was not measured before.)

Typing on the long line stays proportional to it: the buffer's edit splits the line as a list (about 25 ms
for 2,000,000 characters) and the scan for invisible characters reads its bytes (about 2.5 ms). A copy by
bytes would make the edit about 3-13 ms (still proportional: the walk to the column and a copy of the line);
only a different storage of the line (a piece tree, a rope, chunked lines) would make it independent of the
length. Not built (the brief).

The infoview's frame at 2,000,000 characters is the message's layout after the caret's line changed: the
line breaks of the whole message are found by a byte scan (about 2.5 ms for 2 MB), the rest is bounded.

Fuzz extremes on a 20,000,000-codepoint line, each under 1 s (largest: the frames showing its start and end
55 ms, building the states and their scans of invisible characters included).

## The jobs looked at (item 4)

What a job's task computes runs in the task only when it is written inside the action after a bind or
through `IO.lazyPure`; a pure value in the action's arguments, or a `let` before the task is made, runs on
the main thread.

| Where | Job | Found |
|---|---|---|
| `App/Jobs.lean` | `listDir`, `symbolAt`, `scanWorkspace`, `saveTheme`, `readThemeFile`, `saveThemeHome`, `searchFiles`, `countMentions`, `replaceInFiles`, `gitStatus`, `gitDiff`, `gitShow`, `gitRun`, `readFile`, `scanSorries`, `findDecl`, `createFile`, `createDir`, `renamePath`, `deletePath`, `loadBackups`, `findNode`, `findReadyPage`, `viewerNext`, `pageDecls`, `findSource`, `findOwnSource`, `blueprintCheck`, `autoBlueprint`, `codeSite`, `codeSiteCheck`, `importTheme`, `exportTheme`, `libraryScan`, `libraryFetch`, `libraryRemove`, `verifyBuild` | IO first; their pure work follows a bind: in the task |
| `App/Jobs.lean` | `leanOutline`, `lexAhead`, `outlineMerge`, `themeOwner`, `themeProbe`, `themeMap`, `themeReach`, `themeRecipe`, `themeWork`, `themeDepth` | through `IO.lazyPure` already (FX-THa and earlier): in the task |
| `App/Jobs.lean` | `setFontSize`, `readRecovery` | no task (a ready answer) |
| `App/Files.lean` | `writeCopyLater` (recovery copies) | `IO.lazyPure`: in the task |
| `App/Loop.lean` | the crash handler's text | `IO.lazyPure`: in the task |
| `EngineBridge/Poll.lean`, `Ops.lean` | the engine's update after an edit, the open, the restart, the restart after a late Lake verdict | **the document's text (`stateText`, `"\n".intercalate` of every line) made on the main thread before the op's task: 9.7 ms for 500,001 lines. Fixed: `stateTextLater`** |
| `EngineBridge/Poll.lean` | the background documents' sends, the switch to a kept engine | the text is compared on the main thread with the engine's (`m.state.text`); only when a background document changed or on a tab switch. Left (noted for FX-FE2c) |
| `EngineBridge/Kernel.lean`, `Requests.lean`, `Symbols.lean`, `Build.lean`, `Ops.lean` (`runOp`, shutdowns) | verify, kernel check, declaration status, goals, semantic tokens, requests, workspace symbols, the blueprint build | IO first: in the task |
| `UI/ThemeRecipe.lean`, `IdeilGui/Render.lean`, `Project/WorkspaceSymbols.lean` | `Task.spawn fun _ => …` | a thunk: in the task |
| `Rt/IO.lean`, `Rt/Qos.lean`, `Project/Build.lean`, `AutoBlueprint.lean`, `CodeSite.lean`, `Library.lean`, `Serve.lean`, `Setup.lean`, `Engines.lean` | pipe pumps, waits, watchdogs, the site server's loop | IO only |
| `Engine/*` (worker side) | `Worker`, `Pool`, `Supervised`, `External`, `Client`, `Embedded` | IO only; `Embedded/CodeActions.lean`'s `exact?` task takes `envBefore …` as an argument (computed by the worker's request thread, not the UI): left, noted |

The three heaviest jobs started from a frame on a 500,001-line tab, measured by `JobStart.timing` (timing
lock, load 5-13): the engine's update after an edit 9.7 ms before, 0 ms after (its text 9.3 ms, now made in
the task; the before figure measured with the old `Poll.lean` and `Ops.lean` put back, the check then
failing); the lexer's catch-up `runJob` 0.04-0.14 ms for 232 ms of lexing in the task; the recovery copy
`writeRecoveryLater` 0.05 ms for 10.8 ms of serialization in the task.

## Tests and what each would catch

- `LongLine.run`: the marker and the drawn part (a line drawn past the limit, or without its marker); End,
  the caret drawn after the marker in view (a caret drawn off the line's end, or a scroll past the limit);
  a click after the marker (a column inside the hidden part); Shift-End and copy of the whole rest (a
  selection cut at the limit); find at column 1,500,000; the bracket pair at 15,000 (a scan that stops at
  the render limit) and none past `tokenLimit`; typing at 15,000; the save round trip; the lexers' limit and
  their state; the clamp against the whole-line rule (a clamp that differs on lines drawn whole: wide
  characters, zero-width marks); the wheel's stop; the quoting rows' bounds.
- `LongLine.timing`: any per-frame pass over a shown line proportional to its length (each frame kind at
  2,000,000 characters against 8 ms and against the 2,000-character frame).
- `JobStart.timing`: a job's work done while its task is made (fails on the code before the fix: 9.7 ms).
- `ViewConsistency.zoomBothWays`: a part row left at or above the new row height by the reducer's resize,
  the shell's geometry update or a frame, for any of the five surfaces, zoom out and zoom in.
- Fuzz extremes (10 cases on a 20,000,000-codepoint line): a frame, a key, the display map, the clamp, the
  wheel, brackets, indent guides, words, the lexers, the quoting rows turning proportional to the line.

## Docs to write

- User guide (the editor): a line longer than 10,000 characters is drawn up to there and ends with
  `Show more (1.9 MB)` (the size of the rest); the caret past it is drawn after the marker; a click after
  the marker puts the caret at the line's end; the horizontal scroll stops where the marker fits; editing,
  selection, find, copy and save work on the whole line. A line of 20,000 characters or more is drawn in the
  text colour (no syntax or semantic colours). As VS Code's `editor.stopRenderingLineAfter` and
  `editor.maxTokenizationLineLength`; neither is a setting in IDEiL.
- User guide (panes): Search rows keep about 30 characters before a match and 250 after it; infoview
  messages, hovers and Problems rows cut a line past 10,000 characters with `…`; diff tabs draw each half up
  to 10,000 characters.
- Architecture (editor rendering, the display map): `LineMap` holds a line's drawn part
  (`Text.shownPart`), its length `len` and the marker's cells `markCells`; `isCut`; `toDisplay` of a column
  past the drawn part is the end of the drawn line, `toBuffer` of a cell past the text is the line's end;
  `overflowMark`, `overflowCells`.
- Architecture (core text helpers): `Text.renderLimit`, `tokenLimit`, `tooLongToLex`, `cutForView`,
  `shownPart`, `window` (by bytes on ASCII lines), `lineEndFrom`, `cutLongLines`, `overflowCount`;
  `Buffer.wordWindow`; `leadingSpaces` reads only the leading blanks.
- Architecture (lexers): every `scanLine` returns no spans and the state unchanged on a line of
  `tokenLimit` codepoints or more; `MathScan.scanLine` and `inMathAt` likewise; `SemLines.forLine` gives no
  tokens for such a line.
- Architecture (pixel scrolling, the scroll clamp): `State.fitFrom` and `fitCount`; `maxScrollCol` and
  `scrollColAllowed` read each line from its drawn end back over the room's cells; the math-preview reveal
  in `ensureVisible` finds its scroll by halving.
- Architecture (pixel scrolling, `scrollSub`'s normal form): `State.normRowSubs` and `resplit` now live in
  `Ideil/UI/State/Layout.lean`, cover the scratch output, and run in the reducer's `resize`, the shell's
  `pxSync` (when the cell height changes) and `prepareFrame`.
- Architecture (brackets): `Brackets.readFrom`; on a line too long to tokenise every bracket counts and the
  scan reads at most `tokenLimit` codepoints of it.
- Architecture (the engine bridge): the document's text for an update, an open or a restart is made in the
  op's task (`EngineBridge.stateTextLater`).
- Architecture (cells): `Screen.putStr`, `Layout.ellipsize` and `UiMetrics.ellipsize` read their text once,
  up to what they write.
- API pages: new public declarations in `Ideil.Core.Text`, `Ideil.Core.Buffer` (`wordWindow`),
  `Ideil.UI.DisplayMap` (`overflowMark`, `overflowCells`, `LineMap.isCut`, `len`, `markCells`),
  `Ideil.UI.State.Layout` (`fitCount`, `fitFrom`; `resplit` and `normRowSubs` moved here from
  `Ideil.UI.State.Frame`), `Ideil.Edit.Brackets` (`readFrom`), `Ideil.UI.Search` (`previewAfter`),
  `Ideil.UI.EngineBridge` (`stateTextLater`); the API pages were not regenerated (no declaration removed or
  renamed).
- FEATURES rows (each with its test): "A very long line is drawn up to 10,000 characters with VS Code's
  marker; caret, selection, find, brackets, typing and save work on the whole line" (`LongLine.run`); "Frames
  showing a 2,000,000-character line stay within the keystroke budget" (`LongLine.timing`); "Search rows,
  Problems rows, infoview messages and hovers quoting a very long line read only what they show"
  (`LongLine.run` `quotes`, `LongLine.timing`); "A zoom in or out keeps every part-row pane in its normal
  form" (`ViewConsistency` `zoomBothWays`); "A background job's starting frame does not do its work"
  (`JobStart.timing`). Coverage rows for `LeanTests/LongLine.lean` and `LeanTests/JobStart.lean` in
  `manual/coverage.tsv`.
- Testing chapter: the selector `IDEIL_FXFE1C_ONLY=1`; the bench `IDEIL_LONG_LINE_BENCH=1`,
  `IDEIL_LONG_LINE_PROFILE=<kind>` with `IDEIL_LONG_LINE_N`.
- No screenshot is stale (nothing a normal file shows changed).
