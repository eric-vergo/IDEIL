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
one or the result of its operations, so the operations below are all the changes of the caches. For
each of them, the view after it is the view before it, or its generation is larger. Thus a change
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

/-- For every state `s`, requests `rs` and rasters `out`, `(s.glyphs rs out).1.view = s.view` or
`s.view.gen < (s.glyphs rs out).1.view.gen`. -/
theorem glyphs_view (s : State) (rs : Array Req) (out : ByteArray) :
    (s.glyphs rs out).1.view = s.view ∨ s.view.gen < (s.glyphs rs out).1.view.gen := by
  sorry

/-- For every state `s`, `s.clearAtlas.1.view = s.view` or `s.view.gen < s.clearAtlas.1.view.gen`.
-/
theorem clearAtlas_view (s : State) :
    s.clearAtlas.1.view = s.view ∨ s.view.gen < s.clearAtlas.1.view.gen := by
  sorry

/-- For every state `s` and commands `cmds`, `(s.freeDropped cmds).1.view = s.view` or
`s.view.gen < (s.freeDropped cmds).1.view.gen`. -/
theorem freeDropped_view (s : State) (cmds : Cmds) :
    (s.freeDropped cmds).1.view = s.view ∨ s.view.gen < (s.freeDropped cmds).1.view.gen := by
  sorry

/-- For every state `s`, key `key`, picture `img` and filter `filter`,
`(s.picturePut key img filter).1.view = s.view` or
`s.view.gen < (s.picturePut key img filter).1.view.gen`. -/
theorem picturePut_view (s : State) (key : String) (img : ByteArray) (filter : UInt32) :
    (s.picturePut key img filter).1.view = s.view ∨
      s.view.gen < (s.picturePut key img filter).1.view.gen := by
  sorry

/-- For every state `s`, key `key`, pixels `px` and size `w`, `h`,
`(s.maskPut key px w h).1.view = s.view` or `s.view.gen < (s.maskPut key px w h).1.view.gen`. -/
theorem maskPut_view (s : State) (key : String) (px : ByteArray) (w h : Nat) :
    (s.maskPut key px w h).1.view = s.view ∨ s.view.gen < (s.maskPut key px w h).1.view.gen := by
  sorry

/-- For every state `s`, pairs `ks` and metrics `out`, `(s.metricsPut ks out).view = s.view` or
`s.view.gen < (s.metricsPut ks out).view.gen`. -/
theorem metricsPut_view (s : State) (ks : Array (Nat × Nat)) (out : ByteArray) :
    (s.metricsPut ks out).view = s.view ∨ s.view.gen < (s.metricsPut ks out).view.gen := by
  sorry

/-- For every state `s` and numbers `mono`, `(s.setMono mono).view = s.view` or
`s.view.gen < (s.setMono mono).view.gen`. -/
theorem setMono_view (s : State) (mono : Mono) :
    (s.setMono mono).view = s.view ∨ s.view.gen < (s.setMono mono).view.gen := by
  sorry

/-- For every state `s` and `ok`, `(s.setIcons ok).view = s.view` or
`s.view.gen < (s.setIcons ok).view.gen`. -/
theorem setIcons_view (s : State) (ok : Bool) :
    (s.setIcons ok).view = s.view ∨ s.view.gen < (s.setIcons ok).view.gen := by
  sorry

/-- For every state `s`, `picture` and key `key`, `(s.touch picture key).view = s.view`. -/
theorem touch_view (s : State) (picture : Bool) (key : String) :
    (s.touch picture key).view = s.view := by
  sorry

/-- For every state `s` and key `key`, `(s.maskNoBytes key).view = s.view`. -/
theorem maskNoBytes_view (s : State) (key : String) : (s.maskNoBytes key).view = s.view := by
  sorry

/-- For every state `s` and key `key`, `(s.maskHas key).2.view = s.view`. -/
theorem maskHas_view (s : State) (key : String) : (s.maskHas key).2.view = s.view := by
  sorry

/-- For every state `s` and key `key`, `(s.pictureHas key).2.view = s.view`. -/
theorem pictureHas_view (s : State) (key : String) : (s.pictureHas key).2.view = s.view := by
  sorry

/-- For every store of the frame `st` and views `v`, `w` with `Valid st v`, if `w = v` or
`v.gen < w.gen` then `Valid st w`. -/
theorem valid_of_change (st : Lower.Store) (v w : View) (h : Lower.Valid st v)
    (hw : w = v ∨ v.gen < w.gen) : Lower.Valid st w := by
  sorry

end IdeilProofs.Gui.Caches
