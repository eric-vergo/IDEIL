# IDEIL feature coverage matrix

One row per registered feature (palette command, menu entry, key binding), per mouse target and
per setting, against the test layers. Kept complete by `scripts/feature-coverage.sh` (a stage of
`scripts/qa.sh`): it dumps the registry from the code (`lake exe ideil-features`,
`LeanTests/FeatureDump.lean`: `Command.all`, `IdeilGui.Menu.flatWithMenu` + the terminal-only rows
of `MenuTree`, `KeyMap.table` + `KeyMap.chords`, `UIConfig.toLines`; the `IDEIL_*` variables are
grepped from `Ideil/`, `IdeilGui/`, `c/`, `Main.lean`, `EngineMain.lean`) and fails when a
registered feature has no row, a row names a feature that no longer exists, or a row names a test
that does not exist. WP5-T1 (`docs/status/WP5-T1.md`, `docs/decisions/WP5-T1-matrix.md`).

## Layers and how to cite a test

| Column | What runs it | Cite as |
|---|---|---|
| unit | `lake exe ideil-test` (`LeanTests/Unit.lean`), `ideil-engine-test` (`LeanTests/Engine.lean`), `tests/engine/run.sh` | `` `Unit: <check name prefix>` ``, `` `Engine: <prefix>` ``, `` `engine: <text in run.sh>` `` |
| stub | `lake exe ideil-gui-test` (`LeanTests/Gui.lean` and the files it runs; the stub backend and the reducer) | `` `<File>: <check name prefix>` `` (file under `LeanTests/`, without `.lean`) |
| pty | `python3 -m unittest discover -s tests/pty` (scenarios in `tests/scenarios/`, Python tests) | `` `<scenario name>` `` or `` `test_x.py::Class.test_name` `` |
| gui script | `scripts/gui-smoke.sh`, `scripts/gui-regress.sh` (scripted real raylib app, `tests/gui/`) | `` `<script name>` `` (`tests/gui/<name>.txt` / `.sh`, or `scripts/<name>.sh`) |
| real QA | by hand / real input (`scripts/mac-*.sh`, the QA passes) | free text; `` `scripts/…` `` / `` `docs/…` `` paths are checked |

A check name prefix is the start of the string literal the check is named by (up to any
interpolation). A cell lists refs separated by `; `, or says `none` (no test), `n.a. (why)` (the
layer cannot exercise it, e.g. a GUI-only command in the terminal) or `pending (who)` (a round-5
package will change it; T1 part 2 fills it). A row is **covered** when one of the first four
columns has a ref.

Rows assert what the test checks: a stub ref for a command means a check exercises that command's
behaviour (not that its name appears); the menu rows' first stub ref is the registry-wide check
that every menu id runs its command (`T1Coverage`), so a menu row is covered by the wiring check,
and the command row says whether the behaviour is tested.

## Commands

