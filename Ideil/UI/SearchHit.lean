/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.Buffer

/-!
# Hits of the project search and sorry hits

A match of the project search (`SearchHit`), and a `sorry` found on disk (`SorryHit`). They are on
their own (they use only `Pos`), so that `AppMsg` can carry the answers of the search jobs. `AppMsg`
is below `Ideil.Term.Input`. The rest of the search model is in `Ideil/UI/Search.lean`, and the rest
of the model of the sorry tracker is in `Ideil/UI/Sorries.lean`.
-/

namespace Ideil.UI

open Ideil.Core

/-- The identity and text revision of an editor included in a search. -/
structure SearchTab where
  /-- Absolute path, a display name only for an untitled tab. -/
  path : System.FilePath
  /-- Physical group, zero on the left. -/
  group : Nat
  /-- Tab index in the group. -/
  index : Nat
  /-- Stable tab identity. -/
  uid : Nat
  /-- Text generation. -/
  gen : Nat
  /-- An untitled tab has no disk path. -/
  untitled : Bool
  /-- The tab cannot be edited. -/
  readOnly : Bool
  deriving Repr, BEq, Inhabited

/-- The name of the group that contains this version. -/
def SearchTab.side (t : SearchTab) : String := if t.group == 0 then "Left" else "Right"

/-- The immutable text of a tab when the search starts. -/
structure SearchBuffer where
  /-- The tab and its generation. -/
  tab : SearchTab
  /-- Text for the search job. -/
  lines : Array String
  /-- This is the clean blank tab that a split group can replace in place. -/
  blank : Bool := false
  deriving Repr, Inhabited

/-- Counts for a finished search, independent of the preview size. -/
structure SearchSummary where
  /-- All matches found, including matches outside the preview. -/
  count : Nat
  /-- Why the search could have missed matches. -/
  gaps : Array String := #[]
  /-- Versions that disagree, including versions with zero matches. -/
  conflicts : Array (SearchTab × Nat) := #[]
  /-- Disk paths with matches that share a file and cannot be changed independently. -/
  aliases : Array (System.FilePath × System.FilePath) := #[]
  deriving Repr, BEq, Inhabited

/-- A match of the search query. It has these values:

* the file (absolute);
* where the match starts (codepoint column), and its length in codepoints;
* the whole line on which it is. This is the panel row. A disk replace makes sure that the line is
  still this text before it changes it. -/
structure SearchHit where
  /-- The file, absolute. -/
  path : System.FilePath
  /-- Where the match starts: 0-based line, 0-based codepoint column. -/
  pos : Pos
  /-- The length of the match in codepoints. -/
  len : Nat
  /-- The whole line on which the match is. -/
  text : String
  /-- All tabs with this text at this location. An empty list identifies a disk source. -/
  tabs : Array SearchTab := #[]
  /-- A tab for the same file has different text. -/
  conflict : Bool := false
  /-- All matches in this version, including those beyond the preview. -/
  sourceCount : Nat := 0
deriving Repr, BEq, Inhabited

/-- A file of a replace in which IDEiL did not replace some of the matches that it planned to
replace. It has the file (absolute), how many matches it did not replace (`missed`), how many
matches of the file the replace planned (`planned`), and the reason. `missed < planned` when IDEiL
replaced the other matches of the file. -/
structure NotReplaced where
  /-- The file, absolute. -/
  path : System.FilePath
  /-- The matches of the file that IDEiL did not replace. -/
  missed : Nat
  /-- The matches of the file that the replace planned. -/
  planned : Nat
  /-- Why IDEiL did not replace them (for example `read-only`). -/
  why : String
deriving Repr, BEq, Inhabited

end Ideil.UI

namespace Ideil.UI

/-- A `sorry` found on disk (`Ideil.Project.Search.sorryHits`). It has the file (absolute), its
0-based line and codepoint column, and the text of the line. It also has the name of the declaration
around it (`Sorries.declBefore`), or `""` when there is none. The rows of the tracker scan an open
buffer again instead, so a stale disk hit never shows. -/
structure SorryHit where
  /-- The file, absolute. -/
  path : System.FilePath
  /-- The 0-based line. -/
  line : Nat
  /-- The 0-based codepoint column of `sorry`. -/
  col : Nat
  /-- The text of the line. -/
  text : String
  /-- The name of the declaration around the `sorry`, or `""` when there is none. -/
  decl : String := ""
deriving Repr, BEq, Inhabited

end Ideil.UI
