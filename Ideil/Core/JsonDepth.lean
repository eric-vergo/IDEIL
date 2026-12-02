/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# JSON nesting depth

This module is the input limit of IDEiL on how deep the arrays and objects of a JSON text can nest.
IDEiL checks it with one pass over the bytes before a parser runs.

Each JSON file that IDEiL reads from a project or its build products goes through this check, and
through the size limits of its reader. These files are the `.ilean` files of the reference and
symbol indexes, and the manifest and HTML cache of the Verso blueprint. They are also the code-site
cache and `lake-manifest.json`. Thus, IDEiL refuses at once a file that is nested deeper than any
real file, with one message (`refusal`), before a parser runs.

## Main definitions

* `maxDepth`: the deepest nesting that IDEiL reads.
* `depthWithin`: the bytes of a text nest at most that deep.
* `refusal`: the one message for a file over the limit.

## Implementation notes

The scan counts `[` and `{` up, and `]` and `}` down, outside strings. It obeys the escapes of a
string, so a bracket in quotes does not count. It stops at the first level past the limit. Its cost
is one pass over the bytes, and less for a file that it refuses. This module does not judge a text
that is not well formed. The parser refuses it.
-/

namespace Ideil.Core.JsonDepth

/-- The deepest nesting of arrays and objects IDEiL reads from a project's JSON files. The real
ones nest at most about ten deep (a Verso manifest 10, an `.ilean` file 5). -/
def maxDepth : Nat := 512

/-- True if the arrays and objects of the JSON text in the UTF-8 bytes `b` nest at most `limit`
deep. Brackets in strings do not count. -/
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

/-- True if `depthWithin` accepts the text `s`. -/
def textWithin (s : String) (limit : Nat := maxDepth) : Bool := depthWithin s.toUTF8 limit

/-- The one message for a JSON text refused by `depthWithin`. -/
def refusal : String :=
  s!"its arrays and objects are nested more than {maxDepth} levels deep (IDEiL reads at most \
    {maxDepth}): not read"

end Ideil.Core.JsonDepth