| Command | Title | unit | stub | pty | gui script | real QA |
|---|---|---|---|---|---|---|
| `save` | File: Save | `Unit: save cmd` | `F5Fixes: Save of an untitled tab asks for a path (QA6-507)`; `F3Round4: F3 QA7-304 Save of an untitled tab` | `01_open_type_save`; `F1b_QA5-07_undo_to_saved_clean` | none | `scripts/mac-menu-check.sh` (File > Save writes the file) |
| `quit` | Quit | `Unit: confirm prompt` | `F1Fixes: TUI: Ctrl-Q prompts, Ctrl-Q again quits (unchanged)`; `W2Session: W2 sessionKick: quit saves at once, before .quit` | `07_dirty_quit`; `01_open_type_save` | `dialogs_mouse` | `scripts/mac-menu-check.sh` (IDEIL > Quit IDEIL) |
| `undo` | Undo | `Unit: undo`; `Unit: typing is one undo step` | `F5Fixes: undo with the Search tab open searches again (QA6-515)` | `02_undo_redo`; `13_undo_grouping` | none | none |
| `redo` | Redo | `Unit: redo`; `Unit: QA5-07 undo to saved is clean, redo dirty` | none | `02_undo_redo`; `QA1-16_redo_cursor_position` | none | none |
| `redraw` | Redraw Screen | none | none | `08_resize`; `QA1-11_hscroll_reset_on_grow`; `test_editor.py::test_resize_and_redraw` | none | none |
| `restartEngine` | Lean: Restart Engine | `Unit: ctrl-r` | `T1Coverage: T1 engine: Lean: Restart Engine asks the shell to restart, says so`; `M3Menus: M3 script: ≡ → Lean → Restart Engine restarts`; `M2Mouse: M2 status: the engine item restarts the engine` | `test_engine_ui.py::test_ctrl_r_restart` | `menus_mouse` | none |
| `build` | Lean: Build Project (lake build) | `Unit: F7 builds` | `M2Mouse: M2 script: [⟳] builds again` | `test_project.py::test_build_streams_and_jumps` | `targets_mouse` | none |
| `cut` | Cut | `Unit: ctrl-a ctrl-x` | none | `11_selection_clipboard` | none | none |
| `copy` | Copy | `Unit: ctrl-c copies`; `Unit: U2 Enter on Copy copies` | none | `11_selection_clipboard` | none | none |
| `paste` | Paste | `Unit: ctrl-v requests paste`; `Unit: paste replaces selection` | `F3Fixes: QA6-304: menu Paste with the box open`; `F1Fixes: terminal Paste: asks for the clipboard, the text goes to the shell (QA6-107)` | `11_selection_clipboard`; `06_paste` | none | none |
| `selectAll` | Select All | `Unit: U2 left press on a row runs it (Select All)`; `Unit: ctrl-a ctrl-x` | none | `11_selection_clipboard` | none | none |
| `find` | Find | `Unit: find opens and searches`; `Unit: find esc keeps the place after Enter` | `M1Dialogs: M1 find: four buttons on the find row, drawn` | `31_find_bar`; `F1b_QA5-13_find_count_once` | `dialogs_mouse` | none |
| `findReplace` | Replace | `Unit: replace row` | `M1Dialogs: M1 find: replace row has [Replace] [All]` | `32_replace_all` | none | none |
| `findNext` | Find Next | `Unit: find next wraps`; `Unit: find F3 / Shift-F3` | none | `T1_editing_commands` | none | none |
| `findPrev` | Find Previous | `Unit: find prev wraps`; `Unit: find F3 / Shift-F3` | none | `T1_editing_commands` | none | none |
| `replaceOne` | Replace One | `Unit: replace one` | `M1Dialogs: M1 find: [Replace] one, [All] every match` | none | none | none |
| `replaceAll` | Replace All | `Unit: replace all`; `Unit: replace all is one undo step`; `Unit: E3: Alt-Enter with the replace row open is Replace All` | `M1Dialogs: M1 find: [Replace] one, [All] every match` | `32_replace_all` | none | none |
| `gotoLine` | Go to Line… | `Unit: go to line previews`; `Unit: go to line enter` | `F3Round4: F3 QA7-304 Go to Line…: a click on` | `21_goto_line` | none | none |
| `palette` | Show All Commands | `Unit: palette filter` | `P1PickMouse: P1 press: a row runs its command`; `W3Mru: W3 palette accept: the key goes first, the save job is sent` | `20_palette`; `04_help_overlay` | `quickpick_mouse`; `palette_mru_mouse`; `qa_smoke` | none |
| `quickOpen` | Go to File… | `Unit: quick open fuzzy + Enter`; `Unit: quick open scans` | `U9Bounds: U9 bar: the quick pick's > query on row 0, cursor in the bar` | `39_quick_open` | `f4_theme` | none |
| `outline` | Go to Symbol in File… | `Unit: outline jumps`; `Unit: outline lists symbols indented` | `O1Outline: O1 state: Ctrl-T lists the syntactic outline at once` | `44_outline`; `95_outline_external` | none | none |
| `help` | Help: Key Reference | `Unit: key reference generated` | `M1Dialogs: M1 help: F1 is the palette`; `M2Mouse: M2 status: F1 help opens the key reference` | `04_help_overlay` | `dialogs_mouse` | none |
| `toggleComment` | Toggle Line Comment | `Unit: comment cursor line`; `Unit: uncomment cursor line`; `Unit: comment is one undo step` | none | `24_comment_toggle` | `dialogs_mouse` | none |
| `duplicateLine` | Duplicate Line | `Unit: duplicate line` | none | `26_line_ops_home` | none | none |
| `moveLineUp` | Move Line Up | `Unit: move line down/up`; `Unit: move first line up is a no-op` | none | `26_line_ops_home` | none | none |
| `moveLineDown` | Move Line Down | `Unit: move line down/up`; `Unit: move block is one undo step` | none | `26_line_ops_home` | none | none |
| `wordLeft` | Cursor Word Left | `Unit: word left`; `Unit: word left over α'` | none | `25_word_motions` | none | none |
| `wordRight` | Cursor Word Right | `Unit: word right` | none | `25_word_motions` | none | none |
| `deleteWordLeft` | Delete Word Left | `Unit: alt-backspace deletes a word`; `Unit: delete word left unicode` | none | `25_word_motions` | none | none |
| `deleteWordRight` | Delete Word Right | `Unit: delete word right unicode` | none | `25_word_motions` | none | none |
| `nextDiag` | Next Problem | `Unit: F8 order`; `Unit: Ctrl-E is F8` | none | `34_diag_next_prev`; `test_project.py::test_build_streams_and_jumps` | none | none |
| `prevDiag` | Previous Problem | `Unit: Shift-F8 order` | none | `34_diag_next_prev` | none | none |
| `problems` | View: Problems | `Unit: F10 again hides`; `Unit: problems jump in file` | `F3Round4: F3 QA7-307 40×13 GUI: the panel shows` | `33_problems_panel`; `73_chrome_tui` | `targets_mouse`; `chrome` | none |
| `toggleSidebar` | View: Toggle Sidebar | `Unit: hidden at 80 columns` | `U3Menus: pollMenu: Toggle Sidebar from the menu (unknown ids ignored)`; `FRound4: F QA7-401 GUI ≡ ▸ View ▸ Toggle Sidebar runs (the sidebar hides)` | `37_sidebar_tree`; `38_sidebar_80x24_hidden`; `94_tui_menus` | `qa6_a12_ctrl_b`; `qa_smoke` | `scripts/mac-menu-check.sh` (View > Toggle Sidebar through the real menu bar); VERIFY V 12b |
| `focusNext` | Focus Next Pane | `Unit: F6 focus, Down, Enter opens` | `C4Split: F6 visits both groups: G2 → infoview → G1 → G2 (C4)` | `10_focus_cycle` | none | none |
| `toggleInfoview` | Lean: Toggle Infoview | `Unit: auto-show does not come back` | `F4Fixes: QA6-408: a user toggle is saved`; `W1Welcome: W1 the infoview is hidden on the Welcome tab` | `05_goals_pane`; `35_infoview_sections` | `chrome`; `goal_hover`; `infoview_click` | none |
| `pinInfoview` | Infoview: Pin/Unpin | `Unit: pin freezes pos`; `Unit: unpin` | `T1Coverage: T1 keys: Ctrl-K Ctrl-P through the reducer pins the infoview, again unpins` | `36_infoview_pin_scroll` | none | none |
| `gotoDefinition` | Go to Definition | `Unit: F12 asks for the definition`; `Unit: definition jumps in the file` | `M1Dialogs: M1 hover: click on Go to Definition asks for it at the anchor` | `40_goto_definition` | none | none |
| `back` | Go Back | `Unit: back`; `Unit: U11 Go Back after the jump` | `F4Fixes: QA6-418: ◀ after two file switches returns to the previous file` | `40_goto_definition` | none | none |
| `forward` | Go Forward | none | `F4Fixes: QA6-418: ▶ goes forward` | `40_goto_definition` | none | none |
| `hover` | Show Hover | `Unit: hover shown`; `Unit: E3: an unanswered request keeps the slot` | none | `41_hover_peek` | `goal_hover` | none |
| `references` | Find All References | `Unit: references fill the panel` | none | `42_references_rename` | none | none |
| `rename` | Rename Symbol | `Unit: F2 opens the rename box pre-filled`; `Unit: rename applied` | `FRound4: F QA7-407 script: Rename Symbol asks for` | `42_references_rename` | `input_picks_mouse` | none |
| `completion` | Trigger Completion | `Unit: answer opens the popup` | none | `43_completion_popup` | none | none |
| `newFile` | File: New File | none | `F5Fixes: New File: untitled-1.lean, modified, active (QA6-507)`; `F5Fixes: New File twice: untitled-2.lean (QA6-507)` | `77_new_file` | none | none |
| `closeTab` | Close Tab | `Unit: close dirty asks`; `Unit: second ctrl-w closes` | `F3Round4: F3 QA7-305 the Close Tab dialog` | `12_tabs` | `dialogs_mouse` | none |
| `nextTab` | Next Tab | none | none | `T1_editing_commands`; `12_tabs` | none | none |
| `prevTab` | Previous Tab | none | none | `T1_editing_commands`; `12_tabs` | none | none |
| `revealInSidebar` | Reveal in Sidebar | `Unit: dirLoaded applied, reveal selects active` | `M2Mouse: M2 script: Reveal in Sidebar selects the tree row` | none | none | none |
| `refreshTree` | Sidebar: Refresh | `Unit: F5 relists` | `F5Fixes: disk: audit and F5 re-read the tabs first (QA6-502)` | `76_reload_on_disk`; `68_git_marks` | none | none |
| `zoomIn` | View: Zoom In | none | `U3Menus: pollMenu: View > Zoom In reloads the font`; `GuiFeatures: demo: zoom in and out reload the font` | n.a. (GUI only) | `f4_theme` | none |
| `zoomOut` | View: Zoom Out | none | `T1Coverage: T1 GUI zoom: View > Zoom Out makes the font smaller and reloads it`; `T1Coverage: T1 GUI zoom: Zoom Out stops at the smallest size`; `GuiFeatures: demo: zoom in and out reload the font` | n.a. (GUI only) | none | none |
| `zoomReset` | View: Reset Zoom | none | `T1Coverage: T1 GUI zoom: View > Reset Zoom returns to the default size` | n.a. (GUI only) | none | none |
| `toggleAbbrev` | Toggle Unicode Abbreviations | `Unit: toggleAbbrev off: literal` | none | `T1_editing_commands` | none | none |
| `saveAll` | File: Save All | none | `C4Split: Save All writes both groups' tabs (C4)` | none | none | none |
| `focusPrev` | Focus Previous Pane | none | `T1Coverage: T1 focus: Shift-F6 undoes F6` | `T1_config_panes` | none | none |
| `sidebarNarrower` | Sidebar: Narrower | none | `T1Coverage: T1 widths: Ctrl-Shift-Right / Left widen and narrow the sidebar by 2` | `T1_config_panes` | none | none |
| `sidebarWider` | Sidebar: Wider | none | `T1Coverage: T1 widths: Ctrl-Shift-Right / Left widen and narrow the sidebar by 2` | `T1_config_panes` | none | none |
| `restoreRecovery` | File: Restore from Recovery Copy | `Unit: recovery command emits the job`; `Unit: recovery restore` | none | `F1b_restore_recovery` | none | none |
| `contextMenu` | Show Context Menu | `Unit: U2 Shift-F10 is bound` | none | `51_context_menu` | none | none |
| `closeOtherTabs` | Close Other Tabs | `Unit: U2 Close Other Tabs keeps a dirty tab` | none | `T1_editing_commands` | none | none |
| `copyPath` | File: Copy Path | `Unit: U2 Copy Path` | `M2Mouse: M2 status: Copy Path from the file menu` | `93_mouse_targets` | none | none |
| `colorTheme` | Preferences: Color Theme… | `Unit: color theme pick`; `Unit: color theme pick custom` | `P1PickMouse: P1 script: the Color Theme pick, Light+ under its cell` | none | `quickpick_mouse` | none |
| `saveTheme` | Preferences: Save Theme | `Unit: saveTheme job`; `Unit: U10b: saveTheme on the tab saves` | none | none | none | none |
| `resetThemeDark` | Preferences: Dark 2026 Theme (Reset) | `Unit: resetThemeDark`; `Unit: 16-colour start is dark16` | `F5Fixes: theme lightness for the title bar (QA6-112)`; `V2Theme: V2: Dark+ / Dark Modern / Light 2026 / reset commands`; `V2Theme: V2: start themes: GUI Dark 2026` | `QA3_truecolor_env` | `quickpick_mouse` | none |
| `themeLight` | Preferences: Light Theme | `Unit: themeLight applies + full repaint` | `GuiFeatures: theme: light in the GUI, full repaint (U10a)` | `62_theme_light` | `quickpick_mouse` | none |
| `themeDark16` | Preferences: Dark 16-Colour Theme | none | `T1Coverage: T1 theme: Preferences: Dark 16-Colour Theme applies the preset and repaints` | none | none | none |
| `themeDarkPlus` | Preferences: Dark+ Theme | `Unit: themeDarkPlus` | `V2Theme: V2: Dark+ / Dark Modern / Light 2026 / reset commands`; `GuiFeatures: theme: GUI draw log identical to Theme.gui's (U10a)` | none | none | none |
| `themeDarkModern` | Preferences: Dark Modern Theme | none | `V2Theme: V2: Dark+ / Dark Modern / Light 2026 / reset commands`; `V2Theme: V2: Dark Modern / Light 2026 spot values` | none | none | none |
| `themeLight2026` | Preferences: Light 2026 Theme | none | `V2Theme: V2: Dark+ / Dark Modern / Light 2026 / reset commands`; `V2Theme: V2: Dark Modern / Light 2026 spot values` | none | none | none |
| `themeCustom` | Preferences: Custom Theme (theme.conf) | `Unit: themeCustom without file` | none | none | none | none |
| `toggleTerminal` | View: Toggle Terminal | `Unit: T3: toggle shows the terminal tab, focused`; `Unit: T3: toggle again hides, focus back to the editor` | none | `61_terminal_echo`; `63_terminal_focus_keys` | none | none |
| `killTerminal` | Terminal: Kill Shell | `Unit: T3: Kill Shell` | none | `T1_terminal_kill_new` | none | none |
| `infoviewWider` | Infoview: Wider | none | `T1Coverage: T1 widths: Ctrl-Alt-Left / Right widen and narrow the infoview by 2`; `T1Coverage: T1 widths: the infoview keys refuse while it is hidden`; `F1Fixes: infoview wider / narrower by 2 (QA6-110)`; `F4Fixes: QA6-404: Ctrl-Alt-Left keeps the tree` | none | none | none |
| `infoviewNarrower` | Infoview: Narrower | none | `T1Coverage: T1 widths: Ctrl-Alt-Left / Right widen and narrow the infoview by 2`; `F1Fixes: infoview wider / narrower by 2 (QA6-110)` | none | none | none |
| `toggleErrorLens` | View: Toggle Error Lens | `Unit: U4: toggle flips the lens and redraws`; `Unit: U4: toggle back on` | none | none | none | none |
| `findInFiles` | Search: Find in Files… | `Unit: U5: Alt-Shift-F opens the query box`; `Unit: U5: Enter emits the search job, Search tab` | `F3Round4: F3 QA7-304 Find in Files… shows` | `66_find_in_files` | `input_picks_mouse` | none |
| `replaceInFiles` | Search: Replace in Files… | `Unit: U5: GUI Ctrl-Shift-H` | `F4Fixes: QA-4 note: Replace in Files box title`; `M1Dialogs: M1 replace: Enter replaces (buffers edited, disk job)` | `66_find_in_files` | none | none |
| `gitCommit` | Git: Commit… | `Unit: U6: commit asks for the message`; `Unit: U6: commit adds the active file only (QA6-508)` | `F3Round4: F3 QA7-304 Git: Commit…` | none | none | none |
| `gitStash` | Git: Stash | `Unit: U6: git missing -> disabled, no message` | none | `T1_git_stash_refresh` | none | none |
| `gitRefresh` | Git: Refresh | `Unit: U6: status on a temp repo`; `Unit: U6: refresh while off says why` | none | `T1_git_stash_refresh`; `68_git_marks` | `menus_mouse` | none |
| `gitDiffHead` | Git: Diff with HEAD | `Unit: U7: gitDiffHead asks for HEAD`; `Unit: U7: not in git` | none | `69_diff_view` | none | none |
| `compareWith` | Compare: Active File with… | `Unit: U7: compareWith opens quick open`; `Unit: U7: compare reads the picked file, then diffs` | none | `69_diff_view` | none | none |
| `comparatorAudit` | Comparator: Audit Challenge vs Solution | `Unit: U7: audit asks the active Solution first` | `F3Fixes: QA6-301: the audit waits while the Challenge elaborates` | `70_comparator_audit` | none | none |
| `openThemeEditor` | Preferences: Color Theme Editor | `Unit: U10b: theme tab opened`; `Unit: U10b: open again switches` | `GuiFeatures: theme editor: picker open (U10b)` | `72_theme_editor` | `theme_mouse` | none |
| `resetTheme` | Preferences: Reset Theme | `Unit: U10b: Reset restores Dark+` | none | none | `theme_mouse` | none |
| `quickFix` | Quick Fix… | `Unit: E3: Alt-Enter without an answer asks` | `F3Round4: F3 QA7-309 with an engine the request goes out as before` | `71_code_actions` | none | none |
| `revertFile` | File: Revert File | none | none | `T1_editing_commands`; `76_reload_on_disk` | none | none |
| `openFolder` | File: Open Folder… | none | `W1Welcome: W1 a press on a folder row descends into it`; `W1Welcome: W1 stub: Open Folder… asks the native dialog (pick folder <dir>), its answer is the root` | `80_welcome_tui` | none | none |
| `openFileDialog` | File: Open File… | none | none | `test_f1r4.py::test_qa7_113_open_file_no_folder` | none | none |
| `openRecent` | File: Open Recent… | none | `W1Welcome: W1 Open Recent lists projects then files, each with ×`; `W1Welcome: W1 a project row in Open Recent opens it` | `80_welcome_tui` | none | none |
| `showWelcome` | View: Welcome | none | `W1Welcome: W1 script: Open Folder… on the reopened Welcome tab asks for the dialog`; `W1Welcome: W1 Welcome draws the product line` | `80_welcome_tui` | `welcome_mouse` | none |
| `closeWorkspace` | File: Close Folder | none | `W1Welcome: W1 Close Folder: no root, the Welcome tab opens, the tabs stay`; `W2Session: W2 closeWorkspace saves the session first` | none | `welcome_mouse` | none |
| `acceptPathPick` | Open Path | none | `W1Welcome: W1 Enter on a typed path with no row opens it (acceptPathPick)`; `W1Welcome: W1 acceptPathPick is hidden from the palette` | `80_welcome_tui` | none | none |
| `imageFit` | Image: Fit to Window | none | `C3Image: commands: Image: Actual Size / Fit to Window (C3)`; `C3Image: mouse: [1:1] then [+] then [Fit] (C3)` | `81_image_tab` | `image_mouse` | none |
| `imageActual` | Image: Actual Size | none | `C3Image: commands: Image: Actual Size / Fit to Window (C3)`; `C3Image: mouse: [1:1] then [+] then [Fit] (C3)` | `81_image_tab` | `image_mouse` | none |
| `changeLanguage` | Change Language Mode | none | `C1Lang: C1 Change Language Mode: every language, Markdown current and selected`; `C1Lang: C1 setLanguage TOML: lang, docSwitched, cache rescanned` | `79_language_modes` | `lang_mouse` | none |
| `clearCommandMru` | Palette: Clear Recently Used | none | `W3Mru: W3 Clear Recently Used: list empty, not recorded, palette reopened, saved` | `82_palette_mru` | `palette_mru_mouse` | none |
| `mdPreview` | Markdown: Open Preview | none | `C2Markdown: open: tab Preview: a.md, read-only, active (C2)`; `C2Markdown: mdPreview on a .lean tab → message (C2)` | `83_markdown_preview` | `markdown_mouse` | none |
| `mdPreviewSide` | Markdown: Open Preview to the Side | none | `C2Markdown: mdPreviewSide opens the preview in the other group (C2, C4)` | `83_markdown_preview` | none | none |
| `splitEditor` | View: Split Editor Right | none | `C4Split: script: the split at 140 × 36 (border at col 84, tab bars on row 1) (C4)`; `F3Round4: F3 QA7-308 a Lean tab with a worker: allowed` | `85_split_editor` | `split_mouse` | none |
| `joinEditors` | View: Join Editors | none | `C4Split: joinEditors: the other group's tabs after the focused group's (C4)`; `C4Split: joinEditors without a split: message (C4)` | `85_split_editor` | none | none |
| `focusGroup1` | View: Focus First Editor Group | none | `C4Split: Ctrl-K 1 (TUI) and Ctrl-1 (GUI) focus the first group (C4)` | `85_split_editor` | none | none |
| `focusGroup2` | View: Focus Second Editor Group | none | `C4Split: keys: Ctrl-\\ splits, Ctrl-K 1/2/J/O, GUI Ctrl-1/2 (C4)` | `85_split_editor` | none | none |
| `focusOtherGroup` | View: Focus Other Editor Group | none | `T1Coverage: T1 split: Focus Other Editor Group toggles between the two groups`; `C4Split: keys: Ctrl-\\ splits, Ctrl-K 1/2/J/O, GUI Ctrl-1/2 (C4)` | none | none | none |
| `moveTabToOther` | View: Move Tab to Other Group | none | `T1Coverage: T1 split: Move Tab to Other Group puts B alone in the right group, focused`; `C4Split: moveTabToOther: x replaces the blank tab, focus follows (C4)` | none | none | none |
| `openToSide` | View: Open to the Side | none | `T1Coverage: T1 split: Open to the Side shows the active tab in the other group, focused there`; `C4Split: tab menu: Open to the Side, Move to Other Group (C4)`; `C4Split: script: Open to the Side moves b.lean to the right group (C4)` | none | `split_mouse` | none |
| `restoreSession` | View: Reopen Session Tabs | none | `W2Session: W2 Reopen Session Tabs: the closed tabs come back, the active stays`; `W2Session: W2 Reopen Session Tabs: none saved says so` | none | `session_mouse_2` | none |
| `openUrlInWebView` | View: Open URL in Web View… | none | `B3Web: B3 stub: Open URL in Web View → web open https://example.org/`; `B3Web: B3 prompt: prefilled from IDEIL_WEB_TEST_URL, one row` | n.a. (GUI only) | `web_view_mouse` | none |
| `closeWebView` | View: Close Web View | none | `B3Web: B3 stub: Close Web View → web close`; `B3Web: B3 Close Web View with none open: no job` | n.a. (GUI only) | `web_view_mouse` | none |
| `blueprintBuild` | Blueprint: Build | none | `B1Blueprint: B1 Blueprint: Build → Cmd.blueprint .build, the Build tab shown, building` | `test_b1.py::test_build_cancel_serve_open_stop` | `blueprint_build_mouse` | none |
| `blueprintServe` | Blueprint: Build and Serve | none | `B1Blueprint: B1 Blueprint: Build and Serve → .serve, serving`; `B1Blueprint: B1 stub: Blueprint ▸ Build and Serve → onBlueprint .serve` | `test_b1.py::test_build_cancel_serve_open_stop` | `blueprint_build_mouse` | none |
| `blueprintStop` | Blueprint: Stop Server | none | `B1Blueprint: B1 Stop Server while serving → .stop`; `B1Blueprint: B1 Stop Server with none: message, no Cmd` | `test_b1.py::test_build_cancel_serve_open_stop` | `blueprint_build_mouse` | none |
| `blueprintOpen` | Blueprint: Open | none | `B1Blueprint: B1 Blueprint: Open with no site builds first (pendingOpen.tab)`; `B5Sorries: B5 Blueprint: Open afterwards still opens the reader (and keeps the queue's rows)` | `test_b1.py::test_build_cancel_serve_open_stop`; `88_blueprint_reader` | `blueprint_reader_mouse` | none |
| `blueprintOpenWeb` | Blueprint: Open in Web View | none | `B1Blueprint: B1 Open in Web View while served: webOpen at once`; `B1Blueprint: B1 Open in Web View with no server: serve, pendingOpen.web` | n.a. (GUI only) | `blueprint_build_mouse` | none |
| `blueprintOpenBrowser` | Blueprint: Open in Browser | none | `B1Blueprint: B1 Open in Browser while served: Cmd.openUrl`; `B1Blueprint: B1 Open in Browser with no server: serve, pendingOpen.browser` | `test_b1.py::test_build_cancel_serve_open_stop` | `blueprint_build_mouse` | none |
| `buildCancel` | Build: Cancel | none | `B1Blueprint: B1 Build: Cancel while running → .cancelBuild`; `B1Blueprint: B1 a click on [Cancel] → .cancelBuild` | `test_b1.py::test_build_cancel_serve_open_stop` | `blueprint_build_mouse` | none |
| `openDocs` | Go: Open Documentation | none | `B4Docs: B4 openDocs: a docs request at the cursor`; `B4Docs: B4 answer (GUI): webOpen of the module page with the anchor, titled Documentation` | none | `open_docs_mouse` | none |
| `scratchpad` | Lean: Scratchpad | none | `B6Scratch: B6 Lean: Scratchpad shows the panel's Scratchpad tab with the focus; no load job while the history file is off` | `test_b6.py::test_eval_check_history_clear_esc` | `scratchpad_mouse` | none |
| `scratchRun` | Scratchpad: Run | none | `B6Scratch: B6 [Run] click runs the input`; `B6Scratch: B6 Enter: a NavKind.scratch request with the input, the › row, pending; no save job (file off)` | `test_b6.py::test_eval_check_history_clear_esc` | `scratchpad_mouse` | none |
| `scratchClear` | Scratchpad: Clear | none | `T1Coverage: T1 scratchpad: Clear empties the output, keeps the history, shows the panel`; `B6Scratch: B6 [Clear] click clears the rows`; `B6Scratch: B6 Ctrl-L clears the rows (not the input or the history)` | `test_b6.py::test_eval_check_history_clear_esc` | `scratchpad_mouse` | none |
| `scratchHistory` | Scratchpad: History… | none | `B6Scratch: B6 [History] opens the pick, newest first, titled`; `B6Scratch: B6 a history row fills the input and keeps the focus in the panel` | none | `scratchpad_mouse` | none |
| `findToggleCase` | Find: Toggle Match Case | none | `M1Dialogs: M1 find: [Aa] smart → on (2 hits) → off (3) → smart`; `M1Dialogs: M1 find: Alt-C toggles too; the palette command` | `92_dialogs_mouse` | `dialogs_mouse` | none |
| `treeNewFile` | Explorer: New File… | none | `M2Mouse: M2 tree: Explorer: New File… (the command) prompts in the selected row's folder`; `M2Mouse: M2 tree: a created file is opened` | `T1_tree_ops_disk`; `93_mouse_targets` | `targets_mouse` | none |
| `treeNewFolder` | Explorer: New Folder… | none | `M2Mouse: M2 tree: New Folder… opens the name prompt with the default name selected and the [Create] row`; `M2Mouse: M2 tree: a press on [Create] creates with the default name` | `T1_tree_ops_disk` | `targets_mouse` | none |
| `treeRename` | Explorer: Rename… | none | `M2Mouse: M2 tree: Rename… prompts with the current name (selected) and [Rename]`; `M2Mouse: M2 tree: the open tab follows the rename (path and name); the root is listed again` | `T1_tree_ops_disk` | none | none |
| `treeDelete` | Explorer: Delete… | none | `M2Mouse: M2 tree: Explorer: Delete… (the command) asks about the selected row`; `M2Mouse: M2 tree: the deleted file's tab closes; the root is listed again` | `T1_tree_ops_disk`; `93_mouse_targets` | `targets_mouse` | none |
| `treeOpAccept` | Explorer: Accept Name | none | `M2Mouse: M2 tree: Enter renames`; `M2Mouse: M2 tree: a typed name replaces the default; Enter creates the folder` | `T1_tree_ops_disk` | none | none |
| `newTerminal` | Terminal: New Shell | none | `M3Menus: M3 script: Terminal ▸ New Shell shows the terminal tab and spawns`; `M2Mouse: M2 panel: [+] on the Terminal tab starts a fresh shell (new id, the old one killed)` | `T1_terminal_kill_new` | `menus_mouse`; `targets_mouse` | none |
| `searchAgain` | Search: Run Last Search Again | none | `M2Mouse: M2 panel: Search: Run Last Search Again repeats the query`; `M2Mouse: M2 panel: Search again with no query says so` | none | none | none |
| `blueprintWorkQueue` | Blueprint: Work Queue | none | `B5Sorries: B5 Blueprint: Work Queue with the site in hand: the list, focused, no job`; `B5Sorries: B5 Work Queue with no _out: build first` | `90_work_queue` | `work_queue_mouse` | none |
| `workQueueRefresh` | Blueprint: Refresh Work Queue | none | `B5Sorries: B5 [Refresh] → readBlueprint job for the queue` | none | `work_queue_mouse` | none |
| `sorryTracker` | Lean: Sorry Tracker | none | `B5Sorries: B5 Lean: Sorry Tracker: the tab from the buffers at once, focused, a scan job, wanted`; `B5Sorries: B5 [Refresh] click → a scan job` | `89_sorry_tracker` | `sorry_tracker_mouse` | none |
| `toggleScrollbars` | View: Toggle Scrollbars | none | `M3Menus: M3 toggleScrollbars: off then on again (the chrome part)`; `M3Menus: M3 toggleScrollbars in the terminal: a message, nothing changes` | n.a. (GUI only) | none | none |

