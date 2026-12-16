/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App.Files

/-!
# The quit rule

These are properties of the pure decision of a quit (`Ideil.UI.QuitRule`) and of the state
functions that use it: the record of what a quit dialog named (`State.quitNamedNow`,
`State.uncopiedQuit`), the dialog of the quit question (`State.quitDialog`, `State.quitCommand`)
and the entries of a quit's check (`composingEntries`). The shell's check of every quit but a
signal's (`quitChecked`) asks `mustName` for the entries whose item the record does not name and
whose copy is not current; when there is none, it removes the copies of `removes` and keeps the
copies of `keeps`.

The theorems are about these functions, on any entries, any record and any state. They do not
cover the shell's input and output, which are tested (`LeanTests/QuitRule.lean`,
`LeanTests/UnsavedWork.lean`, the terminal and GUI quit tests), not proved: that the entries cover
every unsaved item and say truly what each copy holds after the writes of the quit (`quitEntries`,
`copyTrouble`); that the record is that of a dialog that the user answered; that two different
items get different labels (`labels`); that the shell removes
and keeps the copies these functions name; that a quit on a signal, which does not pass
`quitChecked`, writes the copies at once; and that the view draws the dialog's body.

## Main statements

* `IdeilProofs.UI.QuitRule.named_or_kept`: when `mustName` gives no entry, each entry's item is
  named by the record and among the copies removed, or its copy is current and its item among the
  copies kept.
* `IdeilProofs.UI.QuitRule.mem_removes`, `mem_keeps`, `not_mem_keeps_of_mem_removes`: the quit
  removes the copies of exactly the items that the record names, keeps the copies of exactly the
  others, and never both.
* `IdeilProofs.UI.QuitRule.mem_mustName`: the items that must be named are exactly those that the
  record does not name and whose copy is not current.
* `IdeilProofs.UI.QuitRule.has_ofItems`, `has_union`: the record of a list names exactly the items
  of the list; a record with more items names what it named before and those items.
* `IdeilProofs.UI.QuitRule.listed_perm`, `listed_input_first`: the order of a dialog's list is a
  permutation of the entries, with no tab before the Scratchpad's input.
* `IdeilProofs.UI.QuitRule.quitNamedNow_has`: the record of the quit question names an item exactly
  when it is the item of a row of `State.quitItems`.
* `IdeilProofs.UI.QuitRule.quitDialog_of_tab`, `quitDialog_inputOnly`,
  `quitCommand_record_dialog`: the quit question's dialog offers Save All when a row is a tab and
  lists the names of exactly its rows, is the input's `[Quit] [Cancel]` only when every row is the
  input, and the quit command makes the record and the dialog from the same rows.
* `IdeilProofs.UI.QuitRule.uncopiedQuit_has`: the dialog of the items without a copy adds exactly
  those items to the record.
* `IdeilProofs.UI.QuitRule.rowsApart_spec`, `fitRows_apart`: two equal rows that `fitRows` gives a
  dialog's list are rows of equal lines.
* `IdeilProofs.UI.QuitRule.composingEntries_mustName`, `composingEntries_current`: a tab with text
  that the input method composes and that is not in the tab yet is given by `mustName` when the
  record does not name it, and each entry of the check whose copy is current is one of the entries
  given.
-/

namespace IdeilProofs.UI.QuitRule

open Ideil.UI Ideil.UI.QuitRule

/-! ## The equality of items and copies

The derived `==` of `Item` and of `Copy` is the equality of the values. -/

/-- The derived `==` of two tabs compares their paths. -/
private theorem beq_tab_tab (p q : String) : (Item.tab p == Item.tab q) = (p == q) := rfl

/-- A tab is not the Scratchpad's input. -/
private theorem beq_tab_input (p : String) : (Item.tab p == Item.input) = false := rfl

/-- The Scratchpad's input is not a tab. -/
private theorem beq_input_tab (p : String) : (Item.input == Item.tab p) = false := rfl

/-- The derived `==` of `Item` is the equality of items. -/
instance : LawfulBEq Item where
  eq_of_beq {a b} h := by
    cases a <;> cases b
    · rw [beq_tab_tab] at h; rw [eq_of_beq h]
    · rw [beq_tab_input] at h; cases h
    · rw [beq_input_tab] at h; cases h
    · rfl
  rfl {a} := by
    cases a
    · rw [beq_tab_tab]; exact beq_self_eq_true _
    · rfl

