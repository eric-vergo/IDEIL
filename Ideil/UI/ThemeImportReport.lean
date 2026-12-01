/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeSpec

/-!
# What an imported VS Code color theme gave

`ThemeImportReport` is the count that an import of a VS Code color theme reports.
`Ideil.Project.ThemeImport` reads the file and does the work outside the UI core. `ThemeImportView`
is the import that the theme designer shows in its preview before it is accepted.

The counts:

* Keys read: the entries of the `colors` of the theme that the slot mapping used. Also the
  `tokenColors` rules that gave a color to a token slot. Also the entries of an `ideil` section (a
  theme that IDEiL exported).
* Keys ignored: each other entry of those three, and the entries of `semanticTokenColors`. An entry
  is ignored when the mapping does not use its key, or when its value is not a color. It is also
  ignored when the scopes of no slot match its rule.
* Slots set: the slots that got a color from the file.
* Slots left at default: the other slots, which keep the default color (the own colors of the
  terminal in the terminal).
* Contrast problems: the theme designer shows the pairs that its Check page lists, measured on the
  scenes of the imported theme. This is the count that the page pills and the Check page show, and
  `…` when they are measured. The report itself keeps the own count of the import of the declared
  pairs below their target (`ThemeRules.failures`).
-/

namespace Ideil.UI

/-- The counts that an import of a VS Code color theme reports (see the module doc). -/
structure ThemeImportReport where
  /-- The name of the theme, as IDEiL keeps it. -/
  name : String := ""
  /-- The name of the file (without its directory). -/
  file : String := ""
  /-- The files that the theme includes, read with it. -/
  included : Nat := 0
  /-- The entries that the import used. -/
  keysRead : Nat := 0
  /-- The entries that the import did not use. -/
  keysIgnored : Nat := 0
  /-- The slots that got a color from the file. -/
  slotsSet : Nat := 0
  /-- The slots left at the default color. -/
  slotsDefault : Nat := 0
  /-- The declared pairs below their target (the own count of the import). The designer shows the
  measured count instead (`summary`). -/
  contrast : Nat := 0
deriving Repr, BEq, Inhabited

namespace ThemeImportReport

/-- `n` with `one` or `many` after it. -/
private def count (n : Nat) (one many : String) : String :=
  s!"{n} {if n == 1 then one else many}"

/-- The counts in one line:
`120 keys read · 3 ignored · 150 slots set · 38 at default · 2 contrast problems`. The contrast
problems are `measured?` (the count of the Check page for the imported theme), or
`contrast problems …` when they are measured. -/
def summary (r : ThemeImportReport) (measured? : Option Nat) : String :=
  " · ".intercalate [count r.keysRead "key read" "keys read", s!"{r.keysIgnored} ignored",
    count r.slotsSet "slot set" "slots set", s!"{r.slotsDefault} at default",
    match measured? with
    | some n => count n "contrast problem" "contrast problems"
    | none => "contrast problems …"]

end ThemeImportReport

/-- A file name for the export of a theme named `name`. These are its letters and digits in lower
case, with words joined by `-`, then `-color-theme.json` (as the theme files of VS Code are named).
-/
def themeExportFileName (name : String) : String :=
  let words := name.toList.map fun c => if c.isAlphanum then c.toLower else ' '
  let parts := (String.ofList words).splitOn " " |>.filter (!·.isEmpty)
  let stem := if parts.isEmpty then "theme" else "-".intercalate (parts.take 8)
  s!"{stem}-color-theme.json"

/-- An import that the theme designer shows in its preview before it is accepted. It has the
imported theme (the theme in use until then), what the import counted, and the theme that it
replaced, which Cancel puts back. -/
structure ThemeImportView where
  /-- The imported theme. -/
  spec : ThemeSpec
  /-- What the import counted. -/
  report : ThemeImportReport
  /-- The theme in use before the import. -/
  prev : ThemeSpec
deriving Inhabited

end Ideil.UI
