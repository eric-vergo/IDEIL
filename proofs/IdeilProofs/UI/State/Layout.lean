/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Layout

/-!
# The editor's scroll position

Properties of `Ideil.UI.State.scrollByPt`, which scrolls the active text tab by whole points as VS
Code's editor scrolls by pixels: the position it keeps is in normal form (the first line shown and
the part of a row below it, that part less than one row high), the position is exactly the target
clamped between the top and the last line's top, and the first line shown is a line of the
buffer.

The statements are about the GUI with pixel chrome (`pixelScroll`), with the active tab one of the
open tabs. The terminal's scrolling by whole rows is not covered.

## Main statements

* `IdeilProofs.UI.State.Layout.scrollByPt_normal`: after a scroll the position is in normal form
  and is the clamped target.
-/

namespace IdeilProofs.UI.State.Layout

open Ideil.UI

/-- After scrolling by `d` points, the part of a row below the first line shown is less than one
row high, the first line shown is a line of the buffer, and the position (`scrollPos`: lines times
the row height, plus that part, in hundredths of a point) is the old position moved by `d` points,
clamped to the top and to the last line's top. -/
theorem scrollByPt_normal (s : State) (d : Int) (ha : s.active < s.docs.size)
    (hp : s.pixelScroll = true) :
    let s' := s.scrollByPt d
    s'.scrollSub < s'.rowHund ∧ s'.scrollLine ≤ s.buf.lineCount - 1 ∧
      s'.scrollPos = min ((s.buf.lineCount - min s.buf.lineCount 1) * s.rowHund)
        (Int.toNat (Int.ofNat s.scrollPos + d * 100)) := by
  sorry

-- The statement is not vacuous: its hypotheses hold in the GUI's state with a text tab open;
-- the GUI tests (`LeanTests/PixelScroll.lean`) scroll such a state by points and check the
-- position.

end IdeilProofs.UI.State.Layout
