/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Encode

/-!
# What a paste into the terminal may send to the shell

The oracle of the terminal's paste (`Ideil.Term.Encode.paste`), shared by the stub suite's unit
`LeanTests.TerminalUntrustedText.paste` and the fuzz target `paste-controls`. Its reference reading
of the pasted text is written here again, apart from the encoder: each `ESC` (U+001B) becomes the
picture `␛` (U+241B), each C1 control (U+0080 to U+009F) is left out, and every other character
stays. For any pasted text:

* with bracketed paste on, the bytes are `CSI 200~`, the reference text and `CSI 201~`. So they
  hold an `ESC` only at the first byte and in the final end marker, and that end marker is the
  only one;
* the input decoder of IDEiL reads those bytes back as exactly one paste of the reference text;
* with bracketed paste off, the bytes are the reference text with each `\r\n` and `\n` as `\r`,
  and they hold no `ESC`;
* in both modes the bytes hold no C1 control (its UTF-8 form: the byte `0xc2`, then a byte from
  `0x80` to `0x9f`).
-/

namespace LeanTests.Support.PasteOracle

open Ideil.Term

/-- The pasted text as the shell must get it (the reference reading of the module docstring). -/
def reference (text : String) : String :=
  String.ofList (text.toList.filterMap fun c =>
    if c.toNat == 0x1b then some '␛'
    else if 0x80 ≤ c.toNat && c.toNat ≤ 0x9f then none
    else some c)

/-- The offsets of the byte `x` in `b`, in order. -/
def offsetsOf (b : ByteArray) (x : UInt8) : List Nat :=
  (List.range b.size).filter (b[·]! == x)

/-- The offsets at which the bytes `pat` (not empty) begin in `b`, in order. -/
def matchesAt (b pat : ByteArray) : List Nat :=
  (List.range b.size).filter fun i =>
    i + pat.size ≤ b.size && (List.range pat.size).all fun k => b[i + k]! == pat[k]!

/-- True if `b` holds the UTF-8 form of a C1 control: the byte `0xc2`, then a byte from `0x80` to
`0x9f`. -/
def hasC1 (b : ByteArray) : Bool :=
  (List.range b.size).any fun i => b[i]! == 0xc2 && i + 1 < b.size &&
    0x80 ≤ b[i + 1]! && b[i + 1]! ≤ 0x9f

/-- The end marker of a bracketed paste, `CSI 201~`. -/
def endMarker : ByteArray := "\x1b[201~".toUTF8

/-- The first way the bytes that the terminal sends for a paste of `text` break a rule of the
module docstring, or `none`. -/
def fault? (text : String) : Option String :=
  let ref := reference text
  let br := Encode.paste text { bracketedPaste := true }
  let plain := Encode.paste text {}
  let ends := matchesAt br endMarker
  let escs := offsetsOf br 0x1b
  let back := Input.decodeAllEv true br.toList
  if ends != [br.size - endMarker.size] then
    some s!"bracketed: end markers at {ends} of {br.size} bytes"
  else if escs != [0, br.size - endMarker.size] then
    some s!"bracketed: ESC at {escs} of {br.size} bytes"
  else if !(offsetsOf plain 0x1b).isEmpty then
    some s!"not bracketed: ESC at {offsetsOf plain 0x1b}"
  else if hasC1 br || hasC1 plain then
    some "a C1 control is sent"
  else if br != ("\x1b[200~" ++ ref ++ "\x1b[201~").toUTF8 then
    some s!"bracketed: the bytes differ from the reference {ref.quote}"
  else if back.1 != #[.key (.paste ref)] || !back.2.isEmpty then
    some s!"bracketed: decoded as {back.1.size} events"
  else if plain != ((ref.replace "\r\n" "\r").replace "\n" "\r").toUTF8 then
    some s!"not bracketed: the bytes differ from the reference {ref.quote}"
  else none

end LeanTests.Support.PasteOracle
