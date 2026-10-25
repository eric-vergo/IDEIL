import Ideil.Term.Input

/-!
# raylib input events → `Event`

`c/ideil_gui.c` packs each input event into a `UInt32`:
- bit 30 set: a character event (`GetCharPressed`), codepoint in bits 0..20;
- otherwise a key event (`GetKeyPressed` / key repeat), raylib `KeyboardKey` in bits 0..15.
Bit 24: Ctrl or Cmd was held; bit 25: Shift was held; bit 26: Alt (Option) was held.
Pure, so the stub tests cover it.
-/

namespace IdeilGui.Keys

open Ideil.Term

def charBit : UInt32 := 0x40000000
def ctrlBit : UInt32 := 0x1000000
def shiftBit : UInt32 := 0x2000000
def altBit : UInt32 := 0x4000000

/-- raylib `KeyboardKey` → `Key` for the non-printable keys; `ctrl` = Ctrl or Cmd held. -/
def ofKeyCode (code : Nat) (ctrl : Bool) : Option Key :=
  match code with
  | 256 => some .esc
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
    else if ctrl then ctrlSymbol code
    else none
where
  /-- WP2-P8: Ctrl/Cmd + a symbol key (the character event is dropped while Ctrl is held).
  `/`, `]` and Space are control bytes in a terminal (`.ctrl c`); `=`, `-`, `0` are the GUI
  zoom keys, bound as characters with Ctrl (`KeyMap`). -/
  ctrlSymbol : Nat → Option Key
    | 47 => some (.ctrl '/')   -- KEY_SLASH
    | 93 => some (.ctrl ']')   -- KEY_RIGHT_BRACKET
    | 32 => some (.ctrl ' ')   -- KEY_SPACE
    | 45 => some (.char '-')   -- KEY_MINUS
    | 61 => some (.char '=')   -- KEY_EQUAL
    | 48 => some (.char '0')   -- KEY_ZERO
    | _ => none

/-- Decode one frame's events with their modifiers. Character events while Ctrl/Cmd is
held are dropped: the key event already produced `.ctrl c`. Characters never carry
`alt`: on macOS Option composes characters (Option-x is `≈`), which are text. -/
def decodeEvents (evs : Array UInt32) : Array Event := Id.run do
  let mut out : Array Event := #[]
  for e in evs do
    let ctrl := e &&& ctrlBit != 0
    let mods : Mods := { ctrl, shift := e &&& shiftBit != 0, alt := e &&& altBit != 0 }
    if e &&& charBit != 0 then
      let cp := (e &&& 0x1FFFFF).toNat
      if !ctrl && cp ≥ 0x20 && cp != 0x7f then
        out := out.push (.key (.char (Char.ofNat cp)) { mods with alt := false })
    else if let some k := ofKeyCode (e &&& 0xFFFF).toNat ctrl then
      -- Cmd-+ is Cmd-Shift-= on a US layout: zoom in either way
      let mods := if (e &&& 0xFFFF).toNat == 61 then { mods with shift := false } else mods
      out := out.push (.key k mods)
  return out

/-- Key-only view of `decodeEvents`. -/
def decode (evs : Array UInt32) : Array Key := (decodeEvents evs).filterMap Event.toKey?

end IdeilGui.Keys
