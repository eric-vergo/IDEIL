/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual

/-!
# Titles that are the names of modules

The title of a page of the API reference is the name of a module (`Ideil.Core.Buffer`). A browser
finds no place in such a name where a line can break, so on a phone it breaks the name in the middle
of a word. `Part.breakNames` puts a break opportunity (the HTML element `wbr`, which adds no
character to the text) after each dot inside a name in the titles of a document.

Only the markup of a title changes. Its text (`Part.titleString`), from which Verso makes the title
of the window, the search index and the addresses, stays as it is.
-/

open Verso.Doc
open Verso.Genre Manual

namespace IdeilManual

-- A place where a line can break, without a character.
inline_extension Inline.lineBreakOpportunity where
  traverse _ _ _ := pure none
  toTeX := some fun _ _ _ _ => pure .empty
  toHtml :=
    open Verso.Output.Html in
    some fun _ _ _ _ => pure html%{<wbr/>}

/-- The parts of `s`, each with the dot that ends it, when `s` has a dot between two letters;
otherwise `s` alone. The parts joined are `s`. -/
def dottedParts (s : String) : List String :=
  go s.toList [] []
where
  /-- The parts of the characters that follow, `cur` (reversed) being the part read so far. -/
  go : List Char → List Char → List String → List String
    | a :: '.' :: b :: rest, cur, out =>
      if a.isAlphanum && b.isAlpha then
        go (b :: rest) [] (String.ofList ('.' :: a :: cur).reverse :: out)
      else go ('.' :: b :: rest) (a :: cur) out
    | c :: rest, cur, out => go rest (c :: cur) out
    | [], cur, out => (String.ofList cur.reverse :: out).reverse

#guard dottedParts "Ideil.Core.Buffer" == ["Ideil.", "Core.", "Buffer"]
#guard dottedParts "The window" == ["The window"]
#guard dottedParts "Lean 4.36 and a.b." == ["Lean 4.36 and a.", "b."]

/-- The text of a title with a break opportunity after each dot inside a name. -/
def breakName (s : String) : Inline Manual :=
  match dottedParts s with
  | [_] => .text s
  | parts => .concat ((parts.map .text).intersperse
      (.other Inline.lineBreakOpportunity #[])).toArray

/-- The document `p` with a break opportunity after each dot inside a name in its titles, at every
level. Only plain text of a title changes: text in an emphasis or in code stays as it is. -/
partial def breakNames : Part Manual → Part Manual
  | .mk title titleString metadata content subParts =>
    .mk (title.map fun | .text s => breakName s | i => i) titleString metadata content
      (subParts.map breakNames)

end IdeilManual
