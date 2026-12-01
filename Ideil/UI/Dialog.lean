/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.SaveCheck
import Ideil.UI.Commands
import Ideil.UI.Layout.Cells
import Ideil.UI.Theme
import Ideil.Term.Input

/-!
# Shared dialog

`Overlay.prompt` carries a `Dialog`: a title, body lines and a row of buttons, drawn centred over
the panes (`Dialog.draw`: a box-drawing frame in the terminal, blank frame cells plus a rounded
`Deco.box` in the GUI, `View.decorations`). The confirmations open one (quit with unsaved tabs,
close a dirty tab, overwrite a file changed on disk, Replace in Files), and so does the file
tree's `Delete…` (`DialogAction.deletePath`).

Keys (`State.dialogKey`, `Ideil/UI/RunDialog.lean`): Left / Right / Tab move `sel`, Enter runs the
selected button, Esc the cancel button, and every key in `keys` its button (the confirmations'
one-key answers: Ctrl-Q discards, Ctrl-S saves all, Ctrl-W closes, …). Mouse: a left press on a
button runs it, a press elsewhere does nothing (the dialog is modal); the GUI pointer is a hand
over the buttons.

This file is pure geometry and drawing; it has no `State`.
-/

namespace Ideil.UI

open Ideil.Term

/-- What a dialog button does (`State.dialogRun`). `discard` and `save` act on the tab / quit the
dialog's `Mode` names (`confirmQuit` → quit without saving, `confirmClose i` → tab `i`). -/
inductive DialogAction where
  /-- Close the dialog, nothing else. -/
  | cancel
  /-- Quit: `Cmd.saveAll` (the app stays open; quit again when clean). -/
  | saveAll
  /-- Quit without saving / close the tab without saving. -/
  | discard
  /-- Close prompt: switch to the tab and `Cmd.save` it; the tab closes once the save completed
  (`EditorDoc.closeAfterSave`), as Ctrl-S then Ctrl-W would. -/
  | save
  /-- Overwrite the file that changed on disk. -/
  | overwrite
  /-- Save As onto an existing file: replace the file `found` at `p` (`Cmd.saveAs`), which the
  question named; a file changed once more since is asked about again. -/
  | saveAsReplace (p : System.FilePath) (found : Ideil.Core.Found)
  /-- Reload the tab from disk, dropping the edits (`Cmd.checkDisk false true`). -/
  | revert
  /-- Replace in Files: run the planned replace. -/
  | replaceAll
  /-- Run a command (the dialog closes first). -/
  | run (c : Command)
  /-- Delete `p` (the file tree's `Delete…`): to the Trash when `toTrash`, else for good (only
  from a dialog that says so: no Trash, or VS Code's question after the Trash failed). -/
  | deletePath (p : System.FilePath) (toTrash : Bool)
  /-- Remove the trust `records` (**Stop Trusting** in `Workspace: Manage Trust…`). -/
  | revokeTrust (records : Array String)
  /-- **Stay restricted** in the trust prompt: remember it for `paths`
  (`AppJob.rememberRestricted`), so the prompt is not shown for them again. -/
  | stayRestricted (paths : Array String)
  /-- **Forget Choice** in the trust prompt: forget the remembered **Stay restricted** of `paths`
  (`AppJob.forgetRestricted`). -/
  | forgetRestricted (paths : Array String)
  /-- Export the theme in use for VS Code to `p`, replacing the colour theme there
  (`AppJob.exportTheme` with `replace`). -/
  | exportTheme (p : System.FilePath)
  /-- Write the blueprint of the project at `root` into the new folder `folder`
  (`AppJob.scaffold`, Blueprint: Create from Code when its usual folder is taken). -/
  | createBlueprint (root : System.FilePath) (folder : String)
  /-- Make the moves of the Comparator migration the dialog showed, in the project at `root`
  (`AppJob.comparatorMigrate` with `apply`, Blueprint: Migrate Comparator Layout…). -/
  | migrateComparator (root : System.FilePath)
deriving Repr, BEq, Inhabited

/-- A modal dialog: title, body lines, buttons `(label, action)`, the selected button. -/
structure Dialog where
  /-- The title, drawn on the top edge. -/
  title : String
  /-- The body lines. -/
  body : Array String := #[]
  /-- The buttons, left to right: `(label, action)`. -/
  buttons : Array (String × DialogAction)
  /-- The selected button, an index into `buttons`. -/
  sel : Nat := 0
  /-- Extra keys: `(key, button index)` (the confirmations' one-key answers). -/
  keys : Array (Key × Nat) := #[]
  /-- The character columns at which the body's table rows start a new cell (Verify This
  Build's report: the group's verdict and its detail). A body line is a row when it reaches past
  the last stop and has a blank just before each stop and none at it; the terminal draws the
  padded text as it is, the GUI draws each cell at its column in points (`PxDialog.bodyLines`). -/
  stops : Array Nat := #[]
  /-- The first body line shown by the GUI when the body is taller than the dialog can be
  (`PxDialog.scrollMax`); the wheel over the dialog moves it. -/
  scroll : Nat := 0
deriving Repr, BEq, Inhabited

namespace Dialog

/-- The buttons row as drawn: `[Save All] [Discard] [Cancel]`. -/
def buttonLabels (d : Dialog) : Array String := d.buttons.map fun (l, _) => s!"[{l}]"

/-- Width of the buttons row (one space between buttons). -/
def buttonsWidth (d : Dialog) : Nat :=
  let ls := d.buttonLabels
  ls.foldl (fun n l => n + listWidth l.toList) 0 + (ls.size - min ls.size 1)

/-- The box: wide enough for the title, the widest body line and the buttons (2 cells of padding
each side, the frame), at most `cols - 2`; `body.size + 3` rows (frame, body, buttons, frame),
centred in the rows above the status bar. -/
def rect (d : Dialog) (cols rows : Nat) : Rect :=
  let inner := max (max (listWidth d.title.toList + 2) d.buttonsWidth)
    (d.body.foldl (fun m l => max m (listWidth l.toList)) 0)
  let w := min (max (inner + 4) 20) (cols - min cols 2)
  let rows := rows - min rows 1
  let h := min (d.body.size + 3) rows
  ⟨(cols - w) / 2, (rows - h) / 2, w, h⟩

/-- How far the terminal's dialog body scrolls (`scroll`): the body lines below the rows the box
has for them (`rect`), 0 when it fits. -/
def cellScrollMax (d : Dialog) (cols rows : Nat) : Nat :=
  let h := (d.rect cols rows).h
  d.body.size - min d.body.size (h - min h 3)

/-- The buttons' cells on the last inner row, right-aligned: `(index, x, width)`. -/
def buttonCells (d : Dialog) (rc : Rect) : Array (Nat × Nat × Nat) := Id.run do
  let ls := d.buttonLabels
  let total := d.buttonsWidth
  let mut x := rc.x + rc.w - 2 - min (rc.w - min rc.w 4) total
  let mut out := #[]
  for i in [0:ls.size] do
    let w := listWidth ls[i]!.toList
    out := out.push (i, x, w)
    x := x + w + 1
  return out

/-- Row of the buttons. -/
def buttonRow (rc : Rect) : Nat := rc.y + rc.h - 2

/-- The button under a cell. -/
def buttonAt (d : Dialog) (rc : Rect) (col row : Nat) : Option Nat :=
  if row != buttonRow rc then none else
  (d.buttonCells rc).findSome? fun (i, x, w) => if x ≤ col && col < x + w then some i else none

/-- Index of the cancel button (the last `cancel`, else the last button). -/
def cancelIdx (d : Dialog) : Nat :=
  match d.buttons.findIdx? (·.2 == .cancel) with
  | some i => i
  | none => d.buttons.size - min d.buttons.size 1

/-- Move the selection by `delta`, wrapping. -/
def moveSel (d : Dialog) (delta : Int) : Dialog :=
  let n := d.buttons.size
  if n == 0 then d else
  { d with
    sel := Int.toNat (((Int.ofNat d.sel + delta) % Int.ofNat n + Int.ofNat n) % Int.ofNat n) }

/-- The action of the selected button. -/
def selected (d : Dialog) : DialogAction := (d.buttons[d.sel]?.map (·.2)).getD .cancel

/-- The button a key runs: one of `keys`, else none. -/
def keyButton? (d : Dialog) (k : Key) : Option Nat :=
  (d.keys.find? (·.1 == k)).map (·.2)

/-- Draw the dialog into `rc`: the frame (`┌─┐│└┘` in the terminal; blank in the GUI, whose
rounded outline is a `Deco.box`), the title on the top edge, the body, the buttons (the selected
one in `popupSel`, the others in `accent`). In the terminal a body taller than the box shows its
lines from `scroll` on, and the last row shown ends with `…` while lines follow it. -/
def draw (scr : Screen) (d : Dialog) (rc : Rect) (th : Theme) (gui : Bool) : Screen := Id.run do
  if rc.w < 6 || rc.h < 3 then return scr
  let mut scr := scr
  for r in [0:rc.h] do
    scr := scr.fill (rc.y + r) rc.x rc.w { ch := ' ', style := th.popup }
  let border : Style := { th.promptBorder with bg := th.popup.bg }
  if !gui then
    let horiz (l r : Char) :=
      l.toString ++ String.ofList (List.replicate (rc.w - 2) '─') ++ r.toString
    scr := scr.putStr rc.y rc.x (horiz '┌' '┐') border
    scr := scr.putStr (rc.y + rc.h - 1) rc.x (horiz '└' '┘') border
    for i in [1:rc.h - 1] do
      scr := scr.set (rc.y + i) rc.x { ch := '│', style := border }
      scr := scr.set (rc.y + i) (rc.x + rc.w - 1) { ch := '│', style := border }
  scr := scr.putStr rc.y (rc.x + 2) s!" {d.title} " border (rc.w - 4)
  let top := if gui then 0 else min d.scroll (d.body.size - min d.body.size (rc.h - 3))
  for i in [0:rc.h - 3] do
    let ln := d.body.getD (top + i) ""
    -- a body line below the last row shown: that row says so
    let ln := if !gui && i + 1 == rc.h - 3 && top + i + 1 < d.body.size then
        (if listWidth ln.toList + 1 ≤ rc.w - 4 then ln ++ "…" else ellipsize ln (rc.w - 5))
      else ln
    scr := scr.putStr (rc.y + 1 + i) (rc.x + 2) ln th.popup (rc.w - 4)
  let ls := d.buttonLabels
  for (i, x, w) in d.buttonCells rc do
    let st : Style :=
      if i == d.sel then th.popupSel else { th.accent with bg := th.popup.bg, bold := true }
    scr := scr.putStr (buttonRow rc) x (ls.getD i "") st w
  return scr

end Dialog

end Ideil.UI
