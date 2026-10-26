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
  -- Git
  | gitAdded
  | gitModified
  | gitDeleted
  | diffAddedBg
  | diffRemovedBg
deriving Repr, BEq, Inhabited

namespace ThemeSlot

/-- Every slot, in editor order (grouped). -/
def all : Array ThemeSlot := #[
  .editor, .gutter, .gutterCurrent, .currentLineBg, .selection, .trailingWsBg, .bracketMatchBg, .findMatchBg, .findCurrentBg, .abbrevFg, .indentGuide, .currentLineBorder,
  .tokKeyword, .tokHashCommand, .tokComment, .tokDocComment, .tokString, .tokInterp, .tokChar, .tokNumber, .tokAttribute, .tokSorry, .tokSymbol, .tokIdent, .tokText,
  .semFunction, .semVariable, .semProperty,
  .tabBar, .tabActive, .tabActiveBg, .tabInactiveBg, .tabUnderline, .border, .borderLine, .borderActive, .header, .dim, .status, .confirm, .popup, .popupSel, .promptBorder, .helpBorder, .commandBar, .accent, .breadcrumbFg, .success, .sidebar,
  .infoGoal, .infoHyp, .infoTurnstile, .infoCase, .infoStale,
  .panelHeader, .panelSel, .panelError, .panelEdge, .findEdge, .progress,
  .diagError, .diagWarning, .diagInfo, .msgError, .msgWarning, .msgInfo, .lensError, .lensWarning, .lensInfo,
  .gitAdded, .gitModified, .gitDeleted, .diffAddedBg, .diffRemovedBg]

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
  | .diagError => "Diagnostics"
  | .diagWarning => "Diagnostics"
  | .diagInfo => "Diagnostics"
  | .msgError => "Diagnostics"
  | .msgWarning => "Diagnostics"
  | .msgInfo => "Diagnostics"
  | .lensError => "Diagnostics"
  | .lensWarning => "Diagnostics"
  | .lensInfo => "Diagnostics"
  | .gitAdded => "Git"
  | .gitModified => "Git"
  | .gitDeleted => "Git"
  | .diffAddedBg => "Git"
  | .diffRemovedBg => "Git"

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
  | .diagError => "diag.error"
  | .diagWarning => "diag.warning"
  | .diagInfo => "diag.info"
  | .msgError => "diag.messageError"
  | .msgWarning => "diag.messageWarning"
  | .msgInfo => "diag.messageInfo"
  | .lensError => "diag.lensError"
  | .lensWarning => "diag.lensWarning"
  | .lensInfo => "diag.lensInfo"
  | .gitAdded => "git.added"
  | .gitModified => "git.modified"
  | .gitDeleted => "git.deleted"
  | .diffAddedBg => "git.diffAddedBg"
  | .diffRemovedBg => "git.diffRemovedBg"

/-- F-4 (QA6-410): the slots that only use their background colour (`*Bg`, `sidebar`): Enter
opens the picker on the background for them. -/
def bgOnly (sl : ThemeSlot) : Bool := sl.key.endsWith "Bg" || sl == .sidebar

/-- The slot of a text-format key. -/
def ofKey? (k : String) : Option ThemeSlot := all.find? (·.key == k)

/-- Position in `all`. -/
def index (sl : ThemeSlot) : Nat := (all.findIdx? (· == sl)).getD 0

end ThemeSlot

end Ideil.UI
