/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.SaveCheck
import Ideil.UI.Commands
import Ideil.UI.QuitRule
import Ideil.UI.Layout.Cells
import Ideil.UI.Theme
import Ideil.Term.Input

/-!
# Shared dialog

`Overlay.prompt` carries a `Dialog`: a title, body lines and a row of buttons. It is drawn
centered over the panes (`Dialog.draw`). The terminal draws a box-drawing frame. The GUI draws
blank frame cells and a rounded `Deco.box` (`View.decorations`). These actions open a dialog:

* the confirmations (quit with unsaved tabs, close a dirty tab, overwrite a file that changed on
  disk, Replace in Files);
* the `Delete…` of the file tree (`DialogAction.deletePath`).

The keys are in `State.dialogKey` (`Ideil/UI/RunDialog.lean`):

* Left, Right and Tab move `sel`;
* Enter runs the selected button, and Esc runs the cancel button;
* each key in `keys` runs its button (the one-key answers of the confirmations: Ctrl-Q discards,
  Ctrl-S saves all, Ctrl-W closes, …).

A left press of the mouse on a button runs it. A press elsewhere does nothing, because the dialog
is modal. The GUI pointer is a hand over the buttons.

This file is pure geometry and drawing. It has no `State`.
-/

namespace Ideil.UI

open Ideil.Term

/-- What a dialog button does (`State.dialogRun`). `discard` and `save` act on the tab, or quit,
as the `Mode` of the dialog names (`confirmQuit` → quit without a save, `confirmClose i` → tab
`i`). -/
inductive DialogAction where
  /-- Closes the dialog, and does nothing else. -/
  | cancel
  /-- Quit: `Cmd.saveAll`, then `Cmd.quitIfSaved`. The app quits when each save succeeded. Else it
  stays open, and the message names the files that it did not save. -/
  | saveAll
  /-- Quits without a save, or closes the tab without a save. -/
  | discard
  /-- Close prompt: switches to the tab and does `Cmd.save` on it. The tab closes when the save is
  complete (`EditorDoc.closeAfterSave`), as Ctrl-S and then Ctrl-W do. -/
  | save
  /-- Overwrites the file that changed on disk. -/
  | overwrite
  /-- Save As onto a file that exists: replaces the file `found` at `p` (`Cmd.saveAs`), which the
  question named. If the file changed again after that, IDEiL asks about it again. -/
  | saveAsReplace (p : System.FilePath) (found : Ideil.Core.Found)
  /-- Reloads the tab from disk, and discards the edits (`Cmd.checkDisk false true`). -/
  | revert
  /-- Replace in Files: runs the planned replace. -/
  | replaceAll
  /-- Runs a command (the dialog closes first). -/
  | run (c : Command)
  /-- Deletes `p` (the `Delete…` of the file tree). It moves `p` to the Trash when `toTrash`, else
  it deletes `p` permanently. A permanent delete comes only from a dialog that says so. Such a
  dialog shows when there is no Trash, or when the move to the Trash failed (the question of VS
  Code). -/
  | deletePath (p : System.FilePath) (toTrash : Bool)
  /-- Removes the trust `records` (**Stop Trusting** in `Workspace: Manage Trust…`). -/
  | revokeTrust (records : Array String)
  /-- **Stay restricted** in the trust prompt. IDEiL keeps this choice for `paths`
  (`AppJob.rememberRestricted`), so it does not show the prompt for them again. -/
  | stayRestricted (paths : Array String)
  /-- **Forget Choice** in the trust prompt. IDEiL forgets the remembered **Stay restricted** of
  `paths` (`AppJob.forgetRestricted`). -/
  | forgetRestricted (paths : Array String)
  /-- Exports the theme in use for VS Code to `p`, and replaces the color theme there
  (`AppJob.exportTheme` with `replace`). -/
  | exportTheme (p : System.FilePath)
  /-- Writes the blueprint of the project at `root` into the new folder `folder`
  (`AppJob.scaffold`, Blueprint: Create from Code when its usual folder is in use). -/
  | createBlueprint (root : System.FilePath) (folder : String)
  /-- Makes the moves of the Comparator migration that the dialog showed, in the project at `root`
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
  /-- Extra keys: `(key, button index)` (the one-key answers of the confirmations). -/
  keys : Array (Key × Nat) := #[]
  /-- The character columns at which the table rows of the body start a new cell. The report of
  Verify This Build uses them (the verdict of the group and its detail). A body line is a row when
  it goes past the last stop. It must also have a blank immediately before each stop and no blank at
  a stop. The terminal draws the padded text as it is. The GUI draws each cell at its column in
  points (`PxDialog.bodyLines`). -/
  stops : Array Nat := #[]
  /-- The first body line that the GUI shows when the body is taller than the dialog can be
  (`PxDialog.scrollMax`). The wheel over the dialog moves it. -/
  scroll : Nat := 0
  /-- The body line that leads a list of named items (its index and its text as written), when the
  dialog lists several (the quit dialogs). When the list does not fit, the dialog says so on a line
  of its own (`hint`, `State.fitListHint`). -/
  listLead : Option (Nat × String) := none
  /-- A line of its own above the buttons, never scrolled away (`""`: none): that the list scrolls
  and how (`State.fitListHint`), or that the box is too small to show the list (`offered`). -/
  hint : String := ""
