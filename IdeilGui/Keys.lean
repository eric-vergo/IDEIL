/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Input
import Ideil.UI.Event

/-!
# Native key events as editor events

The native view's queue (`c/ideil_native_queue.c`, drained by `ideil_gui_poll`) packs each key
and character event of the window into a `UInt32`:
- bit 30 set: a character event, with the code point in bits 0..20 (U+000A and U+0009: a line
  break and a tab typed outside a key event);
- else a key event (a press or a repeat), with the key number in bits 0..15 (GLFW's numbering,
  `IdeilGui.NativeKeys`).

The modifier bits:
- bit 24: Ctrl or Cmd was held;
- bit 25: Shift;
- bit 26: Alt (Option);
- bit 27: Cmd (`Mods.cmd`). Bit 24 is set with it, so the bindings written for Ctrl match Cmd.

The module is pure, so the stub tests cover it. The frame loop reads it through
`Backend.pollInput`.

## Main definitions

* `decodeEvents`: the words of one frame as `Event.key`s with their modifiers.
* `undoDeadGrave`: undoes what the grave dead key (Option-`, the terminal toggle) leaves pending.
-/

namespace IdeilGui.Keys

open Ideil.Term

/-- Bit 30: a character event. -/
def charBit : UInt32 := 0x40000000
/-- Bit 24: Ctrl or Cmd held. -/
def ctrlBit : UInt32 := 0x1000000
/-- Bit 25: Shift held. -/
def shiftBit : UInt32 := 0x2000000
/-- Bit 26: Alt (Option) held. -/
def altBit : UInt32 := 0x4000000
/-- Bit 27: Cmd held. -/
def cmdBit : UInt32 := 0x8000000

/-- Key number (GLFW's numbering) → `Key` for the keys that do not print. `ctrl` means that Ctrl or
Cmd is held. -/
def ofKeyCode (code : Nat) (ctrl : Bool) (alt : Bool := false) : Option Key :=
  match code with
  | 256 => some .esc
  | 260 => some .insert
  | 257 | 335 => some .enter
  | 258 => some .tab
  | 259 => some .backspace
  | 261 => some .delete
  | 262 => some .right
  | 263 => some .left
  | 264 => some .down
  | 265 => some .up
  | 266 => some .pageUp
  | 267 => some .pageDown
  | 268 => some (if ctrl then .ctrlHome else .home)
  | 269 => some (if ctrl then .ctrlEnd else .endKey)
  | _ =>
    if 290 ≤ code && code ≤ 301 then some (.fn (code - 289))
    -- KEY_A..KEY_Z are 'A'..'Z'; only with Ctrl/Cmd (plain letters arrive as chars)
    else if ctrl && 65 ≤ code && code ≤ 90 then some (.ctrl (Char.ofNat (code + 32)))
    -- KEY_GRAVE with Ctrl/Cmd or Alt (the terminal toggle; Option-` is a dead key, no char event)
    else if code == 96 && (ctrl || alt) then some (.char '`')
    else if ctrl then ctrlSymbol code
    else none
