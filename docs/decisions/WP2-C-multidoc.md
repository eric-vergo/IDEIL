# WP2-C: multi-document, selection, clipboard, undo grouping, engine follows the tab

What was built against `docs/plan2/core.md` sections 2 and 6, and where it differs.

## As designed

- `EditorDoc {buf undo doc scrollLine scrollCol anchor diagnostics goalsText readOnly
  overwriteArmed}`, `State.docs` (never empty) / `active`, projections `cur buf undo doc
  scrollLine scrollCol anchor diagnostics goalsText overwriteArmed readOnly dirty`, setters
  `modifyDoc setBuf setDoc setScroll setScrollLine setAnchor setDiagnostics setGoalsText
  setOverwriteArmed`, `State.ofDoc`, `docCount := docs.size` (tab bar from 2 docs).
- Tabs: `openDoc` (focuses an open path), `switchTab`, `nextTab`/`prevTab` (Ctrl-PgDn/PgUp),
  Alt-1..9, `closeTab` → `Mode.confirmClose i` on a dirty tab (`Unsaved changes in X. Ctrl-W
  again closes, Esc cancels`), `closeTabNow`; closing the last tab leaves an untitled doc.
  A left click on a tab label switches to it. Ctrl-Q asks when *any* tab is dirty.
- `Cmd.saveAll | openFile path readOnly goto | docSwitched`; `App.runCmds` implements them
  (`openFile`: `Document.load`, `State.openDoc`, `goto`, `onDocSwitched`, title).
- Selection in `EditorDoc.anchor`; `Buffer.ordered/textRange/deleteRange/wordLeft/wordRight/
  wordAt/selectAll`; `State.moveSel`, `editText` (typing, Enter, Tab, paste replace the
  selection), `editDelete` (Backspace/Delete delete it), `copySel` (Ctrl-C / Ctrl-X), Ctrl-A,
  Esc clears the selection before hiding the build panel. Mouse: press places the cursor and
  starts `Drag.select`, drag extends, Shift-press extends, double click selects the word,
  triple click the line.
- `Undo.recordGrouped`/`breakGroup`/`EditKind` per section 6; line splits and joins (any
  edit that changes the line count) and selection replacements are `other`.
- `View.drawEditorRow`: `theme.selection.bg` over selected cells (a selected line break shows
  as one cell after the text), `currentLineBg` on the cursor line when not `default`;
  diagnostics keep their `std` fg (only the bg is merged).
- Engine follows the tab: `Local.path/kind/noEngine/switchWanted/switchEpoch`,
  `EngineBridge.onDocSwitched`, `switchOp` (same kind and Lake workspace root → `openDoc`, else
  `shutdown` + create + `openDoc`), `poll` drops diagnostics/goals until `opEpoch` reaches
  `switchEpoch` and does not send edits or restarts meanwhile; every `EngineUpdate` carries
  `path`, and `applyEngineUpdate` applies `diagnostics`/`goalsText` only to the tab with that
  path (labels, message, build always). Inactive tabs keep their last diagnostics.
- Read-only tabs: edits, Ctrl-S and Ctrl-V say `Read-only file: edits are disabled`; the
  bridge does no engine work and shows `engine: - (read-only)` and
  `(read-only file; no engine)` in the goals pane. The status bar adds `[read-only]`.

## Deviations

1. **`BuildEntry.file` (in `Ideil/UI/BuildPanel.lean`, not an owned file).** core.md proposed
   `inOpenFile` → `openDoc? : Option Nat`, but a tab index goes stale when tabs close. Instead a
   defaulted field `file : String := ""`: the bridge stores the open tab's exact `doc.path`
   when the entry's file is open (any tab), else the absolute path. `inOpenFile` stays (it is
   the active tab). `jumpToBuildEntry`: an open tab is switched to; another file is opened
   with `Cmd.openFile file false (some pos)`; `file = ""` keeps the old behaviour.
2. **`tests/pty/test_project.py` `test_build_error_in_other_file`** expected
   `(not the open file)` and the cursor staying put; with the cross-file jump it now waits for
   `Bad.lean  [2/2]  Ln 6, Col 9` and the tab bar. (core.md asks for the `openFile`.)
3. **Undo grouping changes three pty expectations** that assumed one undo step per character:
   `tests/scenarios/02_undo_redo.txt`, `tests/scenarios/QA1-16_redo_cursor_position.txt` and
   `tests/pty/test_editor.py` `test_undo_redo` (not an owned file). Their new steps check the
   grouped behaviour (and test_editor's still has two steps, via a movement between edits).
   The unit tests `undo`, `redo`, `redo cursor after edit` pass unchanged.
4. **`Shared.engineTag`** (a separate ref with `(EngineKind × Option root)`) instead of widening
   `Shared.engine` to a triple: every reader of `Shared.engine` stays as it was.
5. **`kindFor cfg path`** returns `(EngineKind × String)` (kind and guard message);
   `guardEngine` takes the path as a `FilePath`. `Config.kind` is the kind asked for, so
   the second tab of `ideil a.lean b.lean` gets its own guard decision.
6. **Title:** `update` appends `Cmd.setTitle s.title` whenever the title (`IDEIL - name*`,
   the active tab's file name and dirty mark) changes, so typing the first character retitles
   the window too; `openFile` sets it directly. The GUI's initial title uses the same text
   (file name, not the display path). The GUI stub test filters `title` lines before checking
   the frame's `begin`/`end`.
7. **Modifier keys** are handled in `State.modKey` before the old `updateKey` path; anything it
   does not bind still drops its modifiers. Alt-1..9 switch tabs only when 2+ tabs are open
   (with one document Alt+digit is still Esc then the digit, WP2-A rule). Ctrl-PgUp/PgDn work
   from any focused pane; selection keys only in the editor.
8. **Ctrl-C/Ctrl-X with no selection** say `Nothing selected` (no VS Code whole-line copy).
9. **Status bar:** `  [2/3]` follows the file name and dirty mark (`b.lean*  [2/2]  Ln 1, Col 2`),
   only with 2+ tabs; one document's text is unchanged.
10. **Several paths, one unreadable:** a single unreadable path still runs with no engine
    (QA2-02); among several, the unreadable tab gets no engine (`engine: - (unreadable)`).
11. **`Cmd.saveAll`** is implemented in the shell but has no key yet (P1's key map binds it).
    It skips files changed on disk (the message lists them) instead of arming an overwrite.
12. **Not done:** `tests/harness/keys.mjs` (the Playwright key table) is not synced with the
    new harness keys (`<S-Right>` …, `<C-PgUp>`, `<A-1>`); the help box does not list the new
    keys (P1 turns it into a palette entry).

## Costs

- Each switch re-elaborates the new tab from scratch (`openDoc` is a fresh run): a big file
  takes its full check time again. One engine instance is the point (memory, process-global
  search path).
- Selection colour in 16-colour terminals is the quantised `rgb 0x26 0x4F 0x78`.
