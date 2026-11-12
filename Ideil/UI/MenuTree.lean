/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ContextMenu

/-!
# The menu tree (round 4 M3: menus everywhere)

One table of the command menus, shared by the macOS menu bar (`IdeilGui/Menu.lean` adds the
native `IDEiL` and `Window` menus around it) and by the terminal's `≡` button on the command
bar, which opens the same tree as a two-level context menu (`RunMenu.openMenuBar`: the top level
lists the menu names, a row opens its items beside it). `docs/decisions/WP4-M3-menus.md`.

An entry is a titled command or a separator (`""`); `tuiOnly` entries (Quit, Redraw Screen) are
left out of the macOS bar (its app menu has Quit), GUI-only commands (`Command.guiOnly`: zoom,
the web window) are left out of the terminal's menu, and the terminal's menu drops the
separators (a context menu has no separator rows).
-/

namespace Ideil.UI

/-- One entry of the menu tree: a titled command, or a separator (`title = ""`). -/
structure MenuDef where
  title : String
  cmd : Option Command := none
  /-- Only in the terminal's `≡` menu (the macOS app menu has Quit; Redraw Screen is a terminal
  command). -/
  tuiOnly : Bool := false
deriving Repr, BEq, Inhabited

namespace MenuTree

private def c (title : String) (cmd : Command) : MenuDef := { title, cmd := some cmd }
private def tui (title : String) (cmd : Command) : MenuDef := { title, cmd := some cmd, tuiOnly := true }
private def sep : MenuDef := { title := "" }
private def tuiSep : MenuDef := { title := "", tuiOnly := true }

