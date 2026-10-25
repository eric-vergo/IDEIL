# WP2-P7: engine-backed navigation UI

Status: accepted (P7)

What was built against docs/PLAN-2.md (key map) and docs/plan2/editor.md section 3 (hover
peek, completion popup, rename, outline, navigation stack, references list), and where it
differs.

## Files

- `Ideil/UI/Hover.lean`: `UIHover`, `HoverState`, `Hover.layoutLines` (signature rows, then
  the docstring, wrapped, at most 8 rows of 58 text columns, `…` on a cut), `Hover.place`
  (below the anchor row, above when that has more room, kept inside the text area; the
  completion popup uses it too).
- `Ideil/UI/Completion.lean`: `UICompletionItem`, `CompletionState`, the prefix rules,
  `Completion.filter`, `accept`, `rowTexts`.
- `Ideil/UI/RunNav.lean`: `RunNav.handle` (gotoDefinition, hover, references, completion,
  rename, outline; listed before `RunCore.handle`), answer handling, the key / mouse / tick
  hooks.
- `Ideil/UI/Nav.lean` (P7 block): `UILocation`, `UISymbol`, `UITextEdit`, `applyTextEdits`.
- `State.lean` P7 block: `NavKind`, `NavRequest`, `NavAnswer`, the `EngineUpdate` fields
  `hover definitions completions references renameEdits symbols` (each with the request id),
  the state fields, `queueNavAnswers`.
- `EngineBridge.lean` P7 block: conversions (no `Lean.*` on the UI side), `startNav`
  (single-flight per kind), step 6 of `poll`.
- Hooks: `View.drawNavPopups` (after the panes, before the cursor; not drawn while an overlay
  is open), `Update.lean` (`navPopupKey` first in the no-overlay dispatch, `navAfterKey` in
  `keyEvent`, `navTick` on `.tick`, `navMouseClose` / `navMouse` first for mouse events,
  `kickSymbols` after quick-pick keys, `pickAccepted?` and `PickAction.openAt` in
  `quickPickAccept`), `QuickPick.lean` (`openAt`, `symbolsLoading`, the symbols empty texts).

## Deviations and choices

1. **Requests travel in the state, not as commands.** editor.md has `completionWanted` and
   `Cmd.io (.rename pos name)`. Every request is instead one `State.navReq? : Option
   NavRequest` with a fresh id (the latest wins). `Hooks.poll` already receives the state, so
   the bridge starts each new id once, when the engine holds the current text (no op in
   flight, no unsent edit). No new hook and no `App.lean` change are needed. `AppJob.rename`
   stays unused.
2. **Answers are handled on the next tick.** `applyEngineUpdate` returns no commands, but a
   definition in another file needs `Cmd.openFile`. So the update only queues the answers
   (`navInbox`), and `.tick` (`navTick`) handles them with the whole reducer. The shell repaints
   after a tick only when an event or `poll` changed something. So `navTick` emits `Cmd.redraw`
   when it handled an answer, which is a full repaint at most once per answer. A cleaner fix
   for later: the shell sets `needFrame` when a tick's reducer output differs.
3. **Hover and completion are state fields, not `Overlay.popup`.** Overlays capture the keys,
   and the completion popup must let typing through. So `State.hover?` and `State.completion?`
   are drawn over the editor. Esc stack: completion, hover, then everything as before. Any key
   closes the hover (F4 asks again), and any mouse press closes both.
4. **Single-flight per kind, debounce by re-asking.** The bridge runs at most one request of
   each kind at a time, and an answer goes to `navAnswers` with its op epoch. A completion
   request waits 150 ms after the bridge first sees its id. While no answer is shown, every
   edit inside the word replaces the request (new id, new cursor), so the engine is asked once
   typing pauses, at the position the user ended on. Staleness is checked on the UI side. An
   answer counts only for the latest id (completion: the pending id). Hover also needs the same
   cursor, and completion needs the cursor still in the word that started at `prefixStart`.
   Rename edits are dropped by the bridge when an op ran or an edit is pending since the
   request (`Rename cancelled: the file changed`), because their positions describe the old
   text.
5. **Completion ranking on the client.** The filter keeps label-prefix matches first (case
   insensitive), then other fuzzy (subsequence) matches, each group in the engine's order (the
   engine already ranks, WP2-E3). The replaced range starts at the item's `replace?` start
   when that is on the cursor line, else at `prefixStart`, and always ends at the cursor (the
   engine's stop is stale once the user typed more). Auto trigger: `.` right after an
   identifier character, or the second identifier character of a component that does not start
   with a digit. Never in a comment, docstring, string or char literal (lexer spans of the
   cursor line), never in a read-only tab, never while the engine label says `external`.
   Ctrl-Space always asks.
6. **Definition targets.** The bridge maps a target in the open file to the tab's own path.
   Other targets are read-only when outside the workspace root (`Project.find?`, else the
   file's directory; both path spellings, so `/tmp` and `/private/tmp` agree). One target
   jumps (the jump is pushed on the nav stack). An in-file target moves the cursor, any other
   target is `Cmd.openFile path readOnly (some selection.start)`. Several targets open a
   filterable quick-pick list (symbols mode, items with the new `PickAction.openAt`). `path =
   ""` gives `Definition is in module M (source not found)`.
7. **Rename prompt.** `QuickPick.input` has `onAccept : String → Option Command`, but a
   `Command` has no argument. So `quickPickAccept` stores the typed text in
   `State.pickAccepted?` before it runs the command. `Command.rename` with `pickAccepted?` set
   sends the request, and without it opens the prompt pre-filled with the word under the
   cursor. The edits go through one `State.edit` (`EditKind.other`): one undo step.
8. **References** fill the References tab, show the panel and give it the focus, so Enter
   jumps right away (P4's `referenceJump`, which pushes the nav stack). Rows show the trimmed
   source line.
9. **Outline.** Ctrl-T (and `@` typed in Ctrl-P's box) asks for the symbols once per box. Until
   they arrive the box says `Loading symbols…`, and an empty answer says `No symbols`. Labels
   are indented two spaces per depth. Namespaces and sections show their kind on the right.
10. **External engine / no engine.** For a request on the external engine, the bridge answers
    with the message `Not available with the external engine` (and an empty symbols list, so
    the outline box stops loading). Automatic requests get no message. On a read-only tab the
    answer is `No engine for this file (read-only)`.
11. **GUI mouse hover** (policy for P8 to tune, in `RunNav.hoverRestMs`). A `.drag` event with
    no button counts as motion. The terminal does not report motion, so this never fires in
    the TUI. Motion records the cell and the clock. 600 ms later `navTick` asks for the hover
    there, if the cell is on an identifier character. Moving closes a mouse-opened hover, and
    any press cancels it. Ctrl-click places the cursor and asks for the definition. P8's
    decoder must send motion events as `.drag`/`.none` for the rest to work.
12. **Unit test changes.** P1's "not available yet" check used `.gotoDefinition`, which now
    works. It checks `Command.notAvailable .zoomIn` instead. P1's outline check expected
    `Outline: not available yet` and now expects `Loading symbols…` and a symbols request.
13. **Extra scenario** `45_nav_external.txt` (the brief asks for one on `IDEIL_ENGINE=external`).

## Not done / for later

- The hover box shows the docstring as written (markdown is not rendered). There is no hover
  in the infoview.
- Completion `isIncomplete` is ignored: the client filters the first answer and does not ask
  again while the popup is open.
- Rename and references are in-file only (as the engine's `renameAt` / `referencesAt`).
- Pressing F12 inside a read-only target tab (toolchain source) says there is no engine there.
