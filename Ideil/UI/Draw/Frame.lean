/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Draw.Embed
import Ideil.UI.PxTargets
import Ideil.UI.Composition

/-!
# The window's frame

`frame` is the full window as one pure function of the state. It has these parts:

* the cells (`render`), with the input method's composition at the editor's caret
  (`Composition.apply`);
* with pixel chrome, the composed frame (`PxFrame.screen`: tiles, cards, chrome at their points),
  with the preview of the theme designer embedded in it (`designerEmbed`);
* the tooltip, after the pointer rested.

The GUI shell draws exactly this frame (`IdeilGui.screenOf`), in its loop and in a live resize.

The GUI keeps a frame in its store (`IdeilGui.Lower.Store`) and lowers it to the primitives that
the C side draws:

* The op store starts at room for `opStore` ops. It holds up to `PxFrame.opMax` ops, and a composed
  frame stays in this limit (`PxFrame.screen`). `storeUse` counts the entries of a frame. A usual
  frame's text takes less than `textPool` bytes.
* The GUI draws at most `tileStore` tiles.

## References

* `docs/design/theme-designer.md`: the compositor.
-/

namespace Ideil.UI.Draw

open Ideil.Term

/-- The ops that the op store of the GUI (`IdeilGui.Lower.Store`) has room for before its array
grows. The store holds more when a frame must have more, up to `PxFrame.opMax`. -/
def opStore : Nat := 4096

/-- The bytes of text, image paths and mask keys of a usual frame's ops, with the zero at the end
of each string (`IdeilGui.Lower.PxOp.poolBytes`): the tests keep the frames that they measure
under it. The store takes up to `PxFrame.poolMax`. -/
def textPool : Nat := 65536

/-- The canvas tiles the GUI draws per frame (`IdeilGui.Lower.lowerTiles`). -/
def tileStore : Nat := 64

/-- The frame of the window for `s`, as the GUI shell draws it. It has the cells (with the
composition of the input method at the caret) and, with pixel chrome, the composed frame with the
preview of the designer embedded. After the pointer rested, it also has the tooltip over all of
the other parts. -/
def frame (s : State) (l : Layout := layout s) : Screen :=
  let scr := Composition.apply s l (render s s.cols s.rows)
  if s.pxGeom.isNone then scr else
  let scr := PxFrame.screen s scr l (designerEmbeds s l)
  if s.nowMs ≥ s.hoverSince + PxTargets.tooltipDelay then
    { scr with chrome := scr.chrome ++ PxTargets.tooltipOps s l } else scr

/-- The entries a frame's ops take in the op store (`PxFrame.storeUse`). -/
def storeUse (scr : Screen) : Nat := PxFrame.storeUse scr.chrome

/-- The pool bytes that the ops of a frame take. This is the string of each text, image and mask op,
with its final zero. -/
def poolBytes (scr : Screen) : Nat :=
  scr.chrome.foldl (init := 0) fun n op =>
    match (ChromeOp.unshift op).2.2 with
    | .text _ _ t .. => n + t.utf8ByteSize + 1
    | .image path .. => n + path.utf8ByteSize + 1
    | .bitmap key .. => n + key.utf8ByteSize + 1
    | _ => n

end Ideil.UI.Draw
