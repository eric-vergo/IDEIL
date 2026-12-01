/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# What IDEiL says about Comparator files outside the layout of the generator

Pure. The blueprint generator refuses a project whose Comparator challenges are not in its layout
(one folder `Comparator/<Name>/` for each challenge, see `Ideil.Project.ComparatorLayout`). It
prints a sentence and one line for each broken rule, `<file>: rule <code> (<title>): <change>`.

This file gives the words that the message line of IDEiL shows for such a refusal, read from those
lines (`refused`, `firstViolation?`, `layoutMessage`). For the single-challenge layout, it also
gives the palette command that runs the migration of the fork after it shows the changes. The
command of the fork is given as text (`legacyText`). IDEiL moves nothing in a project unless the
user confirms it.
-/

namespace Ideil.UI.ComparatorText

/-- The command that moves the single-challenge layout into `Comparator/Main/`. It is the own
command of the fork (`vbp comparator-migrate`). `--dry-run` prints the changes and makes none. -/
def migrateCommand : String := "lake exe vbp comparator-migrate --name Main --dry-run"

/-- The palette command that shows the changes of the migration, and makes them when the user
confirms them. -/
def migratePaletteCommand : String := "Blueprint: Migrate Comparator Layout…"

/-- What the message line says about a project in the single-challenge layout (`file`: the entry
that `legacy?` found). It gives these items:

* the rule;
* the palette command that shows the moves and asks before it makes them
  (`migratePaletteCommand`);
* the migration command of the fork, as text.

IDEiL changes nothing in the project by itself. -/
def legacyText (file : String) : String :=
  s!"Blueprint: {file} is in the single-challenge Comparator layout, which the blueprint \
    generator refuses (rule L1: one folder Comparator/<Name>/ per challenge, with \
    Challenge.lean, Solution.lean and comparator.json); {migratePaletteCommand} shows the \
    moves and asks before making them (the generator's `{migrateCommand}`)"

/-- The first line of the layout check of the generator that names a broken rule, from the lines
`lines` that it printed. These lines read `<file>: rule <code> (<title>): <change>`. -/
def firstViolation? (lines : Array String) : Option String :=
  (lines.map (·.trimAscii.toString)).find? fun l => (l.splitOn ": rule ").length > 1

/-- True if the lines `lines` of the generator say that the Comparator files of the project do not
follow the layout. The function looks for the sentence that the check of the generator starts
with. -/
def refused (lines : Array String) : Bool :=
  lines.any fun l => (l.splitOn "Comparator files do not follow the layout").length > 1

/-- The message line of a generation or a build that the layout check of the generator refused
(`lines`: what it printed). For the single-challenge layout (`legacy?`: the file of it that IDEiL
found), it gives the rule and the migration command of the fork (`legacyText`). In other cases, it
gives the first broken rule and the number of broken rules. -/
def layoutMessage (lines : Array String) (legacy? : Option String) : String :=
  let n := (lines.filter fun l => (l.splitOn ": rule ").length > 1).size
  let first := (firstViolation? lines).getD
    ((lines.find? (!·.trimAscii.isEmpty)).getD "the layout check failed")
  match legacy? with
  | some file => legacyText file
  | none =>
    s!"Blueprint: the project's Comparator files do not follow the layout \
      ({n} {if n == 1 then "problem" else "problems"}; the Build panel lists them): {first}"

/-- The file of the single-challenge layout that the lines of a refusal name (its rule L1 line), if
there is one. -/
def legacyFile? (lines : Array String) : Option String :=
  (lines.map (·.trimAscii.toString)).findSome? fun l =>
    match l.splitOn ": rule L1 " with
    | f :: _ :: _ => some f
    | _ => none

end Ideil.UI.ComparatorText