## Menu items

| Menu item | Command | unit | stub | pty | gui script | real QA |
|---|---|---|---|---|---|---|
| IDEIL > About IDEIL | `native:orderFrontStandardAboutPanel:` | none | `U3Menus: encode: one line per entry, ids are indices, natives name their selector`; `M3Menus: M3 bar: IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window` | n.a. (GUI only) | none | none |
| IDEIL > Hide IDEIL | `native:hide:` | none | `U3Menus: encode: one line per entry, ids are indices, natives name their selector`; `M3Menus: M3 bar: IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window` | n.a. (GUI only) | none | none |
| IDEIL > Hide Others | `native:hideOtherApplications:` | none | `U3Menus: encode: one line per entry, ids are indices, natives name their selector`; `M3Menus: M3 bar: IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window` | n.a. (GUI only) | none | none |
| IDEIL > Show All | `native:unhideAllApplications:` | none | `U3Menus: encode: one line per entry, ids are indices, natives name their selector`; `M3Menus: M3 bar: IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window` | n.a. (GUI only) | none | none |
| IDEIL > Quit IDEIL | `quit` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `M3Menus: M3 bar: IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window` | n.a. (GUI only) | `dialogs_mouse` | `scripts/mac-menu-check.sh` (IDEIL > Quit IDEIL ends the process) |
| File > New File | `newFile` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| File > Open File… | `openFileDialog` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| File > Open Folder… | `openFolder` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| File > Open Recent… | `openRecent` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| File > Close Folder | `closeWorkspace` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | `welcome_mouse` | none |
| File > Save | `save` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | `scripts/mac-menu-check.sh` (File > Save writes the typed character) |
| File > Save All | `saveAll` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| File > Revert File | `revertFile` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| File > Explorer: New File… | `treeNewFile` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| File > Explorer: New Folder… | `treeNewFolder` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| File > Explorer: Rename… | `treeRename` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| File > Explorer: Delete… | `treeDelete` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| File > Explorer: Refresh | `refreshTree` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| File > Copy Path | `copyPath` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| File > Reveal in Sidebar | `revealInSidebar` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| File > Restore from Recovery Copy | `restoreRecovery` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| File > Close Tab | `closeTab` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | `dialogs_mouse` | none |
| File > Close Other Tabs | `closeOtherTabs` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 File: Revert File, the Explorer group, Copy Path, Reveal in Sidebar, Close Other Tabs` | none | none | none |
| Edit > Undo | `undo` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Redo | `redo` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Cut | `cut` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Copy | `copy` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Paste | `paste` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Select All | `selectAll` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Find | `find` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | `dialogs_mouse` | none |
| Edit > Replace | `findReplace` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Find Next | `findNext` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Find Previous | `findPrev` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Replace One | `replaceOne` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Replace All | `replaceAll` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Find: Toggle Match Case | `findToggleCase` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Find in Files… | `findInFiles` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | `input_picks_mouse` | none |
| Edit > Replace in Files… | `replaceInFiles` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Run Last Search Again | `searchAgain` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Toggle Line Comment | `toggleComment` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | `dialogs_mouse` | none |
| Edit > Duplicate Line | `duplicateLine` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Move Line Up | `moveLineUp` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Move Line Down | `moveLineDown` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| Edit > Trigger Completion | `completion` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Edit: Replace One / All, Toggle Match Case, Run Last Search Again, Duplicate / Move Line, Trigger Completion` | none | none | none |
| View > Toggle Sidebar | `toggleSidebar` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | `94_tui_menus` | none | `scripts/mac-menu-check.sh` (clicked through the real menu bar); VERIFY V 12b |
| View > Toggle Infoview | `toggleInfoview` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Pin / Unpin Infoview | `pinInfoview` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Problems | `problems` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | `targets_mouse` | none |
| View > Command Palette… | `palette` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | `quickpick_mouse`; `palette_mru_mouse` | none |
| View > Key Reference | `help` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | `dialogs_mouse` | none |
| View > Zoom In | `zoomIn` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | n.a. (GUI only) | none | none |
| View > Zoom Out | `zoomOut` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | n.a. (GUI only) | none | none |
| View > Reset Zoom | `zoomReset` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | n.a. (GUI only) | none | none |
| View > Error Lens | `toggleErrorLens` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Unicode Abbreviations | `toggleAbbrev` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Scrollbars | `toggleScrollbars` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | n.a. (GUI only) | none | none |
| View > Color Theme… | `colorTheme` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Color Theme Editor | `openThemeEditor` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | `theme_mouse` | none |
| View > Save Theme | `saveTheme` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Dark 2026 Theme | `resetThemeDark` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Dark+ Theme | `themeDarkPlus` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Dark Modern Theme | `themeDarkModern` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Dark Theme (16 Colours) | `themeDark16` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Light+ Theme | `themeLight` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Light 2026 Theme | `themeLight2026` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Custom Theme (theme.conf) | `themeCustom` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Change Language Mode… | `changeLanguage` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Markdown: Open Preview | `mdPreview` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | `markdown_mouse` | none |
| View > Open Preview to the Side | `mdPreviewSide` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Image: Fit to Window | `imageFit` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Image: Actual Size | `imageActual` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Welcome | `showWelcome` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | `welcome_mouse` | none |
| View > Reopen Session Tabs | `restoreSession` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | `session_mouse_2` | none |
| View > Split Editor Right | `splitEditor` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | `split_mouse` | none |
| View > Join Editors | `joinEditors` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Focus First Editor Group | `focusGroup1` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Focus Second Editor Group | `focusGroup2` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Focus Other Editor Group | `focusOtherGroup` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Move Tab to Other Group | `moveTabToOther` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Open to the Side | `openToSide` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | none | none | none |
| View > Open URL in Web View… | `openUrlInWebView` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | n.a. (GUI only) | `web_view_mouse` | none |
| View > Close Web View | `closeWebView` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `M3Menus: M3 View: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image commands, the split group` | n.a. (GUI only) | `web_view_mouse`; `blueprint_build_mouse`; `open_docs_mouse` | none |
| Go > Go to Definition | `gotoDefinition` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Go: Find All References; Diff with HEAD moved to Git` | none | none | none |
| Go > Open Documentation | `openDocs` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Go: Find All References; Diff with HEAD moved to Git` | none | none | none |
| Go > Find All References | `references` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Go: Find All References; Diff with HEAD moved to Git` | none | none | none |
| Go > Back | `back` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Go: Find All References; Diff with HEAD moved to Git` | none | none | none |
| Go > Forward | `forward` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Go: Find All References; Diff with HEAD moved to Git` | none | none | none |
| Go > Go to File… | `quickOpen` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Go: Find All References; Diff with HEAD moved to Git` | none | none | none |
| Go > Go to Line… | `gotoLine` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Go: Find All References; Diff with HEAD moved to Git` | none | none | none |
| Go > Go to Symbol… | `outline` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Go: Find All References; Diff with HEAD moved to Git` | none | none | none |
| Go > Next Problem | `nextDiag` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Go: Find All References; Diff with HEAD moved to Git` | none | none | none |
| Go > Previous Problem | `prevDiag` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Go: Find All References; Diff with HEAD moved to Git` | none | none | none |
| Go > Next Tab | `nextTab` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Go: Find All References; Diff with HEAD moved to Git` | none | none | none |
| Go > Previous Tab | `prevTab` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Go: Find All References; Diff with HEAD moved to Git` | none | none | none |
| Lean > Build Project | `build` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Lean = Build Project, Cancel Build, Restart Engine` | none | `targets_mouse` | none |
| Lean > Cancel Build | `buildCancel` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Lean = Build Project, Cancel Build, Restart Engine` | none | `blueprint_build_mouse` | none |
| Lean > Restart Engine | `restartEngine` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Lean = Build Project, Cancel Build, Restart Engine` | none | none | none |
| Lean > Quick Fix… | `quickFix` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Lean = Build Project, Cancel Build, Restart Engine` | none | none | none |
| Lean > Show Hover | `hover` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Lean = Build Project, Cancel Build, Restart Engine` | none | none | none |
| Lean > Rename Symbol | `rename` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Lean = Build Project, Cancel Build, Restart Engine` | none | `input_picks_mouse` | none |
| Lean > Comparator: Audit | `comparatorAudit` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Lean = Build Project, Cancel Build, Restart Engine` | none | none | none |
| Lean > Compare With… | `compareWith` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Lean = Build Project, Cancel Build, Restart Engine` | none | none | none |
| Lean > Scratchpad | `scratchpad` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Lean = Build Project, Cancel Build, Restart Engine` | `94_tui_menus` | `scratchpad_mouse` | none |
| Git > Commit… | `gitCommit` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Git = Commit…, Stash, Refresh` | none | none | none |
| Git > Stash | `gitStash` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Git = Commit…, Stash, Refresh` | none | none | none |
| Git > Refresh | `gitRefresh` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Git = Commit…, Stash, Refresh` | none | `menus_mouse` | none |
| Git > Diff with HEAD | `gitDiffHead` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Git = Commit…, Stash, Refresh` | none | none | none |
| Blueprint > Build | `blueprintBuild` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Blueprint = Build, Build and Serve, Stop Server` | none | `blueprint_build_mouse` | none |
| Blueprint > Build and Serve | `blueprintServe` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Blueprint = Build, Build and Serve, Stop Server` | none | `blueprint_build_mouse` | none |
| Blueprint > Stop Server | `blueprintStop` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Blueprint = Build, Build and Serve, Stop Server` | none | `blueprint_build_mouse` | none |
| Blueprint > Open | `blueprintOpen` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Blueprint = Build, Build and Serve, Stop Server` | none | none | none |
| Blueprint > Open in Web View | `blueprintOpenWeb` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `M3Menus: M3 Blueprint = Build, Build and Serve, Stop Server` | n.a. (GUI only) | `blueprint_build_mouse` | none |
| Blueprint > Open in Browser | `blueprintOpenBrowser` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Blueprint = Build, Build and Serve, Stop Server` | none | `blueprint_build_mouse` | none |
| Blueprint > Work Queue | `blueprintWorkQueue` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Blueprint = Build, Build and Serve, Stop Server` | none | `work_queue_mouse` | none |
| Blueprint > Sorry Tracker | `sorryTracker` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Blueprint = Build, Build and Serve, Stop Server` | none | `sorry_tracker_mouse` | none |
| Terminal > New Shell | `newTerminal` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Terminal = New Shell, Kill Shell, Toggle Terminal` | none | `menus_mouse` | none |
| Terminal > Kill Shell | `killTerminal` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Terminal = New Shell, Kill Shell, Toggle Terminal` | none | none | none |
| Terminal > Toggle Terminal | `toggleTerminal` | none | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command`; `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 Terminal = New Shell, Kill Shell, Toggle Terminal` | none | none | none |
| Window > Minimize | `native:performMiniaturize:` | none | `U3Menus: encode: one line per entry, ids are indices, natives name their selector`; `M3Menus: M3 bar: IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window` | n.a. (GUI only) | none | none |
| Window > Zoom | `native:performZoom:` | none | `U3Menus: encode: one line per entry, ids are indices, natives name their selector`; `M3Menus: M3 bar: IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window` | n.a. (GUI only) | none | none |
| Window > Bring All to Front | `native:arrangeInFront:` | none | `U3Menus: encode: one line per entry, ids are indices, natives name their selector`; `M3Menus: M3 bar: IDEIL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window` | n.a. (GUI only) | none | none |
| File > Quit | `quit` | none | `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 ≡ File ends with Quit (TUI)` | none | none | none |
| View > Redraw Screen | `redraw` | none | `T1Coverage: T1 ≡ menu (TUI): every row runs its entry's command`; `M3Menus: M3 ≡ View (TUI): no Zoom / Scrollbars / Web View, ends with Redraw Screen` | none | none | none |

