/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Screen

/-!
# Characters of the terminal editor's cells

Properties of `Ideil.Term.Screen.safeChar`, the character a cell of the terminal editor shows for
any character of a buffer, a message or a file name: it is never a control character (C0, DEL,
C1) and never a bidirectional or invisible format character, so no cell can make the terminal act
or reorder the text it shows. That every character reaching the terminal passes through
`safeChar` (`Screen.putStr`, `Ansi.renderUpdates`) is a property of those functions' loops, not
proved here.

## Main statements

* `IdeilProofs.Term.Screen.safeChar_safe`: the character shown is no control and no flagged
  character.
-/

namespace IdeilProofs.Term.Screen

open Ideil.Term

/-- Whatever the character, the one a cell shows for it is not a C0 control, DEL or a C1 control,
and is not one of the bidirectional or invisible characters `Ideil.Core.Invisible` flags. -/
theorem safeChar_safe (ch : Char) :
    let c := Screen.safeChar ch
    0x20 ≤ c.toNat ∧ c.toNat ≠ 0x7f ∧ ¬ (0x80 ≤ c.toNat ∧ c.toNat < 0xa0) ∧
      Ideil.Core.Invisible.isFlagged c = false := by
  sorry

/-- An ordinary character is shown as itself. -/
example : Screen.safeChar 'a' = 'a' := by
  sorry

end IdeilProofs.Term.Screen
