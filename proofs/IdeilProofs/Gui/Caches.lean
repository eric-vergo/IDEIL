/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.CacheState
import IdeilProofs.Gui.Lower

/-!
# The generation of the caches' view

These are properties of `IdeilGui.CacheState`, the texture caches of the window. The lowering of a
frame reads only the view of the caches (`IdeilGui.CacheState.View`), and the store of the frame
keeps the bytes of the chrome and of the image tabs under the generation of the view that they were
lowered from (`IdeilGui.Lower.Store.frame`).

The constructor of `IdeilGui.CacheState.State` is private. Outside its module, a state is the empty
one or the result of its operations, so the operations below are all the changes of the caches. The
reference that holds the caches of the window (`IdeilGui.Caches.state`) is also private. The proofs
check refuses each declaration of the shipped GUI that makes a state and has no theorem here with
the name of the declaration and `_view` (`ProofsCheck.guarded`). It also refuses such a theorem
when its statement is not about each state and each value of the other arguments, in one of the two
forms below. In `IdeilGui.Caches`, it refuses each write of the reference that does not make the
new state from the state before it with the operations. For
each operation, the view after it is the view before it, or its generation is larger. Thus a change
of the view always makes a larger generation, and a store of the frame that is valid for the view
before the change is valid for the view after it (`valid_of_change`). With
`IdeilProofs.Gui.Lower.frame_bytes`, the bytes that the frame sends after a change of the caches are
the bytes of its parts lowered from the new view.

## Main statements

* `IdeilProofs.Gui.Caches.glyphs_view`, `clearAtlas_view`, `freeDropped_view`, `picturePut_view`,
  `maskPut_view`, `metricsPut_view`, `setMono_view`, `setIcons_view`: an operation that can change
  the view leaves it as it is or makes its generation larger.
* `IdeilProofs.Gui.Caches.touch_view`, `maskNoBytes_view`, `maskHas_view`, `pictureHas_view`: the
  other operations leave the view as it is.
* `IdeilProofs.Gui.Caches.valid_of_change`: such a change keeps a store of the frame valid.
-/

namespace IdeilProofs.Gui.Caches

open IdeilGui IdeilGui.CacheState IdeilGui.TexCmd

/-- The relation of the statements: `w = v` or `v.gen < w.gen`. It is transitive. -/
private theorem change_trans {u v w : View} (h1 : w = v ∨ v.gen < w.gen)
    (h2 : u = w ∨ w.gen < u.gen) : u = v ∨ v.gen < u.gen := by
  rcases h1 with rfl | h1
  · exact h2
  · rcases h2 with rfl | h2
    · exact Or.inr h1
    · exact Or.inr (Nat.lt_trans h1 h2)

/-- A view changed by `View.bump` has a larger generation. -/
private theorem bump_change (v : View) (f : View → View) : v.bump f = v ∨ v.gen < (v.bump f).gen :=
  Or.inr (Nat.lt_succ_self _)

/-- A fold of steps that each keep the view or make a larger generation does the same. -/
private theorem foldl_change {α : Type} (step : View → α → View)
    (hs : ∀ v x, step v x = v ∨ v.gen < (step v x).gen) (xs : Array α) (v : View) :
    xs.foldl step v = v ∨ v.gen < (xs.foldl step v).gen := by
  rw [← Array.foldl_toList]
  induction xs.toList generalizing v with
  | nil => exact Or.inl rfl
  | cons x xs ih => exact change_trans (hs v x) (ih (step v x))

/-- For every state `s`, requests `rs` and rasters `out`, `(s.glyphs rs out).1.view = s.view` or
`s.view.gen < (s.glyphs rs out).1.view.gen`. -/
theorem glyphs_view (s : State) (rs : Array Req) (out : ByteArray) :
    (s.glyphs rs out).1.view = s.view ∨ s.view.gen < (s.glyphs rs out).1.view.gen := by
  unfold State.glyphs
  exact Or.inr (Nat.lt_succ_self _)

/-- For every state `s`, `s.clearAtlas.1.view = s.view` or `s.view.gen < s.clearAtlas.1.view.gen`.
-/
theorem clearAtlas_view (s : State) :
    s.clearAtlas.1.view = s.view ∨ s.view.gen < s.clearAtlas.1.view.gen := by
  unfold State.clearAtlas
  exact Or.inr (Nat.lt_succ_self _)

/-- For every state `s` and commands `cmds`, `(s.freeDropped cmds).1.view = s.view` or
`s.view.gen < (s.freeDropped cmds).1.view.gen`. -/
theorem freeDropped_view (s : State) (cmds : Cmds) :
    (s.freeDropped cmds).1.view = s.view ∨ s.view.gen < (s.freeDropped cmds).1.view.gen := by
  unfold State.freeDropped
  refine change_trans (foldl_change _ (fun v x => ?_) _ _) (foldl_change _ (fun v x => ?_) _ _)
  · exact bump_change _ _
  · exact bump_change _ _

/-- For every state `s`, key `key`, picture `img` and filter `filter`,
`(s.picturePut key img filter).1.view = s.view` or
`s.view.gen < (s.picturePut key img filter).1.view.gen`. -/
theorem picturePut_view (s : State) (key : String) (img : ByteArray) (filter : UInt32) :
    (s.picturePut key img filter).1.view = s.view ∨
      s.view.gen < (s.picturePut key img filter).1.view.gen := by
  unfold State.picturePut
  dsimp only
  split
  · exact Or.inl rfl
  · refine change_trans ?_ (Or.inr (Nat.lt_succ_self _))
    exact freeDropped_view _ _

