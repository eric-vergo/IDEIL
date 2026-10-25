import Ideil.Term.Screen
import Ideil.Term.Input

/-!
# GUI backend interface (WP-14)

A backend draws a grid of fixed-size character cells into a window and reports
keys and mouse events, and gives access to the clipboard and the window title. `IdeilGui.Render` turns a `Screen` (or the diff between two) into calls on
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
  /-- The user clicked the window's close button (edge-triggered: once per click). -/
  shouldClose : IO Bool
  /-- Current size in cells, `(cols, rows)`. -/
  size : IO (Nat × Nat)
  shutdown : IO Unit
  /-- Keys since the last call, with modifiers. What the loop reads. -/
  pollInput : IO (Array Event) := do return (← pollEvents).map (Event.key · {})
  /-- Mouse events since the last call, in cells. -/
  pollMouse : IO (Array Mouse) := pure #[]
  /-- The system clipboard; `none` when empty or unavailable. -/
  getClipboard : IO (Option String) := pure none
  setClipboard : String → IO Unit := fun _ => pure ()
  /-- Window title. -/
  setTitle : String → IO Unit := fun _ => pure ()

end IdeilGui
