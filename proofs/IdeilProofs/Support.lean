/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Lemmas the proofs share

The lemmas that several modules of theorems use. They are about these topics:

* the run of an `IO` action from a world;
* the split of a bind, a `pure`, a `tryCatch` and a map;
* the join of a relative path;
* two buffers that are equal by their lines, cursor and goal column (the remembered cut is equal for
  every two, a `Squash`);
* the bit arithmetic of the packed event words of the GUI.

The statements about `IO` definitions are made with the first two groups. The lemmas are checked
like every module here (the kernel replay, the axioms, the source scan). They are not about the code
of IDEiL, so the chapter "Proved Properties" does not list them. -/

namespace IdeilProofs.Support

/-! ## Buffers -/

/-- Two buffers with the same lines, cursor and goal column are equal: the cut each remembers
(`Ideil.Core.Buffer.hint`) is a `Squash`, equal for every two. -/
theorem buffer_ext (a b : Ideil.Core.Buffer) (h₁ : a.lines = b.lines) (h₂ : a.cursor = b.cursor)
    (h₃ : a.goalCol = b.goalCol) : a = b := by
  cases a; cases b
  simp only at h₁ h₂ h₃
  subst h₁ h₂ h₃
  congr
  exact Subsingleton.elim _ _

/-! ## Running `IO` from a world -/

/-- An `IO` action run from world `w`: what its statements are about. -/
def runIO {α : Type} (x : IO α) (w : Void IO.RealWorld) :
    EST.Out IO.Error IO.RealWorld α :=
  x w

/-- Running a bind runs the first action, then the second from its world. -/
theorem runIO_bind {α β : Type} (x : IO α) (f : α → IO β) (w : Void IO.RealWorld) :
    runIO (x >>= f) w = (match runIO x w with
      | .ok a s => runIO (f a) s
      | .error e s => .error e s) := by
  unfold runIO
  show EST.bind x f w = _
  simp only [EST.bind]
  generalize x w = r
  cases r <;> rfl

/-- `pure` returns its value and leaves the world. -/
theorem runIO_pure {α : Type} (a : α) (w : Void IO.RealWorld) :
    runIO (pure a : IO α) w = .ok a w := rfl

/-- Running `tryCatch` runs the handler only on an error. -/
theorem runIO_tryCatch {α : Type} (x : IO α) (h : IO.Error → IO α) (w : Void IO.RealWorld) :
    runIO (tryCatch x h) w = (match runIO x w with
      | .ok a s => .ok a s
      | .error e s => runIO (h e) s) := by
  unfold runIO
  show EST.tryCatch x h w = _
  simp only [EST.tryCatch]
  generalize x w = r
  cases r <;> rfl

/-- Running a map runs the action and maps its value. -/
theorem runIO_map {α β : Type} (f : α → β) (x : IO α) (w : Void IO.RealWorld) :
    runIO (f <$> x) w = (match runIO x w with
      | .ok a s => .ok (f a) s
      | .error e s => .error e s) := by
  unfold runIO
  show EST.bind x (fun a => EST.pure (f a)) w = _
  simp only [EST.bind, EST.pure]
  generalize x w = r
  cases r <;> rfl

/-! ## Strings

The library of Lean states what `String.Slice.drop` and `take` keep of the characters of a slice. It
does not state what `dropWhile` and `dropEndWhile` keep. This section gives those facts, for a
predicate given as a `Char → Bool`. -/

/-- Dropping the leading elements of a list that all satisfy `p` leaves nothing. -/
theorem dropWhile_eq_nil_of_all {p : Char → Bool} :
    ∀ l : List Char, (∀ c ∈ l, p c = true) → l.dropWhile p = []
  | [], _ => rfl
  | c :: l, h => by
    rw [List.dropWhile_cons_of_pos (h c (by simp))]
    exact dropWhile_eq_nil_of_all l fun d hd => h d (by simp [hd])

/-- A slice with its leading characters that satisfy `p` dropped holds the characters of the list
`dropWhile p` keeps. -/
theorem toList_copy_dropWhile (s : String.Slice) (p : Char → Bool) :
    (s.dropWhile p).copy.toList = s.copy.toList.dropWhile p := by
  have hs := (s.skipPrefixWhile p).splits
  have hd : s.dropWhile p = s.sliceFrom (s.skipPrefixWhile p) := rfl
  rw [hd, hs.eq_append, String.toList_append, List.dropWhile_append]
  have hall : ∀ c ∈ (s.sliceTo (s.skipPrefixWhile p)).copy.toList, p c = true := by
    intro c hc
    obtain ⟨pos', hlt, rfl⟩ := (hs.mem_toList_left_iff).mp hc
    exact String.Slice.apply_eq_true_of_lt_skipPrefixWhile_bool hlt
  rw [dropWhile_eq_nil_of_all _ hall]
  simp only [List.isEmpty_nil, ↓reduceIte]
  by_cases he : s.skipPrefixWhile p = s.endPos
  · simp [he]
  · have hn := (s.skipPrefixWhile p).splits_next_right he
    rw [hs.eq_right hn, String.toList_append, String.toList_singleton, List.singleton_append,
      List.dropWhile_cons_of_neg]
    simp [String.Slice.apply_skipPrefixWhile_bool_eq_false]

