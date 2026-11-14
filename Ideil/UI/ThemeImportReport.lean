/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeSpec

/-!
# What an imported VS Code colour theme gave

`ThemeImportReport` is the count an import of a VS Code colour theme reports
(`Ideil.Project.ThemeImport`, which reads the file and does the work outside the UI core), and
`ThemeImportView` the import the theme designer shows in its preview before it is accepted.

The counts:

* keys read: the entries of the theme's `colors` the slot mapping used, the `tokenColors` rules
  that coloured a token slot, and the entries of an `ideil` section (a theme IDEiL exported);
* keys ignored: every other entry of those three (a key the mapping does not use, a colour that
  is not one, a rule no slot's scopes match), and the entries of `semanticTokenColors`;
* slots set: the slots that got a colour from the file; slots left at default: the others, which
  keep the default colour (the terminal's own colours in the terminal);
* contrast problems: shown by the theme designer as the pairs its Check page lists, measured on
  the imported theme's scenes (the count the page pills and the Check page show), `…` while they are
  measured; the report itself keeps the import's own count of the declared pairs below their target
  (`ThemeRules.failures`).
-/

namespace Ideil.UI

/-- The counts an import of a VS Code colour theme reports (module doc). -/
structure ThemeImportReport where
  /-- The theme's name, as IDEiL keeps it. -/
  name : String := ""
  /-- The file's name (without its directory). -/
  file : String := ""
  /-- The files the theme includes, read with it. -/
  included : Nat := 0
  /-- The entries the import used. -/
  keysRead : Nat := 0
  /-- The entries it did not use. -/
  keysIgnored : Nat := 0
  /-- The slots that got a colour from the file. -/
  slotsSet : Nat := 0
  /-- The slots left at the default colour. -/
  slotsDefault : Nat := 0
  /-- The declared pairs below their target (the import's own count; the designer shows the
  measured count instead, `summary`). -/
  contrast : Nat := 0
deriving Repr, BEq, Inhabited

namespace ThemeImportReport

/-- `n` with `one` or `many` after it. -/
private def count (n : Nat) (one many : String) : String :=
  s!"{n} {if n == 1 then one else many}"

/-- The counts in one line: `120 keys read · 3 ignored · 150 slots set · 38 at default · 2
contrast problems`, the contrast problems being `measured?` (the Check page's count of the
imported theme), or `contrast problems …` while they are measured. -/
def summary (r : ThemeImportReport) (measured? : Option Nat) : String :=
  " · ".intercalate [count r.keysRead "key read" "keys read", s!"{r.keysIgnored} ignored",
    count r.slotsSet "slot set" "slots set", s!"{r.slotsDefault} at default",
    match measured? with
    | some n => count n "contrast problem" "contrast problems"
    | none => "contrast problems …"]

end ThemeImportReport

/-- A file name for the export of a theme named `name`: its letters and digits in lower case,
words joined by `-`, then `-color-theme.json` (as VS Code's theme files are named). -/
def themeExportFileName (name : String) : String :=
  let words := name.toList.map fun c => if c.isAlphanum then c.toLower else ' '
  let parts := (String.ofList words).splitOn " " |>.filter (!·.isEmpty)
  let stem := if parts.isEmpty then "theme" else "-".intercalate (parts.take 8)
  s!"{stem}-color-theme.json"

/-- An import the theme designer shows in its preview before it is accepted: the imported theme
(the theme in use meanwhile), what the import counted, and the theme it replaced, which Cancel
restores. -/
structure ThemeImportView where
  /-- The imported theme. -/
  spec : ThemeSpec
  /-- What the import counted. -/
  report : ThemeImportReport
  /-- The theme in use before the import. -/
  prev : ThemeSpec
deriving Inhabited

end Ideil.UI
