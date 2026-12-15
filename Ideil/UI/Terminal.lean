/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.Cells
import Ideil.UI.Theme
import Ideil.Term.Vt
import Ideil.Term.Encode

/-!
# Integrated terminal: state and drawing

The pure half of the terminal panel (`PanelTab.terminal`):

* `TerminalState` holds the emulator (`Ideil.Term.Vt.VtScreen`, which gets `AppMsg.ptyOutput`), the
  scrollback offset and the life cycle of the shell.
* `draw` puts the rows of the emulator into the panel body.
* `cursor?` places the screen cursor.

The reducer (keys, messages, mouse, resize, the start of the shell) is `Ideil/UI/RunTerminal.lean`.
The pty itself is in the shell (`App.lean`, `Shell.term?`).

```
| Build  Problems (0)  References [Terminal] (F6 leaves, Alt-` hides)       [-9] |
| $ seq 1 40                                                                     |
| 31                                                                             |
```

There is one terminal (`id = 1`). The id goes through each job and message, so more terminals will
not make new messages necessary.
-/

namespace Ideil.UI

open Ideil.Term

/-- The state of the terminal panel.

* `alive`: the shell answered `ptySpawned ok`.
* `spawnRequested`: a `spawnShell` job is out and not answered yet.
* `exit?`: the exit status of the last shell. The panel shows the exit line, and Enter starts a new
  shell. -/
structure TerminalState where
  /-- The id of the terminal in the pty jobs and messages. -/
  id : Nat := 1
  /-- The emulator: screen, scrollback and modes. -/
  vt : Vt.VtScreen := Vt.VtScreen.new 80 7
  /-- The rows scrolled back into the scrollback (0 = live screen). -/
  scroll : Nat := 0
  /-- True if the shell answered `ptySpawned ok` and did not exit. -/
  alive : Bool := false
  /-- True if a `spawnShell` job is out and not answered yet. -/
  spawnRequested : Bool := false
  /-- The exit status of the last shell. -/
  exit? : Option UInt32 := none
  /-- The directory in which the shell started. -/
  cwd : System.FilePath := ""
  /-- The anchor of a mouse selection: the (row, col) cell of the body as drawn (at `scroll`) where
  the press was. The value is `none` without a selection. Keys, output and the scroll clear it. -/
  selAnchor? : Option (Nat × Nat) := none
  /-- The other end of the selection: the (row, col) cell under the pointer. -/
  selHead : Nat × Nat := (0, 0)
  /-- True if the left button went down in the body and is still held. -/
  selecting : Bool := false
  /-- True if a command runs in the shell (`AppMsg.ptyBusy`). -/
  busy : Bool := false
  /-- The text of a paste that waits for the answer to the question about a paste of more than
  one line (`PasteWarning`, `DialogAction.terminalPaste`); `none` when no paste waits. -/
  pastePending? : Option String := none

instance : Inhabited TerminalState := ⟨{}⟩

namespace Terminal

/-- The panel body (everything under the header row). -/
def bodyRect (l : Layout) : Rect :=
  if l.panel.h == 0 then {} else
  -- in the pixel GUI the panel's cells start `VsM.panelPad` points in: the shell's
  -- columns leave the cells that pad takes (the TUI keeps the whole width)
  let pad := match l.px with
    | some p => (VsM.panelPad * 100 + p.geom.cellW - 1) / max p.geom.cellW 1
    | none => 0
  ⟨l.panel.x, l.panel.y + 1, l.panel.w - min l.panel.w pad, l.panel.h - 1⟩

/-- The bytes for a key, with the emulator's modes (DECCKM, bracketed paste). Cmd never reaches
the shell. -/
def keyBytes (t : TerminalState) (k : Key) (m : Mods) : ByteArray :=
  Encode.key k { m with cmd := false } t.vt.termModes

/-- The line shown under the output after the shell exited with `code`. -/
def exitLine (code : UInt32) : String := s!"[process exited {code}] press Enter to restart"

/-- The scrollback marker at the right of the header (`[-9]`), empty when live. -/
def scrollMarker (t : TerminalState) : String :=
  if t.scroll == 0 then "" else s!"[-{t.scroll}]"

/-- The selection as an ordered (first, last) pair of cells, with both included. The value is `none`
without a selection (a click without a drag selects nothing). The order is the stream order, as in a
terminal. The first row goes from the first cell, the rows between are whole, and the last row goes
up to the last cell. -/
def selRange (t : TerminalState) : Option ((Nat × Nat) × (Nat × Nat)) :=
  match t.selAnchor? with
  | none => none
  | some a =>
    let h := t.selHead
    if a == h then none else
    let lt (x y : Nat × Nat) := x.1 < y.1 || (x.1 == y.1 && x.2 < y.2)
    some (if lt h a then (h, a) else (a, h))

/-- True if body cell (`r`, `c`) is in the selection `sel` (the pair of `selRange`, with both ends
included). -/
def inSel (sel : Option ((Nat × Nat) × (Nat × Nat))) (r c : Nat) : Bool :=
  match sel with
  | none => false
  | some ((r0, c0), (r1, c1)) =>
    (r0 < r || (r0 == r && c0 ≤ c)) && (r < r1 || (r == r1 && c ≤ c1))

/-- `t` without a selection (and no drag in progress). -/
def clearSel (t : TerminalState) : TerminalState :=
  { t with selAnchor? := none, selecting := false }

/-- The selected text: one line for each row, with the blanks at the end trimmed, and `\n` between
rows. -/
def selText (t : TerminalState) : String :=
  match selRange t with
  | none => ""
  | some ((r0, c0), (r1, c1)) =>
    let rows := t.vt.render t.scroll
    let line (r : Nat) : String :=
      let row := rows.getD r #[]
      let a := if r == r0 then c0 else 0
      let b := if r == r1 then min (c1 + 1) row.size else row.size
      let s := (row.extract a b).foldl (fun acc c => if c.cont then acc else acc.push c.ch) ""
      String.ofList (s.toList.reverse.dropWhile (· == ' ')).reverse
    "\n".intercalate ((List.range (r1 + 1 - r0)).map (line <| r0 + ·))

/-- `row`, padded or cut to `w` cells. A wide glyph cut at the edge becomes a blank. -/
private def fitCells (row : Array Cell) (w : Nat) : Array Cell := Id.run do
  let mut r :=
    if row.size ≥ w then row.extract 0 w else row ++ Array.replicate (w - row.size) Cell.blank
  -- a wide glyph whose continuation fell off the edge
  if w > 0 && (row.getD w Cell.blank).cont then
    r := r.set! (w - 1) { ch := ' ', style := r[w - 1]!.style }
  return r

/-- Draws the terminal into the panel rectangle `rc` (`Panel.draw` drew its header row):

* the rows of the emulator at the scroll offset;
* the text that the program leaves in the default colors in `terminal.text`;
* the selection in `terminal.selectionBg` (otherwise the selection color of the editor);
* the `[-N]` marker on the header when scrolled back;
* the exit line after the shell ended.

With `block` (the focused terminal with pixel chrome), the cursor is a block in `terminal.cursor`
(otherwise the cursor color of the editor). The block is over its glyph in the background of the
terminal. -/
def draw (scr : Screen) (t : TerminalState) (rc : Rect) (th : Theme) (block : Bool := false) :
    Screen := Id.run do
  if rc.h < 2 || rc.w == 0 then return scr
  let body : Rect := ⟨rc.x, rc.y + 1, rc.w, rc.h - 1⟩
  let rows := t.vt.render t.scroll
  let sel := selRange t
  let term := th.get .terminal
  let selBg := th.bgOr .terminalSelectionBg th.selection.bg
  let cur? := if !block || !(t.alive || t.spawnRequested) then none else
    (t.vt.cursorPos? t.scroll).filter fun (r, c) => r < body.h && c < body.w
  let mut scr := scr
  for i in [0:body.h] do
    let y := body.y + i
    let cells := fitCells (rows.getD i #[]) body.w
    -- the program's default colours are the terminal's
    let cells := cells.map fun cell =>
      let st := cell.style
      { cell with style := { st with fg := if st.fg == .default then term.fg else st.fg,
                                     bg := if st.bg == .default then term.bg else st.bg } }
    -- the selection
    let cells := if sel.isNone then cells else
      cells.mapIdx fun c cell => if inSel sel i c then
        { cell with style := { cell.style with bg := selBg, reverse := false } } else cell
    -- the block cursor
    let cells := match cur? with
      | some (r, c) => if r != i then cells else cells.modify c fun cell =>
        { cell with style := { cell.style with
            fg := th.bgOr .terminal th.panelHeader.bg,
            bg := th.fgOr .terminalCursor (th.get .cursor).fg, reverse := false } }
      | none => cells
    let splice (line : Array Cell) : Array Cell :=
      if body.x + body.w > line.size then line else
      line.extract 0 body.x ++ cells ++ line.extract (body.x + body.w) line.size
    scr := { scr with cells := scr.cells.modify y splice }
  let mark := scrollMarker t
  if !mark.isEmpty && mark.length + 1 < rc.w then
    scr := scr.putStr rc.y (rc.x + rc.w - mark.length - 1) mark th.panelHeader
  if let some code := t.exit? then
    if !t.alive && !t.spawnRequested then
      let r := min (t.vt.cur.row + 1) (body.h - 1)
      let y := body.y + r
      scr := scr.fill y body.x body.w Cell.blank
      scr := scr.putStr y body.x (exitLine code) th.dim body.w
  return scr

/-- The screen cursor (row, col) inside the body `rc`. The value is `none` when scrolled back,
hidden (DECTCEM), outside the body, or when no shell runs. -/
def cursor? (t : TerminalState) (rc : Rect) : Option (Nat × Nat) :=
  if !(t.alive || t.spawnRequested) then none else
  match t.vt.cursorPos? t.scroll with
  | some (r, c) => if r < rc.h && c < rc.w then some (rc.y + r, rc.x + c) else none
  | none => none

end Terminal

end Ideil.UI
