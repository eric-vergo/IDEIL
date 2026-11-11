/-!
# Theme slots (WP3-U10a)

Every named colour role of the design, grouped as the theme editor (U10b) lists them. A
`ThemeSpec` (`Ideil/UI/ThemeSpec.lean`) gives each slot a `Style`; `Theme.ofSpec` turns it into
the `Theme` the views draw with. Slots that only carry a colour use one component: the `bg` of
`*Bg` slots, `sidebar`, `tabActiveBg`, `tabInactiveBg`; the `fg` of the line / edge colours
(`borderLine`, `tabUnderline`, `panelEdge`, `findEdge`, `abbrevFg`, `msg*`). Some slots
(`commandBar`, `accent`, `breadcrumbFg`, `success`, `indentGuide`, `progress`, `info*`, `lens*`,
`git*`, `diff*`, `borderActive`, `currentLineBorder`) are for later packages; `Theme` does not
read them yet. `key` is the text-format key (`docs/THEMES.md`).

Round 5 V2: 114 slots for the VS Code roles IDEiL had none for (activity bar, tab hover / borders,
lists, inputs, buttons, badges, scrollbar slider states, menus, widgets, notifications, peek, the
terminal and its 16 ANSI colours, …), each appended at the end of its group (the constructor order
is `all`'s order, so `index` is the constructor index); the VS Code key behind every slot is in
`Ideil/UI/ThemeVsCode.lean`. Most are for V3's chrome; the GUI backend reads `cursor`,
`borderLine`, `editor` and `ansi*` (`IdeilGui.Palette`).
-/

namespace Ideil.UI

inductive ThemeSlot where
  -- Editor
  | editor
  | gutter
  | gutterCurrent
  | currentLineBg
  | selection
  | trailingWsBg
  | bracketMatchBg
  | findMatchBg
  | findCurrentBg
  | abbrevFg
  | indentGuide
  | currentLineBorder
  -- round 5 V2
  | indentGuideActive
  | bracketMatchBorder
  | selectionHighlightBg
  | wordHighlightBg
  | inactiveSelectionBg
  | cursor
  | whitespace
  | hoverHighlightBg
  | ruler
  | codeLens
  | linkActive
  | stickyScrollBg
  -- Tokens
  | tokKeyword
  | tokHashCommand
  | tokComment
  | tokDocComment
  | tokString
  | tokInterp
  | tokChar
  | tokNumber
  | tokAttribute
  | tokSorry
  | tokSymbol
  | tokIdent
  | tokText
  -- Semantic
  | semFunction
  | semVariable
  | semProperty
  -- Chrome
  | tabBar
  | tabActive
  | tabActiveBg
  | tabInactiveBg
  | tabUnderline
  | border
  | borderLine
  | borderActive
  | header
  | dim
  | status
  | confirm
  | popup
  | popupSel
  | promptBorder
  | helpBorder
  | commandBar
  | accent
  | breadcrumbFg
  | success
  | sidebar
  -- round 5 V2
  | sidebarFg
  | sidebarTitle
  | sectionHeader
  | sectionHeaderBorder
  | activityBar
  | activityBarInactiveFg
  | activityBarActiveBorder
  | activityBarActiveBg
  | activityBarBorder
  | badge
  | tabBorder
  | tabBarBorder
  | tabHover
  | tabInactiveFg
  | tabUnfocusedActiveFg
  | breadcrumbBg
  | breadcrumbFocusFg
  | statusBarBorder
  | statusItemHoverBg
  | statusItemProminent
  | statusItemError
  | statusItemWarning
  | scrollbarSliderBg
  | scrollbarSliderHoverBg
  | scrollbarSliderActiveBg
  | scrollbarShadow
  | focusBorder
  | widget
  | widgetBorder
  | widgetShadow
  | input
  | inputBorder
  | inputPlaceholder
  | dropdown
  | dropdownBorder
  | button
  | buttonHoverBg
  | buttonBorder
  | buttonSecondary
  | listActiveSel
  | listInactiveSel
  | listHover
  | listFocusOutline
  | listHighlight
  | menu
  | menuSel
  | menuBorder
  | menuSeparator
  | suggest
  | suggestSelBg
  | suggestBorder
  | suggestHighlight
  | hover
  | hoverBorder
  | notification
  | notificationBorder
  | notificationHeader
  | peekBorder
  | peekTitle
  | peekEditorBg
  | peekResult
  | peekMatchBg
  | titleBar
  | titleBarBorder
  | commandBarBorder
  | editorGroupBorder
  | iconFg
  | toolbarHoverBg
  | sashHover
  | pickerGroup
  | pickerGroupBorder
  -- Infoview
  | infoGoal
  | infoHyp
  | infoTurnstile
  | infoCase
  | infoStale
  -- Panel
  | panelHeader
  | panelSel
  | panelError
  | panelEdge
  | findEdge
  | progress
  -- round 5 V2
  | panel
  | panelBorder
  | panelTitleInactive
  -- Diagnostics
  | diagError
  | diagWarning
  | diagInfo
  | msgError
  | msgWarning
  | msgInfo
  | lensError
  | lensWarning
  | lensInfo
  -- round 5 V2
  | diagHint
  -- Git
  | gitAdded
  | gitModified
  | gitDeleted
  | diffAddedBg
  | diffRemovedBg
  -- round 5 V2
  | diffAddedTextBg
  | diffRemovedTextBg
  | gitTreeAdded
  | gitTreeModified
  | gitTreeDeleted
  | gitTreeUntracked
  | gitTreeIgnored
  | gitTreeConflict
  -- Terminal (round 5 V2)
  | terminal
  | terminalCursor
  | terminalSelectionBg
  | ansiBlack
  | ansiRed
  | ansiGreen
  | ansiYellow
  | ansiBlue
  | ansiMagenta
  | ansiCyan
  | ansiWhite
  | ansiBrightBlack
  | ansiBrightRed
  | ansiBrightGreen
  | ansiBrightYellow
  | ansiBrightBlue
  | ansiBrightMagenta
  | ansiBrightCyan
  | ansiBrightWhite
deriving Repr, BEq, Inhabited

namespace ThemeSlot

/-- Every slot, in editor order (grouped). -/
def all : Array ThemeSlot := #[
  .editor, .gutter, .gutterCurrent, .currentLineBg, .selection, .trailingWsBg, .bracketMatchBg, .findMatchBg, .findCurrentBg, .abbrevFg, .indentGuide, .currentLineBorder, .indentGuideActive, .bracketMatchBorder, .selectionHighlightBg, .wordHighlightBg, .inactiveSelectionBg, .cursor, .whitespace, .hoverHighlightBg, .ruler, .codeLens, .linkActive, .stickyScrollBg,
  .tokKeyword, .tokHashCommand, .tokComment, .tokDocComment, .tokString, .tokInterp, .tokChar, .tokNumber, .tokAttribute, .tokSorry, .tokSymbol, .tokIdent, .tokText,
  .semFunction, .semVariable, .semProperty,
  .tabBar, .tabActive, .tabActiveBg, .tabInactiveBg, .tabUnderline, .border, .borderLine, .borderActive, .header, .dim, .status, .confirm, .popup, .popupSel, .promptBorder, .helpBorder, .commandBar, .accent, .breadcrumbFg, .success, .sidebar, .sidebarFg, .sidebarTitle, .sectionHeader, .sectionHeaderBorder, .activityBar, .activityBarInactiveFg, .activityBarActiveBorder, .activityBarActiveBg, .activityBarBorder, .badge, .tabBorder, .tabBarBorder, .tabHover, .tabInactiveFg, .tabUnfocusedActiveFg, .breadcrumbBg, .breadcrumbFocusFg, .statusBarBorder, .statusItemHoverBg, .statusItemProminent, .statusItemError, .statusItemWarning, .scrollbarSliderBg, .scrollbarSliderHoverBg, .scrollbarSliderActiveBg, .scrollbarShadow, .focusBorder, .widget, .widgetBorder, .widgetShadow, .input, .inputBorder, .inputPlaceholder, .dropdown, .dropdownBorder, .button, .buttonHoverBg, .buttonBorder, .buttonSecondary, .listActiveSel, .listInactiveSel, .listHover, .listFocusOutline, .listHighlight, .menu, .menuSel, .menuBorder, .menuSeparator, .suggest, .suggestSelBg, .suggestBorder, .suggestHighlight, .hover, .hoverBorder, .notification, .notificationBorder, .notificationHeader, .peekBorder, .peekTitle, .peekEditorBg, .peekResult, .peekMatchBg, .titleBar, .titleBarBorder, .commandBarBorder, .editorGroupBorder, .iconFg, .toolbarHoverBg, .sashHover, .pickerGroup, .pickerGroupBorder,
  .infoGoal, .infoHyp, .infoTurnstile, .infoCase, .infoStale,
  .panelHeader, .panelSel, .panelError, .panelEdge, .findEdge, .progress, .panel, .panelBorder, .panelTitleInactive,
  .diagError, .diagWarning, .diagInfo, .msgError, .msgWarning, .msgInfo, .lensError, .lensWarning, .lensInfo, .diagHint,
  .gitAdded, .gitModified, .gitDeleted, .diffAddedBg, .diffRemovedBg, .diffAddedTextBg, .diffRemovedTextBg, .gitTreeAdded, .gitTreeModified, .gitTreeDeleted, .gitTreeUntracked, .gitTreeIgnored, .gitTreeConflict,
  .terminal, .terminalCursor, .terminalSelectionBg, .ansiBlack, .ansiRed, .ansiGreen, .ansiYellow, .ansiBlue, .ansiMagenta, .ansiCyan, .ansiWhite, .ansiBrightBlack, .ansiBrightRed, .ansiBrightGreen, .ansiBrightYellow, .ansiBrightBlue, .ansiBrightMagenta, .ansiBrightCyan, .ansiBrightWhite]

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

/-- F-4 (QA6-410): the slots that only use their background colour (`*Bg`, `sidebar`): Enter
opens the picker on the background for them. -/
def bgOnly (sl : ThemeSlot) : Bool := sl.key.endsWith "Bg" || sl == .sidebar

/-- The slot of a text-format key. -/
def ofKey? (k : String) : Option ThemeSlot := all.find? (·.key == k)

/-- Position in `all` (round 5 V2: the constructor index; `all` lists the constructors in order,
unit-checked). -/
def index (sl : ThemeSlot) : Nat := sl.ctorIdx

end ThemeSlot

end Ideil.UI
