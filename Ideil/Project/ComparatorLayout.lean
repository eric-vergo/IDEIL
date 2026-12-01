/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Name
import Ideil.Rt.IO
import Ideil.UI.ComparatorText

/-!
# A project's Comparator challenges, as IDEiL finds them

The blueprint generator (the verso-blueprint fork) accepts the Comparator challenges of a project
in one layout only. Each challenge has a folder `Comparator/<Name>/` that holds exactly these
files:

* `Challenge.lean` (module `Comparator.<Name>.Challenge`);
* `Solution.lean` (module `Comparator.<Name>.Solution`);
* `comparator.json`.

The rules of the layout (L1–L5, F1–F2, J1–J7, C1–C3, S1–S2, K1) are in the chapter "Comparator
challenges" of the fork manual. The generator checks them before it builds anything. It refuses
a project that breaks one, and names the file, the rule and the change. `vbp comparator-check`
prints the same messages and only reads the files. IDEiL does not check those rules again. It
shows the messages of the generator.

Before the generator runs, IDEiL must know two things itself:

* Which modules are challenges (`challenges`). With this, IDEiL first builds each challenge from
  its current source, because no build of the default targets does. It does not include the
  challenges in the code that it extracts. Their proofs are `sorry` by design, and their
  solutions declare the same names. It also asks for a check of the site when a challenge is
  saved.
* If the project is in the single-challenge layout that the generator refuses (`legacy?`). With
  this, the message line can name the rule and the migration command of the fork.

All the functions here read only names and kinds, never the content of a file. They list the
folder `Comparator` and its entries with the bounded listing, and never follow a symbolic link. A
folder counts only when it is a real folder that holds a regular file `Challenge.lean`. Its name
must be the name of a challenge (`isChallengeName`, the rule L3 of the fork).
-/

namespace Ideil.Project.ComparatorLayout

open Lean System
export Ideil.UI.ComparatorText (migrateCommand legacyText firstViolation? refused)

/-- The folder of the challenges at the project root. -/
def folder : String := "Comparator"

/-- The configuration file of a challenge, in its folder. -/
def configFile : String := "comparator.json"

/-- The challenge's file in its folder. -/
def challengeFileName : String := "Challenge.lean"

/-- The solution's file in its folder. -/
def solutionFileName : String := "Solution.lean"

/-- The most challenges that the generator accepts (rule L4). The listing reads no more names. -/
def challengeLimit : Nat := 64

/-- The longest challenge name (rule L3). -/
def nameCharLimit : Nat := 64

/-- True if `name` is the name of a challenge by the rule L3 of the fork. Such a name is an ASCII
capital letter, then ASCII letters and digits, at most `nameCharLimit` characters. Thus
`Comparator.<Name>` is a module name without escapes. -/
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

/-- True if `p` is a regular file or a real folder (`dir`), by `lstat`. A symbolic link is neither.
-/
def isKind (p : FilePath) (dir : Bool) : IO Bool := do
  match ← (try some <$> Ideil.Rt.IO.lstat p catch _ => pure none) with
  | some st => return if dir then st.kind == .dir else st.kind == .file
  | none => return false

/-- The challenges of the project at `root`, sorted by name. Each is a real folder
`Comparator/<Name>/` with the name of a challenge (`isChallengeName`) that holds a regular file
`Challenge.lean`. There are at most `challengeLimit`. The listing of `Comparator/` reads no more
names than that, and it skips the entries that start with `.`. The result is empty when
`Comparator` is not a real folder. The generator checks if each folder follows the rest of the
layout. -/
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

/-- The file of the single-challenge layout that the project at `root` holds, if it holds one. This
is `Comparator/Challenge.lean`, `Comparator/Solution.lean` or a `comparator.json` at the root, in
that order. Each kind of entry counts, as for the rule L1 of the generator. -/
def legacy? (root : FilePath) : IO (Option String) := do
  for rel in [s!"{folder}/{challengeFileName}", s!"{folder}/{solutionFileName}", configFile] do
    if (← try some <$> Ideil.Rt.IO.lstat (root / rel) catch _ => pure none).isSome then
      return some rel
  return none

/-- True if the project at `root` has Comparator files that the generator checks: a `Comparator`
entry or a `comparator.json` at the root. A project with neither has no challenge, and the layout
check of the generator has nothing to say about it. -/
def present (root : FilePath) : IO Bool := do
  for rel in [folder, configFile] do
    if (← try some <$> Ideil.Rt.IO.lstat (root / rel) catch _ => pure none).isSome then
      return true
  return false

end Ideil.Project.ComparatorLayout
