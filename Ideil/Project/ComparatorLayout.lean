/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Name
import Ideil.Rt.IO

/-!
# A project's Comparator challenges, as IDEiL finds them

The blueprint generator (the verso-blueprint fork) accepts a project's Comparator challenges in
one layout only: a folder `Comparator/<Name>/` per challenge, holding exactly `Challenge.lean`
(module `Comparator.<Name>.Challenge`), `Solution.lean` (module `Comparator.<Name>.Solution`) and
`comparator.json`. Its rules (L1–L5, F1–F2, J1–J7, C1–C3, S1–S2, K1) are the fork manual's
chapter "Comparator challenges"; the generator checks them before it builds anything and refuses a project
that breaks one, naming the file, the rule and the change (`vbp comparator-check` prints the same
messages and reads the files only). IDEiL does not check those rules again: it shows the
generator's messages.

What IDEiL needs to know itself, before the generator runs, is which modules are challenges, so
that it builds each challenge from its current source first (no build of the default targets
does), leaves the challenges out of the code it extracts (their proofs are `sorry` by design and
their solutions declare the same names) and asks for a check of the site when one is saved
(`challenges`), and whether the project is in the single-challenge layout the generator refuses
(`legacy?`), so that the message line can name the rule and the fork's migration command.

Everything here reads names and kinds only, never a file's content: the folder `Comparator` and
its entries are listed with the bounded listing, a symbolic link is never followed, and a folder
counts only when it is a real folder with a challenge's name (`isChallengeName`, the fork's rule
L3) holding a regular file `Challenge.lean`.
-/

namespace Ideil.Project.ComparatorLayout

open Lean System

/-- The folder of the challenges at the project root. -/
def folder : String := "Comparator"

/-- The configuration file of a challenge, in its folder. -/
def configFile : String := "comparator.json"

/-- The challenge's file in its folder. -/
def challengeFileName : String := "Challenge.lean"

/-- The solution's file in its folder. -/
def solutionFileName : String := "Solution.lean"

/-- The most challenges the generator accepts (rule L4); the listing reads no more names. -/
def challengeLimit : Nat := 64

/-- The longest challenge name (rule L3). -/
def nameCharLimit : Nat := 64

/-- Whether `name` is a challenge's name by the fork's rule L3: an ASCII capital letter, then
ASCII letters and digits, at most `nameCharLimit` characters, so that `Comparator.<Name>` is a
module name without escapes. -/
def isChallengeName (name : String) : Bool :=
  match name.toList with
  | c :: rest =>
    'A' ≤ c && c ≤ 'Z' && rest.all (fun c => c.val < 128 && c.isAlphanum) &&
      name.length ≤ nameCharLimit
  | [] => false

/-- The challenge module of the challenge `name`: `Comparator.<name>.Challenge`. -/
def challengeModuleOf (name : String) : Name := (`Comparator).str name |>.str "Challenge"

/-- The solution module of the challenge `name`: `Comparator.<name>.Solution`. -/
def solutionModuleOf (name : String) : Name := (`Comparator).str name |>.str "Solution"

/-- A challenge of a project: its folder's name under `Comparator/`. -/
structure Challenge where
  /-- The folder's name, which is the challenge's name (`isChallengeName`). -/
  name : String
  deriving Inhabited, Repr, BEq

namespace Challenge

/-- The challenge's module, `Comparator.<name>.Challenge`. -/
def challengeModule (c : Challenge) : Name := challengeModuleOf c.name

/-- The solution's module, `Comparator.<name>.Solution`. -/
def solutionModule (c : Challenge) : Name := solutionModuleOf c.name

/-- The challenge's folder below the project root `root`. -/
def dir (c : Challenge) (root : FilePath) : FilePath := root / folder / c.name

/-- The challenge's source file below the project root `root`. -/
def challengeFile (c : Challenge) (root : FilePath) : FilePath := c.dir root / challengeFileName

