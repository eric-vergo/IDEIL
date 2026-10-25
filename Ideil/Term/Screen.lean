/-!
# Cell grid

A `Screen` is a grid of styled cells. `Screen.diff` computes the runs of
cells that differ between two frames; `Ideil.Term.Ansi` turns them into
escape sequences. Every cell is assumed to be one terminal column wide
(see `docs/decisions/WP-01-cell-width.md`).
-/

namespace Ideil.Term

/-- The 8 standard ANSI colours, optionally bright, the terminal default, an xterm
256-colour index, or 24-bit RGB. `Ansi` quantises `idx`/`rgb` for terminals with fewer
colours (`Ansi.Caps`). -/
inductive Color where
  | default
  | std (n : Nat)
  | bright (n : Nat)
  /-- xterm 256-colour index. -/
  | idx (n : Nat)
  | rgb (r g b : UInt8)
deriving Repr, BEq, Inhabited

namespace Color
def black : Color := .std 0
def red : Color := .std 1
def green : Color := .std 2
def yellow : Color := .std 3
def blue : Color := .std 4
def magenta : Color := .std 5
def cyan : Color := .std 6
def white : Color := .std 7
def gray : Color := .bright 0
end Color

structure Style where
  fg : Color := .default
  bg : Color := .default
  bold : Bool := false
  underline : Bool := false
  reverse : Bool := false
  italic : Bool := false
deriving Repr, BEq, Inhabited

structure Cell where
  ch : Char := ' '
  style : Style := {}
deriving Repr, BEq, Inhabited

def Cell.blank : Cell := {}

structure Screen where
  cols : Nat
  rows : Nat
  cells : Array (Array Cell)
  /-- Cursor as (row, col), or `none` to hide it. -/
  cursor : Option (Nat × Nat) := none
deriving Inhabited

namespace Screen

def blank (cols rows : Nat) : Screen :=
  { cols, rows, cells := Array.replicate rows (Array.replicate cols Cell.blank) }

def get (s : Screen) (r c : Nat) : Cell := (s.cells.getD r #[]).getD c Cell.blank

/-- Set one cell; out-of-range writes are ignored. -/
def set (s : Screen) (r c : Nat) (cell : Cell) : Screen :=
  if h : r < s.cells.size then
    let row := s.cells[r]
    if c < row.size then { s with cells := s.cells.set r (row.set! c cell) } else s
  else s

/-- Write `text` at (r, c) with `style`, clipped to `maxCols` cells and the screen edge.
Control characters are shown as spaces. -/
def putStr (s : Screen) (r c : Nat) (text : String) (style : Style := {})
    (maxCols : Nat := 100000) : Screen := Id.run do
  let mut s := s
  let mut col := c
  for ch in text.toList.take maxCols do
    let ch := if ch.toNat < 0x20 || ch.toNat == 0x7f then ' ' else ch
    s := s.set r col { ch, style }
    col := col + 1
  return s

/-- Fill `n` cells of row `r` starting at `c`. -/
def fill (s : Screen) (r c n : Nat) (cell : Cell) : Screen := Id.run do
  let mut s := s
  for i in [0:n] do s := s.set r (c + i) cell
  return s

/-- Restyle a cell in place (keeps its character). -/
def modifyStyle (s : Screen) (r c : Nat) (f : Style → Style) : Screen :=
  let cell := s.get r c
  s.set r c { cell with style := f cell.style }

/-- Plain text of a row (for tests and debugging). -/
def rowText (s : Screen) (r : Nat) : String :=
  String.ofList ((s.cells.getD r #[]).toList.map (·.ch))

end Screen

/-- One screen update. -/
inductive Update where
  /-- Write `cells` starting at (row, col). `eol` means: then clear to end of line. -/
  | run (row col : Nat) (cells : Array Cell) (eol : Bool)
deriving Repr, Inhabited

namespace Screen

/-- Changed runs in one row. Runs separated by fewer than 4 equal cells are merged. -/
private def rowDiff (r : Nat) (old new : Array Cell) : Array Update := Id.run do
  let n := new.size
  let mut out : Array Update := #[]
  let mut start : Option Nat := none
  let mut lastChanged := 0
  for c in [0:n] do
    let changed := old.getD c Cell.blank != new.getD c Cell.blank || c ≥ old.size
    if changed then
      match start with
      | none => start := some c
      | some s =>
        if c > lastChanged + 4 then
          out := out.push (.run r s (new.extract s (lastChanged + 1)) false)
          start := some c
      lastChanged := c
  if let some s := start then
    out := out.push (.run r s (new.extract s (lastChanged + 1)) false)
  return out

/-- Full repaint of a row: content up to the last non-blank cell, then clear-to-EOL. -/
def rowFull (r : Nat) (row : Array Cell) : Update := Id.run do
  let mut last := 0
  for c in [0:row.size] do
    if row[c]! != Cell.blank then last := c + 1
  -- No EL after a full-width row: at the pending-wrap position EL would erase the last cell.
  return .run r 0 (row.extract 0 last) (last < row.size)

/-- Updates turning `old` into `new`. Dimension changes repaint everything. -/
def diff (old new : Screen) : Array Update :=
  if old.cols != new.cols || old.rows != new.rows then
    (Array.range new.rows).map fun r => rowFull r (new.cells.getD r #[])
  else Id.run do
    let mut out := #[]
    for r in [0:new.rows] do
      out := out ++ rowDiff r (old.cells.getD r #[]) (new.cells.getD r #[])
    return out

/-- Updates repainting every row. -/
def full (new : Screen) : Array Update :=
  (Array.range new.rows).map fun r => rowFull r (new.cells.getD r #[])

end Screen

end Ideil.Term
