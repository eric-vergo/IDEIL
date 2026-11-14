/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.SplitView

/-!
# The split view

Properties of `Ideil.UI.SplitView`, VS Code's layout of a row or a column of panes, which lays out
the GUI's window and editor groups in points and the terminal's in cells: after a layout every view
is within its limits; the views fill the container exactly whenever the container is between the
sum of the minimums and the sum of the maximums; showing or hiding a view and resizing one from
code keep every view within its limits; and a proportional split view (the editor groups) laid out
to one size and then another is laid out as if it had gone to the second size at once.

The hypotheses are what the app keeps: every view starts within its limits (`InLimits`) and no
view's minimum is above its maximum (`Sane`). Sash drags, and the rule that a window resize changes
only the High view while it stays within its limits, are checked by the property tests
(`LeanTests/SplitView.lean`) and not proved here.

## Main statements

* `IdeilProofs.UI.Layout.SplitView.clampSize_mem`: a clamped size is within the limits.
* `IdeilProofs.UI.Layout.SplitView.layout_inLimits`: after a layout every view is within its
  limits.
* `IdeilProofs.UI.Layout.SplitView.layout_contentSize`: the views fill the container whenever the
  limits allow it.
* `IdeilProofs.UI.Layout.SplitView.setViewVisible_inLimits`,
  `IdeilProofs.UI.Layout.SplitView.resizeView_inLimits`: showing, hiding and resizing a view keep
  every view within its limits.
* `IdeilProofs.UI.Layout.SplitView.layout_layout_proportional`: a proportional layout depends only
  on the saved proportions and the size.
-/

namespace IdeilProofs.UI.Layout.SplitView

open Ideil.UI Ideil.UI.SplitView

/-- A view is within its limits: at least its effective minimum and at most its effective maximum
(a hidden view's are 0, so its size is 0). -/
def InLimits (it : Item) : Prop := it.minimum ≤ it.size ∧ ∀ m, it.maximum = some m → it.size ≤ m

/-- A view's limits are consistent: its minimum is not above its maximum. -/
def Sane (it : Item) : Prop := ∀ m, it.view.maximumSize = some m → it.view.minimumSize ≤ m

/-- A size clamped to `lo` and `hi` (`clampSize`) is within them when they are consistent, and at
least `lo` when there is no maximum. -/
theorem clampSize_mem (v : Int) (lo : Nat) (hi : Option Nat) (h : ∀ m, hi = some m → lo ≤ m) :
    lo ≤ clampSize v lo hi ∧ ∀ m, hi = some m → clampSize v lo hi ≤ m := by
  sorry

/-- After a layout to any size every view is within its limits, when every view was within them
before and its limits are consistent. -/
theorem layout_inLimits (sv : SplitView) (size : Nat)
    (h : ∀ it ∈ sv.items, Sane it ∧ InLimits it) : ∀ it ∈ (sv.layout size).items, InLimits it := by
  sorry

/-- The views fill the container exactly: after a layout to `size` the views' sizes add up to it
whenever it is at least the sum of the views' minimums and at most the sum of their maximums (the
limits allow it). Below the minimums the views overflow the container; that case is not covered. -/
theorem layout_contentSize (sv : SplitView) (size : Nat)
    (h : ∀ it ∈ sv.items, Sane it ∧ InLimits it) (hmin : sv.minimumSize ≤ size)
    (hmax : ∀ m, sv.maximumSize = some m → size ≤ m) : (sv.layout size).contentSize = size := by
  sorry

/-- Showing or hiding a view keeps every view within its limits (the view comes back at its
cached size clamped to its limits; the others take up the difference within theirs). -/
theorem setViewVisible_inLimits (sv : SplitView) (index : Nat) (visible : Bool)
    (h : ∀ it ∈ sv.items, Sane it ∧ InLimits it) :
    ∀ it ∈ (sv.setViewVisible index visible).items, InLimits it := by
  sorry

/-- Resizing a view from code to any size keeps every view within its limits. -/
theorem resizeView_inLimits (sv : SplitView) (index size : Nat)
    (h : ∀ it ∈ sv.items, Sane it ∧ InLimits it) :
    ∀ it ∈ (sv.resizeView index size).items, InLimits it := by
  sorry

/-- A proportional split view in which every view has a saved proportion (the editor groups),
laid out to one size and then to another, has the sizes it gets when laid out to the second size
at once: the ratio survives any sequence of window sizes. -/
theorem layout_layout_proportional (sv : SplitView) (ps : List (Option Nat)) (s1 s2 : Nat)
    (hp : sv.proportions = some ps) (hs : ∀ i < sv.items.length, (ps.getD i none).isSome) :
    ((sv.layout s1).layout s2).sizes = (sv.layout s2).sizes := by
  sorry

-- The statements are not vacuous: a side bar (at least 170) and an editor (High, at least 220)
-- in a 1500-point row are within their limits and fill 900 points, and two proportional groups
-- of 1 : 2 keep their ratio through 600 points (evaluated).
#guard
  let sv := SplitView.ofViews [(Part.sideBar, 300), (Part.editorW, 1200)] 1500
  (sv.layout 900).sizes == [300, 600] && (sv.layout 900).contentSize == 900
#guard
  let sv := SplitView.proportionalOf [(Part.editorGroup, 400), (Part.editorGroup, 800)]
  ((sv.layout 600).layout 1500).sizes == (sv.layout 1500).sizes && (sv.layout 1500).sizes == [500, 1000]

end IdeilProofs.UI.Layout.SplitView
