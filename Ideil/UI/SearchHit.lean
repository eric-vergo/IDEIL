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
