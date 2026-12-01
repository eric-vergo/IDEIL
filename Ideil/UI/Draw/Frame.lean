/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Draw.Embed
import Ideil.UI.PxTargets

/-!
# The window's frame

`frame` is the full window as one pure function of the state. It has these parts:

* the cells (`render`);
* with pixel chrome, the composed frame (`PxFrame.screen`: tiles, cards, chrome at their points),
  with the preview of the theme designer embedded in it (`designerEmbed`);
* the tooltip, after the pointer rested.

The GUI shell draws exactly this frame (`IdeilGui.screenOf`), in its loop and in a live resize.

The GUI replays a frame into its stores (`c/ideil_gui_px.c`, `c/ideil_gui_tiles.c`):

* The op store starts at `opStore` ops and `textPool` bytes. It grows to `PxFrame.opMax` ops, and a
  composed frame stays in this limit (`PxFrame.screen`). `storeUse` counts the entries of a frame.
* The tile store holds `tileStore` tiles.

## References

* `docs/design/theme-designer.md`: the compositor.
-/

namespace Ideil.UI.Draw

open Ideil.Term

/-- The ops that the op store of the GUI holds before it grows for the first time (`NOPS` in
`c/ideil_gui_px.c`). The store doubles when a frame must have more, up to `PxFrame.opMax`. -/
def opStore : Nat := 4096

/-- The bytes of text and image paths that the pool of the op store holds before it grows for the
first time. This includes the zero at the end of each string (`NPOOL` in `c/ideil_gui_px.c`). The
pool doubles when a frame must have more, up to `PxFrame.poolMax`. -/
def textPool : Nat := 65536

/-- The canvas tiles the GUI draws per frame (`NTILES` in `c/ideil_gui_tiles.c`). -/
def tileStore : Nat := 64

/-- The frame of the window for `s`, as the GUI shell draws it. It has the cells and, with pixel
chrome, the composed frame with the preview of the designer embedded. After the pointer rested, it
also has the tooltip over all of the other parts. -/
def frame (s : State) (l : Layout := layout s) : Screen :=
  let scr := render s s.cols s.rows
  if s.pxGeom.isNone then scr else
  let scr := PxFrame.screen s scr l (designerEmbeds s l)
  if s.nowMs ≥ s.hoverSince + PxTargets.tooltipDelay then
    { scr with chrome := scr.chrome ++ PxTargets.tooltipOps s l } else scr

/-- The entries a frame's ops take in the op store (`PxFrame.storeUse`). -/
def storeUse (scr : Screen) : Nat := PxFrame.storeUse scr.chrome

/-- The pool bytes that the ops of a frame take: the string of each text op, image op and mask op,
with the zero at its end. -/
def poolBytes (scr : Screen) : Nat :=
  scr.chrome.foldl (init := 0) fun n op =>
    match (ChromeOp.unshift op).2.2 with
    | .text _ _ t .. => n + t.utf8ByteSize + 1
    | .image path .. => n + path.utf8ByteSize + 1
    | .bitmap key .. => n + key.utf8ByteSize + 1
    | _ => n

end Ideil.UI.Draw
