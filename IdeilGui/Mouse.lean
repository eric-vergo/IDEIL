/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Input

/-!
# raylib mouse events → `Mouse`

`c/ideil_gui_input.c` (`ideil_gui_mouse`) packs each mouse event into three `UInt32`s:
- `hdr`: bits 0-2 kind (0 press, 1 release, 2 drag, 3 wheel up, 4 wheel down, 5 pointer
  moved: delivered as `.drag` with button `.none`, the reducer's motion event (WP2-P7 §11,
  F1a: QA5-01), unless a button drag is in the same batch; round 4 M1: 6 wheel left, 7 wheel
  right from the wheel's x-offset; round 5 R: a kind-5 word with bit 24 set means the pointer is
  outside the window after it moved, `takeLeft`), bits 3-4
  button (raylib numbering: 0 left, 1 right, 2 middle, 3 none), bit 5 Shift, bit 6
  Ctrl or Cmd, bit 7 Alt (Option);
- `x`, `y`: the pointer in canvas pixels (HiDPI: physical pixels, as the cells).

Pixels become cells here (`cellW × cellH`), so the C side stays a plain reader. Pure,
so the stub tests cover it. Double clicks are counted by the shell (`App.stampClicks`).
-/

namespace IdeilGui.Mouse

open Ideil.Term

def kindOf : UInt32 → Option MouseKind
  | 0 => some .press | 1 => some .release | 2 => some .drag
  | 3 => some .wheelUp | 4 => some .wheelDown | 5 => some .drag
  | 6 => some .wheelLeft | 7 => some .wheelRight  -- round 4 M1: GLFW's x-offset
  | _ => none

def buttonOf : UInt32 → MouseButton
  | 0 => .left | 1 => .right | 2 => .middle | _ => .none

/-- Decode a packed array (length a multiple of 3; a trailing partial event is ignored). -/
def decode (cellW cellH : Nat) (words : Array UInt32) : Array Mouse := Id.run do
  let cw := max cellW 1
  let ch := max cellH 1
  let mut out : Array Mouse := #[]
  let n := words.size / 3
  let buttonDrag := (List.range n).any fun i => words[3 * i]! &&& 7 == 2
  for i in [0:n] do
    let hdr := words[3 * i]!
    let x := words[3 * i + 1]!.toNat
    let y := words[3 * i + 2]!.toNat
    if hdr &&& 7 == 5 && buttonDrag then continue
    if let some kind := kindOf (hdr &&& 7) then
      let mods : Mods :=
        { shift := hdr &&& 32 != 0, ctrl := hdr &&& 64 != 0, alt := hdr &&& 128 != 0 }
      let button := if hdr &&& 7 == 5 then .none else buttonOf ((hdr >>> 3) &&& 3)
      -- round 5 V5: a wheel event's size (bits 8-23, hundredths of a step)
      let amount :=
        if hdr &&& 7 == 3 || hdr &&& 7 == 4 || hdr &&& 7 == 6 || hdr &&& 7 == 7 then
        (hdr >>> 8).toNat else 0
      out := out.push { kind, button, col := x / cw, row := y / ch, mods, amount }
  return out

/-- Round 5 R (V-4): bit 24 of a motion word (kind 5) marks "the window moved or changed size
under a still pointer, which is now outside its content" (`c/ideil_gui_input.c`; no position).
Returns the words without such events and whether one came. -/
def leftBit : UInt32 := 0x1000000

def takeLeft (words : Array UInt32) : Array UInt32 × Bool := Id.run do
  let mut out : Array UInt32 := #[]
  let mut left := false
  for i in [0:words.size / 3] do
    let hdr := words[3 * i]!
    if hdr &&& 7 == 5 && hdr &&& leftBit != 0 then left := true
    else out := out ++ #[hdr, words[3 * i + 1]!, words[3 * i + 2]!]
  return (out, left)

/-- Motion events (`.drag`, button `.none`) only when the pointer reached a new cell since
`last` (the cell of the last motion delivered); returns the kept events and the new `last`.
Pixel moves inside one cell would otherwise reach the reducer every frame. -/
def dedupMotion (last : Option (Nat × Nat)) (ms : Array Mouse) : Array Mouse × Option (Nat × Nat) :=
  ms.foldl (init := (#[], last)) fun (out, last) m =>
    if m.kind == .drag && m.button == .none then
      if last == some (m.col, m.row) then (out, last) else (out.push m, some (m.col, m.row))
    else (out.push m, last)

/-- The cell under the pointer after this batch (any event carries the position), if any. -/
def pointerOf (cellW cellH : Nat) (words : Array UInt32) : Option (Nat × Nat) :=
  if words.size < 3 then none else
  let i := 3 * (words.size / 3 - 1)
  some (words[i + 1]!.toNat / max cellW 1, words[i + 2]!.toNat / max cellH 1)

/-- Round 5 V1: `decode` for a window with pixel chrome: each event also carries the pointer in
window points (`Mouse.pt`, pixels × 100 / `dpi`), and with `band? = some (top, statusRow)` (the
status band's top edge in canvas pixels and the reducer's status row) a pointer in the band is on
the status row, and one between the grid and the band (the slack strip) on the row above it. -/
def decodePt (cellW cellH dpi : Nat) (band? : Option (Nat × Nat)) (words : Array UInt32) :
    Array Mouse :=
  let ms := decode cellW cellH words
  let n := words.size / 3
  -- `decode` drops a motion that comes with a button drag: pair the kept events with their words
  let buttonDrag := (List.range n).any fun i => words[3 * i]! &&& 7 == 2
  let kept := (List.range n).filter fun i =>
    !(words[3 * i]! &&& 7 == 5 && buttonDrag) && (kindOf (words[3 * i]! &&& 7)).isSome
  (ms.zip kept.toArray).map fun (m, i) =>
    let x := words[3 * i + 1]!.toNat
    let y := words[3 * i + 2]!.toNat
    let row := match band? with
      | some (top, sr) => if y ≥ top then sr else if m.row ≥ sr then sr - min sr 1 else m.row
      | none => m.row
    { m with row, pt := some (x * 100 / max dpi 1, y * 100 / max dpi 1) }

end IdeilGui.Mouse
