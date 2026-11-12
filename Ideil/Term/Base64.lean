/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Base64 (RFC 4648, with padding)

For the OSC 52 clipboard sequence, which carries the text base64-encoded.
-/

namespace Ideil.Term.Base64

/-- The 64 digits of the standard base64 alphabet, in order. -/
def alphabet : String := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

/-- Encode bytes as base64 text. -/
def encode (bs : ByteArray) : String := Id.run do
  let tbl := alphabet.toList.toArray
  let at_ (n : Nat) : Char := tbl.getD (n % 64) 'A'
  let mut out := ""
  let n := bs.size
  let mut i := 0
  while i + 2 < n do
    let v := bs[i]!.toNat * 65536 + bs[i+1]!.toNat * 256 + bs[i+2]!.toNat
    out := ((out.push (at_ (v / 262144))).push (at_ (v / 4096))).push (at_ (v / 64)) |>.push (at_ v)
    i := i + 3
  if n - i == 1 then
    let v := bs[i]!.toNat * 65536
    out := (out.push (at_ (v / 262144))).push (at_ (v / 4096)) ++ "=="
  else if n - i == 2 then
    let v := bs[i]!.toNat * 65536 + bs[i+1]!.toNat * 256
    out := ((out.push (at_ (v / 262144))).push (at_ (v / 4096))).push (at_ (v / 64)) ++ "="
  return out

end Ideil.Term.Base64
