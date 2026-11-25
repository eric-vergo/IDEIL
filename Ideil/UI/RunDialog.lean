/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunSearch
import Ideil.UI.PxDialog  -- `scrollMax`: how far a tall dialog's body scrolls
import Ideil.UI.PxDialog
import Ideil.UI.Search

/-!
# Dialogs, the key reference and the popups by mouse

The reducer side of `Ideil/UI/Dialog.lean`: `dialogKey` / `dialogMouse` run the buttons of the
open `Overlay.prompt` (`dialogRun`), hooked in `Update.keyEvent` / `updateCore` before the
`mode == .normal` checks, so a dialog takes every key and every mouse event while it is up.
Each dialog keeps the keys of its message-line prompt through `Dialog.keys` (Ctrl-Q, Ctrl-S,
Ctrl-W), and the message line shows the prompt text too (the pty tests and the TUI read it).

Also here: `helpMouse` (the key reference's `[×]`, the wheel, a press outside closes it) and the
pointer helpers the GUI's `shapeAt` uses (`overlayPointer?`).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

/-- Close the dialog: the overlay, the mode and the message line prompt go. -/
def dialogClose (s : State) : State :=
  { s with overlay := none, mode := .normal, message := "" }

/-- Run `a` on the open dialog (`run` is `Command.run`, passed in as the menu does). -/
def dialogRun (run : Command → State → State × Array Cmd) (s : State) (a : DialogAction) :
    State × Array Cmd :=
  let mode := s.mode
  let s0 := s.dialogClose
  match a with
  | .cancel =>
    -- an overwrite dialog's Cancel disarms the second Ctrl-S; a replace one goes idle
    let s0 := s0.setOverwriteArmed false
    let s0 := s0.clearCloseAfterSave  -- a cancelled save keeps the tab
    let s0 :=
      match s.search.phase with
      | .confirm => s0.setSearch fun st => { st with phase := .idle } | _ => s0
    -- Verify This Build's Cancel (or Esc) ends the running check (`RunVerify`)
    if s.verify.active && (s.dialog?.map (·.title)) == some VerifyBuild.title then
      ({ s0 with verify := { s0.verify with active := false } }.withMessage
        "Verify This Build: cancelled", #[.io (.verifyCancel s.verify.run)])
    else (s0, #[])
  | .saveAll => (s0, #[Cmd.saveAll])
  | .discard =>
    match mode with
    | .confirmClose i => s0.closeTabNow i
    -- the quit prompt's state stays (the app ends)
    | _ => ({ s with overlay := none }, #[Cmd.quit])
  | .save =>
    match mode with
    | .confirmClose i =>
      let (s1, c) := s0.switchTab i
      if s1.readOnly then (s1.withMessage State.readOnlyMessage, c) else
      -- the dialog is titled Close Tab: the tab closes once the save completed
      -- (`State.closeAfterSaved` on the shell's save answer)
      (s1.modifyDoc fun d => { d with closeAfterSave := true }, c.push .save)
    | _ => (s0, #[.save])
  | .overwrite => (s0.setOverwriteArmed true, #[.save])
  | .saveAsReplace p found => (s0, #[.saveAs p (.ofFound found)])
  -- the revert keeps the tab
  | .revert => (s0.setOverwriteArmed false |>.clearCloseAfterSave, #[.checkDisk false true])
  | .replaceAll => (s0.setSearch fun st => { st with phase := .idle }).doReplace
  | .run c => run c s0
  -- the shell deletes, `treeMsg` answers
  -- the shell removes the records, `trustRevokedMsg` answers
  | .revokeTrust rs => (s0.withMessage "Stopping trust…", #[.io (.revokeTrust rs)])
  -- the shell writes the remembered choice, `restrictedRememberedMsg` answers
  | .stayRestricted ps =>
    ({ s0 with trust := { s0.trust with prompting := #[] } }, #[.io (.rememberRestricted ps)])
  | .forgetRestricted ps =>
    ({ s0 with trust := { s0.trust with prompting := #[] } }, #[.io (.forgetRestricted ps)])
  | .deletePath p toTrash =>
    (s0.withMessage s!"Deleting {p.fileName.getD p.toString}…", #[.io (.deletePath p toTrash)])
  | .exportTheme p => (s0.withMessage "Exporting theme…", #[.io (.exportTheme s0.themeSpec p true)])
  | .createBlueprint r f =>
    (s0.withMessage "Creating a blueprint from the project's code…", #[.io (.scaffold r (some f))])
  | .migrateComparator r =>
    (s0.withMessage "Moving the Comparator challenge into Comparator/Main/…",
      #[.io (.comparatorMigrate r true)])

/-- Keys while a dialog is up: Left / Right / Tab (Shift-Tab) move the selection, Enter runs the
selected button, Esc the cancel one, the dialog's own keys their button, Page Up / Page Down
scroll a terminal body taller than the box (`Dialog.cellScrollMax`); everything else is
swallowed (the dialog is modal). -/
def dialogKey (run : Command → State → State × Array Cmd) (s : State) (d : Dialog) (k : Key)
    (m : Mods) : State × Array Cmd :=
  let put (d : Dialog) : State × Array Cmd := (s.openDialog d, #[])
  match d.keyButton? k with
  | some i => s.dialogRun run ((d.buttons[i]?.map (·.2)).getD .cancel)
  | none =>
  match k with
  | .left | .up => put (d.moveSel (-1))
  | .right | .down => put (d.moveSel 1)
  | .tab => put (d.moveSel (if m.shift then -1 else 1))
  -- a terminal body taller than the box scrolls by its rows
  | .pageDown | .pageUp =>
    if s.isGui then (s, #[]) else
    let mx := d.cellScrollMax s.cols s.rows
    let page := max 1 ((d.rect s.cols s.rows).h - min (d.rect s.cols s.rows).h 3)
    let t := if k == .pageDown then min mx (d.scroll + page) else d.scroll - min d.scroll page
    put { d with scroll := t }
  | .enter | .char ' ' => s.dialogRun run d.selected
  | .esc => s.dialogRun run .cancel
  | _ => (s, #[])

/-- The mouse while a dialog is up: a left press on a button runs it; the wheel scrolls a body
taller than the box (the GUI's `PxDialog.scrollMax`, the terminal's `Dialog.cellScrollMax`) by its
lines; everything else is swallowed,
except a press on the `×` of the very tab a close dialog is about, which closes it. Motion inside
moves the selection to the button under the pointer. -/
def dialogMouse (run : Command → State → State × Array Cmd) (s : State) (m : Mouse) :
    Option (State × Array Cmd) :=
  match s.dialog? with
  | none => none
  | some d =>
    let rc := d.rect s.cols s.rows
    match m.kind with
    | .press =>
      if m.button != .left then some (s, #[]) else
      match d.buttonAt rc m.col m.row with
      | some i => some (s.dialogRun run ((d.buttons[i]?.map (·.2)).getD .cancel))
      | none =>
        if let .confirmClose i := s.mode then
          let l := layout s
          if l.tabBar.contains m.col m.row && s.tabAt l.tabBar.x m.col == some (i, true) then
            some (s.dialogClose.closeTabNow i)
          else some (s, #[])
        else some (s, #[])
    | .drag =>
      match d.buttonAt rc m.col m.row with
      | some i => some (s.openDialog { d with sel := i }, #[])
      | none => some (s, #[])
    | .wheelUp | .wheelDown =>
      let mx := if s.pxGeom.isSome then PxDialog.scrollMax s else d.cellScrollMax s.cols s.rows
      if mx == 0 then some (s, #[]) else
      let (n, s) := s.wheelRows .dialog m (s.wheelUnit (some PxDialog.lineH))
      some (s.openDialog { d with scroll := wheelTo (min d.scroll mx) n mx }, #[])
    | _ => some (s, #[])

/-- The GUI pointer over a dialog: a hand on its buttons, default elsewhere; `none` without one. -/
def dialogPointer? (s : State) (col row : Nat) : Option Bool :=
  s.dialog?.map fun d => (d.buttonAt (d.rect s.cols s.rows) col row).isSome

/-- The key reference by mouse (`Mode.help`): a left press on `[×]` or outside the box closes it,
the wheel scrolls it (with pixel chrome by points, `State.helpSub`); everything else is
swallowed. -/
def helpMouse (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  if s.mode != .help then none else
  match m.kind with
  | .press =>
    if m.button != .left then some (s, #[]) else
    -- `[×]` or outside the box closes; inside, the press is swallowed
    if (VM.CellHit.CellMap.of s).targetAt? m.col m.row == some (.help .box) then some (s, #[])
    else some ({ s with mode := .normal, helpScroll := 0, helpSub := 0 }, #[])
  | .wheelUp | .wheelDown =>
    match (layout s).px with
    | some p =>
      -- the pixel page by points over its 22 point rows (VS Code's Keyboard Shortcuts list
      -- scrolls by pixels), its last row ending at the view's bottom
      let (d, s) := s.wheelRows .help m Wheel.unitsPerPt
      let (mx, mxSub) := VM.Help.pxMax p VM.Help.guiRows.size
      let (t, sub) := RowScroll.move (fun _ => Wheel.helpRowPt) mx s.helpScroll s.helpSub d mxSub
      some ({ s with helpScroll := t, helpSub := sub }, #[])
    | none =>
    let (d, s) := s.wheelRows .help m (s.wheelUnit (some Wheel.helpRowPt))
    let mx := KeyMap.helpMaxScroll s.rows s.isGui
    some ({ s with helpScroll := wheelTo s.helpScroll d mx }, #[])
  | _ => some (s, #[])

/-- The GUI pointer over the key reference: a hand on `[×]`. -/
def helpPointer? (s : State) (col row : Nat) : Option Bool :=
  if s.mode != .help then none else
  some ((VM.CellHit.CellMap.of s).targetAt? col row == some (.help .close))

/-- The pointer rule for `IdeilGui.Loop.shapeAt` over the dialog, the key reference, the popups
and the find bar's buttons (`some true` = hand, `none`: none of them is under the pointer). -/
def overlayPointer? (s : State) (col row : Nat) : Option Bool :=
  s.dialogPointer? col row <|> s.helpPointer? col row <|> s.popupPointer? col row <|>
    (if (s.findButtonAt col row).isSome then some true else none)

end State

end Ideil.UI
