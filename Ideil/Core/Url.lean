/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Hex

/-!
# URL text (round 6 B2)

Percent-decoding, shared by the in-process site server (`Project/Serve.lean`, request paths) and
the Markdown preview's relative links (`RunMarkdown.followLink`, which before round 6 B2 replaced
only `%20`; owner decision Q6).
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

end Ideil.Core.Url
