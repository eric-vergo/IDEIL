/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Keys
import IdeilProofs.Support

/-!
# The packed key words

These are properties of `IdeilGui.Keys.decodeEvents`. This function changes the words that the C
layer packs for each key and character event (the native view's queue, `c/ideil_native_queue.c`)
into editor events. The packer is in C. Thus `keyWord` and `charWord` model it here, with the same
expressions over the same bits as the C code:

* the code of a key in bits 0 to 15, or the code point of a character in bits 0 to 20 with bit 30;
* the modifiers in bits 24 (Ctrl or Cmd), 25 (Shift), 26 (Alt) and 27 (Cmd).

The decoder gives a packed key as the key that `ofKeyCode` names, with the modifiers that were
packed. It drops Shift on `=`, the zoom key. The decoder gives a packed character as typed text
without Alt, because Option composes text on macOS. It gives nothing while Ctrl or Cmd is held, or
for a control character.

The proofs are by hand, over the bits of `UInt32`, because the rule of the package bans
`bv_decide`. It is not proved that the C code calculates what `keyWord` and `charWord` state. This
agreement is read from the source.

## Main statements

* `IdeilProofs.Gui.Keys.decode_keyWord`: a packed key decodes to its key and modifiers.
* `IdeilProofs.Gui.Keys.decode_charWord`: a packed character decodes to typed text.
-/

namespace IdeilProofs.Gui.Keys

open IdeilGui.Keys Ideil.Term Ideil.UI
open IdeilProofs.Support

/-- The modifier bits as the C side packs them (`keymods`, for a key and for a character, from the
modifiers of its event). Bit 24 is for Ctrl or Cmd (`super` is Cmd), bit 25 for Shift, bit 26 for
Alt and bit 27 for Cmd. -/
def modWord (shift ctrl alt super : Bool) : UInt32 :=
  (if ctrl || super then (1 : UInt32) <<< 24 else 0) |||
    (if shift then (1 : UInt32) <<< 25 else 0) ||| (if alt then (1 : UInt32) <<< 26 else 0) |||
    (if super then (1 : UInt32) <<< 27 else 0)

/-- A key event as `ideil_native_key` packs it: the key number (GLFW's numbering) and the modifier
bits. -/
def keyWord (code : Nat) (shift ctrl alt super : Bool) : UInt32 :=
  code.toUInt32 ||| modWord shift ctrl alt super

/-- A character event as `ideil_native_text` packs it: the code point with bit 30, then the modifier
bits of its event. -/
def charWord (cp : Nat) (shift ctrl alt super : Bool) : UInt32 :=
  (cp.toUInt32 ||| (1 : UInt32) <<< 30) ||| modWord shift ctrl alt super

/-- The modifier bits as a number. -/
private theorem modWord_toNat (s c a u : Bool) :
    (modWord s c a u).toNat =
      2 ^ 24 * (c || u).toNat + 2 ^ 25 * s.toNat + 2 ^ 26 * a.toNat + 2 ^ 27 * u.toNat := by
  cases s <;> cases c <;> cases a <;> cases u <;> decide

/-- A key word as a number: the code, then the modifier bits. -/
private theorem keyWord_toNat (code : Nat) (hc : code < 65536) (s c a u : Bool) :
    (keyWord code s c a u).toNat =
      code + 2 ^ 24 * (c || u).toNat + 2 ^ 25 * s.toNat + 2 ^ 26 * a.toNat + 2 ^ 27 * u.toNat := by
  have h1 := Bool.toNat_le (c || u)
  have h2 := Bool.toNat_le s
  have h3 := Bool.toNat_le a
  have h4 := Bool.toNat_le u
  rw [keyWord, UInt32.toNat_or, modWord_toNat, Nat.toUInt32, UInt32.toNat_ofNat',
    Nat.mod_eq_of_lt (by omega), or_eq_add (n := 24) (by omega) (by omega)]
  omega

/-- A character word as a number: the code point, bit 30, then the modifier bits. -/
private theorem charWord_toNat (cp : Nat) (hc : cp < 2 ^ 21) (s c a u : Bool) :
    (charWord cp s c a u).toNat = cp + 2 ^ 30 +
      (2 ^ 24 * (c || u).toNat + 2 ^ 25 * s.toNat + 2 ^ 26 * a.toNat + 2 ^ 27 * u.toNat) := by
  have h1 := Bool.toNat_le (c || u)
  have h2 := Bool.toNat_le s
  have h3 := Bool.toNat_le a
  have h4 := Bool.toNat_le u
  rw [charWord, UInt32.toNat_or, UInt32.toNat_or, modWord_toNat, Nat.toUInt32,
    UInt32.toNat_ofNat', Nat.mod_eq_of_lt (by omega), show ((1 : UInt32) <<< 30).toNat = 2 ^ 30
      from rfl, Nat.or_assoc, Nat.or_comm (2 ^ 30),
    or_eq_add (y := 2 ^ 30) (n := 30) (by omega) (by omega),
    or_eq_add (x := cp) (n := 21) (by omega) (by omega)]
  omega

/-- The modifier and kind bits `decodeEvents` reads, of a word whose number has them at their
places above bit 21. -/
private theorem flags (e : UInt32) (low : Nat) (ch c s a u : Bool) (hlow : low < 2 ^ 21)
    (he : e.toNat = low + 2 ^ 30 * ch.toNat +
      (2 ^ 24 * c.toNat + 2 ^ 25 * s.toNat + 2 ^ 26 * a.toNat + 2 ^ 27 * u.toNat)) :
    (e &&& charBit != 0) = ch ∧ (e &&& ctrlBit != 0) = c ∧ (e &&& shiftBit != 0) = s ∧
      (e &&& altBit != 0) = a ∧ (e &&& cmdBit != 0) = u := by
  have h0 := Bool.toNat_le ch
  have h1 := Bool.toNat_le c
  have h2 := Bool.toNat_le s
  have h3 := Bool.toNat_le a
  have h4 := Bool.toNat_le u
  refine ⟨bit_eq e _ 30 rfl ch ?_, bit_eq e _ 24 rfl c ?_, bit_eq e _ 25 rfl s ?_,
    bit_eq e _ 26 rfl a ?_, bit_eq e _ 27 rfl u ?_⟩ <;>
    rw [he] <;> cases ch <;> cases c <;> cases s <;> cases a <;> cases u <;> simp <;> omega

/-- Take a packed key with a code below 2¹⁶ (the codes of GLFW stop at 348). It decodes to the key
that `ofKeyCode` gives for its code and its Ctrl or Cmd and Alt bits. The event has each modifier
that was packed, but Shift is dropped on `=` (Cmd-+ is Cmd-Shift-= on a US layout). A code that
`ofKeyCode` does not name gives nothing. -/
theorem decode_keyWord (code : Nat) (hc : code < 65536) (shift ctrl alt super : Bool) :
    decodeEvents #[keyWord code shift ctrl alt super] =
      ((ofKeyCode code (ctrl || super) alt).map fun k =>
        Event.key k { ctrl := ctrl || super, shift := shift && code != 61, alt, cmd := super }
      ).toArray := by
  have hN := keyWord_toNat code hc shift ctrl alt super
  obtain ⟨fch, fc, fs, fa, fu⟩ := flags _ code false (ctrl || super) shift alt super
    (by omega) (by rw [hN]; simp; omega)
  have fcode : (keyWord code shift ctrl alt super).toNat &&& 65535 = code := by
    rw [show (65535 : Nat) = 2 ^ 16 - 1 from rfl, Nat.and_two_pow_sub_one_eq_mod, hN]
    have := Bool.toNat_le (ctrl || super)
    omega
  have fch' : keyWord code shift ctrl alt super &&& charBit = 0 := by simpa using fch
  simp only [decodeEvents]
  simp [fch', fcode, fc, fs, fa, fu]
  cases ofKeyCode code (ctrl || super) alt <;> by_cases h61 : code = 61 <;> simp [h61]

/-- A packed character with a code point below 2²¹ decodes to that character as typed text. The
event has Shift and Cmd as held, and it does not have Alt. The decoder gives nothing in two cases:

* while Ctrl or Cmd is held (the key event gave the command);
* for a control character (below U+0020, and U+007F).
-/
theorem decode_charWord (cp : Nat) (hc : cp < 2 ^ 21) (shift ctrl alt super : Bool) :
    decodeEvents #[charWord cp shift ctrl alt super] =
      if !(ctrl || super) && 0x20 ≤ cp && cp != 0x7f then
        #[Event.key (.char (Char.ofNat cp)) { shift, cmd := super }]
      else #[] := by
  have hN := charWord_toNat cp hc shift ctrl alt super
  obtain ⟨fch, fc, fs, fa, fu⟩ := flags _ cp true (ctrl || super) shift alt super hc
    (by rw [hN]; simp)
  have fcp : (charWord cp shift ctrl alt super).toNat &&& 2097151 = cp := by
    rw [show (2097151 : Nat) = 2 ^ 21 - 1 from rfl, Nat.and_two_pow_sub_one_eq_mod, hN]
    have := Bool.toNat_le (ctrl || super)
    omega
  have fch' : ¬(charWord cp shift ctrl alt super &&& charBit = 0) := by simpa using fch
  simp only [decodeEvents]
  have fc' : charWord cp shift ctrl alt super &&& ctrlBit = 0 ↔ ctrl = false ∧ super = false := by
    cases ctrl <;> cases super <;> simpa using fc
  simp [fch', fcp, fc', fs, fa, fu]
  cases ctrl <;> cases super <;> simp only [Bool.or_false, Bool.or_true] at fc <;> simp [fc] <;>
    by_cases hcp : 32 ≤ cp ∧ ¬cp = 127 <;> simp [hcp]

-- The statements are not vacuous: Cmd-Up (key 265) and an Option-typed `≈` decode as
-- expected (evaluated).
#guard decodeEvents #[keyWord 265 false false false true] ==
  #[Event.key .up { ctrl := true, cmd := true }]
#guard decodeEvents #[charWord 0x2248 false false true false] == #[Event.key (.char '≈') {}]

end IdeilProofs.Gui.Keys
