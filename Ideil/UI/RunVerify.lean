/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunDialog

/-!
# Help: Verify This Build, the reducer side

**Help: Verify This Build** (`helpVerifyBuild`, in both UIs) checks the app from which IDEiL runs
against its build manifests (`Ideil.Project.BuildVerify`). The shell runs the check as
`AppJob.verifyBuild`, off the frame.

* A dialog shows the progress of the check (`AppMsg.verifyProgress`: files and megabytes), with
  **Cancel** (Esc).
* Then it shows the report (`AppMsg.verifyDone`): the verdict, the identity, and one line for each
  group of files with its first problem. The last line is about the runtime of the Lean toolchain,
  which the engine checks when it starts.
* The message line keeps the short verdict.

Each check has an id (`VerifyBuild.RunState`). Cancel ends the running check (`AppJob.verifyCancel`,
from the cancel arm of the dialog in `RunDialog`). An answer whose id is not the id of the running
check is removed. A new run, when a run is in progress, first cancels it.
-/

namespace Ideil.UI

open VerifyBuild

namespace State

/-- The line width of the report in characters under pixel chrome. It is so wide that no line of a
report is broken or cut before the pixel dialog wraps it. -/
def pixelWidth : Nat := 4096

/-- The widest line that the report dialog shows in the window of `s`, in characters. With pixel
chrome, the pixel dialog wraps the body by measured width (`PxDialog.bodyLines`). Thus the report is
not first broken or cut by characters (`pixelWidth`). -/
def verifyWidth (s : State) : Nat :=
  if s.pxGeom.isSome then pixelWidth else max 40 (min 96 (s.cols - min s.cols 8))

/-- The dialog when the check runs, at `p`. -/
def verifyRunningDialog (s : State) (p : Progress) : Dialog :=
  { title := VerifyBuild.title, body := p.lines s.verifyWidth, buttons := #[("Cancel", .cancel)] }

/-- The dialog with report `r`. Its group lines are a table (`Dialog.stops`: the verdict and the
detail columns of `Report.groupLine`), which the GUI lines up in points. -/
def verifyResultDialog (s : State) (r : Report) : Dialog :=
  { title := VerifyBuild.title, body := r.lines s.verifyWidth, buttons := #[("Close", .cancel)],
    stops := Report.groupStops }

/-- True if the open dialog is the dialog of Verify This Build. -/
def verifyDialogUp (s : State) : Bool := (s.dialog?.map (·.title)) == some VerifyBuild.title

/-- Help: Verify This Build. This starts a check (and cancels a running check), and shows its
dialog. -/
def helpVerifyBuild (s : State) : State × Array Cmd :=
  let stop := if s.verify.active then #[Cmd.io (.verifyCancel s.verify.run)] else #[]
  let run := s.verify.run + 1
  let s := { s with verify := { run, active := true } }
  ((s.openDialog (s.verifyRunningDialog {})).withMessage "Verifying this build…",
    stop.push (.io (.verifyBuild run)))

/-- `AppMsg.verifyProgress`: the dialog of the running check shows its progress. -/
def verifyProgressMsg (run : Nat) (p : Progress) (s : State) : State × Array Cmd :=
  if run != s.verify.run || !s.verify.active || !s.verifyDialogUp then (s, #[]) else
  (s.openDialog (s.verifyRunningDialog p), #[])

/-- `AppMsg.verifyDone`: the report replaces the running dialog (when it is still open, or no other
overlay is open). The message line gives the verdict. -/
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
