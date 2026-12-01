/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Theme slots

Each named color role of the design, grouped as the theme editor lists them (`group`). A `ThemeSpec`
(`Ideil/UI/ThemeSpec.lean`) gives each slot a `Style`. `Theme.ofSpec` turns it into the `Theme` with
which the views and the pixel painters draw.

Slots that only carry a color use one component:

* the `bg` of `*Bg` slots, `sidebar`, `tabActiveBg` and `tabInactiveBg` (`bgOnly`);
* the `fg` of the line and edge colors (`borderLine`, `tabUnderline`, `panelEdge`, `findEdge`,
  `abbrevFg`, `msg*`).

The docstring of each constructor tells where its color is drawn. Some VS Code roles are kept for a
complete theme file, although nothing draws them yet ("Not drawn yet.").

The constructor order is the order of `all`, so `index` is the constructor index. A new slot goes at
the end of its group. The VS Code key behind each slot is in `Ideil/UI/ThemeVsCode.lean`. `key` is
the key of the text format (`docs/THEMES.md`).

## Main definitions

* `ThemeSlot`: the slots.
* `ThemeSlot.all`, `group`, `key`, `ofKey?`, `index`: the order of the editor, its headings, and the
  keys of the theme file.
* `ThemeSlot.bgOnly`: the slots whose picker edits the background.
* `ThemeSlot.info` and its parts `tab`, `heading`, `paints`, `surfaces`, `drawnIn`: the metadata of
  the theme designer, read from the painters. `drawn`, `guiOnly` and `terminalOnly` come from them.
-/

namespace Ideil.UI

