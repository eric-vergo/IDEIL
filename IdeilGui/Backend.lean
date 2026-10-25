import Ideil.Term.Screen
import Ideil.Term.Input

/-!
# GUI backend interface (WP-14)

A backend draws a grid of fixed-size character cells into a window and reports
keys. `IdeilGui.Render` turns a `Screen` (or the diff between two) into calls on
it; `IdeilGui.Stub` records the calls for tests; `IdeilGui.Raylib` is the real
window (macOS, `ideil-gui` only).

The canvas is persistent: cells not redrawn in a frame keep their content, so the
renderer only sends the cells that changed. When the backend loses the canvas
(window resized) `beginFrame` returns `true` and the renderer repaints everything.
-/

namespace IdeilGui

open Ideil.Term

structure Backend where
  /-- Open the window: `cols × rows` cells of `cellW × cellH` pixels. -/
  init : (cols rows cellW cellH : Nat) → (title : String) → IO Unit
  /-- Start a frame. `true`: the canvas was reset, repaint every cell. -/
  beginFrame : IO Bool
  /-- Draw `text` (one codepoint per cell) at (col, row), background included. -/
  drawRun : (col row : Nat) → (text : String) → (style : Style) → IO Unit
  /-- Show the cursor at (col, row) this frame; not calling it hides the cursor. -/
  drawCursor : (col row : Nat) → IO Unit
  /-- Finish the frame and present it. Input is gathered here. -/
  endFrame : IO Unit
  /-- Keys since the last call, in the terminal UI's `Key` vocabulary. -/
  pollEvents : IO (Array Key)
  /-- The user closed the window. -/
  shouldClose : IO Bool
  /-- Current size in cells, `(cols, rows)`. -/
  size : IO (Nat × Nat)
  shutdown : IO Unit

end IdeilGui