## Key bindings

| Key | Command | unit | stub | pty | gui script | real QA |
|---|---|---|---|---|---|---|
| `Ctrl-S` | `save` | `Unit: lookup round trip`; `Unit: save cmd` | none | `01_open_type_save`; `F1b_QA5-07_undo_to_saved_clean`; `24_comment_toggle` | none | none |
| `Ctrl-Q` | `quit` | `Unit: lookup round trip`; `Unit: confirm prompt` | `F1Fixes: TUI: Ctrl-Q prompts, Ctrl-Q again quits (unchanged)` | `07_dirty_quit`; `01_open_type_save` | none | none |
| `Ctrl-Z` | `undo` | `Unit: lookup round trip`; `Unit: undo` | none | `02_undo_redo`; `13_undo_grouping` | none | none |
| `Ctrl-Y` | `redo` | `Unit: lookup round trip`; `Unit: redo` | none | `02_undo_redo`; `QA1-16_redo_cursor_position` | none | none |
| `Ctrl-Shift-Z` | `redo` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `Ctrl-X` | `cut` | `Unit: lookup round trip`; `Unit: ctrl-a ctrl-x` | none | `11_selection_clipboard` | none | none |
| `Ctrl-C` | `copy` | `Unit: lookup round trip`; `Unit: ctrl-c copies` | none | `11_selection_clipboard` | none | none |
| `Ctrl-V` | `paste` | `Unit: lookup round trip`; `Unit: ctrl-v requests paste` | none | `11_selection_clipboard`; `51_context_menu` | none | none |
| `Ctrl-A` | `selectAll` | `Unit: lookup round trip`; `Unit: ctrl-a ctrl-x` | none | `11_selection_clipboard` | none | none |
| `Ctrl-F` | `find` | `Unit: lookup round trip`; `Unit: find opens and searches` | none | `31_find_bar`; `32_replace_all`; `F1b_QA5-13_find_count_once` | none | none |
| `Ctrl-Alt-F` | `findReplace` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `Ctrl-H` | `findReplace` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `F3` | `findNext` | `Unit: lookup round trip`; `Unit: find F3 / Shift-F3` | none | `T1_editing_commands` | none | none |
| `Shift-F3` | `findPrev` | `Unit: lookup round trip`; `Unit: find F3 / Shift-F3` | none | `T1_editing_commands` | none | none |
| `Alt-Enter` | `quickFix` | `Unit: lookup round trip`; `Unit: E3: Alt-Enter without an answer asks` | none | `71_code_actions`; `32_replace_all` | none | none |
| `Ctrl-Alt-Enter` | `replaceAll` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `Ctrl-G` | `gotoLine` | `Unit: lookup round trip`; `Unit: go to line previews` | none | `21_goto_line` | none | none |
| `F1` | `palette` | `Unit: lookup round trip`; `Unit: palette filter` | none | `20_palette`; `04_help_overlay` | `qa_smoke` | none |
| `Ctrl-Shift-P` | `palette` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `Ctrl-P` | `quickOpen` | `Unit: lookup round trip`; `Unit: quick open scans` | none | `39_quick_open` | `f4_theme` | none |
| `Ctrl-T` | `outline` | `Unit: lookup round trip`; `Unit: outline lists symbols indented` | none | `44_outline`; `95_outline_external` | none | none |
| `Ctrl-Shift-O` | `outline` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `Ctrl-/` | `toggleComment` | `Unit: lookup round trip`; `Unit: comment cursor line` | none | `24_comment_toggle` | none | none |
| `Ctrl-D` | `duplicateLine` | `Unit: lookup round trip`; `Unit: duplicate line` | `B4Docs: B4 the key makes the request` | `26_line_ops_home` | none | none |
| `Alt-Up` | `moveLineUp` | `Unit: lookup round trip`; `Unit: move line down/up` | none | none | none | none |
| `Alt-Down` | `moveLineDown` | `Unit: lookup round trip`; `Unit: move line down/up` | none | `26_line_ops_home` | none | none |
| `Ctrl-Shift-Up` | `moveLineUp` | `Unit: lookup round trip` | none | `26_line_ops_home` | none | none |
| `Ctrl-Shift-Down` | `moveLineDown` | `Unit: lookup round trip` | none | `26_line_ops_home` | none | none |
| `Ctrl-Left` | `wordLeft` | `Unit: lookup round trip`; `Unit: word left over α'` | none | `25_word_motions` | none | none |
| `Ctrl-Right` | `wordRight` | `Unit: lookup round trip`; `Unit: word right` | none | `25_word_motions` | none | none |
| `Esc b` | `wordLeft` | `Unit: lookup round trip`; `Unit: esc b moves a word` | none | `25_word_motions` | none | none |
| `Esc f` | `wordRight` | `Unit: lookup round trip` | none | none | none | none |
| `Alt-Backspace` | `deleteWordLeft` | `Unit: lookup round trip`; `Unit: alt-backspace deletes a word` | none | `25_word_motions` | none | none |
| `Alt-D` | `deleteWordRight` | `Unit: lookup round trip`; `Unit: delete word right unicode` | none | `25_word_motions` | none | none |
| `Alt-Delete` | `deleteWordRight` | `Unit: lookup round trip` | none | none | none | none |
| `Ctrl-Backspace` | `deleteWordLeft` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `Ctrl-Delete` | `deleteWordRight` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `F8` | `nextDiag` | `Unit: lookup round trip`; `Unit: F8 order` | none | `34_diag_next_prev` | none | none |
| `Ctrl-E` | `nextDiag` | `Unit: lookup round trip`; `Unit: Ctrl-E is F8` | none | `34_diag_next_prev`; `test_project.py::test_build_streams_and_jumps` | none | none |
| `Shift-F8` | `prevDiag` | `Unit: lookup round trip`; `Unit: Shift-F8 order` | none | `34_diag_next_prev` | none | none |
| `F10` | `problems` | `Unit: lookup round trip`; `Unit: F10 again hides` | none | `33_problems_panel`; `73_chrome_tui` | `chrome`; `f4_theme` | none |
| `Shift-F10` | `contextMenu` | `Unit: lookup round trip`; `Unit: U2 Shift-F10 is bound` | none | `51_context_menu`; `FV_QA6-519_terminal_app_shift_f10` | none | none |
| `Ctrl-Shift-M` | `problems` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `F7` | `build` | `Unit: lookup round trip`; `Unit: F7 builds` | none | `test_project.py::test_build_streams_and_jumps` | none | none |
| `Ctrl-Shift-B` | `build` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `Ctrl-B` | `toggleSidebar` | `Unit: lookup round trip`; `Unit: hidden at 80 columns` | none | `37_sidebar_tree`; `38_sidebar_80x24_hidden`; `94_tui_menus` | `qa6_a12_ctrl_b`; `qa_smoke` | none |
| `F6` | `focusNext` | `Unit: lookup round trip`; `Unit: F6 focus, Down, Enter opens` | `C4Split: F6 visits both groups: G2 → infoview → G1 → G2 (C4)` | `10_focus_cycle`; `35_infoview_sections` | none | none |
| `Shift-F6` | `focusPrev` | `Unit: lookup round trip` | `T1Coverage: T1 focus: Shift-F6 undoes F6` | `T1_config_panes` | none | none |
| `F9` | `toggleInfoview` | `Unit: lookup round trip`; `Unit: auto-show does not come back` | none | `05_goals_pane`; `35_infoview_sections` | `chrome`; `goal_hover`; `infoview_click` | none |
| `Ctrl-Shift-Enter` | `toggleInfoview` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `F12` | `gotoDefinition` | `Unit: lookup round trip`; `Unit: F12 asks for the definition` | none | `40_goto_definition`; `45_nav_external` | none | none |
| `Ctrl-]` | `gotoDefinition` | `Unit: lookup round trip` | none | `40_goto_definition` | none | none |
| `Alt-Left` | `back` | `Unit: lookup round trip`; `Unit: back` | none | `40_goto_definition`; `44_outline` | none | none |
| `Alt-Right` | `forward` | `Unit: lookup round trip` | `F4Fixes: QA6-418: ▶ goes forward` | `40_goto_definition` | none | none |
| `Ctrl-O` | `back` | `Unit: lookup round trip`; `Unit: nav empty` | none | `40_goto_definition` | none | none |
| `F4` | `hover` | `Unit: lookup round trip`; `Unit: hover shown` | none | `41_hover_peek`; `67_goal_hover` | `goal_hover` | none |
| `Shift-F12` | `references` | `Unit: lookup round trip`; `Unit: references fill the panel` | none | `42_references_rename` | none | none |
| `F2` | `rename` | `Unit: lookup round trip`; `Unit: F2 opens the rename box pre-filled` | none | `42_references_rename` | none | none |
| `Ctrl-Space` | `completion` | `Unit: lookup round trip` | none | `43_completion_popup` | none | none |
| `Ctrl-W` | `closeTab` | `Unit: lookup round trip`; `Unit: close dirty asks`; `Unit: second ctrl-w closes` | none | `12_tabs`; `85_split_editor` | none | none |
| `Ctrl-PgDn` | `nextTab` | `Unit: lookup round trip` | none | `12_tabs`; `T1_editing_commands` | none | none |
| `Ctrl-PgUp` | `prevTab` | `Unit: lookup round trip` | none | `12_tabs`; `T1_editing_commands` | none | none |
| `Ctrl-Shift-Left` | `sidebarNarrower` | `Unit: lookup round trip` | `T1Coverage: T1 widths: Ctrl-Shift-Right / Left widen and narrow the sidebar by 2` | `T1_config_panes` | none | none |
| `Ctrl-Shift-Right` | `sidebarWider` | `Unit: lookup round trip` | `T1Coverage: T1 widths: Ctrl-Shift-Right / Left widen and narrow the sidebar by 2` | `T1_config_panes` | none | none |
| `Ctrl-Alt-Left` | `infoviewWider` | `Unit: lookup round trip` | `T1Coverage: T1 widths: Ctrl-Alt-Left / Right widen and narrow the infoview by 2`; `F1Fixes: Ctrl-Alt-Left / Right bound to the infoview width (QA6-110)`; `F4Fixes: QA6-404: Ctrl-Alt-Left keeps the tree` | none | none | none |
| `Ctrl-Alt-Right` | `infoviewNarrower` | `Unit: lookup round trip` | `T1Coverage: T1 widths: Ctrl-Alt-Left / Right widen and narrow the infoview by 2`; `F1Fixes: Ctrl-Alt-Left / Right bound to the infoview width (QA6-110)` | none | none | none |
| `F5` | `refreshTree` | `Unit: lookup round trip`; `Unit: F5 relists` | none | `76_reload_on_disk`; `68_git_marks` | none | none |
| `Ctrl-=` | `zoomIn` | `Unit: lookup round trip` | `U3Menus: pollMenu: View > Zoom In reloads the font` | n.a. (GUI only) | `f4_theme` | none |
| `Ctrl--` | `zoomOut` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `Ctrl-0` | `zoomReset` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `Ctrl-L` | `redraw` | `Unit: lookup round trip` | none | `08_resize`; `QA1-11_hscroll_reset_on_grow` | none | none |
| `Ctrl-R` | `restartEngine` | `Unit: lookup round trip`; `Unit: ctrl-r` | `T1Coverage: T1 engine: Lean: Restart Engine asks the shell to restart, says so`; `B6Scratch: B6 Ctrl-R in the scratchpad restarts the engine` | `test_engine_ui.py::test_ctrl_r_restart` | none | none |
| `` Alt-` `` | `toggleTerminal` | `Unit: lookup round trip`; `Unit: T3: toggle shows the terminal tab, focused` | none | `61_terminal_echo`; `62_terminal_resize_scroll`; `63_terminal_focus_keys` | none | none |
| `` Ctrl-` `` | `toggleTerminal` | `Unit: lookup round trip`; `Unit: T3: Ctrl-` | none | n.a. (GUI only) | none | none |
| `Alt-Shift-F` | `findInFiles` | `Unit: lookup round trip`; `Unit: U5: Alt-Shift-F opens the query box` | none | `66_find_in_files` | none | none |
| `Ctrl-Shift-F` | `findInFiles` | `Unit: lookup round trip`; `Unit: U5: GUI Ctrl-Shift-F` | none | n.a. (GUI only) | none | none |
| `Ctrl-Shift-H` | `replaceInFiles` | `Unit: lookup round trip`; `Unit: U5: GUI Ctrl-Shift-H` | none | n.a. (GUI only) | none | none |
| `Ctrl-.` | `quickFix` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `Ctrl-Shift-V` | `mdPreview` | `Unit: lookup round trip` | none | n.a. (GUI only) | none | none |
| `Ctrl-\` | `splitEditor` | `Unit: lookup round trip` | `C4Split: keys: Ctrl-\\ splits, Ctrl-K 1/2/J/O, GUI Ctrl-1/2 (C4)` | `85_split_editor` | none | none |
| `Ctrl-1` | `focusGroup1` | `Unit: lookup round trip` | `C4Split: Ctrl-K 1 (TUI) and Ctrl-1 (GUI) focus the first group (C4)` | n.a. (GUI only) | none | none |
| `Ctrl-2` | `focusGroup2` | `Unit: lookup round trip` | `C4Split: keys: Ctrl-\\ splits, Ctrl-K 1/2/J/O, GUI Ctrl-1/2 (C4)` | n.a. (GUI only) | none | none |
| `Ctrl-Shift-D` | `openDocs` | `Unit: lookup round trip` | `B4Docs: B4 the key makes the request` | n.a. (GUI only) | none | none |
| `Ctrl-K Ctrl-P` | `pinInfoview` | `Unit: chord runs`; `Unit: pin freezes pos` | `T1Coverage: T1 keys: every Ctrl-K chord dispatches through lookupChord in its scope`; `T1Coverage: T1 keys: Ctrl-K Ctrl-P through the reducer pins the infoview, again unpins` | `36_infoview_pin_scroll` | none | none |
| `Ctrl-K Ctrl-I` | `hover` | none | `T1Coverage: T1 keys: every Ctrl-K chord dispatches through lookupChord in its scope` | none | none | none |
| `Ctrl-K Ctrl-C` | `toggleComment` | none | `T1Coverage: T1 keys: every Ctrl-K chord dispatches through lookupChord in its scope` | `24_comment_toggle` | none | none |
| `Ctrl-K Ctrl-U` | `toggleComment` | none | `T1Coverage: T1 keys: every Ctrl-K chord dispatches through lookupChord in its scope` | none | none | none |
| `Ctrl-K Ctrl-F` | `findInFiles` | `Unit: U5: chord Ctrl-K Ctrl-F` | `T1Coverage: T1 keys: every Ctrl-K chord dispatches through lookupChord in its scope` | none | none | none |
| `Ctrl-K V` | `mdPreviewSide` | none | `T1Coverage: T1 keys: every Ctrl-K chord dispatches through lookupChord in its scope`; `C2Markdown: commands: titles, palette, keys (C2)` | none | none | none |
| `Ctrl-K 1` | `focusGroup1` | none | `T1Coverage: T1 keys: every Ctrl-K chord dispatches through lookupChord in its scope`; `C4Split: Ctrl-K 1 (TUI) and Ctrl-1 (GUI) focus the first group (C4)` | `85_split_editor` | none | none |
| `Ctrl-K 2` | `focusGroup2` | none | `T1Coverage: T1 keys: every Ctrl-K chord dispatches through lookupChord in its scope`; `C4Split: keys: Ctrl-\\ splits, Ctrl-K 1/2/J/O, GUI Ctrl-1/2 (C4)` | `85_split_editor` | none | none |
| `Ctrl-K J` | `joinEditors` | none | `T1Coverage: T1 keys: every Ctrl-K chord dispatches through lookupChord in its scope`; `C4Split: keys: Ctrl-\\ splits, Ctrl-K 1/2/J/O, GUI Ctrl-1/2 (C4)` | `85_split_editor` | none | none |
| `Ctrl-K O` | `focusOtherGroup` | none | `T1Coverage: T1 keys: every Ctrl-K chord dispatches through lookupChord in its scope`; `T1Coverage: T1 split: Focus Other Editor Group toggles between the two groups`; `C4Split: keys: Ctrl-\\ splits, Ctrl-K 1/2/J/O, GUI Ctrl-1/2 (C4)` | none | none | none |

## Mouse targets

| Area | Target | Action | unit | stub | pty | gui script | real QA |
|---|---|---|---|---|---|---|---|
| 1 Overlays | Quick pick | click a row accepts | none | `P1PickMouse: P1 press: a row runs its command`; `P1PickMouse: P1 stub: a press on a row runs it; the palette is gone, the frame shows its effect` | `78_quickpick_mouse` | `quickpick_mouse` | PASS-3 t07-t11 |
| 1 Overlays | Quick pick | wheel scrolls | none | `P1PickMouse: P1 wheel: down scrolls by 3, sel visible` | `78_quickpick_mouse` | `quickpick_mouse` | PASS-3 t08 |
| 1 Overlays | Quick pick | press outside cancels | none | `P1PickMouse: P1 press outside: closes and places the cursor` | `78_quickpick_mouse` | `quickpick_mouse` | PASS-3 t09 |
| 1 Overlays | Quick pick (palette) | `×` on a recently-used row; right-press menu | none | `W3Mru: W3 ×: forgets the row's key, keeps the pick open, saves`; `W3Mru: W3 right press on an MRU row: Clear recently used` | none | `palette_mru_mouse` | none |
| 1 Overlays | Quick pick `.input` modes | an accept button | none | `F3Round4: F3 QA7-304 [Search] row cell`; `F3Round4: F3 QA7-304 [Rename] row cell`; `F3Round4: F3 QA7-304 [Save] row cell` | none | `input_picks_mouse` | PASS-3 t73-t75 |
| 1 Overlays | Quick pick query | click to place the caret | n.a. (out of scope, decision P1) | n.a. (out of scope, decision P1) | n.a. (out of scope, decision P1) | n.a. (out of scope, decision P1) | n.a. (out of scope) |
| 1 Overlays | Quit dialog | `[Save All] [Discard] [Cancel]` | none | `M1Dialogs: M1 quit: click [Save All]`; `M1Dialogs: M1 quit: click [Discard]`; `M1Dialogs: M1 quit: click [Cancel]` | `92_dialogs_mouse` | `dialogs_mouse` | PASS-3 t13, t14, p20 |
| 1 Overlays | Close dialog | `[Save] [Discard] [Cancel]` | none | `M1Dialogs: M1 close: click [Save]`; `M1Dialogs: M1 close: click [Discard] closes the tab`; `F3Round4: F3 QA7-305 [Save]: the dialog closes, the save is asked, the tab is marked to close once saved` | `test_f3r4.py::test_qa7_305_close_dialog_save_closes_the_tab` | `dialogs_mouse` | PASS-3 t16; Q T29 |
| 1 Overlays | Overwrite dialog (file changed on disk) | `[Overwrite] [Revert] [Cancel]` | none | `M1Dialogs: M1 overwrite: click [Overwrite]`; `M1Dialogs: M1 overwrite: click [Revert] reloads from disk`; `M1Dialogs: M1 overwrite: click [Cancel]` | none | n.a. (the script cannot edit the disk) | PASS-3 t71, t72 |
| 1 Overlays | Replace-in-Files confirmation | `[Replace N] [Cancel]` | none | `M1Dialogs: M1 replace: click [Replace 4]`; `M1Dialogs: M1 replace: click [Cancel]` | none | none | none |
| 1 Overlays | Key Reference | `[×]`, wheel, press outside | none | `M1Dialogs: M1 help: click on [×] closes`; `M1Dialogs: M1 help: wheel scrolls 3 rows, back up, clamped`; `M1Dialogs: M1 help: click outside closes, inside stays` | `92_dialogs_mouse` | `dialogs_mouse` | PASS-3 t44-t46 |
| 1 Overlays | Context menus | press a row, motion, press outside | `Unit: U2 left press on a row runs it (Select All)`; `Unit: U2 motion over the menu moves the selection`; `Unit: U2 press outside closes and places the cursor` | none | `51_context_menu` | `menus_mouse` | none |
| 1 Overlays | Hover box | Go to Definition link, wheel | none | `M1Dialogs: M1 hover: click on Go to Definition asks for it at the anchor`; `M1Dialogs: M1 hover: wheel scrolls the rows` | n.a. (no rest hover in the terminal) | `dialogs_mouse` | none |
| 1 Overlays | Completion popup | click an item, wheel | none | `M1Dialogs: M1 completion: click on row 1 accepts`; `M1Dialogs: M1 completion: wheel scrolls one row (sel kept in view), clamped` | none | none | VERIFY V 7f |
| 1 Overlays | `Overlay.popup` | — | n.a. (dead code) | n.a. (dead code) | n.a. (dead code) | n.a. (dead code) | n.a. (dead code) |
| 2 Command bar | `◀ ▶` | back / forward | none | `M3Menus: M3 bar hits: ◀ 0..2, ▶ 3..4, ≡ 5..7, the box from its x`; `U9Bounds: U9 bar: back, quick open, sidebar / panel / infoview toggles` | none | `targets_mouse`; pending (V3) | none |
| 2 Command bar | Centre box | press → quick open | none | `P1PickMouse: P1 script: quick open; the wheel cell is in its box, the outside cell is not` | none | `quickpick_mouse`; pending (V3) | PASS-3 t10 |
| 2 Command bar | `▯ ▭ ▯` | toggle sidebar / panel / infoview | none | `U9Bounds: U9 bar: back, quick open, sidebar / panel / infoview toggles` | none | `session_mouse_1`; pending (V3) | none |
| 2 Command bar | Centre box | right press → bar menu | none | `P1PickMouse: P1 script: the bar menu's Command Palette… row` | none | `quickpick_mouse`; pending (V3) | PASS-3 t06 |
| 2 Command bar | `≡` menu | two-level tree, every item | none | `M3Menus: M3 ≡ press: the menu names on rows 1..8 at x 6, width 11, from the bar`; `M3Menus: M3 a submenu row runs its command and closes everything`; `M3Menus: M3 120×12: the View submenu is clipped to the screen` | `94_tui_menus`; `test_f3r4.py::test_qa7_302_view_menu_scrolls_at_24_rows` | `menus_mouse`; pending (V3) | PASS-3 t50; Q T15 |
| 2 Command bar | Command bar in the TUI by default | `≡` reachable at any width | none | `M3Menus: M3 barPrefs: the terminal gets the bar at 100+ columns whatever IDEIL_CHROME says`; `M3Menus: M3 TUI 99×40 / 80×24: no bar` | `94_tui_menus`; `test_f3r4.py::test_qa7_303_status_menu_opens_the_tree_without_the_bar` | n.a. (a terminal default); pending (V3) | PASS-3 t51-t54; Q T15, T34 |
| 2 Command bar | Terminal / Build entry point | by mouse | none | `M3Menus: M3 script: Terminal ▸ New Shell shows the terminal tab and spawns`; `M3Menus: M3 script: the panel menu's Build shows the Build tab` | `94_tui_menus` | `menus_mouse`; pending (V3) | PASS-3 t04, t05 |
| 3 Tab strip | Tab label | press switches | `Unit: QA4-02 click hits the scrolled tab` | `M2Mouse: M2 script: ok.lean is the active tab` | none | `targets_mouse`; pending (V3) | PASS-3 p13 |
| 3 Tab strip | Tab `×` | closes (dirty → dialog) | none | `M1Dialogs: M1 close: tab × opens the dialog; × again closes (QA6-210)`; `C4Split: script: × on a.lean closes it (C4)` | none | `split_mouse`; pending (V3) | VERIFY V 6f |
| 3 Tab strip | `‹ ›` overflow markers | press scrolls | none | `M2Mouse: M2 script: ‹ scrolls back`; `M2Mouse: M2 script: the strip scrolled` | none | `targets_mouse`; pending (V3) | none |
| 3 Tab strip | Tab strip | wheel scrolls | none | `M2Mouse: M2 tabs: the wheel scrolls the strip (first tab hidden` | none | `targets_mouse`; pending (V3) | none |
| 3 Tab strip | Tab | middle press closes | none | `M2Mouse: M2 tabs: a middle press closes the tab`; `M2Mouse: M2 pty: two tabs at x 0 on row 1` | `93_mouse_targets` | `targets_mouse`; pending (V3) | VERIFY V 6e; Q T14 |
| 3 Tab strip | Tab | drag reorders / to the other group | none | `M2Mouse: M2 tabs: a tab dragged onto the first one is reordered there (active follows)`; `C4Split: tab drag: release over the other group moves it (C4)` | none | `targets_mouse`; `split_mouse`; pending (V3) | VERIFY V 6b, 6g; Q T14 |
| 3 Tab strip | Tab | right-press menu (see (d)) | none | `M2Mouse: M2 tabs: the tab menu gains Copy Path`; `C4Split: tab menu: Open to the Side, Move to Other Group (C4)` | `51_context_menu` | `split_mouse`; pending (V3) | PASS-3 t41 |
| 4 Editor and gutter | Text | click / double / drag; right-press menu | `Unit: double click selects word` | `M1Dialogs: M1 script: double click selects` | `51_context_menu` | `dialogs_mouse` | PASS-3 t42 |
| 4 Editor and gutter | Text | drag-select auto-scroll past the edge | none | `M1Dialogs: M1 drag: three ticks scroll three more lines and extend the selection` | none | none | VERIFY V 12d |
| 4 Editor and gutter | Vertical scrollbar | thumb drag, track paging | none | `M2Mouse: M2 state: the drag moves the editor (thumb offset 16`; `M2Mouse: M2 state: a press below the thumb pages down` | n.a. (no scrollbars in the terminal, decision 5) | `targets_mouse` | VERIFY V 6c |
| 4 Editor and gutter | Horizontal scroll | trackpad / horizontal wheel / Shift-wheel | none | `M1Dialogs: M1 hwheel: right scrolls 4 columns, left back`; `M1Dialogs: M1 hwheel: Shift-wheel over the text scrolls sideways` | `92_dialogs_mouse` | none | VERIFY V 6d |
| 4 Editor and gutter | Gutter line number | press places the cursor | none | `M2Mouse: M2 gutter: the marker cell is the gutter's last column; the hit table` | none | `targets_mouse` | none |
| 4 Editor and gutter | Declaration marks | press → status / Problems | none | `M2Mouse: M2 gutter: the decl marks are hit on the leading cells`; `M2Mouse: M2 gutter: ✓✓ → the status in the message line`; `M2Mouse: M2 gutter: ✗ → the Problems tab on the declaration's row` | none | none | none |
| 4 Editor and gutter | Diagnostic marker `E/W/I` | press → message / Quick Fix | none | `M2Mouse: M2 gutter: a press on the E mark puts the cursor on the diagnostic and shows its message`; `M2Mouse: M2 script: the E mark puts the cursor on the error` | none | `targets_mouse` | none |
| 4 Editor and gutter | Lightbulb | press → Quick Fix | none | `M2Mouse: M2 gutter: a press on the lightbulb runs Quick Fix… (the list)`; `F3Round4: F3 QA7-309 engine off` | none | none | Q T32 |
| 4 Editor and gutter | Git bar | press → hunk menu, Revert hunk | none | `M2Mouse: M2 gutter: a press on a git bar opens the hunk menu`; `M2Mouse: M2 hunk: Revert hunk asks for the HEAD text` | none | none | VERIFY V 7e |
| 4 Editor and gutter | Error lens | toggle by mouse | `Unit: U4: toggle flips the lens and redraws` | `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command` | none | none | none |
| 4 Editor and gutter | Font zoom | by mouse | none | `U3Menus: pollMenu: View > Zoom In reloads the font`; `GuiFeatures: demo: zoom in and out reload the font` | n.a. (no font zoom in the terminal) | none | none |
| 5 Breadcrumbs | Directory segment | press → quick open in that folder | `Unit: U8 breadcrumbs: a press on a directory opens quick open with its prefix` | none | none | pending (V3) | none |
| 5 Breadcrumbs | Symbol segment | press → outline pick | `Unit: U8 breadcrumbs: a press on the symbol opens the outline` | none | none | pending (V3) | none |
| 5 Breadcrumbs | File segment | press → Reveal / Copy Path / siblings | none | `M2Mouse: M2 breadcrumbs: the file segment opens the file menu with the siblings`; `M2Mouse: M2 breadcrumbs: a sibling row switches to its tab` | none | `targets_mouse`; pending (V3) | none |
| 6 Status bar | `Ln, Col` | press → Go to Line | `Unit: U8 status: hits` | `M2Mouse: M2 status hits: engine / kernel / check / help / file / branch / Ln / problems` | none | pending (V3) | none |
| 6 Status bar | `⊗ N ⚠ N` | press → Problems | `Unit: U8 status: hits` | `M2Mouse: M2 status hits: engine / kernel / check / help / file / branch / Ln / problems` | none | `menus_mouse`; pending (V3) | PASS-3 t05 |
| 6 Status bar | `⑂ branch` | press → Commit… / Stash / Diff / Refresh | none | `M2Mouse: M2 status: the branch opens the git menu`; `M2Mouse: M2 status: Refresh from the git menu` | none | pending (V3) | VERIFY V 7b |
| 6 Status bar | File name | press → Reveal / Copy Path / Revert | none | `M2Mouse: M2 status: the file name opens its menu`; `M2Mouse: M2 status: Copy Path from the file menu`; `M2Mouse: M2 pty: the file menu above the status bar` | `93_mouse_targets` | `targets_mouse`; pending (V3) | PASS-3 t43 |
| 6 Status bar | Engine label | press → Restart Engine | none | `M2Mouse: M2 status: the engine item restarts the engine` | none | pending (V3) | PASS-3 t47; VERIFY V 7a |
| 6 Status bar | Kernel / check labels | press → menu | none | `M2Mouse: M2 status: the kernel item opens the kernel menu` | none | pending (V3) | none |
| 6 Status bar | `N fixes` | press → Quick Fix | none | `M2Mouse: M2 status: N fixes opens the Quick Fix list` | none | pending (V3) | VERIFY V 12d |
| 6 Status bar | Language | press → Change Language Mode | none | `C1Lang: C1 stub: a click on the language item opens the pick`; `C1Lang: C1 stub: picking TOML changes the status text` | none | `lang_mouse`; pending (V3) | none |
| 6 Status bar | `F1 help` | press → Key Reference | none | `M2Mouse: M2 status: F1 help opens the key reference` | none | pending (V3) | PASS-3 t44 |
| 6 Status bar | `▤ blueprint`, `? N sorries` | press → reader / tracker | none | `B1Blueprint: B1 a click on the status item runs Blueprint: Open (served, built → B2 reads the site)`; `B5Sorries: B5 a click on the status item opens the tracker (scan job, the Sorries tab focused)` | none | `blueprint_reader_mouse`; `sorry_tracker_mouse`; pending (V3); pending (B7/B8) | VERIFY V 7c, V 7d |
| 6 Status bar | Status bar | right press → panel menu | none | `M3Menus: M3 status right press (GUI, chrome bar) at (60, 39): the same menu, rows 30..38 at x 60`; `M3Menus: M3 panel menu: Problems shows the panel on its tab` | `94_tui_menus` | `menus_mouse`; pending (V3) | PASS-3 t04, t52 |
| 6 Status bar | Status items | stay put between frames (a click lands on the item aimed at) | none | `FVRound4: QA7-505` | none | pending (V3) | none |
| 6 Status bar | Message line | — | n.a. (no handler, by decision) | n.a. (no handler, by decision) | n.a. (no handler, by decision) | n.a. (no handler, by decision); pending (V3) | n.a. (no handler) |
| 7 Infoview | Body rows | press toggles; message row jumps | `Unit: U11 press on Tactic state collapses`; `Unit: U11 press on a Messages row jumps` | none | `60_infoview_mouse` | `infoview_click` | PASS-3 p09 |
| 7 Infoview | Goal span | press / rest → hover / jump | none | none | `67_goal_hover` | `goal_hover` | PASS-3 p11; VERIFY V 8c |
| 7 Infoview | Title `⌖` / `‖` | press pins / pauses | none | none | none | none | PASS-3 p04; VERIFY V 8a |
| 7 Infoview | Infoview | wheel scrolls | `Unit: U11 wheel leaves sel` | `M2Mouse: M2 infoview: a track on its last column, body rows` | none | none | none |
| 7 Infoview | Border | drag, double-click reset | none | `U9Bounds: U9 drag: infoview border 40 -> 30`; `U9Bounds: U9 double click: sidebar 28, infoview 40, panel auto` | none | none | VERIFY V 4a |
| 7 Infoview | Infoview | right press → Pin / Unpin, Toggle Infoview | none | none | none | none | PASS-3 t49, p03 |
| 7 Infoview | `[ Restart File ]` row | press restarts | none | none | none | none | none |
| 8 Bottom panel | Header tabs | press switches | `Unit: click on a tab` | `M2Mouse: M2 script: the header's Terminal label switches the tab` | none | `targets_mouse` | PASS-3 t05 |
| 8 Bottom panel | `⤢ ×` | maximise / hide | none | `M2Mouse: M2 script: × hides the panel` | none | `targets_mouse` | none |
| 8 Bottom panel | Header | drag resizes, double-click resets | none | `U9Bounds: U9 drag: panel header -> 5 rows`; `U9Bounds: U9 double click: sidebar 28, infoview 40, panel auto` | none | none | none |
| 8 Bottom panel | Problems / References / Audit rows | single press jumps | none | `M2Mouse: M2 panel: one click on a Problems row jumps`; `M2Mouse: M2 script: the Problems row jumps` | none | `targets_mouse` | none |
| 8 Bottom panel | Search rows | single press jumps | none | none | none | none | none |
| 8 Bottom panel | Build rows / `[⟳]` | press jumps / re-runs the build | none | `M2Mouse: M2 panel: one click on a Build row with an entry jumps`; `M2Mouse: M2 panel: a press on [⟳] builds again` | none | `targets_mouse` | VERIFY V 5d |
| 8 Bottom panel | Terminal | `[+]` new shell; body select | none | `M2Mouse: M2 panel: [+] on the Terminal tab starts a fresh shell (new id, the old one killed)`; `M2Mouse: M2 script: [+] starts a fresh shell` | none | `targets_mouse`; `menus_mouse` | VERIFY V 5c |
| 8 Bottom panel | Panel without the command bar | open by mouse | none | `M3Menus: M3 80×24 (no bar): the status menu is the mouse path to the panel` | `94_tui_menus`; `test_f3r4.py::test_qa7_303_status_menu_opens_the_tree_without_the_bar` | none | PASS-3 t52 |
| 9 Sidebar | Tree rows | press: folder toggles, file opens | none | `W1Welcome: W1 script: the tree's A.lean row opens it` | `37_sidebar_tree` | `welcome_mouse` | PASS-3 t25 |
| 9 Sidebar | Tree row | right-press menu incl. New / Rename / Delete | none | `M2Mouse: M2 tree: the row menu has New File… / New Folder… / Rename… / Delete…`; `W1Welcome: W1 tree context menu: a folder row has Open as Workspace, a file row not` | `93_mouse_targets` | `targets_mouse` | PASS-3 t25 |
| 9 Sidebar | New File / New Folder | prompt + `[Create]` | none | `M2Mouse: M2 tree: a press on [Create] creates with the default name`; `M2Mouse: M2 script: [Create] makes /w/new-folder` | `93_mouse_targets` | `targets_mouse` | PASS-3 t26, t27 |
| 9 Sidebar | Rename | prompt + `[Rename]`, open tab re-pointed | none | `M2Mouse: M2 tree: Rename… prompts with the current name (selected) and [Rename]`; `M2Mouse: M2 tree: the open tab follows the rename (path and name); the root is listed again` | `T1_tree_ops_disk` | none | PASS-3 t29, t30 |
| 9 Sidebar | Delete | dialog `[Delete] [Cancel]`, its tabs closed | none | `M2Mouse: M2 tree: [Delete] runs the job`; `M2Mouse: M2 script: [Cancel] keeps the folder, [Delete] deletes it` | `93_mouse_targets` | `targets_mouse` | PASS-3 t32-t36 |
| 9 Sidebar | OUTLINE | header folds, rows jump, wheel | `Unit: U8 outline: a press jumps to the symbol` | `M2Mouse: M2 outline: a click on a row (after the wheel) jumps to that symbol` | n.a. (no OUTLINE section in the terminal) | `outline_external_mouse` | none |
| 9 Sidebar | Sidebar border | drag, double-click reset | none | `U9Bounds: U9 drag: sidebar border 28 -> 34` | n.a. (no border drag in the terminal) | `session_mouse_1` | none |
| 9 Sidebar | Outline | keyboard focus stop | n.a. (not a mouse row, decision 8) | n.a. (not a mouse row, decision 8) | n.a. (not a mouse row, decision 8) | n.a. (not a mouse row, decision 8) | n.a. (not a mouse row) |
| 10 Find bar | `[↑] [↓] [Aa] [×]` | press | none | `M1Dialogs: M1 find: [↓] next, [↑] previous`; `M1Dialogs: M1 find: [Aa] smart → on (2 hits) → off (3) → smart`; `M1Dialogs: M1 find: [×] closes the bar` | `92_dialogs_mouse` | `dialogs_mouse` | PASS-3 t37-t40 |
| 10 Find bar | `[Replace] [All]` | press | none | `M1Dialogs: M1 find: [Replace] one, [All] every match` | none | none | none |
| 10 Find bar | Fields | click to place the caret | n.a. (out of scope) | n.a. (out of scope) | n.a. (out of scope) | n.a. (out of scope) | n.a. (out of scope) |
| 11 Theme editor | Slot swatches / flags | press; double press → picker | none | `W5ThemeMouse: W5: press on theorem selects token.keyword (Ln 25)`; `W5ThemeMouse: W5: double press opens its fg picker` | `86_theme_mouse` | `theme_mouse` | none |
| 11 Theme editor | Slot action row `[fg…] [fg=dflt] [bg…] [bg=dflt] [B][I][U][R]` | press | none | `W5ThemeMouse: W5: [fg…] opens the fg picker`; `W5ThemeMouse: W5: [B][I][U][R] toggle` | none | `theme_mouse` | none |
| 11 Theme editor | Picker | hue strip, grid, `◂ ▸`, `[OK] [Cancel] [Default]`, `✓ ✗` | none | `W5ThemeMouse: W5: press ▸ of B → +1`; `W5ThemeMouse: W5: [OK] → kept, closed`; `W5ThemeMouse: W5: [Cancel] → orig restored, closed` | `86_theme_mouse` | `theme_mouse` | none |
| 11 Theme editor | Slot list / picker | wheel | none | `W5ThemeMouse: W5: wheel ×3 over the list moves its first row, keeps Ln`; `W5ThemeMouse: W5: wheel down on a hue cell → hue −15` | `86_theme_mouse` | `theme_mouse` | none |
| 11 Theme editor | `[Save] [Reset] [Light+]`, tab `×` | press | none | `W5ThemeMouse: script: [Reset]`; `W5ThemeMouse: script: the × closes the theme tab` | none | `theme_mouse` | none |
| 11 Theme editor | Dark 16 / Custom / Color Theme | by mouse | `Unit: color theme pick` | `P1PickMouse: P1 script: the Color Theme pick, Light+ under its cell`; `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command` | none | `quickpick_mouse` | none |
| 12 Scrollbars | Editor thumb | present, drag, track paging, hidden when the text fits | none | `M2Mouse: M2 state: a press on the thumb starts the drag (grab 1)`; `M2Mouse: M2 state: a press above the thumb pages up`; `M2Mouse: M2 script: the thumb drag scrolls scroll.lean to line 93` | n.a. (no scrollbars in the terminal, decision 5) | `targets_mouse`; pending (V3) | none |
| 12 Scrollbars | Tree thumb | when the tree overflows | none | `M2Mouse: M2 tree: 61 rows overflow the sidebar: a thumb; a press below it pages the tree (clamped to the end)` | n.a. (no scrollbars in the terminal, decision 5) | pending (V3) | none |
| 12 Scrollbars | Infoview thumb | when the infoview overflows | none | `M2Mouse: M2 infoview: a track on its last column, body rows` | n.a. (no scrollbars in the terminal, decision 5) | pending (V3) | none |
| 12 Scrollbars | Panel / terminal thumb | when the panel overflows | none | `M2Mouse: M2 panel: the Build tab's output has a thumb (at the tail); a press above pages up`; `F3Round4: F3 QA7-307 40×13 GUI: the panel shows` | n.a. (no scrollbars in the terminal, decision 5) | pending (V3) | none |
| 12 Scrollbars | Quick pick, Key Reference, hover, completion, tab strip, theme list | wheel | none | `P1PickMouse: P1 wheel: down scrolls by 3, sel visible`; `M1Dialogs: M1 help: wheel scrolls 3 rows, back up, clamped`; `M1Dialogs: M1 completion: wheel scrolls one row (sel kept in view), clamped` | `92_dialogs_mouse`; `78_quickpick_mouse` | `dialogs_mouse`; `quickpick_mouse`; pending (V3) | none |
| 12 Scrollbars | Split: the other group | its own scrollbar | none | `F3Round4: F3 QA7-311 the other group holds scroll.lean (200 lines)`; `F3Round4: F3 QA7-311 a track on the other group's text (its last column, the text rows)` | n.a. (no scrollbars in the terminal, decision 5) | pending (V3) | none |
| Commands | Every command without a menu entry | reachable from a menu | none | `M3Menus: M3 coverage: every Command is in a menu or a context menu, or on the exemption list`; `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command` | `94_tui_menus` | `menus_mouse` | none |
| Deferred list | macOS menu bar, real clicks; `mac-menu-check.sh` | real pointer on the bar | none | `U3Menus: encode: one line per entry, ids are indices, natives name their selector`; `T1Coverage: T1 menus: every menu-bar entry's id round-trips to its command` | n.a. (the macOS menu bar) | n.a. (a real pointer on the bar is not scriptable) | `scripts/mac-menu-check.sh`; VERIFY V 1, V 12b |
| Deferred list | `≡` submenu switching | pointer resting on a parent row | none | `M3Menus: M3 motion over the parent's Git row (GUI pointer) switches too`; `M3Menus: M3 a press on the parent's Git row: the Git submenu (parent sel 5)` | none | none | VERIFY V 12a |
| Deferred list | Hand pointer | over links, buttons, thumbs, marks, `‹ ›`, `[+] [⟳]`, `≡`, status items | none | `M2Mouse: M2 pointer: a hand over the thumb, default over the track, I-beam left of it`; `M2Mouse: M2 pointer: a hand over the gutter marks`; `M2Mouse: M2 pointer: a hand over the status items (GUI bar)` | n.a. (no pointer shapes in the terminal) | none | VERIFY addendum (R) |
| Deferred list | Web window content | KaTeX math, d3 graph, the `◀ ▶ ⟳ Lean` strip as a picture | none | `B3Web: B3 stub: Open URL in Web View → web open https://example.org/` | none | `web_view_mouse`; pending (B7/B8) | VERIFY V 5f-5l, addendum (R) |
| Context menu | Editor text or gutter, right press / Shift-F10 | items: Cut, Copy, Paste, Go to Definition, Show Hover, Find All References, Rename Symbol, Open Documentation (B4), Quick Fix…, Toggle Line Comment, Open Preview, Open Preview to the Side (C2), Select All | `Unit: U2 identifier menu`; `Unit: U2 read-only text menu (QA6-113)` | `B4Docs: B4 context menu: Open Documentation over an identifier only` | `51_context_menu` | none | none |
| Context menu | Gutter git bar, left press (M2) | items: Show diff, Revert hunk, Diff with HEAD | none | `M2Mouse: M2 gutter: a press on a git bar opens the hunk menu`; `M2Mouse: M2 hunk: Show diff summarises the hunk` | none | none | VERIFY V 7e |
| Context menu | File tree row, right press (M2, W1) | items: Open (folder: Open / Close Folder), Open as Workspace (folders only), New File…, New Folder…, Rename…, Delete…, Reveal in Sidebar, Copy Path, Refresh (F5) | none | `M2Mouse: M2 tree: the row menu has New File… / New Folder… / Rename… / Delete…`; `W1Welcome: W1 tree context menu: a folder row has Open as Workspace, a file row not` | `93_mouse_targets`; `51_context_menu` | `targets_mouse` | none |
| Context menu | File tree below the last row | items: New File…, New Folder…, Refresh | none | `M2Mouse: M2 tree: the empty-sidebar menu offers New File… / New Folder… at the root` | none | none | none |
| Context menu | Tab, right press | items: Close, Close Others, Save, Open Preview, Open Preview to the Side, Open to the Side, Move to Other Group, Copy Path, Reveal in Sidebar, Revert, Diff with HEAD, Compare With… | none | `M2Mouse: M2 tabs: the tab menu gains Copy Path`; `C4Split: tab menu: Open to the Side, Move to Other Group (C4)`; `C2Markdown: tab menu: Open Preview to the Side (C2)` | `51_context_menu` | `split_mouse`; pending (V3) | none |
| Context menu | Panel list row (Problems, References, Search, Audit, Work Queue, Sorries) | items: Jump (Enter), Hide Panel | none | `M2Mouse: M2 panel: one click on a Problems row jumps` | none | none | none |
| Context menu | Panel header, Build or Scratchpad tab, below the last row | items: Hide Panel | none | `M3Menus: M3 panel menu: Esc closes it` | none | none | none |
| Context menu | Terminal tab (body or header) | items: Copy, Paste, Kill Shell, Hide Panel | `Unit: T3: context menu has Kill Shell` | none | none | none | none |
| Context menu | Infoview | items: Pin / Unpin, Toggle Infoview | none | none | `60_infoview_mouse` | none | none |
| Context menu | Command bar centre box, right press (W/P1); also a right press on an anchored quick pick's input row | items: Command Palette…, Go to File…, Go to Symbol…, Go to Line… | none | `P1PickMouse: P1 script: the bar menu's Command Palette… row`; `P1PickMouse: P1 right press: palette menu` | none | `quickpick_mouse`; pending (V3) | none |
| Context menu | Inside the command palette, right press (W3) | items: Clear recently used, Forget "‹title›", Close (Esc) | none | `W3Mru: W3 right press on an MRU row: Clear recently used`; `W3Mru: W3 right press on another row: Clear recently used, Close`; `W3Mru: W3 Forget row: the key is gone, the palette reopened` | none | `palette_mru_mouse` | none |
| Context menu | `≡` button, left press (M3) | items: File, Edit, View, Go, Lean, Git, Blueprint, Terminal, each opening its items (table above) beside it | none | `M3Menus: M3 ≡ press: the menu names on rows 1..8 at x 6, width 11, from the bar`; `M3Menus: M3 ≡ while open: closes` | `94_tui_menus` | `menus_mouse`; pending (V3) | none |
| Context menu | Status bar, right press (M3, F-3) | items: Menu ▸, Problems, Build, Terminal, Search, Audit, Work Queue, Sorries, Scratchpad, Key Reference | none | `M3Menus: M3 status right press (TUI, plain bar, at 9): Problems / Build / Terminal / Search / Audit / Work Queue / Sorries / Scratchpad / Key Reference above the bar`; `M3Menus: M3 panel menu: Problems shows the panel on its tab` | `94_tui_menus` | `menus_mouse`; pending (V3) | none |
| Context menu | Status `⑂ branch`, left press (M2) | items: Commit…, Stash, Diff with HEAD, Refresh | none | `M2Mouse: M2 status: the branch opens the git menu`; `M2Mouse: M2 status: Refresh from the git menu` | none | pending (V3) | VERIFY V 7b |
| Context menu | Status kernel / check label, left press (M2) | items: the two labels in full (rows that only close the menu), Restart Engine, Build Project | none | `M2Mouse: M2 status: the kernel item opens the kernel menu` | none | pending (V3) | none |
| Context menu | Status file name, left press (M2) | items: Reveal in Sidebar, Copy Path, Revert | none | `M2Mouse: M2 status: the file name opens its menu`; `M2Mouse: M2 status: Copy Path from the file menu` | `93_mouse_targets` | `targets_mouse`; pending (V3) | none |
| Context menu | Breadcrumbs file segment, left press (M2) | items: Reveal in Sidebar, Copy Path, then up to 12 sibling files of its directory | none | `M2Mouse: M2 breadcrumbs: the file segment opens the file menu with the siblings`; `M2Mouse: M2 script: the crumb menu lists the siblings` | none | `targets_mouse`; pending (V3) | none |
| Context menu | Message line, find bar, borders, the rest of the command bar | (none) | n.a. (no menu) | n.a. (no menu) | n.a. (no menu) | n.a. (no menu) | n.a. |

## Settings and environment

| Setting | Kind | unit | stub | pty | gui script | real QA |
|---|---|---|---|---|---|---|
| `version` | config | none | `U9Bounds: U9 config: round trip` | none | none | none |
| `sidebarWidth` | config | none | `U9Bounds: U9 config: round trip`; `U9Bounds: U9 drag: sidebar border 28 -> 34` | `T1_config_panes` | none | none |
| `infoWidth` | config | none | `F4Fixes: QA6-406: the clamped config is written back`; `U9Bounds: U9 drag: infoview border 40 -> 30` | none | none | none |
| `panelRows` | config | none | `U9Bounds: U9 drag: panel header -> 5 rows`; `U9Bounds: U9 config: round trip` | none | none | none |
| `sidebar` | config | none | `U9Bounds: U9 config: round trip` | `T1_config_panes` | none | none |
| `infoview` | config | none | `F4Fixes: QA6-408: a user toggle is saved`; `F4Fixes: QA6-408: …which is not saved as on` | none | none | none |
| `chrome` | config | `Unit: U8 chromeOn: env wins, then config, then the shell` | none | none | none | none |
| `splitWidth` | config | none | `C4Split: uiConfig.splitWidth round trip (C4)`; `T1Coverage: T1 session text: a split session round-trips (splitWidth line kept)` | none | none | none |
| `webFrame` | config | none | `B3Web: B3 UIConfig: webFrame line and round trip`; `B3Web: B3 withConfig: the frame for the next window` | none | none | none |
| `IDEIL_BUILD_TRACE` | env | none | none | none | none | debug trace |
| `IDEIL_CHECKER` | env | none | none | none | none | none |
| `IDEIL_CHROME` | env | `Unit: U8 chromeOn: env wins, then config, then the shell` | `M3Menus: M3 barPrefs: the terminal gets the bar at 100+ columns whatever IDEIL_CHROME says` | `93_mouse_targets`; `73_chrome_tui` | `targets_mouse` | none |
| `IDEIL_CODICONS` | env | none | `V1Pixel: V1 status ops: no Codicons → the glyphs stay text` | none | none | round 5 V1: the Codicons font path (`off`: none; default: the bundle's `Resources/codicon.ttf`, else `vendor/codicons/codicon.ttf`); `docs/decisions/WP5-V1-pixel-chrome.md` |
| `IDEIL_COLORS` | env | none | none | `29_highlight_colours`; `QA3_truecolor_env`; `62_theme_light` | none | none |
| `IDEIL_COMMAND_BAR` | env | none | `M3Menus: M3 barPrefs: the terminal gets the bar at 100+ columns whatever IDEIL_CHROME says`; `M3Menus: M3 pty: the scenario runs at the defaults (unenv IDEIL_COMMAND_BAR) and reads the ≡ row` | `94_tui_menus`; `64_boundaries` | none | none |
| `IDEIL_CONFIG` | env | none | `F4Fixes: QA6-407: config failure names IDEIL_CONFIG's path` | `82_palette_mru`; `T1_config_panes` | `palette_mru_mouse` | none |
| `IDEIL_DEBOUNCE_MS` | env | none | none | `test_engine_ui.py::test_type_error_then_fix` | none | test hook (the pty harness sets it) |
| `IDEIL_DOCS_BASE` | env | none | `B4Docs: B4 docsBase (IDEIL_DOCS_BASE) replaces the site` | none | `open_docs_mouse` | none |
| `IDEIL_ELAB_ASYNC` | env | none | none | none | none | none |
| `IDEIL_EMBEDDED_MAX_IMPORTS` | env | none | none | none | none | none |
| `IDEIL_EMBEDDED_MAX_LINES` | env | none | none | `test_crash.py::test_line_guard_uses_external` | none | none |
| `IDEIL_ENGINE` | env | none | none | `46_supervised_default`; `47_supervised_worker_crash`; `test_engine_ui.py::test_goals_pane` | none | none |
| `IDEIL_ERROR_LENS` | env | none | none | `65_progress_lens` | none | none |
| `IDEIL_EVAL_GUARD` | env | none | none | `test_crash.py::test_eval_guard_uses_external`; `test_crash.py::test_eval_guard_default_warns` | none | none |
| `IDEIL_FAULT` | env | `Engine: QA6-102: a worker without hello is reported (label)` | none | none | none | test hook |
| `IDEIL_FAULT_HANG_MS` | env | `Engine: QA6-102: a worker without hello is reported (label)` | none | none | none | test hook |
| `IDEIL_GIT` | env | `Unit: U6: disabled (IDEIL_GIT=off) -> no git jobs` | none | `68_git_marks`; `T1_git_stash_refresh` | none | none |
| `IDEIL_GUI_DEMO` | env | none | `GuiFeatures: demo: quits through close + confirm`; `GuiFeatures: demo: zoom in and out reload the font` | none | none | test hook |
| `IDEIL_GUI_FONT` | env | none | none | none | none | none |
| `IDEIL_GUI_NO_DIALOGS` | env | none | `W1Welcome: W1 stub: no dialogs → the path prompt` | none | `welcome_mouse` | test hook |
| `IDEIL_GUI_QUIT_MS` | env | none | none | none | none | test hook; `scripts/mac-menu-check.sh` |
| `IDEIL_GUI_SCRIPT` | env | none | none | none | `qa_smoke`; `targets_mouse` | test hook |
| `IDEIL_GUI_SHOT` | env | none | none | none | `qa_smoke` | test hook |
| `IDEIL_GUI_SHOT_CANVAS` | env | none | none | none | none | test hook |
| `IDEIL_GUI_SHOT_DIR` | env | none | none | none | `qa_smoke` | test hook |
| `IDEIL_GUI_SHOT_MS` | env | none | none | none | none | test hook |
| `IDEIL_GUI_SIZE` | env | none | none | none | `targets_mouse` | test hook (gui-drive.sh sets the window size) |
| `IDEIL_GUI_STDERR` | env | none | none | none | none | test hook |
| `IDEIL_INFOVIEW_AUTO` | env | none | none | `35_infoview_sections`; `67_goal_hover` | `goal_hover`; `infoview_click`; `targets_mouse` | none |
| `IDEIL_INTERP` | env | none | none | `test_interp.py::test_interp_line`; `test_interp.py::test_interp_off` | none | none |
| `IDEIL_INTERP_DEBUG` | env | none | none | none | none | none |
| `IDEIL_KERNEL` | env | none | none | `test_kernel.py::test_kernel_flag`; `test_kernel.py::test_kernel_skip` | none | none |
| `IDEIL_NO_ALT_SCREEN` | env | none | none | none | none | none |
| `IDEIL_NO_MOUSE` | env | none | none | none | none | none |
| `IDEIL_OPEN_URL` | env | none | none | `test_b1.py::test_build_cancel_serve_open_stop` | `blueprint_build_mouse` | test hook |
| `IDEIL_PX_CHROME` | env | none | `V1Pixel: V1 status ops: none without pixel geometry` | none | none | round 5 V1: `off` restores the cell status bar (pixel chrome off); `docs/decisions/WP5-V1-pixel-chrome.md` |
| `IDEIL_RECENT` | env | none | none | none | none | test hook (the harnesses set it to off) |
| `IDEIL_RECOVERY` | env | none | none | `test_crash.py::test_clean_buffer_writes_no_recovery`; `test_crash.py::test_sigterm_restores_tty_and_recovers` | none | none |
| `IDEIL_SCRATCH_HISTORY` | env | none | none | `test_b6.py::test_eval_check_history_clear_esc` | `scratchpad_mouse` | none |
| `IDEIL_SCRATCH_RSS_MB` | env | `Engine: QA7-311: IDEIL_SCRATCH_RSS_MB default` | none | none | none | none |
| `IDEIL_SCRATCH_RSS_POLL_MS` | env | none | none | none | none | none |
| `IDEIL_SESSION` | env | none | none | `84_session_restore`; `test_fvr4.py::test_qa7_501_other_spelling_restores_the_tabs` | `session_mouse_1`; `session_mouse_2` | none |
| `IDEIL_SHELL` | env | none | none | `61_terminal_echo`; `63_terminal_focus_keys` | none | none |
| `IDEIL_SHELL_ARGS` | env | none | none | `61_terminal_echo`; `62_terminal_resize_scroll` | none | none |
| `IDEIL_SPANS_CHECK` | env | none | none | none | none | none |
| `IDEIL_THEME` | env | `Unit: IDEIL_THEME=light start`; `Unit: IDEIL_THEME=off built-in` | `F4Fixes: QA6-407: theme save names IDEIL_THEME's path` | `62_theme_light` | none | none |
| `IDEIL_TOOLCHAIN` | env | none | none | none | none | none |
| `IDEIL_WATCH_THEN_MS` | env | none | none | none | none | none |
| `IDEIL_WEB_TEST_URL` | env | none | `B3Web: B3 prompt: prefilled from IDEIL_WEB_TEST_URL, one row` | none | `web_view_mouse` | test hook |
| `IDEIL_WEB_TRACE` | env | none | none | none | `open_docs_mouse` | test hook |
| `IDEIL_WORKER_EXE` | env | none | none | none | none | none |
| `IDEIL_WORKER_GRACE_MS` | env | none | none | none | none | none |
| `IDEIL_WORKER_GROWTH_MB` | env | none | none | none | none | none |
| `IDEIL_WORKER_HELLO_MS` | env | `Engine: QA6-102: a worker without hello is reported (label)` | none | none | none | none |
| `IDEIL_WORKER_KERNEL_TIMEOUT_MS` | env | none | none | none | none | none |
| `IDEIL_WORKER_MAX_RSS_MB` | env | `Engine: watch: a cap the baseline exceeds only allows growth (IDEIL_WORKER_MAX_RSS_MB=1500)` | none | `test_mathlib.py::test_heavy_low_cap_no_respawn_loop` | none | none |
| `IDEIL_WORKER_RESPAWN_GAP_MS` | env | none | none | none | none | none |
| `IDEIL_WORKER_RESPAWN_ON_HEADER` | env | none | none | none | none | none |
| `IDEIL_WORKER_RSS_FAKE` | env | none | none | none | none | test hook |
| `IDEIL_WORKER_RSS_POLL_MS` | env | none | none | none | none | none |
| `IDEIL_WORKER_STUCK_MS` | env | none | none | none | none | none |
| `~/.config/ideil/config` | file | none | `U9Bounds: U9 config: round trip`; `U9Bounds: U9 config: a quit saves at once` | `T1_config_panes` | none | `scripts/home-leak-check.sh` |
| `~/.config/ideil/recent` | file | `Unit: recent push`; `Unit: quick open recent first` | `W1Welcome: W1 × on a Recent files row forgets it (saveRecent)` | none | none | `scripts/home-leak-check.sh` |
| `~/.config/ideil/projects` | file | none | `W1Welcome: W1 × on a Recent projects row forgets it (saveProjects)`; `W1Welcome: W1 a Recent projects row: setWorkspace (root, recordProject, docSwitched)` | none | `welcome_mouse` | `scripts/home-leak-check.sh` |
| `~/.config/ideil/sessions/` | file | none | `W2Session: W2 saveTo / loadFrom round trip`; `T1Coverage: T1 session restore: the other tabs open, the saved active one last, the split width back` | `84_session_restore` | `session_mouse_1`; `session_mouse_2` | `scripts/home-leak-check.sh` |
| `~/.config/ideil/theme.conf` | file | `Unit: saveTheme job`; `Unit: themeSaved` | `T1Coverage: T1 theme.conf: every preset round-trips through its file text (no line reported)`; `T1Coverage: T1 theme.conf: refused values are reported by 1-based line (blank lines counted), slots kept` | `72_theme_editor` | none | `scripts/home-leak-check.sh` |
| `~/.config/ideil/commands` | file | none | `W3Mru: W3 saveCommandsTo / loadCommandsFrom round trip`; `W3Mru: W3 parseCommands: known keys, no duplicates, at most 10` | `82_palette_mru` | `palette_mru_mouse` | `scripts/home-leak-check.sh` |
| `~/.config/ideil/scratch` | file | none | `B6Scratch: B6 ScratchFile saveTo / loadFrom round trip (directory created), missing → #[]` | `test_b6.py::test_eval_check_history_clear_esc` | `scratchpad_mouse` | `scripts/home-leak-check.sh` |
| `<file>.ideil-recover` | file | `Unit: recovery restore` | none | `F1b_restore_recovery`; `test_crash.py::test_sigterm_restores_tty_and_recovers` | none | none |

