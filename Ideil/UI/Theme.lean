/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Screen
import Ideil.Lang.Lex
import Ideil.UI.ThemeSlot

/-!
# Theme

Each style with which `View` and `BuildPanel` draw. `Theme.dark` is the default. It keeps the own
colors of the terminal for the editor text (`editor := {}`), and the 16 ANSI colors for diagnostics.
The pty tests read these back as color names (`fg == "red"`). Syntax token colors are truecolor
(Dark+ of VS Code). `Ansi` quantizes them for smaller terminals.

`Severity` is here (not in `State`), because the theme maps it to styles and `State` imports the
theme.
-/

namespace Ideil.UI

open Ideil.Term

/-- The severity of a diagnostic. -/
inductive Severity where
  /-- An error. -/
  | error
  /-- A warning. -/
  | warning
  /-- Information (and hints). -/
  | info
deriving Repr, BEq, DecidableEq, Inhabited

/-- `error`, `warning` or `info`: the word that messages and Problems rows print. It is also the
name of the codicon (`Infoview`, `Panel` and `View` use it). -/
def Severity.word : Severity → String
  | .error => "error" | .warning => "warning" | .info => "info"

namespace Theme

/-- Diagnostic text: the 8 standard colors, underlined. -/
def diagDefault : Severity → Style
  | .error => { fg := Color.red, underline := true }
  | .warning => { fg := Color.yellow, underline := true }
  | .info => { fg := Color.blue, underline := true }

/-- The color of the message line: a brighter red than the underline, for contrast on dark
backgrounds. -/
def messageFgDefault : Severity → Color
  | .error => .bright 1
  | sev => (diagDefault sev).fg

/-- The token colors of Dark+ of VS Code, one slot for each lexer or semantic kind
(`Ideil.Lang.Lex.Kind`).

* `tok.*` are the lexer kinds.
* `sem.*` are the kinds of the semantic overlay (`variable`, `property`, `function`). The semantic
  `keyword` and `sorry` use the lexer slots.
* `text` and `ident` keep the colors of the editor. -/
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

/-- The same slots for a 16-color terminal (`IDEIL_COLORS=16`): ANSI colors picked by hand, because
Dark+ quantized maps comments and strings both to gray. Never plain `red`, because the pty tests
read a red fg as "diagnostic". -/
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

/-- The error lens (dimmed diagnostic text after a line): italic, in the severity color. -/
def lensDefault : Severity → Style
  | .error => { fg := .rgb 0xF1 0x4C 0x4C, italic := true }
  | .warning => { fg := .rgb 0xCC 0xA7 0x00, italic := true }
  | .info => { fg := .rgb 0x37 0x94 0xFF, italic := true }

/-- The same for a 16-color terminal (never plain `red`, because the pty tests read it as
"diagnostic"). -/
def lens16 : Severity → Style
  | .error => { fg := .bright 1, italic := true }
  | .warning => { fg := .std 3, italic := true }
  | .info => { fg := .std 4, italic := true }

end Theme

