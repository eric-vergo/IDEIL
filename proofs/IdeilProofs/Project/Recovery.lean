/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Recovery

/-!
# Recovery copy places

Properties of the pure part of `Ideil.Project.Recovery`: where recovery copies are kept and how a
copy is named. A copy's name is one path component, so `pathIn d canon` lies directly in the
recovery directory `d` whatever the file's path; the recovery directory is the settings folder's
`recover/` or, without one, the per-user temporary folder's `ideil-recover/`, and nothing else.

That the per-user temporary folder is never the shared `/tmp`, that the folder is created owner
only and that a copy is never written through a link are properties of the `IO` side
(`userTempDir`, `privateDir`, `Rt.IO.writePrivate`), not proved here.

## Main statements

* `IdeilProofs.Project.Recovery.fileName_one_component`: a copy's name is not empty, `.` or `..`
  and holds no `/`.
* `IdeilProofs.Project.Recovery.dirFrom_eq_some`: the two places a recovery directory can be.
-/

namespace IdeilProofs.Project.Recovery

open Ideil.Project.Recovery

/-- The name of a recovery copy is one path component: not empty, not `.` or `..`, without `/`,
whatever the canonical path it is made from. So `pathIn d canon` (`d / fileName canon`) lies
directly in `d`. -/
theorem fileName_one_component (canon : String) :
    fileName canon ≠ "" ∧ fileName canon ≠ "." ∧ fileName canon ≠ ".." ∧
      '/' ∉ (fileName canon).toList := by
  sorry

/-- The recovery directory is `recover/` in the settings folder when there is one, else
`ideil-recover/` in the per-user temporary folder when there is one; with neither there is none,
and no copy is written. -/
theorem dirFrom_eq_some (home temp : Option System.FilePath) (d : System.FilePath) :
    dirFrom home temp = some d ↔
      (∃ h, home = some h ∧ d = h / "recover") ∨
        (home = none ∧ ∃ t, temp = some t ∧ d = t / "ideil-recover") := by
  sorry

/-- Without a settings folder and a temporary folder there is no recovery directory. -/
theorem dirFrom_none : dirFrom none none = none := by
  sorry

end IdeilProofs.Project.Recovery
