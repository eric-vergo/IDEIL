/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Hex

/-!
# URL text

This module has these functions:

* percent-decoding, which the site server in the process (`Project/Serve.lean`, request paths) and
  the relative links of the Markdown preview (`RunMarkdown.followLink`) share;
* percent-encoding, for the links that the build of a book writes (`Project/BookLinks.lean`).
-/

namespace Ideil.Core.Url

/-- Percent-decoding (`%HH` as bytes, then UTF-8, and `+` is not a space). The result is `none` when
the text is not well formed (`%` without two hex digits) or is not UTF-8. -/
def percentDecode (s : String) : Option String := Id.run do
  let cs := s.toList.toArray
  let mut out : ByteArray := .empty
  let mut i := 0
  while i < cs.size do
    let c := cs[i]!
    if c == '%' then
      match (cs[i+1]?.bind Hex.hexVal?), (cs[i+2]?.bind Hex.hexVal?) with
      | some a, some b => out := out.push (a * 16 + b).toUInt8; i := i + 3
      | _, _ => return none
    else
      out := out ++ (String.singleton c).toUTF8
      i := i + 1
  return String.fromUTF8? out

/-- The percent-encoding of `s` (its UTF-8 bytes). The unreserved characters of RFC 3986 (ASCII
letters, digits, `-`, `.`, `_`, `~`) stay as they are. Each other byte becomes `%HH` (upper-case
hex). Thus, the result is safe in a URL path, a fragment and an HTML attribute. -/
def percentEncode (s : String) : String := Id.run do
  let mut out := ""
  for b in s.toUTF8 do
    let c := Char.ofNat b.toNat
    if c.isAlphanum || c == '-' || c == '.' || c == '_' || c == '~' then
      out := out.push c
    else
      out := out ++ "%" ++ Hex.hexByteUpper b.toNat
  return out

end Ideil.Core.Url
