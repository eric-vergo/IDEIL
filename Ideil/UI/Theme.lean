import Ideil.Term.Screen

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

inductive Severity where
  | error | warning | info
deriving Repr, BEq, Inhabited

/-- Lexical / semantic token classes the highlighter (P3) paints. -/
inductive TokenKind where
  | keyword | comment | docComment | string | number | attribute | sorry | typeName
  | function | variable | symbol | tactic
deriving Repr, BEq, Inhabited

namespace Theme

/-- Diagnostic text: the 8 standard colours, underlined. -/
def diagDefault : Severity → Style
  | .error => { fg := Color.red, underline := true }
  | .warning => { fg := Color.yellow, underline := true }
  | .info => { fg := Color.blue, underline := true }

/-- Message-line colour: a brighter red than the underline, for contrast on dark
backgrounds (usability item 9). -/
def messageFgDefault : Severity → Color
  | .error => .bright 1
  | sev => (diagDefault sev).fg

/-- VS Code Dark+ token colours. -/
def tokenDark : TokenKind → Style
  | .keyword => { fg := .rgb 0x56 0x9C 0xD6 }
  | .comment => { fg := .rgb 0x6A 0x99 0x55, italic := true }
  | .docComment => { fg := .rgb 0x6A 0x99 0x55 }
  | .string => { fg := .rgb 0xCE 0x91 0x78 }
  | .number => { fg := .rgb 0xB5 0xCE 0xA8 }
  | .attribute => { fg := .rgb 0xC5 0x86 0xC0 }
  | .sorry => { fg := .rgb 0xF4 0x47 0x47, bold := true }
  | .typeName => { fg := .rgb 0x4E 0xC9 0xB0 }
  | .function => { fg := .rgb 0xDC 0xDC 0xAA }
  | .variable => { fg := .rgb 0x9C 0xDC 0xFE }
  | .symbol => { fg := .rgb 0xD4 0xD4 0xD4 }
  | .tactic => { fg := .rgb 0xC5 0x86 0xC0 }

end Theme

structure Theme where
  /-- Base style of editor text. TUI default: the terminal's colours (the "plain cell" test). -/
  editor : Style := {}
  gutter : Style := { fg := Color.gray }
  gutterCurrent : Style := { bold := true }
  /-- Background of the cursor line (GUI theme: `rgb 0x28 0x28 0x28`). -/
  currentLineBg : Color := .default
  selection : Style := { bg := .rgb 0x26 0x4F 0x78 }
  tabBar : Style := { reverse := true }
  tabActive : Style := { bold := true }
  border : Style := { fg := Color.gray }
  /-- Pane headers (` Goals`). -/
  header : Style := { bold := true }
  /-- Dim text: `(no goals)`, the `F1 help` hint. -/
  dim : Style := { fg := Color.gray }
  status : Style := { reverse := true }
  /-- Message line while a confirmation is pending (Ctrl-Q on a dirty buffer). -/
  confirm : Style := { fg := Color.yellow, bold := true }
  /-- Diagnostic underline / text colour. Must stay `std` colours (pty tests). -/
  diag : Severity → Style := Theme.diagDefault
  messageFg : Severity → Color := Theme.messageFgDefault
  token : TokenKind → Style := Theme.tokenDark
  popup : Style := { bg := .idx 236 }
  popupSel : Style := { reverse := true }
  /-- Prompt box border and title. -/
  promptBorder : Style := { bold := true }
  /-- Build panel header, selected line, error lines. -/
  panelHeader : Style := { reverse := true, bold := true }
  panelSel : Style := { reverse := true }
  panelError : Style := { fg := Color.red }
  /-- Help box border. -/
  helpBorder : Style := { bold := true }

namespace Theme
def dark : Theme := {}
end Theme

instance : Inhabited Theme := ⟨Theme.dark⟩

end Ideil.UI
