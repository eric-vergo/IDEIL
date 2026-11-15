/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.LongLine

/-!
# The frame that shows an opened file

M5's text figure is the frame after Go to File's Enter: the file's text read (`AppMsg.fileRead`)
and its first frame. `IDEIL_OPEN_BENCH=<path>` prints that frame's phases for the file at `path`,
opened twice (a new tab, then the tab closed and the file opened again).
-/

namespace OpenFrame

open Ideil.Core Ideil.UI
open LargeFileKeys (Phases)

/-- The frame that adopts the text of `path` (read here) on the pixel GUI state, then the same
after the tab is closed and the file read again: the two frames' phases. -/
def opens (path : String) : IO (Phases × Phases) := do
  let text ← IO.FS.readFile path
  let s := V1Pixel.guiPx 1440 900 (m := { icons := true })
  let s := (s.withChrome (some "on")).prepareFrame
  let (s1, p1) ← LongLine.frameWith s (s.nowMs + 1000) fun _ => #[.app (.fileRead path (some text))]
  let (s2, _) ← LongLine.frameWith s1 (s1.nowMs + 1060) fun _ => #[]
  let (s3, _) ← IO.lazyPure fun _ => run1 s2 .closeTab
  let (_, p2) ← LongLine.frameWith s3 (s3.nowMs + 1120) fun _ => #[.app (.fileRead path (some text))]
  return (p1, p2)
where
  /-- One command run on the state. -/
  run1 (s : State) (c : Cmd') : State × Unit := ((R6B5aHit.run1 s c), ())

end OpenFrame
