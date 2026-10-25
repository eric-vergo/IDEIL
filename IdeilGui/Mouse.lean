import Ideil.Term.Input

/-!
# raylib mouse events → `Mouse`

`c/ideil_gui_input.c` (`ideil_gui_mouse`) packs each mouse event into three `UInt32`s:
- `hdr`: bits 0-2 kind (0 press, 1 release, 2 drag, 3 wheel up, 4 wheel down, 5 pointer
  moved: not a `Mouse` event, only `pointerOf` reads it), bits 3-4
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
  | 3 => some .wheelUp | 4 => some .wheelDown
  | _ => none

def buttonOf : UInt32 → MouseButton
  | 0 => .left | 1 => .right | 2 => .middle | _ => .none

/-- Decode a packed array (length a multiple of 3; a trailing partial event is ignored). -/
def decode (cellW cellH : Nat) (words : Array UInt32) : Array Mouse := Id.run do
  let cw := max cellW 1
  let ch := max cellH 1
  let mut out : Array Mouse := #[]
  for i in [0:words.size / 3] do
    let hdr := words[3 * i]!
    let x := words[3 * i + 1]!.toNat
    let y := words[3 * i + 2]!.toNat
    if let some kind := kindOf (hdr &&& 7) then
      let mods : Mods := { shift := hdr &&& 32 != 0, ctrl := hdr &&& 64 != 0, alt := hdr &&& 128 != 0 }
      out := out.push { kind, button := buttonOf ((hdr >>> 3) &&& 3), col := x / cw, row := y / ch, mods }
  return out

/-- The cell under the pointer after this batch (any event carries the position), if any. -/
def pointerOf (cellW cellH : Nat) (words : Array UInt32) : Option (Nat × Nat) :=
  if words.size < 3 then none else
  let i := 3 * (words.size / 3 - 1)
  some (words[i + 1]!.toNat / max cellW 1, words[i + 2]!.toNat / max cellH 1)

end IdeilGui.Mouse
