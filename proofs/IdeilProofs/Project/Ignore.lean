/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Ignore

/-!
# Glob matching of `.gitignore` names

These are properties of `Ideil.Project.Ignore.globName`, the `*` / `?` matcher of one name. The
tree scan runs it on each name against the patterns from the `.gitignore` of the repository. These
patterns are input from the author of the repository. The matcher gives the same answer as the
plain backtracking definition (`globNameRef` with sufficient fuel). Each step of the matcher makes
one state of `p.length + 1` cells, for each pattern `p`. Thus the matcher makes one such state for
each character of the name.

## Main statements

* `IdeilProofs.Project.Ignore.globName_eq_ref`: `globName` agrees with the backtracking definition.
* `IdeilProofs.Project.Ignore.globStep_length`: the state of each step has one cell for each
  pattern position.
-/

namespace IdeilProofs.Project.Ignore

open Ideil.Project.Ignore

/-- Glob matching as rules: `*` matches any run of characters, `?` any one character, every
other character itself. -/
private inductive Matches : List Char → List Char → Prop
  /-- The empty pattern matches the empty name. -/
  | nil : Matches [] []
  /-- A `*` matching nothing. -/
  | starNil {p s} : Matches p s → Matches ('*' :: p) s
  /-- A `*` matching one more character. -/
  | starCons {p s c} : Matches ('*' :: p) s → Matches ('*' :: p) (c :: s)
  /-- `?` or a character matching one character. -/
  | one {q c p s} : globOne q c = true → Matches p s → Matches (q :: p) (c :: s)

/-- A `*` never consumes a character by itself. -/
private theorem globOne_star (c : Char) : globOne '*' c = false := by simp [globOne]

/-- The empty pattern matches only the empty name. -/
private theorem matches_nil_iff (s : List Char) : Matches [] s ↔ s = [] := by
  constructor
  · intro h; cases h; rfl
  · rintro rfl; exact .nil

