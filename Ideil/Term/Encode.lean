/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Input
import Ideil.Term.Vt

/-!
# Key encoder for the integrated terminal

The inverse of `Ideil.Term.Input`. It changes a decoded `Key` with its `Mods` back to the bytes that
an xterm sends to the program on the pty. The module is pure. `TermModes` (DECCKM, bracketed paste)
belongs to the emulator (`Ideil.Term.Vt`).

The conventions are those of xterm with the default `modifyCursorKeys`. The modifier parameter is
`1 + shift + 2·alt + 4·ctrl`. Keys with a CSI form carry Alt in the parameter, and the other keys
get an `ESC` prefix. The encoder ignores `Mods.cmd`, because the GUI handles Cmd chords before the
terminal sees them.

Pasted text is not IDEiL's text: it reaches the program with no `ESC` and no C1 control in it,
and under bracketed paste with no other C0 control but a tab and the line ends and no DEL
(`pasteChar?`, `pasteText`), so it cannot end a bracketed paste, send an escape sequence or make
the line discipline send a signal.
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

/-- `CSI final`, or `CSI 1 ; m final` with modifiers. Without modifiers and with `ss3`, the result
is `ESC O final`. -/
private def cursorKey (final : Char) (m : Mods) (ss3 : Bool) : ByteArray :=
  let p := modParam m
  if p > 1 then bytes s!"{csi}1;{p}{final}"
  else if ss3 then bytes s!"{esc}O{final}" else bytes s!"{csi}{final}"

/-- `CSI n ~` or `CSI n ; m ~`. -/
private def tildeKey (n : Nat) (m : Mods) : ByteArray :=
  let p := modParam m
  if p > 1 then bytes s!"{csi}{n};{p}~" else bytes s!"{csi}{n}~"

/-- What a paste sends for the character `c` of the pasted text, under bracketed paste when
`bracketed` (`none`: nothing). In both modes a C1 control (U+0080 to U+009F), which a terminal can
read as an escape sequence of its own (U+009B is `CSI`), is removed, and `ESC` (U+001B), which
begins every escape sequence (the end marker `CSI 201~` of a bracketed paste among them), becomes
its control picture `␛` (`Ideil.Core.Invisible.controlShown`). Under bracketed paste each other C0
control but a tab, a line feed and a carriage return also becomes its picture (U+2400 plus its
code), and DEL becomes `␡`: the pty's line discipline turns Ctrl-C, Ctrl-\ and Ctrl-Z into signals
and drops its input, which would end the paste early, and a pasted text is text there (xterm's rule
when `allowPasteControls` is off). Without bracketed paste a paste is typing, and those controls
stay. Every other character, every character that is not a control among them, stays as it is. -/
def pasteChar? (bracketed : Bool) (c : Char) : Option Char :=
  if 0x80 ≤ c.toNat && c.toNat ≤ 0x9f then none
  else if c.toNat == 0x1b then some (Ideil.Core.Invisible.controlShown c)
  else if bracketed && ((c.toNat < 0x20 && c != '\t' && c != '\n' && c != '\r') || c.toNat == 0x7f)
  then some (Ideil.Core.Invisible.controlShown c)
  else some c

/-- Pasted text as the program on the pty gets it, under bracketed paste when `bracketed`: each
character as `pasteChar?` gives it, in order. -/
def pasteText (text : String) (bracketed : Bool := false) : String :=
  text.foldl (init := "") fun acc c =>
    match pasteChar? bracketed c with
    | some d => acc.push d
    | none => acc

/-- `text` with each `\r\n` and each `\n` as `\r`, which is what Enter sends: a `\n` right after a
`\r` is dropped, and any other `\n` becomes `\r`. No other character changes, and none is added
but `\r`. -/
def pasteLineEnds (text : String) : String :=
  (text.foldl (init := ("", false)) fun (acc, afterCR) c =>
    if c == '\n' then (if afterCR then acc else acc.push '\r', false)
    else (acc.push c, c == '\r')).1

/-- Text pasted into the terminal, made safe first (`pasteText`) in both modes: no `ESC` and no C1
control of the text reaches the program on the pty. Under bracketed paste, the text
(`pasteText text true`) is put between `CSI 200~` and `CSI 201~`. Since the text holds no `ESC`,
the final `CSI 201~` is the only end marker in the bytes, and since it holds no C0 control but a
tab and the line ends, no byte of it is a signal of the line discipline: the paste cannot end
early, and no part of it is read as typed keys. If there is no bracketed paste, each `\r\n` and
each `\n` of `pasteText text` becomes `\r` (`pasteLineEnds`). -/
def paste (text : String) (modes : TermModes) : ByteArray :=
  if modes.bracketedPaste then bytes s!"{csi}200~{pasteText text true}{csi}201~"
  else bytes (pasteLineEnds (pasteText text))

/-- The bytes for key `k` with modifiers `m`. The result is empty when the key has no encoding. -/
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
