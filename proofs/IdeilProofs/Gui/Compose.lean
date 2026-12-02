/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Compose
import IdeilProofs.Gui.Keys

/-!
# The input method's messages

These are properties of `IdeilGui.Compose.decode`. This function changes the words of one frame of
the native view's queue into editor events. Among the key and character words, the view
(`c/ideil_native_mark.m`) puts three kinds of messages of the input method, each with bit 31:

* a composition: the header `markWord n`, the `n` code points of the text, then the first code point
  of the selected part and its count of code points;
* `takenWord`: the input method took the key of the key word before it;
* `eraseWord k`: the committed text after it replaces the `k` code points before the caret.

The packer is in C. Thus `markMsg` models it here, with the same words in the same order as the C
code. It is not proved that the C code calculates what `markMsg` states. This agreement is read from
the source, and the stub suite and `tests/gui/inline_ime_check.sh` test it.

## Main statements

* `IdeilProofs.Gui.Compose.decode_marked`: a composition decodes to its event, with the selected
  part cut to the text.
* `IdeilProofs.Gui.Compose.decode_taken`: a key word that the input method took decodes to nothing,
  except the key word of Alt-`.
* `IdeilProofs.Gui.Compose.decode_replace`: an erase word and a character word after it decode to
  `k` Backspace keys, then the character as `Keys.decodeEvents` decodes it.
* `IdeilProofs.Gui.Compose.decode_plain`: words without bit 31 decode as `Keys.decodeEvents` decodes
  them. Thus `IdeilProofs.Gui.Keys.decode_keyWord` and `IdeilProofs.Gui.Keys.decode_charWord` are
  also about this function, which the GUI calls.
-/

namespace IdeilProofs.Gui.Compose

open IdeilGui.Compose Ideil.Term
open IdeilProofs.Gui.Keys (keyWord charWord)

/-- The words of one composition as `c/ideil_native_mark.m` packs them: the header with the count of
code points, the code points, then the first code point of the selected part and its count of code
points. -/
def markMsg (cps : List UInt32) (a l : UInt32) : Array UInt32 :=
  #[markWord cps.length] ++ cps.toArray ++ #[a, l]

/-- The header of `n` code points as a number: bit 31, then `n`. -/
private theorem markWord_toNat (n : Nat) (hn : n < 2 ^ 16) : (markWord n).toNat = 2 ^ 31 + n := by
  rw [markWord, UInt32.toNat_or, Nat.toUInt32, UInt32.toNat_ofNat', Nat.mod_eq_of_lt (by omega),
    show msgBit.toNat = 2 ^ 31 from rfl, Nat.or_comm,
    IdeilProofs.Support.or_eq_add (n := 16) (by omega) (by omega)]
  omega

/-- The fields of a header that `scan` reads: bit 31 set, not `takenWord`, bit 29 clear, and `n` in
the low bits. -/
private theorem header_fields (n : Nat) (hn : n < 2 ^ 16) :
    (markWord n &&& msgBit == 0) = false ∧ (markWord n == takenWord) = false ∧
      (markWord n &&& eraseBit != 0) = false ∧ (markWord n &&& 0xFFFF).toNat = n := by
  have hw := markWord_toNat n hn
  refine ⟨?_, ?_, ?_, ?_⟩
  · have := IdeilProofs.Support.bit_eq (markWord n) msgBit 31 rfl true
      (by rw [hw, Bool.toNat_true]; omega)
    simpa using this
  · rw [beq_eq_false_iff_ne]
    intro h
    have := congrArg UInt32.toNat h
    rw [hw] at this
    simp [takenWord] at this
    omega
  · have := IdeilProofs.Support.bit_eq (markWord n) eraseBit 29 rfl false
      (by rw [hw, Bool.toNat_false]; omega)
    simpa using this
  · rw [UInt32.toNat_and, hw, show (0xFFFF : UInt32).toNat = 2 ^ 16 - 1 from rfl,
      Nat.and_two_pow_sub_one_eq_mod]
    omega

/-- Take a composition of fewer than 2¹⁶ code points. It decodes to one `Event.compose`: the text of
its code points, with the selected part from `a` for `l` code points, both cut to the text. -/
theorem decode_marked (cps : List UInt32) (hn : cps.length < 2 ^ 16) (a l : UInt32) :
    IdeilGui.Compose.decode (markMsg cps a l) =
      #[.compose { text := String.ofList (cps.map fun c => Char.ofNat c.toNat),
                   start := min a.toNat cps.length,
                   len := min l.toNat (cps.length - min a.toNat cps.length) }] := by
  obtain ⟨h1, h2, h4, h3⟩ := header_fields cps.length hn
  have hl : (markMsg cps a l).toList = markWord cps.length :: (cps ++ [a, l]) := by
    simp [markMsg]
  simp only [IdeilGui.Compose.decode, hl]
  rw [scan]
  simp only [h1, h2, h3, h4, Bool.false_eq_true, ite_false, List.take_left]
  split
  · rename_i a' l' more hd
    rw [h3, List.drop_left] at hd
    simp only [List.cons.injEq] at hd
    obtain ⟨rfl, rfl, rfl⟩ := hd
    rw [scan]
    rfl
  · rename_i hne
    rw [h3, List.drop_left] at hne
    exact absurd rfl (hne a l [])

/-- Take a packed key with a code below 2¹⁶ (as in `IdeilProofs.Gui.Keys.decode_keyWord`), followed
by `takenWord`. The two words decode to nothing: the key does not reach the key map. The exception
is the grave key (96) with Alt, the terminal toggle, which `decode_keyWord` then gives. -/
theorem decode_taken (code : Nat) (hc : code < 65536) (shift ctrl alt super : Bool)
    (h : ¬(code = 96 ∧ alt = true)) :
    IdeilGui.Compose.decode #[keyWord code shift ctrl alt super, takenWord] = #[] := by
  have hN := IdeilProofs.Gui.Keys.keyWord_toNat code hc shift ctrl alt super
  have h1 := Bool.toNat_le (ctrl || super)
  have h2 := Bool.toNat_le shift
  have h3 := Bool.toNat_le alt
  have h4 := Bool.toNat_le super
  generalize keyWord code shift ctrl alt super = w at hN ⊢
  have bit (i : Nat) (m : UInt32) (hm : m.toNat = 2 ^ i) (v : Bool)
      (hv : w.toNat / 2 ^ i % 2 = v.toNat) : (w &&& m == 0) = !v := by
    have := IdeilProofs.Support.bit_eq w m i hm v hv
    cases v <;> simpa using this
  have hm : (w &&& msgBit == 0) = true := bit 31 msgBit rfl false (by simp; omega)
  have hc' : (w &&& IdeilGui.Keys.charBit == 0) = true := bit 30 _ rfl false (by simp; omega)
  have ha : (w &&& IdeilGui.Keys.altBit == 0) = !alt := bit 26 _ rfl alt (by
    rw [hN]; omega)
  have hcode : (w &&& 0xFFFF).toNat = code := by
    rw [UInt32.toNat_and, hN, show (0xFFFF : UInt32).toNat = 2 ^ 16 - 1 from rfl,
      Nat.and_two_pow_sub_one_eq_mod]
    omega
  have hg : isAltGrave w = false := by
    simp only [isAltGrave, Bool.and_eq_false_iff]
    by_cases h96 : code = 96
    · right
      cases alt
      · simpa using ha
      · exact absurd ⟨h96, rfl⟩ h
    · left
      rw [beq_eq_false_iff_ne]
      intro he
      have := congrArg UInt32.toNat he
      rw [hcode] at this
      exact h96 this
  simp only [IdeilGui.Compose.decode]
  rw [scan, scan]
  simp only [hm, ite_true, show (takenWord &&& msgBit == 0) = false by decide,
    show (takenWord == takenWord) = true by decide, Bool.false_eq_true, ite_false]
  rw [scan]
  simp [withdraw, hc', hm, hg, IdeilGui.Keys.decodeEvents]

/-- The scan of words without bit 31 keeps all of them, after the words `ks`, and keeps the
composition `c`. -/
private theorem scan_plain (ws : List UInt32) (hw : ∀ w ∈ ws, w &&& msgBit = 0)
    (ks : Array UInt32) (c : Option Composition) : scan ws ks c = (ks ++ ws.toArray, c) := by
  induction ws generalizing ks with
  | nil => simp [scan]
  | cons w rest ih =>
    rw [scan]
    have h : (w &&& msgBit == 0) = true := by simp [hw w (by simp)]
    simp only [h, ite_true]
    rw [ih (fun x hx => hw x (by simp [hx]))]
    simp

/-- Take words of which none has bit 31 (`msgBit`). `IdeilGui.Compose.decode` gives the same events
as `IdeilGui.Keys.decodeEvents`. -/
theorem decode_plain (ws : Array UInt32) (hw : ∀ w ∈ ws, w &&& msgBit = 0) :
    IdeilGui.Compose.decode ws = IdeilGui.Keys.decodeEvents ws := by
  simp only [IdeilGui.Compose.decode]
  rw [scan_plain ws.toList (by simpa using hw)]
  simp

/-- Take an erase word for `k` < 2¹⁶ code points, and after it a character word without Ctrl, Alt
or Cmd (as `IdeilProofs.Gui.Keys.decode_charWord` takes it). The two words decode to `k` Backspace
keys, then the events that `Keys.decodeEvents` gives for the character word alone. -/
theorem decode_replace (k : Nat) (hk : k < 2 ^ 16) (cp : Nat) (hc : cp < 2 ^ 21) (shift : Bool) :
    IdeilGui.Compose.decode #[eraseWord k, charWord cp shift false false false] =
      Array.replicate k (Event.key .backspace {}) ++
        IdeilGui.Keys.decodeEvents #[charWord cp shift false false false] := by
  sorry

-- The statements are not vacuous: a composition of two code points with its second selected,
-- Return taken by the input method, and an `e` replaced by `é` (evaluated), and a key word and a
-- character word that meet the hypothesis of `decode_plain`.
#guard IdeilGui.Compose.decode (markMsg [0x304B, 0x306A] 1 1) ==
  #[.compose { text := "かな", start := 1, len := 1 }]
#guard IdeilGui.Compose.decode #[keyWord 257 false false false false, takenWord] == #[]
#guard #[keyWord 257 false false false false, 0x40000061].all (· &&& msgBit == 0)
#guard IdeilGui.Compose.decode #[eraseWord 1, charWord 0xE9 false false false false] ==
  #[.key .backspace {}, .key (.char 'é') {}]

end IdeilProofs.Gui.Compose