/-- A named color role of the design (see the module doc). -/
inductive ThemeSlot where
  -- Editor
  /-- The text and background of the editor. These are also the default cell colors and the clear
  color of the GUI. -/
  | editor
  /-- The line numbers in the editor's gutter. -/
  | gutter
  /-- The current line's number in the gutter. -/
  | gutterCurrent
  /-- The background of the current line. The code blocks of the GUI in hovers also use it. -/
  | currentLineBg
  /-- The background of selected text, in the editor and in the GUI's text fields. -/
  | selection
  /-- The background of whitespace at the end of a line (not on the current line). -/
  | trailingWsBg
  /-- The background of the bracket pair around the cursor. -/
  | bracketMatchBg
  /-- The background of find matches in the editor and of matches in the search results. -/
  | findMatchBg
  /-- The background of the current find match. -/
  | findCurrentBg
  /-- A pending unicode abbreviation (`\abc`). Also links in hovers, the welcome page and web tabs.
  -/
  | abbrevFg
  /-- The indent guides (`│`) in the editor and the file tree. -/
  | indentGuide
  /-- The outline of the current line in the GUI when nothing is selected, and the theme gives the
  line no background (`editor.lineHighlightBorder`). -/
  | currentLineBorder
  /-- The indent guide of the block around the cursor (`editorIndentGuide.activeBackground1`). -/
  | indentGuideActive
  /-- The outline of the bracket pair around the cursor in the GUI (`editorBracketMatch.border`). -/
  | bracketMatchBorder
  /-- The other occurrences of the selected text (`editor.selectionHighlightBackground`). -/
  | selectionHighlightBg
  /-- Occurrences of the word at the cursor (`editor.wordHighlightBackground`). Not drawn yet. -/
  | wordHighlightBg
  /-- The selection of an editor without the focus (`editor.inactiveSelectionBackground`). -/
  | inactiveSelectionBg
  /-- The text cursor in the GUI. -/
  | cursor
  /-- The blanks inside the selection, shown as `·` in the GUI (`editorWhitespace.foreground`). -/
  | whitespace
  /-- The background of the word a hover is shown for (`editor.hoverHighlightBackground`). -/
  | hoverHighlightBg
  /-- The editor's column rulers (`editorRuler.foreground`). Not drawn yet. -/
  | ruler
  /-- The code lens text (`editorCodeLens.foreground`). Not drawn yet. -/
  | codeLens
  /-- A link under the pointer in the GUI: hover links and the Problems panel's file links. -/
  | linkActive
  /-- The sticky scroll header's background (`editorStickyScroll.background`). Not drawn yet. -/
  | stickyScrollBg
  -- Tokens
  /-- Keywords (`def`, `theorem`, `by`, …). -/
  | tokKeyword
  /-- Hash commands (`#check`, `#eval`, …). -/
  | tokHashCommand
  /-- Line comments (`-- …`) and block comments. -/
  | tokComment
  /-- Doc comments (`/-- … -/`, `/-! … -/`). -/
  | tokDocComment
  /-- String literals, and also inline code in the Markdown preview. -/
  | tokString
  /-- Interpolation braces inside a string (`s!"…{x}…"`). -/
  | tokInterp
  /-- Character literals (`'a'`). -/
  | tokChar
  /-- Numeric literals. -/
  | tokNumber
  /-- Attributes and modifiers (`@[simp]`, `private`, …), and also emphasis in the Markdown preview.
  -/
  | tokAttribute
  /-- `sorry`. -/
  | tokSorry
  /-- Operators and punctuation (the own colors of the editor, unless the theme sets it). -/
  | tokSymbol
  /-- Identifiers (the own colors of the editor, unless the theme sets it). -/
  | tokIdent
  /-- Plain text that the lexer does not classify (the own colors of the editor, unless set). -/
  | tokText
  -- Semantic
  /-- Functions and constants, from the semantic overlay and the infoview's goals. -/
  | semFunction
  /-- Local variables, from the semantic overlay and the infoview's goals. -/
  | semVariable
  /-- Structure fields (properties), from the semantic overlay. -/
  | semProperty
  -- Chrome
  /-- The tab strip: inactive tab text and the strip's background. -/
  | tabBar
  /-- The active tab: its text and background. -/
  | tabActive
  /-- The background of the active tab. It is also the fallback surface of GUI widgets without a
  color. -/
  | tabActiveBg
  /-- The background of the inactive tabs and the tab strip. -/
  | tabInactiveBg
  /-- The line on top of the active tab. -/
  | tabUnderline
  /-- The pane borders in the terminal. -/
  | border
  /-- The edge lines between panes in the GUI, and the fallback of every border without a slot. -/
  | borderLine
  /-- A border that the user drags, in the terminal. -/
  | borderActive
  /-- Pane headings: infoview section titles, welcome page and theme editor headings. -/
  | header
  /-- Dim text: placeholders, hints, inactive labels and unfocused text. -/
  | dim
  /-- The status bar: its text and background. -/
  | status
  /-- The message line when a confirmation is pending. -/
  | confirm
  /-- Popups: completion, menus, quick pick and dialog text and background. -/
  | popup
  /-- The selected row of a popup or quick pick. -/
  | popupSel
  /-- The border and title of the prompt boxes in the terminal. -/
  | promptBorder
  /-- The border of the help box in the terminal. -/
  | helpBorder
  /-- The center box of the command bar, and its active layout glyphs. -/
  | commandBar
  /-- The accent color: dragged borders, active glyphs, links and fallbacks of focus colors. -/
  | accent
  /-- The text of the breadcrumbs row. -/
  | breadcrumbFg
  /-- The `Goals accomplished ✓` message and the declaration check marks. -/
  | success
  /-- The sidebar's background (the file tree). -/
  | sidebar
  /-- The sidebar's text. -/
  | sidebarFg
  /-- The sidebar's title (`Explorer`). -/
  | sidebarTitle
  /-- The side bar's section headers: the folder's row and `Outline` (`sideBarSectionHeader.*`). -/
  | sectionHeader
  /-- The line above a section header in the sidebar, in the GUI. -/
  | sectionHeaderBorder
  /-- The activity bar: icons and background, in the GUI. -/
  | activityBar
  /-- The activity bar's inactive icons, in the GUI. -/
  | activityBarInactiveFg
  /-- The marker beside the active activity bar icon (`activityBar.activeBorder`). Not drawn yet. -/
  | activityBarActiveBorder
  /-- The background of an active item: the icon of the activity bar, and toggle buttons that are
  on. -/
  | activityBarActiveBg
  /-- The border between the activity bar, the sidebar and the editor, in the GUI. -/
  | activityBarBorder
  /-- Count badges: the activity bar's and the panel tabs' numbers, in the GUI. -/
  | badge
  /-- The border between tabs, in the GUI. -/
  | tabBorder
  /-- The background of the tab strip in the GUI (`editorGroupHeader.connectedTabsBackground`). -/
  | tabBarBorder
  /-- A tab under the pointer: its text and background, in the GUI. -/
  | tabHover
  /-- The text of the inactive tabs, in the GUI. -/
  | tabInactiveFg
  /-- The text of the active tab of an unfocused group, in the GUI. -/
  | tabUnfocusedActiveFg
  /-- The background of the breadcrumbs row, in the GUI. -/
  | breadcrumbBg
  /-- The focused breadcrumb's text, in the GUI. -/
  | breadcrumbFocusFg
  /-- The border above the status bar (`statusBar.border`). Not drawn yet. -/
  | statusBarBorder
  /-- The background of a status bar item under the pointer, in the GUI. -/
  | statusItemHoverBg
  /-- A prominent status bar item: a restricted folder's engine label
  (`statusBarItem.prominent*`). -/
  | statusItemProminent
  /-- An error status bar item: an engine or check label that reports a failure
  (`statusBarItem.error*`). -/
  | statusItemError
  /-- A warning status bar item: a check that declined (`statusBarItem.warning*`). -/
  | statusItemWarning
  /-- The scrollbar slider at rest, in the GUI. -/
  | scrollbarSliderBg
  /-- The scrollbar slider under the pointer, in the GUI. -/
  | scrollbarSliderHoverBg
  /-- The scrollbar slider when it is dragged, in the GUI. -/
  | scrollbarSliderActiveBg
  /-- The shadow under the top edge of the editor when it is scrolled down, in the GUI
  (`scrollbar.shadow`). -/
  | scrollbarShadow
  /-- The border of the focused control (find field, quick pick, dialog), in the GUI. -/
  | focusBorder
  /-- The background of floating widgets (find bar, dialogs, help, color picker), in the GUI. -/
  | widget
  /-- The border of floating widgets (find bar, dialogs, help, quick pick), in the GUI. -/
  | widgetBorder
  /-- The shadow under the find bar and the quick pick, in the GUI. -/
  | widgetShadow
  /-- Text fields: the find bar's field background and the text caret, in the GUI. -/
  | input
  /-- The border of text fields (find bar, dialogs, web address bar, color picker), in the GUI. -/
  | inputBorder
  /-- The placeholder text of the quick pick's input, in the GUI. -/
  | inputPlaceholder
  /-- Dropdown controls (`dropdown.foreground`, `dropdown.background`). Not drawn yet. -/
  | dropdown
  /-- The border of a dropdown control (`dropdown.border`). Not drawn yet. -/
  | dropdownBorder
  /-- The primary button (dialogs, theme editor): text and background, in the GUI. -/
  | button
  /-- The primary button's background under the pointer, in the GUI. -/
  | buttonHoverBg
  /-- The border of buttons (dialogs, panel buttons, theme editor), in the GUI. -/
  | buttonBorder
  /-- Secondary buttons: text and background (dialogs, panel, theme editor), in the GUI. -/
  | buttonSecondary
  /-- The selected row of a focused list (file tree, panel lists): text and background. -/
  | listActiveSel
  /-- The selected row of an unfocused list, and the active panel tab: text and background. -/
  | listInactiveSel
  /-- A list row or tab under the pointer: text and background, in the GUI. -/
  | listHover
  /-- The outline around the focused row of a list, in the GUI. -/
  | listFocusOutline
  /-- The matched characters in a list (quick pick, completion), in the GUI. -/
  | listHighlight
  /-- The context menu: text and background, in the GUI. -/
  | menu
  /-- The selected row of a menu: text and background, in the GUI. -/
  | menuSel
  /-- The border of a menu, in the GUI. -/
  | menuBorder
  /-- The separator line between context menu groups, in the GUI (`menu.separatorBackground`). -/
  | menuSeparator
  /-- The completion list: text and background, in the GUI. -/
  | suggest
  /-- The background of the selected completion row, in the GUI. -/
  | suggestSelBg
  /-- The border of the completion list, in the GUI. -/
  | suggestBorder
  /-- The matched characters in the completion list, in the GUI. -/
  | suggestHighlight
  /-- The hover box: text and background, in the GUI. -/
  | hover
  /-- The border of the hover box, in the GUI. -/
  | hoverBorder
  /-- The notification toast: text and background, in the GUI. -/
  | notification
  /-- The border of the notification toast, in the GUI. -/
  | notificationBorder
  /-- The notification center's header (`notificationCenterHeader.*`). Not drawn yet. -/
  | notificationHeader
  /-- The border of a peek view (`peekView.border`). Not drawn yet. -/
  | peekBorder
  /-- The title row of a peek view (`peekViewTitle*`). Not drawn yet. -/
  | peekTitle
  /-- The editor background of a peek view (`peekViewEditor.background`). Not drawn yet. -/
  | peekEditorBg
  /-- The result list of a peek view (`peekViewResult.*`). Not drawn yet. -/
  | peekResult
  /-- Matches in a peek view's editor (`peekViewEditor.matchHighlightBackground`). Not drawn yet. -/
  | peekMatchBg
  /-- The title bar: text and background, in the GUI. -/
  | titleBar
  /-- The border below the title bar (`titleBar.border`). Not drawn yet. -/
  | titleBarBorder
  /-- The border of the center box of the command bar, in the GUI. -/
  | commandBarBorder
  /-- The border around the editor group, in the GUI. -/
  | editorGroupBorder
  /-- The color of toolbar and widget icons (close, infoview and panel buttons), in the GUI. -/
  | iconFg
  /-- The background of a toolbar button under the pointer, in the GUI. -/
  | toolbarHoverBg
  /-- The line of a pane divider under the pointer, in the GUI. -/
  | sashHover
  /-- The group labels in a quick pick (`recently used`), in the GUI (`pickerGroup.foreground`). -/
  | pickerGroup
  /-- The separator line between the groups of a quick pick, in the GUI. -/
  | pickerGroupBorder
  /-- The restricted-mode banner: its text, its button and its fill (`banner.foreground`,
  `banner.background`). The default is the active selection of the list. -/
  | banner
  /-- The shield icon of the restricted-mode banner (`banner.iconForeground`). The default is the
  text color of the banner. -/
  | bannerIcon
  -- Infoview
  /-- The goal text in the infoview. -/
  | infoGoal
  /-- The hypothesis names in the infoview. -/
  | infoHyp
  /-- The turnstile (`⊢`) in the infoview. -/
  | infoTurnstile
  /-- The case labels in the infoview. -/
  | infoCase
  /-- Metavariables (`?m.5`) in the infoview's goal text. -/
  | infoStale
  -- Panel
  /-- The panel's header: text and background (the active panel tab's text in the GUI). -/
  | panelHeader
  /-- The selected row of the build panel and the Problems list in the terminal. -/
  | panelSel
  /-- Error lines in the build panel, and the find bar's "No results" in the GUI. -/
  | panelError
  /-- The top edge of the panel, in the GUI. -/
  | panelEdge
  /-- The top edge of the find bar, in the GUI. -/
  | findEdge
  /-- The elaboration progress mark (`▎`) in the gutter. -/
  | progress
  /-- The panel's text and background, in the GUI. -/
  | panel
  /-- The border around the panel, in the GUI. -/
  | panelBorder
  /-- The inactive panel tabs' text, in the GUI. -/
  | panelTitleInactive
  -- Diagnostics
  /-- Error diagnostics in the editor: the underlined text. -/
  | diagError
  /-- Warning diagnostics in the editor: the underlined text. -/
  | diagWarning
  /-- Information diagnostics in the editor: the underlined text. -/
  | diagInfo
  /-- The text of error messages (message line, infoview, dialogs). -/
  | msgError
  /-- The text of warning messages (message line, infoview, dialogs). -/
  | msgWarning
  /-- The text of information messages (message line, infoview, dialogs). -/
  | msgInfo
  /-- The error lens: the error message after a line. -/
  | lensError
  /-- The error lens: the warning message after a line. -/
  | lensWarning
  /-- The error lens: the information message after a line. -/
  | lensInfo
  /-- Hint diagnostics (`editorHint.foreground`). Not drawn yet. -/
  | diagHint
  -- Git
  /-- Added lines: the gutter mark (the tree's added and untracked files when `git.treeAdded` and
  `git.treeUntracked` are default). -/
  | gitAdded
  /-- Modified lines: the gutter mark and the changed rows of the diff tab. Also the modified files
  of the tree when `git.treeModified` is default. -/
  | gitModified
  /-- Deleted lines: the gutter mark. Also the deleted files and the files with conflicts of the
  tree, when `git.treeDeleted` and `git.treeConflict` are default. -/
  | gitDeleted
  /-- The background of added (and changed) lines of the right side of a diff tab. -/
  | diffAddedBg
  /-- The background of removed (and changed) lines of the left side of a diff tab. -/
  | diffRemovedBg
  /-- The added text of a diff tab's right side (`diffEditor.insertedTextBackground`). -/
  | diffAddedTextBg
  /-- The removed text of a diff tab's left side (`diffEditor.removedTextBackground`). -/
  | diffRemovedTextBg
  /-- An added file's name and letter in the tree (`gitDecoration.addedResourceForeground`). -/
  | gitTreeAdded
  /-- The name and letter of a modified file, and a folder that holds changes, in the tree
  (`gitDecoration.modifiedResourceForeground`). -/
  | gitTreeModified
  /-- A deleted file's name and letter in the tree (`gitDecoration.deletedResourceForeground`). -/
  | gitTreeDeleted
  /-- An untracked file's name and letter in the tree
  (`gitDecoration.untrackedResourceForeground`). -/
  | gitTreeUntracked
  /-- An ignored file in the tree (`gitDecoration.ignoredResourceForeground`). Not drawn yet. -/
  | gitTreeIgnored
  /-- The name and letter of a file with conflicts in the tree
  (`gitDecoration.conflictingResourceForeground`). -/
  | gitTreeConflict
  -- Terminal
  /-- The text and background of the terminal panel where the program leaves the default colors
  (`terminal.foreground`, `terminal.background`). -/
  | terminal
  /-- The focused terminal panel's block cursor, in the GUI with its pixel chrome
  (`terminalCursor.foreground`). -/
  | terminalCursor
  /-- The terminal panel's selection (`terminal.selectionBackground`). -/
  | terminalSelectionBg
  /-- ANSI color 0 (black) of the cells of the GUI (`terminal.ansiBlack`). -/
  | ansiBlack
  /-- ANSI color 1 (red) of the cells of the GUI (`terminal.ansiRed`). -/
  | ansiRed
  /-- ANSI color 2 (green) of the cells of the GUI (`terminal.ansiGreen`). -/
  | ansiGreen
  /-- ANSI color 3 (yellow) of the cells of the GUI (`terminal.ansiYellow`). -/
  | ansiYellow
  /-- ANSI color 4 (blue) of the cells of the GUI (`terminal.ansiBlue`). -/
  | ansiBlue
  /-- ANSI color 5 (magenta) of the cells of the GUI (`terminal.ansiMagenta`). -/
  | ansiMagenta
  /-- ANSI color 6 (cyan) of the cells of the GUI (`terminal.ansiCyan`). -/
  | ansiCyan
  /-- ANSI color 7 (white) of the cells of the GUI (`terminal.ansiWhite`). -/
  | ansiWhite
  /-- ANSI color 8 (bright black) of the cells of the GUI (`terminal.ansiBrightBlack`). -/
  | ansiBrightBlack
  /-- ANSI color 9 (bright red) of the cells of the GUI (`terminal.ansiBrightRed`). -/
  | ansiBrightRed
  /-- ANSI color 10 (bright green) of the cells of the GUI (`terminal.ansiBrightGreen`). -/
  | ansiBrightGreen
  /-- ANSI color 11 (bright yellow) of the cells of the GUI (`terminal.ansiBrightYellow`). -/
  | ansiBrightYellow
  /-- ANSI color 12 (bright blue) of the cells of the GUI (`terminal.ansiBrightBlue`). -/
  | ansiBrightBlue
  /-- ANSI color 13 (bright magenta) of the cells of the GUI (`terminal.ansiBrightMagenta`). -/
  | ansiBrightMagenta
  /-- ANSI color 14 (bright cyan) of the cells of the GUI (`terminal.ansiBrightCyan`). -/
  | ansiBrightCyan
  /-- ANSI color 15 (bright white) of the cells of the GUI (`terminal.ansiBrightWhite`). -/
  | ansiBrightWhite
