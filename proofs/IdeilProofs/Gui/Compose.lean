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

* a composition: the header `markWord n k`, the `n` code points of the text, then the first code
  point of the selected part and its count of code points; `k` counts the code points before the
  caret that the composition takes the place of;
* `takenWord`: the input method took the key of the key word before it;
* `eraseWord k`: the committed text after it replaces the `k` code points before the caret.

The packer is in C. Thus `markMsg` models it here, with the same words in the same order as the C
code. It is not proved that the C code calculates what `markMsg` states. This agreement is read from
the source, and the stub suite and `tests/gui/inline_ime_check.sh` test it.

## Main statements

* `IdeilProofs.Gui.Compose.decode_marked`: a composition decodes to its event, with the selected
  part cut to the text and the count of the code points that it takes the place of.
* `IdeilProofs.Gui.Compose.decode_taken`: a key word that the input method took decodes to nothing,
  except the key word of Alt-`.
* `IdeilProofs.Gui.Compose.decode_replace`: two runs of words without bit 31 with an erase word
  between them decode to the events of the first run as `Keys.decodeEvents` decodes it,
  `Event.replace k`, then the events of the second run: the replacement keeps its place between
  the two runs, for runs of all lengths.
* `IdeilProofs.Gui.Compose.decode_plain`: words without bit 31 decode as `Keys.decodeEvents` decodes
  them. Thus `IdeilProofs.Gui.Keys.decode_keyWord` and `IdeilProofs.Gui.Keys.decode_charWord` are
  also about this function, which the GUI calls.
-/

namespace IdeilProofs.Gui.Compose

open IdeilGui.Compose Ideil.Term
open IdeilGui.Keys (charBit altBit ctrlBit shiftBit cmdBit ofKeyCode)
open IdeilProofs.Gui.Keys (keyWord charWord)

/-- The words of one composition as `c/ideil_native_mark.m` packs them: the header with the count of
code points and the count `k` of the code points before the caret that it takes the place of, the
code points, then the first code point of the selected part and its count of code points. -/
def markMsg (cps : List UInt32) (k : Nat) (a l : UInt32) : Array UInt32 :=
  #[markWord cps.length k] ++ cps.toArray ++ #[a, l]

/-- The header of `n` code points in the place of `k` code points as a number: bit 31, `k` from bit
16, then `n`. -/
private theorem markWord_toNat (n k : Nat) (hn : n < 2 ^ 16) (hk : k < 2 ^ 13) :
    (markWord n k).toNat = 2 ^ 31 + k * 2 ^ 16 + n := by
  have hk' : k.toUInt32.toNat = k := by
    rw [Nat.toUInt32, UInt32.toNat_ofNat', Nat.mod_eq_of_lt (by omega)]
  have hn' : n.toUInt32.toNat = n := by
    rw [Nat.toUInt32, UInt32.toNat_ofNat', Nat.mod_eq_of_lt (by omega)]
  have hs : (k.toUInt32 <<< 16).toNat = k * 2 ^ 16 := by
    rw [UInt32.toNat_shiftLeft, hk', show (16 : UInt32).toNat % 32 = 16 from rfl, Nat.shiftLeft_eq,
      Nat.mod_eq_of_lt (by omega)]
  have h3 : (2 ^ 31 ||| k * 2 ^ 16) = 2 ^ 31 + k * 2 ^ 16 := by
    rw [Nat.or_comm, IdeilProofs.Support.or_eq_add (n := 31) (by omega) (by omega)]
    omega
  have h4 : (2 ^ 31 + k * 2 ^ 16) ||| n = 2 ^ 31 + k * 2 ^ 16 + n := by
    rw [Nat.or_comm, IdeilProofs.Support.or_eq_add (n := 16) hn (by omega)]
    omega
  rw [markWord, UInt32.toNat_or, UInt32.toNat_or, hs, hn', show msgBit.toNat = 2 ^ 31 from rfl, h3,
    h4]

/-- The fields of a header that `scan` reads: bit 31 set, not `takenWord`, bit 29 clear, `n` in
the low bits and `k` in bits 16..28. -/
private theorem header_fields (n k : Nat) (hn : n < 2 ^ 16) (hk : k < 2 ^ 13) :
    (markWord n k &&& msgBit == 0) = false ∧ (markWord n k == takenWord) = false ∧
      (markWord n k &&& eraseBit != 0) = false ∧ (markWord n k &&& 0xFFFF).toNat = n ∧
      coverOf (markWord n k) = k := by
  have hw := markWord_toNat n k hn hk
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · have := IdeilProofs.Support.bit_eq (markWord n k) msgBit 31 rfl true
      (by rw [hw, Bool.toNat_true]; omega)
    simpa using this
  · rw [beq_eq_false_iff_ne]
    intro h
    have := congrArg UInt32.toNat h
    rw [hw] at this
    simp [takenWord] at this
    omega
  · have := IdeilProofs.Support.bit_eq (markWord n k) eraseBit 29 rfl false
      (by rw [hw, Bool.toNat_false]; omega)
    simpa using this
  · rw [UInt32.toNat_and, hw, show (0xFFFF : UInt32).toNat = 2 ^ 16 - 1 from rfl,
      Nat.and_two_pow_sub_one_eq_mod]
    omega
  · rw [coverOf, UInt32.toNat_and, UInt32.toNat_shiftRight, hw,
      show (16 : UInt32).toNat % 32 = 16 from rfl, Nat.shiftRight_eq_div_pow,
      show (0x1FFF : UInt32).toNat = 2 ^ 13 - 1 from rfl, Nat.and_two_pow_sub_one_eq_mod]
    omega

/-- Take a composition of fewer than 2¹⁶ code points in the place of `k` < 2¹³ code points before
the caret. It decodes to one `Event.compose`: the text of its code points, with the selected part
from `a` for `l` code points, both cut to the text, in the place of `k` code points. -/
theorem decode_marked (cps : List UInt32) (hn : cps.length < 2 ^ 16) (k : Nat) (hk : k < 2 ^ 13)
    (a l : UInt32) :
    IdeilGui.Compose.decode (markMsg cps k a l) =
      #[.compose { text := String.ofList (cps.map fun c => Char.ofNat c.toNat),
                   start := min a.toNat cps.length,
                   len := min l.toNat (cps.length - min a.toNat cps.length), replaces := k }] := by
  obtain ⟨h1, h2, h4, h3, h5⟩ := header_fields cps.length k hn hk
  have hl : (markMsg cps k a l).toList = markWord cps.length k :: (cps ++ [a, l]) := by
    simp [markMsg]
  simp only [IdeilGui.Compose.decode, hl]
  rw [scan]
  simp only [h1, h2, h3, h4, Bool.false_eq_true, ite_false, List.take_left]
  split
  · rename_i a' l' more hd
    rw [h3, List.drop_left] at hd
    simp only [List.cons.injEq] at hd
    obtain ⟨rfl, rfl, rfl⟩ := hd
    rw [scan, h5]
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
  have hN : (keyWord code shift ctrl alt super).toNat = _ :=
    IdeilProofs.Support.key_toNat code hc shift ctrl alt super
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
  simp [withdraw, hc', hm, hg, events, IdeilGui.Keys.decodeEvents]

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

/-- The events of words without bit 31 after the words `run` are those that `Keys.decodeEvents`
gives for all of them. -/
private theorem events_plain (ws : List UInt32) (hw : ∀ w ∈ ws, w &&& msgBit = 0)
    (run : Array UInt32) : events ws run = IdeilGui.Keys.decodeEvents (run ++ ws.toArray) := by
  induction ws generalizing run with
  | nil => simp [events]
  | cons w rest ih =>
    rw [events]
    have h : (w &&& msgBit != 0) = false := by simp [hw w (by simp)]
    simp only [h, Bool.false_eq_true, ite_false]
    rw [ih (fun x hx => hw x (by simp [hx]))]
    simp

/-- The scan of words without bit 31 followed by any words `rest` puts the first words after the
words `ks` and goes on with `rest`. -/
private theorem scan_plain_append (ws : List UInt32) (hw : ∀ w ∈ ws, w &&& msgBit = 0)
    (rest : List UInt32) (ks : Array UInt32) (c : Option Composition) :
    scan (ws ++ rest) ks c = scan rest (ks ++ ws.toArray) c := by
  induction ws generalizing ks with
  | nil => simp
  | cons w ws ih =>
    rw [List.cons_append, scan]
    have h : (w &&& msgBit == 0) = true := by simp [hw w (by simp)]
    simp only [h, ite_true]
    rw [ih (fun x hx => hw x (by simp [hx]))]
    simp

/-- The events of words without bit 31 followed by any words `rest` are the events of `rest` after
the words `run` and the first words. -/
private theorem events_plain_append (ws : List UInt32) (hw : ∀ w ∈ ws, w &&& msgBit = 0)
    (rest : List UInt32) (run : Array UInt32) :
    events (ws ++ rest) run = events rest (run ++ ws.toArray) := by
  induction ws generalizing run with
  | nil => simp
  | cons w ws ih =>
    rw [List.cons_append, events]
    have h : (w &&& msgBit != 0) = false := by simp [hw w (by simp)]
    simp only [h, Bool.false_eq_true, ite_false]
    rw [ih (fun x hx => hw x (by simp [hx]))]
    simp

/-- Take words of which none has bit 31 (`msgBit`). `IdeilGui.Compose.decode` gives the same events
as `IdeilGui.Keys.decodeEvents`. -/
theorem decode_plain (ws : Array UInt32) (hw : ∀ w ∈ ws, w &&& msgBit = 0) :
    IdeilGui.Compose.decode ws = IdeilGui.Keys.decodeEvents ws := by
  simp only [IdeilGui.Compose.decode]
  rw [scan_plain ws.toList (by simpa using hw), events_plain _ (by simpa using hw)]
  simp

/-- Take two runs of words `ws` and `ws'` of which none has bit 31 (`msgBit`), as
`decode_plain` takes them, and an erase word for `k` < 2¹⁶ code points between them. The words
decode to the events that `Keys.decodeEvents` gives for `ws`, then the event `Event.replace k`, then
the events that `Keys.decodeEvents` gives for `ws'`: the replacement keeps its place between the two
runs, for runs of all lengths. -/
theorem decode_replace (ws ws' : Array UInt32) (hw : ∀ w ∈ ws, w &&& msgBit = 0)
    (hw' : ∀ w ∈ ws', w &&& msgBit = 0) (k : Nat) (hk : k < 2 ^ 16) :
    IdeilGui.Compose.decode (ws ++ #[eraseWord k] ++ ws') =
      IdeilGui.Keys.decodeEvents ws ++ #[Event.replace k] ++ IdeilGui.Keys.decodeEvents ws' := by
  have hE : (eraseWord k).toNat = 2 ^ 31 + 2 ^ 29 + k := by
    rw [eraseWord, UInt32.toNat_or, Nat.toUInt32, UInt32.toNat_ofNat', Nat.mod_eq_of_lt (by omega),
      show (msgBit ||| eraseBit).toNat = 2 ^ 31 + 2 ^ 29 from rfl, Nat.or_comm,
      IdeilProofs.Support.or_eq_add (n := 16) (by omega) (by omega)]
    omega
  have e1 : (eraseWord k &&& msgBit == 0) = false := by
    have := IdeilProofs.Support.bit_eq _ msgBit 31 rfl true (by rw [hE, Bool.toNat_true]; omega)
    simpa using this
  have e2 : (eraseWord k == takenWord) = false := by
    rw [beq_eq_false_iff_ne]
    intro h
    have := congrArg UInt32.toNat h
    rw [hE] at this
    simp [takenWord] at this
    omega
  have e3 : (eraseWord k &&& eraseBit != 0) = true :=
    IdeilProofs.Support.bit_eq _ eraseBit 29 rfl true (by rw [hE, Bool.toNat_true]; omega)
  have e4 : (eraseWord k &&& 0xFFFF).toNat = k := by
    rw [UInt32.toNat_and, hE, show (0xFFFF : UInt32).toNat = 2 ^ 16 - 1 from rfl,
      Nat.and_two_pow_sub_one_eq_mod]
    omega
  have e1' : (eraseWord k &&& msgBit != 0) = true := by simpa using e1
  have hl : (ws ++ #[eraseWord k] ++ ws').toList = ws.toList ++ eraseWord k :: ws'.toList := by
    simp
  have hs : scan (ws.toList ++ eraseWord k :: ws'.toList) #[] none =
      ((ws.push (eraseWord k)) ++ ws', none) := by
    rw [scan_plain_append _ (by simpa using hw)]
    rw [scan]
    simp only [e1, e2, e3, Bool.false_eq_true, ite_false, ite_true]
    rw [scan_plain _ (by simpa using hw')]
    simp
  simp only [IdeilGui.Compose.decode, hl, hs, Option.map_none, Option.toArray_none,
    Array.append_empty]
  have hl' : (ws.push (eraseWord k) ++ ws').toList = ws.toList ++ eraseWord k :: ws'.toList := by
    simp
  rw [hl', events_plain_append _ (by simpa using hw), events]
  simp only [e1', ite_true, e4]
  rw [events_plain _ (by simpa using hw')]
  simp

-- The statements are not vacuous: a composition of two code points with its second selected in the
-- place of one code point, Return taken by the input method, an `e` replaced by `é` after one and
-- after two characters (evaluated), and a key word and character words that meet the hypotheses of
-- `decode_plain` and `decode_replace`.
#guard IdeilGui.Compose.decode (markMsg [0x304B, 0x306A] 1 1 1) ==
  #[.compose { text := "かな", start := 1, len := 1, replaces := 1 }]
#guard IdeilGui.Compose.decode #[keyWord 257 false false false false, takenWord] == #[]
#guard #[keyWord 257 false false false false, 0x40000061].all (· &&& msgBit == 0)
#guard IdeilGui.Compose.decode #[eraseWord 1, charWord 0xE9 false false false false] ==
  #[.replace 1, .key (.char 'é') {}]
#guard IdeilGui.Compose.decode #[charWord 0x61 false false false false, eraseWord 1,
    charWord 0xE9 false false false false] ==
  #[.key (.char 'a') {}, .replace 1, .key (.char 'é') {}]
#guard IdeilGui.Compose.decode #[charWord 0x61 false false false false,
    charWord 0x62 false false false false, eraseWord 1, charWord 0xE9 false false false false] ==
  #[.key (.char 'a') {}, .key (.char 'b') {}, .replace 1, .key (.char 'é') {}]

example : IdeilGui.Compose.decode (#[charWord 0x61 false false false false,
      charWord 0x62 false false false false] ++ #[eraseWord 1] ++
      #[charWord 0xE9 false false false false]) =
    IdeilGui.Keys.decodeEvents #[charWord 0x61 false false false false,
      charWord 0x62 false false false false] ++ #[Event.replace 1] ++
      IdeilGui.Keys.decodeEvents #[charWord 0xE9 false false false false] :=
  decode_replace _ _ (fun w h => by simp at h; rcases h with rfl | rfl <;> decide)
    (fun w h => by simp at h; subst h; decide) 1 (by decide)

end IdeilProofs.Gui.Compose
