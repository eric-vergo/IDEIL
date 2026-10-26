# WP3-U2 status: right-click context menus

**Done.** A right press opens a context menu for the region under it (text / gutter, file tree
row, tab, panel row or header, infoview); Shift-F10 (both shells, palette "Show Context Menu")
opens it at the focused pane's cursor or selected row. In the text the cursor moves to the click
unless it is inside the selection (kept); identifier items appear only on an identifier outside
comments and strings; Cut / Paste / Rename / Toggle Line Comment only on writable tabs. Keys:
Up/Down/Home/End, Enter runs, Esc closes, any other key closes and acts. Mouse: left press on a
row runs it, motion selects (GUI), a press outside closes it and acts as usual. New commands
`closeOtherTabs` ("Close Other Tabs", dirty tabs kept) and `copyPath` ("File: Copy Path"). GUI:
rounded `Deco.box` around the menu (pane lines cut under it), pointing hand over it.

Files: `Ideil/UI/ContextMenu.lean` (new), `Ideil/UI/RunMenu.lean` (new), `Ideil/UI/Commands.lean`,
`Ideil/UI/KeyMap.lean` (Shift-F10), `Ideil/UI/State.lean` (`Overlay.contextMenu`),
`Ideil/UI/Run.lean` (handler), `Ideil/UI/Update.lean` (key arm, mouse hook, resize closes),
`Ideil/UI/Reduce.lean` (exhaustive arm), `Ideil/UI/View.lean` (drawing, decorations),
`IdeilGui/Loop.lean` (`shapeAt`), `LeanTests/Unit.lean` (30 checks), `LeanTests/GuiFeatures.lean`
(section 14), `tests/scenarios/51_context_menu.txt`, `tests/pty/harness_py.py` (`click` step,
`<S-F10>`), `tests/harness/keys.mjs`, `tests/scenarios/README.md`, `docs/MAC-APP.md`.
`Ideil/Term/Input.lean` is not touched (it already decodes `CSI 21;2~`).
Decision: `docs/decisions/WP3-U2-context-menus.md`.

Verified in the real app (`.lake/build/bin/ideil-gui` on a copy of `tests/fixtures/ok.lean`,
`scripts/mac-drive.sh rightclick`, `move`, `key`, `shot`): right-click on `double` → menu below
line 6 with Paste Cmd-V, Go to Definition F12, Show Hover Cmd-K Cmd-I, Find All References
Shift-F12, Rename Symbol F2, Toggle Line Comment Cmd-/, Select All Cmd-A, cursor at Ln 6, Col 6;
moving the pointer to the second row highlighted Go to Definition; right-click on a tree row →
Open / Reveal in Sidebar / Copy Path / Refresh F5 (the sidebar border line is cut under the box);
Shift-F10 with the sidebar focused → the same menu at the selected row.

Open: the selected row's square fill shows at the box's rounded corners (first/last row) in the
GUI; cosmetic.
