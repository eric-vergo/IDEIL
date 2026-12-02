/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Atlas

/-!
# The glyph atlas's packer

These are properties of `IdeilGui.Atlas.Shelf.place`, the shelf packer that puts each glyph mask on
an atlas page. The atlas (`IdeilGui.Atlas.Cache.add`) places each new glyph with it on the last
page, and starts a page with an empty packer (`{}`), so the rectangles of one page are the results
of a run of `place` from `{}`. The drawing code reads each glyph from its rectangle.

* Each rectangle that `place` gives lies inside the page.
* A rectangle that `place` gives overlaps no rectangle that it gave before on the same page, while
  `Holds` (each earlier rectangle is above the current shelf, or on it to the left of the next free
  column) is true. `Holds` is true of the empty packer with no rectangles, and `place` keeps it.

Thus by induction, the rectangles of a page never overlap, and no glyph writes outside its page or
over another glyph.

## Main statements

* `IdeilProofs.Gui.Atlas.place_inside`: a placed rectangle lies inside the page.
* `IdeilProofs.Gui.Atlas.place_pairwise`: placing keeps `Holds` and keeps the page's rectangles
  pairwise without overlap.
-/

namespace IdeilProofs.Gui.Atlas

open IdeilGui.Atlas

/-- The rectangles `a` and `b` share a texel. -/
def Overlaps (a b : Rect) : Prop :=
  a.x < b.x + b.w ∧ b.x < a.x + a.w ∧ a.y < b.y + b.h ∧ b.y < a.y + a.h

/-- The rectangle `r` lies inside a page. -/
def Inside (r : Rect) : Prop := r.x + r.w ≤ pageSide ∧ r.y + r.h ≤ pageSide

/-- The invariant of a page's packer `s` with the rectangles `rs` that it placed: each lies inside
the page, and lies above the current shelf, or on it to the left of the next free column and not
taller than the shelf. -/
def Holds (s : Shelf) (rs : List Rect) : Prop :=
  ∀ r ∈ rs, Inside r ∧ (r.y + r.h ≤ s.y ∨ (r.y = s.y ∧ r.x + r.w ≤ s.x ∧ r.h ≤ s.h))

/-- A rectangle that `Shelf.place` gives lies inside the page:
`s.place w h = some (r, s') → Inside r`. -/
theorem place_inside {s s' : Shelf} {w h : Nat} {r : Rect} (hp : s.place w h = some (r, s')) :
    Inside r := by
  sorry

/-- The empty packer with no rectangles keeps the invariant: `Holds {} []`. -/
theorem holds_nil : Holds {} [] := by
  sorry

/-- Placing keeps the packer's invariant and the page free of overlaps: when `Holds s rs` and the
rectangles `rs` pairwise do not overlap, and `s.place w h = some (r, s')`, then `Holds s' (r :: rs)`
and the rectangles `r :: rs` pairwise do not overlap. -/
theorem place_pairwise {s s' : Shelf} {rs : List Rect} {w h : Nat} {r : Rect} (hs : Holds s rs)
    (hd : rs.Pairwise (fun a b => ¬ Overlaps a b)) (hp : s.place w h = some (r, s')) :
    Holds s' (r :: rs) ∧ (r :: rs).Pairwise (fun a b => ¬ Overlaps a b) := by
  sorry

/-- The hypotheses of `place_pairwise` can be met: a first glyph of 10 × 12 texels on an empty
page goes to the top-left corner. -/
example : ({} : Shelf).place 10 12 = some (⟨0, 0, 10, 12⟩, ⟨11, 0, 13⟩) := by decide

end IdeilProofs.Gui.Atlas