deriving Repr, BEq, Inhabited

namespace ThemeSlot

/-- Every slot, in editor order (grouped). -/
def all : Array ThemeSlot := #[
  .editor, .gutter, .gutterCurrent, .currentLineBg, .selection, .trailingWsBg, .bracketMatchBg,
  .findMatchBg, .findCurrentBg, .abbrevFg, .indentGuide, .currentLineBorder, .indentGuideActive,
  .bracketMatchBorder, .selectionHighlightBg, .wordHighlightBg, .inactiveSelectionBg, .cursor,
  .whitespace, .hoverHighlightBg, .ruler, .codeLens, .linkActive, .stickyScrollBg,
  .tokKeyword, .tokHashCommand, .tokComment, .tokDocComment, .tokString, .tokInterp, .tokChar,
  .tokNumber, .tokAttribute, .tokSorry, .tokSymbol, .tokIdent, .tokText,
  .semFunction, .semVariable, .semProperty,
  .tabBar, .tabActive, .tabActiveBg, .tabInactiveBg, .tabUnderline, .border, .borderLine,
  .borderActive, .header, .dim, .status, .confirm, .popup, .popupSel, .promptBorder, .helpBorder,
  .commandBar, .accent, .breadcrumbFg, .success, .sidebar, .sidebarFg, .sidebarTitle,
  .sectionHeader, .sectionHeaderBorder, .activityBar, .activityBarInactiveFg,
  .activityBarActiveBorder, .activityBarActiveBg, .activityBarBorder, .badge, .tabBorder,
  .tabBarBorder, .tabHover, .tabInactiveFg, .tabUnfocusedActiveFg, .breadcrumbBg,
  .breadcrumbFocusFg, .statusBarBorder, .statusItemHoverBg, .statusItemProminent, .statusItemError,
  .statusItemWarning, .scrollbarSliderBg, .scrollbarSliderHoverBg, .scrollbarSliderActiveBg,
  .scrollbarShadow, .focusBorder, .widget, .widgetBorder, .widgetShadow, .input, .inputBorder,
  .inputPlaceholder, .dropdown, .dropdownBorder, .button, .buttonHoverBg, .buttonBorder,
  .buttonSecondary, .listActiveSel, .listInactiveSel, .listHover, .listFocusOutline, .listHighlight,
  .menu, .menuSel, .menuBorder, .menuSeparator, .suggest, .suggestSelBg, .suggestBorder,
  .suggestHighlight, .hover, .hoverBorder, .notification, .notificationBorder, .notificationHeader,
  .peekBorder, .peekTitle, .peekEditorBg, .peekResult, .peekMatchBg, .titleBar, .titleBarBorder,
  .commandBarBorder, .editorGroupBorder, .iconFg, .toolbarHoverBg, .sashHover, .pickerGroup,
  .pickerGroupBorder, .banner, .bannerIcon,
  .infoGoal, .infoHyp, .infoTurnstile, .infoCase, .infoStale,
  .panelHeader, .panelSel, .panelError, .panelEdge, .findEdge, .progress, .panel, .panelBorder,
  .panelTitleInactive,
  .diagError, .diagWarning, .diagInfo, .msgError, .msgWarning, .msgInfo, .lensError, .lensWarning,
  .lensInfo, .diagHint,
  .gitAdded, .gitModified, .gitDeleted, .diffAddedBg, .diffRemovedBg, .diffAddedTextBg,
  .diffRemovedTextBg, .gitTreeAdded, .gitTreeModified, .gitTreeDeleted, .gitTreeUntracked,
  .gitTreeIgnored, .gitTreeConflict,
  .terminal, .terminalCursor, .terminalSelectionBg, .ansiBlack, .ansiRed, .ansiGreen, .ansiYellow,
  .ansiBlue, .ansiMagenta, .ansiCyan, .ansiWhite, .ansiBrightBlack, .ansiBrightRed,
  .ansiBrightGreen, .ansiBrightYellow, .ansiBrightBlue, .ansiBrightMagenta, .ansiBrightCyan,
  .ansiBrightWhite]

