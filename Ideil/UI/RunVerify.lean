/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunDialog

/-!
# Help: Verify This Build, the reducer's side

**Help: Verify This Build** (`helpVerifyBuild`, in both UIs) checks the app IDEiL runs from against
its build manifests (`Ideil.Project.BuildVerify`, run by the shell as `AppJob.verifyBuild`, off the
frame). A dialog shows how far the check is (`AppMsg.verifyProgress`: files and megabytes) with
**Cancel** (Esc), then the report (`AppMsg.verifyDone`): the verdict, the identity, one line per
group of files with its first problem, and the line about the Lean toolchain's runtime, which the
engine checks when it starts. The message line keeps the short verdict.

Each check has an id (`VerifyBuild.RunState`): Cancel ends the running one (`AppJob.verifyCancel`,
from the dialog's cancel arm in `RunDialog`), and an answer whose id is not the running check's is
dropped. A new run while one is running cancels it first.
-/

namespace Ideil.UI

open VerifyBuild

namespace State

/-- The report's line width in characters under pixel chrome: wide enough that no line of a report
is broken or cut before the pixel dialog wraps it. -/
def pixelWidth : Nat := 4096

/-- The widest line the report dialog shows in `s`'s window, in characters. With pixel chrome the
pixel dialog wraps the body by measured width (`PxDialog.bodyLines`), so the report is not broken
or cut by characters first (`pixelWidth`). -/
def verifyWidth (s : State) : Nat :=
  if s.pxGeom.isSome then pixelWidth else max 40 (min 96 (s.cols - min s.cols 8))

/-- The dialog while the check is running, at `p`. -/
def verifyRunningDialog (s : State) (p : Progress) : Dialog :=
  { title := VerifyBuild.title, body := p.lines s.verifyWidth, buttons := #[("Cancel", .cancel)] }

/-- The dialog with report `r`; its group lines are a table (`Dialog.stops`: the verdict and the
detail columns of `Report.groupLine`), which the GUI lines up in points. -/
def verifyResultDialog (s : State) (r : Report) : Dialog :=
  { title := VerifyBuild.title, body := r.lines s.verifyWidth, buttons := #[("Close", .cancel)],
    stops := Report.groupStops }

/-- Whether the dialog up is Verify This Build's. -/
def verifyDialogUp (s : State) : Bool := (s.dialog?.map (·.title)) == some VerifyBuild.title

/-- Help: Verify This Build: start a check (cancelling a running one) and show its dialog. -/
def helpVerifyBuild (s : State) : State × Array Cmd :=
  let stop := if s.verify.active then #[Cmd.io (.verifyCancel s.verify.run)] else #[]
  let run := s.verify.run + 1
  let s := { s with verify := { run, active := true } }
  ((s.openDialog (s.verifyRunningDialog {})).withMessage "Verifying this build…",
    stop.push (.io (.verifyBuild run)))

/-- `AppMsg.verifyProgress`: the running check's dialog shows how far it is. -/
def verifyProgressMsg (run : Nat) (p : Progress) (s : State) : State × Array Cmd :=
  if run != s.verify.run || !s.verify.active || !s.verifyDialogUp then (s, #[]) else
  (s.openDialog (s.verifyRunningDialog p), #[])

/-- `AppMsg.verifyDone`: the report replaces the running dialog (when it is still up, or no other
overlay is), and the message line says the verdict. -/
def verifyDoneMsg (run : Nat) (r : Report) (s : State) : State × Array Cmd :=
  if run != s.verify.run || !s.verify.active then (s, #[]) else
  let s := { s with verify := { s.verify with active := false } }
  let s := if s.verifyDialogUp || s.overlay.isNone then s.openDialog (s.verifyResultDialog r) else s
  (s.withMessage r.short, #[])

end State

namespace RunVerify

/-- The command of this module. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .helpVerifyBuild => some s.helpVerifyBuild
  | _ => none

end RunVerify

end Ideil.UI
