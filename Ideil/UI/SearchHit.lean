/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Project-wide search and sorry hits

A match of the project search (`SearchHit`) and a `sorry` found on disk (`SorryHit`). On their own
(they only need `Pos`) so that `AppMsg`, which sits below `Ideil.Term.Input`, can carry the search
jobs' answers; the rest of the search model is `Ideil/UI/Search.lean`, the sorry tracker's is
`Ideil/UI/Sorries.lean`.
-/

namespace Ideil.UI

open Ideil.Core

/-- A match of the search query: the file (absolute), where it starts (codepoint column), its
length in codepoints, and the whole line it is on (the panel row; a disk replace checks the line
is still this text before it changes it). -/
structure SearchHit where
  /-- The file, absolute. -/
  path : System.FilePath
  /-- Where the match starts: 0-based line, 0-based codepoint column. -/
  pos : Pos
  /-- The match's length in codepoints. -/
  len : Nat
  /-- The whole line the match is on. -/
  text : String
deriving Repr, BEq, Inhabited

end Ideil.UI

namespace Ideil.UI

/-- A `sorry` found on disk (`Ideil.Project.Search.sorryHits`): the file (absolute),
its 0-based line and codepoint column, the line's text, and the enclosing declaration's name
(`Sorries.declBefore`; `""` when none). The tracker's rows re-scan an open buffer instead, so a
stale disk hit is never shown. -/
structure SorryHit where
  /-- The file, absolute. -/
  path : System.FilePath
  /-- The 0-based line. -/
  line : Nat
  /-- The 0-based codepoint column of `sorry`. -/
  col : Nat
  /-- The line's text. -/
  text : String
  /-- The enclosing declaration's name; `""` when there is none. -/
  decl : String := ""
deriving Repr, BEq, Inhabited

end Ideil.UI