/-- Group heading (theme editor). -/
def group : ThemeSlot → String
  | .editor => "Editor"
  | .gutter => "Editor"
  | .gutterCurrent => "Editor"
  | .currentLineBg => "Editor"
  | .selection => "Editor"
  | .trailingWsBg => "Editor"
  | .bracketMatchBg => "Editor"
  | .findMatchBg => "Editor"
  | .findCurrentBg => "Editor"
  | .abbrevFg => "Editor"
  | .indentGuide => "Editor"
  | .currentLineBorder => "Editor"
  | .indentGuideActive => "Editor"
  | .bracketMatchBorder => "Editor"
  | .selectionHighlightBg => "Editor"
  | .wordHighlightBg => "Editor"
  | .inactiveSelectionBg => "Editor"
  | .cursor => "Editor"
  | .whitespace => "Editor"
  | .hoverHighlightBg => "Editor"
  | .ruler => "Editor"
  | .codeLens => "Editor"
  | .linkActive => "Editor"
  | .stickyScrollBg => "Editor"
  | .tokKeyword => "Tokens"
  | .tokHashCommand => "Tokens"
  | .tokComment => "Tokens"
  | .tokDocComment => "Tokens"
  | .tokString => "Tokens"
  | .tokInterp => "Tokens"
  | .tokChar => "Tokens"
  | .tokNumber => "Tokens"
  | .tokAttribute => "Tokens"
  | .tokSorry => "Tokens"
  | .tokSymbol => "Tokens"
  | .tokIdent => "Tokens"
  | .tokText => "Tokens"
  | .semFunction => "Semantic"
  | .semVariable => "Semantic"
  | .semProperty => "Semantic"
  | .tabBar => "Chrome"
  | .tabActive => "Chrome"
  | .tabActiveBg => "Chrome"
  | .tabInactiveBg => "Chrome"
  | .tabUnderline => "Chrome"
  | .border => "Chrome"
  | .borderLine => "Chrome"
  | .borderActive => "Chrome"
  | .header => "Chrome"
  | .dim => "Chrome"
  | .status => "Chrome"
  | .confirm => "Chrome"
  | .popup => "Chrome"
  | .popupSel => "Chrome"
  | .promptBorder => "Chrome"
  | .helpBorder => "Chrome"
  | .commandBar => "Chrome"
  | .accent => "Chrome"
  | .breadcrumbFg => "Chrome"
  | .success => "Chrome"
  | .sidebar => "Chrome"
  | .sidebarFg => "Chrome"
  | .sidebarTitle => "Chrome"
  | .sectionHeader => "Chrome"
  | .sectionHeaderBorder => "Chrome"
  | .activityBar => "Chrome"
  | .activityBarInactiveFg => "Chrome"
  | .activityBarActiveBorder => "Chrome"
  | .activityBarActiveBg => "Chrome"
  | .activityBarBorder => "Chrome"
  | .badge => "Chrome"
  | .tabBorder => "Chrome"
  | .tabBarBorder => "Chrome"
  | .tabHover => "Chrome"
  | .tabInactiveFg => "Chrome"
  | .tabUnfocusedActiveFg => "Chrome"
  | .breadcrumbBg => "Chrome"
  | .breadcrumbFocusFg => "Chrome"
  | .statusBarBorder => "Chrome"
  | .statusItemHoverBg => "Chrome"
  | .statusItemProminent => "Chrome"
  | .statusItemError => "Chrome"
  | .statusItemWarning => "Chrome"
  | .scrollbarSliderBg => "Chrome"
  | .scrollbarSliderHoverBg => "Chrome"
  | .scrollbarSliderActiveBg => "Chrome"
  | .scrollbarShadow => "Chrome"
  | .focusBorder => "Chrome"
  | .widget => "Chrome"
  | .widgetBorder => "Chrome"
  | .widgetShadow => "Chrome"
  | .input => "Chrome"
  | .inputBorder => "Chrome"
  | .inputPlaceholder => "Chrome"
  | .dropdown => "Chrome"
  | .dropdownBorder => "Chrome"
  | .button => "Chrome"
  | .buttonHoverBg => "Chrome"
  | .buttonBorder => "Chrome"
  | .buttonSecondary => "Chrome"
  | .listActiveSel => "Chrome"
  | .listInactiveSel => "Chrome"
  | .listHover => "Chrome"
  | .listFocusOutline => "Chrome"
  | .listHighlight => "Chrome"
  | .menu => "Chrome"
  | .menuSel => "Chrome"
  | .menuBorder => "Chrome"
  | .menuSeparator => "Chrome"
  | .suggest => "Chrome"
  | .suggestSelBg => "Chrome"
  | .suggestBorder => "Chrome"
  | .suggestHighlight => "Chrome"
  | .hover => "Chrome"
  | .hoverBorder => "Chrome"
  | .notification => "Chrome"
  | .notificationBorder => "Chrome"
  | .notificationHeader => "Chrome"
  | .peekBorder => "Chrome"
  | .peekTitle => "Chrome"
  | .peekEditorBg => "Chrome"
  | .peekResult => "Chrome"
  | .peekMatchBg => "Chrome"
  | .titleBar => "Chrome"
  | .titleBarBorder => "Chrome"
  | .commandBarBorder => "Chrome"
  | .editorGroupBorder => "Chrome"
  | .iconFg => "Chrome"
  | .toolbarHoverBg => "Chrome"
  | .sashHover => "Chrome"
  | .pickerGroup => "Chrome"
  | .pickerGroupBorder => "Chrome"
  | .banner => "Chrome"
  | .bannerIcon => "Chrome"
  | .infoGoal => "Infoview"
  | .infoHyp => "Infoview"
  | .infoTurnstile => "Infoview"
  | .infoCase => "Infoview"
  | .infoStale => "Infoview"
  | .panelHeader => "Panel"
  | .panelSel => "Panel"
  | .panelError => "Panel"
  | .panelEdge => "Panel"
  | .findEdge => "Panel"
  | .progress => "Panel"
  | .panel => "Panel"
  | .panelBorder => "Panel"
  | .panelTitleInactive => "Panel"
  | .diagError => "Diagnostics"
  | .diagWarning => "Diagnostics"
  | .diagInfo => "Diagnostics"
  | .msgError => "Diagnostics"
  | .msgWarning => "Diagnostics"
  | .msgInfo => "Diagnostics"
  | .lensError => "Diagnostics"
  | .lensWarning => "Diagnostics"
  | .lensInfo => "Diagnostics"
  | .diagHint => "Diagnostics"
  | .gitAdded => "Git"
  | .gitModified => "Git"
  | .gitDeleted => "Git"
  | .diffAddedBg => "Git"
  | .diffRemovedBg => "Git"
  | .terminal => "Terminal"
  | .terminalCursor => "Terminal"
  | .terminalSelectionBg => "Terminal"
  | .ansiBlack => "Terminal"
  | .ansiRed => "Terminal"
  | .ansiGreen => "Terminal"
  | .ansiYellow => "Terminal"
  | .ansiBlue => "Terminal"
  | .ansiMagenta => "Terminal"
  | .ansiCyan => "Terminal"
  | .ansiWhite => "Terminal"
  | .ansiBrightBlack => "Terminal"
  | .ansiBrightRed => "Terminal"
  | .ansiBrightGreen => "Terminal"
  | .ansiBrightYellow => "Terminal"
  | .ansiBrightBlue => "Terminal"
  | .ansiBrightMagenta => "Terminal"
  | .ansiBrightCyan => "Terminal"
  | .ansiBrightWhite => "Terminal"
  | .diffAddedTextBg => "Git"
  | .diffRemovedTextBg => "Git"
  | .gitTreeAdded => "Git"
  | .gitTreeModified => "Git"
  | .gitTreeDeleted => "Git"
  | .gitTreeUntracked => "Git"
  | .gitTreeIgnored => "Git"
  | .gitTreeConflict => "Git"