/-- A slice with its trailing characters that satisfy `p` dropped holds the characters of the
list with those dropped from its end. -/
theorem toList_copy_dropEndWhile (s : String.Slice) (p : Char → Bool) :
    (s.dropEndWhile p).copy.toList = (s.copy.toList.reverse.dropWhile p).reverse := by
  have hs := (s.skipSuffixWhile p).splits
  have hd : s.dropEndWhile p = s.sliceTo (s.skipSuffixWhile p) := rfl
  rw [hd, hs.eq_append, String.toList_append, List.reverse_append, List.dropWhile_append]
  have hall : ∀ c ∈ (s.sliceFrom (s.skipSuffixWhile p)).copy.toList.reverse, p c = true := by
    intro c hc
    rw [List.mem_reverse] at hc
    obtain ⟨pos', hle, hne, rfl⟩ := (hs.mem_toList_right_iff).mp hc
    exact String.Slice.apply_eq_true_of_skipSuffixWhile_le_bool hle
      ((String.Slice.Pos.lt_endPos_iff _).mpr hne)
  rw [dropWhile_eq_nil_of_all _ hall]
  simp only [List.isEmpty_nil, ↓reduceIte]
  by_cases he : s.skipSuffixWhile p = s.startPos
  · simp [he]
  · have hn := (s.skipSuffixWhile p).splits_prev_right he
    rw [hs.eq_left hn, String.toList_append, String.toList_singleton, List.reverse_append]
    simp [String.Slice.apply_skipSuffixWhile_bool_eq_false]

/-- A slice ends with the string `o` exactly when its characters end with `o`'s, as the list
`drop` says it. -/
theorem endsWith_string_eq (t : String.Slice) (o : String) :
    t.endsWith o = (decide (t.copy.toList.length ≥ o.toList.length) &&
      t.copy.toList.drop (t.copy.toList.length - o.toList.length) == o.toList) := by
  rw [Bool.eq_iff_iff, String.Slice.endsWith_string_iff, List.suffix_iff_eq_drop]
  simp only [Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq]
  constructor
  · intro h
    refine ⟨?_, h.symm⟩
    have := congrArg List.length h
    simp only [List.length_drop] at this
    omega
  · intro h; exact h.2.symm

/-- Drop `n` characters from the end of a slice `t`. The result does not end with a character that
satisfies `p` exactly when one of these is true:

* The list of the remaining characters is empty.
* The last character of that list does not satisfy `p`. -/
theorem not_endsWith_dropEnd (t : String.Slice) (n : Nat) (p : Char → Bool) :
    (!(t.dropEnd n).endsWith p) =
      (match (t.copy.toList.take (t.copy.toList.length - n)).getLast? with
        | some c => !p c
        | none => true) := by
  rw [String.Slice.endsWith_bool_eq_getLast?, String.Slice.toList_copy_dropEnd]
  cases (t.copy.toList.take (t.copy.toList.length - n)).getLast? <;> rfl

/-! ## Paths -/

/-- On a `/` platform, a path not starting with `/` is joined after a `/`. -/
theorem join_rel (base : System.FilePath) (rel : String)
    (hw : System.Platform.isWindows = false) (h : ¬ rel.startsWith "/") :
    (base / rel).toString = base.toString ++ "/" ++ rel := by
  have hn : (System.FilePath.mk rel).isAbsolute = false := by
    simp only [System.FilePath.isAbsolute, System.FilePath.pathSeparators, hw, Bool.false_eq_true,
      ite_false, Bool.false_and, Bool.or_false, Id.run]
    rw [String.front_eq, String.front?_eq]
    simp only [String.startsWith_string_iff] at h
    rcases hl : rel.toList with _ | ⟨c, t⟩
    · simp
    · have : c ≠ '/' := by
        intro hc; apply h; subst hc; rw [hl]; exact ⟨t, by simp⟩
      simp [this]
  show (System.FilePath.join base ⟨rel⟩).toString = _
  simp [System.FilePath.join, hn, System.FilePath.pathSeparator, hw]

/-! ## Bits -/

