/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Screen
import Ideil.Lang.Lex
import Ideil.UI.ThemeSlot

/-!
# Theme

Every style `View` and `BuildPanel` draw with. `Theme.dark` is the default; it keeps the
terminal's own colours for the editor text (`editor := {}`) and the 16 ANSI colours for
diagnostics, which the pty tests read back as colour names (`fg == "red"`). Syntax token
colours are truecolour (VS Code Dark+); `Ansi` quantises them for smaller terminals.

`Severity` lives here (not in `State`) because the theme maps it to styles and `State`
imports the theme.
-/

namespace Ideil.UI

open Ideil.Term

/-- A diagnostic's severity. -/
inductive Severity where
  /-- An error. -/
  | error
  /-- A warning. -/
  | warning
  /-- Information (and hints). -/
  | info
deriving Repr, BEq, DecidableEq, Inhabited

/-- `error`, `warning`, `info`: the word messages and Problems rows print, also the codicon's name
(`Infoview`, `Panel` and `View` use it). -/
def Severity.word : Severity → String
  | .error => "error" | .warning => "warning" | .info => "info"

namespace Theme

/-- Diagnostic text: the 8 standard colours, underlined. -/
def diagDefault : Severity → Style
  | .error => { fg := Color.red, underline := true }
  | .warning => { fg := Color.yellow, underline := true }
  | .info => { fg := Color.blue, underline := true }

/-- Message-line colour: a brighter red than the underline, for contrast on dark
backgrounds. -/
def messageFgDefault : Severity → Color
  | .error => .bright 1
  | sev => (diagDefault sev).fg

/-- VS Code Dark+ token colours, one slot per lexer / semantic kind (`Ideil.Lang.Lex.Kind`):
`tok.*` are the lexer kinds, `sem.*` the semantic-overlay kinds (`variable`, `property`,
`function`; semantic `keyword` / `sorry` reuse the lexer slots). `text` and `ident` keep the
editor's colours. -/
def tokenDark : Ideil.Lang.Lex.Kind → Style
  | .keyword => { fg := .rgb 0x56 0x9C 0xD6, bold := true }
  | .hashCommand => { fg := .rgb 0xC5 0x86 0xC0, bold := true }
  | .comment => { fg := .rgb 0x6A 0x99 0x55, italic := true }
  | .docComment => { fg := .rgb 0x6A 0x99 0x55 }
  | .string => { fg := .rgb 0xCE 0x91 0x78 }
  | .interp => { fg := .rgb 0x56 0x9C 0xD6 }
  | .char => { fg := .rgb 0xCE 0x91 0x78 }
  | .number => { fg := .rgb 0xB5 0xCE 0xA8 }
  | .attribute => { fg := .rgb 0xC5 0x86 0xC0 }
  | .sorry => { fg := .rgb 0xF4 0x47 0x47, bold := true }
  | .function => { fg := .rgb 0xDC 0xDC 0xAA }
  | .variable => { fg := .rgb 0x9C 0xDC 0xFE }
  | .property => { fg := .rgb 0x4E 0xC9 0xB0 }
  | .symbol => {}
  | .ident => {}
  | .text => {}

/-- The same slots for a 16-colour terminal (`IDEIL_COLORS=16`): hand-picked ANSI colours, since
quantising Dark+ maps comments and strings both to grey. Never plain `red` (the pty tests read a
red fg as "diagnostic"). -/
def token16 : Ideil.Lang.Lex.Kind → Style
  | .keyword => { fg := .std 4, bold := true }
  | .hashCommand => { fg := .std 5, bold := true }
  | .comment => { fg := .std 2, italic := true }
  | .docComment => { fg := .std 2 }
  | .string => { fg := .std 3 }
  | .interp => { fg := .std 4 }
  | .char => { fg := .std 3 }
  | .number => { fg := .bright 2 }
  | .attribute => { fg := .std 5 }
  | .sorry => { fg := .bright 1, bold := true }
  | .function => { fg := .bright 3 }
  | .variable => { fg := .bright 6 }
  | .property => { fg := .std 6 }
  | .symbol => {}
  | .ident => {}
  | .text => {}

/-- The error lens (dimmed diagnostic text after a line): italic, severity colour. -/
def lensDefault : Severity → Style
  | .error => { fg := .rgb 0xF1 0x4C 0x4C, italic := true }
  | .warning => { fg := .rgb 0xCC 0xA7 0x00, italic := true }
  | .info => { fg := .rgb 0x37 0x94 0xFF, italic := true }

/-- The same for a 16-colour terminal (never plain `red`: the pty tests read it as "diagnostic"). -/
def lens16 : Severity → Style
  | .error => { fg := .bright 1, italic := true }
  | .warning => { fg := .std 3, italic := true }
  | .info => { fg := .std 4, italic := true }

end Theme