/-- Text-format key (`token.keyword`, `editor.selection`, `chrome.accent`). -/
def key : ThemeSlot → String
  | .editor => "editor.text"
  | .gutter => "editor.gutter"
  | .gutterCurrent => "editor.gutterCurrent"
  | .currentLineBg => "editor.currentLineBg"
  | .selection => "editor.selection"
  | .trailingWsBg => "editor.trailingWsBg"
  | .bracketMatchBg => "editor.bracketMatchBg"
  | .findMatchBg => "editor.findMatchBg"
  | .findCurrentBg => "editor.findCurrentBg"
  | .abbrevFg => "editor.abbrevFg"
  | .indentGuide => "editor.indentGuide"
  | .currentLineBorder => "editor.currentLineBorder"
  | .indentGuideActive => "editor.indentGuideActive"
  | .bracketMatchBorder => "editor.bracketBorder"
  | .selectionHighlightBg => "editor.selHighlightBg"
  | .wordHighlightBg => "editor.wordHighlightBg"
  | .inactiveSelectionBg => "editor.inactiveSelBg"
  | .cursor => "editor.cursor"
  | .whitespace => "editor.whitespace"
  | .hoverHighlightBg => "editor.hoverHighlightBg"
  | .ruler => "editor.ruler"
  | .codeLens => "editor.codeLens"
  | .linkActive => "editor.linkActive"
  | .stickyScrollBg => "editor.stickyScrollBg"
  | .tokKeyword => "token.keyword"
  | .tokHashCommand => "token.hashCommand"
  | .tokComment => "token.comment"
  | .tokDocComment => "token.docComment"
  | .tokString => "token.string"
  | .tokInterp => "token.interp"
  | .tokChar => "token.char"
  | .tokNumber => "token.number"
  | .tokAttribute => "token.attribute"
  | .tokSorry => "token.sorry"
  | .tokSymbol => "token.symbol"
  | .tokIdent => "token.ident"
  | .tokText => "token.text"
  | .semFunction => "semantic.function"
  | .semVariable => "semantic.variable"
  | .semProperty => "semantic.property"
  | .tabBar => "chrome.tabBar"
  | .tabActive => "chrome.tabActive"
  | .tabActiveBg => "chrome.tabActiveBg"
  | .tabInactiveBg => "chrome.tabInactiveBg"
  | .tabUnderline => "chrome.tabUnderline"
  | .border => "chrome.border"
  | .borderLine => "chrome.borderLine"
  | .borderActive => "chrome.borderActive"
  | .header => "chrome.header"
  | .dim => "chrome.dim"
  | .status => "chrome.status"
  | .confirm => "chrome.confirm"
  | .popup => "chrome.popup"
  | .popupSel => "chrome.popupSel"
  | .promptBorder => "chrome.promptBorder"
  | .helpBorder => "chrome.helpBorder"
  | .commandBar => "chrome.commandBar"
  | .accent => "chrome.accent"
  | .breadcrumbFg => "chrome.breadcrumbFg"
  | .success => "chrome.success"
  | .sidebar => "chrome.sidebar"
  | .sidebarFg => "chrome.sidebarFg"
  | .sidebarTitle => "chrome.sidebarTitle"
  | .sectionHeader => "chrome.sectionHeader"
  | .sectionHeaderBorder => "chrome.sectionBorder"
  | .activityBar => "chrome.activityBar"
  | .activityBarInactiveFg => "chrome.activityInactive"
  | .activityBarActiveBorder => "chrome.activityActive"
  | .activityBarActiveBg => "chrome.activityActiveBg"
  | .activityBarBorder => "chrome.activityBorder"
  | .badge => "chrome.badge"
  | .tabBorder => "chrome.tabBorder"
  | .tabBarBorder => "chrome.tabBarBorder"
  | .tabHover => "chrome.tabHover"
  | .tabInactiveFg => "chrome.tabInactiveFg"
  | .tabUnfocusedActiveFg => "chrome.tabUnfocusedFg"
  | .breadcrumbBg => "chrome.breadcrumbBg"
  | .breadcrumbFocusFg => "chrome.breadcrumbFocusFg"
  | .statusBarBorder => "chrome.statusBorder"
  | .statusItemHoverBg => "chrome.statusHoverBg"
  | .statusItemProminent => "chrome.statusProminent"
  | .statusItemError => "chrome.statusError"
  | .statusItemWarning => "chrome.statusWarning"
  | .scrollbarSliderBg => "chrome.sliderBg"
  | .scrollbarSliderHoverBg => "chrome.sliderHoverBg"
  | .scrollbarSliderActiveBg => "chrome.sliderActiveBg"
  | .scrollbarShadow => "chrome.scrollbarShadow"
  | .focusBorder => "chrome.focusBorder"
  | .widget => "chrome.widget"
  | .widgetBorder => "chrome.widgetBorder"
  | .widgetShadow => "chrome.widgetShadow"
  | .input => "chrome.input"
  | .inputBorder => "chrome.inputBorder"
  | .inputPlaceholder => "chrome.inputPlaceholder"
  | .dropdown => "chrome.dropdown"
  | .dropdownBorder => "chrome.dropdownBorder"
  | .button => "chrome.button"
  | .buttonHoverBg => "chrome.buttonHoverBg"
  | .buttonBorder => "chrome.buttonBorder"
  | .buttonSecondary => "chrome.buttonSecondary"
  | .listActiveSel => "chrome.listActiveSel"
  | .listInactiveSel => "chrome.listInactiveSel"
  | .listHover => "chrome.listHover"
  | .listFocusOutline => "chrome.listFocusOutline"
  | .listHighlight => "chrome.listHighlight"
  | .menu => "chrome.menu"
  | .menuSel => "chrome.menuSel"
  | .menuBorder => "chrome.menuBorder"
  | .menuSeparator => "chrome.menuSeparator"
  | .suggest => "chrome.suggest"
  | .suggestSelBg => "chrome.suggestSelBg"
  | .suggestBorder => "chrome.suggestBorder"
  | .suggestHighlight => "chrome.suggestHighlight"
  | .hover => "chrome.hover"
  | .hoverBorder => "chrome.hoverBorder"
  | .notification => "chrome.notification"
  | .notificationBorder => "chrome.notifyBorder"
  | .notificationHeader => "chrome.notifyHeader"
  | .peekBorder => "chrome.peekBorder"
  | .peekTitle => "chrome.peekTitle"
  | .peekEditorBg => "chrome.peekEditorBg"
  | .peekResult => "chrome.peekResult"
  | .peekMatchBg => "chrome.peekMatchBg"
  | .titleBar => "chrome.titleBar"
  | .titleBarBorder => "chrome.titleBarBorder"
  | .commandBarBorder => "chrome.commandBarBorder"
  | .editorGroupBorder => "chrome.editorGroupBorder"
  | .iconFg => "chrome.iconFg"
  | .toolbarHoverBg => "chrome.toolbarHoverBg"
  | .sashHover => "chrome.sashHover"
  | .pickerGroup => "chrome.pickerGroup"
  | .pickerGroupBorder => "chrome.pickerGroupBorder"
  | .banner => "chrome.banner"
  | .bannerIcon => "chrome.bannerIcon"
  | .infoGoal => "infoview.goal"
  | .infoHyp => "infoview.hyp"
  | .infoTurnstile => "infoview.turnstile"
  | .infoCase => "infoview.case"
  | .infoStale => "infoview.stale"
  | .panelHeader => "panel.header"
  | .panelSel => "panel.selection"
  | .panelError => "panel.error"
  | .panelEdge => "panel.edge"
  | .findEdge => "panel.findEdge"
  | .progress => "panel.progress"
  | .panel => "panel.body"
  | .panelBorder => "panel.border"
  | .panelTitleInactive => "panel.titleInactive"
  | .diagError => "diag.error"
  | .diagWarning => "diag.warning"
  | .diagInfo => "diag.info"
  | .msgError => "diag.messageError"
  | .msgWarning => "diag.messageWarning"
  | .msgInfo => "diag.messageInfo"
  | .lensError => "diag.lensError"
  | .lensWarning => "diag.lensWarning"
  | .lensInfo => "diag.lensInfo"
  | .diagHint => "diag.hint"
  | .gitAdded => "git.added"
  | .gitModified => "git.modified"
  | .gitDeleted => "git.deleted"
  | .diffAddedBg => "git.diffAddedBg"
  | .diffRemovedBg => "git.diffRemovedBg"
  | .terminal => "terminal.text"
  | .terminalCursor => "terminal.cursor"
  | .terminalSelectionBg => "terminal.selectionBg"
  | .ansiBlack => "terminal.black"
  | .ansiRed => "terminal.red"
  | .ansiGreen => "terminal.green"
  | .ansiYellow => "terminal.yellow"
  | .ansiBlue => "terminal.blue"
  | .ansiMagenta => "terminal.magenta"
  | .ansiCyan => "terminal.cyan"
  | .ansiWhite => "terminal.white"
  | .ansiBrightBlack => "terminal.brightBlack"
  | .ansiBrightRed => "terminal.brightRed"
  | .ansiBrightGreen => "terminal.brightGreen"
  | .ansiBrightYellow => "terminal.brightYellow"
  | .ansiBrightBlue => "terminal.brightBlue"
  | .ansiBrightMagenta => "terminal.brightMagenta"
  | .ansiBrightCyan => "terminal.brightCyan"
  | .ansiBrightWhite => "terminal.brightWhite"
  | .diffAddedTextBg => "git.diffAddedTextBg"
  | .diffRemovedTextBg => "git.diffRemovedTextBg"
  | .gitTreeAdded => "git.treeAdded"
  | .gitTreeModified => "git.treeModified"
  | .gitTreeDeleted => "git.treeDeleted"
  | .gitTreeUntracked => "git.treeUntracked"
  | .gitTreeIgnored => "git.treeIgnored"
  | .gitTreeConflict => "git.treeConflict"

/-- True if the slot uses only its background color (`*Bg`, `sidebar`). For such a slot, Enter in
the theme editor opens the picker on the background. -/
def bgOnly (sl : ThemeSlot) : Bool := sl.key.endsWith "Bg" || sl == .sidebar

/-- The slot of a text-format key. -/
def ofKey? (k : String) : Option ThemeSlot := all.find? (·.key == k)

/-- The position in `all`: the constructor index (`all` lists the constructors in order, which a
unit test checks). -/
def index (sl : ThemeSlot) : Nat := sl.ctorIdx

/-!
### The metadata of the theme designer

What each slot paints, read from the painters (the cell views, the pixel painters `Px*` and the
palette of the GUI back end):

* the tab of the designer, and the subheading inside it;
* if the slot gives a color to text, a mark or a surface;
* the surfaces on which its foreground is drawn;
* the front ends that draw it.
-/

/-- A tab of the theme designer. `palette` (the seeds) and `check` (the audit) hold no slot. Each
slot is on exactly one of the other tabs, by what it paints. -/
inductive Tab where
  /-- The seeds and the controls. No slot. -/
  | palette
  /-- The editor's text area: text, gutter, current line, selection, highlights, guides. -/
  | editor
  /-- Token and semantic colors. -/
  | syntax
  /-- The window's structure: title and command bar, activity bar, side bar, tabs, lists. -/
  | workbench
  /-- Floating widgets and controls: popups, quick pick, menus, hovers, inputs and buttons. -/
  | widgets
  /-- The status bar, the severities (diagnostics, messages, lens) and git. -/
  | statusGit
  /-- The infoview and the panel. -/
  | infoPanel
  /-- The terminal panel and the sixteen ANSI colors. -/
  | terminal
  /-- The contrast audit. No slot. -/
  | check
deriving Repr, BEq, Inhabited, DecidableEq

/-- Every tab, in the designer's order. -/
def Tab.all : Array Tab :=
  #[.palette, .editor, .syntax, .workbench, .widgets, .statusGit, .infoPanel, .terminal, .check]

/-- The tab's label. -/
def Tab.label : Tab → String
  | .palette => "Palette"
  | .editor => "Editor"
  | .syntax => "Syntax"
  | .workbench => "Workbench"
  | .widgets => "Widgets"
  | .statusGit => "Status and Git"
  | .infoPanel => "Info and Panel"
  | .terminal => "Terminal"
  | .check => "Check"

/-- True if the tab holds no slot of its own (`palette`, `check`). -/
def Tab.isVirtual : Tab → Bool
  | .palette | .check => true
  | _ => false

/-- What the colors of a slot paint.