deriving Repr, BEq, Inhabited

namespace Dialog

/-- The buttons row as drawn: `[Save All] [Discard] [Cancel]`. -/
def buttonLabels (d : Dialog) : Array String := d.buttons.map fun (l, _) => s!"[{l}]"

/-- The width of the buttons row (one space between buttons). -/
def buttonsWidth (d : Dialog) : Nat :=
  let ls := d.buttonLabels
  ls.foldl (fun n l => n + listWidth l.toList) 0 + (ls.size - min ls.size 1)

/-- The rows of the `hint` line: 1 when the dialog has one, else 0. -/
def hintRows (d : Dialog) : Nat := if d.hint.isEmpty then 0 else 1

/-- The box. It is wide enough for the title, the widest body line, the `hint` and the buttons, with
2 cells of padding on each side and the frame. Its width is at most `cols - 2`. It has
`body.size + 3` rows (frame, body, buttons, frame) and one more for the `hint`, at most the rows
above the status bar, centered in them. -/
def rect (d : Dialog) (cols rows : Nat) : Rect :=
  let inner := max (max (max (listWidth d.title.toList + 2) d.buttonsWidth)
    (d.body.foldl (fun m l => max m (listWidth l.toList)) 0)) (listWidth d.hint.toList)
  let w := min (max (inner + 4) 20) (cols - min cols 2)
  let rows := rows - min rows 1
  let h := min (d.body.size + 3 + d.hintRows) rows
  ⟨(cols - w) / 2, (rows - h) / 2, w, h⟩

/-- The rows the box `rc` has for the body: its height less the frame, the buttons and the
`hint`. -/
def bodyRows (d : Dialog) (rc : Rect) : Nat := rc.h - min rc.h (3 + d.hintRows)

/-- How far the dialog body of the terminal scrolls (`scroll`). This is the number of body lines
below the rows that the box has for them (`rect`, `bodyRows`), and 0 when the body fits. -/
def cellScrollMax (d : Dialog) (cols rows : Nat) : Nat :=
  d.body.size - min d.body.size (d.bodyRows (d.rect cols rows))

/-- What a dialog that lists items says when the terminal is too small to show one row of its
list or its buttons (`offered`). -/
def tooSmallText : String := "Too small to list the items: enlarge the window"

/-- True if `d` lists items (`listLead`) and a terminal of `cols × rows` cells leaves no row of the
box for its list (`bodyRows`, with a `hint` line), or a box too narrow for its buttons row
(`buttonsWidth`, with the padding and the frame). -/
def tooSmall (d : Dialog) (cols rows : Nat) : Bool :=
  d.listLead.isSome &&
    let rc := { d with hint := tooSmallText }.rect cols rows
    d.bodyRows rc == 0 || rc.w < d.buttonsWidth + 4