/-- Each style with which the views and the pixel painters draw. `Theme.ofSpec` builds one from a
`ThemeSpec`. The hand-built `dark`, `dark16` and `gui` are the defaults. -/
structure Theme where
  /-- The base style of editor text. The default in the TUI is the colors of the terminal (the
  "plain cell" test). -/
  editor : Style := {}
  /-- The line numbers. -/
  gutter : Style := { fg := Color.gray }
  /-- The number of the cursor line. -/
  gutterCurrent : Style := { bold := true }
  /-- The background of the cursor line (GUI theme: `rgb 0x28 0x28 0x28`). -/
  currentLineBg : Color := .default
  /-- Selected text. -/
  selection : Style := { bg := .rgb 0x26 0x4F 0x78 }
  /-- The tab strip and its inactive tabs. -/
  tabBar : Style := { reverse := true }
  /-- The active tab. -/
  tabActive : Style := { bold := true }
  /-- The pane borders (terminal cells). -/
  border : Style := { fg := Color.gray }
  /-- The pane headers (` Goals`). -/
  header : Style := { bold := true }
  /-- Dim text: `(no goals)`, the `F1 commands` hint. -/
  dim : Style := { fg := Color.gray }
  /-- The status bar. -/
  status : Style := { reverse := true }
  /-- The message line when a confirmation is pending (Ctrl-Q on a dirty buffer). -/
  confirm : Style := { fg := Color.yellow, bold := true }
  /-- The diagnostic underline and text color. It must stay a `std` color (pty tests). -/
  diag : Severity → Style := Theme.diagDefault
  /-- The text color of the message line for each severity. -/
  messageFg : Severity → Color := Theme.messageFgDefault
  /-- The syntax colors: lexer kinds and semantic kinds. -/
  token : Ideil.Lang.Lex.Kind → Style := Theme.tokenDark
  /-- Whitespace at the end of a line (not on the cursor line). -/
  trailingWsBg : Color := .rgb 0x5A 0x1D 0x1D
  /-- Both cells of the bracket pair around the cursor (also bold). -/
  bracketMatchBg : Color := .rgb 0x3A 0x3D 0x41
  /-- Find matches (`State.findMatches?`). -/
  findMatchBg : Color := .rgb 0x62 0x33 0x15
  /-- The current find match. -/
  findCurrentBg : Color := .rgb 0x51 0x5C 0x6A
  /-- A pending unicode abbreviation `\abc` (underlined). -/
  abbrevFg : Color := .rgb 0x56 0x9C 0xD6
  /-- Popups: completion, menus, the quick pick. -/
  popup : Style := { bg := .idx 236 }
  /-- The selected row of a popup. -/
  popupSel : Style := { reverse := true }
  /-- The border and title of the prompt box. -/
  promptBorder : Style := { bold := true }
  /-- The build panel header, the selected line and the error lines. -/
  panelHeader : Style := { reverse := true, bold := true }
  /-- The selected line of the panel. -/
  panelSel : Style := { reverse := true }
  /-- The error lines of the panel. -/
  panelError : Style := { fg := Color.red }
  /-- The border of the help box. -/
  helpBorder : Style := { bold := true }
  /-- The pane edge lines of the GUI decorations (`View.decorations`). The terminal ignores them, as
  it ignores the other decoration fields below, up to `radiusPx`. -/
  borderLine : Color := .rgb 0x47 0x47 0x47
  /-- The background of the active tab (GUI decorations). It is also the fallback surface of the
  pixel widgets. -/
  tabActiveBg : Color := .rgb 0x1E 0x1E 0x1E
  /-- The background of the inactive tabs (GUI decorations). -/
  tabInactiveBg : Color := .rgb 0x2D 0x2D 0x2D
  /-- The accent line on top of the active tab (GUI decorations). -/
  tabUnderline : Color := .rgb 0x37 0x94 0xFF
  /-- The top edge of the panel (GUI decorations). -/
  panelEdge : Color := .rgb 0x47 0x47 0x47
  /-- The top edge of the find bar (GUI decorations). -/
  findEdge : Color := .rgb 0x45 0x45 0x45
  /-- The corner radius of the decorations in points (0 = square). -/
  radiusPx : Nat := 6
  /-- The sidebar background (`default` in the terminal, and Dark+ `#252526` in `Theme.gui`). -/
  sidebarBg : Color := .default
  /-- The `▎` of the gutter, from the line in elaboration down (`EditorDoc.progressLine`). -/
  progress : Style := { fg := .rgb 0xE0 0x90 0x30 }
  /-- The error lens text after a line with a diagnostic (`State.errorLens`). -/
  lens : Severity → Style := Theme.lensDefault
  /-- A border when it is dragged (terminal cells). The GUI draws a thick `accent` line. Also the
  center box of the command bar, and the active layout glyphs of the bar. -/
  borderActive : Style := { fg := .rgb 0x37 0x94 0xFF }
  /-- The center box of the command bar. -/
  commandBar : Style := { fg := .rgb 0xCC 0xCC 0xCC, bg := .rgb 0x3C 0x3C 0x3C }
  /-- The accent color: a dragged border in the GUI, active glyphs, links and focus fallbacks. -/
  accent : Style := { fg := .rgb 0x37 0x94 0xFF }
  /-- `Goals accomplished ✓` in the infoview (slot `chrome.success`). -/
  success : Style := { fg := .rgb 0x89 0xD1 0x85 }
  /-- Metavariables (`?m.5`) in goal text (slot `infoview.stale`). -/
  infoStale : Style := { fg := Color.gray }
  /-- Git marks (tree suffix, gutter `▎`/`▔`): added or untracked, modified, deleted. -/
  gitAdded : Style := { fg := .rgb 0x81 0xB8 0x8B }
  /-- Git marks of modified lines and files. -/
  gitModified : Style := { fg := .rgb 0xE2 0xC0 0x8D }
  /-- Git marks of deleted lines and files. -/
  gitDeleted : Style := { fg := .rgb 0xC7 0x4E 0x39 }
  /-- The backgrounds of the diff tab: added or changed right lines, removed or changed left lines.
  -/
  diffAddedBg : Color := .rgb 0x37 0x3D 0x29
  /-- The removed or changed left lines of the diff tab. -/
  diffRemovedBg : Color := .rgb 0x4B 0x18 0x18
  /-- The breadcrumbs row (slot `chrome.breadcrumbFg`). The declaration marks use `success` (`✓`),
  the warning and error diagnostic colors (`?` `!` and `✗`), and `dim` (`⟳`). -/
  breadcrumbFg : Style := { fg := .rgb 0xA9 0xA9 0xA9 }
  /-- The indent guides `│` (slot `editor.indentGuide`). -/
  indentGuide : Style := { fg := .rgb 0x40 0x40 0x40 }
  /-- Markdown headings. The styles of the Markdown preview (`Ideil.UI.Markdown.render`, from this
  one to `mdRule`) come from the slots above. They have no `ThemeSlot` of their own, and
  `Theme.ofSpec` maps them in the same way. Emphasis is italic for the terminal. The GUI ignores
  italic, and the color carries the emphasis. -/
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
  /-- The style of each slot (in `ThemeSlot.all` order, quantized for the terminal). Thus code can
  name any slot (`Theme.get`), also the slots without a field (the pixel chrome, the palette of the
  GUI back end). Empty for the hand-built themes (`dark`, `gui`, `dark16`). -/
  slots : Array Style := #[]

namespace Theme
/-- The terminal default: the own editor colors of the terminal, the Dark+ tokens and the ANSI
diagnostics. -/
def dark : Theme := {}
/-- `dark` for a 16-color terminal: token colors picked by hand instead of Dark+ quantized. -/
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
/-- The Dark+ chrome of the GUI (sidebar `#252526`, editor `#1E1E1E`, tabs `#1E1E1E` active and
`#2D2D2D` inactive, borders `#474747`, accent `#3794FF`). `IdeilGui.run` uses it. -/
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

/-- The style of a slot (`{}` when the theme was not built from a spec). -/
def Theme.get (t : Theme) (sl : ThemeSlot) : Style := t.slots.getD sl.index {}

/-- The background of slot `sl`, or otherwise `d` when the theme leaves it default. -/
def Theme.bgOr (t : Theme) (sl : ThemeSlot) (d : Color) : Color :=
  match (t.get sl).bg with | .default => d | c => c

/-- The foreground of slot `sl`, or otherwise `d` when the theme leaves it default. -/
def Theme.fgOr (t : Theme) (sl : ThemeSlot) (d : Color) : Color :=
  match (t.get sl).fg with | .default => d | c => c

end Ideil.UI
