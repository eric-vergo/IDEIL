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

The pure half of the terminal panel (`PanelTab.terminal`): `TerminalState` holds the emulator
(`Ideil.Term.Vt.VtScreen`, fed by `AppMsg.ptyOutput`), the scrollback offset and the shell's
life cycle; `draw` puts the emulator's rows into the panel body and `cursor?` places the
screen cursor. The reducer (keys, messages, mouse, resize, spawn) is `Ideil/UI/RunTerminal.lean`;
the pty itself lives in the shell (`App.lean`, `Shell.term?`).

```
| Build  Problems (0)  References [Terminal] (F6 leaves, Alt-` hides)       [-9] |
| $ seq 1 40                                                                     |
| 31                                                                             |
```

One terminal (`id = 1`); the id is threaded through every job and message, so more terminals
need no new messages.
-/

namespace Ideil.UI

open Ideil.Term

/-- The terminal panel's state. `alive`: the shell answered `ptySpawned ok`; `spawnRequested`:
a `spawnShell` job is out and not answered yet; `exit?`: the last shell's exit status (the panel
shows the exit line and Enter starts a new one). -/
structure TerminalState where
  /-- The terminal's id in the pty jobs and messages. -/
  id : Nat := 1
  /-- The emulator: screen, scrollback and modes. -/
  vt : Vt.VtScreen := Vt.VtScreen.new 80 7
  /-- Rows scrolled back into the scrollback (0 = live screen). -/
  scroll : Nat := 0
  /-- The shell answered `ptySpawned ok` and has not exited. -/
  alive : Bool := false
  /-- A `spawnShell` job is out and not answered yet. -/
  spawnRequested : Bool := false
  /-- The last shell's exit status. -/
  exit? : Option UInt32 := none
  /-- The directory the shell was started in. -/
  cwd : System.FilePath := ""
  /-- A mouse selection's anchor: the (row, col) cell of the body as drawn (at `scroll`) where
  the press was; `none` without a selection. Cleared by keys, output and scrolling. -/
  selAnchor? : Option (Nat × Nat) := none
  /-- The selection's other end: the (row, col) cell under the pointer. -/
  selHead : Nat × Nat := (0, 0)
  /-- The left button went down in the body and is still held. -/
  selecting : Bool := false
  /-- A command runs in the shell (`AppMsg.ptyBusy`). -/
  busy : Bool := false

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

/-- The line shown under the output once the shell exited with `code`. -/
def exitLine (code : UInt32) : String := s!"[process exited {code}] press Enter to restart"

/-- The scrollback marker at the right of the header (`[-9]`), empty when live. -/
def scrollMarker (t : TerminalState) : String :=
  if t.scroll == 0 then "" else s!"[-{t.scroll}]"

/-- The selection as an ordered (first, last) pair of cells, both included;
`none` without one (a click without a drag selects nothing). Stream order, as in a terminal:
the first row from the first cell, the rows between whole, the last row up to the last cell. -/
def selRange (t : TerminalState) : Option ((Nat × Nat) × (Nat × Nat)) :=
  match t.selAnchor? with
  | none => none
  | some a =>
    let h := t.selHead
    if a == h then none else
    let lt (x y : Nat × Nat) := x.1 < y.1 || (x.1 == y.1 && x.2 < y.2)
    some (if lt h a then (h, a) else (a, h))

/-- Whether body cell (`r`, `c`) lies in the selection `sel` (`selRange`'s pair, both ends
included). -/
def inSel (sel : Option ((Nat × Nat) × (Nat × Nat))) (r c : Nat) : Bool :=
  match sel with
  | none => false
  | some ((r0, c0), (r1, c1)) =>
    (r0 < r || (r0 == r && c0 ≤ c)) && (r < r1 || (r == r1 && c ≤ c1))

/-- `t` without a selection (and no drag in progress). -/
def clearSel (t : TerminalState) : TerminalState :=
  { t with selAnchor? := none, selecting := false }

/-- The selected text: one line per row, trailing blanks trimmed, `\n` between rows. -/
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

/-- `row` padded / cut to `w` cells; a wide glyph cut at the edge becomes a blank. -/
private def fitCells (row : Array Cell) (w : Nat) : Array Cell := Id.run do
  let mut r :=
    if row.size ≥ w then row.extract 0 w else row ++ Array.replicate (w - row.size) Cell.blank
  -- a wide glyph whose continuation fell off the edge
  if w > 0 && (row.getD w Cell.blank).cont then
    r := r.set! (w - 1) { ch := ' ', style := r[w - 1]!.style }
  return r

/-- Draw the terminal into the panel rectangle `rc` (its header row was drawn by `Panel.draw`):
the emulator's rows at the scroll offset, the text the program leaves in the default colours in
`terminal.text`, the selection in `terminal.selectionBg` (else the editor's selection colour),
the `[-N]` marker on the header when scrolled back, the exit line once the shell ended. With
`block` (the focused terminal with pixel chrome) the cursor is a block in `terminal.cursor` (else
the editor's cursor colour) over its glyph in the terminal's background. -/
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

/-- The screen cursor (row, col) inside the body `rc`; `none` when scrolled back, hidden
(DECTCEM), outside the body, or no shell is running. -/
def cursor? (t : TerminalState) (rc : Rect) : Option (Nat × Nat) :=
  if !(t.alive || t.spawnRequested) then none else
  match t.vt.cursorPos? t.scroll with
  | some (r, c) => if r < rc.h && c < rc.w then some (rc.y + r, rc.x + c) else none
  | none => none

end Terminal

end Ideil.UI
