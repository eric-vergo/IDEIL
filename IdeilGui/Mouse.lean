/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Input

/-!
# Native mouse events as editor events

The native view's queue (`c/ideil_native_queue.c`, drained in order by `ideil_gui_mouse` of
`c/ideil_gui_ninput.m`) packs each mouse event into three `UInt32`s:
- `hdr`, with these bits:
  - bits 0-2, the kind. The kinds are 0 press, 1 release, 2 drag, 3 wheel up, 4 wheel down, 5
    pointer moved, 6 wheel left and 7 wheel right. Kinds 6 and 7 come from the x-offset of the
    wheel. Kind 5 is delivered as `.drag` with button `.none`, the motion event of the reducer,
    unless a button drag is in the same batch.
  - bits 3-4, the button (0 left, 1 right, 2 middle, 3 none);
  - bit 5 Shift, bit 6 Ctrl or Cmd, bit 7 Alt (Option);
  - bits 8-23, the size of a wheel event in hundredths of a step;
  - bit 24 on a kind-5 word: the pointer is outside the window after the window moved
    (`takeLeft`);
  - bit 25 on a horizontal wheel word (`pairBit`): the same OS scroll event as the vertical word
    before it.
- one wheel word (or pair) for each OS scroll event, each with its own size. A pair becomes one
  event on its larger axis (the vertical one on a tie, as the predominant axis of VS Code). The
  size of the other axis goes in `Mouse.cross`. The wheel classifier reads it, but nothing scrolls
  by it.
- `x`, `y`: the pointer in canvas pixels (HiDPI: device pixels, as the cells).

Pixels become cells here (`cellW × cellH`), and with pixel chrome also window points
(`decodePt`). Thus the C side stays a plain reader. The module is pure, so the stub tests cover it.
The shell counts double clicks (`App.stampClicks`).
-/

namespace IdeilGui.Mouse

open Ideil.Term

/-- The event kind of a header's bits 0-2 (`none`: unknown). -/
def kindOf : UInt32 → Option MouseKind
  | 0 => some .press | 1 => some .release | 2 => some .drag
  | 3 => some .wheelUp | 4 => some .wheelDown | 5 => some .drag
  | 6 => some .wheelLeft | 7 => some .wheelRight  -- the scroll event's x-offset
  | _ => none

/-- The button of the bits 3-4 of a header (0 left, 1 right, 2 middle). -/
def buttonOf : UInt32 → MouseButton
  | 0 => .left | 1 => .right | 2 => .middle | _ => .none

/-- Bit 25 of a horizontal wheel word: the same OS event as the vertical wheel word before it. -/
def pairBit : UInt32 := 0x2000000

/-- True if word `i` is the horizontal half of a pair (`pairBit` after a vertical wheel word). -/
def pairedAt (words : Array UInt32) (i : Nat) : Bool :=
  let h := words[3 * i]!
  i > 0 && (h &&& 7 == 6 || h &&& 7 == 7) && h &&& pairBit != 0 &&
    (words[3 * (i - 1)]! &&& 7 == 3 || words[3 * (i - 1)]! &&& 7 == 4)

/-- The size that the `hund` of `c/ideil_gui_words.c` packs into bits 8-23 for a scroll offset `v`
(a model read off that C expression). It is `|v|` in hundredths of a step, rounded, at most
65535. It is 0 for NaN (no step). Thus a NaN delta from the system scrolls nothing, and is never
converted to an integer. -/
def wheelHund (v : Float) : UInt32 :=
  if v.isNaN then 0
  else
    let a := v.abs
    if a > 655.35 then 65535 else (a * 100 + 0.5).toUInt32

/-- Decodes a packed array (length a multiple of 3). A partial event at the end is ignored. -/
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
      -- a wheel event's size (bits 8-23, hundredths of a step)
      let amount :=
        if hdr &&& 7 == 3 || hdr &&& 7 == 4 || hdr &&& 7 == 6 || hdr &&& 7 == 7 then
        ((hdr >>> 8) &&& 0xFFFF).toNat else 0
      let ev : Mouse := { kind, button, col := x / cw, row := y / ch, mods, amount }
      if pairedAt words i then
        -- one OS event over both axes: its larger axis, the other as `cross`
        match out.back? with
        | some v =>
          let one := if amount > v.amount then { ev with cross := v.amount }
            else { v with cross := amount }
          out := out.pop.push one
        | none => out := out.push ev
      else out := out.push ev
  return out

/-- Bit 24 of a motion word (kind 5): the window moved or changed size under a still pointer, which
is now outside its content (`c/ideil_gui_ninput.m`). The word carries no position. -/
def leftBit : UInt32 := 0x1000000

/-- The words without `leftBit` events, and if one came. -/
def takeLeft (words : Array UInt32) : Array UInt32 × Bool := Id.run do
  let mut out : Array UInt32 := #[]
  let mut left := false
  for i in [0:words.size / 3] do
    let hdr := words[3 * i]!
    if hdr &&& 7 == 5 && hdr &&& leftBit != 0 then left := true
    else out := out ++ #[hdr, words[3 * i + 1]!, words[3 * i + 2]!]
  return (out, left)

/-- Motion events (`.drag`, button `.none`) only when the pointer got to a new cell after `last`
(the cell of the last motion delivered). Returns the kept events and the new `last`. Else pixel
moves inside one cell get to the reducer each frame. -/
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

/-- `decode` for a window with pixel chrome. Each event also carries the pointer in window points
(`Mouse.pt`, pixels × 100 / `dpi`). With `band? = some (top, statusRow)`, these rules apply. `top`
is the top edge of the status band in canvas pixels, and `statusRow` is the status row of the
reducer.

* A pointer in the band is on the status row.
* A pointer between the grid and the band (the slack strip) is on the row above it. -/
def decodePt (cellW cellH dpi : Nat) (band? : Option (Nat × Nat)) (words : Array UInt32) :
    Array Mouse :=
  let ms := decode cellW cellH words
  let n := words.size / 3
  -- `decode` drops a motion that comes with a button drag: pair the kept events with their words
  let buttonDrag := (List.range n).any fun i => words[3 * i]! &&& 7 == 2
  let kept := (List.range n).filter fun i =>
    !(words[3 * i]! &&& 7 == 5 && buttonDrag) && (kindOf (words[3 * i]! &&& 7)).isSome &&
      !pairedAt words i
  (ms.zip kept.toArray).map fun (m, i) =>
    let x := words[3 * i + 1]!.toNat
    let y := words[3 * i + 2]!.toNat
    let row := match band? with
      | some (top, sr) => if y ≥ top then sr else if m.row ≥ sr then sr - min sr 1 else m.row
      | none => m.row
    { m with row, pt := some (x * 100 / max dpi 1, y * 100 / max dpi 1) }

end IdeilGui.Mouse
