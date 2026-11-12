/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Word deletion (WP2-P2b)

Word boundaries are `Buffer.wordLeft/wordRight` (WP2-C), whose word class follows Lean
identifiers: letters of any script, digits, `_`, `'`, `!`, `?` and subscripts, so `h₁` and
`α'` are one word each; a run of other symbols is a word of its own.
-/

namespace Ideil.Edit.Words
open Ideil.Core

/-- Delete from the start of the previous word to the cursor (across a line start). -/
def deleteWordLeft (b : Buffer) : Buffer := b.deleteRange b.wordLeft.cur b.cur

/-- Delete from the cursor to the end of the next word (across a line end). -/
def deleteWordRight (b : Buffer) : Buffer := b.deleteRange b.cur b.wordRight.cur

end Ideil.Edit.Words
