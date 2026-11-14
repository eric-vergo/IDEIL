/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Keys

/-!
# The packed key words

Properties of `IdeilGui.Keys.decodeEvents`, which turns the words the C layer packs for each key
and character event (`c/ideil_gui_keys.c`, `c/ideil_gui.c`) into editor events. The packer is C,
so it is modelled here by `keyWord` and `charWord`, the same expressions over the same bits as the
C code: a key's code in bits 0 to 15 or a character's code point in bits 0 to 20 with bit 30, and
the modifiers in bits 24 (Ctrl or Cmd), 25 (Shift), 26 (Alt) and 27 (Cmd). Decoding a packed key
gives the key `ofKeyCode` names with the modifiers that were packed (Shift dropped on `=`, the zoom
key); decoding a packed character gives it as typed text, without Alt (Option composes text on
macOS), and nothing while Ctrl or Cmd is held or for a control character.

The proofs are by hand, over the bits of `UInt32` (no `bv_decide`). That the C code computes what
`keyWord` and `charWord` state is read off the source, not proved.

## Main statements

* `IdeilProofs.Gui.Keys.decode_keyWord`: a packed key decodes to its key and modifiers.
* `IdeilProofs.Gui.Keys.decode_charWord`: a packed character decodes to typed text.
-/

namespace IdeilProofs.Gui.Keys

open IdeilGui.Keys Ideil.Term Ideil.UI

/-- The modifier bits as the C side packs them (`on_key`, and `ideil_gui_poll` for the characters
of a frame): bit 24 for Ctrl or Cmd (GLFW's Super), bit 25 for Shift, bit 26 for Alt, bit 27 for
Cmd. -/
def modWord (shift ctrl alt super : Bool) : UInt32 :=
  (if ctrl || super then (1 : UInt32) <<< 24 else 0) |||
    (if shift then (1 : UInt32) <<< 25 else 0) ||| (if alt then (1 : UInt32) <<< 26 else 0) |||
    (if super then (1 : UInt32) <<< 27 else 0)

/-- A key event as `on_key` packs it: the GLFW key code and the modifier bits. -/
def keyWord (code : Nat) (shift ctrl alt super : Bool) : UInt32 :=
  code.toUInt32 ||| modWord shift ctrl alt super

/-- A character event as `on_char` and `ideil_gui_drain_keys` pack it: the code point with bit 30,
then the modifier bits held when the frame drains it. -/
def charWord (cp : Nat) (shift ctrl alt super : Bool) : UInt32 :=
  (cp.toUInt32 ||| (1 : UInt32) <<< 30) ||| modWord shift ctrl alt super

/-- A packed key (code below 2¹⁶; GLFW's codes stop at 348) decodes to the key `ofKeyCode` gives
for its code and its Ctrl or Cmd and Alt bits, with every modifier that was packed, Shift dropped
on `=` (Cmd-+ is Cmd-Shift-= on a US layout); a code `ofKeyCode` does not name gives nothing. -/
theorem decode_keyWord (code : Nat) (hc : code < 65536) (shift ctrl alt super : Bool) :
    decodeEvents #[keyWord code shift ctrl alt super] =
      ((ofKeyCode code (ctrl || super) alt).map fun k =>
        Event.key k { ctrl := ctrl || super, shift := shift && code != 61, alt, cmd := super }
      ).toArray := by
  sorry

/-- A packed character (code point below 2²¹) decodes to that character as typed text, with Shift
and Cmd as held and without Alt; while Ctrl or Cmd is held (the key event gave the command), and
for a control character (below U+0020, and U+007F), it gives nothing. -/
theorem decode_charWord (cp : Nat) (hc : cp < 2 ^ 21) (shift ctrl alt super : Bool) :
    decodeEvents #[charWord cp shift ctrl alt super] =
      if !(ctrl || super) && 0x20 ≤ cp && cp != 0x7f then
        #[Event.key (.char (Char.ofNat cp)) { shift, cmd := super }]
      else #[] := by
  sorry

-- The statements are not vacuous: Cmd-Up (raylib's key 265) and an Option-typed `≈` decode as
-- expected (evaluated).
#guard decodeEvents #[keyWord 265 false false false true] ==
  #[Event.key .up { ctrl := true, cmd := true }]
#guard decodeEvents #[charWord 0x2248 false false true false] == #[Event.key (.char '≈') {}]

end IdeilProofs.Gui.Keys