/-- The solution's source file below the project root `root`. -/
def solutionFile (c : Challenge) (root : FilePath) : FilePath := c.dir root / solutionFileName

end Challenge

/-- Whether `p` is a regular file or a real folder (`dir`), by `lstat`: a symbolic link is
neither. -/
def isKind (p : FilePath) (dir : Bool) : IO Bool := do
  match ← (try some <$> Ideil.Rt.IO.lstat p catch _ => pure none) with
  | some st => return if dir then st.kind == .dir else st.kind == .file
  | none => return false

/-- The challenges of the project at `root`, sorted by name: every real folder
`Comparator/<Name>/` with a challenge's name (`isChallengeName`) that holds a regular file
`Challenge.lean`, at most `challengeLimit` (the listing of `Comparator/` reads no more names
than that and the entries starting with `.` it skips). None when `Comparator` is not a real
folder. Whether each folder follows the rest of the layout is the generator's check. -/
def challenges (root : FilePath) : IO (Array Challenge) := do
  let dir := root / folder
  unless ← isKind dir true do return #[]
  let (names, _) ←
    try Ideil.Rt.IO.listDirMax dir (2 * challengeLimit) catch _ => pure (#[], false)
  let mut out := #[]
  for n in names do
    if out.size ≥ challengeLimit then break
    unless isChallengeName n do continue
    let c : Challenge := { name := n }
    if (← isKind (c.dir root) true) && (← isKind (c.challengeFile root) false) then
      out := out.push c
  return out

/-- The file of the single-challenge layout the project at `root` holds, if it holds one:
`Comparator/Challenge.lean`, `Comparator/Solution.lean` or a `comparator.json` at the root, in
that order (any kind of entry counts, as for the generator's rule L1). -/
def legacy? (root : FilePath) : IO (Option String) := do
  for rel in [s!"{folder}/{challengeFileName}", s!"{folder}/{solutionFileName}", configFile] do
    if (← try some <$> Ideil.Rt.IO.lstat (root / rel) catch _ => pure none).isSome then
      return some rel
  return none

/-- The command that moves the single-challenge layout into `Comparator/Main/`, the fork's own
(`vbp comparator-migrate`); `--dry-run` prints the changes and makes none. -/
def migrateCommand : String := "lake exe vbp comparator-migrate --name Main --dry-run"

/-- What the message line says of a project in the single-challenge layout (`file`: the entry
`legacy?` found): the rule, and the fork's migration command as text. IDEiL changes nothing in
the project by itself. -/
def legacyText (file : String) : String :=
  s!"Blueprint: {file} is in the single-challenge Comparator layout, which the blueprint \
    generator refuses (rule L1: one folder Comparator/<Name>/ per challenge, with \
    Challenge.lean, Solution.lean and comparator.json); `{migrateCommand}` shows the moves, \
    and without --dry-run makes them (or Blueprint: Migrate Comparator Layout…)"

/-- Whether the project at `root` has Comparator files the generator checks: a `Comparator`
entry or a `comparator.json` at the root. A project with neither has no challenge, and the
generator's layout check has nothing to say about it. -/
def present (root : FilePath) : IO Bool := do
  for rel in [folder, configFile] do
    if (← try some <$> Ideil.Rt.IO.lstat (root / rel) catch _ => pure none).isSome then
      return true
  return false

/-- The first line of the generator's layout check that names a broken rule (its lines read
`<file>: rule <code> (<title>): <change>`), from the lines `lines` it printed. -/
def firstViolation? (lines : Array String) : Option String :=
  (lines.map (·.trimAscii.toString)).find? fun l => (l.splitOn ": rule ").length > 1

/-- Whether the generator's lines `lines` say that the project's Comparator files do not follow
the layout (the sentence its check starts with). -/
def refused (lines : Array String) : Bool :=
  lines.any fun l => (l.splitOn "Comparator files do not follow the layout").length > 1

end Ideil.Project.ComparatorLayout
