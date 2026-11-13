/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# The text buffer

Properties of `Ideil.Core.Buffer`'s position clamping: a clamped position lies on a line of the
buffer, and clamping is idempotent. Both take as a hypothesis that the buffer has at least one
line, as the default buffer and `Buffer.ofString` give; that every edit keeps it is not proved
here.

## Main statements

* `IdeilProofs.Core.Buffer.clamp_line_lt`: a clamped position is on an existing line.
* `IdeilProofs.Core.Buffer.clamp_clamp`: clamping twice is clamping once.
-/

namespace IdeilProofs.Core.Buffer

open Ideil.Core

/-- A clamped position is on a line of the buffer (given the buffer's invariant). -/
theorem clamp_line_lt (b : Buffer) (p : Pos) (h : b.lines.size ≥ 1) :
    (b.clamp p).line < b.lineCount := by
  simp only [Buffer.clamp, Buffer.lineCount]
  omega

/-- Clamping twice is clamping once. -/
theorem clamp_clamp (b : Buffer) (p : Pos) (h : b.lines.size ≥ 1) :
    b.clamp (b.clamp p) = b.clamp p := by
  simp only [Buffer.clamp, Buffer.lineCount]
  have : min (min p.line (b.lines.size - 1)) (b.lines.size - 1) =
      min p.line (b.lines.size - 1) := by
    omega
  simp only [this]
  congr 1
  omega

end IdeilProofs.Core.Buffer