/-- Every style the views and the pixel painters draw with; `Theme.ofSpec` builds one from a
`ThemeSpec`, the hand-built `dark`, `dark16` and `gui` serve the defaults. -/
structure Theme where
  /-- Base style of editor text. TUI default: the terminal's colours (the "plain cell" test). -/
  editor : Style := {}
  /-- The line numbers. -/
  gutter : Style := { fg := Color.gray }
  /-- The cursor line's number. -/
  gutterCurrent : Style := { bold := true }
  /-- Background of the cursor line (GUI theme: `rgb 0x28 0x28 0x28`). -/
  currentLineBg : Color := .default
  /-- Selected text. -/
  selection : Style := { bg := .rgb 0x26 0x4F 0x78 }
  /-- The tab strip and its inactive tabs. -/
  tabBar : Style := { reverse := true }
  /-- The active tab. -/
  tabActive : Style := { bold := true }
  /-- Pane borders (terminal cells). -/
  border : Style := { fg := Color.gray }
  /-- Pane headers (` Goals`). -/
  header : Style := { bold := true }
  /-- Dim text: `(no goals)`, the `F1 commands` hint. -/
  dim : Style := { fg := Color.gray }
  /-- The status bar. -/
  status : Style := { reverse := true }
  /-- Message line while a confirmation is pending (Ctrl-Q on a dirty buffer). -/
  confirm : Style := { fg := Color.yellow, bold := true }
  /-- Diagnostic underline / text colour. Must stay `std` colours (pty tests). -/
  diag : Severity → Style := Theme.diagDefault
  /-- The message line's text colour per severity. -/
  messageFg : Severity → Color := Theme.messageFgDefault
  /-- Syntax colours: lexer kinds and semantic kinds. -/
  token : Ideil.Lang.Lex.Kind → Style := Theme.tokenDark
  /-- Trailing whitespace (not on the cursor line). -/
  trailingWsBg : Color := .rgb 0x5A 0x1D 0x1D
  /-- Both cells of the bracket pair around the cursor (also bold). -/
  bracketMatchBg : Color := .rgb 0x3A 0x3D 0x41
  /-- Find matches (`State.findMatches?`). -/
  findMatchBg : Color := .rgb 0x62 0x33 0x15
  /-- The current find match. -/
  findCurrentBg : Color := .rgb 0x51 0x5C 0x6A
  /-- Pending unicode abbreviation `\abc` (underlined). -/
  abbrevFg : Color := .rgb 0x56 0x9C 0xD6
  /-- Popups: completion, menus, the quick pick. -/
  popup : Style := { bg := .idx 236 }
  /-- The selected row of a popup. -/
  popupSel : Style := { reverse := true }
  /-- Prompt box border and title. -/
  promptBorder : Style := { bold := true }
  /-- Build panel header, selected line, error lines. -/
  panelHeader : Style := { reverse := true, bold := true }
  /-- The panel's selected line. -/
  panelSel : Style := { reverse := true }
  /-- The panel's error lines. -/
  panelError : Style := { fg := Color.red }
  /-- Help box border. -/
  helpBorder : Style := { bold := true }
  /-- The pane edge lines of the GUI decorations (`View.decorations`; the terminal ignores
  them, as it ignores the other decoration fields below up to `radiusPx`). -/
  borderLine : Color := .rgb 0x47 0x47 0x47
  /-- The active tab's background (GUI decorations); the fallback surface of the pixel
  widgets. -/
  tabActiveBg : Color := .rgb 0x1E 0x1E 0x1E
  /-- The inactive tabs' background (GUI decorations). -/
  tabInactiveBg : Color := .rgb 0x2D 0x2D 0x2D
  /-- The accent line on top of the active tab (GUI decorations). -/
  tabUnderline : Color := .rgb 0x37 0x94 0xFF
  /-- The panel's top edge (GUI decorations). -/
  panelEdge : Color := .rgb 0x47 0x47 0x47
  /-- The find bar's top edge (GUI decorations). -/
  findEdge : Color := .rgb 0x45 0x45 0x45
  /-- The decorations' corner radius in points (0 = square). -/
  radiusPx : Nat := 6
  /-- Sidebar background (`default` in the terminal; Dark+ `#252526` in `Theme.gui`). -/
  sidebarBg : Color := .default
  /-- The gutter's `▎` from the elaborating line down (`EditorDoc.progressLine`). -/
  progress : Style := { fg := .rgb 0xE0 0x90 0x30 }
  /-- The error lens text after a line with a diagnostic (`State.errorLens`). -/
  lens : Severity → Style := Theme.lensDefault
  /-- A border while it is dragged (terminal cells; the GUI draws a thick `accent` line),
  the command bar's centre box, the bar's active layout glyphs. -/
  borderActive : Style := { fg := .rgb 0x37 0x94 0xFF }
  /-- The command bar's centre box. -/
  commandBar : Style := { fg := .rgb 0xCC 0xCC 0xCC, bg := .rgb 0x3C 0x3C 0x3C }
  /-- The accent colour: a dragged border in the GUI, active glyphs, links, focus fallbacks. -/
  accent : Style := { fg := .rgb 0x37 0x94 0xFF }
  /-- `Goals accomplished ✓` in the infoview (slot `chrome.success`). -/
  success : Style := { fg := .rgb 0x89 0xD1 0x85 }
  /-- Metavariables (`?m.5`) in goal text (slot `infoview.stale`). -/
  infoStale : Style := { fg := Color.gray }
  /-- Git marks (tree suffix, gutter `▎`/`▔`): added / untracked, modified, deleted. -/
  gitAdded : Style := { fg := .rgb 0x81 0xB8 0x8B }
  /-- Git marks of modified lines and files. -/
  gitModified : Style := { fg := .rgb 0xE2 0xC0 0x8D }
  /-- Git marks of deleted lines and files. -/
  gitDeleted : Style := { fg := .rgb 0xC7 0x4E 0x39 }
  /-- The diff tab's backgrounds: added / changed right lines, removed / changed left
  lines. -/
  diffAddedBg : Color := .rgb 0x37 0x3D 0x29
  /-- The diff tab's removed / changed left lines. -/
  diffRemovedBg : Color := .rgb 0x4B 0x18 0x18
  /-- The breadcrumbs row (slot `chrome.breadcrumbFg`). The declaration marks use `success`
  (`✓`), the warning / error diagnostic colours (`?` `!` / `✗`) and `dim` (`⟳`). -/
  breadcrumbFg : Style := { fg := .rgb 0xA9 0xA9 0xA9 }
  /-- The indent guides `│` (slot `editor.indentGuide`). -/
  indentGuide : Style := { fg := .rgb 0x40 0x40 0x40 }
  /-- Markdown headings. The Markdown preview's styles (`Ideil.UI.Markdown.render`, this one to
  `mdRule`) derive from the slots above (no `ThemeSlot` of their own; `Theme.ofSpec` maps them the
  same way); emphasis is italic for the terminal, the GUI ignores italic and the colour carries
  it. -/
  mdHeading : Style := { token .keyword with bold := true }
  /-- Markdown emphasis. -/
  mdEmph : Style := { token .attribute with italic := true }
  /-- Markdown code spans. -/
  mdCode : Style := token .string
  /-- Markdown links (the only underlined style). -/
  mdLink : Style := { accent with underline := true }
  /-- Markdown block quotes. -/
  mdQuote : Style := dim
  /-- Markdown rules and table borders. -/
  mdRule : Style := { fg := borderLine }
  /-- Every slot's style (`ThemeSlot.all` order, quantised for the terminal), so code
  can name any slot (`Theme.get`), also the slots without a field (the pixel chrome, the GUI
  backend's palette); empty for the hand-built themes (`dark`, `gui`, `dark16`). -/
  slots : Array Style := #[]

namespace Theme
/-- The terminal default: the terminal's own editor colours, Dark+ tokens, the ANSI diagnostics. -/
def dark : Theme := {}
/-- `dark` for a 16-colour terminal: hand-picked token colours instead of quantised Dark+. -/
def dark16 : Theme where
  token := Theme.token16
  trailingWsBg := Color.std 1
  bracketMatchBg := Color.std 4
  findMatchBg := Color.std 3
  findCurrentBg := Color.std 6
  abbrevFg := Color.std 4
  progress := { fg := Color.std 3 }
  lens := Theme.lens16
  borderActive := { fg := Color.blue }
  commandBar := { reverse := true }
  accent := { fg := Color.blue }
  success := { fg := Color.green }
  gitAdded := { fg := Color.green }
  gitModified := { fg := Color.yellow }
  gitDeleted := { fg := .bright 1 }
  diffAddedBg := Color.green
  diffRemovedBg := Color.red
  breadcrumbFg := { fg := Color.gray }
  indentGuide := { fg := Color.gray }
/-- The GUI's Dark+ chrome (sidebar `#252526`, editor `#1E1E1E`, tabs `#1E1E1E` active /
`#2D2D2D` inactive, borders `#474747`, accent `#3794FF`); `IdeilGui.run` uses it. -/
def gui : Theme := { dark with
  currentLineBg := .rgb 0x28 0x28 0x28
  tabBar := { fg := .rgb 0x96 0x96 0x96, bg := dark.tabInactiveBg }
  tabActive := { fg := .rgb 0xFF 0xFF 0xFF, bg := dark.tabActiveBg, bold := true }
  border := { fg := dark.borderLine }
  panelHeader := { bg := .rgb 0x25 0x25 0x26, bold := true }
  popup := { bg := .rgb 0x25 0x25 0x26 }
  sidebarBg := .rgb 0x25 0x25 0x26
  -- VS Code's status bar
  status := { fg := .rgb 0xCC 0xCC 0xCC, bg := .rgb 0x18 0x18 0x18 } }
end Theme

instance : Inhabited Theme := ⟨Theme.dark⟩

/-- A slot's style (`{}` when the theme was not built from a spec). -/
def Theme.get (t : Theme) (sl : ThemeSlot) : Style := t.slots.getD sl.index {}

/-- The background of slot `sl`, else `d` when the theme leaves it default. -/
def Theme.bgOr (t : Theme) (sl : ThemeSlot) (d : Color) : Color :=
  match (t.get sl).bg with | .default => d | c => c

/-- The foreground of slot `sl`, else `d` when the theme leaves it default. -/
def Theme.fgOr (t : Theme) (sl : ThemeSlot) (d : Color) : Color :=
  match (t.get sl).fg with | .default => d | c => c

end Ideil.UI
