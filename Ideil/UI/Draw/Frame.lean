/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Draw.Embed
import Ideil.UI.PxTargets

/-!
# The window's frame

`frame` is the whole window as one pure function of the state: the cells (`render`); with pixel
chrome the composed frame (`PxFrame.screen`: tiles, cards, chrome at their points) with the theme
designer's preview embedded in it (`designerEmbed`); and the tooltip once the pointer rested. The
GUI shell draws exactly this (`IdeilGui.screenOf`), in its loop and in a live resize.

The GUI replays a frame into its stores (`c/ideil_gui_px.c`, `c/ideil_gui_tiles.c`): the op store
starts at `opStore` ops and `textPool` bytes and grows to `PxFrame.opMax` ops, which a composed
frame stays within (`PxFrame.screen`; `storeUse` counts a frame's entries); the tile store holds
`tileStore` tiles.

## References

* `docs/decisions/WP7-TH15-compositor.md`: the compositor.
-/

namespace Ideil.UI.Draw

open Ideil.Term

/-- The ops the GUI's op store holds before it first grows (`NOPS` in `c/ideil_gui_px.c`; it
doubles as a frame needs, up to `PxFrame.opMax`). -/
def opStore : Nat := 4096

/-- The bytes of text and image paths the op store's pool holds before it first grows, a
terminating zero per string included (`NPOOL` in `c/ideil_gui_px.c`; it doubles as a frame
needs, up to `PxFrame.poolMax`). -/
def textPool : Nat := 65536

/-- The canvas tiles the GUI draws per frame (`NTILES` in `c/ideil_gui_tiles.c`). -/
def tileStore : Nat := 64

/-- The window's frame of `s` as the GUI shell draws it: the cells; with pixel chrome the composed
frame with the designer's preview embedded, and the tooltip over everything once the pointer
rested. -/
def frame (s : State) (l : Layout := layout s) : Screen :=
  let scr := render s s.cols s.rows
  if s.pxGeom.isNone then scr else
  let scr := PxFrame.screen s scr l (designerEmbeds s l)
  if s.nowMs ≥ s.hoverSince + PxTargets.tooltipDelay then
    { scr with chrome := scr.chrome ++ PxTargets.tooltipOps s l } else scr

/-- The entries a frame's ops take in the op store (`PxFrame.storeUse`). -/
def storeUse (scr : Screen) : Nat := PxFrame.storeUse scr.chrome

/-- The pool bytes a frame's ops take: each text op's, image op's and mask op's string with its
terminating zero. -/
def poolBytes (scr : Screen) : Nat :=
  scr.chrome.foldl (init := 0) fun n op =>
    match (ChromeOp.unshift op).2.2 with
    | .text _ _ t .. => n + t.utf8ByteSize + 1
    | .image path .. => n + path.utf8ByteSize + 1
    | .bitmap key .. => n + key.utf8ByteSize + 1
    | _ => n

end Ideil.UI.Draw