* A text color must have 4.5:1 against its surface (3:1 for large text).
* A mark (a line, a border, a guide, an icon, a caret) must have 3:1.
* A fill is a surface. -/
inductive Paints where
  /-- The foreground gives a color to text on the surfaces of other slots. -/
  | text
  /-- The foreground gives a color to a mark that is not text, on the surfaces of other slots. -/
  | mark
  /-- The background is a surface. The foreground is not used. -/
  | fill
  /-- Text on the own surface of the slot (both colors used). -/
  | textFill
  /-- A mark on the own surface of the slot (both colors used). -/
  | markFill
deriving Repr, BEq, Inhabited, DecidableEq

/-- True if the foreground is drawn. -/
def Paints.usesFg : Paints → Bool
  | .fill => false
  | _ => true

/-- True if the background is drawn (the slot is a surface). -/
def Paints.usesBg : Paints → Bool
  | .fill | .textFill | .markFill => true
  | _ => false

/-- True if the foreground is text (not a mark). -/
def Paints.isText : Paints → Bool
  | .text | .textFill => true
  | _ => false

/-- A front end that draws slots. -/
inductive FrontEnd where
  /-- The GUI with its pixel chrome (the default). -/
  | gui
  /-- The GUI drawn in cells only (`IDEIL_PX_CHROME=off`). -/
  | guiCells
  /-- The terminal UI. -/
  | terminal
deriving Repr, BEq, Inhabited, DecidableEq

/-- Every front end. -/
def FrontEnd.all : Array FrontEnd := #[.gui, .guiCells, .terminal]

/-- The front ends in which a slot is drawn. A painter of that front end reads the slot, also as the
fallback of another slot that a theme leaves `default`. -/
structure Reach where
  /-- True if the GUI draws the slot with pixel chrome. -/
  gui : Bool
  /-- True if the GUI draws the slot in cells (`IDEIL_PX_CHROME=off`). -/
  guiCells : Bool
  /-- True if the terminal UI draws the slot. -/
  terminal : Bool
deriving Repr, BEq, Inhabited, DecidableEq

/-- True if the reach includes the front end `fe`. -/
def Reach.has (r : Reach) : FrontEnd → Bool
  | .gui => r.gui
  | .guiCells => r.guiCells
  | .terminal => r.terminal

/-- A slot's metadata (`ThemeSlot.info`). -/
structure Info where
  /-- The designer's tab. -/
  tab : Tab
  /-- The role subheading inside the tab. -/
  heading : String
  /-- What the colors paint. -/
  paints : Paints
  /-- The surfaces on which the foreground is drawn, the usual one first. A slot with its own
  surface lists itself first. Its foreground falls back to the next surfaces when its background is
  `default`. Empty for a fill. -/
  surfaces : List ThemeSlot
  /-- The front ends that draw the slot. -/
  reach : Reach
deriving Repr, Inhabited

/-- Drawn by every front end. -/
private def gct : Reach := ⟨true, true, true⟩
/-- Drawn by both GUIs. -/
private def gc : Reach := ⟨true, true, false⟩
/-- Drawn by the pixel GUI only. -/
private def g : Reach := ⟨true, false, false⟩
/-- Drawn in cells only (the cell GUI and the terminal). -/
private def ct : Reach := ⟨false, true, true⟩
/-- Drawn by the cell GUI only (lines the pixel chrome replaced, which the terminal ignores). -/
private def c : Reach := ⟨false, true, false⟩
/-- Drawn by the terminal only. -/
private def t : Reach := ⟨false, false, true⟩
/-- Not drawn yet. -/
private def no : Reach := ⟨false, false, false⟩

/-- The surfaces code text is drawn on: the editor, the current line, the selection, find and
bracket matches, the diff tab's lines. -/
private def code : List ThemeSlot :=
  [.editor, .currentLineBg, .selection, .findMatchBg, .findCurrentBg, .bracketMatchBg,
    .diffAddedBg, .diffRemovedBg]

/-- The surfaces of plain chrome text: the editor, the side bar, the panel, popups, widgets. -/
private def panes : List ThemeSlot := [.editor, .sidebar, .panel, .popup, .widget]

/-- The surfaces of the file tree's labels: the side bar, its selected and hovered rows. -/
private def tree : List ThemeSlot := [.sidebar, .listActiveSel, .listHover]

/-- The surfaces of the sixteen ANSI cell colors of the GUI: the terminal panel, the panel and the
editor. -/
private def ansi : List ThemeSlot := [.terminal, .panel, .editor]