/-- Or of two numbers whose bits do not overlap (`x` below `2 ^ n`, `y` a multiple of it) is
their sum. -/
theorem or_eq_add {x y n : Nat} (hx : x < 2 ^ n) (hy : y % 2 ^ n = 0) :
    x ||| y = x + y := by
  obtain ⟨q, rfl⟩ : ∃ q, y = q <<< n := ⟨y / 2 ^ n, by
    rw [Nat.shiftLeft_eq]; have := Nat.div_add_mod y (2 ^ n); rw [hy] at this; rw [Nat.mul_comm]
    omega⟩
  rw [Nat.or_comm, ← Nat.shiftLeft_add_eq_or_of_lt hx, Nat.add_comm]

/-- Bit `i` of a number is set exactly when its `2 ^ i` digit is 1. -/
theorem and_pow_ne_zero (N i : Nat) : N &&& 2 ^ i ≠ 0 ↔ N / 2 ^ i % 2 = 1 := by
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
theorem bit_eq (H m : UInt32) (i : Nat) (hm : m.toNat = 2 ^ i) (v : Bool)
    (hv : H.toNat / 2 ^ i % 2 = v.toNat) : (H &&& m != 0) = v := by
  have : (H &&& m = 0) ↔ H.toNat &&& 2 ^ i = 0 := by
    rw [← hm, ← UInt32.toNat_and, ← UInt32.toNat_inj]; rfl
  rw [Bool.eq_iff_iff, bne_iff_ne, ne_eq, this, ← ne_eq, and_pow_ne_zero, hv]
  cases v <;> simp

/-- The modifier bits of a packed event word of the GUI (bit 24 for Ctrl or Cmd, 25 for Shift, 26
for Alt, 27 for Cmd) as a number. -/
theorem mods_toNat (s c a u : Bool) :
    ((if c || u then (1 : UInt32) <<< 24 else 0) ||| (if s then (1 : UInt32) <<< 25 else 0) |||
      (if a then (1 : UInt32) <<< 26 else 0) ||| (if u then (1 : UInt32) <<< 27 else 0)).toNat =
      2 ^ 24 * (c || u).toNat + 2 ^ 25 * s.toNat + 2 ^ 26 * a.toNat + 2 ^ 27 * u.toNat := by
  cases s <;> cases c <;> cases a <;> cases u <;> decide

/-- A packed key word of the GUI as a number: a code below `2 ^ 16`, then the modifier bits. -/
theorem key_toNat (code : Nat) (hc : code < 65536) (s c a u : Bool) :
    (code.toUInt32 ||| ((if c || u then (1 : UInt32) <<< 24 else 0) |||
      (if s then (1 : UInt32) <<< 25 else 0) ||| (if a then (1 : UInt32) <<< 26 else 0) |||
      (if u then (1 : UInt32) <<< 27 else 0))).toNat =
      code + 2 ^ 24 * (c || u).toNat + 2 ^ 25 * s.toNat + 2 ^ 26 * a.toNat + 2 ^ 27 * u.toNat := by
  have h1 := Bool.toNat_le (c || u)
  have h2 := Bool.toNat_le s
  have h3 := Bool.toNat_le a
  have h4 := Bool.toNat_le u
  rw [UInt32.toNat_or, mods_toNat, Nat.toUInt32, UInt32.toNat_ofNat',
    Nat.mod_eq_of_lt (by omega), or_eq_add (n := 24) (by omega) (by omega)]
  omega

/-- A packed character word of the GUI as a number: a code point below `2 ^ 21`, bit 30, then the
modifier bits. -/
theorem char_toNat (cp : Nat) (hc : cp < 2 ^ 21) (s c a u : Bool) :
    ((cp.toUInt32 ||| (1 : UInt32) <<< 30) ||| ((if c || u then (1 : UInt32) <<< 24 else 0) |||
      (if s then (1 : UInt32) <<< 25 else 0) ||| (if a then (1 : UInt32) <<< 26 else 0) |||
      (if u then (1 : UInt32) <<< 27 else 0))).toNat = cp + 2 ^ 30 +
      (2 ^ 24 * (c || u).toNat + 2 ^ 25 * s.toNat + 2 ^ 26 * a.toNat + 2 ^ 27 * u.toNat) := by
  have h1 := Bool.toNat_le (c || u)
  have h2 := Bool.toNat_le s
  have h3 := Bool.toNat_le a
  have h4 := Bool.toNat_le u
  rw [UInt32.toNat_or, UInt32.toNat_or, mods_toNat, Nat.toUInt32,
    UInt32.toNat_ofNat', Nat.mod_eq_of_lt (by omega), show ((1 : UInt32) <<< 30).toNat = 2 ^ 30
      from rfl, Nat.or_assoc, Nat.or_comm (2 ^ 30),
    or_eq_add (y := 2 ^ 30) (n := 30) (by omega) (by omega),
    or_eq_add (x := cp) (n := 21) (by omega) (by omega)]
  omega

end IdeilProofs.Support