/-- The derived `==` of two copies decides their equality. -/
private theorem copy_beq (a b : Copy) : (a == b) = decide (a = b) := by
  cases a <;> cases b <;> rfl

/-- The derived `==` of `Copy` is the equality of copies. -/
instance : LawfulBEq Copy where
  eq_of_beq {a b} h := by rw [copy_beq] at h; exact of_decide_eq_true h
  rfl {a} := by rw [copy_beq]; exact decide_eq_true rfl

/-! ## The record -/

/-- The record of the items `is` (`Named.ofItems`, from which each dialog makes its record) names
the item `i` if and only if `i` is one of `is`. -/
theorem has_ofItems (is : Array Item) (i : Item) : (Named.ofItems is).has i = true ↔ i ∈ is := by
  cases i with
  | tab p =>
    simp only [Named.ofItems, Named.has]
    rw [Array.contains_iff_mem, Array.mem_filterMap]
    constructor
    · rintro ⟨a, ha, hf⟩
      cases a with
      | tab q => simp only [Option.some.injEq] at hf; subst hf; exact ha
      | input => simp at hf
    · intro h
      exact ⟨_, h, rfl⟩
  | input =>
    simp only [Named.ofItems, Named.has]
    exact Array.contains_iff_mem

/-- The record `n` with the items of the entries `es` added (`Named.union`) names the item `i` if
and only if `n` names it or it is the item of an entry of `es`. -/
theorem has_union (n : Named) (es : Array Entry) (i : Item) :
    (n.union es).has i = true ↔ n.has i = true ∨ ∃ e ∈ es, e.item = i := by
  unfold Named.union
  rw [← Array.foldl_toList]
  simp only [← Array.mem_toList_iff]
  generalize es.toList = l
  induction l generalizing n with
  | nil => simp
  | cons e l ih =>
    rw [List.foldl_cons, ih]
    rcases e with ⟨item, name, copy, why⟩
    cases item with
    | tab p =>
      cases i with
      | tab q =>
        simp only [Named.has, List.mem_cons, exists_eq_or_imp, Item.tab.injEq]
        split
        · rename_i hp
          rw [Array.contains_iff_mem] at hp
          constructor
          · rintro (h | h)
            · exact Or.inl h
            · exact Or.inr (Or.inr h)
          · rintro (h | rfl | h)
            · exact Or.inl h
            · exact Or.inl (Array.contains_iff_mem.2 hp)
            · exact Or.inr h
        · simp only [Array.contains_iff_mem, Array.mem_push]
          constructor
          · rintro ((h | rfl) | h)
            · exact Or.inl h
            · exact Or.inr (Or.inl rfl)
            · exact Or.inr (Or.inr h)
          · rintro (h | rfl | h)
            · exact Or.inl (Or.inl h)
            · exact Or.inl (Or.inr rfl)
            · exact Or.inr h
      | input =>
        simp only [Named.has, List.mem_cons, exists_eq_or_imp, reduceCtorEq, false_or]
        split <;> simp
    | input =>
      cases i with
      | tab q => simp [Named.has]
      | input => simp [Named.has]

/-! ## The decision -/

/-- An entry `e` must be named by the quit (`mustName`) if and only if it is one of the entries
`es`, the record `named` does not name its item, and its copy is not current. -/
theorem mem_mustName (named : Named) (es : Array Entry) (e : Entry) :
    e ∈ mustName named es ↔ e ∈ es ∧ named.has e.item = false ∧ e.copy ≠ .current := by
  unfold mustName
  rw [Array.mem_filter]
  simp [bne_iff_ne]

/-- The quit removes the copy of the item `i` (`removes`) if and only if the record `named` names
`i` and `i` is the item of one of the entries `es`. No copy of an item that the record does not
name is removed. -/
theorem mem_removes (named : Named) (es : Array Entry) (i : Item) :
    i ∈ removes named es ↔ named.has i = true ∧ ∃ e ∈ es, e.item = i := by
  unfold removes
  rw [Array.mem_map]
  constructor
  · rintro ⟨e, he, rfl⟩
    rw [Array.mem_filter] at he
    exact ⟨he.2, e, he.1, rfl⟩
  · rintro ⟨hi, e, he, rfl⟩
    exact ⟨e, Array.mem_filter.2 ⟨he, hi⟩, rfl⟩

