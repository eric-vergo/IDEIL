/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# The rules of the display link's pace

The numbers by which the display link paces the frames. `IdeilGui.Native.rlPaceLink` gives them to
the native side (`c/ideil_gui_refresh.c`) once, before the link starts; the native side only applies
them. See `docs/design/frame-pacing.md`, "The pace".

## Main definitions

* `Rules`: the pause count, the window of the phase and the cap of the wait, with their defaults.
-/

namespace IdeilGui.Pace

/-- The rules of the display link's pace. The defaults are the rules of the app. -/
structure Rules where
  /-- The link stops at a tick when no frame waited for a refresh in the last `pause` refreshes,
  and the next wait of a frame starts it again. A loop that draws a frame at each refresh waits at
  each refresh, so two refreshes without a wait mean that the loop stopped drawing. The count is
  at least 1: with 0 the tick's two looks (at the last wait, then at the stop flag) would not cover
  a wait that runs between them, so `Rules.words` raises 0 to 1. -/
  pause : Nat := 2
  /-- A frame's wait ends at the phase of the last tick when that tick came in the last `window`
  refreshes: a critical timer at the tick's time plus whole periods. When the last tick is older
  (the link stopped), the wait is for the next tick. -/
  window : Nat := 4
  /-- The longest wait for the tick of a link that starts again, in thousandths of a refresh.
  A link that starts again ticks within one refresh; 1500 allows half a refresh more, and a link
  that does not tick (an occluded window, a display that went away) costs a frame at most one and a
  half refreshes. -/
  capPermille : Nat := 1500
  deriving Repr, Inhabited

/-- The three numbers in the order of the native call (`pause`, `window`, `capPermille`), each
clamped to a `UInt32`; `pause` is at least 1, so `{ pause := 0 }` gives the words of
`{ pause := 1 }`. -/
def Rules.words (r : Rules) : UInt32 × UInt32 × UInt32 :=
  let w (n : Nat) : UInt32 := (min n UInt32.size.pred).toUInt32
  (w (max 1 r.pause), w r.window, w r.capPermille)

end IdeilGui.Pace
