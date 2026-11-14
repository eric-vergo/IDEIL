/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# JSON nesting depth

IDEiL's own input cap on how deeply the arrays and objects of a JSON text may nest, checked by one
pass over its bytes before any parser runs. Every JSON file IDEiL reads from a project or its build
products (the `.ilean` files of the reference and symbol indexes, the Verso blueprint's manifest
and HTML cache, the code-site cache, `lake-manifest.json`) goes through it beside the size caps its
reader has, so a file nested deeper than any real one is refused at once with one message
(`refusal`) instead of being handed to a recursive parser.

## Main definitions

* `maxDepth`: the deepest nesting read.
* `depthWithin`: whether a text's bytes nest at most that deep.
* `refusal`: the one message for a file over the cap.

## Implementation notes

The scan counts `[` and `{` up and `]` and `}` down outside strings (a string's escapes are
honoured, so a quoted bracket does not count), and stops at the first level past the cap: its cost
is one pass over the bytes, and less for a file it refuses. A malformed text is not judged here; the
parser refuses it.
-/

namespace Ideil.Core.JsonDepth

/-- The deepest nesting of arrays and objects IDEiL reads from a project's JSON files. The real
ones nest at most about ten deep (a Verso manifest 10, an `.ilean` file 5). -/
def maxDepth : Nat := 512

/-- Whether the arrays and objects of the JSON text with UTF-8 bytes `b` nest at most `limit`
deep (brackets inside strings do not count). -/
def depthWithin (b : ByteArray) (limit : Nat := maxDepth) : Bool := Id.run do
  let mut depth := 0
  let mut inStr := false
  let mut esc := false
  for h : i in [0:b.size] do
    let c := b[i]
    if inStr then
      if esc then esc := false
      else if c == 92 then esc := true  -- a backslash
      else if c == 34 then inStr := false  -- a quote
    else if c == 34 then inStr := true
    else if c == 91 || c == 123 then  -- `[`, `{`
      depth := depth + 1
      if depth > limit then return false
    else if c == 93 || c == 125 then depth := depth - 1  -- `]`, `}` (at least 0)
  return true

/-- `depthWithin` of the text `s`. -/
def textWithin (s : String) (limit : Nat := maxDepth) : Bool := depthWithin s.toUTF8 limit

/-- The one message for a JSON text refused by `depthWithin`. -/
def refusal : String :=
  s!"its arrays and objects are nested more than {maxDepth} levels deep (IDEiL reads at most \
    {maxDepth}): not read"

end Ideil.Core.JsonDepth
