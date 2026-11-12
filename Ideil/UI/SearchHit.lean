/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# A project-wide search hit (WP3-U5)

On its own (it only needs `Pos`) so that `AppMsg`, which sits below `Ideil.Term.Input`, can carry
the search job's answer; the rest of the search model is `Ideil/UI/Search.lean`.
-/

namespace Ideil.UI

open Ideil.Core

/-- A match of the search query: the file (absolute), where it starts (codepoint column), its
length in codepoints, and the whole line it is on (the panel row; a disk replace checks the line
is still this text before it changes it). -/
structure SearchHit where
  path : System.FilePath
  pos : Pos
  len : Nat
  text : String
deriving Repr, BEq, Inhabited

end Ideil.UI

namespace Ideil.UI

/-- Round 4 B5: a `sorry` found on disk (`Ideil.Project.Search.sorryHits`): the file (absolute),
its 0-based line and codepoint column, the line's text, and the enclosing declaration's name
(`Sorries.declBefore`; `""` when none). The tracker's rows re-scan an open buffer instead, so a
stale disk hit is never shown. -/
structure SorryHit where
  path : System.FilePath
  line : Nat
  col : Nat
  text : String
  decl : String := ""
deriving Repr, BEq, Inhabited

end Ideil.UI
