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

/-- Or of two numbers whose bits do not overlap (`x` below `2 ^ n`, `y` a multiple of it) is
their sum. -/
private theorem or_eq_add {x y n : Nat} (hx : x < 2 ^ n) (hy : y % 2 ^ n = 0) :
    x ||| y = x + y := by
  obtain ⟨q, rfl⟩ : ∃ q, y = q <<< n := ⟨y / 2 ^ n, by
    rw [Nat.shiftLeft_eq]; have := Nat.div_add_mod y (2 ^ n); rw [hy] at this; rw [Nat.mul_comm]
    omega⟩
  rw [Nat.or_comm, ← Nat.shiftLeft_add_eq_or_of_lt hx, Nat.add_comm]

/-- Bit `i` of a number is set exactly when its `2 ^ i` digit is 1. -/
private theorem and_pow_ne_zero (N i : Nat) : N &&& 2 ^ i ≠ 0 ↔ N / 2 ^ i % 2 = 1 := by
  rw [show N / 2 ^ i % 2 = 1 ↔ N.testBit i = true by rw [Nat.testBit_eq_decide_div_mod_eq]; simp]
  cases hb : N.testBit i
  · simp only [Bool.false_eq_true, iff_false, Classical.not_not]
    apply Nat.eq_of_testBit_eq
    intro j
    simp only [Nat.testBit_and, Nat.testBit_two_pow, Nat.zero_testBit]
    by_cases hij : i = j
    · subst hij; simp [hb]
    · simp [hij]
  · simp only [iff_true]
    intro hz
    have := congrArg (Nat.testBit · i) hz
    simp [Nat.testBit_and, Nat.testBit_two_pow_self, hb] at this

/-- A one-bit mask of a word is set exactly when that digit of the word is 1. -/
private theorem bit_eq (H m : UInt32) (i : Nat) (hm : m.toNat = 2 ^ i) (v : Bool)
    (hv : H.toNat / 2 ^ i % 2 = v.toNat) : (H &&& m != 0) = v := by
  have : (H &&& m = 0) ↔ H.toNat &&& 2 ^ i = 0 := by
    rw [← hm, ← UInt32.toNat_and, ← UInt32.toNat_inj]; rfl
  rw [Bool.eq_iff_iff, bne_iff_ne, ne_eq, this, ← ne_eq, and_pow_ne_zero, hv]
  cases v <;> simp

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

/-- A packed key (code below 2¹⁶; GLFW's codes stop at 348) decodes to the key `ofKeyCode` gives
for its code and its Ctrl or Cmd and Alt bits, with every modifier that was packed, Shift dropped
on `=` (Cmd-+ is Cmd-Shift-= on a US layout); a code `ofKeyCode` does not name gives nothing. -/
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

/-- A packed character (code point below 2²¹) decodes to that character as typed text, with Shift
and Cmd as held and without Alt; while Ctrl or Cmd is held (the key event gave the command), and
for a control character (below U+0020, and U+007F), it gives nothing. -/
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

-- The statements are not vacuous: Cmd-Up (raylib's key 265) and an Option-typed `≈` decode as
-- expected (evaluated).
#guard decodeEvents #[keyWord 265 false false false true] ==
  #[Event.key .up { ctrl := true, cmd := true }]
#guard decodeEvents #[charWord 0x2248 false false true false] == #[Event.key (.char '≈') {}]

end IdeilProofs.Gui.Keys
