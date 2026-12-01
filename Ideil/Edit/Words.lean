/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Word deletion

The word boundaries are those of `Buffer.wordLeft/wordRight`. Their word class follows Lean
identifiers. A word contains letters of all scripts, digits, `_`, `'`, `!`, `?` and subscripts.
Thus, `h₁` and `α'` are each one word. A run of other symbols is a word of its own.
-/

namespace Ideil.Edit.Words
open Ideil.Core

/-- Deletes from the start of the previous word to the cursor (across the start of a line). -/
def deleteWordLeft (b : Buffer) : Buffer := b.deleteRange b.wordLeft.cur b.cur

/-- Deletes from the cursor to the end of the next word (across the end of a line). -/
def deleteWordRight (b : Buffer) : Buffer := b.deleteRange b.cur b.wordRight.cur

end Ideil.Edit.Words
