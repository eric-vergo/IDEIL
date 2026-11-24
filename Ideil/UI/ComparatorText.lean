/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# What IDEiL says of Comparator files off the generator's layout

Pure. The blueprint generator refuses a project whose Comparator challenges are not in its layout
(one folder `Comparator/<Name>/` per challenge; `Ideil.Project.ComparatorLayout`), printing a
sentence and one line per broken rule, `<file>: rule <code> (<title>): <change>`. These are the
words IDEiL's message line gives such a refusal, read from those lines (`refused`,
`firstViolation?`, `layoutMessage`), and, for the single-challenge layout, the palette command
that runs the fork's migration after showing its changes, with the fork's command as text
(`legacyText`): IDEiL moves nothing in a project unless the user confirms it.
-/

namespace Ideil.UI.ComparatorText

/-- The command that moves the single-challenge layout into `Comparator/Main/`, the fork's own
(`vbp comparator-migrate`); `--dry-run` prints the changes and makes none. -/
def migrateCommand : String := "lake exe vbp comparator-migrate --name Main --dry-run"

/-- The palette command that shows the migration's changes and makes them once confirmed. -/
def migratePaletteCommand : String := "Blueprint: Migrate Comparator Layout…"

/-- What the message line says of a project in the single-challenge layout (`file`: the entry
`legacy?` found): the rule, the palette command that shows the moves and asks before making them
(`migratePaletteCommand`), and the fork's migration command as text. IDEiL changes nothing in the
project by itself. -/
def legacyText (file : String) : String :=
  s!"Blueprint: {file} is in the single-challenge Comparator layout, which the blueprint \
    generator refuses (rule L1: one folder Comparator/<Name>/ per challenge, with \
    Challenge.lean, Solution.lean and comparator.json); {migratePaletteCommand} shows the \
    moves and asks before making them (the generator's `{migrateCommand}`)"

/-- The first line of the generator's layout check that names a broken rule (its lines read
`<file>: rule <code> (<title>): <change>`), from the lines `lines` it printed. -/
def firstViolation? (lines : Array String) : Option String :=
  (lines.map (·.trimAscii.toString)).find? fun l => (l.splitOn ": rule ").length > 1

/-- Whether the generator's lines `lines` say that the project's Comparator files do not follow
the layout (the sentence its check starts with). -/
def refused (lines : Array String) : Bool :=
  lines.any fun l => (l.splitOn "Comparator files do not follow the layout").length > 1

/-- The message line of a generation or a build the generator's layout check refused (`lines`:
what it printed): for the single-challenge layout (`legacy?`: the file of it found), the rule and
the fork's migration command (`legacyText`); otherwise the first rule broken and how many. -/
def layoutMessage (lines : Array String) (legacy? : Option String) : String :=
  let n := (lines.filter fun l => (l.splitOn ": rule ").length > 1).size
  let first := (firstViolation? lines).getD
    ((lines.find? (!·.trimAscii.isEmpty)).getD "the layout check failed")
  match legacy? with
  | some file => legacyText file
  | none =>
    s!"Blueprint: the project's Comparator files do not follow the layout \
      ({n} {if n == 1 then "problem" else "problems"}; the Build panel lists them): {first}"

/-- The single-challenge layout's file a refusal's lines name (its rule L1 line), if any. -/
def legacyFile? (lines : Array String) : Option String :=
  (lines.map (·.trimAscii.toString)).findSome? fun l =>
    match l.splitOn ": rule L1 " with
    | f :: _ :: _ => some f
    | _ => none

end Ideil.UI.ComparatorText
