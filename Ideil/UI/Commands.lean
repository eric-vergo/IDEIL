/-!
# Commands (WP2-P1)

The closed list of editor commands. Every key binding (`Ideil.UI.KeyMap`), the command palette
and the key reference name a `Command`; what a command does is `Command.run`
(`Ideil/UI/Run.lean`, which tries the handlers of `Ideil/UI/RunCore.lean` and of the later
packages in turn). This file has no dependencies so that `State` can mention commands
(`QuickPick.Mode.input`'s `onAccept`).
-/

namespace Ideil.UI

inductive Command where
  | save | quit | undo | redo | redraw | restartEngine | build
  | cut | copy | paste | selectAll
  | find | findReplace | findNext | findPrev | replaceOne | replaceAll
  | gotoLine | palette | quickOpen | outline | help
  | toggleComment | duplicateLine | moveLineUp | moveLineDown
  | wordLeft | wordRight | deleteWordLeft | deleteWordRight
  | nextDiag | prevDiag | problems | toggleSidebar | focusNext | toggleInfoview | pinInfoview
  | gotoDefinition | back | forward | hover | references | rename | completion
  | newFile | closeTab | nextTab | prevTab
  | revealInSidebar | refreshTree | zoomIn | zoomOut | zoomReset | toggleAbbrev
  /- WP2-P1 additions (docs/decisions/WP2-P1-keymap.md): `Cmd.saveAll` (WP2-C) needed a
  command, Shift-F6 cycles the focus backwards, Ctrl-Shift-Left/Right change the sidebar width. -/
  | saveAll | focusPrev | sidebarNarrower | sidebarWider
  /-- F1b: replace the buffer with its crash-recovery copy `<file>.ideil-recover`. -/
  | restoreRecovery
  /-- WP3-U2: the context menu at the cursor (Shift-F10), close the other tabs, copy the active
  file's path. -/
  | contextMenu | closeOtherTabs | copyPath
  /-- WP3-U10a: the Color Theme quick pick, save the theme file, the presets (Dark+ is the
  shell's own variant, `State.darkPreset`), the theme file's spec. -/
  | colorTheme | saveTheme | resetThemeDark | themeLight | themeDark16 | themeCustom
  /-- WP3-T3: show / hide (and focus) the terminal panel; kill its shell. -/
  | toggleTerminal | killTerminal
  /-- F-1 (QA6-110): the infoview's width from the keyboard (Ctrl-Alt-Left / Right). -/
  | infoviewWider | infoviewNarrower
  /-- WP3-U4: show / hide the error lens (palette only). -/
  | toggleErrorLens
  /-- Round 5 F-3 (QA8-319): View: Toggle Panel (VS Code's Cmd-J): hide the panel, or show it on its tab. -/
  | togglePanel
  /-- Round 5 F-3 (QA8-304): the activity bar gear's Manage menu, beside the gear (VS Code's). -/
  | manageMenu
  /-- WP3-U5: project-wide search and replace (the panel's Search tab). -/
  | findInFiles | replaceInFiles
  /-- WP3-U6: git (palette only). -/
  | gitCommit | gitStash | gitRefresh
  /-- WP3-U7: the side-by-side diff against HEAD / another file, the Comparator audit. -/
  | gitDiffHead | compareWith | comparatorAudit
  /-- WP3-U10b: the theme editor tab; reset the theme to the shell's Dark+ (from the editor). -/
  | openThemeEditor | resetTheme
  /-- E3: the code actions of the cursor line (Alt-Enter; GUI Ctrl-. / Cmd-.). -/
  | quickFix
  /-- F (QA6-502): reload the active file from disk, dropping its changes. -/
  | revertFile
  /-- WP4-W1: Open Folder / Open File (native dialog, else the path prompt), the recent
  projects and files, the Welcome tab, close the workspace folder; `acceptPathPick` is the path
  prompt's Enter (palette-hidden, `hidden`). -/
  | openFolder | openFileDialog | openRecent | showWelcome | closeWorkspace | acceptPathPick
  /-- Round 4 C3: an image tab's zoom: fit to the area, 1:1. -/
  | imageFit | imageActual
  /-- Round 4 C1: the language pick (`RunLang`); `setLanguage n` is its accept (the language's
  `Lang.name`; not in the palette). -/
  | changeLanguage | setLanguage (name : String)
  /-- Round 4 W3: forget the palette's recently used commands (`State.commandMru`). -/
  | clearCommandMru
  /-- Round 4 C2: the Markdown preview of the active Markdown tab (`RunMarkdown`). -/
  | mdPreview | mdPreviewSide
  /-- Round 4 C4: the split editor (`RunSplit`): split right, join, focus a group, move the
  active tab to the other group, open the active tab to the side. -/
  | splitEditor | joinEditors | focusGroup1 | focusGroup2 | focusOtherGroup | moveTabToOther | openToSide
  /-- Round 4 W2: reopen the tabs of the current folder's session (`RunSession`). -/
  | restoreSession
  /-- Round 4 B3: the GUI's web window (`RunWeb`): a URL prompt that opens it, close it. -/
  | openUrlInWebView | closeWebView
  /-- Round 4 B1: the Verso blueprint (`RunBlueprint`): build, build and serve, stop the server,
  open (the reader tab, B2), open the served site in the web window (B3) or the browser; cancel
  the running build. -/
  | blueprintBuild | blueprintServe | blueprintStop | blueprintOpen | blueprintOpenWeb
  | blueprintOpenBrowser | buildCancel
  -- B4 begin
  /-- Round 4 B4: the hosted documentation page of the identifier at the cursor (`RunDocs`). -/
  | openDocs
  -- B4 end
  -- B6 begin
  /-- Round 4 B6: the scratchpad panel (`RunScratch`): show it, run / clear / pick from the history
  (the panel's `[Run] [Clear] [History]` buttons); `scratchFill t` is the history pick's accept
  (puts `t` in the input; not in the palette). -/
  | scratchpad | scratchRun | scratchClear | scratchHistory | scratchFill (text : String)
  -- B6 end
  -- M1 begin
  /-- Round 4 M1: the find bar's `[Aa]` (match case on / off / smart; Alt-C in the bar). -/
  | findToggleCase
  -- M1 end
  -- M2 begin
  /-- Round 4 M2: the Explorer's New File… / New Folder… / Rename… / Delete… (the selected tree row,
  else the active file; `RunTreeOps`); `treeOpAccept` is the name prompt's Enter (hidden). -/
  | treeNewFile | treeNewFolder | treeRename | treeDelete | treeOpAccept
  /-- Round 4 M2: the panel header's `[+]` (a fresh shell) and `[⟳]` on the Search tab (the last
  search again). -/
  | newTerminal | searchAgain
  -- M2 end
  -- B5 begin
  /-- Round 4 B5: `blueprintWorkQueue` (round 5 B7: "Blueprint: Ready to Prove", the site's own
  page in the web tab; round 4's panel queue is gone) and the project-wide sorry tracker (the
  Sorries tab; the command re-scans, so it is also its `[Refresh]`). -/
  | blueprintWorkQueue | sorryTracker
  -- B5 end
  -- M3 begin
  /-- Round 4 M3: show / hide the GUI scrollbars (`ChromePrefs.scrollbars`; View menu). -/
  | toggleScrollbars
  -- M3 end
  -- B8 begin
  /-- Round 5 B8: web tabs (`RunWebTab`): move the active web page into its own window / dock the
  last one back; `blueprintReveal`: the blueprint node of the declaration at the cursor
  (`RunWebJump`). -/
  | webDetach | webDock | blueprintReveal
  -- B8 end
  -- V2 begin
  /-- Round 5 V2: the other VS Code presets (`resetThemeDark` is the built-in default: Dark 2026
  in the GUI and on a truecolour terminal). -/
  | themeDarkPlus | themeDarkModern | themeLight2026
  -- V2 end
  -- B9 begin
  /-- Round 5 B9: build the blueprint whatever its fingerprint says (`RunBlueprintFresh`);
  turn rebuild-on-save (the `blueprintAutoRebuild` setting) on or off. -/
  | blueprintRebuildForce | blueprintAutoRebuildToggle
  -- B9 end
  -- A3 begin
  /-- Round 6 A3: the find bar's `[ab]` (whole word) and `[.*]` (regular expression); the same
  three toggles for Find in Files (the Search tab's header; the search runs again). -/
  | findToggleWord | findToggleRegex | searchToggleCase | searchToggleWord | searchToggleRegex
  -- A3 end
  -- math preview begin
  /-- Turn the inline math preview (the `mathPreview` setting) on or off. -/
  | toggleMathPreview
  -- math preview end
  -- D1 begin
  /-- The Help menu: the IDEiL manual in a web tab (`RunHelp`; the terminal: the standalone viewer,
  else the browser), and the product line with the version. The key reference is `help`
  (`helpKeys`). -/
  | helpDocs | helpAbout
  -- D1 end
deriving Repr, BEq, Inhabited

namespace Command

/-- Every command, in palette order (the order of the inductive). -/
def all : Array Command := #[
  save, quit, undo, redo, redraw, restartEngine, build,
  cut, copy, paste, selectAll,
  find, findReplace, findNext, findPrev, replaceOne, replaceAll,
  gotoLine, palette, quickOpen, outline, help,
  toggleComment, duplicateLine, moveLineUp, moveLineDown,
  wordLeft, wordRight, deleteWordLeft, deleteWordRight,
  nextDiag, prevDiag, problems, toggleSidebar, focusNext, toggleInfoview, pinInfoview,
  gotoDefinition, back, forward, hover, references, rename, completion,
  newFile, closeTab, nextTab, prevTab,
  revealInSidebar, refreshTree, zoomIn, zoomOut, zoomReset, toggleAbbrev,
  saveAll, focusPrev, sidebarNarrower, sidebarWider, restoreRecovery,
  contextMenu, closeOtherTabs, copyPath,
  colorTheme, saveTheme, resetThemeDark, themeLight, themeDark16, themeCustom,
  toggleTerminal, killTerminal,  -- WP3-T3
  infoviewWider, infoviewNarrower,  -- F-1
  toggleErrorLens,  -- WP3-U4
  togglePanel, manageMenu,  -- round 5 F-3
  findInFiles, replaceInFiles,  -- WP3-U5
  gitCommit, gitStash, gitRefresh,  -- WP3-U6
  gitDiffHead, compareWith, comparatorAudit,  -- WP3-U7
  openThemeEditor, resetTheme,  -- WP3-U10b
  quickFix,  -- E3
  revertFile,  -- F (QA6-502)
  openFolder, openFileDialog, openRecent, showWelcome, closeWorkspace, acceptPathPick,  -- WP4-W1
  imageFit, imageActual,  -- round 4 C3
  changeLanguage,  -- round 4 C1
  clearCommandMru,  -- round 4 W3
  mdPreview, mdPreviewSide,  -- round 4 C2
  splitEditor, joinEditors, focusGroup1, focusGroup2, focusOtherGroup, moveTabToOther, openToSide,  -- round 4 C4
  restoreSession,  -- round 4 W2
  openUrlInWebView, closeWebView,  -- round 4 B3
  blueprintBuild, blueprintServe, blueprintStop, blueprintOpen, blueprintOpenWeb, blueprintOpenBrowser, buildCancel,  -- round 4 B1
  openDocs,  -- round 4 B4
  scratchpad, scratchRun, scratchClear, scratchHistory,  -- round 4 B6
  findToggleCase,  -- round 4 M1
  treeNewFile, treeNewFolder, treeRename, treeDelete, treeOpAccept, newTerminal, searchAgain,  -- round 4 M2
  blueprintWorkQueue, sorryTracker,  -- round 4 B5
  toggleScrollbars,  -- round 4 M3
  webDetach, webDock, blueprintReveal,  -- round 5 B8
  themeDarkPlus, themeDarkModern, themeLight2026,  -- round 5 V2
  blueprintRebuildForce, blueprintAutoRebuildToggle,  -- round 5 B9
  findToggleWord, findToggleRegex, searchToggleCase, searchToggleWord, searchToggleRegex,  -- A3
  toggleMathPreview,
  helpDocs, helpAbout]  -- D1

/-- F1b (QA5-10): commands only the GUI shell can carry out (the palette hides them in the
terminal). -/
def guiOnly : Command → Bool
  | zoomIn | zoomOut | zoomReset => true
  | openUrlInWebView | closeWebView => true  -- round 4 B3
  | blueprintOpenWeb => true  -- round 4 B1
  | toggleScrollbars => true  -- round 4 M3: the terminal draws no scrollbars
  | webDetach | webDock => true  -- round 5 B8: web tabs are GUI only
  | manageMenu => true  -- round 5 F-3: the activity bar's gear
  | _ => false

/-- WP4-W1: commands the palette never lists (internal steps of a prompt). -/
def hidden : Command → Bool
  | acceptPathPick => true
  | setLanguage _ => true  -- round 4 W3: a pick's accept (C1), never in the palette or its MRU
  | scratchFill _ => true  -- round 4 B6: the history pick's accept
  | treeOpAccept => true  -- round 4 M2: the name prompt's accept
  | _ => false

/-- Palette and key-reference title. -/
def title : Command → String
  | save => "File: Save"
  | quit => "Quit"
  | undo => "Undo"
  | redo => "Redo"
  | redraw => "Redraw Screen"
  | restartEngine => "Lean: Restart Engine"
  | build => "Lean: Build Project (lake build)"
  | cut => "Cut"
  | copy => "Copy"
  | paste => "Paste"
  | selectAll => "Select All"
  | find => "Find"
  | findReplace => "Replace"
  | findNext => "Find Next"
  | findPrev => "Find Previous"
  | replaceOne => "Replace One"
  | replaceAll => "Replace All"
  | gotoLine => "Go to Line…"
  | palette => "Show All Commands"
  | quickOpen => "Go to File…"
  | outline => "Go to Symbol in File…"
  | help => "Help: Key Reference"
  | toggleComment => "Toggle Line Comment"
  | duplicateLine => "Duplicate Line"
  | moveLineUp => "Move Line Up"
  | moveLineDown => "Move Line Down"
  | wordLeft => "Cursor Word Left"
  | wordRight => "Cursor Word Right"
  | deleteWordLeft => "Delete Word Left"
  | deleteWordRight => "Delete Word Right"
  | nextDiag => "Next Problem"
  | prevDiag => "Previous Problem"
  | problems => "View: Problems"
  | toggleSidebar => "View: Toggle Sidebar"
  | focusNext => "Focus Next Pane"
  | toggleInfoview => "Lean: Toggle Infoview"
  | pinInfoview => "Infoview: Pin/Unpin"
  | gotoDefinition => "Go to Definition"
  | back => "Go Back"
  | forward => "Go Forward"
  | hover => "Show Hover"
  | references => "Find All References"
  | rename => "Rename Symbol"
  | completion => "Trigger Completion"
  | newFile => "File: New File"
  | closeTab => "Close Tab"
  | nextTab => "Next Tab"
  | prevTab => "Previous Tab"
  | revealInSidebar => "Reveal in Sidebar"
  | refreshTree => "Sidebar: Refresh"
  | zoomIn => "View: Zoom In"
  | zoomOut => "View: Zoom Out"
  | zoomReset => "View: Reset Zoom"
  | toggleAbbrev => "Toggle Unicode Abbreviations"
  | saveAll => "File: Save All"
  | focusPrev => "Focus Previous Pane"
  | sidebarNarrower => "Sidebar: Narrower"
  | sidebarWider => "Sidebar: Wider"
  | restoreRecovery => "File: Restore from Recovery Copy"
  | contextMenu => "Show Context Menu"
  | closeOtherTabs => "Close Other Tabs"
  | copyPath => "File: Copy Path"
  | colorTheme => "Preferences: Color Theme…"
  | saveTheme => "Preferences: Save Theme"
  | resetThemeDark => "Preferences: Dark 2026 Theme (Reset)"  -- round 5 V2: the new default
  | themeLight => "Preferences: Light Theme"
  | themeDark16 => "Preferences: Dark 16-Colour Theme"
  | themeCustom => "Preferences: Custom Theme (theme.conf)"
  | toggleTerminal => "View: Toggle Terminal"  -- WP3-T3
  | killTerminal => "Terminal: Kill Shell"
  | infoviewWider => "Infoview: Wider"
  | infoviewNarrower => "Infoview: Narrower"
  | toggleErrorLens => "View: Toggle Error Lens"  -- WP3-U4
  | togglePanel => "View: Toggle Panel"  -- round 5 F-3
  | manageMenu => "Manage…"  -- round 5 F-3
  | findInFiles => "Search: Find in Files…"  -- WP3-U5
  | replaceInFiles => "Search: Replace in Files…"
  | gitCommit => "Git: Commit…"  -- WP3-U6
  | gitStash => "Git: Stash"
  | gitRefresh => "Git: Refresh"
  | gitDiffHead => "Git: Diff with HEAD"  -- WP3-U7
  | compareWith => "Compare: Active File with…"
  | comparatorAudit => "Comparator: Audit Challenge vs Solution"
  | openThemeEditor => "Preferences: Color Theme Editor"  -- WP3-U10b
  | resetTheme => "Preferences: Reset Theme"
  | quickFix => "Quick Fix…"  -- E3
  | revertFile => "File: Revert File"  -- F (QA6-502)
  | openFolder => "File: Open Folder…"  -- WP4-W1
  | openFileDialog => "File: Open File…"
  | openRecent => "File: Open Recent…"
  | showWelcome => "View: Welcome"
  | closeWorkspace => "File: Close Folder"
  | acceptPathPick => "Open Path"
  | imageFit => "Image: Fit to Window"  -- round 4 C3
  | imageActual => "Image: Actual Size"
  | changeLanguage => "Change Language Mode"  -- round 4 C1
  | setLanguage n => s!"Change Language Mode: {n}"
  | clearCommandMru => "Palette: Clear Recently Used"  -- round 4 W3
  | mdPreview => "Markdown: Open Preview"  -- round 4 C2
  | mdPreviewSide => "Markdown: Open Preview to the Side"
  | splitEditor => "View: Split Editor Right"  -- round 4 C4
  | joinEditors => "View: Join Editors"
  | focusGroup1 => "View: Focus First Editor Group"
  | focusGroup2 => "View: Focus Second Editor Group"
  | focusOtherGroup => "View: Focus Other Editor Group"
  | moveTabToOther => "View: Move Tab to Other Group"
  | openToSide => "View: Open to the Side"
  | restoreSession => "View: Reopen Session Tabs"  -- round 4 W2
  | openUrlInWebView => "View: Open URL in Web View…"  -- round 4 B3
  | closeWebView => "View: Close Web View"
  | blueprintBuild => "Blueprint: Build"  -- round 4 B1
  | blueprintServe => "Blueprint: Build and Serve"
  | blueprintStop => "Blueprint: Stop Server"
  | blueprintOpen => "Blueprint: Open"
  | blueprintOpenWeb => "Blueprint: Open in Web View"
  | blueprintOpenBrowser => "Blueprint: Open in Browser"
  | buildCancel => "Build: Cancel"
  | openDocs => "Go: Open Documentation"  -- round 4 B4
  | scratchpad => "Lean: Scratchpad"  -- round 4 B6
  | scratchRun => "Scratchpad: Run"
  | scratchClear => "Scratchpad: Clear"
  | scratchHistory => "Scratchpad: History…"
  | scratchFill t => s!"Scratchpad: Use {t}"
  | findToggleCase => "Find: Toggle Match Case"  -- round 4 M1
  | treeNewFile => "Explorer: New File…"  -- round 4 M2
  | treeNewFolder => "Explorer: New Folder…"
  | treeRename => "Explorer: Rename…"
  | treeDelete => "Explorer: Delete…"
  | treeOpAccept => "Explorer: Accept Name"
  | newTerminal => "Terminal: New Shell"
  | searchAgain => "Search: Run Last Search Again"
  | blueprintWorkQueue => "Blueprint: Ready to Prove"  -- round 4 B5; round 5 B7: the site's page
  | sorryTracker => "Lean: Sorry Tracker"
  | toggleScrollbars => "View: Toggle Scrollbars"  -- round 4 M3
  | webDetach => "View: Move Web Page to New Window"  -- round 5 B8
  | themeDarkPlus => "Preferences: Dark+ Theme"  -- round 5 V2
  | themeDarkModern => "Preferences: Dark Modern Theme"
  | themeLight2026 => "Preferences: Light 2026 Theme"
  | webDock => "View: Dock Web Page"
  | blueprintReveal => "Blueprint: Reveal in Blueprint"
  | blueprintRebuildForce => "Blueprint: Rebuild (force)"  -- round 5 B9
  | blueprintAutoRebuildToggle => "Blueprint: Toggle Rebuild on Save"
  | findToggleWord => "Find: Toggle Whole Word"  -- A3
  | findToggleRegex => "Find: Toggle Regular Expression"
  | searchToggleCase => "Search: Toggle Match Case"
  | searchToggleWord => "Search: Toggle Whole Word"
  | searchToggleRegex => "Search: Toggle Regular Expression"
  | toggleMathPreview => "Lean: Toggle Math Preview"
  | helpDocs => "Help: Documentation"  -- D1
  | helpAbout => "Help: About IDEiL"


/-- Round 4 W3: the command's stable name for `~/.config/ideil/commands`: its constructor name
(`save`, `openThemeEditor`), from `Repr` (`Ideil.UI.Command.save`); a command with arguments
(`setLanguage "Lean 4"`) keeps only its name. Unique over `all` (pinned by a unit test). -/
def key (c : Command) : String :=
  let r := (repr c).pretty
  let head := (r.splitOn " ").headD r
  (head.splitOn ".").getLastD head

/-- Round 4 W3: the command of `key` among `all` (`none`: unknown or not listable). -/
def ofKey? (k : String) : Option Command := all.find? (·.key == k)

/-- Round 4 W3: commands that never enter the recently used list: the ones that carry an
argument (`setLanguage`: a pick's accept, not in `all`), `clearCommandMru` itself, and the
two that would always top the list from the menu bar without being worth repeating (`palette`:
View ▸ Command Palette…; `quit`). W1's `hidden` commands are excluded too. -/
def noMru : Command → Bool
  | setLanguage _ | clearCommandMru | palette | quit => true
  | scratchFill _ | scratchRun | scratchClear | scratchHistory => true  -- round 4 B6: panel buttons, a pick's accept
  | treeOpAccept => true  -- round 4 M2
  | _ => false

/-- The Help menu's Key Reference (the key reference overlay, `Mode.help`): the same command as
`help`, under the Help menu's name. -/
@[match_pattern] abbrev helpKeys : Command := help

/-- The message of a command that has no implementation yet (later packages add them). -/
def notAvailable (c : Command) : String := "Not available yet: " ++ c.title

end Command

end Ideil.UI
