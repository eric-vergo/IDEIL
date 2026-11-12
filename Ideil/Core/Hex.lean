/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Hexadecimal digits

One home (round 6 B2) for the hex-digit parsers and formatters that theme files, the colour
picker, Markdown entities, regex escapes, percent-decoding, cache keys and stub logs each used
to carry.

Output **case is per caller and must not change**: theme files, the colour picker, GUI palette
logs and percent-encoding print upper case (`hexByteUpper`, `rgbHexUpper`); cache keys
(`MathImg.key`, `BlueprintCache` file names) and the stub's `ui …` log lines print lower case
(`hexLower`). Both are compared byte-wise by tests and name files on disk.
-/

namespace Ideil.Core.Hex

/-- The value of one hex digit (`0-9`, `a-f`, `A-F`), else `none`. -/
def hexVal? (c : Char) : Option Nat :=
  if '0' ≤ c && c ≤ '9' then some (c.toNat - '0'.toNat)
  else if 'a' ≤ c && c ≤ 'f' then some (c.toNat - 'a'.toNat + 10)
  else if 'A' ≤ c && c ≤ 'F' then some (c.toNat - 'A'.toNat + 10)
  else none

/-- `c` is a hex digit (either case). -/
def isHexDigit (c : Char) : Bool := (hexVal? c).isSome

/-- The upper-case digit of `n % 16`. -/
def digitUpper (n : Nat) : Char := "0123456789ABCDEF".toList.getD (n % 16) '0'

/-- Two upper-case digits of the byte `v % 256` (`255 ↦ "FF"`, `0x1A0 ↦ "A0"`). -/
def hexByteUpper (v : Nat) : String := String.ofList [digitUpper (v / 16), digitUpper v]

/-- `#RRGGBB` in upper case (each component taken modulo 256). -/
def rgbHexUpper (r g b : Nat) : String := "#" ++ hexByteUpper r ++ hexByteUpper g ++ hexByteUpper b

/-- `n` in lower-case hex (`Nat.toDigits 16`), left-padded with `0` to `width` digits; a longer
number is not cut (`hexLower 0xabc 2 = "abc"`). -/
def hexLower (n : Nat) (width : Nat) : String :=
  let ds := Nat.toDigits 16 n
  String.ofList (List.replicate (width - ds.length) '0' ++ ds)

end Ideil.Core.Hex