where
  /-- Ctrl or Cmd + a symbol key. The character event is dropped when Ctrl is held. `/`, `]` and
  Space are control bytes in a terminal (`.ctrl c`). `=`, `-` and `0` are the GUI zoom keys, bound
  as characters with Ctrl (`KeyMap`). -/
  ctrlSymbol : Nat → Option Key
    | 47 => some (.ctrl '/')   -- KEY_SLASH
    | 93 => some (.ctrl ']')   -- KEY_RIGHT_BRACKET
    | 91 => some (.char '[')   -- KEY_LEFT_BRACKET (Cmd-[ outdents; `.ctrl '['` would be Esc)
    | 92 => some (.ctrl '\\')  -- KEY_BACKSLASH
    | 32 => some (.ctrl ' ')   -- KEY_SPACE
    | 45 => some (.char '-')   -- KEY_MINUS
    | 61 => some (.char '=')   -- KEY_EQUAL
    | 48 => some (.char '0')   -- KEY_ZERO
    | 49 => some (.char '1')   -- KEY_ONE (Cmd-1 focuses the first editor group)
    | 50 => some (.char '2')   -- KEY_TWO

    | 46 => some (.char '.')   -- KEY_PERIOD (Ctrl-. / Cmd-. quick fix)
    -- KEY_THREE..KEY_NINE (Control-<digit> switches tabs in the macOS GUI)
    | n => if 51 ≤ n && n ≤ 57 then some (.char (Char.ofNat n)) else none

/-- Decodes the events of one frame with their modifiers. Character events when Ctrl or Cmd is held
are dropped, because the key event already gave `.ctrl c`. Characters never carry `alt`. On macOS,
Option composes characters (Option-x is `≈`), which are text. A character event of U+000A is a
typed line break (`Event.typedBreak`) and one of U+0009 a typed tab (`Event.typedTab`), without
modifiers: the view sends them only for a line break or a tab in text that came outside a key event
(dictation's "new line"). Other control characters are dropped. -/
def decodeEvents (evs : Array UInt32) : Array Event := Id.run do
  let mut out : Array Event := #[]
  -- Option-` (the terminal toggle) is the grave dead key on a US layout: its
  -- second press also composes a backtick character in the same frame, which is not text
  let altGrave := evs.any fun e => e &&& charBit == 0 && (e &&& 0xFFFF) == 96 && e &&& altBit != 0
  for e in evs do
    if altGrave && e &&& charBit != 0 && (e &&& 0x1FFFFF) == 96 then continue
    let ctrl := e &&& ctrlBit != 0
    let alt := e &&& altBit != 0
    let mods : Mods := { ctrl, shift := e &&& shiftBit != 0, alt, cmd := e &&& cmdBit != 0 }
    if e &&& charBit != 0 then
      let cp := (e &&& 0x1FFFFF).toNat
      if ctrl then continue
      if cp == 0x0A then out := out.push .typedBreak
      else if cp == 0x09 then out := out.push .typedTab
      else if cp ≥ 0x20 && cp != 0x7f then
        out := out.push (.key (.char (Char.ofNat cp)) { mods with alt := false })
    else if let some k := ofKeyCode (e &&& 0xFFFF).toNat ctrl alt then
      -- Cmd-+ is Cmd-Shift-= on a US layout: zoom in either way
      let mods := if (e &&& 0xFFFF).toNat == 61 then { mods with shift := false } else mods
      out := out.push (.key k mods)
  return out

/-- The vowel that a grave dead key composes (`è` → `e`). The result is `none` for other characters.
-/
def ungrave (c : Char) : Option Char :=
  match "àèìòùÀÈÌÒÙǹǸẁẀỳỲ".toList.idxOf? c with
  | some i => "aeiouAEIOUnNwWyY".toList[i]?
  | none => none

/-- Alt-` toggles the terminal. But on a US layout, it is also the grave dead key, which AppKit
keeps pending until the next key. Then the next key comes in one of these forms:

* a vowel comes composed (`ècho`);
* a different letter comes after a backtick (`` `clear ``);
* a key without text (F9, Enter) comes as a lone backtick.

An even number of presses composes a backtick itself (dropped by `decodeEvents`), and leaves
nothing pending. `since?` is when the dead key became pending (ms). IDEiL undoes the first
character when the key is pending. A composed vowel becomes the plain one, and a backtick is
dropped. A backtick typed on purpose immediately after an odd number of Alt-` is also dropped. -/
def undoDeadGrave (since? : Option Nat) (now : Nat) (evs : Array Event) :
    Option Nat × Array Event := Id.run do
  let mut since? := since?
  let mut out : Array Event := #[]
  for e in evs do
    match e with
    | .key (.char '`') m =>
      if m.alt then
        since? := if since?.isSome then none else some now
        out := out.push e
      else if since?.isSome then since? := none
      else out := out.push e
    | .key (.char c) m =>
      let pending := since?.isSome
      since? := none
      match (if pending then ungrave c else none) with
      | some v => out := out.push (.key (.char v) m)
      | none => out := out.push e
    | _ => out := out.push e
  return (since?, out)

/-- Key-only view of `decodeEvents`. -/
def decode (evs : Array UInt32) : Array Key := (decodeEvents evs).filterMap Event.toKey?

end IdeilGui.Keys
