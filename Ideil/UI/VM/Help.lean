/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Nav
import Ideil.UI.State.Cmd
import Ideil.UI.State.Record
import Ideil.UI.KeyMap
import Ideil.UI.VM.Types

/-!
# The key reference's view model

What the key reference (`Mode.help`, F1, Help ▸ Key Reference) shows, for both painters
(`docs/decisions/WP6-B5-view-models.md`): its title, one row per bound command (generated from
`KeyMap`, so it cannot drift from the dispatch), then the legend rows; the reducer's scroll
(`State.helpScroll`, in terminal rows) and its largest useful value. The terminal's box
(`CellHelp`) and the GUI's page (`PxHelp`) lay the rows out in their own units; the pixel page's
box and scroll range are here (`pxBox`, `pxMax`), so that the reducer's wheel and keys keep the
page's position in points (`State.helpScroll` rows of 22 points and `State.helpSub` points), as VS
Code's Keyboard Shortcuts list scrolls by pixels.

The two views differ on purpose in how a row reads: the terminal shows its text line (`keys`
padded to 22 columns, then the title; a legend line as written), the GUI a title on the left and the
keys as key caps on the right (the line split at its first run of two spaces). Each row carries
both.
The rows depend only on the key map and the front end, so they are computed once (`guiRows`,
`tuiRows`).
-/

namespace Ideil.UI.VM.Help

/-- What a point of the key reference is. -/
inductive Target
  /-- The box (a press inside it stays inside). -/
  | box
  /-- The close action (`[×]`). -/
  | close
deriving Repr, BEq, Inhabited

instance : Named Target where
  name | .box => "help" | .close => "help.close"

/-- One row of the reference. -/
structure Row where
  /-- The keys (a legend row: what precedes its first run of two spaces). -/
  keys : String
  /-- The command's title (a legend row: what follows the keys). -/
  title : String
  /-- The terminal's text line. -/
  line : String
  /-- A legend row (dim in the GUI, never hovered); a blank legend row is a gap. -/
  legend : Bool
deriving Repr, BEq, Inhabited

/-- The key reference as both painters show it. -/
structure HelpVM where
  /-- The title line (the terminal's first row). -/
  title : String
  /-- The command rows, then the legend rows. -/
  rows : Array Row
  /-- The first row shown (`State.helpScroll`). -/
  scroll : Nat
  /-- The points of the first row scrolled out above the pixel page's list (`State.helpSub`; 0 in
  the terminal). -/
  sub : Nat := 0
  /-- The largest useful scroll (`KeyMap.helpMaxScroll`). -/
  maxScroll : Nat
deriving Repr, Inhabited

/-- A legend line as `(keys, title)` (cut at the first run of two or more spaces); a blank line is
`("", "")`; a line without such a run is a title only. -/
def split (l : String) : String × String :=
  match l.splitOn "  " with
  | [] => ("", "")
  | [t] => ("", t.trimAscii.toString)
  | k :: rest => (k.trimAscii.toString, (String.intercalate "  " rest).trimAscii.toString)

/-- The rows of the reference of the GUI (`gui`) or the terminal: the commands' (keys, title) from
the key map itself (the text lines lose the split when the keys are longer than their 22
columns), then the legend lines. -/
def rowsOf (gui : Bool) : Array Row :=
  let lines := KeyMap.helpLines gui
  let refs := Command.all.filterMap fun c =>
    let ks := ", ".intercalate (KeyMap.shellKeysFor gui c).toList
    if ks.isEmpty then none else some (ks, c.title)
  let cmds := refs.mapIdx fun i (keys, title) =>
    { keys, title, line := lines.getD (i + 1) "", legend := false }
  let legend := (lines.extract (1 + refs.size) lines.size).map fun line =>
    let (keys, title) := split line
    { keys, title, line, legend := true }
  cmds ++ legend

/-- The GUI's rows (computed once). -/
def guiRows : Array Row := rowsOf true

/-- The terminal's rows (computed once). -/
def tuiRows : Array Row := rowsOf false

/-- The title line (computed once). -/
def titleLine : String := (KeyMap.helpLines false).getD 0 ""

/-! ### The pixel page's geometry -/

/-- The height of a pixel row (points). -/
def pxRowH : Nat := 22
/-- The height of the pixel page's header (points). -/
def pxHeadH : Nat := 35
/-- The width of the pixel page (points). -/
def pxWidth : Nat := 620
/-- The points above the first row inside the list's view. -/
def pxPad : Nat := 4

/-- The pixel page's box for `n` rows in layout `p`: centred between the title bar and the status
area, as high as its rows need within them. -/
def pxBox (p : PxLayout) (n : Nat) : PxRect :=
  let top := p.title.y + p.title.h + 8
  let bottom := p.status.y - min p.status.y 8
  let room := bottom - min bottom top
  let h := min room (pxHeadH + n * pxRowH + 8 + 2)
  let w := min pxWidth (p.window.w - min p.window.w 32)
  ⟨(p.window.w - min p.window.w w) / 2, top + (room - min room h) / 2, w, h⟩

/-- The list's view of a page in `box`: under the header, inside the border. -/
def pxView (box : PxRect) : PxRect :=
  ⟨box.x + 1, box.y + 1 + pxHeadH, box.w - min box.w 2, box.h - min box.h (pxHeadH + 2 + 4)⟩

/-- The deepest position of the pixel list of `n` rows in layout `p`, as (row, points into it):
the last row ends at the view's bottom (`RowScroll.maxOf`); `(0, 0)` when the rows fit. -/
def pxMax (p : PxLayout) (n : Nat) : Nat × Nat :=
  let v := pxView (pxBox p n)
  RowScroll.maxOf (fun _ => pxRowH) n (v.h - min v.h pxPad)

/-- The key reference of state `s` (`none`: not open). -/
def compute (s : State) : Option HelpVM :=
  if s.mode != .help then none else
  let rows := if s.isGui then guiRows else tuiRows
  some { title := titleLine, rows, scroll := s.helpScroll, sub := s.helpSub,
         maxScroll := KeyMap.helpMaxScrollOf (rows.size + 1) s.rows }

end Ideil.UI.VM.Help