## Pending (B7 / B8 / B9 / V1–V3; T1 part 2)

Features the round-5 packages are building or rebuilding while T1 part 1 runs: their tests are
written by those packages and checked into this matrix by T1 part 2 (after B9 and V3). When a
package registers a command, menu entry, key or `IDEIL_*` variable, the coverage gate forces its
row into the sections above; these rows cover the behaviours that are not registry entries.

| Feature | Package | unit | stub | pty | gui script | real QA |
|---|---|---|---|---|---|---|
| Blueprint: Open shows the served site in a web tab (no reader tab) | B7/B8 | pending (B8) | pending (B8) | pending (B8) | pending (B8) | pending (B8) |
| Web tab toolbar: back, forward, reload, URL, Open in Browser, Detach | B8 | pending (B8) | pending (B8) | n.a. (GUI only) | pending (B8) | pending (B8) |
| Web view shown only for the active tab of each visible group; hidden under quick pick, menus, dialogs; follows resize | B8 | pending (B8) | pending (B8) | n.a. (GUI only) | pending (B8) | pending (B8) |
| Web tabs in a split (two web views) | B8 | pending (B8) | pending (B8) | n.a. (GUI only) | pending (B8) | pending (B8) |
| Detach a web tab to its own window, Dock it back (state kept); closing the window closes the tab | B8 | pending (B8) | pending (B8) | n.a. (GUI only) | pending (B8) | pending (B8) |
| Blueprint: Reveal in Blueprint (node of the declaration at the cursor) | B8 | pending (B8) | pending (B8) | pending (B8) | pending (B8) | pending (B8) |
| Jumps from the page: `lean:decl/<Name>`, `lean:source/<path>:<line>:<col>` open the source (other group when split) | B8 | pending (B8) | pending (B8) | pending (B8) | pending (B8) | pending (B8) |
| In-process static server (`Serve.lean`): index, 404, path traversal refused | B8 | pending (B8) | pending (B8) | pending (B8) | pending (B8) | pending (B8) |
| Menu keys with the web view focused (Cmd-W, Cmd-Q, Cmd-, reach IDEIL; Cmd-C/V/A/F reach the page) | B8 | pending (B8) | pending (B8) | n.a. (GUI only) | pending (B8) | pending (B8) |
| Web-view content in scripted shots (`webViewSnapshot` composited) | B8 | pending (B8) | pending (B8) | n.a. (GUI only) | pending (B8) | pending (B8) |
| Terminal `ideil`: Blueprint: Open starts the viewer window (`ideil-gui --viewer`), jumps come back; browser fallback without a window server | B8 | pending (B8) | pending (B8) | pending (B8) | pending (B8) | pending (B8) |
| Open URL in Web View… and Open Documentation open web tabs (the round-4 web window retired) | B8 | pending (B8) | pending (B8) | n.a. (GUI only) | pending (B8) | pending (B8) |
| Blueprint reader tab, HTML tokenizer and native work queue removed (menus, palette, `≡` without leftovers) | B7 | pending (B7) | pending (B7) | pending (B7) | pending (B7) | pending (B7) |
| Freshness: an up-to-date blueprint opens with no `vbp` process | B9 | pending (B9) | pending (B9) | pending (B9) | pending (B9) | pending (B9) |
| Freshness: a stale blueprint opens the existing site at once (`stale: ch. …`), rebuilds in the background, reloads keeping the scroll | B9 | pending (B9) | pending (B9) | pending (B9) | pending (B9) | pending (B9) |
| Freshness: no site yet builds, then opens; `building` status | B9 | pending (B9) | pending (B9) | pending (B9) | pending (B9) | pending (B9) |
| Freshness: per-chapter fingerprints (touching one chapter marks only it stale) | B9 | pending (B9) | pending (B9) | pending (B9) | pending (B9) | pending (B9) |
| Rebuild on save of a blueprint or imported file (debounced; `blueprintAutoRebuild`) | B9 | pending (B9) | pending (B9) | pending (B9) | pending (B9) | pending (B9) |
| Blueprint cache files under `IDEIL_BLUEPRINT_CACHE` / `~/Library/Caches/ideil/blueprint` (home-leak clean) | B9 | pending (B9) | pending (B9) | pending (B9) | pending (B9) | pending (B9) |
| Pixel chrome primitives (UI text, rects, icons) and `PxLayout` invariants (1280×800, 1920×1200, HiDPI 200 %) | V1 | pending (V1) | pending (V1) | n.a. (GUI only) | pending (V1) | pending (V1) |
| Editor font Menlo 12 / 18 and zoom in 1 pt steps (T1 part 1 asserts only zoom directions and limits) | V1 | pending (V1) | pending (V1) | n.a. (GUI only) | pending (V1) | pending (V1) |
| Dark 2026 default theme and its presets | V2 | pending (V2) | pending (V2) | pending (V2) | pending (V2) | pending (V2) |
| Tab strip: always visible, dirty dot ↔ × on hover, file icons, min/max widths, overflow scroll + `…` menu, per-group strips | V3 | pending (V3) | pending (V3) | pending (V3) | pending (V3) | pending (V3) |
| Activity bar (Explorer, Search, Source Control, Blueprint, Settings; badges) | V3 | pending (V3) | pending (V3) | n.a. (GUI only) | pending (V3) | pending (V3) |
| Sidebar view title and collapsible section headers; breadcrumbs with icons | V3 | pending (V3) | pending (V3) | n.a. (GUI only) | pending (V3) | pending (V3) |
| Panel header (uppercase tabs, active underline, actions); status bar items with icons and hover | V3 | pending (V3) | pending (V3) | n.a. (GUI only) | pending (V3) | pending (V3) |
| Quick pick and in-window context menus (rounded, shadow, key hints); notifications (toasts); split sashes; focus borders; overlay scrollbars | V3 | pending (V3) | pending (V3) | n.a. (GUI only) | pending (V3) | pending (V3) |
| Golden-image comparison of the chrome regions in `gui-regress.sh` (±8 per channel, ≤ 0.5 % pixels; `--update-goldens`) | T1 part 2 | n.a. (pixels) | n.a. (pixels) | n.a. (pixels) | pending (V3) | pending (V4) |
