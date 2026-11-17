/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# The glyphs rasterised after the first frame

The GUI's loop asks its backend once, right after the first frame, to rasterise the editor's
common glyphs (`IdeilGui.warmGlyphSet`, `Backend.warmGlyphs`), so the first frame of the first file
opened draws from the atlas instead of rasterising each glyph (the parity runner's text figure:
the frame after Go to File's Enter took about 20 ms more in the hidden GUI before).
-/

namespace GlyphWarm

open IdeilGui
open LeanTests.Support (Check withTempDir)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := withTempDir fun tmp => do
  IO.FS.writeFile (tmp / "w.lean") "theorem t : ∀ n : ℕ, n ≤ n + 1 := by simp\n"
  let r ← Stub.new 80 24
  let polls ← IO.mkRef 0
  -- three frames, then the window closes
  let b := { Stub.backend r with
    shouldClose := polls.modifyGet fun n => (n ≥ 3, n + 1) }
  discard <| IdeilGui.run b #[tmp / "w.lean"]
  let log ← Stub.take r
  let warms := log.filter (·.startsWith "warm ")
  let firstEnd := log.findIdx? (· == "end")
  let firstWarm := log.findIdx? (·.startsWith "warm ")
  check "glyph warm-up: asked once, right after the first frame"
    (warms == #[s!"warm {warmGlyphSet.length}"] &&
      (match firstEnd, firstWarm with | some e, some w => e < w | _, _ => false)) s!"{warms}"
  -- a Mathlib file's symbols (those of RokickiConstant/PartialSums.lean) and printable ASCII
  let need := "·δσ‖₀ₖℂℕℚℝℤ←→↦∀∃∈∉∑∩∫≠≤⟨⟩𝓝".toList ++ (List.range 94).map (Char.ofNat <| · + 33)
  let missing := need.filter (!warmGlyphSet.contains ·)
  check "glyph warm-up: the set holds printable ASCII and a Mathlib file's symbols" missing.isEmpty
    s!"{missing}"

end GlyphWarm
