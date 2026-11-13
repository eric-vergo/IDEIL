/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.ColorQuery

/-!
# The terminal's colour answers

Properties of `Ideil.Term.ColorQuery`, the strict reading of the terminal's answers to IDEiL's
colour queries (the answers are untrusted input): an accepted answer names one of the 18 store
entries and comes from a body of at most `maxBody` bytes. That an answer is never typed into the
editor is a property of the input decoder's OSC arm (`Ideil.Term.Input`), not proved here.

## Main statements

* `IdeilProofs.Term.ColorQuery.reply_color_bounds`: an accepted answer's entry is below
  `entries` and its body at most `maxBody` bytes.
-/

namespace IdeilProofs.Term.ColorQuery

open Ideil.Term.ColorQuery

/-- An answer `reply` accepts names a store entry below `entries` (18: the foreground, the
background and the 16 palette entries) and was read from a body of at most `maxBody` bytes. -/
theorem reply_color_bounds (body : List UInt8) (i : Nat) (w : UInt32)
    (h : reply body = .color i w) : i < entries ∧ body.length ≤ maxBody := by
  sorry

end IdeilProofs.Term.ColorQuery