/-- The slot's metadata, read off the painters (see the module doc). -/
def info : ThemeSlot → Info
  -- Editor
  | .editor => ⟨.editor, "Text and gutter", .textFill, code, gct⟩
  | .gutter => ⟨.editor, "Text and gutter", .textFill, [.gutter, .editor], gct⟩
  | .gutterCurrent => ⟨.editor, "Text and gutter", .text, [.editor], gct⟩
  | .currentLineBg => ⟨.editor, "Current line and selection", .fill, [], gct⟩
  | .selection => ⟨.editor, "Current line and selection", .fill, [], gct⟩
  | .trailingWsBg => ⟨.editor, "Highlights", .fill, [], gct⟩
  | .bracketMatchBg => ⟨.editor, "Highlights", .fill, [], gct⟩
  | .findMatchBg => ⟨.editor, "Highlights", .fill, [], gct⟩
  | .findCurrentBg => ⟨.editor, "Highlights", .fill, [], gct⟩
  | .abbrevFg => ⟨.syntax, "Plain text", .text, [.currentLineBg, .editor, .hover], gct⟩
  | .indentGuide => ⟨.editor, "Guides and whitespace", .mark, [.editor, .sidebar], gct⟩
  | .currentLineBorder =>
    ⟨.editor, "Current line and selection", .mark, [.currentLineBg, .editor], gc⟩
  | .indentGuideActive => ⟨.editor, "Guides and whitespace", .mark, [.editor], gct⟩
  | .bracketMatchBorder => ⟨.editor, "Highlights", .mark, [.bracketMatchBg, .editor], gc⟩
  | .selectionHighlightBg => ⟨.editor, "Highlights", .fill, [], gct⟩
  | .wordHighlightBg => ⟨.editor, "Highlights", .fill, [], no⟩
  | .inactiveSelectionBg => ⟨.editor, "Current line and selection", .fill, [], gct⟩
  | .cursor => ⟨.editor, "Text and gutter", .mark, [.editor, .currentLineBg, .selection], gc⟩
  | .whitespace =>
    ⟨.editor, "Guides and whitespace", .text, [.selection, .inactiveSelectionBg], gc⟩
  | .hoverHighlightBg => ⟨.editor, "Highlights", .fill, [], gct⟩
  | .ruler => ⟨.editor, "Guides and whitespace", .mark, [.editor], no⟩
  | .codeLens => ⟨.editor, "Overlays", .text, [.editor], no⟩
  | .linkActive => ⟨.widgets, "Hover", .text, [.hover, .panel], g⟩
  | .stickyScrollBg => ⟨.editor, "Overlays", .fill, [], no⟩
  -- Tokens and semantic colours
  | .tokKeyword => ⟨.syntax, "Keywords", .text, code, gct⟩
  | .tokHashCommand => ⟨.syntax, "Keywords", .text, code, gct⟩
  | .tokComment => ⟨.syntax, "Comments", .text, code, gct⟩
  | .tokDocComment => ⟨.syntax, "Comments", .text, code, gct⟩
  | .tokString => ⟨.syntax, "Literals", .text, code, gct⟩
  | .tokInterp => ⟨.syntax, "Literals", .text, code, gct⟩
  | .tokChar => ⟨.syntax, "Literals", .text, code, gct⟩
  | .tokNumber => ⟨.syntax, "Literals", .text, code, gct⟩
  | .tokAttribute => ⟨.syntax, "Keywords", .text, code, gct⟩
  | .tokSorry => ⟨.syntax, "Keywords", .text, code, gct⟩
  | .tokSymbol => ⟨.syntax, "Plain text", .text, code, gct⟩
  | .tokIdent => ⟨.syntax, "Names", .text, code, gct⟩
  | .tokText => ⟨.syntax, "Plain text", .text, code, gct⟩
  | .semFunction => ⟨.syntax, "Names", .text, code, gct⟩
  | .semVariable => ⟨.syntax, "Names", .text, code, gct⟩
  | .semProperty => ⟨.syntax, "Names", .text, code, gct⟩
  -- Chrome
  | .tabBar => ⟨.workbench, "Tabs", .textFill, [.tabBar], ct⟩
  | .tabActive => ⟨.workbench, "Tabs", .textFill, [.tabActive, .tabActiveBg], gct⟩
  | .tabActiveBg => ⟨.workbench, "Tabs", .fill, [], g⟩
  | .tabInactiveBg => ⟨.workbench, "Tabs", .fill, [], gc⟩
  | .tabUnderline => ⟨.workbench, "Tabs", .mark, [.tabActive, .tabActiveBg], gc⟩
  | .border => ⟨.workbench, "Borders", .mark, [.editor, .sidebar], t⟩
  | .borderLine =>
    ⟨.workbench, "Borders", .mark, [.editor, .titleBar, .sidebar, .panel, .popupSel], gct⟩
  | .borderActive => ⟨.workbench, "Borders", .mark, [.editor, .sidebar], t⟩
  | .header => ⟨.workbench, "Text and accents", .textFill, [.header, .editor, .sidebar], gct⟩
  | .dim => ⟨.workbench, "Text and accents", .text, panes ++ [.listInactiveSel, .menuSel], gct⟩
  | .status => ⟨.statusGit, "Status bar", .textFill, [.status], gct⟩
  | .confirm => ⟨.statusGit, "Status bar", .textFill, [.confirm, .editor], ct⟩
  | .popup => ⟨.widgets, "Popups and quick pick", .textFill, [.popup], gct⟩
  | .popupSel => ⟨.widgets, "Popups and quick pick", .textFill, [.popupSel], gct⟩
  | .promptBorder => ⟨.widgets, "Popups and quick pick", .mark, [.popup], ct⟩
  | .helpBorder => ⟨.widgets, "Widgets and find", .mark, [.editor], t⟩
  | .commandBar => ⟨.workbench, "Title and command bar", .textFill, [.commandBar], gct⟩
  | .accent => ⟨.workbench, "Text and accents", .text, panes ++ [.tabBar], gct⟩
  | .breadcrumbFg => ⟨.workbench, "Breadcrumbs", .text, [.breadcrumbBg, .editor], gct⟩
  | .success => ⟨.infoPanel, "Infoview", .text, [.editor], gct⟩
  | .sidebar => ⟨.workbench, "Side bar", .fill, [], gct⟩
  | .sidebarFg => ⟨.workbench, "Side bar", .text, [.sidebar], g⟩
  | .sidebarTitle => ⟨.workbench, "Side bar", .text, [.sidebar], g⟩
  | .sectionHeader => ⟨.workbench, "Side bar", .textFill, [.sectionHeader, .sidebar], gct⟩
  | .sectionHeaderBorder => ⟨.workbench, "Side bar", .mark, [.sidebar], g⟩
  | .activityBar => ⟨.workbench, "Activity bar", .markFill, [.activityBar], g⟩
  | .activityBarInactiveFg => ⟨.workbench, "Activity bar", .mark, [.activityBar], g⟩
  | .activityBarActiveBorder => ⟨.workbench, "Activity bar", .mark, [.activityBar], no⟩
  | .activityBarActiveBg => ⟨.workbench, "Activity bar", .fill, [], g⟩
  | .activityBarBorder => ⟨.workbench, "Activity bar", .mark, [.activityBar, .titleBar], g⟩
  | .badge => ⟨.workbench, "Activity bar", .textFill, [.badge], g⟩
  | .tabBorder => ⟨.workbench, "Tabs", .mark, [.tabBarBorder, .tabActive], g⟩
  | .tabBarBorder => ⟨.workbench, "Tabs", .markFill, [.tabBarBorder], g⟩
  | .tabHover => ⟨.workbench, "Tabs", .textFill, [.tabHover], g⟩
  | .tabInactiveFg => ⟨.workbench, "Tabs", .text, [.tabBarBorder, .tabInactiveBg], g⟩
  | .tabUnfocusedActiveFg => ⟨.workbench, "Tabs", .text, [.tabActive, .tabActiveBg], g⟩
  | .breadcrumbBg => ⟨.workbench, "Breadcrumbs", .fill, [], g⟩
  | .breadcrumbFocusFg => ⟨.workbench, "Breadcrumbs", .text, [.breadcrumbBg, .editor], g⟩
  | .statusBarBorder => ⟨.statusGit, "Status bar", .mark, [.status], no⟩
  | .statusItemHoverBg => ⟨.statusGit, "Status bar", .fill, [], g⟩
  | .statusItemProminent => ⟨.statusGit, "Status bar", .textFill, [.statusItemProminent], gct⟩
  | .statusItemError => ⟨.statusGit, "Status bar", .textFill, [.statusItemError], gct⟩
  | .statusItemWarning => ⟨.statusGit, "Status bar", .textFill, [.statusItemWarning], gct⟩
  | .scrollbarSliderBg => ⟨.workbench, "Scrollbars", .fill, [], g⟩
  | .scrollbarSliderHoverBg => ⟨.workbench, "Scrollbars", .fill, [], g⟩
  | .scrollbarSliderActiveBg => ⟨.workbench, "Scrollbars", .fill, [], g⟩
  | .scrollbarShadow => ⟨.workbench, "Scrollbars", .mark, [.editor], g⟩
  | .focusBorder => ⟨.workbench, "Borders", .mark, [.input, .widget, .popup, .button], g⟩
  | .widget => ⟨.widgets, "Widgets and find", .textFill, [.widget], g⟩
  | .widgetBorder => ⟨.widgets, "Widgets and find", .mark, [.widget, .editor], g⟩
  | .widgetShadow => ⟨.widgets, "Widgets and find", .mark, [.editor], g⟩
  | .input => ⟨.widgets, "Inputs", .textFill, [.input], g⟩
  | .inputBorder => ⟨.widgets, "Inputs", .mark, [.input, .widget, .buttonSecondary], g⟩
  | .inputPlaceholder => ⟨.widgets, "Inputs", .text, [.input, .popup], g⟩
  | .dropdown => ⟨.widgets, "Inputs", .textFill, [.dropdown], no⟩
  | .dropdownBorder => ⟨.widgets, "Inputs", .mark, [.dropdown], no⟩
  | .button => ⟨.widgets, "Buttons", .textFill, [.button], g⟩
  | .buttonHoverBg => ⟨.widgets, "Buttons", .fill, [], g⟩
  | .buttonBorder => ⟨.widgets, "Buttons", .mark, [.button, .widget], g⟩
  | .buttonSecondary => ⟨.widgets, "Buttons", .textFill, [.buttonSecondary], g⟩
  | .listActiveSel => ⟨.workbench, "Lists", .textFill, [.listActiveSel], g⟩
  | .listInactiveSel => ⟨.workbench, "Lists", .textFill, [.listInactiveSel], g⟩
  | .listHover => ⟨.workbench, "Lists", .textFill, [.listHover], g⟩
  | .listFocusOutline =>
    ⟨.workbench, "Lists", .mark, [.listActiveSel, .sidebar, .suggestSelBg], g⟩
  | .listHighlight => ⟨.workbench, "Lists", .text, [.popup, .popupSel, .sidebar], g⟩
  | .menu => ⟨.widgets, "Menus", .textFill, [.menu], g⟩
  | .menuSel => ⟨.widgets, "Menus", .textFill, [.menuSel], g⟩
  | .menuBorder => ⟨.widgets, "Menus", .mark, [.menu], g⟩
  | .menuSeparator => ⟨.widgets, "Menus", .mark, [.menu], g⟩
  | .suggest => ⟨.widgets, "Completion", .textFill, [.suggest], g⟩
  | .suggestSelBg => ⟨.widgets, "Completion", .fill, [], g⟩
  | .suggestBorder => ⟨.widgets, "Completion", .mark, [.suggest], g⟩
  | .suggestHighlight => ⟨.widgets, "Completion", .text, [.suggest, .suggestSelBg], g⟩
  | .hover => ⟨.widgets, "Hover", .textFill, [.hover], g⟩
  | .hoverBorder => ⟨.widgets, "Hover", .mark, [.hover], g⟩
  | .notification => ⟨.widgets, "Notifications", .textFill, [.notification], g⟩
  | .notificationBorder => ⟨.widgets, "Notifications", .mark, [.notification], g⟩
  | .notificationHeader => ⟨.widgets, "Notifications", .textFill, [.notificationHeader], no⟩
  | .peekBorder => ⟨.widgets, "Peek", .mark, [.peekEditorBg], no⟩
  | .peekTitle => ⟨.widgets, "Peek", .textFill, [.peekTitle], no⟩
  | .peekEditorBg => ⟨.widgets, "Peek", .fill, [], no⟩
  | .peekResult => ⟨.widgets, "Peek", .textFill, [.peekResult], no⟩
  | .peekMatchBg => ⟨.widgets, "Peek", .fill, [], no⟩
  | .titleBar => ⟨.workbench, "Title and command bar", .textFill, [.titleBar], g⟩
  | .titleBarBorder => ⟨.workbench, "Title and command bar", .mark, [.titleBar], no⟩
  | .commandBarBorder =>
    ⟨.workbench, "Title and command bar", .mark, [.commandBar, .titleBar], g⟩
  | .editorGroupBorder => ⟨.workbench, "Borders", .mark, [.editor, .titleBar], g⟩
  | .iconFg => ⟨.workbench, "Toolbars", .mark, [.editor, .widget, .panel, .sidebar], g⟩
  | .toolbarHoverBg => ⟨.workbench, "Toolbars", .fill, [], g⟩
  | .sashHover => ⟨.workbench, "Borders", .mark, [.titleBar], g⟩
  | .pickerGroup => ⟨.widgets, "Popups and quick pick", .text, [.popup], g⟩
  | .pickerGroupBorder => ⟨.widgets, "Popups and quick pick", .mark, [.popup], g⟩
  | .banner => ⟨.workbench, "Title and command bar", .textFill, [.banner], gct⟩
  | .bannerIcon => ⟨.workbench, "Title and command bar", .mark, [.banner], g⟩
  -- Infoview
  | .infoGoal => ⟨.infoPanel, "Infoview", .text, [.editor], g⟩
  | .infoHyp => ⟨.infoPanel, "Infoview", .text, [.editor], g⟩
  | .infoTurnstile => ⟨.infoPanel, "Infoview", .text, [.editor], g⟩
  | .infoCase => ⟨.infoPanel, "Infoview", .text, [.editor], g⟩
  | .infoStale => ⟨.infoPanel, "Infoview", .text, [.editor], gct⟩
  -- Panel
  | .panelHeader => ⟨.infoPanel, "Panel", .textFill, [.panelHeader], gct⟩
  | .panelSel => ⟨.infoPanel, "Panel", .textFill, [.panelSel], gct⟩
  | .panelError => ⟨.infoPanel, "Panel", .text, [.panel, .editor, .widget], gct⟩
  | .panelEdge => ⟨.infoPanel, "Panel", .mark, [.panel, .editor], c⟩
  | .findEdge => ⟨.widgets, "Widgets and find", .mark, [.widget, .editor], c⟩
  | .progress => ⟨.editor, "Text and gutter", .mark, [.gutter, .editor], gct⟩
  | .panel => ⟨.infoPanel, "Panel", .textFill, [.panel], g⟩
  | .panelBorder => ⟨.infoPanel, "Panel", .mark, [.panel, .titleBar], g⟩
  | .panelTitleInactive => ⟨.infoPanel, "Panel", .text, [.panel], g⟩
  -- Diagnostics
  | .diagError => ⟨.statusGit, "Diagnostics", .text, code, gct⟩
  | .diagWarning => ⟨.statusGit, "Diagnostics", .text, code, gct⟩
  | .diagInfo => ⟨.statusGit, "Diagnostics", .text, code, gct⟩
  | .msgError => ⟨.statusGit, "Messages", .text, [.editor, .notification, .widget], gct⟩
  | .msgWarning => ⟨.statusGit, "Messages", .text, [.editor, .notification, .widget], gct⟩
  | .msgInfo => ⟨.statusGit, "Messages", .text, [.editor, .notification, .widget], gct⟩
  | .lensError => ⟨.statusGit, "Error lens", .text, [.editor, .currentLineBg], gct⟩
  | .lensWarning => ⟨.statusGit, "Error lens", .text, [.editor, .currentLineBg], gct⟩
  | .lensInfo => ⟨.statusGit, "Error lens", .text, [.editor, .currentLineBg], gct⟩
  | .diagHint => ⟨.statusGit, "Diagnostics", .mark, [.editor], no⟩
  -- Git
  | .gitAdded => ⟨.statusGit, "Git marks", .text, [.editor, .gutter, .sidebar], gct⟩
  | .gitModified => ⟨.statusGit, "Git marks", .text, [.editor, .gutter, .sidebar], gct⟩
  | .gitDeleted => ⟨.statusGit, "Git marks", .text, [.editor, .gutter, .sidebar], gct⟩
  | .diffAddedBg => ⟨.statusGit, "Diff", .fill, [], gct⟩
  | .diffRemovedBg => ⟨.statusGit, "Diff", .fill, [], gct⟩
  | .diffAddedTextBg => ⟨.statusGit, "Diff", .fill, [], gct⟩
  | .diffRemovedTextBg => ⟨.statusGit, "Diff", .fill, [], gct⟩
  | .gitTreeAdded => ⟨.statusGit, "Git tree", .text, tree, gct⟩
  | .gitTreeModified => ⟨.statusGit, "Git tree", .text, tree, gct⟩
  | .gitTreeDeleted => ⟨.statusGit, "Git tree", .text, tree, gct⟩
  | .gitTreeUntracked => ⟨.statusGit, "Git tree", .text, tree, gct⟩
  | .gitTreeIgnored => ⟨.statusGit, "Git tree", .text, tree, no⟩
  | .gitTreeConflict => ⟨.statusGit, "Git tree", .text, tree, gct⟩
  -- Terminal
  | .terminal => ⟨.terminal, "Terminal", .textFill, [.terminal], gct⟩
  | .terminalCursor => ⟨.terminal, "Terminal", .mark, [.terminal], g⟩
  | .terminalSelectionBg => ⟨.terminal, "Terminal", .fill, [], gct⟩
  | .ansiBlack => ⟨.terminal, "ANSI colours", .text, ansi, gc⟩
  | .ansiRed => ⟨.terminal, "ANSI colours", .text, ansi, gc⟩
  | .ansiGreen => ⟨.terminal, "ANSI colours", .text, ansi, gc⟩
  | .ansiYellow => ⟨.terminal, "ANSI colours", .text, ansi, gc⟩
  | .ansiBlue => ⟨.terminal, "ANSI colours", .text, ansi, gc⟩
  | .ansiMagenta => ⟨.terminal, "ANSI colours", .text, ansi, gc⟩
  | .ansiCyan => ⟨.terminal, "ANSI colours", .text, ansi, gc⟩
  | .ansiWhite => ⟨.terminal, "ANSI colours", .text, ansi, gc⟩
  | .ansiBrightBlack => ⟨.terminal, "Bright ANSI colours", .text, ansi, gc⟩
  | .ansiBrightRed => ⟨.terminal, "Bright ANSI colours", .text, ansi, gc⟩
  | .ansiBrightGreen => ⟨.terminal, "Bright ANSI colours", .text, ansi, gc⟩
  | .ansiBrightYellow => ⟨.terminal, "Bright ANSI colours", .text, ansi, gc⟩
  | .ansiBrightBlue => ⟨.terminal, "Bright ANSI colours", .text, ansi, gc⟩
  | .ansiBrightMagenta => ⟨.terminal, "Bright ANSI colours", .text, ansi, gc⟩
  | .ansiBrightCyan => ⟨.terminal, "Bright ANSI colours", .text, ansi, gc⟩
  | .ansiBrightWhite => ⟨.terminal, "Bright ANSI colours", .text, ansi, gc⟩

