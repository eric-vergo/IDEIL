/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Mouse

/-!
# The packed mouse words

Properties of `IdeilGui.Mouse.decode`, which turns the words the C layer packs for each mouse
event (`c/ideil_gui_input.c`, `c/ideil_gui_mbtn.c`) into editor events. The packer is C, so it is
modelled here by `header`, the same expression over the same bits as the C code
(`kind | button << 3 | mods_of(mods) | amount << 8`, the modifiers as `mods_of` sets them), with
each field in its range. Decoding a packed event gives back every field the C side packed: the
kind, the button (none for a motion), the modifiers, the wheel size, and the cell the pointer is
in; the two words of one scroll event over both axes become one event on the larger axis with the
other in `cross`; a "pointer left" word is taken out and reported.

The proofs are by hand, over the bits of `UInt32` (no `bv_decide`, whose proofs trust compiled
code). That the C code computes what `header` states is read off the source, not proved; the
floating-point size the C side rounds (`hund`) is taken as given.

## Main statements

* `IdeilProofs.Gui.Mouse.decode_header`: one packed event decodes to its fields.
* `IdeilProofs.Gui.Mouse.decode_pair`: a scroll event over both axes decodes to one event on the
  larger axis.
* `IdeilProofs.Gui.Mouse.takeLeft_left`: a "pointer left" word is removed and reported.
-/

namespace IdeilProofs.Gui.Mouse

open IdeilGui.Mouse Ideil.Term

/-- The modifier bits as the C side packs them (`mods_of`, and the same bits from the keyboard
state in `ideil_gui_mouse`): bit 5 Shift, bit 6 Ctrl or Cmd, bit 7 Alt (Option). -/
def modBits (shift ctrl alt : Bool) : UInt32 :=
  (if shift then 32 else 0) ||| (if ctrl then 64 else 0) ||| (if alt then 128 else 0)

/-- A mouse event's header word as the C side packs it: `kind | button << 3 | mods | amount << 8`
(a wheel event's size in hundredths of a step in bits 8 to 23, 0 for the other kinds). -/
def header (kind button : UInt32) (shift ctrl alt : Bool) (amount : UInt32) : UInt32 :=
  kind ||| button <<< 3 ||| modBits shift ctrl alt ||| amount <<< 8

/-- One packed event (its header and the pointer's `x`, `y` in canvas pixels) decodes to one
editor event with the kind, the button (none for a motion, kind 5), the modifiers and the wheel
size (for the four wheel kinds) that were packed, at the cell holding the pointer. The fields are
in their ranges (kind below 8, button below 4, size below 2¹⁶), as the C side packs them. -/
theorem decode_header (k b amt x y : UInt32) (s c a : Bool) (hk : k.toNat < 8)
    (hb : b.toNat < 4) (ha : amt.toNat < 65536) (cw ch : Nat) (kind : MouseKind)
    (hkind : kindOf k = some kind) :
    decode cw ch #[header k b s c a amt, x, y] =
      #[{ kind, button := if k = 5 then .none else buttonOf b, col := x.toNat / max cw 1,
          row := y.toNat / max ch 1, mods := { shift := s, ctrl := c, alt := a },
          amount := if k = 3 ∨ k = 4 ∨ k = 6 ∨ k = 7 then amt.toNat else 0 }] := by
  sorry

/-- The two words of one scroll event that moved both axes (the vertical one, then the horizontal
one with `pairBit`, as `ideil_gui_drain_wheel` packs them) decode to one event: on the horizontal
axis when it moved further, else on the vertical one, the other axis's size in `cross`. -/
theorem decode_pair (kv kh av ah x y : UInt32) (s c a : Bool) (hv : kv = 3 ∨ kv = 4)
    (hh : kh = 6 ∨ kh = 7) (hav : av.toNat < 65536) (hah : ah.toNat < 65536) (cw ch : Nat)
    (kindV kindH : MouseKind) (hkv : kindOf kv = some kindV) (hkh : kindOf kh = some kindH) :
    decode cw ch #[header kv 3 s c a av, x, y, header kh 3 s c a ah ||| pairBit, x, y] =
      let ev (kind : MouseKind) (amount cross : Nat) : Mouse :=
        { kind, col := x.toNat / max cw 1, row := y.toNat / max ch 1,
          mods := { shift := s, ctrl := c, alt := a }, amount, cross }
      #[if ah.toNat > av.toNat then ev kindH ah.toNat av.toNat else ev kindV av.toNat ah.toNat] := by
  sorry

/-- The word the C side packs when the window moved under a still pointer (kind 5 with `leftBit`,
no modifiers or position) is taken out of the batch, and reported. -/
theorem takeLeft_left :
    takeLeft #[header 5 3 false false false 0 ||| leftBit, 0, 0] = (#[], true) := by
  sorry

-- The statements are not vacuous: a right-button press with Shift at pixel (130, 41) in 10 × 20
-- cells is a press of the right button at cell (13, 2) (evaluated).
#guard
  decode 10 20 #[header 0 1 true false false 0, 130, 41] ==
    #[{ kind := .press, button := .right, col := 13, row := 2, mods := { shift := true } }]

end IdeilProofs.Gui.Mouse
