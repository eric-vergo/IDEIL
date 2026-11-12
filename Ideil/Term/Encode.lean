/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Input
import Ideil.Term.Vt

/-!
# Key encoder for the integrated terminal (WP3-T1)

The inverse of `Ideil.Term.Input`: a decoded `Key` with its `Mods` back to the bytes an xterm
would send to the program on the pty. Pure. `TermModes` (DECCKM, bracketed paste) is the
emulator's (`Ideil.Term.Vt`).

Conventions (xterm, `modifyCursorKeys` default): the modifier parameter is
`1 + shift + 2·alt + 4·ctrl`; keys with a CSI form carry Alt in the parameter, the others get an
`ESC` prefix. `Mods.cmd` is ignored (the GUI handles Cmd chords before the terminal sees them).
-/

namespace Ideil.Term
namespace Encode

/-- xterm modifier parameter (1 = none). -/
def modParam (m : Mods) : Nat :=
  1 + (if m.shift then 1 else 0) + (if m.alt then 2 else 0) + (if m.ctrl then 4 else 0)

private def bytes (s : String) : ByteArray := s.toUTF8
private def esc : String := "\x1b"
private def csi : String := "\x1b["

/-- The C0 byte for Ctrl + `c`: letters, Space and `[ \ ] ^ / _`. -/
def ctrlByte (c : Char) : Option UInt8 :=
  let c := c.toLower
  if 'a' ≤ c && c ≤ 'z' then some (c.toNat - 0x60).toUInt8
  else match c with
    | ' ' => some 0x00
    | '[' => some 0x1b
    | '\\' => some 0x1c
    | ']' => some 0x1d
    | '^' => some 0x1e
    | '/' | '_' => some 0x1f
    | _ => none

/-- `ESC` prefix for Alt. -/
private def altPrefix (m : Mods) (b : ByteArray) : ByteArray :=
  if m.alt && !b.isEmpty then bytes esc ++ b else b

/-- `CSI final` or, with modifiers, `CSI 1 ; m final`; unmodified with `ss3`, `ESC O final`. -/
private def cursorKey (final : Char) (m : Mods) (ss3 : Bool) : ByteArray :=
  let p := modParam m
  if p > 1 then bytes s!"{csi}1;{p}{final}"
  else if ss3 then bytes s!"{esc}O{final}" else bytes s!"{csi}{final}"

/-- `CSI n ~` or `CSI n ; m ~`. -/
private def tildeKey (n : Nat) (m : Mods) : ByteArray :=
  let p := modParam m
  if p > 1 then bytes s!"{csi}{n};{p}~" else bytes s!"{csi}{n}~"

/-- Text pasted into the terminal: wrapped in `CSI 200~` … `CSI 201~` under bracketed paste
(an end marker inside the text is removed, so the paste cannot end itself early); otherwise each
`\n` becomes `\r`, which is what Enter sends. -/
def paste (text : String) (modes : TermModes) : ByteArray :=
  if modes.bracketedPaste then
    bytes s!"{csi}200~{(text.replace s!"{csi}201~" "")}{csi}201~"
  else bytes ((text.replace "\r\n" "\r").replace "\n" "\r")

/-- The bytes for key `k` with modifiers `m`; empty when the key has no encoding. -/
def key (k : Key) (m : Mods) (modes : TermModes := {}) : ByteArray :=
  match k with
  | .char c =>
    if m.ctrl then
      match ctrlByte c with
      | some b => altPrefix m ⟨#[b]⟩
      | none => altPrefix m (bytes (String.singleton c))
    else altPrefix m (bytes (String.singleton c))
  | .ctrl c => match ctrlByte c with
    | some b => altPrefix m ⟨#[b]⟩
    | none => .empty
  | .enter => altPrefix m (bytes "\r")
  | .tab => if m.shift then bytes s!"{csi}Z" else altPrefix m (bytes "\t")
  | .backspace => altPrefix m ⟨#[if m.ctrl then 0x08 else 0x7f]⟩
  | .esc => altPrefix m (bytes esc)
  | .delete => tildeKey 3 m
  | .insert => tildeKey 2 m
  | .pageUp => tildeKey 5 m
  | .pageDown => tildeKey 6 m
  | .up => cursorKey 'A' m modes.appCursor
  | .down => cursorKey 'B' m modes.appCursor
  | .right => cursorKey 'C' m modes.appCursor
  | .left => cursorKey 'D' m modes.appCursor
  | .home => cursorKey 'H' m modes.appCursor
  | .endKey => cursorKey 'F' m modes.appCursor
  | .ctrlHome => cursorKey 'H' { m with ctrl := true } false
  | .ctrlEnd => cursorKey 'F' { m with ctrl := true } false
  | .fn n =>
    if 1 ≤ n && n ≤ 4 then
      let f := "PQRS".toList[n - 1]!
      if modParam m > 1 then bytes s!"{csi}1;{modParam m}{f}" else bytes s!"{esc}O{f}"
    else match [15, 17, 18, 19, 20, 21, 23, 24][n - 5]? with
      | some code => if 5 ≤ n then tildeKey code m else .empty
      | none => .empty
  | .paste text => paste text modes
  | .unknown => .empty

end Encode
end Ideil.Term
