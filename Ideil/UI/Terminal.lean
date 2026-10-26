import Ideil.UI.Layout
import Ideil.UI.Theme
import Ideil.Term.Vt
import Ideil.Term.Encode

/-!
# Integrated terminal: state and drawing (WP3-T3)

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

One terminal (`id = 1`); the id is threaded through every job and message for later multiples.
-/

namespace Ideil.UI

open Ideil.Term

/-- The terminal panel's state. `alive`: the shell answered `ptySpawned ok`; `spawnRequested`:
a `spawnShell` job is out and not answered yet; `exit?`: the last shell's exit status (the panel
shows the exit line and Enter starts a new one). -/
structure TerminalState where
  id : Nat := 1
  vt : Vt.VtScreen := Vt.VtScreen.new 80 7
  /-- Rows scrolled back into the scrollback (0 = live screen). -/
  scroll : Nat := 0
  alive : Bool := false
  spawnRequested : Bool := false
  exit? : Option UInt32 := none
  cwd : System.FilePath := ""

instance : Inhabited TerminalState := ⟨{}⟩

namespace Terminal

/-- The panel body (everything under the header row). -/
def bodyRect (l : Layout) : Rect :=
  if l.panel.h == 0 then {} else ⟨l.panel.x, l.panel.y + 1, l.panel.w, l.panel.h - 1⟩

/-- The bytes for a key, with the emulator's modes (DECCKM, bracketed paste). Cmd never reaches
the shell. -/
def keyBytes (t : TerminalState) (k : Key) (m : Mods) : ByteArray :=
  Encode.key k { m with cmd := false } t.vt.termModes

def exitLine (code : UInt32) : String := s!"[process exited {code}] press Enter to restart"

/-- The scrollback marker at the right of the header (`[-9]`), empty when live. -/
def scrollMarker (t : TerminalState) : String :=
  if t.scroll == 0 then "" else s!"[-{t.scroll}]"

/-- `row` padded / cut to `w` cells; a wide glyph cut at the edge becomes a blank. -/
private def fitCells (row : Array Cell) (w : Nat) : Array Cell := Id.run do
  let mut r := if row.size ≥ w then row.extract 0 w else row ++ Array.replicate (w - row.size) Cell.blank
  -- a wide glyph whose continuation fell off the edge
  if w > 0 && (row.getD w Cell.blank).cont then
    r := r.set! (w - 1) { ch := ' ', style := r[w - 1]!.style }
  return r

/-- Draw the terminal into the panel rectangle `rc` (its header row was drawn by `Panel.draw`):
the emulator's rows at the scroll offset, the `[-N]` marker on the header when scrolled back,
the exit line once the shell ended. -/
def draw (scr : Screen) (t : TerminalState) (rc : Rect) (th : Theme) : Screen := Id.run do
  if rc.h < 2 || rc.w == 0 then return scr
  let body : Rect := ⟨rc.x, rc.y + 1, rc.w, rc.h - 1⟩
  let rows := t.vt.render t.scroll
  let mut scr := scr
  for i in [0:body.h] do
    let y := body.y + i
    let cells := fitCells (rows.getD i #[]) body.w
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