/-- The dialog as a terminal of `cols × rows` cells offers it: `d` itself, or, when it is
`tooSmall`, the same box with `tooSmallText` as its `hint` and Cancel as its only button and key
(Enter and Esc then cancel; no answer is given about a list nobody can see). -/
def offered (d : Dialog) (cols rows : Nat) : Dialog :=
  if !d.tooSmall cols rows then d else
  { d with hint := tooSmallText, buttons := #[("Cancel", .cancel)], sel := 0, keys := #[] }

/-- The cells of the buttons on the last inner row, right-aligned: `(index, x, width)`. -/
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

/-- The row of the buttons. -/
def buttonRow (rc : Rect) : Nat := rc.y + rc.h - 2

/-- The button under a cell. -/
def buttonAt (d : Dialog) (rc : Rect) (col row : Nat) : Option Nat :=
  if row != buttonRow rc then none else
  (d.buttonCells rc).findSome? fun (i, x, w) => if x ≤ col && col < x + w then some i else none

/-- The index of the cancel button (the last `cancel`, else the last button). -/
def cancelIdx (d : Dialog) : Nat :=
  match d.buttons.findIdx? (·.2 == .cancel) with
  | some i => i
  | none => d.buttons.size - min d.buttons.size 1

/-- Moves the selection by `delta`, with wraparound. -/
def moveSel (d : Dialog) (delta : Int) : Dialog :=
  let n := d.buttons.size
  if n == 0 then d else
  { d with
    sel := Int.toNat (((Int.ofNat d.sel + delta) % Int.ofNat n + Int.ofNat n) % Int.ofNat n) }

/-- The action of the selected button. -/
def selected (d : Dialog) : DialogAction := (d.buttons[d.sel]?.map (·.2)).getD .cancel

/-- The button that a key runs: one of `keys`, else none. -/
def keyButton? (d : Dialog) (k : Key) : Option Nat :=
  (d.keys.find? (·.1 == k)).map (·.2)

/-- Draws the dialog into `rc`. It draws these parts:

* the frame: `┌─┐│└┘` in the terminal, and blank in the GUI, whose rounded outline is a `Deco.box`;
* the title on the top edge;
* the body;
* the `hint` on its own row above the buttons;
* the buttons (the selected one in `popupSel`, the others in `accent`).

In the terminal, a body that is taller than the box shows its lines from `scroll` on. The last row
shown ends with `…` while more lines follow it. A line wider than the box is shortened in the
middle with `…` (`QuitRule.shortenMiddle`), never cut at its end without a mark. -/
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
  let rowsFor := d.bodyRows rc
  let top := if gui then 0 else min d.scroll (d.body.size - min d.body.size rowsFor)
  -- a line wider than the box: shortened in the middle, never clipped silently
  let fit (ln : String) : String :=
    if listWidth ln.toList ≤ rc.w - 4 then ln else QuitRule.shortenMiddle (rc.w - 4) ln
  for i in [0:rowsFor] do
    let ln := d.body.getD (top + i) ""
    -- a body line below the last row shown: that row says so
    let ln := if !gui && i + 1 == rowsFor && top + i + 1 < d.body.size then
        (if listWidth ln.toList + 1 ≤ rc.w - 4 then ln ++ "…" else ellipsize ln (rc.w - 5))
      else fit ln
    scr := scr.putStr (rc.y + 1 + i) (rc.x + 2) ln th.popup (rc.w - 4)
  if d.hintRows == 1 && rc.h ≥ 4 then
    scr := scr.putStr (rc.y + rc.h - 3) (rc.x + 2) (fit d.hint) th.popup (rc.w - 4)
  let ls := d.buttonLabels
  for (i, x, w) in d.buttonCells rc do
    let st : Style :=
      if i == d.sel then th.popupSel else { th.accent with bg := th.popup.bg, bold := true }
    scr := scr.putStr (buttonRow rc) x (ls.getD i "") st w
  return scr

end Dialog

end Ideil.UI