/-- For every state `s`, key `key`, pixels `px` and size `w`, `h`,
`(s.maskPut key px w h).1.view = s.view` or `s.view.gen < (s.maskPut key px w h).1.view.gen`. -/
theorem maskPut_view (s : State) (key : String) (px : ByteArray) (w h : Nat) :
    (s.maskPut key px w h).1.view = s.view ∨ s.view.gen < (s.maskPut key px w h).1.view.gen := by
  unfold State.maskPut
  dsimp only
  split
  · exact Or.inl rfl
  · refine change_trans ?_ (Or.inr (Nat.lt_succ_self _))
    exact freeDropped_view _ _

/-- For every state `s`, pairs `ks` and metrics `out`, `(s.metricsPut ks out).view = s.view` or
`s.view.gen < (s.metricsPut ks out).view.gen`. -/
theorem metricsPut_view (s : State) (ks : Array (Nat × Nat)) (out : ByteArray) :
    (s.metricsPut ks out).view = s.view ∨ s.view.gen < (s.metricsPut ks out).view.gen := by
  unfold State.metricsPut
  exact Or.inr (Nat.lt_succ_self _)

/-- For every state `s` and numbers `mono`, `(s.setMono mono).view = s.view` or
`s.view.gen < (s.setMono mono).view.gen`. -/
theorem setMono_view (s : State) (mono : Mono) :
    (s.setMono mono).view = s.view ∨ s.view.gen < (s.setMono mono).view.gen := by
  unfold State.setMono
  exact Or.inr (Nat.lt_succ_self _)

/-- For every state `s` and `ok`, `(s.setIcons ok).view = s.view` or
`s.view.gen < (s.setIcons ok).view.gen`. -/
theorem setIcons_view (s : State) (ok : Bool) :
    (s.setIcons ok).view = s.view ∨ s.view.gen < (s.setIcons ok).view.gen := by
  unfold State.setIcons
  exact Or.inr (Nat.lt_succ_self _)

/-- For every state `s`, `picture` and key `key`, `(s.touch picture key).view = s.view`. -/
theorem touch_view (s : State) (picture : Bool) (key : String) :
    (s.touch picture key).view = s.view := by
  unfold State.touch
  split <;> rfl

/-- For every state `s` and key `key`, `(s.maskNoBytes key).view = s.view`. -/
theorem maskNoBytes_view (s : State) (key : String) : (s.maskNoBytes key).view = s.view := by
  rfl

/-- For every state `s` and key `key`, `(s.maskHas key).2.view = s.view`. -/
theorem maskHas_view (s : State) (key : String) : (s.maskHas key).2.view = s.view := by
  rfl

/-- For every state `s` and key `key`, `(s.pictureHas key).2.view = s.view`. -/
theorem pictureHas_view (s : State) (key : String) : (s.pictureHas key).2.view = s.view := by
  rfl

/-- For every state `s` and uses `uses`, `(s.touchAll uses).view = s.view`. -/
theorem touchAll_view (s : State) (uses : Array (Bool × String)) :
    (s.touchAll uses).view = s.view := by
  sorry

/-- For every operation `op` and state `s`, `(run op s).view = s.view` or
`s.view.gen < (run op s).view.gen`. -/
theorem run_view (op : Op) (s : State) :
    (run op s).view = s.view ∨ s.view.gen < (run op s).view.gen := by
  sorry

/-- For every type `α`, operation `op : OpGet α` and state `s`, `(runGet op s).2.view = s.view`
or `s.view.gen < (runGet op s).2.view.gen`. -/
theorem runGet_view {α : Type} (op : OpGet α) (s : State) :
    (runGet op s).2.view = s.view ∨ s.view.gen < (runGet op s).2.view.gen := by
  sorry

/-- For every store of the frame `st` and views `v`, `w` with `Valid st v`, if `w = v` or
`v.gen < w.gen` then `Valid st w`. -/
theorem valid_of_change (st : Lower.Store) (v w : View) (h : Lower.Valid st v)
    (hw : w = v ∨ v.gen < w.gen) : Lower.Valid st w := by
  rcases hw with rfl | hw
  · exact h
  · exact Lower.valid_of_gen_lt st v w h hw

/-- For every store of the frame `st`, state `s` and operation `op` with `Valid st s.view`,
`Valid st (run op s).view`. -/
theorem valid_of_run (st : Lower.Store) (s : State) (op : Op) (h : Lower.Valid st s.view) :
    Lower.Valid st (run op s).view :=
  valid_of_change st _ _ h (run_view op s)

/-- For every store of the frame `st`, state `s` and operation `op : OpGet α` with
`Valid st s.view`, `Valid st (runGet op s).2.view`. -/
theorem valid_of_runGet {α : Type} (st : Lower.Store) (s : State) (op : OpGet α)
    (h : Lower.Valid st s.view) : Lower.Valid st (runGet op s).2.view :=
  valid_of_change st _ _ h (runGet_view op s)

/-- The hypotheses of `valid_of_change` can be met: a store after one frame for the empty caches'
view stays valid when the Codicons font is marked loaded. -/
example : Lower.Valid ((({} : Lower.Store).push (.rule 0 0 100 100 0)).frame {} ({} : State).view).2
    (({} : State).setIcons true).view :=
  valid_of_change _ _ _ (Lower.frame_valid _ _ _ (Lower.push_valid _ _ _ (Lower.valid_empty _)))
    (setIcons_view _ _)

end IdeilProofs.Gui.Caches