/-- A leading `*` matches nothing more, or one more character. -/
private theorem matches_star_iff (p s : List Char) :
    Matches ('*' :: p) s ↔ Matches p s ∨ ∃ c s', s = c :: s' ∧ Matches ('*' :: p) s' := by
  constructor
  · intro h
    cases h with
    | starNil h => exact Or.inl h
    | starCons h => exact Or.inr ⟨_, _, rfl, h⟩
    | one h _ => simp [globOne_star] at h
  · rintro (h | ⟨c, s', rfl, h⟩)
    · exact .starNil h
    · exact .starCons h

/-- A leading character other than `*` consumes one character. -/
private theorem matches_one_iff (q : Char) (hq : q ≠ '*') (p s : List Char) :
    Matches (q :: p) s ↔ ∃ c s', s = c :: s' ∧ globOne q c = true ∧ Matches p s' := by
  constructor
  · intro h
    cases h with
    | starNil h => exact absurd rfl hq
    | starCons h => exact absurd rfl hq
    | one hc h => exact ⟨_, _, rfl, hc, h⟩
  · rintro ⟨c, s', rfl, hc, h⟩
    exact .one hc h

/-- Concatenation of matches. -/
private theorem matches_append {p₁ s₁ : List Char} (h₁ : Matches p₁ s₁) {p₂ s₂ : List Char}
    (h₂ : Matches p₂ s₂) : Matches (p₁ ++ p₂) (s₁ ++ s₂) := by
  induction h₁ with
  | nil => simpa using h₂
  | starNil _ ih => exact .starNil ih
  | starCons _ ih => exact .starCons ih
  | one hc _ ih => exact .one hc ih

/-- A match of a concatenated pattern splits. -/
private theorem matches_split (p₁ : List Char) : ∀ {p₂ s : List Char}, Matches (p₁ ++ p₂) s →
    ∃ s₁ s₂, s = s₁ ++ s₂ ∧ Matches p₁ s₁ ∧ Matches p₂ s₂ := by
  induction p₁ with
  | nil => intro p₂ s h; exact ⟨[], s, rfl, .nil, h⟩
  | cons x p₁ ih =>
    intro p₂ s h
    by_cases hx : x = '*'
    · subst hx
      -- induction on s for the star
      induction s with
      | nil =>
        rw [List.cons_append, matches_star_iff] at h
        rcases h with h | ⟨c, s', hs, -⟩
        · obtain ⟨s₁, s₂, hs, h₁, h₂⟩ := ih h
          exact ⟨s₁, s₂, hs, .starNil h₁, h₂⟩
        · simp at hs
      | cons c s ihs =>
        rw [List.cons_append, matches_star_iff] at h
        rcases h with h | ⟨c', s', hs, h⟩
        · obtain ⟨s₁, s₂, hs, h₁, h₂⟩ := ih h
          exact ⟨s₁, s₂, hs, .starNil h₁, h₂⟩
        · simp only [List.cons.injEq] at hs
          obtain ⟨rfl, rfl⟩ := hs
          rw [← List.cons_append] at h
          obtain ⟨s₁, s₂, rfl, h₁, h₂⟩ := ihs h
          exact ⟨_ :: s₁, s₂, rfl, .starCons h₁, h₂⟩
    · rw [List.cons_append, matches_one_iff x hx] at h
      obtain ⟨c, s', rfl, hc, h⟩ := h
      obtain ⟨s₁, s₂, rfl, h₁, h₂⟩ := ih h
      exact ⟨c :: s₁, s₂, rfl, .one hc h₁, h₂⟩

/-- A concatenated pattern matches exactly the concatenated matches. -/
private theorem matches_append_iff (p₁ p₂ s : List Char) :
    Matches (p₁ ++ p₂) s ↔ ∃ s₁ s₂, s = s₁ ++ s₂ ∧ Matches p₁ s₁ ∧ Matches p₂ s₂ := by
  constructor
  · exact matches_split p₁
  · rintro ⟨s₁, s₂, rfl, h₁, h₂⟩; exact matches_append h₁ h₂

/-- `*` alone matches every name. -/
private theorem matches_starOnly (s : List Char) : Matches ['*'] s := by
  induction s with
  | nil => exact .starNil .nil
  | cons c s ih => exact .starCons ih

/-- A single character other than `*` matches exactly one character. -/
private theorem matches_single (x : Char) (hx : x ≠ '*') (s : List Char) :
    Matches [x] s ↔ ∃ c, s = [c] ∧ globOne x c = true := by
  rw [matches_one_iff x hx]
  constructor
  · rintro ⟨c, s', rfl, hc, h⟩
    rw [matches_nil_iff] at h; subst h; exact ⟨c, rfl, hc⟩
  · rintro ⟨c, rfl, hc⟩; exact ⟨c, [], rfl, hc, .nil⟩

/-- A trailing `*` after one more character of the name. -/
private theorem matches_snoc_star (q u : List Char) (c : Char) :
    Matches (q ++ ['*']) (u ++ [c]) ↔ Matches (q ++ ['*']) u ∨ Matches q (u ++ [c]) := by
  simp only [matches_append_iff]
  constructor
  · rintro ⟨s₁, s₂, hs, h₁, -⟩
    rcases List.eq_nil_or_concat s₂ with rfl | ⟨s₂', d, rfl⟩
    · simp at hs; subst hs; exact Or.inr h₁
    · rw [List.concat_eq_append, ← List.append_assoc] at hs
      have := List.append_inj' hs rfl
      obtain ⟨rfl, -⟩ := this
      exact Or.inl ⟨s₁, s₂', rfl, h₁, matches_starOnly _⟩
  · rintro (⟨s₁, s₂, rfl, h₁, -⟩ | h)
    · exact ⟨s₁, s₂ ++ [c], by simp, h₁, matches_starOnly _⟩
    · exact ⟨u ++ [c], [], by simp, h, matches_starOnly _⟩

/-- A trailing character other than `*` after one more character of the name. -/
private theorem matches_snoc_one (q u : List Char) (x c : Char) (hx : x ≠ '*') :
    Matches (q ++ [x]) (u ++ [c]) ↔ Matches q u ∧ globOne x c = true := by
  simp only [matches_append_iff, matches_single x hx]
  constructor
  · rintro ⟨s₁, s₂, hs, h₁, d, rfl, hd⟩
    have := List.append_inj' hs rfl
    simp only [List.cons.injEq, and_true] at this
    obtain ⟨rfl, rfl⟩ := this
    exact ⟨h₁, hd⟩
  · rintro ⟨h, hc⟩; exact ⟨u, [c], rfl, h, c, rfl, hc⟩

/-- The empty pattern never matches a nonempty name. -/
private theorem matches_nil_snoc (u : List Char) (c : Char) : ¬ Matches [] (u ++ [c]) := by
  rw [matches_nil_iff]; simp

/-- A trailing `*` matches the empty name as the rest does. -/
private theorem matches_snoc_star_nil (q : List Char) : Matches (q ++ ['*']) [] ↔ Matches q [] := by
  simp only [matches_append_iff]
  constructor
  · rintro ⟨s₁, s₂, hs, h₁, -⟩
    simp only [List.nil_eq, List.append_eq_nil_iff] at hs
    obtain ⟨rfl, rfl⟩ := hs; exact h₁
  · intro h; exact ⟨[], [], rfl, h, matches_starOnly _⟩

open Classical

/-- What position `pre.length` of a state means. -/
private noncomputable def posM (pre ps u : List Char) : Bool :=
  match ps with
  | '*' :: _ => decide (Matches (pre ++ ['*']) u)
  | _ => decide (Matches pre u)

/-- The state from position `pre.length` on. -/
private noncomputable def stateFrom (pre : List Char) : List Char → List Char → List Bool
  | [], u => [posM pre [] u]
  | q :: ps, u => posM pre (q :: ps) u :: stateFrom (pre ++ [q]) ps u

/-- The property that position `pre.length` is reached by consuming the character with the previous
position. -/
private def AdvP (pre u : List Char) (c : Char) : Prop :=
  ∃ pre' x, pre = pre' ++ [x] ∧ Matches pre' u ∧ globOne x c = true

/-- The property that position `pre.length` is reached by skipping a `*` before it. -/
private def StarP (pre u : List Char) (c : Char) : Prop :=
  ∃ pre', pre = pre' ++ ['*'] ∧ Matches pre (u ++ [c])

/-- A pattern matches one more character by consuming it, or by a trailing `*`. -/
private theorem key (pre u : List Char) (c : Char) :
    Matches pre (u ++ [c]) ↔ AdvP pre u c ∨ StarP pre u c := by
  rcases List.eq_nil_or_concat pre with rfl | ⟨pre', x, rfl⟩
  · simp only [matches_nil_snoc u c, false_iff, not_or]
    refine ⟨?_, ?_⟩
    · rintro ⟨pre', x, h, -⟩; simp at h
    · rintro ⟨pre', h, -⟩; simp at h
  · rw [List.concat_eq_append]
    by_cases hx : x = '*'
    · subst hx
      constructor
      · intro h; exact Or.inr ⟨pre', rfl, h⟩
      · rintro (⟨pre'', y, h, -, hy⟩ | ⟨-, -, h⟩)
        · have := List.append_inj' h rfl
          simp only [List.cons.injEq, and_true] at this
          rw [← this.2] at hy; simp [globOne_star] at hy
        · exact h
    · rw [matches_snoc_one _ _ _ _ hx]
      constructor
      · rintro ⟨h, hc⟩; exact Or.inl ⟨pre', x, rfl, h, hc⟩
      · rintro (⟨pre'', y, h, hm, hy⟩ | ⟨pre'', h, -⟩)
        · have := List.append_inj' h rfl
          simp only [List.cons.injEq, and_true] at this
          obtain ⟨rfl, rfl⟩ := this
          exact ⟨hm, hy⟩
        · have := List.append_inj' h rfl
          simp only [List.cons.injEq, and_true] at this
          exact absurd this.2 hx

/-- One step of the matcher turns the state for a name into the state for one more character. -/
private theorem step (u : List Char) (c : Char) (ps : List Char) :
    ∀ (pre : List Char) (adv star : Bool), (adv = true ↔ AdvP pre u c) →
      (star = true ↔ StarP pre u c) →
      globStep ps (stateFrom pre ps u) c adv star = stateFrom pre ps (u ++ [c]) := by
  induction ps with
  | nil =>
    intro pre adv star ha hs
    simp only [stateFrom, globStep, posM]
    congr 1
    apply Bool.eq_iff_iff.2
    rw [Bool.or_eq_true, ha, hs, decide_eq_true_iff, key]
  | cons q ps ih =>
    intro pre adv star ha hs
    have hv : (adv || (posM pre (q :: ps) u && q == '*') || star) =
        posM pre (q :: ps) (u ++ [c]) := by
      apply Bool.eq_iff_iff.2
      by_cases hq : q = '*'
      · subst hq
        simp only [posM, Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_iff, beq_self_eq_true,
          and_true, ha, hs]
        rw [matches_snoc_star, key]
        constructor
        · rintro ((h | h) | h)
          · exact Or.inr (Or.inl h)
          · exact Or.inl h
          · exact Or.inr (Or.inr h)
        · rintro (h | h | h)
          · exact Or.inl (Or.inr h)
          · exact Or.inl (Or.inl h)
          · exact Or.inr h
      · have : (q == '*') = false := by simpa using hq
        have hp : ∀ v, posM pre (q :: ps) v = decide (Matches pre v) := by
          intro v; simp only [posM]; split
          · rename_i h; simp at h; exact absurd h.1 hq
          · rfl
        simp only [this, Bool.and_false, Bool.or_false, hp, Bool.or_eq_true, ha, hs,
          decide_eq_true_iff, key]
    simp only [stateFrom, globStep]
    rw [hv]
    congr 1
    apply ih
    · -- new adv
      constructor
      · intro h
        simp only [Bool.and_eq_true] at h
        obtain ⟨h1, h2⟩ := h
        by_cases hq : q = '*'
        · subst hq; simp [globOne_star] at h2
        · have : posM pre (q :: ps) u = decide (Matches pre u) := by
            simp only [posM]; split
            · rename_i h; simp at h; exact absurd h.1 hq
            · rfl
          rw [this, decide_eq_true_iff] at h1
          exact ⟨pre, q, rfl, h1, h2⟩
      · rintro ⟨pre', x, h, hm, hx⟩
        have := List.append_inj' h rfl
        simp only [List.cons.injEq, and_true] at this
        obtain ⟨rfl, rfl⟩ := this
        have hq : q ≠ '*' := by intro e; subst e; simp [globOne_star] at hx
        simp only [Bool.and_eq_true, hx, and_true, posM]
        split
        · rename_i h; simp at h; exact absurd h.1 hq
        · simpa using hm
    · -- new star
      constructor
      · intro h
        simp only [Bool.and_eq_true, beq_iff_eq] at h
        obtain ⟨h1, rfl⟩ := h
        simp only [posM, decide_eq_true_iff] at h1
        exact ⟨pre, rfl, h1⟩
      · rintro ⟨pre', h, hm⟩
        have := List.append_inj' h rfl
        simp only [List.cons.injEq, and_true] at this
        obtain ⟨rfl, rfl⟩ := this
        simpa [posM] using hm

/-- The start state is the state for the empty name. -/
private theorem start (ps pre : List Char) :
    globStart ps (decide (Matches pre [])) = stateFrom pre ps [] := by
  induction ps generalizing pre with
  | nil => simp [globStart, stateFrom, posM]
  | cons q ps ih =>
    simp only [globStart, stateFrom]
    congr 1
    · simp only [posM]; split
      · rw [matches_snoc_star_nil]
      · rfl
    · rw [← ih]
      congr 1
      apply Bool.eq_iff_iff.2
      simp only [Bool.and_eq_true, decide_eq_true_iff, beq_iff_eq]
      by_cases hq : q = '*'
      · subst hq; rw [matches_snoc_star_nil]; simp
      · simp only [hq, and_false, false_iff]
        intro h
        obtain ⟨s₁, s₂, hs, -, h₂⟩ := (matches_append_iff _ _ _).1 h
        simp only [List.nil_eq, List.append_eq_nil_iff] at hs
        obtain ⟨-, rfl⟩ := hs
        rw [matches_single q hq] at h₂
        obtain ⟨c, hc, -⟩ := h₂
        simp at hc

/-- Running the matcher over more characters extends the name. -/
private theorem run_from (p s : List Char) : ∀ u,
    s.foldl (fun ss c => globStep p ss c false false) (stateFrom [] p u) =
      stateFrom [] p (u ++ s) := by
  induction s with
  | nil => intro u; simp
  | cons c s ih =>
    intro u
    rw [List.foldl_cons]
    have : globStep p (stateFrom [] p u) c false false = stateFrom [] p (u ++ [c]) := by
      apply step
      · simp only [Bool.false_eq_true, false_iff]
        rintro ⟨pre', x, h, -⟩; simp at h
      · simp only [Bool.false_eq_true, false_iff]
        rintro ⟨pre', h, -⟩; simp at h
    rw [this, ih]
    simp

/-- The matcher's final state is the state for the whole name. -/
private theorem run (p s : List Char) :
    s.foldl (fun ss c => globStep p ss c false false) (globStart p true) = stateFrom [] p s := by
  have : decide (Matches [] []) = true := by simp [Matches.nil]
  rw [← this, start, run_from]
  simp

/-- The last position of a state says whether the whole pattern matches. -/
private theorem last (ps : List Char) : ∀ pre u d,
    (stateFrom pre ps u).getLastD d = decide (Matches (pre ++ ps) u) := by
  induction ps with
  | nil => intro pre u d; simp [stateFrom, posM]
  | cons q ps ih =>
    intro pre u d
    simp only [stateFrom]
    rw [List.getLastD_cons, ih]
    simp

/-- A pattern without `*` is compared place by place. -/
private theorem fixed (p s : List Char) (hp : '*' ∉ p) : globFixed p s = decide (Matches p s) := by
  induction p generalizing s with
  | nil =>
    cases s <;> simp [globFixed, matches_nil_iff]
  | cons q p ih =>
    have hq : q ≠ '*' := fun e => hp (e ▸ List.mem_cons_self)
    have hp' : '*' ∉ p := fun h => hp (List.mem_cons_of_mem _ h)
    cases s with
    | nil =>
      simp only [globFixed]
      symm; simp only [decide_eq_false_iff_not]
      rw [matches_one_iff q hq]; simp
    | cons c s =>
      simp only [globFixed, ih s hp']
      apply Bool.eq_iff_iff.2
      simp only [Bool.and_eq_true, decide_eq_true_iff]
      rw [matches_one_iff q hq]
      constructor
      · rintro ⟨h1, h2⟩; exact ⟨c, s, rfl, h1, h2⟩
      · rintro ⟨c', s', h, h1, h2⟩
        simp only [List.cons.injEq] at h
        obtain ⟨rfl, rfl⟩ := h
        exact ⟨h1, h2⟩

/-- A name whose last character the pattern refuses does not match. -/
private theorem lastOk (p s : List Char) (h : globLastOk p s = false) : ¬ Matches p s := by
  unfold globLastOk at h
  split at h
  · rename_i q hq
    simp only [Bool.or_eq_false_iff, beq_eq_false_iff_ne, ne_eq] at h
    obtain ⟨⟨hs, hqm⟩, hl⟩ := h
    rw [List.getLast?_eq_some_iff] at hq
    obtain ⟨p', rfl⟩ := hq
    intro hm
    obtain ⟨s₁, s₂, rfl, -, h₂⟩ := (matches_append_iff _ _ _).1 hm
    rw [matches_single q hs] at h₂
    obtain ⟨c, rfl, hc⟩ := h₂
    simp only [globOne, Bool.or_eq_true, beq_iff_eq, Bool.and_eq_true, bne_iff_ne, ne_eq] at hc
    rcases hc with hc | ⟨-, rfl⟩
    · exact hqm hc
    · simp at hl
  · simp at h

/-- `globName` decides `Matches`. -/
private theorem globName_iff (p s : List Char) : globName p s = decide (Matches p s) := by
  unfold globName
  split
  · rename_i h
    rw [fixed]
    simpa using h
  · split
    · rename_i h
      simp only [Bool.not_eq_true'] at h
      exact (decide_eq_false (lastOk p s h)).symm
    · rw [run, last]; simp

/-- The backtracking definition decides `Matches` with enough fuel. -/
private theorem ref_iff (n : Nat) : ∀ p s, p.length + s.length < n →
    globNameRef n p s = decide (Matches p s) := by
  induction n with
  | zero => intro p s h; omega
  | succ n ih =>
    intro p s hn
    rw [globNameRef.eq_def]
    split
    next => omega
    next => simp [Matches.nil]
    next s _ _ _ m p' heq =>
      obtain rfl : m = n := by omega
      simp only [List.length_cons] at hn
      rw [ih p' s (by omega)]
      apply Bool.eq_iff_iff.2
      rw [Bool.or_eq_true, decide_eq_true_iff, decide_eq_true_iff, matches_star_iff]
      apply or_congr Iff.rfl
      split
      · rename_i c s''
        simp only [List.length_cons] at hn
        rw [ih _ _ (by simp; omega), decide_eq_true_iff]
        constructor
        · intro h; exact ⟨c, s'', rfl, h⟩
        · rintro ⟨c', s₀, h, hm⟩
          simp only [List.cons.injEq] at h; obtain ⟨rfl, rfl⟩ := h; exact hm
      · simp
    next _ _ _ m p' c s' heq =>
      obtain rfl : m = n := by omega
      simp only [List.length_cons] at hn
      rw [ih p' s' (by omega)]
      apply Bool.eq_iff_iff.2
      simp only [decide_eq_true_iff]
      rw [matches_one_iff '?' (by decide)]
      constructor
      · intro h; exact ⟨c, s', rfl, by simp [globOne], h⟩
      · rintro ⟨c', s₀, h, -, hm⟩
        simp only [List.cons.injEq] at h; obtain ⟨rfl, rfl⟩ := h; exact hm
    next _ _ _ m q p' d s' h1 h2 heq =>
      obtain rfl : m = n := by omega
      simp only [List.length_cons] at hn
      rw [ih p' s' (by omega)]
      apply Bool.eq_iff_iff.2
      simp only [Bool.and_eq_true, decide_eq_true_iff]
      rw [matches_one_iff q h1]
      constructor
      · rintro ⟨hd, hm⟩
        simp only [beq_iff_eq] at hd
        subst hd
        exact ⟨q, s', rfl, by simp only [globOne]; simp; exact Or.inr h1, hm⟩
      · rintro ⟨c', s₀, h, hc, hm⟩
        simp only [List.cons.injEq] at h; obtain ⟨rfl, rfl⟩ := h
        simp only [globOne, Bool.or_eq_true, beq_iff_eq, Bool.and_eq_true, bne_iff_ne,
          ne_eq] at hc
        rcases hc with hc | ⟨-, hc⟩
        · exact absurd hc h2
        · simp [hc, hm]
    next p s _ _ _ m heq h1 h2 h3 h4 =>
      symm
      simp only [decide_eq_false_iff_not]
      intro hm
      cases hm with
      | nil => exact h2 rfl rfl
      | starNil _ => exact h1 _ rfl
      | starCons _ => exact h1 _ rfl
      | one hc _ => exact h4 _ _ _ _ rfl rfl

/-- For each pattern and name, the linear matcher agrees with the backtracking definition. This is
`globNameRef` with fuel `p.length + s.length + 1`, which each of its calls makes shorter. -/
theorem globName_eq_ref (p s : List Char) :
    globName p s = globNameRef (p.length + s.length + 1) p s := by
  rw [globName_iff, ref_iff _ _ _ (by omega)]

/-- The state before the first character has one cell for each pattern position
(`p.length + 1`). -/
theorem globStart_length (p : List Char) (v : Bool) : (globStart p v).length = p.length + 1 := by
  induction p generalizing v with
  | nil => rfl
  | cons q p ih => simp [globStart, ih]

/-- A step keeps one cell for each pattern position. From a state of `p.length + 1` cells, it
makes a state of `p.length + 1` cells. Thus the match of a name of `n` characters makes `n` such
states. -/
theorem globStep_length (p : List Char) (ss : List Bool) (c : Char) (adv star : Bool)
    (h : ss.length = p.length + 1) : (globStep p ss c adv star).length = p.length + 1 := by
  induction p generalizing ss adv star with
  | nil =>
    rcases ss with _ | ⟨s, ss⟩
    · simp at h
    · rfl
  | cons q p ih =>
    rcases ss with _ | ⟨s, ss⟩
    · simp at h
    · simp only [List.length_cons, Nat.add_right_cancel_iff] at h
      simp [globStep, ih ss _ _ h]

-- The theorem is not vacuous: patterns with and without stars agree with the reference on names
-- that match and names that do not (evaluated).
#guard globName "*.olean".toList "A.olean".toList && !globName "*.olean".toList "A.lean".toList
#guard globName "a*b?c".toList "axxbyc".toList == globNameRef 13 "a*b?c".toList "axxbyc".toList

end IdeilProofs.Project.Ignore