/-- The designer's tab the slot is on (never a virtual one). -/
def tab (sl : ThemeSlot) : Tab := sl.info.tab

/-- The role subheading inside the tab of the slot. -/
def heading (sl : ThemeSlot) : String := sl.info.heading

/-- What the colors of the slot paint. -/
def paints (sl : ThemeSlot) : Paints := sl.info.paints

/-- The surfaces the slot's foreground is drawn on, the usual one first (`Info.surfaces`). -/
def surfaces (sl : ThemeSlot) : List ThemeSlot := sl.info.surfaces

/-- The usual surface of the slot's foreground: itself when it has its own surface, `none` for a
fill. -/
def surface (sl : ThemeSlot) : Option ThemeSlot := sl.surfaces.head?

/-- True if front end `fe` draws the slot. -/
def drawnIn (sl : ThemeSlot) (fe : FrontEnd) : Bool := sl.info.reach.has fe

/-- True if any front end draws the slot (the others are kept for a complete theme file). -/
def drawn (sl : ThemeSlot) : Bool := FrontEnd.all.any sl.drawnIn

/-- True if only the GUI draws the slot (with or without its pixel chrome). -/
def guiOnly (sl : ThemeSlot) : Bool := sl.drawn && !sl.drawnIn .terminal

/-- True if only the terminal draws the slot. -/
def terminalOnly (sl : ThemeSlot) : Bool :=
  sl.drawnIn .terminal && !sl.drawnIn .gui && !sl.drawnIn .guiCells

/-- The slots on tab `tb`, in `all`'s order. -/
def onTab (tb : Tab) : Array ThemeSlot := all.filter (·.tab == tb)

/-- The subheadings of tab `tb`, in the designer's order (every slot's `heading` is one of its
tab's). -/
def headings : Tab → List String
  | .palette | .check => []
  | .editor =>
    ["Text and gutter", "Current line and selection", "Highlights", "Guides and whitespace",
      "Overlays"]
  | .syntax => ["Keywords", "Names", "Literals", "Comments", "Plain text"]
  | .workbench =>
    ["Title and command bar", "Activity bar", "Side bar", "Tabs", "Breadcrumbs", "Lists",
      "Borders", "Scrollbars", "Toolbars", "Text and accents"]
  | .widgets =>
    ["Popups and quick pick", "Widgets and find", "Inputs", "Buttons", "Menus", "Completion",
      "Hover", "Notifications", "Peek"]
  | .statusGit =>
    ["Status bar", "Diagnostics", "Messages", "Error lens", "Git marks", "Diff", "Git tree"]
  | .infoPanel => ["Infoview", "Panel"]
  | .terminal => ["Terminal", "ANSI colours", "Bright ANSI colours"]

end ThemeSlot

end Ideil.UI
