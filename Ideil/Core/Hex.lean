/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Hexadecimal digits

The parsers and formatters of hex digits that some parts of IDEiL share. These parts are theme
files, the color picker, Markdown entities, regex escapes, percent-decoding, cache keys and stub
logs.

The **case of the output is set by each caller and must not change**:

* Theme files, the color picker, the GUI palette logs and percent-encoding print upper case
  (`hexByteUpper`, `rgbHexUpper`).
* Cache keys and the `ui …` log lines of the stub print lower case (`hexLower`). The cache keys are
  the mask keys of `TexMath` and the file names of `BlueprintCache`.

Tests compare both forms byte by byte, and both forms name files on disk.
-/

namespace Ideil.Core.Hex

/-- The value of one hex digit (`0-9`, `a-f`, `A-F`), else `none`. -/
def hexVal? (c : Char) : Option Nat :=
  if '0' ≤ c && c ≤ '9' then some (c.toNat - '0'.toNat)
  else if 'a' ≤ c && c ≤ 'f' then some (c.toNat - 'a'.toNat + 10)
  else if 'A' ≤ c && c ≤ 'F' then some (c.toNat - 'A'.toNat + 10)
  else none

/-- True if `c` is a hex digit (either case). -/
def isHexDigit (c : Char) : Bool := (hexVal? c).isSome

/-- The upper-case digit of `n % 16`. -/
def digitUpper (n : Nat) : Char := "0123456789ABCDEF".toList.getD (n % 16) '0'

/-- Two upper-case digits of the byte `v % 256` (`255 ↦ "FF"`, `0x1A0 ↦ "A0"`). -/
def hexByteUpper (v : Nat) : String := String.ofList [digitUpper (v / 16), digitUpper v]

/-- `#RRGGBB` in upper case (each component taken modulo 256). -/
def rgbHexUpper (r g b : Nat) : String := "#" ++ hexByteUpper r ++ hexByteUpper g ++ hexByteUpper b

/-- `n` in lower-case hex (`Nat.toDigits 16`), padded on the left with `0` to `width` digits. The
function does not cut a longer number (`hexLower 0xabc 2 = "abc"`). -/
def hexLower (n : Nat) (width : Nat) : String :=
  let ds := Nat.toDigits 16 n
  String.ofList (List.replicate (width - ds.length) '0' ++ ds)

end Ideil.Core.Hex