/-- The quit keeps the copy of the item `i` (`keeps`) if and only if the record `named` does not
name `i` and `i` is the item of one of the entries `es`. -/
theorem mem_keeps (named : Named) (es : Array Entry) (i : Item) :
    i ∈ keeps named es ↔ named.has i = false ∧ ∃ e ∈ es, e.item = i := by
  unfold keeps
  rw [Array.mem_map]
  constructor
  · rintro ⟨e, he, rfl⟩
    rw [Array.mem_filter] at he
    exact ⟨by simpa using he.2, e, he.1, rfl⟩
  · rintro ⟨hi, e, he, rfl⟩
    exact ⟨e, Array.mem_filter.2 ⟨he, by simpa using hi⟩, rfl⟩

/-- With one record `named`, an item whose copy the quit removes for the entries `es` is not an
item whose copy it keeps for the entries `es'`, whatever the two lists of entries are (the shell
reads the entries twice). -/
theorem not_mem_keeps_of_mem_removes (named : Named) (es es' : Array Entry) (i : Item)
    (h : i ∈ removes named es) : i ∉ keeps named es' := by
  intro hk
  rw [mem_removes] at h
  rw [mem_keeps, h.1] at hk
  exact Bool.noConfusion hk.1

/-- When `mustName named es` is empty, each entry `e` of `es` has its item named by the record
`named` and among the items whose copies the quit removes (`removes`), or its copy is `current` and
its item among those whose copies the quit keeps (`keeps`). It speaks of the entries it is given:
that they cover every unsaved item and that a copy said to be current is current on the disk is the
shell's (`quitEntries`, `copyTrouble`), tested, not proved. -/
theorem named_or_kept (named : Named) (es : Array Entry) (h : mustName named es = #[]) (e : Entry)
    (he : e ∈ es) :
    (named.has e.item = true ∧ e.item ∈ removes named es) ∨
      (e.copy = .current ∧ e.item ∈ keeps named es) := by
  have hnot : e ∉ mustName named es := by rw [h]; exact Array.not_mem_empty e
  rw [mem_mustName] at hnot
  cases hh : named.has e.item
  · refine Or.inr ⟨?_, (mem_keeps named es e.item).2 ⟨hh, e, he, rfl⟩⟩
    exact Classical.byContradiction fun hc => hnot ⟨he, hh, hc⟩
  · exact Or.inl ⟨rfl, (mem_removes named es e.item).2 ⟨hh, e, he, rfl⟩⟩

/-! ## The list of a dialog -/

/-- A dialog lists the entries `es` in the order `listed es`: the same entries, each as many
times as in `es` (a permutation of them). -/
theorem listed_perm (es : Array Entry) : (listed es).toList.Perm es.toList := by
  unfold listed
  rw [Array.toList_append, Array.toList_filter, Array.toList_filter]
  exact List.filter_append_perm _ _

/-- An entry is listed (`listed es`) if and only if it is one of `es`. -/
private theorem mem_listed (es : Array Entry) (e : Entry) : e ∈ listed es ↔ e ∈ es := by
  rw [← Array.mem_toList_iff, ← Array.mem_toList_iff]
  exact (listed_perm es).mem_iff

/-- In `xs ++ ys`, when every element of `xs` satisfies `P` and no element of `ys` does, an
element at place `j` that satisfies `P` comes after only elements that satisfy it. -/
private theorem append_first {α : Type} (xs ys : Array α) (P : α → Prop)
    (hx : ∀ x ∈ xs, P x) (hy : ∀ y ∈ ys, ¬ P y) (i j : Nat) (hi : i < (xs ++ ys).size)
    (hj : j < (xs ++ ys).size) (hij : i < j) (hP : P (xs ++ ys)[j]) : P (xs ++ ys)[i] := by
  rw [Array.getElem_append] at hP ⊢
  split at hP
  · split
    · exact hx _ (Array.getElem_mem _)
    · omega
  · exact absurd hP (hy _ (Array.getElem_mem _))

/-- In the order `listed es`, no entry of a tab comes before an entry of the Scratchpad's input:
when the entry at place `j` is the input's, so is the entry at each earlier place `i`. -/
theorem listed_input_first (es : Array Entry) (i j : Nat) (hi : i < (listed es).size)
    (hj : j < (listed es).size) (hij : i < j) (hin : (listed es)[j].item = .input) :
    (listed es)[i].item = .input := by
  have hA : ∀ x ∈ es.filter (·.item == .input), x.item = .input := fun x hx => by
    simpa using (Array.mem_filter.1 hx).2
  have hB : ∀ x ∈ es.filter (·.item != .input), ¬ x.item = .input := fun x hx => by
    simpa using (Array.mem_filter.1 hx).2
  exact append_first _ _ (·.item = .input) hA hB i j hi hj hij hin

/-! ## The records of the state -/

/-- The record of the quit question (`State.quitNamedNow`, which the quit command keeps while its
dialog is open) names the item `i` if and only if `i` is the item of one of the rows that the
question lists (`State.quitItems`). -/
theorem quitNamedNow_has (s : State) (unsaved : Bool) (i : Item) :
    (s.quitNamedNow unsaved).has i = true ↔ ∃ x ∈ s.quitItems unsaved, x.1 = i := by
  unfold State.quitNamedNow
  rw [has_ofItems, Array.mem_map]

/-- Opening a dialog keeps the quit record and shows that dialog, also when it ends a pending
request of the search panel. -/
private theorem openDialog_quit (s : State) (d : Dialog) :
    (s.openDialog d).quitNamed = s.quitNamed ∧ (s.openDialog d).dialog? = some d := by
  unfold State.openDialog
  dsimp only
  repeat' split
  all_goals exact ⟨rfl, rfl⟩

/-- After the dialog of the items without a current copy (`State.uncopiedQuit` with the entries
`missing`), the record names the item `i` if and only if the record named it before or `i` is the
item of one of `missing`. -/
theorem uncopiedQuit_has (s : State) (missing : Array Entry) (i : Item) :
    (s.uncopiedQuit missing).quitNamed.has i = true ↔
      s.quitNamed.has i = true ∨ ∃ e ∈ missing, e.item = i := by
  have h : (s.uncopiedQuit missing).quitNamed = s.quitNamed.union (listed missing) := by
    unfold State.uncopiedQuit
    dsimp only
    split <;> rw [(openDialog_quit _ _).1]
  rw [h, has_union]
  simp only [mem_listed]

/-! ## The dialog of the quit question -/

/-- When a row of the quit question (`State.quitItems`) is not the Scratchpad's input, the
question's dialog (`State.quitDialog`) offers Save All, and its body is the terminal's line (when a
command runs in the terminal panel) followed by the lines `State.listLines` makes of the names of
exactly those rows, in their order. Thus the dialog that lists a file can save it; that its body is
drawn is the view's (tested). -/
theorem quitDialog_of_tab (s : State) (unsaved : Bool)
    (h : ∃ x ∈ s.quitItems unsaved, x.1 ≠ .input) :
    ("Save All", DialogAction.saveAll) ∈ (s.quitDialog unsaved).buttons ∧
      (s.quitDialog unsaved).body =
        (if s.term.busy && s.term.alive then
          #["A command is running in the terminal; quitting ends it."] else #[]) ++
          State.listLines "Unsaved changes in" ((s.quitItems unsaved).map (·.2)) := by
  obtain ⟨x, hx, hne⟩ := h
  have hall : (s.quitItems unsaved).all (·.1 == .input) = false := by
    rw [Bool.eq_false_iff]
    intro ha
    obtain ⟨i, hi, rfl⟩ := Array.mem_iff_getElem.1 hx
    exact hne (eq_of_beq (Array.all_eq_true.1 ha i hi))
  have hio : s.quitInputOnly unsaved = false := by
    unfold State.quitInputOnly
    dsimp only
    rw [hall, Bool.and_false]
  have hnames : (s.quitNames unsaved).isEmpty = false := by
    have hne' : s.quitItems unsaved ≠ #[] := fun he => by
      rw [he] at hx
      exact absurd hx (Array.not_mem_empty _)
    simpa [State.quitNames] using hne'
  unfold State.quitDialog
  simp only [hnames, hio, Bool.false_eq_true, ↓reduceIte]
  unfold Dialog.withListLead
  split <;> simp [State.quitNames]

/-- When every row of the quit question (`State.quitItems`) is the Scratchpad's input and there is
one, the question's dialog is the input's (`State.inputOnlyDialog`: `[Quit] [Cancel]`). Together
with `quitDialog_of_tab`, the kind of the dialog is decided by the rows' items, never by their
names. -/
theorem quitDialog_inputOnly (s : State) (unsaved : Bool)
    (hne : s.quitItems unsaved ≠ #[]) (h : ∀ x ∈ s.quitItems unsaved, x.1 = .input) :
    (s.quitDialog unsaved).buttons = #[("Quit", .discard), ("Cancel", .cancel)] := by
  have hio : s.quitInputOnly unsaved = true := by
    unfold State.quitInputOnly
    dsimp only
    have hne' : (s.quitItems unsaved).isEmpty = false := by
      cases he : (s.quitItems unsaved).isEmpty
      · rfl
      · exact absurd (Array.isEmpty_iff.1 he) hne
    rw [hne', Bool.not_false, Bool.true_and, Array.all_eq_true]
    intro i hi
    exact beq_iff_eq.2 (h _ (Array.getElem_mem hi))
  have hnames : (s.quitNames unsaved).isEmpty = false := by
    simpa [State.quitNames] using hne
  unfold State.quitDialog
  simp only [hnames, hio, Bool.false_eq_true, ↓reduceIte]
  rfl

/-- When the quit command asks (`State.quitAsks` of the state with its two quit flags reset, `s₁`),
the record it keeps (`quitNamed`) and the dialog it opens are made from one list: the record is
`s₁.quitNamedNow u` and the dialog `s₁.quitDialog u`, for the same `u` (whether the unsaved buffers
are asked about). With `quitNamedNow_has`, `quitDialog_of_tab` and `quitDialog_inputOnly`, the
record names exactly the items of the rows the dialog lists. -/
theorem quitCommand_record_dialog (s : State)
    (h : ({ s with quitUncopiedAsked := false, quitRemoveTold := false } : State).quitAsks = true) :
    let s₁ : State := { s with quitUncopiedAsked := false, quitRemoveTold := false }
    let u := !(s.backupsOn && !s.configSaved.askToSaveOnQuit.getD false)
    s.quitCommand.1.quitNamed = s₁.quitNamedNow u ∧
      s.quitCommand.1.dialog? = some (s₁.quitDialog u) := by
  intro s₁ u
  unfold State.quitCommand
  simp only [h, ↓reduceIte]
  exact openDialog_quit _ _

/-! ## The entries of a quit's check -/

/-- When the state `st` holds text that the input method composes (`st.composition.text` is not
empty) where the editor takes text (`State.editorTakesText`), in a tab that is not read-only, and
the record `named` does not name that tab, then the quit must name that tab: the entries of the
check (`composingEntries st es`, for any entries `es`) have an entry of that tab that `mustName`
gives. -/
theorem composingEntries_mustName (st : State) (es : Array Entry) (named : Named)
    (hc : st.composition.text.isEmpty = false) (ht : st.editorTakesText = true)
    (hr : st.cur.readOnly = false) (hn : named.has (.tab (st.quitKey st.cur)) = false) :
    ∃ e ∈ mustName named (composingEntries st es), e.item = .tab (st.quitKey st.cur) := by
  unfold composingEntries
  simp only [hc, ht, hr, Bool.not_true, Bool.or_false, Bool.false_eq_true, ↓reduceIte]
  split
  · rename_i hany
    obtain ⟨e0, he0, hbeq⟩ := Array.any_eq_true'.1 hany
    have h0 : e0.item = .tab (st.quitKey st.cur) := eq_of_beq hbeq
    refine ⟨{ e0 with copy := .failed, why := composingWhy }, ?_, h0⟩
    rw [mem_mustName]
    refine ⟨Array.mem_map.2 ⟨e0, he0, by simp [h0]⟩, by simpa [h0] using hn, by simp⟩
  · refine ⟨{ item := .tab (st.quitKey st.cur), name := st.labelIn st.unsavedLabels st.cur,
                copy := .failed, why := composingWhy }, ?_, rfl⟩
    rw [mem_mustName]
    exact ⟨Array.mem_push_self, hn, by simp⟩

/-- The entries of a quit's check (`composingEntries st es`) make no copy current: each of them
whose copy is current is an entry of `es`. -/
theorem composingEntries_current (st : State) (es : Array Entry) (e : Entry)
    (he : e ∈ composingEntries st es) (hcur : e.copy = .current) : e ∈ es := by
  unfold composingEntries at he
  split at he
  · exact he
  · dsimp only at he
    split at he
    · obtain ⟨a, ha, rfl⟩ := Array.mem_map.1 he
      split at hcur
      · simp at hcur
      · rename_i hb
        simpa [hb] using ha
    · rcases Array.mem_push.1 he with h | rfl
      · exact h
      · simp at hcur

/-! ## The rows of a dialog's list -/

/-- An invariant of a loop `forIn'` over a list in `Id` that can stop early: `inv pre b` holds of
the state `b` after the elements `pre`; a step that goes on keeps it, and a step that stops gives a
state of which `stop` holds. Then the loop's result has `inv` of the whole list, or `stop`. -/
private theorem forIn'_inv {α β : Type} (inv : List α → β → Prop) (stop : β → Prop) :
    ∀ (xs pre : List α) (f : (a : α) → a ∈ xs → β → Id (ForInStep β)) (b : β), inv pre b →
      (∀ pre' a suf (h : xs = pre' ++ a :: suf) c, inv (pre ++ pre') c →
        match (f a (by simp [h]) c).run with
        | .yield c' => inv (pre ++ pre' ++ [a]) c'
        | .done c' => stop c') →
      inv (pre ++ xs) (forIn' xs b f).run ∨ stop (forIn' xs b f).run := by
  intro xs
  induction xs with
  | nil => intro pre f b hb _; simpa using Or.inl hb
  | cons a as ih =>
    intro pre f b hb hstep
    have h0 := hstep [] a as rfl b (by simpa using hb)
    rw [List.forIn'_cons]
    revert h0
    cases f a List.mem_cons_self b with
    | done c => intro h0; exact Or.inr h0
    | yield c =>
      intro h0
      simp only [Id.run, List.append_nil] at h0
      have := ih (pre ++ [a]) (fun x hx => f x (List.mem_cons_of_mem a hx)) c h0
        (fun pre' x suf h c' hc => by
          have := hstep (a :: pre') x suf (by simp [h]) c' (by simpa using hc)
          simpa using this)
      simp only [List.append_assoc, List.singleton_append] at this
      exact this

/-- When `rowsApart lines rows` holds, two equal rows have equal lines: `rows[i] = rows[j]` gives
`lines.getD i "" = lines.getD j ""`. -/
theorem rowsApart_spec (lines rows : Array String) :
    rowsApart lines rows = true → ∀ i j (hi : i < rows.size) (hj : j < rows.size),
      rows[i] = rows[j] → lines.getD i "" = lines.getD j "" := by
  intro hx i j hi hj e
  unfold rowsApart at hx
  simp only [Std.Legacy.Range.forIn'_eq_forIn'_range', Id.run, Std.Legacy.Range.size,
    Nat.sub_zero, Nat.add_sub_cancel, Nat.div_one] at hx
  generalize hr : (forIn' (List.range' 0 rows.size)
    ((none : Option Bool), (∅ : Std.HashMap String String)) _ : Id _) = r at hx
  have mem : ∀ k, k ∈ List.range' 0 rows.size ↔ k < rows.size := by
    intro k
    simp
  -- the rows read so far are apart, and the map holds each one's line
  let inv : List Nat → Option Bool × Std.HashMap String String → Prop := fun pre s =>
    s.1 = none ∧
      (∀ a ∈ pre, ∀ b ∈ pre, ∀ (ha : a < rows.size) (hb : b < rows.size),
        rows[a] = rows[b] → lines.getD a "" = lines.getD b "") ∧
      (∀ a ∈ pre, ∀ (ha : a < rows.size), s.2[rows[a]]? = some (lines.getD a ""))
  have key : inv ([] ++ List.range' 0 rows.size) r.run ∨ r.run.1 = some false :=
    hr ▸ forIn'_inv inv (fun s => s.1 = some false) _ [] _ (none, ∅) ⟨rfl, by simp, by simp⟩ (by
      intro pre a suf hxs c hc
      simp only [List.nil_append] at hc ⊢
      obtain ⟨hn, h1, h2⟩ := hc
      have ha : a < rows.size := (mem a).1 (by rw [hxs]; simp)
      rcases hs : c.snd[rows[a]]? with _ | l'
      · -- a row not read before: no row read so far is it, and the map gets its line
        have hnew : ∀ b ∈ pre, ∀ (hb : b < rows.size), rows[b] ≠ rows[a] := by
          intro b hb hb' eb
          have := h2 b hb hb'
          rw [eb, hs] at this
          simp at this
        refine ⟨rfl, ?_, ?_⟩
        · intro b hb d hd hb' hd' ebd
          simp only [List.mem_append, List.mem_singleton] at hb hd
          rcases hb with hb | rfl <;> rcases hd with hd | rfl
          · exact h1 b hb d hd hb' hd' ebd
          · exact absurd ebd (hnew b hb hb')
          · exact absurd ebd.symm (hnew d hd hd')
          · rfl
        · intro b hb hb'
          simp only [List.mem_append, List.mem_singleton] at hb
          rcases hb with hb | rfl
          · rw [Std.HashMap.getElem?_insert]
            have : (rows[a] == rows[b]) = false := by
              simpa [beq_iff_eq] using fun eb => hnew b hb hb' eb.symm
            rw [this]
            exact h2 b hb hb'
          · simp
      · by_cases hl : l' = lines.getD a ""
        · -- the row was read before with the same line: the map is as it was
          have hne : (l' != lines.getD a "") = false := by simp [hl]
          simp only [hne, Bool.false_eq_true, ↓reduceIte]
          refine ⟨rfl, ?_, ?_⟩
          · intro b hb d hd hb' hd' ebd
            simp only [List.mem_append, List.mem_singleton] at hb hd
            rcases hb with hb | rfl <;> rcases hd with hd | rfl
            · exact h1 b hb d hd hb' hd' ebd
            · have eb : some (lines.getD b "") = some l' := (ebd ▸ h2 b hb hb').symm.trans hs
              simp only [Option.some.injEq] at eb
              rw [eb, hl]
            · have ed : some (lines.getD d "") = some l' := (ebd ▸ h2 d hd hd').symm.trans hs
              simp only [Option.some.injEq] at ed
              rw [ed, hl]
            · rfl
          · intro b hb hb'
            simp only [List.mem_append, List.mem_singleton] at hb
            rcases hb with hb | rfl
            · exact h2 b hb hb'
            · rw [← hl]
              exact hs
        · -- the row was read before with another line: the loop stops with `false`
          have hne : (l' != lines.getD a "") = true := bne_iff_ne.2 hl
          simp only [hne, ↓reduceIte]
          rfl)
  simp only [List.nil_append] at key
  rcases key with ⟨_, h1, _⟩ | hs
  · exact h1 i ((mem i).2 hi) j ((mem j).2 hj) hi hj e
  · rcases r with ⟨r1, r2⟩
    have h1 : r1 = some false := hs
    subst h1
    have : false = true := hx
    exact absurd this (by decide)

/-- The rows that `fitRows` gives a dialog's list keep apart what its lines keep apart: two equal
rows are rows of equal lines. With labels that differ for different items (`labels`, tested), no
two items of a quit dialog are drawn as the same row. -/
theorem fitRows_apart (wf : String → Nat) (n : Nat) (ls rows : Array String)
    (h : fitRows wf n ls = some rows) (i j : Nat) (hi : i < rows.size) (hj : j < rows.size)
    (e : rows[i] = rows[j]) : ls.getD i "" = ls.getD j "" := by
  unfold fitRows at h
  by_cases hall : (ls.all fun x => decide (wf x ≤ n)) = true
  · simp only [hall, ↓reduceIte, Id.run] at h
    obtain rfl : ls = rows := Option.some.inj h
    simp only [Array.getD, hi, hj, ↓reduceDIte]
    exact e
  · simp only [hall, Bool.false_eq_true, ↓reduceIte] at h
    repeat' (split at h)
    all_goals first
      | (obtain rfl : _ = rows := Option.some.inj h
         exact rowsApart_spec ls _ ‹_› i j hi hj e)
      | (simp at h)

/-! ## Examples

The hypotheses can be met: each is evaluated on values written by hand in the forms that the shell
makes. -/

/-- Two unsaved tabs: `a.lean` with a current copy, `b.lean` named by the dialog. -/
private def sampleEntries : Array Entry :=
  #[{ item := .tab "/w/a.lean", name := "a.lean", copy := .current },
    { item := .tab "/w/b.lean", name := "b.lean", copy := .failed, why := "a full disk" },
    { item := .input, name := State.scratchInputName, copy := .current }]

/-- The record of a dialog that named `b.lean`. -/
private def sampleNamed : Named := Named.ofItems #[.tab "/w/b.lean"]

-- `named_or_kept`: nothing must be named; `b.lean`'s copy is removed, the others are kept.
#guard (mustName sampleNamed sampleEntries).isEmpty &&
  removes sampleNamed sampleEntries == #[.tab "/w/b.lean"] &&
  keeps sampleNamed sampleEntries == #[.tab "/w/a.lean", .input]

-- `listed_input_first`: the input's entry is listed first, and two such entries (`i < j`, the
-- entry at `j` the input's) are both before every tab.
#guard (listed sampleEntries).map (·.item) == #[.input, .tab "/w/a.lean", .tab "/w/b.lean"]
#guard (listed (sampleEntries.push { item := .input, name := "again", copy := .none })).map
    (·.item) == #[.input, .input, .tab "/w/a.lean", .tab "/w/b.lean"]

/-- A state whose input method composes `x` in the editor's untitled tab. -/
private def composing : State := { (default : State) with composition := { text := "x" } }

-- `composingEntries_mustName`: the hypotheses hold, and the empty record names the tab.
#guard !composing.composition.text.isEmpty && composing.editorTakesText &&
  !composing.cur.readOnly &&
  (mustName {} (composingEntries composing #[])).any
    (·.item == .tab (composing.quitKey composing.cur))

-- `composingEntries_current`: an entry of the check whose copy is current, from the entries given.
#guard (composingEntries composing sampleEntries).any fun e =>
  e.copy == .current && sampleEntries.contains e

/-- An unsaved file named as the Scratchpad's input, alone and with the input. -/
private def namedAsInput (input : String) : State :=
  { (default : State) with
    docs := #[{ doc := { path := s!"/w/{State.scratchInputName}", dirty := true } }], active := 0,
    scratch := { input } }

-- `quitDialog_of_tab`: a row is a tab (the file named as the input), and the dialog has Save All.
#guard ((namedAsInput "").quitItems).any (fun x => x.1 != Item.input) &&
  ((namedAsInput "").quitDialog).buttons.any (·.1 == "Save All")

-- `quitDialog_inputOnly`: the input alone (no unsaved tab, copies off) is the input's dialog.
/-- The Scratchpad's input alone, unsaved, with copies off. -/
private def inputAlone : State := { (default : State) with scratch := { input := "#eval 1" } }

#guard inputAlone.quitItems.all (fun x => x.1 == Item.input) &&
  inputAlone.quitDialog.buttons.map (·.1) == #["Quit", "Cancel"]

-- `quitCommand_record_dialog`: the quit command asks for the file named as the input.
#guard ({ namedAsInput "" with quitUncopiedAsked := false, quitRemoveTold := false } :
  State).quitAsks

-- `rowsApart_spec`: two equal rows of equal lines are apart; of different lines, not
#guard rowsApart #["a", "a", "b"] #["x", "x", "y"] && !rowsApart #["a", "b"] #["x", "x"]

-- `fitRows_apart`: two long names that end alike, fitted to a narrow box, come back as rows
#guard (fitRows widthOf 12
  #["/one/long-name-that-ends.lean", "/two/long-name-that-ends.lean"]).isSome

end IdeilProofs.UI.QuitRule