/-- The command menus, left to right: File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Help. -/
def menus : Array (String × Array MenuDef) := #[
  -- WP4-W1: Open File / Folder / Recent, Close Folder (`Open…` = Go to File… stays in Go); M3: Revert
  -- File, the Explorer group (M2's commands), Copy Path / Reveal in Sidebar, Close Other Tabs, Quit (TUI)
  ("File", #[c "New File" .newFile, c "Open File…" .openFileDialog, c "Open Folder…" .openFolder,
    c "Open Recent…" .openRecent, c "Close Folder" .closeWorkspace, sep,
    c "Save" .save, c "Save All" .saveAll, c "Revert File" .revertFile, sep,
    c "Explorer: New File…" .treeNewFile, c "Explorer: New Folder…" .treeNewFolder,
    c "Explorer: Rename…" .treeRename, c "Explorer: Delete…" .treeDelete, c "Explorer: Refresh" .refreshTree, sep,
    c "Copy Path" .copyPath, c "Reveal in Sidebar" .revealInSidebar, sep,
    c "Restore from Recovery Copy" .restoreRecovery, sep,
    c "Close Tab" .closeTab, c "Close Other Tabs" .closeOtherTabs,
    tuiSep, tui "Quit" .quit]),
  -- M3: Replace One / All, Toggle Match Case (M1), Run Last Search Again (M2), the line commands,
  -- Trigger Completion; Quick Fix… moved to Lean
  ("Edit", #[c "Undo" .undo, c "Redo" .redo, sep,
    c "Cut" .cut, c "Copy" .copy, c "Paste" .paste, c "Select All" .selectAll, sep,
    c "Find" .find, c "Replace" .findReplace, c "Find Next" .findNext, c "Find Previous" .findPrev,
    c "Replace One" .replaceOne, c "Replace All" .replaceAll, c "Find: Toggle Match Case" .findToggleCase,
    c "Find: Toggle Whole Word" .findToggleWord, c "Find: Toggle Regular Expression" .findToggleRegex, sep,  -- A3
    c "Find in Files…" .findInFiles,  -- WP3-U5
    c "Replace in Files…" .replaceInFiles, c "Run Last Search Again" .searchAgain, sep,
    c "Toggle Line Comment" .toggleComment, c "Duplicate Line" .duplicateLine,
    c "Move Line Up" .moveLineUp, c "Move Line Down" .moveLineDown, sep,
    c "Trigger Completion" .completion]),
  -- M3: Pin / Unpin Infoview, Error Lens, Unicode Abbreviations, Scrollbars, the theme group, the image
  -- commands, the split group in full, Redraw Screen (TUI); Build / Cancel Build moved to Lean
  ("View", #[c "Toggle Sidebar" .toggleSidebar, c "Toggle Infoview" .toggleInfoview, c "Toggle Panel" .togglePanel,
    c "Pin / Unpin Infoview" .pinInfoview, c "Problems" .problems, sep,
    c "Command Palette…" .palette, sep,  -- D1: Key Reference moved to Help
    c "Zoom In" .zoomIn, c "Zoom Out" .zoomOut, c "Reset Zoom" .zoomReset, sep,
    c "Error Lens" .toggleErrorLens, c "Unicode Abbreviations" .toggleAbbrev, c "Scrollbars" .toggleScrollbars, sep,
    c "Color Theme…" .colorTheme, c "Color Theme Editor" .openThemeEditor,  -- WP3-U10a/b
    c "Save Theme" .saveTheme, c "Dark 2026 Theme" .resetThemeDark,  -- round 5 V2
    c "Dark Modern Theme" .themeDarkModern, c "Dark+ Theme" .themeDarkPlus, c "Dark Theme (16 Colours)" .themeDark16,
    c "Light+ Theme" .themeLight, c "Light 2026 Theme" .themeLight2026, c "Custom Theme (theme.conf)" .themeCustom, sep,
    c "Change Language Mode…" .changeLanguage,  -- round 4 C1
    c "Markdown: Open Preview" .mdPreview, c "Open Preview to the Side" .mdPreviewSide,  -- round 4 C2
    c "Image: Fit to Window" .imageFit, c "Image: Actual Size" .imageActual, sep,  -- round 4 C3
    c "Welcome" .showWelcome,  -- WP4-W1
    c "Reopen Session Tabs" .restoreSession, sep,  -- round 4 W2
    c "Split Editor Right" .splitEditor,  -- round 4 C4
    c "Join Editors" .joinEditors, c "Focus First Editor Group" .focusGroup1, c "Focus Second Editor Group" .focusGroup2,
    c "Focus Other Editor Group" .focusOtherGroup, c "Move Tab to Other Group" .moveTabToOther, c "Open to the Side" .openToSide, sep,
    c "Open URL in Web View…" .openUrlInWebView, c "Close Web View" .closeWebView,  -- round 4 B3
    c "Move Web Page to New Window" .webDetach, c "Dock Web Page" .webDock,  -- round 5 B8
    tuiSep, tui "Redraw Screen" .redraw]),
  -- M3: Find All References; Git: Diff with HEAD moved to Git
  ("Go", #[c "Go to Definition" .gotoDefinition,
    c "Open Documentation" .openDocs,  -- round 4 B4
    c "Find All References" .references,
    c "Back" .back, c "Forward" .forward, sep,
    c "Go to File…" .quickOpen, c "Go to Line…" .gotoLine, c "Go to Symbol…" .outline, sep,
    c "Next Problem" .nextDiag, c "Previous Problem" .prevDiag, sep,
    c "Next Tab" .nextTab, c "Previous Tab" .prevTab]),
  -- M3: the Lean menu (Build / Cancel Build from View, Quick Fix… from Edit, Scratchpad from Blueprint)
  ("Lean", #[c "Build Project" .build, c "Cancel Build" .buildCancel, c "Restart Engine" .restartEngine, sep,
    c "Quick Fix…" .quickFix, c "Show Hover" .hover, c "Rename Symbol" .rename, sep,
    c "Comparator: Audit" .comparatorAudit, c "Compare With…" .compareWith, sep,
    c "Scratchpad" .scratchpad]),
  -- M3: the Git menu (Diff with HEAD from Go)
  ("Git", #[c "Commit…" .gitCommit, c "Stash" .gitStash, c "Refresh" .gitRefresh, sep,
    c "Diff with HEAD" .gitDiffHead]),
  -- round 4 B1 (B-common): the Blueprint menu; B5 appended Work Queue (round 5 B7: Ready to Prove), Sorry Tracker (B6's Scratchpad: Lean)
  ("Blueprint", #[c "Build" .blueprintBuild, c "Rebuild (force)" .blueprintRebuildForce, c "Build and Serve" .blueprintServe, c "Stop Server" .blueprintStop, sep,
    c "Open" .blueprintOpen, c "Open in Web View" .blueprintOpenWeb, c "Open in Browser" .blueprintOpenBrowser,
    c "Reveal in Blueprint" .blueprintReveal, sep,  -- round 5 B8
    c "Ready to Prove" .blueprintWorkQueue, c "Sorry Tracker" .sorryTracker]),
  -- M3: the Terminal menu
  ("Terminal", #[c "New Shell" .newTerminal, c "Kill Shell" .killTerminal, c "Toggle Terminal" .toggleTerminal]),
  -- D1: the Help menu (the macOS bar puts it after Window, `IdeilGui.Menu.menus`)
  ("Help", #[c "Documentation" .helpDocs, c "Key Reference" .helpKeys, sep, c "About IDEiL" .helpAbout])]

/-- The menu names, in bar order. -/
def names : Array String := menus.map (·.1)

/-- The entries of menu `name` (`#[]` for an unknown name). -/
def entries (name : String) : Array MenuDef := ((menus.find? (·.1 == name)).map (·.2)).getD #[]

/-- The macOS bar's entries of menu `name`: without the `tuiOnly` ones. -/
def guiEntries (name : String) : Array MenuDef := (entries name).filter (!·.tuiOnly)

/-- The terminal's (`≡`) rows of menu `name`: the separators and, in the terminal, the GUI-only
commands dropped; in the GUI (`isGui`) the `tuiOnly` entries dropped. -/
def items (isGui : Bool) (name : String) : Array MenuItem :=
  (entries name).filterMap fun e =>
    match e.cmd with
    | some cmd =>
      if (!isGui && cmd.guiOnly) || (isGui && e.tuiOnly) then none
      else some (ContextMenu.cmdItem isGui cmd e.title)
    | none => none

/-- The `≡` menu's top level: one row per menu, opening it as a submenu. -/
def topItems : Array MenuItem := names.map fun n => { title := n, action := .submenu n }

/-- Every command in the tree (the coverage test's menu side). -/
def commands : Array Command := menus.foldl (fun acc (_, es) => acc ++ es.filterMap (·.cmd)) #[]

end MenuTree

end Ideil.UI
