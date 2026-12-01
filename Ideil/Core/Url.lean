/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Hex

/-!
# URL text

Percent-decoding, shared by the in-process site server (`Project/Serve.lean`, request paths) and
the Markdown preview's relative links (`RunMarkdown.followLink`); percent-encoding, for the
links a book's build writes (`Project/BookLinks.lean`).
-/

namespace Ideil.Core.Url

/-- Percent-decoding (`%HH` as bytes, then UTF-8; `+` is not a space); `none` when malformed
(`%` without two hex digits) or not UTF-8. -/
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

/-- Percent-encoding of `s` (its UTF-8 bytes): the unreserved characters of RFC 3986 (ASCII
letters, digits, `-`, `.`, `_`, `~`) as they are, every other byte as `%HH` (upper-case hex), so
the result is safe in a URL path, a fragment and an HTML attribute. -/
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
